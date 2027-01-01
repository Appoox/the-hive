extends GutTest
# Surface tests: the outline ants crawl on, traced from the terrain's smoothed
# solidity. Four cells per tile throughout.
# Vector2 is 32-bit float in Godot, so positions are compared to within 1e-6.

const TUNING := {"cells_per_tile": 4, "dig_time_base": 2.0, "dig_depth_multiplier": 0.5}

# 4 x 2 tiles: open above y = 1, soil below. A flat floor at y = 1.
const FLOOR_MAP := {"width_tiles": 4, "height_tiles": 2,
	"chambers": [{"centre_x": 2, "floor_y": 1.0, "width": 20, "height": 10}]}
# 4 x 2 tiles: soil above y = 1, open below. A flat ceiling at y = 1.
const CEILING_MAP := {"width_tiles": 4, "height_tiles": 2,
	"tunnels": [{"width": 2, "points": [[-2, 2], [6, 2]]}]}
# 6 x 6 tiles of open chamber with a round soil pillar in the middle.
const PILLAR_MAP := {"width_tiles": 6, "height_tiles": 6,
	"chambers": [{"centre_x": 3, "floor_y": 6.5, "width": 40, "height": 40}],
	"pillars": [{"centre": [3, 3], "radius": [1, 1]}]}


func _terrain(map: Dictionary) -> Terrain:
	return Terrain.from_dict(map, TUNING)


# --- Segments ---------------------------------------------------------------

func test_air_and_solid_squares_have_no_outline():
	var terrain := _terrain(FLOOR_MAP)
	assert_eq(Surface.segments_in(terrain, Vector2i(4, 0)).size(), 0, "all air")
	assert_eq(Surface.segments_in(terrain, Vector2i(4, 6)).size(), 0, "all soil")


func test_flat_floor_lies_on_the_cell_boundary_and_points_right():
	var terrain := _terrain(FLOOR_MAP)
	# Square (4, 3) sits between open row 3 and soil row 4.
	var segments := Surface.segments_in(terrain, Vector2i(4, 3))
	assert_eq(segments.size(), 1)
	var segment := segments[0]
	assert_almost_eq(segment.from, Vector2(1.125, 1.0), Vector2(1e-6, 1e-6))
	assert_almost_eq(segment.to, Vector2(1.375, 1.0), Vector2(1e-6, 1e-6))
	assert_eq(segment.from_edge, Surface.Edge.LEFT)
	assert_eq(segment.to_edge, Surface.Edge.RIGHT)
	assert_almost_eq(segment.normal(), Vector2(0, -1), Vector2(1e-6, 1e-6), "floor normal points up")


func test_ceiling_points_left_so_solid_stays_on_the_right():
	var terrain := _terrain(CEILING_MAP)
	var segments := Surface.segments_in(terrain, Vector2i(4, 3))
	assert_eq(segments.size(), 1)
	assert_almost_eq(segments[0].direction(), Vector2(-1, 0), Vector2(1e-6, 1e-6))
	assert_almost_eq(segments[0].normal(), Vector2(0, 1), Vector2(1e-6, 1e-6), "ceiling normal points down")


func test_segments_join_exactly_from_square_to_square():
	var terrain := _terrain(FLOOR_MAP)
	var square := Vector2i(4, 3)
	var segment := Surface.segments_in(terrain, square)[0]
	for step in range(5):
		var next := Surface.next_segment(terrain, square, segment, true)
		assert_false(next.is_empty(), "the floor carries on")
		var following: Surface.Segment = Surface.segments_in(terrain, next["square"])[next["index"]]
		assert_eq(following.from, segment.to, "no gap between pieces")
		square = next["square"]
		segment = following
	assert_eq(square, Vector2i(9, 3), "five squares further right")


func test_going_backwards_retraces_the_same_pieces():
	var terrain := _terrain(FLOOR_MAP)
	var square := Vector2i(4, 3)
	var segment := Surface.segments_in(terrain, square)[0]
	var forward := Surface.next_segment(terrain, square, segment, true)
	var forward_segment: Surface.Segment = Surface.segments_in(terrain, forward["square"])[forward["index"]]
	var back := Surface.next_segment(terrain, forward["square"], forward_segment, false)
	assert_eq(back["square"], square)
	assert_eq(back["index"], 0)
	assert_eq([back["segment"].from, back["segment"].to], [segment.from, segment.to], "the piece itself")


