extends GutTest
# SurfaceSim tests (DESIGN.md §8.1, §10.1): where food lies, how it grows back, and
# ants that come home over open ground.

const DT := 0.05  # one tick at 20 Hz
const TUNING := {"width_tiles": 40, "height_tiles": 30, "food_source_count": 5, "food_per_source": 6,
	"food_respawn_interval": 10.0, "food_distance_min": 8.0, "food_smell_reach": 10.0, "food_smell_near": 2.0,
	"food_smell_widening": 0.2, "wind_turn_interval": 10.0, "wind_turn_deg": 90.0,
	"food_per_source_far": 6, "stone_count": 0, "stone_radius_min": 1.0, "stone_radius_max": 2.0, "twig_count": 0,
	"twig_length_min": 5.0, "twig_length_max": 10.0, "twig_radius": 0.3, "earth_steepness": 0.6}

var rng: Rng


func before_each():
	rng = Rng.new(8471)


func _surface(changes := {}) -> SurfaceSim:
	return SurfaceSim.from_dict(TUNING.merged(changes, true), _entrance(0.6), rng)


# The nest's one entrance, with a hole this large.
func _entrance(radius: float) -> Array[Entrance]:
	var entrance := Entrance.new(0, 0.0)
	entrance.radius = radius
	return [entrance]


func _positions(surface: SurfaceSim) -> Array:
	return surface.sources.map(func(source: SurfaceSim.FoodSource) -> Vector2: return source.position)


func test_the_entrance_is_in_the_middle_and_every_source_is_full():
	var surface := _surface()
	assert_eq(surface.id, SceneSim.SceneId.SURFACE)
	assert_eq(surface.size, Vector2(40, 30))
	assert_eq(surface.entrances[0].place, Vector2(20, 15))
	assert_eq(surface.sources.size(), 5)
	assert_eq(surface.crumbs_left(), 30)


func test_food_lies_on_the_map_and_not_close_to_the_entrance():
	var ground := Rect2(0, 0, 40, 30).grow(-SurfaceSim.EDGE_MARGIN)
	for i in range(20):
		var surface := _surface()
		for place: Vector2 in _positions(surface):
			assert_true(ground.has_point(place), "%s is well inside the map" % place)
			assert_gte(place.distance_to(surface.entrances[0].place), 8.0)


func test_the_further_out_food_lies_the_more_of_it_there_is():
	# 6 crumbs at 8 tiles from the entrance, and 40 in the corners, 20.8 tiles from it.
	var least := 1000
	var most := 0
	for i in range(30):
		for source in _surface({"food_per_source_far": 40}).sources:
			var distance := source.position.distance_to(Vector2(20, 15))
			assert_almost_eq(float(source.crumbs), 6.0 + 34.0 * (distance - 8.0) / 12.81, 0.51, "%.1f tiles out" % distance)
			least = mini(least, source.crumbs)
			most = maxi(most, source.crumbs)
	assert_lt(least, 10)
	assert_gt(most, 30)


func test_the_seed_decides_where_food_lies():
	var first := SurfaceSim.from_dict(TUNING, _entrance(0.6), Rng.new(1))
	var again := SurfaceSim.from_dict(TUNING, _entrance(0.6), Rng.new(1))
	var other := SurfaceSim.from_dict(TUNING, _entrance(0.6), Rng.new(2))
	assert_eq(_positions(first), _positions(again))
	assert_ne(_positions(first), _positions(other))


func test_one_empty_source_at_a_time_grows_back_somewhere_else():
	var surface := _surface()
	var before := _positions(surface)
	for index in [1, 3]:
		surface.sources[index].crumbs = 0
	for i in range(roundi(9.9 / DT)):
		surface.regrow(DT, rng)
	assert_eq(surface.crumbs_left(), 18, "not yet")
	for i in range(roundi(0.2 / DT)):
		surface.regrow(DT, rng)
	assert_eq(surface.crumbs_left(), 24, "one of the two after 10 seconds")
	assert_eq(surface.sources[1].crumbs, 6)
	assert_ne(surface.sources[1].position, before[1])
	for i in range(roundi(10.0 / DT)):
		surface.regrow(DT, rng)
	assert_eq(surface.crumbs_left(), 30, "and the other after 10 more")
	assert_eq(surface.sources[0].position, before[0], "those that were never empty stay where they were")


func test_a_full_surface_does_not_save_up_growth():
	var surface := _surface()
	for i in range(roundi(60.0 / DT)):
		surface.regrow(DT, rng)
	surface.sources[0].crumbs = 0
	for i in range(roundi(9.0 / DT)):
		surface.regrow(DT, rng)
	assert_eq(surface.sources[0].crumbs, 0, "the 10 seconds start when it is empty")


func test_the_nearest_food_in_reach_is_found():
	var surface := _surface()
	for i in range(5):
		surface.sources[i].position = Vector2(5 + 5 * i, 5)
	assert_eq(surface.food_near(Vector2(11, 5), 3.0), surface.sources[1])
	assert_null(surface.food_near(Vector2(11, 9), 3.0), "the nearest is 4.1 tiles away")
	surface.sources[1].crumbs = 0
	assert_null(surface.food_near(Vector2(11, 5), 3.0), "an empty one is no food")
	assert_eq(surface.food_near(Vector2(11, 5), 5.0), surface.sources[2])


