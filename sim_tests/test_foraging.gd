extends GutTest
# Foraging tests (DESIGN.md §6.3, §7.3): workers that search open ground, pick up
# food and find their way home.

const DT := 0.05  # one tick at 20 Hz
# Round numbers: 2 tiles per second, half of that when carrying.
const MOVEMENT_TUNING := {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
	"step_across_reach": 1.0, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0}
# One source, far from the entrance in the middle, at (50, 30).
const SURFACE_TUNING := {"width_tiles": 100, "height_tiles": 60, "food_source_count": 1, "food_per_source": 3,
	"food_respawn_interval": 1000.0, "food_distance_min": 20.0}
const TUNING := {"stride": 1.0, "wander_noise": 0.6, "search_time": 100.0, "food_sight": 3.0, "food_reach": 1.0}
const PHEROMONE_TUNING := {"diffusion_rate": 0.0, "forage_half_life": 1e9, "ai_trail_strength": 2.0}

var rng: Rng
var movement: Movement
var surface: SurfaceSim
var foraging: Foraging


func before_each():
	rng = Rng.new(8471)
	movement = Movement.from_dict(MOVEMENT_TUNING, TERRAIN_TUNING)
	surface = SurfaceSim.from_dict(SURFACE_TUNING, 0.6, rng)
	surface.forage_scent = PheromoneField.from_dict(Vector2i(100, 60), PackedByteArray(), PHEROMONE_TUNING)
	foraging = Foraging.from_dict(TUNING, PHEROMONE_TUNING)


# An ant that has just come out to look for food.
func _forager() -> Ant:
	var ant := Ant.new(surface.ants.size())
	ant.state = Ant.State.FORAGING
	foraging.set_out(ant, surface, rng)
	surface.add_ant(ant)
	return ant


func _run(seconds: float) -> Array[Ant]:
	var home: Array[Ant] = []
	for i in range(roundi(seconds / DT)):
		home.append_array(surface.update_ants(movement, foraging, DT, rng))
	return home


func test_ants_come_out_at_the_edge_of_the_entrance_facing_every_way():
	var sum := Vector2.ZERO
	for i in range(200):
		var ant := _forager()
		assert_almost_eq(ant.position.distance_to(surface.entrance), 0.6, 1e-4)
		assert_almost_eq(Vector2.from_angle(ant.bearing).dot((ant.position - surface.entrance).normalized()), 1.0, 1e-4,
			"straight away from it")
		sum += Vector2.from_angle(ant.bearing)
	assert_lt(sum.length() / 200.0, 0.15, "no way more than another")


func test_a_searching_ant_wanders_and_covers_ground():
	surface.sources[0].crumbs = 0
	var furthest := 0.0
	var turned := 0.0
	var ant := _forager()
	for i in range(roundi(40.0 / DT)):
		var before := ant.position
		var bearing := ant.bearing
		_run(DT)
		assert_almost_eq(ant.position.distance_to(before), 2.0 * DT, 1e-4, "2 tiles per second, all the time")
		turned += absf(angle_difference(bearing, ant.bearing))
		furthest = maxf(furthest, ant.position.distance_to(surface.entrance))
	assert_gt(furthest, 15.0, "of the 80 tiles it has walked")
	assert_gt(turned, PI, "and not in a straight line")


func test_ants_stay_on_the_map():
	surface.sources[0].crumbs = 0
	for i in range(20):
		var ant := _forager()
		ant.position = Vector2(rng.float_between(0.0, 100.0), rng.float_between(0.0, 60.0))
	var at_the_edge := 0
	var steps := 0
	for i in range(roundi(45.0 / DT)):
		_run(DT)
		for ant in surface.ants:
			steps += 1
			assert_true(Rect2(0, 0, 100, 60).has_point(ant.position) or ant.position.x == 100.0 or ant.position.y == 60.0)
			if ant.position.x in [0.0, 100.0] or ant.position.y in [0.0, 60.0]:
				at_the_edge += 1
	assert_lt(at_the_edge, steps / 50, "they turn away from the edge rather than walk along it")