func test_outline_round_a_pillar_is_a_closed_loop_facing_outwards():
	var terrain := _terrain(PILLAR_MAP)
	var start := Surface.nearest(terrain, Vector2(3, 1.5))
	assert_false(start.is_empty())
	var square: Vector2i = start["square"]
	var index: int = start["index"]
	var pillar_centre := Vector2(3, 3)
	var steps := 0
	while steps < 1000:
		var segment: Surface.Segment = Surface.segments_in(terrain, square)[index]
		var middle := (segment.from + segment.to) * 0.5
		assert_gt(segment.normal().dot(middle - pillar_centre), 0.0, "normal points away from the pillar")
		var next := Surface.next_segment(terrain, square, segment, true)
		assert_false(next.is_empty())
		square = next["square"]
		index = next["index"]
		steps += 1
		if square == start["square"] and index == start["index"]:
			break
	assert_lt(steps, 1000, "the loop closes")
	assert_gt(steps, 20, "and goes all the way round")


# --- Nearest point ----------------------------------------------------------

func test_nearest_point_from_the_air_drops_onto_the_floor():
	var terrain := _terrain(FLOOR_MAP)
	# 0.4 tiles above the floor, so nearer the floor than the map's top edge.
	var found := Surface.nearest(terrain, Vector2(1.6, 0.6))
	assert_almost_eq(found["point"], Vector2(1.6, 1.0), Vector2(1e-6, 1e-6))
	assert_almost_eq(found["distance"], 0.4, 1e-6)


func test_the_nearest_point_is_found_from_far_away_too():
	# One chamber, and places all over the ground around it.
	var terrain := _terrain({"width_tiles": 40, "height_tiles": 30, "chambers": [{"centre_x": 30, "floor_y": 24.0, "width": 6, "height": 2.0}]})
	for place: Vector2 in [Vector2(2.0, 2.0), Vector2(30.0, 6.3), Vector2(8.0, 27.0), Vector2(29.0, 23.1), Vector2(36.5, 28.0)]:
		var nearest := INF
		for y in range(-1, terrain.height + 1):
			for x in range(-1, terrain.width + 1):
				for segment in Surface.segments_in(terrain, Vector2i(x, y)):
					nearest = minf(nearest, segment.closest_point(place).distance_to(place))
		assert_almost_eq(float(Surface.nearest(terrain, place)["distance"]), nearest, 1e-5, str(place))


func test_nearest_point_on_the_surface_is_itself():
	var terrain := _terrain(FLOOR_MAP)
	var found := Surface.nearest(terrain, Vector2(2.3, 1.0))
	assert_almost_eq(found["distance"], 0.0, 1e-6)


func test_map_edge_is_part_of_the_outline():
	var terrain := _terrain({"width_tiles": 2, "height_tiles": 2,
		"chambers": [{"centre_x": 1, "floor_y": 2.5, "width": 10, "height": 10}]})
	var found := Surface.nearest(terrain, Vector2(0.7, 1.0))
	assert_almost_eq(found["point"], Vector2(0.0, 1.0), Vector2(1e-6, 1e-6), "the left edge of the map")


func test_solid_terrain_has_no_outline():
	var terrain := _terrain({"width_tiles": 2, "height_tiles": 2})
	assert_eq(Surface.nearest(terrain, Vector2(1, 1)), {})


# --- The way to a place -----------------------------------------------------

func test_the_way_along_a_floor_starts_right_under_the_feet():
	# From above x = 1 to x = 3 on the floor, crawling right: down onto the floor,
	# then two tiles along it.
	var terrain := _terrain(FLOOR_MAP)
	var goal := Surface.nearest(terrain, Vector2(3.0, 1.0))
	var found := Surface.way_to(terrain, goal, Vector2(1.0, 0.5), 4.0, true)
	assert_almost_eq(found["point"], Vector2(1.0, 1.0), Vector2(1e-6, 1e-6))
	assert_almost_eq(found["distance"], 0.5, 1e-6)
	assert_almost_eq(found["to_go"], 2.0, 1e-5)
	var segment := Surface.segments_in(terrain, found["square"])[found["index"]]
	assert_almost_eq(segment.closest_point(found["point"]), found["point"], Vector2(1e-6, 1e-6), "on the piece it names")