func test_the_wind_carries_the_smell_of_food_off_to_one_side():
	var surface := _surface()
	var source := surface.sources[0]
	source.position = Vector2(20, 20)
	surface.wind = 0.0  # To the right.
	assert_eq(surface.smell_of(source, Vector2(20, 20)), 1.0)
	assert_almost_eq(surface.smell_of(source, Vector2(24, 20)), 0.6, 1e-6, "4 of the 10 tiles that it is carried")
	assert_almost_eq(surface.smell_of(source, Vector2(28, 20)), 0.2, 1e-6)
	assert_eq(surface.smell_of(source, Vector2(31, 20)), 0.0, "and no further")
	assert_eq(surface.smell_of(source, Vector2(16, 20)), 0.0, "against the wind there is none")
	assert_almost_eq(surface.smell_of(source, Vector2(19, 20)), 0.5, 1e-6, "but for close by")
	surface.wind = PI / 2.0  # Down.
	assert_almost_eq(surface.smell_of(source, Vector2(20, 24)), 0.6, 1e-6)
	assert_eq(surface.smell_of(source, Vector2(24, 20)), 0.0)


func test_the_strip_gets_wider_on_the_way():
	var surface := _surface()
	var source := surface.sources[0]
	source.position = Vector2(20, 20)
	surface.wind = 0.0
	# 0.8 to either side at the food, and 0.2 more on every tile.
	assert_gt(surface.smell_of(source, Vector2(25, 21.7)), 0.0)
	assert_eq(surface.smell_of(source, Vector2(25, 21.9)), 0.0)
	assert_gt(surface.smell_of(source, Vector2(29, 22.5)), 0.0)
	assert_gt(surface.smell_of(source, Vector2(25, 20)), surface.smell_of(source, Vector2(25, 21)), "and weaker toward its edge")


func test_what_smells_strongest_counts_and_not_what_is_nearest():
	var surface := _surface()
	surface.wind = 0.0
	surface.sources[0].position = Vector2(20, 20)
	surface.sources[1].position = Vector2(30, 20)
	surface.sources[2].position = Vector2(5, 35)
	assert_eq(surface.food_smelled(Vector2(27, 20)), surface.sources[0], "the other is only 3 tiles away, but downwind")
	surface.sources[0].crumbs = 0
	assert_null(surface.food_smelled(Vector2(27, 20)))


func test_the_wind_turns_now_and_then_and_slowly():
	var surface := _surface()
	surface.start_wind(rng)
	var from := surface.wind
	var turns := 0
	var was_turning := false
	for i in range(roundi(200.0 / DT)):
		var before := surface.wind
		surface.blow(DT, rng)
		var turned := absf(angle_difference(before, surface.wind))
		assert_lt(turned, 0.07 * DT + 1e-6)
		if turned > 0.0 and not was_turning:
			turns += 1
		was_turning = turned > 0.0
	assert_between(turns, 5, 25, "about every 10 seconds, but it may still be turning when it is time again")
	assert_ne(surface.wind, from)


func test_new_values_are_taken_but_not_another_ground():
	var surface := _surface()
	assert_true(surface.retune(TUNING.merged({"food_smell_reach": 8.0, "wind_turn_deg": 180.0}, true)))
	assert_eq(surface.food_smell_reach, 8.0)
	assert_almost_eq(surface._wind_turn, PI, 1e-6)
	assert_true(surface.retune(TUNING.merged({"food_per_source": 9, "food_per_source_far": 9, "food_respawn_interval": 1.0}, true)))
	assert_eq(surface.crumbs_left(), 30, "food that is there stays as it is")
	surface.sources[2].crumbs = 0
	for i in range(21):
		surface.regrow(DT, rng)
	assert_eq(surface.sources[2].crumbs, 9)
	for key in ["width_tiles", "height_tiles", "food_source_count", "stone_count", "twig_count"]:
		assert_false(surface.retune(TUNING.merged({key: 50}, true)))
		assert_push_error("%s cannot change" % key)


func test_impossible_values_are_rejected():
	for bad in [[{"food_source_count": 0}, "food_source_count must be above 0"],
			[{"food_per_source": 1.5}, "food_per_source must be a whole number"],
			[{"food_respawn_interval": 0.0}, "food_respawn_interval must be above 0"],
			[{"food_smell_reach": 0.0}, "food_smell_reach must be above 0"],
			[{"food_distance_min": 18.0}, "leaves no room for food"],
			[{"stone_radius_min": 3.0}, "stone_radius_min must not be above stone_radius_max"],
			[{"twig_length_max": 2.0}, "twig_length_min must not be above twig_length_max"],
			[{"twig_count": 0.5}, "twig_count must be a whole number"]]:
		assert_null(_surface(bad[0]))
		assert_push_error(bad[1])
	var tuning := TUNING.duplicate()
	tuning.erase("width_tiles")
	assert_null(SurfaceSim.from_dict(tuning, _entrance(0.6), rng))
	assert_push_error("missing \"width_tiles\"")
