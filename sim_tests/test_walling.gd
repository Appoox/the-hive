extends GutTest
# Walls of earth, and places that are filled up (DESIGN.md §4.6).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# A wide shaft that the tests dig straight down from the top chamber, whose floor is at 5.4: this is on its left wall, half way down.
const WIDE_X := 41.0
const HALF_WAY := 11.0

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 5000.0}, true)
	tuning.erase("foods")
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)


# A shaft so many tiles wide below the far end of the top chamber, down to 18.
func _dig_wide(width: float) -> void:
	for y in range(40):
		for x in range(int(width * 4) + 1):
			nest.terrain.hollow_out(Vector2(WIDE_X - width / 2.0 + 0.4 + (width - 0.8) * x / (width * 4), 4.6 + y * 0.34), 0.4)
	for x in range(20):
		nest.terrain.hollow_out(Vector2(36.0 + x * 0.3, 4.7), 0.7)
	for i in range(60):
		world.tick(TickInput.new())


func _put(at: Vector2, faces_up := true) -> void:
	world.movement().place(ant, nest.terrain, at)
	var along := Vector2(-ant.normal.y, ant.normal.x)
	ant.facing_sign = 1 if (along.y < 0.0) == faces_up else -1
	ant.heading = 0.0 if ant.facing_sign > 0 else PI


func _load(cells := 102) -> void:
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = cells
	ant.load_clay = 0


# How wide the shaft is at this depth, in tiles.
func _width_at(y: float) -> float:
	var open := 0
	for x in range(nest.terrain.width):
		var cell := Vector2i(x, int(y * nest.terrain.cells_per_tile))
		if absf(nest.terrain.cell_centre(cell).x - WIDE_X) < 6.0 and not nest.terrain.is_solid(cell):
			open += 1
	return float(open) / nest.terrain.cells_per_tile


func _tick(seconds: float, holds := false, way := Vector2.ZERO) -> void:
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new(way)
		input.act = holds
		world.tick(input)


# Everybody but the player's ant is out of the way.
func _alone() -> void:
	for other: Ant in nest.ants.duplicate():
		if other != ant:
			nest.ants.erase(other)


func _is_joined(a: Vector2, b: Vector2) -> bool:
	return nest.terrain.tiles_joined_to(a)[floori(b.y) * nest.terrain.width_tiles() + floori(b.x)] == 1


func test_running_along_a_wall_with_the_button_held_makes_it_thicker():
	_dig_wide(4.0)
	_alone()
	var before := _width_at(HALF_WAY - 1.0)
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.5), false)
	_load()
	assert_eq(world.deed(), Handling.Deed.BUILD_WALL)
	_tick(2.0, true, Vector2.DOWN)
	assert_almost_eq(before - _width_at(HALF_WAY - 1.0), 0.25, 0.13, "by one layer")
	assert_lt(ant.load_cells, 102)
	assert_true(ant.has_built)


func test_it_uses_up_as_much_earth_as_there_is_in_the_wall():
	_dig_wide(4.0)
	_alone()
	var open := nest.terrain.open_area()
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.5), false)
	_load()
	_tick(2.0, true, Vector2.DOWN)
	assert_almost_eq((open - nest.terrain.open_area()) * 64.0, 102.0 - ant.load_cells, 0.01)


func test_a_tap_puts_the_load_down():
	_dig_wide(4.0)
	_alone()
	_put(Vector2(WIDE_X - 2.0, HALF_WAY), false)
	_load()
	_tick(0.2, true)
	assert_eq(ant.carried, Ant.Carried.SPOIL, "not before the finger lifts")
	_tick(0.1)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_true(nest.has_dirt_near(ant.position, 2.0))


func test_nobody_can_wall_a_tunnel_up_like_that():
	_dig_wide(1.6)
	_alone()
	for i in range(12):
		_put(Vector2(WIDE_X - 0.7, HALF_WAY - 3.0), false)
		_load()
		_tick(2.5, true, Vector2.DOWN)
	assert_gt(_width_at(HALF_WAY - 1.0), 0.85, "so much stays open")
	assert_true(_is_joined(Vector2(WIDE_X, 6.0), Vector2(WIDE_X, 16.0)))


