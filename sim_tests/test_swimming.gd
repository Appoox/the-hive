extends GutTest
# Ants in deep water in the nest (sim/swimming.gd, DESIGN.md §10.5): they float, paddle and climb out, and carry larvae on a raft.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var terrain: Terrain


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 900, "starting_larvae": 0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["weather"].merge({"first_rain": 1e9, "seeps": 0.0, "drowns_in": 10.0}, true)
	tuning["swimming"].merge({"deep": 0.35, "rises": 1.6, "paddles": 0.9, "raft_holds": 3.0}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	terrain = nest.terrain


func _tick(seconds: float, input := TickInput.away()) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(input)


# Fills the lowest chamber until the water stands so high above the floor of the nursery, in tiles. Returns where its top is.
func _flood(high: float) -> float:
	var on_floor := nest.floor_below(nest.nursery)
	var water := terrain.water if terrain.water != null else Water.new(terrain.width * terrain.height)
	terrain.water = water
	for i in range(4000):
		if terrain.is_wet(terrain.cell_at(on_floor - Vector2(0.0, high - 0.07))):
			break
		water.run_in(terrain, nest.entrances[0], 0.2)
		water.let_rest(terrain)
	assert_true(terrain.is_wet(terrain.cell_at(on_floor - Vector2(0.0, high - 0.07))), "the nursery is flooded")
	return on_floor.y - high


# So many workers on the floor of the nursery, side by side, that have nothing to do. Everybody else is far up.
func _in_nursery(count: int) -> Array[Ant]:
	var there: Array[Ant] = []
	for ant in nest.ants:
		if ant.caste == Ant.Caste.WORKER and there.size() < count and ant.id != world.possessed_id:
			world.movement().place(ant, terrain, nest.floor_below(nest.nursery + Vector2(-1.0 + there.size() * 0.5, 0.0)))
			there.append(ant)
		else:
			world.movement().place(ant, terrain, Vector2(nest.entrances[0].x, 1.5))
		ant.reserve = ant.full_reserve
		ant.rest_left = 1e6
	return there


func _larvae(count: int) -> Array[Colony.Larva]:
	for i in range(count):
		var larva := Colony.Larva.new(900 + i)
		larva.growth = 60.0
		larva.fed_for = 1e6
		larva.place = nest.floor_below(nest.nursery + Vector2(-1.2 + i * 0.4, 0.0))
		world.colony.larvae.append(larva)
	return world.colony.larvae


func test_an_ant_in_deep_water_comes_up_and_floats():
	var ant := _in_nursery(1)[0]
	var top := _flood(0.9)
	_tick(0.1)
	assert_true(ant.afloat)
	_tick(1.0)
	assert_almost_eq(ant.position.y, top, 0.14, "at the top of the water, but for a row of cells")
	assert_almost_eq(ant.display_normal, Vector2.UP, Vector2(0.2, 0.2), "and level")


func test_in_shallow_water_it_walks_as_before():
	var ant := _in_nursery(1)[0]
	_flood(0.25)
	_tick(2.0)
	assert_false(ant.afloat)
	assert_true(ant.is_on_surface())


func test_it_paddles_to_the_wall_and_climbs_out():
	var ant := _in_nursery(1)[0]
	var top := _flood(0.9)
	var after := 0.0
	_tick(0.5)
	assert_true(ant.afloat)
	while ant.afloat and after < 30.0:
		_tick(0.5)
		after += 0.5
	assert_false(ant.afloat, "it is out after %.1f seconds" % after)
	assert_true(ant.is_on_surface())
	assert_lt(ant.position.y, top + 0.05, "and above the water")


func test_the_players_ant_paddles_by_the_thumb_and_climbs_out_where_that_points():
	var ant := world.find_ant(world.possessed_id)
	_in_nursery(0)
	world.movement().place(ant, terrain, nest.floor_below(nest.nursery))
	_flood(0.9)
	_tick(1.0, TickInput.new())
	assert_true(ant.afloat)
	var before := ant.position
	_tick(1.0, TickInput.new())
	assert_almost_eq(ant.position.x, before.x, 0.05, "nobody moves it")
	_tick(1.0, TickInput.new(Vector2.RIGHT))
	assert_almost_eq(ant.position.x - before.x, 0.9, 0.2, "it paddles")
	var after := 0.0
	while ant.afloat and after < 20.0:
		_tick(0.25, TickInput.new(Vector2.RIGHT))
		after += 0.25
	assert_false(ant.afloat, "out at the wall that the thumb points to")
	assert_true(ant.is_on_surface())


func test_larvae_float_on_ants_that_hold_on_to_each_other_and_do_not_drown():
	var ants := _in_nursery(3)
	var larvae := _larvae(6)
	var top := _flood(0.9)
	_tick(25.0)
	assert_eq(world.colony.larvae.size(), 6, "nobody has drowned")
	for larva in larvae:
		if larva.scene_id == nest.id and not larva.is_carried and larva.afloat:
			assert_between(larva.place.y, top, top + 0.35, "at the bottom of the raft, half in the water")
	# Those that nobody has taken off it yet.
	var afloat := larvae.filter(func(larva: Colony.Larva) -> bool: return larva.afloat)
	if not afloat.is_empty():
		for ant in ants:
			assert_true(ant.afloat, "they hold on")
			assert_lt(absf(ant.position.x - (afloat[0] as Colony.Larva).place.x), 3.0, "all together")


func test_each_ant_carries_only_so_many():
	tuning["swimming"]["raft_holds"] = 1.0
	_build()
	_in_nursery(2)
	_larvae(5)
	_flood(0.9)
	_tick(2.0)
	assert_eq(world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.afloat).size(), 2)


