extends GutTest
# Tests of stones and twigs on the surface (DESIGN.md §10.1): where they lie, that no ant
# ever walks over one, and that every ant gets round them.

const DT := 0.05  # one tick at 20 Hz
# Round numbers: 4 tiles per second, so 0.2 in a tick, and the same with a crumb.
const MOVEMENT_TUNING := {"crawl_speed": 4.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
	"step_across_reach": 1.0, "carry_speed_mult": 1.0, "carry_turn_penalty": 0.0, "still_held_deg": 45.0, "loose_dirt_speed": 0.35}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0, "stroke_dig_time": 0.4}
const TUNING := {"width_tiles": 120, "height_tiles": 80, "food_source_count": 6, "food_per_source": 1000,
	"food_respawn_interval": 1000.0, "food_distance_min": 15.0, "food_smell_reach": 0.01, "food_smell_near": 4.0, "food_smell_widening": 0.0, "wind_turn_interval": 1e9, "wind_turn_deg": 0.0,
	"food_per_source_far": 1000, "stone_count": 30, "stone_radius_min": 0.8, "stone_radius_max": 4.5, "twig_count": 14,
	"twig_length_min": 8.0, "twig_length_max": 20.0, "twig_radius": 0.35}
const FORAGING_TUNING := {"idle_walk": 4.0, "idle_rest": 2.0, "idle_speed_mult": 0.5, "scout_chance": 0.0, "join_scent": 10.0,
	"discouraged_time": 60.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
	"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0,
	"wander_noise": 0.3, "search_time": 1000.0, "food_reach": 1.0, "granary_reach": 1.0, "take_reach": 1.0}
const PHEROMONE_TUNING := {"diffusion_rate": 0.1, "forage_half_life": 90.0, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 1.0,
	"player_trail_strength": 5.0, "gradient_sample_radius": 2.0}
const NESTWORK_TUNING := {"spoil_load": 0.25, "spoil_haul_time": 1.0, "haul_chance": 0.0, "heap_spread": 0.1}
const HOME := Vector2(60, 40)
# The least that an ant keeps from an edge, less what rounding may cost.
const CLOSEST := Obstacle.ANT_HALF_WIDTH - 1e-3

var rng: Rng
var movement: Movement
var foraging: Foraging
var hauling: Hauling


func before_each():
	rng = Rng.new(8471)
	movement = Movement.from_dict(MOVEMENT_TUNING, TERRAIN_TUNING)
	foraging = Foraging.from_dict(FORAGING_TUNING, PHEROMONE_TUNING)
	hauling = Hauling.from_dict(NESTWORK_TUNING)


func _surface(changes := {}) -> SurfaceSim:
	var entrance := Entrance.new(0, 10.0)
	entrance.radius = 0.6
	var surface := SurfaceSim.from_dict(TUNING.merged(changes, true), [entrance], rng)
	surface.forage_scent = PheromoneField.from_dict(Vector2i(120, 80), PackedByteArray(), PHEROMONE_TUNING)
	return surface


# Open ground with only these in the way, and no food that anybody could smell.
func _bare_surface(obstacles: Array[Obstacle]) -> SurfaceSim:
	var surface := _surface({"stone_count": 0, "twig_count": 0})
	surface.obstacles = obstacles
	for index in range(obstacles.size()):
		surface._note_tiles(index)
	for source in surface.sources:
		source.crumbs = 0
	return surface


func _stone(middle: Vector2, radius: float) -> Obstacle:
	return Obstacle.new(Obstacle.Kind.STONE, middle, middle, radius)


func _twig(from: Vector2, to: Vector2) -> Obstacle:
	return Obstacle.new(Obstacle.Kind.TWIG, from, to, 0.35)


func _ant_at(surface: SurfaceSim, place: Vector2, state: Ant.State, bearing := 0.0) -> Ant:
	var ant := Ant.new(surface.ants.size())
	ant.state = state
	ant.position = place
	ant.bearing = bearing
	ant.wanted_bearing = bearing
	ant.search_left = 1e6
	surface.add_ant(ant)
	return ant


