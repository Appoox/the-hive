extends GutTest
# What digging is good for besides room (DESIGN.md §4.4, §4.5, §8.2): larvae in a deeper chamber,
# workers that go on with the player's tunnel, a nursery that holds more the wider it is, and
# stores that the player founds.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning.erase("roof")  # And nobody has a roof to lay.
	tuning.erase("hoarding")  # Each goes to the nearest store. Which one it is with more of them: test_hoarding.gd.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1e4
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


# Digs what is planned, with no dirt left in it.
func _dig(bites: Array[Digging.Bite]) -> void:
	for bite in bites:
		nest.terrain.clear_spoil(nest.terrain.apply_bite(bite.centre, bite.radius, 1e6, bite.half_height))


# --- A nursery further down ---------------------------------------------------------------------

func _dig_deeper_chamber() -> Digging.Chamber:
	world._digging._deepen(nest, Rng.new(3)).map(func(bite: Digging.Bite) -> void: _dig([bite] as Array[Digging.Bite]))
	return nest.layout.chambers[-1]


func test_the_larvae_are_carried_into_a_deeper_chamber():
	var chamber := _dig_deeper_chamber()
	assert_gt(chamber.floor_y, 16.0)
	var was := nest.nursery
	for i in range(20 * 150):
		world.tick(TickInput.away())
		if nest.nursery != was and world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0):
			break
	assert_almost_eq(nest.nursery.y, chamber.floor_y - 0.4, 0.01)
	for larva in world.colony.larvae:
		assert_almost_eq(larva.place.y, chamber.floor_y, 0.5)
	assert_lt(nest.queen.place.y, 14.5, "the queen stays where she is")


func test_not_while_it_is_full_of_loose_dirt():
	for bite in world._digging._deepen(nest, Rng.new(3)):
		nest._dug(ant, bite.centre, nest.terrain.apply_bite(bite.centre, bite.radius, 1e6, bite.half_height), [] as Array[SimEvent])
	tuning["nestwork"]["haul_chance"] = 0.0
	world.retune(tuning)
	var was := nest.nursery
	_tick(12.0)
	assert_eq(nest.nursery, was)


func test_nor_while_somebody_is_still_digging_there():
	var chamber := _dig_deeper_chamber()
	nest.build_ways(world.movement())
	var was := nest.nursery
	nest.bites = [Digging.Bite.new(Vector2(chamber.far_end, chamber.floor_y - 0.8), 0.8, Vector2(chamber.side, 0.0))] as Array[Digging.Bite]
	world.brood()._look_deeper(world)
	assert_eq(nest.nursery, was)
	nest.bites.clear()
	world.brood()._look_deeper(world)
	assert_ne(nest.nursery, was)


# Until v0.11 all of them stood there with a larva in their jaws, and nobody cleared the way.
func test_if_the_way_to_the_nursery_is_blocked_they_lay_the_larvae_down_and_clear_it():
	tuning["nestwork"]["haul_chance"] = 1.0
	_build()
	ant.is_steered = false
	for bite in world._digging._deepen(nest, Rng.new(3)):
		nest._dug(ant, bite.centre, nest.terrain.apply_bite(bite.centre, bite.radius, 1e6, bite.half_height), [] as Array[SimEvent])
	nest.build_ways(world.movement())
	world.brood()._move_nursery(nest.layout.chambers[-1].middle(), world)
	var carriers: Array[Ant] = []
	for other in nest.ants:
		if other.caste == Ant.Caste.WORKER and other != ant and carriers.size() < world.colony.larvae.size():
			world.brood().take(other, world.colony.larvae[carriers.size()])
			other.state = Ant.State.CARRYING_BROOD
			carriers.append(other)
	assert_gt(carriers.size(), 2)
	assert_eq(nest.way_to_brood.distance_from(carriers[0].square, carriers[0].segment_index), INF)
	_tick(8.0)
	assert_false(nest.ants.any(func(other: Ant) -> bool: return other.carried == Ant.Carried.LARVA), "nobody waits with a larva in its jaws")
	for larva in world.colony.larvae:
		assert_almost_eq(larva.place.y, nest.floor_below(larva.place - Vector2(0.0, 0.2)).y, 0.1, "they lie on a floor")
	for i in range(20 * 400):
		world.tick(TickInput.away())
		if world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0):
			break
	assert_true(world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0), "and when the way is open all of them get there")


