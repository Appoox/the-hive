extends GutTest
# Tests of keeping a world and taking it up again (DESIGN.md §15.5): whatever is in it has to
# be the same afterwards, and it has to go on living.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)


func _tick(of_world: World, seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		of_world.tick(TickInput.away())


# The same world again. Nobody has been told of its last events, and those are not kept.
func _kept_and_given_back() -> World:
	world.drain_events()
	return WorldState.give_back(WorldState.keep(world))


# Lets a colony live until there is something of everything in it: spoil, a hole that is being
# dug, a tunnel that has been closed, scent, and a worm in the nest that has met the ants.
func _live_through_a_raid() -> void:
	world.colony.food = 500.0
	_tick(world, 60.0)
	var send := TickInput.away()
	send.send_worm = true
	world.tick(send)
	var worm := world.raids().worm
	worm.head.position = world.surface.entrances[0].place + Vector2(3.0, 0.0)
	worm.entrance_id = 0
	worm.path.clear()
	worm.path_scenes.clear()
	for i in range(1200):
		world.tick(TickInput.away())
		if worm.head.scene_id == SceneSim.SceneId.NEST and worm.mouth().y > 3.0:
			break
	assert_eq(worm.head.scene_id, SceneSim.SceneId.NEST)
	for ant in world.nest.ants:
		if ant.caste == Ant.Caste.WORKER and ant.carried == Ant.Carried.NOTHING:
			world.brood().take(ant, world.colony.larvae[0])
			ant.state = Ant.State.CARRYING_BROOD
			break
	world.nest.plugs.append(Closing.Plug.new(Vector2(30.4, 11.5), Vector2.DOWN, 0.8))
	world.nest.bites.append(Digging.Bite.new(Vector2(38.5, 13.0), 0.5, Vector2.RIGHT, 0.7))
	world.nest.bites[-1].plug = world.nest.plugs[0]


func test_a_world_is_the_same_after_it_has_been_kept():
	_live_through_a_raid()
	var again := _kept_and_given_back()
	assert_not_null(again)
	assert_true(Fingerprint.of(world) == Fingerprint.of(again))


func test_what_two_of_them_share_they_still_share():
	_live_through_a_raid()
	var again := _kept_and_given_back()
	var carrier: Ant
	for ant in again.nest.ants:
		if ant.larva != null:
			carrier = ant
	assert_true(carrier.larva in again.colony.larvae, "the larva in its jaws is one of the brood")
	assert_same(again.nest.bites[-1].plug, again.nest.plugs[0])
	assert_same(again.scenes[0], again.nest)
	assert_same(again.scenes[1], again.surface)
	again.nest.entrances.append(Entrance.new(1, 40.0))
	assert_eq(again.surface.entrances.size(), again.nest.entrances.size(), "one list for both scenes")


func test_scent_gets_into_ground_that_is_dug_open_afterwards():
	var again := _kept_and_given_back()
	var below := Vector2(33.5, 15.5)
	again.nest.alarm_scent.lay(below, 50.0)
	assert_eq(again.nest.alarm_scent.at(below), 0.0, "there is only soil")
	again.nest.terrain.hollow_out(below, 1.0)
	again.nest.alarm_scent.lay(below, 50.0)
	assert_gt(again.nest.alarm_scent.at(below), 0.0)


func test_it_goes_on_living():
	world.colony.food = 500.0
	_tick(world, 30.0)
	var again := _kept_and_given_back()
	var ants := again.living_ants().size()
	_tick(again, 300.0)
	assert_gt(again.living_ants().size(), ants, "the brood has grown up")
	assert_gt(again.tick_count, world.tick_count)
	assert_true(again.retune(tuning))


func test_two_that_are_taken_up_from_the_same_bytes_go_on_alike():
	_live_through_a_raid()
	world.drain_events()
	var bytes := WorldState.keep(world)
	var worlds: Array[World] = [WorldState.give_back(bytes), WorldState.give_back(bytes)]
	for each in worlds:
		_tick(each, 90.0)
	assert_true(Fingerprint.of(worlds[0]) == Fingerprint.of(worlds[1]))


# Loose dirt in three chambers.
func _dirt_in_three_places() -> void:
	for place: Vector2 in [Vector2(34.0, 5.0), world.nest.granary + Vector2(1.5, 0.0), world.nest.nursery]:
		assert_gt(world.nest.put_dirt(world.nest.floor_below(place) - Vector2(0.0, 0.2), 30).size(), 20)


# The cells of every heap in this nest.
func _heaps(nest: NestSim) -> Array:
	return nest.spoil.map(func(pile: Hauling.Pile) -> Array: return pile.cells.duplicate())


func test_every_heap_of_dirt_has_its_own_again():
	_dirt_in_three_places()
	assert_eq(world.nest.spoil.size(), 3)
	var again := _kept_and_given_back()
	assert_eq(_heaps(again.nest), _heaps(world.nest))
	var left: int = again.nest.spoil[1].cells.size()
	again.nest.take_dirt(again.nest.spoil[0].place, 10, 2.0)
	assert_eq(again.nest.spoil[1].cells.size(), left, "and nobody takes from two of them at once")


func test_dirt_that_an_older_version_has_lost_gets_into_heaps_again():
	_dirt_in_three_places()
	var all := world.nest.terrain.spoil_cells()
	# As it was after a colony had been kept and taken up again: all have the cells of the last one.
	for pile in world.nest.spoil:
		pile.cells = world.nest.spoil[-1].cells
	var again := _kept_and_given_back()
	var known := {}
	for pile in again.nest.spoil:
		assert_false(pile.cells.is_empty())
		for cell in pile.cells:
			assert_false(known.has(cell), "in one heap only")
			assert_lt(again.nest.terrain.cell_centre(cell).distance_to(pile.place), NestSim.PILE_REACH)
			known[cell] = true
	assert_eq(known.size(), all.size())
	again.colony.food = 500.0
	for i in range(20 * 240):
		again.tick(TickInput.away())
		if again.nest.terrain.spoil_cells().is_empty():
			break
	assert_eq(again.nest.terrain.spoil_cells().size(), 0, "and all of it is carried out")


func test_a_world_without_a_worm_or_an_ant_can_be_kept_too():
	for ant in world.living_ants():
		world._die(ant)
	world.tick(TickInput.new())
	var again := _kept_and_given_back()
	assert_true(again.colony.is_dead)
	assert_null(again.raids().worm)


func test_what_is_not_whole_is_not_taken():
	assert_null(WorldState.give_back(PackedByteArray()))
	assert_null(WorldState.give_back(var_to_bytes({"version": WorldState.VERSION + 1})))
	assert_null(WorldState.give_back(var_to_bytes("a colony")))
