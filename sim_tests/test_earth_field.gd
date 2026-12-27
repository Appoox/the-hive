extends GutTest
# The earth that lies on the surface (DESIGN.md §4.3, §10.1): how a load comes to lie, that it is never
# steeper than loose earth can be, and that holes stay clear.

const STEEP := 0.6
const MIDDLE := Vector2(20.0, 15.0)

var field: EarthField


func before_each():
	field = EarthField.bare(Vector2(40, 30), STEEP)


func _hole(place: Vector2, radius: float) -> Entrance:
	var entrance := Entrance.new(0, 0.0)
	entrance.place = place
	entrance.radius = radius
	return entrance


# The steepest place anywhere, in tiles up for every tile to the side.
func _steepest() -> float:
	var steepest := 0.0
	for y in range(field.height - 1):
		for x in range(field.width - 1):
			var i := y * field.width + x
			var slope := Vector2(field.heights[i + 1] - field.heights[i], field.heights[i + field.width] - field.heights[i])
			steepest = maxf(steepest, maxf(absf(slope.x), absf(slope.y)) * EarthField.CELLS_PER_TILE)
	return steepest


func test_a_load_makes_a_small_cone():
	field.pour(MIDDLE, 0.2, [])
	assert_almost_eq(field.amount(), 0.2, 0.001, "nothing is lost")
	# As wide as a cone of so much is, with sides as steep as that.
	var radius := pow(3.0 * 0.2 / (PI * STEEP), 1.0 / 3.0)
	# Its tip is between four cells, and so a little lower.
	assert_almost_eq(field.height_at(MIDDLE), (radius - 0.18) * STEEP, 0.03)
	assert_gt(field.height_at(MIDDLE + Vector2(radius * 0.7, 0.0)), 0.0)
	assert_eq(field.height_at(MIDDLE + Vector2(radius + 0.4, 0.0)), 0.0)


func test_loads_in_one_place_make_a_heap_that_is_never_too_steep():
	for i in range(40):
		field.pour(MIDDLE, 0.2, [])
	assert_almost_eq(field.amount(), 8.0, 0.01)
	assert_lt(_steepest(), STEEP + 0.001)
	var radius := pow(3.0 * 8.0 / (PI * STEEP), 1.0 / 3.0)
	assert_almost_eq(field.height_at(MIDDLE), radius * STEEP, 0.15)
	assert_gt(field.height_at(MIDDLE + Vector2(radius * 0.9, 0.0)), 0.0, "it gets wider as well as higher")


func test_a_load_that_falls_on_a_slope_runs_down():
	for i in range(30):
		field.pour(MIDDLE, 0.2, [])
	var before := field.height_at(MIDDLE)
	field.pour(MIDDLE + Vector2(1.2, 0.0), 0.2, [])
	assert_almost_eq(field.amount(), 6.2, 0.01)
	assert_lt(_steepest(), STEEP + 0.001)
	assert_almost_eq(field.height_at(MIDDLE), before, 0.05, "hardly any of it gets up there")


func test_nothing_lies_in_a_hole():
	var hole := _hole(MIDDLE, 0.8)
	for i in range(60):
		field.pour(MIDDLE + Vector2.from_angle(i * 2.4) * 1.6, 0.1, [hole] as Array[Entrance])
	for off: float in [0.0, 0.4, 0.8]:
		assert_eq(field.height_at(MIDDLE + Vector2(off, 0.0)), 0.0)
	assert_gt(field.height_at(MIDDLE + Vector2(1.8, 0.0)), 0.3, "but it lies all around")
	assert_lt(_steepest(), STEEP + 0.001)


func test_what_lies_where_a_hole_opens_slides_in():
	for i in range(30):
		field.pour(MIDDLE, 0.2, [])
	field.keep_clear(_hole(MIDDLE + Vector2(1.0, 0.0), 0.8))
	assert_eq(field.height_at(MIDDLE + Vector2(1.0, 0.0)), 0.0)
	assert_lt(_steepest(), STEEP + 0.001)


func test_how_steep_it_is_for_whoever_walks_over_it():
	for i in range(30):
		field.pour(MIDDLE, 0.2, [])
	var beside := MIDDLE + Vector2(1.2, 0.0)
	assert_almost_eq(field.rise(beside, Vector2.LEFT), STEEP, 0.1, "up")
	assert_almost_eq(field.rise(beside, Vector2.RIGHT), -STEEP, 0.1, "and down")
	assert_almost_eq(field.rise(beside, Vector2.UP), 0.0, 0.1, "and along the slope neither")
	assert_eq(field.rise(Vector2(5.0, 5.0), Vector2.RIGHT), 0.0)


func test_at_the_edge_of_the_ground_too():
	field.pour(Vector2(0.1, 0.1), 0.3, [])
	field.pour(Vector2(39.9, 29.9), 0.3, [])
	assert_gt(field.height_at(Vector2(0.3, 0.3)), 0.0)
	assert_gt(field.amount(), 0.3)
	assert_eq(field.height_at(Vector2(-1.0, 50.0)), 0.0)


# "Graphics around the entrance disappear": grass grew over the hill right at a hole that ants used all the time.
func test_no_grass_comes_up_where_ants_keep_the_ground_bare():
	field.pour(MIDDLE, 0.4, [])
	field.pour(MIDDLE + Vector2(12.0, 0.0), 0.4, [])
	for i in range(10):
		field.grow(0.1, [Vector3(MIDDLE.x, MIDDLE.y, 4.0)] as Array[Vector3])
	assert_eq(field.grass_at(MIDDLE), 0.0)
	assert_eq(field.grass_at(MIDDLE + Vector2(0.8, 0.0)), 0.0)
	assert_almost_eq(field.grass_at(MIDDLE + Vector2(12.0, 0.0)), 1.0, 1e-4, "but over there nobody does")
	# What is there already they bite off.
	for i in range(3):
		field.grow(0.1, [Vector3(MIDDLE.x + 12.0, MIDDLE.y, 4.0)] as Array[Vector3])
	assert_eq(field.grass_at(MIDDLE + Vector2(12.0, 0.0)), 0.0)
	assert_almost_eq(field.grass_at(MIDDLE), 0.3, 1e-4, "and where nobody comes by any more it comes up")
