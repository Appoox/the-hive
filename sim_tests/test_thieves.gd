extends GutTest
# Thief ants (DESIGN.md §9.1): how they get in, what they carry off, and how one gets rid of them.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var thieves: Thieves


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning.erase("roof")  # And nobody has a roof to lay.
	tuning["nestwork"]["dig_chance"] = 0.0  # And nobody else digs.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1000.0
	tuning["colony"]["starting_larvae"] = 5
	tuning["colony"]["starting_soldiers"] = 0
	tuning["thieves"]["first_arrival"] = 1.0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	thieves = world.thieves()


func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		world.tick(TickInput.away())
	return INF


func _open() -> void:
	assert_lt(_until(func() -> bool: return thieves.is_open, 120.0), INF)


func test_they_dig_a_gallery_from_the_side_of_the_map_to_the_nursery():
	assert_almost_eq(_until(func() -> bool: return not thieves.gallery.is_empty(), 5.0), 1.0, 0.1)
	var from := thieves.gallery[0]
	assert_true(from.x < 1.0 or from.x > 59.0)
	assert_eq(thieves.mouth(), Vector2.INF, "not yet")
	var took := _until(func() -> bool: return thieves.is_open, 120.0)
	assert_between(took, 40.0, 80.0, "20 to 35 tiles at half a tile a second")
	assert_lt(thieves.mouth().distance_to(nest.nursery), Thieves.WALL_WITHIN + 0.5)
	var changes := nest.terrain.changes()
	_until(func() -> bool: return thieves.taken > 0, 60.0)
	assert_eq(nest.terrain.changes(), changes, "no way for anybody else")


func test_they_carry_larvae_off_and_leave_when_they_have_enough():
	_open()
	var stolen := 0
	for i in range(20 * 200):
		world.tick(TickInput.away())
		stolen += world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_STOLEN).size()
		if thieves.gallery.is_empty():
			break
	var enough := int(tuning["thieves"]["takes_most"])
	assert_between(stolen, enough, enough + 1, "one more can be under way when they have enough")
	assert_true(thieves.thieves.is_empty())
	assert_almost_eq(thieves.next_in, float(tuning["thieves"]["interval"]), 1.0)


func test_a_soldier_kills_them_and_the_larva_stays():
	tuning["colony"]["starting_soldiers"] = 4
	_build()
	_open()
	for ant: Ant in nest.ants:
		if ant.caste == Ant.Caste.SOLDIER:
			world.movement().place(ant, nest.terrain, thieves.mouth() + Vector2(0.0, 0.2))
	var died := 0
	for i in range(20 * 100):
		world.tick(TickInput.away())
		died += world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.THIEF_DIED).size()
	assert_gt(died, 2)
	for larva: Colony.Larva in world.colony.larvae:
		assert_ne(larva.carrier_id, Thieves.IN_THEIR_JAWS)


func test_your_ant_scares_one_away_and_it_drops_the_larva():
	_open()
	# Only the one that lies furthest from their hole, so that it is a way there.
	var furthest := world.colony.larvae[0]
	for one in world.colony.larvae:
		if one.place.distance_to(thieves.mouth()) > furthest.place.distance_to(thieves.mouth()):
			furthest = one
	world.colony.larvae.assign([furthest])
	assert_lt(_until(func() -> bool: return thieves.thieves.any(func(one: Thieves.Thief) -> bool: return one.is_leaving and one.larva != null), 60.0), INF)
	var thief: Thieves.Thief = thieves.thieves.filter(func(one: Thieves.Thief) -> bool: return one.is_leaving and one.larva != null)[0]
	var larva := thief.larva
	var yours := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	world.movement().place(yours, nest.terrain, thief.body.position)
	world.tick(TickInput.new())
	assert_null(thief.larva)
	assert_false(larva.is_carried)
	assert_true(larva in world.colony.larvae)


func test_the_gallery_can_be_closed():
	_open()
	var yours := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	world.movement().place(yours, nest.terrain, thieves.mouth())
	assert_eq(world.deed(), Handling.Deed.CLOSE_GALLERY)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_true(thieves.gallery.is_empty())
	assert_true(thieves.thieves.is_empty())
	assert_gt(thieves.next_in, 400.0)
	assert_ne(world.deed(), Handling.Deed.CLOSE_GALLERY)


func test_they_stay_away_while_there_is_alarm():
	_open()
	for i in range(200):
		if i % 20 == 0:
			world.alarm().raise(nest.ants[2], world)
		world.tick(TickInput.away())
	assert_true(thieves.thieves.is_empty())


func test_all_of_it_is_kept():
	_open()
	_until(func() -> bool: return thieves.thieves.any(func(thief: Thieves.Thief) -> bool: return thief.larva != null), 60.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.thieves().gallery, thieves.gallery)
	assert_eq(again.thieves().thieves.size(), thieves.thieves.size())
	for i in range(600):
		again.tick(TickInput.away())
	pass_test("and it goes on")


func test_without_a_section_there_are_none():
	tuning.erase("thieves")
	_build()
	_until(func() -> bool: return false, 10.0)
	assert_true(thieves.gallery.is_empty())