func test_an_ant_goes_to_food_it_sees_and_takes_one_crumb():
	surface.sources[0].position = Vector2(80, 30)
	var ant := _forager()
	ant.position = Vector2(77.2, 30.5)
	ant.bearing = PI / 2.0
	_run(2.0)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(ant.state, Ant.State.RETURNING)
	assert_eq(surface.sources[0].crumbs, 2)
	assert_lt(ant.position.x, 79.5, "from the near side")


func test_an_ant_does_not_see_food_further_off():
	surface.sources[0].position = Vector2(80, 30)
	foraging.wander_noise = 0.0
	var ant := _forager()
	ant.position = Vector2(76.0, 26.9)
	ant.bearing = 0.0
	ant.wanted_bearing = 0.0
	_run(5.0)
	assert_almost_eq(ant.position, Vector2(86.0, 26.9), Vector2(1e-2, 1e-2), "3.1 tiles away at the nearest, and it walks past")
	assert_eq(surface.sources[0].crumbs, 3)


func test_an_ant_carries_food_straight_home_at_half_speed():
	surface.sources[0].position = Vector2(80, 30)
	var ant := _forager()
	ant.position = Vector2(79.5, 30.0)
	_run(DT)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(_run(28.0).size(), 0, "29 tiles at 1 tile per second")
	assert_almost_eq(ant.position.y, 30.0, 0.5)
	# It stays there for World to take it in, and is named on every tick till then.
	assert_has(_run(1.5), ant)


func test_an_ant_lays_a_trail_all_the_way_home_but_only_with_food():
	surface.sources[0].position = Vector2(70, 30)
	var ant := _forager()
	ant.position = Vector2(65.0, 30.0)
	ant.bearing = 0.0
	ant.wanted_bearing = 0.0
	_run(1.0)
	assert_eq(surface.forage_scent.total(), 0.0, "none on the way there")
	_run(2.0)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	while ant.position.x > 51.0:
		_run(DT)
	for x: float in [55.0, 58.3, 61.5, 64.0]:
		assert_almost_eq(surface.forage_scent.at(Vector2(x, 30.0)), 1.0, 0.1,
			"2 on every tile, half of it on each side of the line between two rows, at x = %s" % x)
	assert_eq(surface.forage_scent.at(Vector2(72, 30)), 0.0)
	var laid := surface.forage_scent.total()
	ant.carried = Ant.Carried.NOTHING
	ant.position = Vector2(65.0, 40.0)
	_run(3.0)
	assert_almost_eq(surface.forage_scent.total(), laid, 1e-3, "an ant that comes home empty lays none")


func test_an_ant_that_finds_nothing_gives_up_and_goes_home():
	surface.sources[0].crumbs = 0
	for i in range(30):
		_forager()
	_run(49.0)
	for ant in surface.ants:
		assert_eq(ant.state, Ant.State.FORAGING, "50 seconds at least")
	_run(102.0)
	for ant in surface.ants:
		assert_eq(ant.state, Ant.State.RETURNING, "and 150 at most")
		assert_eq(ant.carried, Ant.Carried.NOTHING)


func test_missing_and_impossible_values_are_rejected():
	var tuning := TUNING.duplicate()
	tuning.erase("food_sight")
	assert_null(Foraging.from_dict(tuning, PHEROMONE_TUNING))
	assert_push_error("missing \"food_sight\"")
	assert_null(Foraging.from_dict(TUNING.merged({"stride": 0.0}, true), PHEROMONE_TUNING))
	assert_push_error("stride must be above 0")
	assert_null(Foraging.from_dict(TUNING, {"ai_trail_strength": -1.0}))
	assert_push_error("ai_trail_strength must not be negative")