func test_the_way_is_the_way_it_crawls():
	# Crawling left, the way to x = 2 comes from the right, so from above x = 1
	# nothing on it is nearer than x = 2 itself.
	var terrain := _terrain(FLOOR_MAP)
	var goal := Surface.nearest(terrain, Vector2(2.0, 1.0))
	var found := Surface.way_to(terrain, goal, Vector2(1.0, 0.5), 0.5, false)
	assert_almost_eq(found["point"], Vector2(2.0, 1.0), Vector2(1e-6, 1e-6))
	assert_eq(found["to_go"], 0.0)
	# From above x = 3 it is one tile along the floor.
	found = Surface.way_to(terrain, goal, Vector2(3.0, 0.5), 4.0, false)
	assert_almost_eq(found["point"], Vector2(3.0, 1.0), Vector2(1e-6, 1e-6))
	assert_almost_eq(found["to_go"], 1.0, 1e-5)


func test_the_way_looks_no_further_back_than_its_length():
	var terrain := _terrain(FLOOR_MAP)
	var goal := Surface.nearest(terrain, Vector2(3.0, 1.0))
	var found := Surface.way_to(terrain, goal, Vector2(1.0, 0.5), 0.5, true)
	# It stops at the end of the piece of outline that takes it past the length.
	assert_almost_eq(found["to_go"], 0.625, 1e-5)


func test_the_way_round_a_pillar_follows_it():
	# From the pillar's right side over its top to its left, which is backward:
	# forward goes round an outside shape clockwise (solid ground on the right).
	var terrain := _terrain(PILLAR_MAP)
	var goal := Surface.nearest(terrain, Vector2(1.5, 3.0))
	var found := Surface.way_to(terrain, goal, Vector2(5.0, 3.0), PI * 1.2, false)
	assert_almost_eq(found["point"], Vector2(4.0, 3.0), Vector2(0.1, 0.1))
	assert_almost_eq(found["to_go"], PI, 0.3, "half way round a pillar of radius 1")


# --- Openings to the outside ---------------------------------------------------

# 6 x 4 tiles: a shaft 1 tile wide around x = 3, open at the top.
const SHAFT_MAP := {"width_tiles": 6, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[3, -2], [3, 3]]}]}


func test_the_outline_ends_at_the_rims_of_an_opening():
	var terrain := _terrain(SHAFT_MAP)
	var rims := Surface.rims_at(terrain, 3.0)
	assert_eq(rims.size(), 2)
	# The corners at the top are rounded off by up to a cell.
	assert_almost_eq(rims[0]["point"], Vector2(2.375, 0.125), Vector2(0.13, 1e-6), "the left one first")
	assert_almost_eq(rims[1]["point"], Vector2(3.625, 0.125), Vector2(0.13, 1e-6))
	# Ground on the right, so the outline runs down the left wall and up the right.
	for rim in [[rims[0], false], [rims[1], true]]:
		var place: Dictionary = rim[0]
		var piece: Surface.Segment = Surface.segments_in(terrain, place["square"])[place["index"]]
		assert_eq(Surface.next_segment(terrain, place["square"], piece, rim[1]), {}, "nothing beyond the rim")
		assert_ne(Surface.next_segment(terrain, place["square"], piece, not rim[1]), {}, "and the wall below it")


func test_an_opening_in_the_corner_of_the_map_is_found_too():
	var terrain := _terrain({"width_tiles": 6, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[0.5, -2], [0.5, 3]]}]})
	for rim in Surface.rims_at(terrain, 0.5):
		assert_almost_eq(Surface.nearest(terrain, rim["point"])["distance"], 0.0, 1e-6)


func test_the_top_of_the_ground_is_no_outline():
	var terrain := _terrain(SHAFT_MAP)
	assert_almost_eq(Surface.nearest(terrain, Vector2(0.5, 0.0))["point"].x, 2.4, 0.2, "the nearest is at the shaft")
	assert_eq(Surface.rims_at(terrain, 1.0).size(), 0, "the ground is closed there")


# --- Across the air -----------------------------------------------------------

# A tunnel along y = 1.5 and a shaft down from it, both 1 tile wide: a floor at
# y = 2 with a hole in it from x = 3.5 to 4.5, and a ceiling at y = 1.
const HOLE_MAP := {"width_tiles": 8, "height_tiles": 5,
	"tunnels": [{"width": 1.0, "points": [[-1, 1.5], [9, 1.5]]}, {"width": 1.0, "points": [[4, 1.5], [4, 4]]}]}