func _tick(surface: SurfaceSim) -> Array[Ant]:
	return surface.update_ants(movement, foraging, hauling, DT, rng, [])


# The least distance of any ant from any edge.
func _closest(surface: SurfaceSim) -> float:
	var closest := INF
	for ant in surface.ants:
		for obstacle in surface.obstacles:
			closest = minf(closest, obstacle.distance_to(ant.position))
	return closest


# --- Their shape --------------------------------------------------------------------

func test_the_edge_is_as_far_from_the_line_everywhere():
	var twig := _twig(Vector2(10, 10), Vector2(20, 10))
	assert_almost_eq(twig.distance_to(Vector2(15, 12)), 1.65, 1e-5)
	assert_almost_eq(twig.distance_to(Vector2(23, 14)), 4.65, 1e-5, "3 and 4 from its end")
	assert_almost_eq(twig.distance_to(Vector2(15, 10)), -0.35, 1e-5, "underneath")
	assert_almost_eq(_stone(Vector2(5, 5), 2.0).distance_to(Vector2(5, 9)), 2.0, 1e-5)
	assert_almost_eq(twig.away_from(Vector2(15, 9)).angle(), Vector2.UP.angle(), 1e-5)
	assert_almost_eq(twig.beside(Vector2(15, 9.9), 1.0).distance_to(Vector2(15, 8.65)), 0.0, 1e-5)
	assert_eq(twig.beside(Vector2(15, 5), 1.0), Vector2(15, 5), "far enough as it is")
	assert_almost_eq(twig.distance_to(twig.beside(Vector2(15, 10), 1.0)), 1.0, 1e-5, "from right on its line too")


func test_how_far_two_of_them_are_apart():
	var twig := _twig(Vector2(10, 10), Vector2(20, 10))
	assert_true(twig.is_clear_of(_twig(Vector2(12, 14), Vector2(18, 14)), 3.2), "4 less 0.35 twice is 3.3")
	assert_false(twig.is_clear_of(_twig(Vector2(12, 14), Vector2(18, 14)), 3.4))
	assert_false(twig.is_clear_of(_twig(Vector2(15, 2), Vector2(15, 18)), 0.1), "right across it")
	assert_true(twig.is_clear_of(_stone(Vector2(15, 16), 2.0), 3.6))
	assert_false(twig.is_clear_of(_stone(Vector2(15, 16), 2.0), 3.7))
	assert_true(twig.is_clear_of(_stone(Vector2(80, 60), 2.0), 3.7))


# --- Where they lie -----------------------------------------------------------------

func test_there_is_room_to_pass_between_all_of_them():
	for i in range(5):
		var surface := _surface()
		assert_gt(surface.obstacles.size(), 40, "of 44, and there is room for nearly all")
		for index in range(surface.obstacles.size()):
			var obstacle := surface.obstacles[index]
			for end in [obstacle.from, obstacle.to]:
				assert_true(Rect2(Vector2.ZERO, surface.size).grow(-SurfaceSim.EDGE_MARGIN - obstacle.radius + 1e-3).has_point(end))
				assert_gt(absf(end.y - HOME.y), obstacle.radius + 2.0, "clear of where entrances open")
			assert_gt(obstacle.distance_to(HOME), 6.0, "and of the first one")
			for other: Obstacle in surface.obstacles.slice(index + 1):
				assert_true(obstacle.is_clear_of(other, SurfaceSim.OBSTACLE_GAP))


