extends GutTest
# Small stones on the hills around the entrances (sim/paving.gd, DESIGN.md §4.9): workers lay them by themselves, rain and worms get nowhere
# there, and fresh earth buries them.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var paving: Paving
var hill: Vector2


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning["paving"].merge({"pebbles": 0, "goes_every": 2.0, "fetches_from": 24.0, "washed_free": 10.0, "holds": 1.0, "buried_by": 0.15}, true)
	tuning.erase("roof")  # Below one there are no stones.
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	paving = world.paving()
	surface.obstacles.clear()
	surface._note_all_tiles()
	hill = paving.bare_place(surface.entrances[0], surface)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.away())


func _place(x: float, y := 0.0) -> Vector2:
	return surface.entrances[0].place + Vector2(x, y)


func _covered() -> int:
	return Array(surface.earth.stones).filter(func(share: float) -> bool: return share >= 0.5).size()


# --- Workers -----------------------------------------------------------------------------------------------

func test_a_worker_lays_a_stone_on_the_hill():
	assert_ne(hill, Vector2.INF, "there is a hill around the entrance")
	surface.pebbles = [_place(9.0, 3.0)] as Array[Vector2]
	_tick(60.0)
	assert_eq(surface.pebbles.size(), 0)
	assert_eq(_covered(), 1)
	assert_eq(surface.earth.stones_at(hill), 1.0, "right beside the hole first")


func test_one_goes_out_now_and_then_and_lays_a_few():
	tuning["paving"]["goes_every"] = 200.0
	_build()
	for i in range(10):
		surface.pebbles.append(_place(7.0 + i % 3, 2.0 + i * 0.4))
	_tick(190.0)
	assert_eq(surface.pebbles.size(), 10, "not right away")
	var most := 0
	for i in range(150 * 20):
		world.tick(TickInput.away())
		most = maxi(most, (world.nest.ants + surface.ants).filter(func(ant: Ant) -> bool: return ant.state == Ant.State.PAVING).size())
	assert_eq(most, 1)
	assert_eq(_covered(), Paving.LAYS_MOST)
	assert_eq(surface.pebbles.size(), 10 - Paving.LAYS_MOST)


func test_they_stop_when_all_of_the_hill_is_covered():
	for i in range(80):
		var bare := paving.bare_place(surface.entrances[0], surface)
		if bare == Vector2.INF:
			break
		surface.earth.lay_stones(bare)
	assert_eq(paving.bare_place(surface.entrances[0], surface), Vector2.INF)
	assert_between(_covered(), 12, 60, "about thirty stones for a hill")
	surface.pebbles = [_place(9.0, 3.0)] as Array[Vector2]
	_tick(20.0)
	assert_eq(surface.pebbles.size(), 1, "nobody fetches any more")


func test_nobody_goes_far_for_one_nor_in_winter():
	surface.pebbles = [_place(30.0, 3.0)] as Array[Vector2]
	_tick(10.0)
	assert_true(world.living_ants().all(func(ant: Ant) -> bool: return ant.state != Ant.State.PAVING))
	surface.pebbles = [_place(9.0, 3.0)] as Array[Vector2]
	world.daytime.days = 3
	world.daytime.hour = 0.3
	_tick(20.0)
	assert_true(world.living_ants().all(func(ant: Ant) -> bool: return ant.state != Ant.State.PAVING))


func test_a_worker_with_something_more_urgent_drops_it():
	var ant := world.nest.ants[2]
	ant.state = Ant.State.IDLE
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = _place(12.0, 6.0)
	ant.carried = Ant.Carried.PEBBLE
	ant.state = Ant.State.FLEEING
	paving.update(world, 0.05, world._rng)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.pebbles.size(), 1)


# --- What they are good for ---------------------------------------------------------------------------------

func test_rain_takes_nothing_off_where_they_lie():
	surface.earth.lay_stones(hill)
	surface.earth.stones_hold = 1.0
	var bare := paving.bare_place(surface.entrances[0], surface)
	var held := surface.earth.height_at(hill)
	var open := surface.earth.height_at(bare)
	for i in range(8):
		surface.earth.wash(0.12, surface.entrances)
	assert_almost_eq(surface.earth.height_at(hill), held, held * 0.12)
	assert_lt(surface.earth.height_at(bare), open * 0.75)


func test_no_worm_digs_in_there():
	world.raids().send(world, world._rng)
	var loose := Vector2.INF
	for y in range(-6, 7):
		for x in range(-6, 7):
			if world.raids().is_loose(_place(x, y), world):
				loose = _place(x, y)
	assert_ne(loose, Vector2.INF, "somewhere on a bare hill one can")
	surface.earth.lay_stones(loose)
	assert_false(world.raids().is_loose(loose, world))
	world.weather().wet = 1.0
	assert_false(world.raids().is_loose(loose, world), "not even when it is wet")


