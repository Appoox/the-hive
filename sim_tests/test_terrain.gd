extends GutTest
# Terrain tests (DESIGN.md §15 item 4): loading, map edges, solidity, density,
# and depth-scaled digging in cells and bites.

# Round numbers that are exact in binary, so dig timings can be asserted
# exactly rather than within a tolerance. Deliberately not data/tuning.json:
# these tests pin behaviour, and tuning values are meant to move.
const TUNING := {"cells_per_tile": 4, "dig_time_base": 2.0, "dig_depth_multiplier": 0.5}

const SHIPPED_MAP_PATH := "res://data/maps/handmade_colony.json"
const SHIPPED_TUNING_PATH := "res://data/tuning.json"

const SOIL := Terrain.TileMaterial.SOIL
const ROCK := Terrain.TileMaterial.ROCK
const OPEN := Terrain.TileMaterial.OPEN
const SPOIL_PILE := Terrain.TileMaterial.SPOIL_PILE

# 2 x 2 tiles (8 x 8 cells) of soil.
const SOIL_MAP := {"width_tiles": 2, "height_tiles": 2}
# 2 x 2 tiles, all open: one dome bigger than the map.
const OPEN_MAP := {"width_tiles": 2, "height_tiles": 2,
	"chambers": [{"centre_x": 1, "floor_y": 2.5, "width": 10, "height": 10}]}
# 4 x 2 tiles: open above y = 1, soil below, rock in the lower right.
const FLOOR_MAP := {"width_tiles": 4, "height_tiles": 2,
	"chambers": [{"centre_x": 2, "floor_y": 1.0, "width": 20, "height": 10}],
	"rocks": [{"centre": [3.5, 1.5], "radius": [0.4, 0.4]}]}


# sim/ never reads files, so parsing happens here, the way game/ will do it.
func _load_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "%s should parse to a JSON object" % path)
	return parsed if parsed is Dictionary else {}


func _terrain(map: Dictionary) -> Terrain:
	return Terrain.from_dict(map, TUNING)


# Digs in half-second steps, the largest step that divides every dig time used
# here, and returns how many steps it took to finish the cell (-1 if never).
func _steps_to_dig(terrain: Terrain, cell: Vector2i, max_steps: int) -> int:
	for step in range(1, max_steps + 1):
		if terrain.apply_dig(cell, 0.5):
			return step
	return -1


# --- Loading ----------------------------------------------------------------

func test_shipped_map_loads_with_shipped_tuning():
	var tuning := _load_json(SHIPPED_TUNING_PATH)
	var terrain := Terrain.from_dict(_load_json(SHIPPED_MAP_PATH), tuning.get("terrain", {}))
	assert_not_null(terrain)
	if terrain == null:
		return
	# The map is 60 x 32 tiles. The cell count follows whatever cells_per_tile
	# is tuned to, so the test does not break each time it is tuned.
	var n := int(tuning["terrain"]["cells_per_tile"])
	assert_eq(terrain.cells_per_tile, n)
	assert_eq(terrain.width, 60 * n)
	assert_eq(terrain.height, 32 * n)


func test_size_is_in_cells():
	var terrain := _terrain({"width_tiles": 3, "height_tiles": 2})
	assert_eq(terrain.width, 12)
	assert_eq(terrain.height, 8)


func test_new_terrain_has_no_dig_progress():
	var terrain := _terrain(SOIL_MAP)
	assert_eq(terrain.dig_progress_at(Vector2i(0, 0)), 0.0)
	assert_eq(terrain.dig_progress_at(Vector2i(7, 7)), 0.0)


func test_snapshot_is_a_copy():
	var terrain := _terrain(SOIL_MAP)
	var snapshot := terrain.materials_snapshot()
	snapshot[0] = OPEN
	assert_eq(terrain.material_at(Vector2i(0, 0)), SOIL)


# --- Rejecting malformed input ----------------------------------------------

