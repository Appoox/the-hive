extends GutTest
# Foraging tests (DESIGN.md §6.3, §7.3): idle ants in the nest, what makes a worker go
# out, ants that search open ground or follow a trail on it, pick up food and find
# their way home.

const DT := 0.05  # one tick at 20 Hz
# Round numbers: 2 tiles per second, half of that when carrying.
const MOVEMENT_TUNING := {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
	"step_across_reach": 1.0, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0, "stroke_dig_time": 0.4}
# One source, far from the entrance in the middle, at (50, 30).
const SURFACE_TUNING := {"width_tiles": 100, "height_tiles": 60, "food_source_count": 1, "food_per_source": 3,
	"food_respawn_interval": 1000.0, "food_distance_min": 20.0, "food_smell_reach": 0.01, "food_smell_near": 3.0, "food_smell_widening": 0.0, "wind_turn_interval": 1e9, "wind_turn_deg": 0.0,
	"food_per_source_far": 3, "stone_count": 0, "stone_radius_min": 1.0, "stone_radius_max": 2.0, "twig_count": 0,
	"twig_length_min": 5.0, "twig_length_max": 10.0, "twig_radius": 0.3, "earth_steepness": 0.6}
const TUNING := {"idle_walk": 4.0, "idle_rest": 2.0, "idle_speed_mult": 0.5, "scout_chance": 0.0, "join_scent": 10.0,
	"discouraged_time": 60.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
	"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0, "wander_noise": 0.3, "search_time": 100.0, "food_reach": 1.0,
	"granary_reach": 1.0, "take_reach": 1.0, "go_on_reach": 3.0}
# Nobody works in the nest.
const NESTWORK_TUNING := {"spoil_load": 0.25, "spoil_haul_time": 1.0, "haul_chance": 0.0, "heap_spread": 0.1, "heap_share": 0.0, "room_per_ant": 0.01,
	"worker_dig_speed": 0.5, "dig_chance": 0.0, "chamber_width_max": 12.0, "chamber_spacing": 4.4, "close_time": 1.0, "tunnel_width_max": 1.45, "tunnel_width_most": 3.0, "scrape_rate": 1.0, "dirt_reach": 4.0, "player_load": 0.5, "plug_radius": 0.85}
const PHEROMONE_TUNING := {"diffusion_rate": 0.0, "forage_half_life": 1e9, "forage_half_life_in_nest": 1e9, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 2.0,
	"player_trail_strength": 10.0, "gradient_sample_radius": 2.0}
# 20 x 4 tiles: one tunnel 1 tile wide right across, its floor at y = 2.5.
const NEST_MAP := {"width_tiles": 20, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[-2, 2], [22, 2]]}]}

var rng: Rng
var movement: Movement
var surface: SurfaceSim
var foraging: Foraging
var hauling: Hauling
var digging: Digging
var nest: NestSim


func before_each():
	rng = Rng.new(8471)
	movement = Movement.from_dict(MOVEMENT_TUNING, TERRAIN_TUNING)
	var entrance := Entrance.new(0, 10.0)
	entrance.radius = 0.6
	surface = SurfaceSim.from_dict(SURFACE_TUNING, [entrance], rng)
	surface.forage_scent = PheromoneField.from_dict(Vector2i(100, 60), PackedByteArray(), PHEROMONE_TUNING)
	foraging = Foraging.from_dict(TUNING, PHEROMONE_TUNING)
	hauling = Hauling.from_dict(NESTWORK_TUNING, {"cells_per_tile": 8})
	digging = Digging.from_dict(NESTWORK_TUNING)
	nest = NestSim.new(Terrain.from_dict(NEST_MAP, TERRAIN_TUNING))
	# Nothing opens the top of that ground. It does as well for the way out to end at the
	# wall below.
	nest.entrances = surface.entrances
	entrance.way = DistanceField.to(nest.terrain, Vector2(10.0, 1.5), 1.0, 0.0)
	nest.forage_scent = PheromoneField.from_dict(Vector2i(20, 4), nest.terrain.open_tiles, PHEROMONE_TUNING)