func test_without_ants_they_drown():
	tuning["colony"]["soldiers_help_below"] = 0.0
	_build()
	_in_nursery(0)
	_larvae(4)
	_flood(0.9)
	# And only soldiers are there, who do not come for larvae.
	for ant: Ant in nest.ants.duplicate():
		if ant.caste == Ant.Caste.WORKER:
			nest.ants.erase(ant)
	_tick(12.0)
	assert_eq(world.colony.larvae.size(), 0)


# A worker that comes for them holds them all until somebody takes them off it.
func test_one_worker_saves_three_larvae():
	_in_nursery(0)
	_larvae(4)
	_flood(0.9)
	for ant: Ant in nest.ants.duplicate():
		if ant.caste == Ant.Caste.WORKER and ant.id != world.possessed_id:
			nest.ants.erase(ant)
	_tick(20.0)
	assert_eq(world.colony.larvae.size(), 4, "one in its jaws, and three below its feet")


func test_when_the_water_is_gone_everybody_stands_on_the_ground_again():
	var ants := _in_nursery(3)
	var larvae := _larvae(4)
	_flood(0.9)
	_tick(3.0)
	for ant in ants:
		assert_true(ant.afloat)
	terrain.water.cells.fill(0)
	terrain.water.count = 0
	_tick(2.0)
	for ant in ants:
		assert_false(ant.afloat)
		assert_true(ant.is_on_surface() or ant.crossing)
	for larva in larvae:
		assert_false(larva.afloat)
		if not larva.is_carried:
			assert_true(terrain.is_solid(terrain.cell_at(larva.place + Vector2(0.0, 0.1))), "on the floor")


func test_the_queen_floats_too():
	_in_nursery(0)
	assert_eq(nest.queen.lift, 0.0)
	_flood(0.9)
	_tick(2.0)
	assert_between(nest.queen.lift, 0.55, 0.9, "with her legs in the water")
	terrain.water.cells.fill(0)
	terrain.water.count = 0
	_tick(2.0)
	assert_eq(nest.queen.lift, 0.0)


func test_it_is_kept_and_without_the_section_everybody_walks_under_water():
	var ant := _in_nursery(1)[0]
	_flood(0.9)
	_tick(1.0)
	var kept := WorldState.give_back(WorldState.keep(world))
	assert_not_null(kept)
	assert_true(kept.find_ant(ant.id).afloat)
	assert_false(Swimming.is_tuning_valid({"deep": 1.0}))
	assert_push_error("missing")
	tuning.erase("swimming")
	_build()
	ant = _in_nursery(1)[0]
	_flood(0.9)
	_tick(1.0)
	assert_false(ant.afloat)
	assert_true(ant.is_in_water)
