extends GutTest
# SurfaceSim tests (DESIGN.md §8.1, §10.1): where food lies, how it grows back, and
# ants that come home over open ground.

const DT := 0.05  # one tick at 20 Hz
const TUNING := {"width_tiles": 40, "height_tiles": 30, "food_source_count": 5, "food_per_source": 6,
	"food_respawn_interval": 10.0, "food_distance_min": 8.0, "food_smell_reach": 4.0}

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


func test_food_smells_evenly_less_further_away():
	var surface := _surface()
	var source := surface.sources[0]
	source.position = Vector2(10, 10)
	assert_eq(surface.smell_of(source, Vector2(10, 10)), 1.0)
	assert_almost_eq(surface.smell_of(source, Vector2(11, 10)), 0.75, 1e-6, "1 of the 4 tiles that it reaches")
	assert_almost_eq(surface.smell_of(source, Vector2(10, 7)), 0.25, 1e-6)
	assert_eq(surface.smell_of(source, Vector2(14, 10)), 0.0)
	assert_eq(surface.smell_of(source, Vector2(20, 10)), 0.0, "and never less than none")


func test_new_values_are_taken_but_not_another_ground():
	var surface := _surface()
	assert_true(surface.retune(TUNING.merged({"food_smell_reach": 8.0}, true)))
	assert_eq(surface.food_smell_reach, 8.0)
	assert_true(surface.retune(TUNING.merged({"food_per_source": 9, "food_respawn_interval": 1.0}, true)))
	assert_eq(surface.crumbs_left(), 30, "food that is there stays as it is")
	surface.sources[2].crumbs = 0
	for i in range(21):
		surface.regrow(DT, rng)
	assert_eq(surface.sources[2].crumbs, 9)
	for key in ["width_tiles", "height_tiles", "food_source_count"]:
		assert_false(surface.retune(TUNING.merged({key: 50}, true)))
		assert_push_error("%s cannot change" % key)


func test_impossible_values_are_rejected():
	for bad in [[{"food_source_count": 0}, "food_source_count must be above 0"],
			[{"food_per_source": 1.5}, "food_per_source must be a whole number"],
			[{"food_respawn_interval": 0.0}, "food_respawn_interval must be above 0"],
			[{"food_smell_reach": 0.0}, "food_smell_reach must be above 0"],
			[{"food_distance_min": 18.0}, "leaves no room for food"]]:
		assert_null(_surface(bad[0]))
		assert_push_error(bad[1])
	var tuning := TUNING.duplicate()
	tuning.erase("width_tiles")
	assert_null(SurfaceSim.from_dict(tuning, _entrance(0.6), rng))
	assert_push_error("missing \"width_tiles\"")
