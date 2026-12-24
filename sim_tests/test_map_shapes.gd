extends GutTest
# MapShapes tests: hand-made maps described as shapes become terrain cells.
# Four cells per tile throughout, so cell centres sit at k/4 + 1/8 tiles.

const N := 4
const SHIPPED_MAP_PATH := "res://data/maps/handmade_colony.json"

const SOIL := Terrain.TileMaterial.SOIL
const ROCK := Terrain.TileMaterial.ROCK
const OPEN := Terrain.TileMaterial.OPEN


func _raster(map: Dictionary) -> Dictionary:
	return MapShapes.rasterize(map, N)


# The material of the cell containing a tile-space point.
func _at(raster: Dictionary, x: float, y: float) -> int:
	var cell := Vector2i(floori(x * N), floori(y * N))
	return raster["materials"][cell.y * raster["width"] + cell.x]


# --- Size and defaults ------------------------------------------------------

func test_size_is_tiles_times_cells_per_tile():
	var raster := _raster({"width_tiles": 3, "height_tiles": 2})
	assert_eq(raster["width"], 12)
	assert_eq(raster["height"], 8)
	assert_eq(raster["materials"].size(), 96)


func test_a_map_without_shapes_is_all_soil():
	var raster := _raster({"width_tiles": 2, "height_tiles": 1})
	for material in raster["materials"]:
		assert_eq(material, SOIL)


func test_shipped_map_rasterizes():
	var map = JSON.parse_string(FileAccess.get_file_as_string(SHIPPED_MAP_PATH))
	assert_true(map is Dictionary, "the shipped map should parse")
	var raster := _raster(map)
	assert_eq(raster["width"], 240)
	assert_eq(raster["height"], 128)
	assert_eq(_at(raster, map["entrance"][0], 0.1), OPEN, "the shaft is open at the top")
	assert_eq(_at(raster, 34.6, 5.0), OPEN, "inside the top chamber")
	assert_eq(_at(raster, map["granary"][0], map["granary"][1]), OPEN)
	assert_eq(_at(raster, map["nursery"][0], map["nursery"][1]), OPEN)
	assert_eq(_at(raster, 13.5, 12.6), ROCK, "inside the big rock")
	assert_eq(_at(raster, 5.0, 30.0), SOIL, "deep untouched soil")


# --- Shapes -----------------------------------------------------------------

func test_chamber_has_a_flat_floor_and_a_domed_ceiling():
	var raster := _raster({"width_tiles": 10, "height_tiles": 6,
		"chambers": [{"centre_x": 5, "floor_y": 4, "width": 6, "height": 2}]})
	# Flat floor: open just above floor_y across most of the width, soil below.
	for x in [2.5, 5.0, 7.5]:
		assert_eq(_at(raster, x, 3.9), OPEN, "open above the floor at x=%s" % x)
		assert_eq(_at(raster, x, 4.1), SOIL, "soil below the floor at x=%s" % x)
	# Slightly domed: the full height only in the middle, but nearly that far out.
	assert_eq(_at(raster, 5.0, 2.1), OPEN, "the dome's top is open")
	assert_eq(_at(raster, 5.0, 1.9), SOIL, "soil above the dome")
	assert_eq(_at(raster, 3.5, 2.1), OPEN, "half way to an end it is as good as flat")
	assert_eq(_at(raster, 2.5, 2.1), SOIL, "it comes down only towards the ends")


func test_tunnel_carves_its_width_along_its_points():
	var raster := _raster({"width_tiles": 8, "height_tiles": 4,
		"tunnels": [{"width": 1, "points": [[1, 2], [7, 2]]}]})
	# Cell centres within half a tile of the line y = 2 are open.
	assert_eq(_at(raster, 4.0, 1.4), SOIL)
	assert_eq(_at(raster, 4.0, 1.6), OPEN)
	assert_eq(_at(raster, 4.0, 2.4), OPEN)
	assert_eq(_at(raster, 4.0, 2.6), SOIL)
	# Round ends: open half a tile past the end point, not beyond.
	assert_eq(_at(raster, 0.6, 2.1), OPEN)
	assert_eq(_at(raster, 0.4, 2.1), SOIL)


func test_tunnel_curves_through_every_point():
	var raster := _raster({"width_tiles": 8, "height_tiles": 8,
		"tunnels": [{"width": 0.5, "points": [[1, 1], [4, 6], [7, 1]]}]})
	assert_eq(_at(raster, 1.0, 1.0), OPEN)
	assert_eq(_at(raster, 4.0, 6.0), OPEN)
	assert_eq(_at(raster, 7.0, 1.0), OPEN)


func test_pillars_put_soil_back_and_rocks_go_in_last():
	var raster := _raster({"width_tiles": 10, "height_tiles": 6,
		"chambers": [{"centre_x": 5, "floor_y": 5, "width": 8, "height": 4}],
		"pillars": [{"centre": [3, 4], "radius": [0.5, 0.5]}],
		"rocks": [{"centre": [7, 4], "radius": [0.5, 0.5]}, {"centre": [3, 4], "radius": [0.3, 0.3]}]})
	assert_eq(_at(raster, 3.4, 4.0), SOIL, "pillar inside the chamber")
	assert_eq(_at(raster, 7.0, 4.0), ROCK, "rock inside the chamber")
	assert_eq(_at(raster, 3.0, 4.0), ROCK, "rock wins over pillar")
	assert_eq(_at(raster, 5.0, 4.0), OPEN, "the rest of the chamber stays open")


func test_shapes_off_the_edge_are_clipped():
	var raster := _raster({"width_tiles": 4, "height_tiles": 4,
		"rocks": [{"centre": [0, 0], "radius": [1, 1]}],
		"tunnels": [{"width": 1, "points": [[-2, 3], [6, 3]]}]})
	assert_eq(_at(raster, 0.1, 0.1), ROCK)
	assert_eq(_at(raster, 0.1, 3.0), OPEN)
	assert_eq(_at(raster, 3.9, 3.0), OPEN)


# --- Rejecting malformed maps -----------------------------------------------

func test_missing_size_is_rejected():
	assert_eq(_raster({"width_tiles": 4}), {})
	assert_push_error("\"width_tiles\" and \"height_tiles\"")


func test_tunnel_with_one_point_is_rejected():
	assert_eq(_raster({"width_tiles": 4, "height_tiles": 4, "tunnels": [{"width": 1, "points": [[1, 1]]}]}), {})
	assert_push_error("at least two points")


func test_tunnel_points_must_be_pairs():
	assert_eq(_raster({"width_tiles": 4, "height_tiles": 4, "tunnels": [{"width": 1, "points": [[1, 1], [2]]}]}), {})
	assert_push_error("[x, y] pairs")


func test_chamber_without_width_is_rejected():
	assert_eq(_raster({"width_tiles": 4, "height_tiles": 4,
		"chambers": [{"centre_x": 2, "floor_y": 2, "height": 1}]}), {})
	assert_push_error("a chamber needs")


func test_rock_needs_a_positive_radius():
	assert_eq(_raster({"width_tiles": 4, "height_tiles": 4,
		"rocks": [{"centre": [2, 2], "radius": [1, 0]}]}), {})
	assert_push_error("a rock needs")