func test_there_are_large_and_small_stones_and_long_twigs():
	var sizes: Array[float] = []
	for i in range(5):
		for obstacle in _surface().obstacles:
			var length := obstacle.from.distance_to(obstacle.to)
			if obstacle.kind == Obstacle.Kind.TWIG:
				assert_between(length, 8.0 - 1e-3, 20.0 + 1e-3)
				assert_between(obstacle.radius, 0.35 * 0.75 - 1e-3, 0.35 * 1.25 + 1e-3)
			else:
				assert_between(obstacle.radius, 0.8 - 1e-3, 4.5 + 1e-3)
				assert_lte(length, obstacle.radius * 2.0 * SurfaceSim.STONE_STRETCH + 1e-3)
				sizes.append(obstacle.radius)
	sizes.sort()
	assert_lt(sizes[floori(sizes.size() / 2.0)], 2.3, "half of them are small")
	assert_gt(sizes[-1], 3.5)


func test_every_place_near_one_knows_it():
	var surface := _surface()
	for i in range(3000):
		var place := Vector2(rng.float_between(0, 120), rng.float_between(0, 80))
		var nearest: Obstacle = null
		for obstacle in surface.obstacles:
			if nearest == null or obstacle.distance_to(place) < nearest.distance_to(place):
				nearest = obstacle
		var told := surface.obstacle_near(place)
		if nearest.distance_to(place) < 0.9:
			assert_eq(told, nearest, "at %s" % place)
		elif told != null:
			assert_eq(told, nearest, "the only one there could be")
	assert_null(surface.obstacle_near(Vector2(-1, 5)), "nothing beyond the map")
	assert_null(surface.obstacle_near(Vector2(120.5, 80.5)))


func test_no_food_lies_under_one():
	for i in range(30):
		var surface := _surface()
		for source in surface.sources:
			assert_gte(source.position.distance_to(HOME), 15.0, "and none is too close to the entrance")
			for obstacle in surface.obstacles:
				assert_gte(obstacle.distance_to(source.position), SurfaceSim.FOOD_TO_OBSTACLE - 1e-3)


# --- Getting round them -------------------------------------------------------------

func test_nobody_ever_walks_over_one():
	# Some search, some are on their way home, and one is steered by somebody who does not
	# care about stones.
	var surface := _surface()
	for i in range(60):
		_ant_at(surface, HOME, Ant.State.FORAGING, TAU * i / 60.0)
	var steered := surface.ants[0]
	steered.is_steered = true
	var closest := INF
	for i in range(1200):
		if i % 37 == 0:
			steered.move_intent = Vector2.from_angle(rng.float_between(-PI, PI))
		if i == 700:
			for ant in surface.ants.slice(20):
				ant.state = Ant.State.RETURNING
		_tick(surface)
		closest = minf(closest, _closest(surface))
	assert_gt(closest, CLOSEST)
	assert_lt(closest, Obstacle.ANT_HALF_WIDTH + 0.02, "but right up to them")


func test_everybody_gets_home_from_everywhere():
	for layout in range(4):
		var surface := _surface()
		var ways := {}
		while surface.ants.size() < 60:
			var place := Vector2(rng.float_between(0, 120), rng.float_between(0, 80))
			if surface._is_clear(place) and place.distance_to(HOME) > 10.0:
				var ant := _ant_at(surface, place, Ant.State.RETURNING, rng.float_between(-PI, PI))
				ways[ant.id] = place.distance_to(HOME)
		var longest := 0.0
		for i in range(1000):
			for ant in _tick(surface):
				longest = maxf(longest, i * DT * 4.0 / ways[ant.id])
				surface.ants.erase(ant)
		assert_eq(surface.ants.size(), 0, "nobody is left out there after 50 seconds, enough for 200 tiles")
		assert_lt(longest, 2.0, "at worst it took so many times as long as straight")


func test_a_twig_right_across_the_way_home_is_no_trap():
	# Home lies straight behind it, and it reaches 9 tiles to either side. An ant that went
	# whichever way brings it closer would run to and fro here.
	var surface := _bare_surface([_twig(Vector2(70, 31), Vector2(70, 49))])
	for y in [39.0, 40.0, 41.0]:
		_ant_at(surface, Vector2(75, y), Ant.State.RETURNING, PI)
	var home := 0
	for i in range(roundi(12.0 / DT)):
		for ant in _tick(surface):
			surface.ants.erase(ant)
			home += 1
	assert_eq(home, 3)