func test_malformed_map_is_rejected():
	assert_null(_terrain({"height_tiles": 2}))
	assert_push_error("\"width_tiles\" and \"height_tiles\"")


func test_missing_tuning_key_is_rejected():
	assert_null(Terrain.from_dict(SOIL_MAP, {"cells_per_tile": 4, "dig_time_base": 2.0}))
	assert_push_error("missing \"dig_depth_multiplier\"")


func test_fractional_cells_per_tile_is_rejected():
	assert_null(Terrain.from_dict(SOIL_MAP, {"cells_per_tile": 2.5, "dig_time_base": 2.0, "dig_depth_multiplier": 0.5}))
	assert_push_error("cells_per_tile must be a whole number")


func test_zero_cells_per_tile_is_rejected():
	assert_null(Terrain.from_dict(SOIL_MAP, {"cells_per_tile": 0, "dig_time_base": 2.0, "dig_depth_multiplier": 0.5}))
	assert_push_error("cells_per_tile must be a whole number")


func test_zero_dig_time_base_is_rejected():
	assert_null(Terrain.from_dict(SOIL_MAP, {"cells_per_tile": 4, "dig_time_base": 0.0, "dig_depth_multiplier": 0.5}))
	assert_push_error("dig_time_base must be above 0")


func test_negative_depth_multiplier_is_rejected():
	assert_null(Terrain.from_dict(SOIL_MAP, {"cells_per_tile": 4, "dig_time_base": 2.0, "dig_depth_multiplier": -0.1}))
	assert_push_error("dig_depth_multiplier must not be negative")


# --- Positions --------------------------------------------------------------

func test_cell_at_floors_tile_space_positions_to_cells():
	var terrain := _terrain(SOIL_MAP)
	assert_eq(terrain.cell_at(Vector2(0.0, 0.0)), Vector2i(0, 0))
	assert_eq(terrain.cell_at(Vector2(0.3, 1.0)), Vector2i(1, 4))
	assert_eq(terrain.cell_at(Vector2(-0.1, 0.24)), Vector2i(-1, 0))


func test_cell_centre_is_in_tiles():
	var terrain := _terrain(SOIL_MAP)
	assert_eq(terrain.cell_centre(Vector2i(0, 0)), Vector2(0.125, 0.125))
	assert_eq(terrain.cell_centre(Vector2i(5, 2)), Vector2(1.375, 0.625))


# --- Edges and solidity -----------------------------------------------------