# An idle ant in the nest that has eaten its fill.
func _idler(caste := Ant.Caste.WORKER, x := 10.0) -> Ant:
	var ant := Ant.new(nest.ants.size())
	ant.caste = caste
	ant.reserve = 100.0
	ant.full_reserve = 100.0
	movement.place(ant, nest.terrain, Vector2(x, 2.4))
	nest.add_ant(ant)
	return ant


# Lets every idle ant in the nest live for `seconds`.
func _idle(seconds: float) -> void:
	for i in range(roundi(seconds / DT)):
		for ant in nest.ants:
			if ant.state == Ant.State.IDLE:
				foraging.idle(ant, nest, movement, hauling, digging, DT, rng)


func _gone_out() -> Array[Ant]:
	return nest.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.FORAGING)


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
		home.append_array(surface.update_ants(movement, foraging, hauling, DT, rng, []))
	return home


# A trail of this strength from (90, 30) straight to the entrance at (50, 30), with
# plenty of food at its end.
func _lay_trail(strength: float) -> void:
	surface.sources[0].position = Vector2(90, 30)
	surface.sources[0].crumbs = 10000
	for x in range(51, 90):
		surface.forage_scent.lay(Vector2(x, 30.0), strength)


# How many of `count` ants that come out find the food in `seconds`.
func _finders(count: int, seconds: float) -> int:
	var before := surface.crumbs_left()
	for i in range(count):
		_forager()
	_run(seconds)
	return before - surface.crumbs_left()


# --- Idle in the nest -----------------------------------------------------------

func test_an_idle_ant_wanders_and_rests_by_turns():
	var ant := _idler()
	var moving := 0
	var resting := 0
	var starts := 0
	var was_moving := false
	var furthest := 0.0
	for i in range(roundi(200.0 / DT)):
		var before := ant.position
		_idle(DT)
		var walked := ant.position.distance_to(before)
		assert_lte(walked, 1.0 * DT + 1e-4, "half its speed at most")
		assert_almost_eq(Surface.nearest(nest.terrain, ant.position)["distance"], 0.0, 1e-3)
		if walked > 0.0:
			moving += 1
			starts += 0 if was_moving else 1
		else:
			resting += 1
		was_moving = walked > 0.0
		furthest = maxf(furthest, absf(ant.position.x - 10.0))
	assert_between(moving, 1200, 3200, "of 4000 ticks: 4 seconds on its way for every 2 of rest")
	assert_gt(resting, 600)
	assert_gt(starts, 12)
	assert_gt(furthest, 2.0)
	assert_eq(ant.state, Ant.State.IDLE, "nothing makes it go out")


func test_an_idle_ant_turns_round_at_the_rim_of_an_opening():
	nest = NestSim.new(Terrain.from_dict({"width_tiles": 6, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[3, -2], [3, 3]]}]},
		TERRAIN_TUNING))
	nest.forage_scent = PheromoneField.from_dict(Vector2i(6, 4), nest.terrain.open_tiles, PHEROMONE_TUNING)
	var ant := _idler(Ant.Caste.WORKER, 2.5)
	var visits := 0
	var pushing := 0
	var longest_push := 0
	var after_it := 0.0
	for i in range(roundi(300.0 / DT)):
		_idle(DT)
		if ant.position.y < 0.13:
			visits += 1 if pushing == 0 else 0
			pushing += 1 if ant.rest_left <= 0.0 else 0
			after_it = 0.0
		else:
			pushing = 0
		longest_push = maxi(longest_push, pushing)
		after_it = maxf(after_it, ant.position.y)
	assert_gt(visits, 0, "it got there")
	# Turning round takes a third of a second.
	assert_lt(longest_push, 12, "and did not go on pushing against the end")
	assert_gt(after_it, 1.0, "but came back down")