# --- How many larvae there is room for --------------------------------------------------------------

# A nest with nothing but soil around it.
func _build_in_plain_soil() -> void:
	tuning["nest_plan"].merge({"rocks_least": 0, "rocks_most": 0, "pockets_most": 0}, true)
	world = World.from_dict(NestPlan.draw_up(2, false, tuning["nest_plan"]), tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)


func test_a_wider_nursery_has_room_for_more():
	_build_in_plain_soil()
	var room := Brood.room_in(nest)
	assert_between(room, 5, 10)
	_dig(world._digging._widen(nest, nest.layout.chambers[2]))
	assert_gte(Brood.room_in(nest), room + 4)


func test_the_queen_waits_while_all_the_beds_are_taken_and_a_worker_widens_the_nursery():
	tuning["nestwork"]["room_per_ant"] = 0.5
	tuning["colony"]["larva_maturation_time"] = 1e6
	tuning["nestwork"]["dig_chance"] = 1.0
	tuning["nestwork"]["worker_dig_speed"] = 2.0
	_build_in_plain_soil()
	var end := nest.layout.chambers[2].far_end
	while world.colony.larvae.size() < Brood.room_in(nest):
		var larva := Colony.Larva.new(900 + world.colony.larvae.size())
		world.colony.larvae.append(larva)
		world.brood().put_to_bed(larva, world.colony, nest)
	world.colony.intake = 1e3
	var larvae := world.colony.larvae.size()
	_tick(3.0)
	assert_true(nest.is_nursery_full)
	assert_eq(world.colony.larvae.size(), larvae)
	# She needs about a minute for an egg.
	for i in range(20 * 90):
		world.colony.intake = 1e3
		world.tick(TickInput.away())
	assert_gt(nest.layout.chambers[2].far_end, end + 1.0)
	assert_gt(world.colony.larvae.size(), larvae)


# So many larvae that are all in bed.
func _have_larvae(count: int) -> void:
	world.colony.larvae.clear()
	for i in range(count):
		var larva := Colony.Larva.new(900 + i)
		world.colony.larvae.append(larva)
		world.brood().put_to_bed(larva, world.colony, nest)


func test_they_do_not_move_down_into_a_chamber_that_holds_fewer_of_them():
	_build_in_plain_soil()
	_dig(world._digging._widen(nest, nest.layout.chambers[2]))
	_dig(world._digging._widen(nest, nest.layout.chambers[2]))
	var chamber := _dig_deeper_chamber()
	nest.build_ways(world.movement())
	var above := Brood.room_in(nest)
	var below := Brood._look_for_beds(nest, chamber.middle()).size()
	assert_between(below, Brood.BEDS_TO_MOVE, above - 2)
	var was := nest.nursery
	_have_larvae(below - 1)
	world.brood()._look_deeper(world)
	assert_eq(nest.nursery, was, "there would be no room for the next ones")
	_have_larvae(below - Brood.BEDS_TO_SPARE)
	world.brood()._look_deeper(world)
	assert_almost_eq(nest.nursery.y, chamber.floor_y - 0.4, 0.05)


func test_if_a_full_nursery_cannot_grow_they_dig_another_chamber_further_down():
	_build_in_plain_soil()
	var chamber := nest.layout.chambers[2]
	nest.terrain.hollow_out(Vector2(chamber.far_end + chamber.side * 2.5, chamber.floor_y - 0.6), 0.6)
	assert_eq(world._digging._widen(nest, chamber).size(), 0, "something is in the way")
	nest.is_nursery_full = true
	nest.needs_room = false
	var bites := world._digging._plan(nest, Rng.new(3))
	assert_gt(bites.size(), 3)
	assert_gt(bites[-1].centre.y, nest.nursery.y + Brood.DEEPER - 0.6)
	assert_eq(nest.layout.chambers.size(), 4)
	# And that one can be made wider, if it is not enough either.
	_dig(bites)
	var end := nest.layout.chambers[-1].far_end
	assert_gt(world._digging._plan(nest, Rng.new(3)).size(), 0)
	assert_gt(absf(nest.layout.chambers[-1].far_end - end), 1.0)


# --- Going on where the player has begun ----------------------------------------------------------