func test_an_ant_keeps_to_the_side_it_has_chosen():
	var surface := _bare_surface([_twig(Vector2(70, 31), Vector2(70, 49))])
	var ant := _ant_at(surface, Vector2(75, 40.5), Ant.State.RETURNING, PI)
	var sides := {}
	for i in range(roundi(8.0 / DT)):
		_tick(surface)
		sides[ant.round_side] = true
		if ant.position.x < 69.0:
			break
	assert_lt(ant.position.x, 69.0, "past it")
	assert_eq(sides.size(), 2, "none, and one of the two")
	_tick(surface)
	for i in range(20):
		_tick(surface)
	assert_eq(ant.round_side, 0, "and none again once it is past")


func test_the_players_ant_goes_round_the_side_the_thumb_leans_to():
	for lean in [-0.6, 0.6]:
		var surface := _bare_surface([_stone(Vector2(70, 40), 3.0)])
		var ant := _ant_at(surface, Vector2(63, 40), Ant.State.IDLE)
		ant.is_steered = true
		ant.move_intent = Vector2(1.0, lean).normalized()
		var side := 0
		for i in range(60):
			_tick(surface)
			side = ant.round_side if ant.round_side != 0 else side
		assert_eq(side, 1 if lean > 0.0 else -1, "the stone is on its left if it goes round it downward")
		assert_gt((ant.position.y - 40.0) * signf(lean), 3.0, "past it on that side")


func test_the_players_ant_stops_in_front_of_what_the_thumb_points_straight_at():
	var surface := _bare_surface([_twig(Vector2(70, 31), Vector2(70, 49))])
	var ant := _ant_at(surface, Vector2(64, 40), Ant.State.IDLE)
	ant.is_steered = true
	ant.move_intent = Vector2(1.0, 0.1).normalized()
	for i in range(60):
		_tick(surface)
	assert_almost_eq(ant.position.x, 70.0 - 0.35 - Obstacle.ANT_HALF_WIDTH, 0.01)
	var stood_at := ant.position
	for i in range(40):
		_tick(surface)
	assert_lt(ant.position.distance_to(stood_at), 1.0, "it hardly slides along")
	ant.move_intent = Vector2(0.3, 1.0).normalized()
	for i in range(100):
		_tick(surface)
	assert_gt(ant.position.x, 70.0, "and a thumb that leans takes it round the end")


func test_a_trail_that_goes_round_a_twig_still_leads_to_the_food():
	# The food lies behind it. Ants with crumbs walk home round one of its ends, and those
	# that follow what they have laid get to the food just as they do on open ground.
	var found := []
	for with_twig in [false, true]:
		rng = Rng.new(8471)
		var twigs: Array[Obstacle] = [_twig(Vector2(76, 35), Vector2(76, 46))]
		var none: Array[Obstacle] = []
		var surface := _bare_surface(twigs if with_twig else none)
		surface.sources[0].position = Vector2(90, 40)
		for i in range(25):
			var carrier := _ant_at(surface, Vector2(90, 40.0 + rng.float_between(-1.0, 1.0)), Ant.State.RETURNING, PI)
			carrier.carried = Ant.Carried.FOOD
			for k in range(roundi(30.0 / DT)):
				if not _tick(surface).is_empty():
					break
			surface.ants.erase(carrier)
		surface.sources[0].crumbs = 1000
		for i in range(60):
			var ant := _ant_at(surface, HOME, Ant.State.FORAGING)
			foraging.set_out(ant, surface, rng)
		for i in range(roundi(25.0 / DT)):
			for ant in _tick(surface):
				surface.ants.erase(ant)
		found.append(1000 - surface.sources[0].crumbs)
	assert_gt(found[0], 30, "without the twig %d of 60 found the food in time, and with it %d" % found)
	assert_gt(found[1], found[0] * 0.7, "without the twig %d of 60 found the food in time, and with it %d" % found)