func test_fresh_earth_buries_them():
	surface.earth.lay_stones(hill)
	surface.earth.pour(hill, 0.02, surface.entrances)
	assert_between(surface.earth.stones_at(hill), 0.3, 0.99, "a load hides a part of them")
	for i in range(14):
		surface.earth.pour(hill, 0.03, surface.entrances)
	assert_lt(surface.earth.stones_at(hill), 0.35, "then most of them")


func test_rain_washes_buried_ones_free_again():
	surface.earth.lay_stones(hill)
	for i in range(14):
		surface.earth.pour(hill, 0.03, surface.entrances)
	var buried := surface.earth.stones_at(hill)
	surface.earth.wash(0.05, surface.entrances)
	assert_gt(surface.earth.stones_at(hill), buried + 0.2)
	surface.earth.wash(0.1, surface.entrances)
	assert_eq(surface.earth.stones_at(hill), 1.0)
	var bare := paving.bare_place(surface.entrances[0], surface)
	assert_eq(surface.earth.stones_at(bare), 0.0, "but not where nobody has laid any")


func test_a_worm_that_breaks_through_tears_them_away():
	surface.earth.lay_stones(hill)
	surface.earth.tear(hill, 2.0)
	assert_eq(surface.earth.stones_at(hill), 0.0)
	surface.earth.wash(0.12, surface.entrances)
	assert_eq(surface.earth.stones_at(hill), 0.0, "for good")


# --- Where they come from -----------------------------------------------------------------------------------

func test_some_lie_about_at_the_beginning_always_in_the_same_places():
	tuning["paving"]["pebbles"] = 70
	_build()
	assert_between(surface.pebbles.size(), 40, 70)
	for pebble in surface.pebbles:
		assert_gte(pebble.distance_to(surface.entrances[0].place), Paving.FROM_ENTRANCE)
		assert_false(surface.has_root_at(pebble))
	var before := surface.pebbles.duplicate()
	_build()
	assert_eq(surface.pebbles, before)


func test_rain_washes_more_of_them_free():
	world.weather().begin(world, world._rng)
	_tick(80.0)
	assert_between(surface.pebbles.size() + _covered(), 5, 12)


# --- Yours ----------------------------------------------------------------------------------------------------

func test_yours_lays_one_with_the_button():
	var ant := world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = _place(12.0, 6.0)
	surface.pebbles = [ant.position + Vector2(0.2, 0.0)] as Array[Vector2]
	var handling := world.handling()
	assert_eq(handling.deed_for(ant, world), Handling.Deed.TAKE_PEBBLE)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.PEBBLE)
	world.tick(TickInput.new())  # The finger lifts.
	ant.bearing = (surface.entrances[0].place - hill).angle() + PI
	ant.position = hill - Vector2.from_angle(ant.bearing) * SceneSim.JAWS_AHEAD
	assert_eq(handling.deed_for(ant, world), Handling.Deed.PUT_DOWN_PEBBLE)
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.earth.stones_at(hill), 1.0)


func test_in_the_nest_it_lies_on_the_floor_and_can_be_taken_up_again():
	var ant := world.find_ant(world.possessed_id)
	ant.carried = Ant.Carried.PEBBLE
	paving.let_go(ant, world)
	assert_eq(world.nest.pebbles.size(), 1)
	assert_eq(world.nest.pebbles[0], world.nest.floor_below(world.nest.pebbles[0]))
	ant.position = world.nest.pebbles[0]
	assert_true(paving.has_one_at(ant.position, world.nest))
	paving.take(ant, world.nest)
	assert_eq(ant.carried, Ant.Carried.PEBBLE)
	assert_eq(world.nest.pebbles.size(), 0)


func test_without_the_section_there_are_none():
	tuning.erase("paving")
	_build()
	assert_eq(surface.pebbles.size(), 0)
	_tick(5.0)
	tuning["paving"] = {"pebbles": 30, "goes_every": 60.0, "fetches_from": 24.0, "washed_free": 10.0, "holds": 1.0, "buried_by": 0.15}
	assert_true(world.retune(tuning))
	assert_gt(surface.pebbles.size(), 15, "a colony from before gets some")


func test_they_are_kept():
	surface.earth.lay_stones(hill)
	surface.pebbles = [_place(9.0, 3.0), _place(10.0, 4.0)] as Array[Vector2]
	_tick(6.0)
	var again := WorldState.give_back(WorldState.keep(world))
	for i in range(200):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.surface.pebbles, surface.pebbles)
	assert_eq(again.surface.earth.stones, surface.earth.stones)
	assert_eq(again.surface.ants.map(func(ant: Ant) -> Vector2: return ant.position), surface.ants.map(func(ant: Ant) -> Vector2: return ant.position))