func test_when_it_is_crowded_workers_make_a_chamber_at_the_end_of_the_players_tunnel():
	tuning["nestwork"]["room_per_ant"] = 8.0
	tuning["nestwork"]["dig_chance"] = 1.0
	tuning["nestwork"]["worker_dig_speed"] = 2.0
	tuning["nestwork"]["haul_chance"] = 1.0
	_build()
	# Down from the end of the top chamber, and then to the right.
	ant.is_steered = true
	for at: Vector2 in [Vector2(36.6, 5.9), Vector2(36.8, 6.9), Vector2(37.4, 7.8), Vector2(38.3, 8.2), Vector2(39.2, 8.3)]:
		nest._dug(ant, at, nest.terrain.apply_bite(at, 0.65, 1e6), [] as Array[SimEvent])
	ant.is_steered = false
	assert_eq(nest.begun.bites, 5)
	var chambers := nest.layout.chambers.size()
	for i in range(20 * 40):
		world.tick(TickInput.away())
		if nest.layout.chambers.size() > chambers:
			break
	assert_eq(nest.layout.chambers.size(), chambers + 1)
	var chamber := nest.layout.chambers[-1]
	assert_almost_eq(chamber.from_x, 39.2, 0.01)
	assert_eq(chamber.side, 1, "the way the tunnel was going")
	assert_null(nest.begun)
	_tick(80.0)
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(chamber.middle())))


func test_a_tunnel_that_leads_somewhere_is_finished():
	Digging.note_begun(nest, Vector2(36.0, 6.0), false)
	Digging.note_begun(nest, Vector2(36.0, 7.0), false)
	Digging.note_begun(nest, Vector2(36.0, 8.0), true)
	assert_null(nest.begun)


# --- Stores ------------------------------------------------------------------------------------------

func _put_down_crumb_at(place: Vector2) -> void:
	world._movement.place(ant, nest.terrain, place)
	ant.carried = Ant.Carried.FOOD
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


func test_the_first_crumb_in_a_chamber_makes_it_a_store():
	world._movement.place(ant, nest.terrain, Vector2(34.0, 5.3))
	ant.carried = Ant.Carried.FOOD
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.FOUND_STORE)
	_put_down_crumb_at(Vector2(34.0, 5.3))
	assert_eq(nest.stores.size(), 2)
	assert_almost_eq(nest.stores[1].food, 10.0, 0.5)
	# From the entrance that is the nearer one now.
	world._movement.place(ant, nest.terrain, Vector2(28.4, 2.0))
	_tick(0.5)
	assert_lt(nest.way_in.distance_from(ant.square, ant.segment_index), 14.0)
	_put_down_crumb_at(Vector2(33.0, 5.3))
	assert_eq(nest.stores.size(), 2, "it stays one store")
	assert_almost_eq(nest.stores[1].food, 20.0, 0.5)


func test_what_is_eaten_comes_out_of_both_and_the_worm_eats_from_one():
	_put_down_crumb_at(Vector2(34.0, 5.3))
	nest.stores[1].food = 5000.0
	world.colony.food = nest.stores[0].food + 5000.0
	world.tick(TickInput.new())
	assert_almost_eq(nest.stores[0].food + nest.stores[1].food, world.colony.food, 0.01)
	var other := nest.stores[0].food
	world.colony.lose_crumbs(10.0, nest.stores[1])
	assert_almost_eq(nest.stores[1].food, 4900.0, 5.0)
	assert_eq(nest.stores[0].food, other)


func test_not_beside_the_brood_nor_on_a_wall():
	world._movement.place(ant, nest.terrain, Vector2(31.5, 13.9))
	ant.carried = Ant.Carried.FOOD
	assert_ne(world.deed(), Handling.Deed.FOUND_STORE)
	world._movement.place(ant, nest.terrain, Vector2(28.4, 2.6))
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_FOOD)


func test_all_of_it_is_kept():
	_put_down_crumb_at(Vector2(34.0, 5.3))
	Digging.note_begun(nest, Vector2(36.0, 6.0), false)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.stores.size(), 2)
	assert_almost_eq(again.nest.stores[1].food, nest.stores[1].food, 1e-6)
	assert_eq(again.nest.begun.end, Vector2(36.0, 6.0))