func test_outside_the_grid_is_rock_but_for_the_air_above():
	var terrain := _terrain(OPEN_MAP)
	for cell in [Vector2i(3, -1), Vector2i(-5, -1), Vector2i(9, -20)]:
		assert_false(terrain.in_bounds(cell), "%s is outside" % cell)
		assert_eq(terrain.material_at(cell), OPEN, "%s is above the ground" % cell)
		assert_false(terrain.is_diggable(cell))
	for cell in [Vector2i(-1, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(-5, 9)]:
		assert_false(terrain.in_bounds(cell), "%s is outside" % cell)
		assert_eq(terrain.material_at(cell), ROCK, "%s is rock" % cell)
		assert_true(terrain.is_solid(cell), "%s is solid" % cell)
		assert_false(terrain.is_diggable(cell), "%s is not diggable" % cell)


func test_soil_and_rock_are_solid_open_is_not():
	var terrain := _terrain(FLOOR_MAP)
	assert_eq(terrain.material_at(Vector2i(1, 6)), SOIL)
	assert_true(terrain.is_solid(Vector2i(1, 6)))
	assert_eq(terrain.material_at(Vector2i(14, 6)), ROCK)
	assert_true(terrain.is_solid(Vector2i(14, 6)))
	assert_eq(terrain.material_at(Vector2i(1, 1)), OPEN)
	assert_false(terrain.is_solid(Vector2i(1, 1)))


func test_spoil_pile_is_not_solid():
	var terrain := _terrain(SOIL_MAP)
	_steps_to_dig(terrain, Vector2i(0, 0), 100)
	assert_eq(terrain.material_at(Vector2i(0, 0)), SPOIL_PILE)
	assert_false(terrain.is_solid(Vector2i(0, 0)))


func test_only_soil_is_diggable():
	var terrain := _terrain(FLOOR_MAP)
	assert_true(terrain.is_diggable(Vector2i(1, 6)))
	assert_false(terrain.is_diggable(Vector2i(14, 6)))
	assert_false(terrain.is_diggable(Vector2i(1, 1)))


# --- Density ----------------------------------------------------------------

func test_density_is_the_solid_fraction_of_the_3x3_block():
	var terrain := _terrain(FLOOR_MAP)
	assert_eq(terrain.density_at(Vector2i(2, 1)), 0.0, "open air")
	assert_eq(terrain.density_at(Vector2i(2, 6)), 1.0, "solid soil")
	# Rows 0-3 are open and rows 4-7 soil: the last open row sees one solid
	# row, the first soil row sees two.
	assert_almost_eq(terrain.density_at(Vector2i(2, 3)), 3.0 / 9.0, 1e-9)
	assert_almost_eq(terrain.density_at(Vector2i(2, 4)), 6.0 / 9.0, 1e-9)


func test_density_counts_outside_the_grid_as_solid_but_for_the_air_above():
	var terrain := _terrain(OPEN_MAP)
	assert_almost_eq(terrain.density_at(Vector2i(0, 7)), 5.0 / 9.0, 1e-9, "a corner at the bottom: five outside cells")
	assert_almost_eq(terrain.density_at(Vector2i(3, 7)), 3.0 / 9.0, 1e-9, "the bottom edge: three")
	assert_almost_eq(terrain.density_at(Vector2i(0, 0)), 2.0 / 9.0, 1e-9, "a corner at the top: two, and three of air")
	assert_almost_eq(terrain.density_at(Vector2i(3, 0)), 0.0, 1e-9, "the top edge")
	assert_almost_eq(_terrain(SOIL_MAP).density_at(Vector2i(3, 0)), 6.0 / 9.0, 1e-9, "the top of the ground is solid")


# --- Digging ----------------------------------------------------------------

func test_depth_is_in_tiles():
	var terrain := _terrain(SOIL_MAP)
	assert_eq(terrain.depth_of(Vector2i(0, 0)), 0.0)
	assert_eq(terrain.depth_of(Vector2i(0, 4)), 1.0)


func test_depth_zero_takes_the_base_dig_time():
	var terrain := _terrain(SOIL_MAP)
	var cell := Vector2i(0, 0)
	assert_eq(terrain.dig_time_at(cell), 2.0)
	# 2.0 seconds in 0.5 second steps: done on the 4th step, not before.
	assert_eq(_steps_to_dig(terrain, cell, 100), 4)


func test_dig_time_scales_with_depth():
	var terrain := _terrain({"width_tiles": 1, "height_tiles": 3})
	var cell := Vector2i(0, 8)
	# Row 8 is 2 tiles deep: 2.0 * (1.0 + 2 * 0.5) = 4.0 seconds, 8 steps.
	assert_eq(terrain.dig_time_at(cell), 4.0)
	assert_eq(_steps_to_dig(terrain, cell, 100), 8)


func test_progress_accumulates_between_calls():
	var terrain := _terrain(SOIL_MAP)
	var cell := Vector2i(0, 0)
	assert_false(terrain.apply_dig(cell, 0.5))
	assert_eq(terrain.dig_progress_at(cell), 0.25)
	assert_false(terrain.apply_dig(cell, 1.0))
	assert_eq(terrain.dig_progress_at(cell), 0.75)
	assert_eq(terrain.material_at(cell), SOIL)


func test_finished_cell_becomes_spoil_and_reports_once():
	var terrain := _terrain(SOIL_MAP)
	var cell := Vector2i(0, 0)
	assert_true(terrain.apply_dig(cell, 2.0))
	assert_eq(terrain.material_at(cell), SPOIL_PILE)
	assert_eq(terrain.dig_progress_at(cell), 0.0)
	assert_false(terrain.apply_dig(cell, 2.0), "a finished cell cannot finish again")
	assert_eq(terrain.material_at(cell), SPOIL_PILE)


func test_rock_open_and_outside_ignore_digging():
	var terrain := _terrain(FLOOR_MAP)
	for cell in [Vector2i(14, 6), Vector2i(1, 1), Vector2i(-1, 0)]:
		assert_false(terrain.apply_dig(cell, 100.0), "%s cannot be dug" % cell)
		assert_eq(terrain.dig_progress_at(cell), 0.0)
	assert_eq(terrain.material_at(Vector2i(14, 6)), ROCK)
	assert_eq(terrain.material_at(Vector2i(1, 1)), OPEN)


func test_non_positive_seconds_do_nothing():
	var terrain := _terrain(SOIL_MAP)
	var cell := Vector2i(0, 0)
	assert_false(terrain.apply_dig(cell, 0.0))
	assert_false(terrain.apply_dig(cell, -1.0))
	assert_eq(terrain.dig_progress_at(cell), 0.0)


func test_bite_digs_every_soil_cell_within_its_radius():
	var terrain := _terrain(SOIL_MAP)
	# Centre (1, 0.5), radius 0.3 tiles: the cell centres at x 0.875 and 1.125
	# on rows 0.375 and 0.625 are within it; nothing else is. Those rows are
	# 0.25 and 0.5 tiles deep, so they take 2.25 and 2.5 seconds.
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 1.0), [])
	var opened := terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 2.0)
	assert_eq(opened, [Vector2i(3, 1), Vector2i(4, 1), Vector2i(3, 2), Vector2i(4, 2)], "row-major order")
	for cell in opened:
		assert_eq(terrain.material_at(cell), SPOIL_PILE)
	assert_eq(terrain.material_at(Vector2i(2, 1)), SOIL, "just outside the bite")
	assert_eq(terrain.material_at(Vector2i(3, 0)), SOIL, "just outside the bite")