func test_nothing_is_built_near_the_top_or_over_larvae():
	_put(Vector2(28.4, 0.8), false)
	_load()
	assert_ne(world.deed(), Handling.Deed.BUILD_WALL)
	var larva := world.colony.larvae[0]
	assert_true(world.walling()._is_taken(larva.place, world))
	assert_true(world.walling()._is_taken(nest.queen.place, world))
	assert_false(world.walling()._is_taken(Vector2(30.0, 10.6), world))


func test_workers_go_on_where_the_tunnel_is_too_wide():
	_dig_wide(4.0)
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.0), false)
	_load()
	_tick(1.2, true, Vector2.DOWN)
	_tick(0.1)
	assert_gt(nest.sites.size(), 0)
	assert_true(nest.sites[0].is_begun)
	assert_false(nest.sites[0].is_fill)
	var there := nest.sites[0].root.y
	_until_done(240.0)
	assert_almost_eq(_width_at(there), world.walling().wall_until, 0.3)
	assert_lt(_width_at(there), world._closing.tunnel_width_max + 0.05, "so that it can be closed now")


func test_in_a_tunnel_of_the_usual_width_they_do_not():
	_dig_wide(1.9)
	_alone()
	_put(Vector2(WIDE_X - 0.9, HALF_WAY - 2.0), false)
	_load()
	_tick(1.2, true, Vector2.DOWN)
	assert_true(ant.has_built)
	assert_true(nest.sites.is_empty())


func test_three_loads_in_one_place_close_a_tunnel_of_any_width():
	_dig_wide(5.0)
	_alone()
	for i in range(3):
		_put(Vector2(WIDE_X - 2.5, HALF_WAY), false)
		_load(110)
		assert_eq(world.handling().laid_here(Handling.Deed.PUT_DOWN_DIRT, ant, world), i if i > 0 else -1)
		_tick(0.1, true)
		_tick(0.1)
	assert_eq(nest.sites.size(), 1)
	assert_true(nest.sites[0].is_begun and nest.sites[0].is_fill)
	assert_true(_is_joined(Vector2(WIDE_X, 6.0), Vector2(WIDE_X, 16.0)), "there is still a way through")
	for i in range(8):
		if nest.sites.is_empty():
			break
		_put(Vector2(WIDE_X - 2.5, HALF_WAY - 1.5), false)
		_load(110)
		_tick(0.1, true)
		_tick(0.6)
	assert_true(nest.sites.is_empty())
	assert_false(_is_joined(Vector2(WIDE_X, 6.0), Vector2(WIDE_X, 16.0)), "and now there is none")
	assert_true(nest.plugs.is_empty(), "and nobody digs it open again, because nobody needs what is behind it")


func test_workers_bring_what_is_lacking():
	_dig_wide(3.6)
	for i in range(3):
		_put(Vector2(WIDE_X - 1.8, HALF_WAY), false)
		_load(60)
		_tick(0.1, true)
		_tick(0.1)
	_put(Vector2(36.0, 5.3))
	_until_done(120.0)
	assert_false(_is_joined(Vector2(WIDE_X, 6.0), Vector2(WIDE_X, 16.0)))
	for other in nest.ants:
		assert_true(_is_joined(nest.nursery, NestSim.nose_of(other)), "nobody is walled in: %s" % NestSim.nose_of(other))


func test_two_loads_are_left_alone_and_then_carried_away():
	_dig_wide(3.6)
	for i in range(2):
		_put(Vector2(WIDE_X - 1.8, HALF_WAY), false)
		_load(60)
		_tick(0.1, true)
		_tick(0.1)
	assert_false(nest.sites[0].is_begun)
	assert_false(nest.has_dirt_to_fetch())
	assert_eq(world.hauling().loads_in(nest), 0)
	nest.sites[0].left_alone = 0.1
	_tick(1.0)
	assert_true(nest.sites.is_empty())
	assert_true(nest.has_dirt_to_fetch())