func test_an_idle_worker_goes_to_where_it_smells_more():
	# Scent on the right half of the tunnel only.
	for x in range(12, 20):
		nest.forage_scent.lay(Vector2(x + 0.5, 2.0), 1.0)
	foraging.join_scent = 1e6
	var there := {Ant.Caste.WORKER: 0, Ant.Caste.SOLDIER: 0}
	for i in range(80):
		_idler(Ant.Caste.WORKER if i % 2 == 0 else Ant.Caste.SOLDIER)
	for ant in nest.ants:
		ant.rest_left = DT
	_idle(4.0)
	for ant in nest.ants:
		if ant.position.x > 10.0:
			there[ant.caste] += 1
	assert_gt(there[Ant.Caste.WORKER], 33, "of 40 workers")
	assert_between(there[Ant.Caste.SOLDIER], 8, 32, "of 40 soldiers, who do not care")


# --- Going out --------------------------------------------------------------------

func test_a_worker_goes_out_when_it_comes_across_a_trail_but_no_soldier():
	for x in range(12, 14):
		nest.forage_scent.lay(Vector2(x + 0.5, 2.0), 30.0)
	for i in range(20):
		_idler(Ant.Caste.WORKER if i < 10 else Ant.Caste.SOLDIER, 13.0)
		_idler(Ant.Caste.WORKER, 1.0)
	_idle(6.0)
	var gone := _gone_out()
	assert_between(gone.size(), 7, 10, "of the 10 workers beside it")
	for ant in gone:
		assert_eq(ant.caste, Ant.Caste.WORKER)
		assert_gt(ant.position.x, 8.0)
		assert_false(ant.is_scouting, "to follow it")


func test_the_stronger_a_trail_the_more_workers_it_draws():
	# At join_scent every other sniff.
	for strength: Array in [[2.0, 0, 40], [10.0, 80, 120], [50.0, 180, 200]]:
		before_each()
		for y in [1.5, 2.5]:
			nest.forage_scent.lay(Vector2(10.5, y), strength[0])
		var joined := 0
		for i in range(200):
			var ant := _idler(Ant.Caste.WORKER, 10.5)
			joined += 1 if foraging._joins(ant, nest, rng) else 0
		assert_between(joined, strength[1], strength[2], "of 200 at a scent of %s" % strength[0])


func test_few_workers_go_out_to_scout():
	foraging.scout_chance = 0.1
	for i in range(100):
		_idler(Ant.Caste.WORKER if i < 90 else Ant.Caste.SOLDIER)
	for ant in nest.ants:
		ant.rest_left = DT
	_idle(DT)
	var gone := _gone_out()
	assert_between(gone.size(), 3, 17, "one in ten of 90 that have just rested")
	for ant in gone:
		assert_true(ant.is_scouting)
		assert_eq(ant.caste, Ant.Caste.WORKER)


func test_hungry_workers_go_out_even_when_they_are_discouraged():
	for i in range(100):
		var ant := _idler()
		ant.reserve = 50.0 if i % 2 == 0 else 100.0
		ant.discouraged_left = 1000.0
		ant.rest_left = DT
	_idle(DT)
	var gone := _gone_out()
	assert_between(gone.size(), 15, 35, "half of the 50 that are half way to starving")
	for ant in gone:
		assert_eq(ant.id % 2, 0)


func test_a_worker_that_comes_home_with_nothing_stays_for_a_while():
	for x in range(20):
		nest.forage_scent.lay(Vector2(x + 0.5, 2.0), 1e5)
	for i in range(20):
		foraging.settle(_idler(Ant.Caste.WORKER, 10.5), rng)
	_idle(29.0)
	assert_eq(_gone_out().size(), 0, "30 seconds at least, however strong the trail")
	for ant in nest.ants:
		ant.rest_left = minf(ant.rest_left, 1.0)
		ant.discouraged_left = minf(ant.discouraged_left, 1.0)
	_idle(5.0)
	assert_eq(_gone_out().size(), 20)


# --- Out on the surface -----------------------------------------------------------