func test_soil_within_is_what_a_bite_there_opens():
	var terrain := _terrain(SOIL_MAP)
	var soil := terrain.soil_within(Vector2(1.0, 0.5), 0.3)
	assert_eq(soil.size(), 4, "the four cells of the test above")
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 100.0), soil)
	assert_eq(terrain.soil_within(Vector2(1.0, 0.5), 0.3), [], "nothing left to dig once it is open")


func test_soil_within_leaves_out_rock():
	var terrain := _terrain(FLOOR_MAP)
	var soil := terrain.soil_within(Vector2(3.5, 1.5), 0.6)
	assert_gt(soil.size(), 0, "there is soil around the rock")
	assert_false(soil.has(Vector2i(14, 6)), "the rock cell is not in it")


func test_a_bite_opens_whole_when_its_deepest_cell_is_done():
	var terrain := _terrain(SOIL_MAP)
	# The same bite as above, whose rows take 2.25 and 2.5 seconds. After 2.3
	# the upper row is done but waits for the lower.
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 2.3), [], "the upper row does not open on its own")
	assert_eq(terrain.material_at(Vector2i(3, 1)), SOIL)
	assert_eq(terrain.dig_progress_at(Vector2i(3, 1)), 1.0, "done, and waiting")
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 0.3).size(), 4, "all four cells together")
	assert_eq(terrain.dig_progress_at(Vector2i(3, 1)), 0.0, "progress resets once open")


func test_a_bite_opens_whole_over_part_dug_ground():
	var terrain := _terrain(SOIL_MAP)
	assert_false(terrain.apply_dig(Vector2i(3, 1), 2.2), "nearly dug already")
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 1.0), [], "it waits for the other three")
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 1.6).size(), 4)