func test_whoever_is_behind_it_comes_out_first():
	_dig_wide(3.0)
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	world.movement().place(other, nest.terrain, Vector2(WIDE_X + 1.5, 16.0))
	other.state = Ant.State.IDLE
	for i in range(5):
		_put(Vector2(WIDE_X - 1.5, HALF_WAY), false)
		_load(110)
		_tick(0.1, true)
		_tick(0.1)
	assert_true(_is_joined(nest.nursery, NestSim.nose_of(other)), "not while she is down there")
	_tick(10.0)
	assert_eq(nest.sites.size(), 1, "nor while your ant stands in there")
	_put(Vector2(35.0, 5.3))
	_until_done(60.0)
	assert_true(other.scene_id != nest.id or _is_joined(nest.nursery, NestSim.nose_of(other)))


func test_if_it_cuts_off_the_brood_they_dig_it_open_again():
	_alone()
	nest.terrain.hollow_out(Vector2(30.3, 11.4), 1.3)
	_tick(1.0)
	for i in range(5):
		if not nest.plugs.is_empty():
			break
		_put(Vector2(29.2, 11.4), true)
		_load(110)
		_tick(0.1, true)
		_tick(0.6)
	assert_eq(nest.plugs.size(), 1)


func test_what_lies_there_moves_aside():
	_dig_wide(3.6)
	_alone()
	var place := Vector2(WIDE_X - 1.8, HALF_WAY)
	nest.lying.crumbs.append(place + Vector2(0.3, 0.0))
	nest.lying.kinds.append(0)
	nest.lying.ages.append(0.0)
	nest.lying.yours.append(0)
	nest.lying.meat.append(place + Vector2(0.4, 0.2))
	for i in range(3):
		_put(place, false)
		_load(110)
		_tick(0.1, true)
		_tick(0.1)
	for lies: Vector2 in [nest.lying.crumbs[-1], nest.lying.meat[-1]]:
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(lies - Vector2(0.0, 0.2))), "it lies free at %s" % lies)


func test_whoever_digs_there_gives_it_up():
	_dig_wide(4.0)
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.0), false)
	_load()
	_tick(1.2, true, Vector2.DOWN)
	assert_gt(nest.sites.size(), 0)
	nest.sites.resize(1)
	ant.is_steered = true
	nest._dug(ant, nest.sites[0].root, nest.terrain.apply_bite(nest.sites[0].root, 0.5, INF), [] as Array[SimEvent])
	assert_true(nest.sites.is_empty())


func test_if_there_is_no_earth_they_dig_some():
	tuning["nestwork"]["dig_chance"] = 1.0
	_build()
	_dig_wide(4.0)
	nest.spoil.clear()
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.0), false)
	_load(30)
	_tick(1.2, true, Vector2.DOWN)
	_tick(0.6)
	assert_true(nest.needs_earth)
	_until_done(600.0, false)
	assert_false(nest.needs_earth)


func test_it_is_kept():
	_dig_wide(4.0)
	_put(Vector2(WIDE_X - 2.0, HALF_WAY - 2.0), false)
	_load()
	_tick(1.2, true, Vector2.DOWN)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.sites.size(), nest.sites.size())
	assert_eq(again.nest.sites[0].root, nest.sites[0].root)


func test_without_a_section_nobody_builds():
	tuning.erase("walling")
	_build()
	_dig_wide(4.0)
	_alone()
	_put(Vector2(WIDE_X - 2.0, HALF_WAY), false)
	_load()
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_DIRT)
	_tick(0.1, true)
	assert_true(nest.sites.is_empty())
	assert_eq(ant.carried, Ant.Carried.NOTHING)


# Until nothing is being built any more. Whoever is idle gets a load, unless they are to find some themselves. Nobody gets hungry.
func _until_done(seconds: float, gives := true) -> void:
	var i := 0
	while not nest.sites.is_empty() and i < seconds * 20:
		for one in world.living_ants():
			one.reserve = one.full_reserve
			if gives and one != ant and one.caste == Ant.Caste.WORKER and one.state == Ant.State.IDLE and one.scene_id == nest.id and one.carried == Ant.Carried.NOTHING and one.position.x < 36.0:
				one.state = Ant.State.HAULING_SPOIL
				one.carried = Ant.Carried.SPOIL
				one.load_cells = 32
				one.load_clay = 0
		world.tick(TickInput.new())
		i += 1
	assert_true(nest.sites.is_empty(), "after %.0f s" % (i / 20.0))