func test_ants_come_out_at_the_edge_of_the_entrance_facing_every_way():
	var sum := Vector2.ZERO
	for i in range(200):
		var ant := _forager()
		assert_almost_eq(ant.position.distance_to(surface.entrances[0].place), 0.6, 1e-4)
		assert_almost_eq(Vector2.from_angle(ant.bearing).dot((ant.position - surface.entrances[0].place).normalized()), 1.0, 1e-4,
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
		furthest = maxf(furthest, ant.position.distance_to(surface.entrances[0].place))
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
	@warning_ignore("integer_division")
	assert_lt(at_the_edge, steps / 50, "they turn away from the edge rather than walk along it")


func test_ants_turn_toward_food_that_they_smell_the_likelier_the_closer():
	# Many ants beside the food, each about to choose its way once. Half of them scout.
	surface.sources[0].position = Vector2(80, 30)
	for case: Array in [[1.2, 0.6], [1.5, 0.5], [2.4, 0.2], [3.1, 0.0]]:
		var turned := 0
		for i in range(2000):
			var ant := Ant.new(0)
			ant.state = Ant.State.FORAGING
			ant.is_scouting = i % 2 == 0
			ant.search_left = 100.0
			ant.position = Vector2(80.0, 30.0 + case[0])
			foraging.choose_way(ant, surface, DT, rng)
			turned += 1 if is_equal_approx(ant.wanted_bearing, -PI / 2.0) else 0
		assert_almost_eq(turned / 2000.0, case[1], 0.04 if case[1] > 0.0 else 0.0, "%s tiles away, of 3 that it can be smelled" % case[0])


func test_most_ants_that_pass_food_find_it():
	surface.sources[0].position = Vector2(80, 30)
	surface.sources[0].crumbs = 100
	for i in range(100):
		var ant := _forager()
		ant.position = Vector2(76.0, 28.5)
		ant.bearing = 0.0
		ant.wanted_bearing = 0.0
	_run(5.0)
	assert_lt(surface.sources[0].crumbs, 30, "at 1.5 tiles from it, all but a few do")
	assert_gt(surface.sources[0].crumbs, 0, "but never all of them")


func test_an_ant_that_gets_to_food_takes_one_crumb():
	surface.sources[0].position = Vector2(80, 30)
	var ant := _forager()
	ant.position = Vector2(77.5, 30.0)
	ant.bearing = 0.0
	ant.wanted_bearing = 0.0
	_run(2.0)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(ant.state, Ant.State.RETURNING)
	assert_eq(surface.sources[0].crumbs, 2)
	assert_lt(ant.position.x, 79.5, "from the near side")


func test_an_ant_does_not_smell_food_further_off():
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


# "Food pheromone stays forever": a busy trail got stronger and stronger, without any limit.
func test_a_trail_gets_no_stronger_than_it_can_be():
	var foraging := Foraging.from_dict(TUNING, PHEROMONE_TUNING.merged({"ai_trail_strength": 1.0, "trail_full": 8.0}, true))
	var ant := Ant.new(1)
	ant.carried = Ant.Carried.FOOD
	var at := Vector2(10.5, 10.5)
	foraging.lay_trail(ant, surface, at, 1.0)
	assert_almost_eq(surface.forage_scent.at(at), 1.0, 0.01, "the first lays all of it")
	for i in range(100):
		foraging.lay_trail(ant, surface, at, 1.0)
	assert_between(surface.forage_scent.at(at), 7.0, 8.01)


func test_most_ants_come_out_in_the_direction_of_the_trail():
	_lay_trail(2.0)
	var right_way := 0
	for i in range(200):
		var ant := _forager()
		right_way += 1 if absf(ant.bearing) < 0.6 else 0
	assert_gt(right_way, 130, "of 200")
	assert_lt(right_way, 200, "but not every one")


func test_ants_follow_a_trail_to_the_food():
	var arrived := {}
	for strength: float in [0.0, 1.0, 5.0]:
		before_each()
		_lay_trail(strength)
		for i in range(100):
			_forager()
		_run(35.0)
		arrived[strength] = 10000 - surface.sources[0].crumbs
	assert_lt(arrived[0.0], 15, "of 100 without a trail, 40 tiles away")
	assert_gt(arrived[1.0], arrived[0.0] + 15)
	assert_gt(arrived[5.0], 85)


func test_scouts_pay_no_heed_to_trails():
	_lay_trail(20.0)
	for i in range(100):
		var ant := _forager()
		ant.is_scouting = true
		foraging.set_out(ant, surface, rng)
	_run(35.0)
	assert_lt(10000 - surface.sources[0].crumbs, 20, "of 100")


func test_a_scout_that_has_found_food_goes_by_its_trail_from_then_on():
	surface.sources[0].position = Vector2(80, 30)
	var ant := _forager()
	ant.is_scouting = true
	ant.position = Vector2(79.5, 30.0)
	_run(DT)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_false(ant.is_scouting)


func test_at_a_fork_the_stronger_trail_is_likelier_but_never_certain():
	# From the ant at (70, 30) one trail goes off to the left and one to the right, and
	# neither leads back home.
	for case: Array in [[1.0, 1.0, 0.4, 0.6], [2.0, 1.0, 0.6, 0.9], [5.0, 1.0, 0.85, 0.999]]:
		before_each()
		var ant := Ant.new(0)
		ant.state = Ant.State.FORAGING
		ant.position = Vector2(70, 30)
		surface.forage_scent.lay(ant.position + Vector2.from_angle(-PI / 4.0) * 2.0, case[0])
		surface.forage_scent.lay(ant.position + Vector2.from_angle(PI / 4.0) * 2.0, case[1])
		var left := 0
		var right := 0
		for i in range(2000):
			var turn := foraging._turn_by_scent(ant, surface, rng)
			left += 1 if turn < 0.0 else 0
			right += 1 if turn > 0.0 else 0
		assert_between(left / float(left + right), case[2], case[3], "%s to %s" % [case[0], case[1]])
		assert_gt(right, 0)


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


func test_ants_get_round_a_sharp_bend_in_a_trail():
	# 15 tiles to the right, and then 15 straight up.
	var found := []
	for bend_share in [0.0, 0.5]:
		foraging.bend_share = bend_share
		surface.ants.clear()
		surface.sources[0].position = Vector2(65, 15)
		surface.sources[0].crumbs = 10000
		surface.forage_scent = PheromoneField.from_dict(Vector2i(100, 60), PackedByteArray(), PHEROMONE_TUNING)
		for i in range(1, 16):
			surface.forage_scent.lay(Vector2(50.0 + i, 30.0), 5.0)
			surface.forage_scent.lay(Vector2(65.0, 30.0 - i), 5.0)
		found.append(_finders(100, 25.0))
	assert_gt(found[1], 85, "of 100")
	assert_lt(found[0], found[1] - 15, "and far fewer that do not sniff to their sides")


func test_an_ant_that_gets_onto_a_trail_hardly_ever_goes_back_home_along_it():
	# The trail leads from the entrance to the right. They come onto it from the side.
	_lay_trail(5.0)
	surface.sources[0].crumbs = 0
	var ants: Array[Ant] = []
	for i in range(100):
		var ant := _forager()
		ant.position = Vector2(70.0, 33.0)
		ant.bearing = -PI / 2.0
		ant.wanted_bearing = ant.bearing
		ants.append(ant)
	_run(7.0)
	var outward := ants.filter(func(ant: Ant) -> bool: return ant.position.x > 72.0 and absf(ant.position.y - 30.0) < 3.0).size()
	var homeward := ants.filter(func(ant: Ant) -> bool: return ant.position.x < 68.0 and absf(ant.position.y - 30.0) < 3.0).size()
	assert_gt(outward, 60)
	assert_lt(homeward, 12)


func test_missing_and_impossible_values_are_rejected():
	var tuning := TUNING.duplicate()
	tuning.erase("food_reach")
	assert_null(Foraging.from_dict(tuning, PHEROMONE_TUNING))
	assert_push_error("missing \"food_reach\"")
	assert_null(Foraging.from_dict(TUNING.merged({"stride": 0.0}, true), PHEROMONE_TUNING))
	assert_push_error("stride must be above 0")
	assert_null(Foraging.from_dict(TUNING, PHEROMONE_TUNING.merged({"ai_trail_strength": -1.0}, true)))
	assert_push_error("ai_trail_strength must not be negative")
	assert_null(Foraging.from_dict(TUNING.merged({"scout_chance": 1.5}, true), PHEROMONE_TUNING))
	assert_push_error("scout_chance must be at most 1")