func test_a_bite_ignores_non_positive_seconds():
	var terrain := _terrain(SOIL_MAP)
	terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 2.3)  # one row done and waiting
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, 0.0), [])
	assert_eq(terrain.apply_bite(Vector2(1.0, 0.5), 0.3, -1.0), [])
	assert_eq(terrain.dig_progress_at(Vector2i(3, 1)), 1.0)


func test_bite_leaves_rock():
	var terrain := _terrain(FLOOR_MAP)
	var opened := terrain.apply_bite(Vector2(3.5, 1.5), 0.6, 100.0)
	for cell in opened:
		assert_ne(cell, Vector2i(14, 6), "the rock cell is never opened")
	assert_eq(terrain.material_at(Vector2i(14, 6)), ROCK)
	assert_gt(opened.size(), 0, "the soil around the rock is dug")


# --- What hangs together ----------------------------------------------------

func test_a_hollow_is_all_the_open_ground_that_hangs_together():
	# Two short tunnels with soil between them.
	var terrain := _terrain({"width_tiles": 6, "height_tiles": 3, "pockets": [
		{"width": 1.0, "points": [[1.0, 1.5], [2.0, 1.5]]}, {"width": 1.0, "points": [[4.0, 1.5], [5.0, 1.5]]}]})
	var left := terrain.hollow_around(Vector2(1.5, 1.5))
	var right := terrain.hollow_around(Vector2(4.5, 1.5))
	assert_gt(left.size(), 20)
	assert_eq(left.size(), right.size())
	assert_almost_eq((left.size() + right.size()) / 16.0, terrain.open_area(), 1e-6, "together they are all there is")
	assert_true(Array(left).all(func(place: int) -> bool: return place % terrain.width < 12))
	assert_eq(terrain.hollow_around(Vector2(3.0, 1.5)).size(), 0, "in the soil there is none")
	# Dug through, they are one.
	terrain.apply_bite(Vector2(3.0, 1.5), 0.6, 1e6)
	assert_gt(terrain.hollow_around(Vector2(1.5, 1.5)).size(), left.size() + right.size())


# --- What hangs free --------------------------------------------------------------------------------

func _wide_soil() -> Terrain:
	return Terrain.from_dict({"width_tiles": 12, "height_tiles": 8}, {"cells_per_tile": 8, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0})


func test_a_small_piece_that_hangs_free_comes_loose():
	var terrain := _wide_soil()
	# All around a piece as large as half a tile.
	for i in range(24):
		terrain.hollow_out(Vector2(6.0, 4.0) + Vector2.from_angle(TAU * i / 24.0) * 0.8, 0.5)
	assert_true(terrain.is_solid(terrain.cell_at(Vector2(6.0, 4.0))))
	var pieces := terrain.take_loose_pieces()
	assert_eq(pieces.size(), 1)
	assert_between(pieces[0].size(), 10, Terrain.PILLAR)
	assert_false(terrain.is_solid(terrain.cell_at(Vector2(6.0, 4.0))))
	assert_eq(terrain.take_loose_pieces().size(), 0, "and that is it")


func test_a_pillar_stays_and_so_does_whatever_hangs_together_with_the_ground():
	var terrain := _wide_soil()
	for i in range(48):
		terrain.hollow_out(Vector2(6.0, 4.0) + Vector2.from_angle(TAU * i / 48.0) * 1.6, 0.5)
	assert_eq(terrain.take_loose_pieces().size(), 0, "that is a pillar")
	assert_true(terrain.is_solid(terrain.cell_at(Vector2(6.0, 4.0))))
	terrain = _wide_soil()
	for i in range(16):
		terrain.hollow_out(Vector2(6.0, 4.0) + Vector2.from_angle(TAU * i / 24.0) * 0.8, 0.5)
	assert_eq(terrain.take_loose_pieces().size(), 0, "and this one still holds on")