func test_a_line_through_the_air_ends_where_it_meets_the_ground():
	var terrain := _terrain(HOLE_MAP)
	var hit := Surface.first_hit(terrain, Vector2(2.0, 2.0), Vector2(0, -1), 3.0)
	assert_almost_eq(hit["point"], Vector2(2.0, 1.0), Vector2(1e-4, 1e-4), "straight up from the floor, on the ceiling")
	assert_almost_eq(hit["distance"], 1.0, 1e-4)
	var piece: Surface.Segment = Surface.segments_in(terrain, hit["square"])[hit["index"]]
	assert_almost_eq(piece.normal(), Vector2(0, 1), Vector2(1e-4, 1e-4), "which faces back down")
	hit = Surface.first_hit(terrain, Vector2(1.0, 2.0), Vector2(0.8, -0.6), 3.0)
	assert_almost_eq(hit["point"], Vector2(1.0 + 0.8 / 0.6, 1.0), Vector2(1e-3, 1e-3), "and at a slant")


func test_a_line_meets_nothing_beyond_its_length():
	var terrain := _terrain(HOLE_MAP)
	assert_eq(Surface.first_hit(terrain, Vector2(2.0, 2.0), Vector2(0, -1), 0.9), {})
	assert_ne(Surface.first_hit(terrain, Vector2(2.0, 2.0), Vector2(0, -1), 1.1), {})


func test_a_line_into_the_ground_meets_nothing():
	# It comes out again in the shaft, but that is not through the air.
	var terrain := _terrain(HOLE_MAP)
	assert_eq(Surface.first_hit(terrain, Vector2(2.5, 2.0), Vector2(0.8, 0.6), 3.0), {})


func test_where_the_outline_runs_along_a_direction():
	var terrain := _terrain(HOLE_MAP)
	# On the shaft's far wall. Going up it, forward, leads to the floor beyond.
	var wall := Surface.nearest(terrain, Vector2(4.5, 3.0))
	assert_almost_eq(wall["point"], Vector2(4.5, 3.0), Vector2(1e-4, 1e-4))
	var place := Surface.where_it_runs(terrain, wall, Vector2(1, 0), 2.0, true)
	var piece: Surface.Segment = Surface.segments_in(terrain, place["square"])[place["index"]]
	assert_gte(piece.direction().dot(Vector2(1, 0)), Surface.ALONG)
	assert_almost_eq(place["point"], Vector2(4.6, 2.1), Vector2(0.2, 0.2), "at the top of the wall")
	assert_almost_eq(place["distance"], 0.9, 0.2, "as far along the outline")
	assert_eq(Surface.where_it_runs(terrain, wall, Vector2(1, 0), 0.5, true), {}, "too far")
	# The wall itself runs up, so there it is there already.
	assert_eq(Surface.where_it_runs(terrain, wall, Vector2(0, -1), 2.0, true)["distance"], 0.0)


# --- Kept pieces ------------------------------------------------------------

# Every piece of outline on the map, square by square, as plain numbers.
func _whole_outline(terrain: Terrain) -> Array:
	var pieces := []
	for y in range(-1, terrain.height):
		for x in range(-1, terrain.width):
			for segment in Surface.segments_in(terrain, Vector2i(x, y)):
				pieces.append([x, y, segment.from, segment.to, segment.from_edge, segment.to_edge])
	return pieces


# Pieces are kept once they have been worked out. One terrain has all of its
# outline kept before it is dug and its twin has none, so they agree only if
# digging drops every piece it changes.
func test_digging_leaves_no_outdated_piece_behind():
	# On the pillar's right, left, top and lower right edges.
	for cell: Vector2i in [Vector2i(15, 12), Vector2i(8, 11), Vector2i(12, 8), Vector2i(14, 14)]:
		var asked_before := _terrain(PILLAR_MAP)
		var before := _whole_outline(asked_before)
		var twin := _terrain(PILLAR_MAP)
		assert_true(asked_before.apply_dig(cell, 1000.0), "cell %s is soil, and is dug through" % cell)
		assert_true(twin.apply_dig(cell, 1000.0))
		assert_ne(_whole_outline(twin), before, "digging cell %s moves the outline" % cell)
		assert_eq(_whole_outline(asked_before), _whole_outline(twin), "cell %s" % cell)


func test_a_bite_leaves_no_outdated_piece_behind():
	var asked_before := _terrain(PILLAR_MAP)
	_whole_outline(asked_before)
	var twin := _terrain(PILLAR_MAP)
	assert_false(asked_before.apply_bite(Vector2(3.6, 3.0), 0.5, 1000.0).is_empty(), "the bite opens")
	twin.apply_bite(Vector2(3.6, 3.0), 0.5, 1000.0)
	assert_eq(_whole_outline(asked_before), _whole_outline(twin))
