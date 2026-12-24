extends GutTest
# PheromoneField tests (DESIGN.md §5, §13): scent is laid, spreads, fades, and stays
# out of the ground.

const DT := 0.05  # one tick at 20 Hz
# Fades so slowly that nothing is lost in a test.
const LASTING := 1e9


func _field(rate: float, half_life: float, size := Vector2i(21, 15), open_tiles := PackedByteArray()) -> PheromoneField:
	return PheromoneField.from_dict(size, open_tiles, {"diffusion_rate": rate, "forage_half_life": half_life})


func _run(field: PheromoneField, seconds: float) -> void:
	for i in range(roundi(seconds / DT)):
		field.update(DT)


# The middle of a tile.
func _tile(x: int, y: int) -> Vector2:
	return Vector2(x + 0.5, y + 0.5)


# --- Laying and smelling --------------------------------------------------------

func test_scent_laid_in_the_middle_of_a_tile_is_all_there():
	var field := _field(0.0, LASTING)
	field.lay(_tile(4, 3), 2.0)
	assert_almost_eq(field.at(_tile(4, 3)), 2.0, 1e-6)
	assert_eq(field.at(_tile(5, 3)), 0.0)
	assert_almost_eq(field.at(Vector2(5.0, 3.5)), 1.0, 1e-6, "half way to the next tile")


func test_scent_laid_between_tiles_is_shared_by_nearness():
	var field := _field(0.0, LASTING)
	field.lay(Vector2(4.75, 3.5), 4.0)
	assert_almost_eq(field.at(_tile(4, 3)), 3.0, 1e-6)
	assert_almost_eq(field.at(_tile(5, 3)), 1.0, 1e-6)
	field.lay(Vector2(10.0, 10.0), 4.0)
	for tile: Vector2 in [_tile(9, 9), _tile(10, 9), _tile(9, 10), _tile(10, 10)]:
		assert_almost_eq(field.at(tile), 1.0, 1e-6)


func test_nothing_is_laid_or_smelled_off_the_map():
	var field := _field(0.0, LASTING)
	field.lay(Vector2(-0.1, 3.0), 5.0)
	field.lay(Vector2(3.0, 15.2), 5.0)
	assert_eq(field.total(), 0.0)
	assert_eq(field.at(Vector2(30, 3)), 0.0)
	field.lay(Vector2(0.1, 0.1), 5.0)
	assert_almost_eq(field.total(), 5.0, 1e-6, "in the corner all of it stays on the map")
	assert_almost_eq(field.at(Vector2(0.1, 0.1)), 5.0, 1e-6)


# --- Spreading --------------------------------------------------------------------

func test_spreading_alone_loses_nothing():
	var field := _field(0.5, LASTING)
	field.lay(_tile(10, 7), 1000.0)
	field.lay(_tile(0, 14), 1000.0)
	_run(field, 60.0)
	assert_lt(field.at(_tile(10, 7)), 100.0, "it has spread")
	assert_almost_eq(field.total(), 2000.0, 1.0)


func test_scent_spreads_evenly_to_all_sides():
	var field := _field(0.2, LASTING)
	field.lay(_tile(10, 7), 100.0)
	_run(field, 20.0)
	for offset: Vector2 in [Vector2(0, 1), Vector2(2, 0), Vector2(1, 2)]:
		var here := field.at(_tile(10, 7) + offset)
		assert_gt(here, 0.0)
		for turned: Vector2 in [-offset, Vector2(-offset.y, offset.x), Vector2(offset.y, -offset.x)]:
			assert_almost_eq(field.at(_tile(10, 7) + turned), here, 1e-3)


func test_the_shipped_rates_make_a_trail_a_tile_or_two_wide():
	# DESIGN.md §5.3. The trail runs across the map; how far it has spread is the
	# spread of its scent across it, after the time in which half of it fades.
	var pheromone: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))["pheromone"]
	var field := PheromoneField.from_dict(Vector2i(5, 41), PackedByteArray(), pheromone)
	for x in range(5):
		field.lay(_tile(x, 20), 10.0)
	_run(field, float(pheromone["forage_half_life"]))
	assert_almost_eq(field.total(), 25.0, 0.5, "half of it has faded")
	var spread := 0.0
	for y in range(41):
		spread += field.at(_tile(2, y)) * (y - 20) * (y - 20)
	assert_between(sqrt(spread / (field.total() / 5.0)), 1.0, 2.0)


# --- Walls ------------------------------------------------------------------------

func test_scent_stays_out_of_the_ground():
	# Two tunnels, rows 0 and 2, with solid ground between them, and a hole at x = 6.
	var open := PackedByteArray()
	for y in range(3):
		for x in range(7):
			open.append(1 if y != 1 or x == 6 else 0)
	var field := _field(0.5, LASTING, Vector2i(7, 3), open)
	field.lay(Vector2(0.5, 0.9), 100.0)
	assert_almost_eq(field.at(_tile(0, 0)), 100.0, 1e-3, "what would go into the ground stays in the tunnel")
	field.lay(Vector2(3.5, 1.5), 100.0)
	assert_almost_eq(field.total(), 100.0, 1e-3, "none is laid in the ground")
	_run(field, 4.0)
	assert_eq(field.at(_tile(0, 2)), 0.0, "the way round takes longer than that")
	_run(field, 200.0)
	assert_almost_eq(field.total(), 100.0, 0.1)
	assert_gt(field.at(_tile(0, 2)), 1.0, "in the other tunnel by way of the hole")
	for x in range(6):
		assert_eq(field.snapshot()[7 + x], 0.0)


func test_scent_gets_into_ground_that_is_dug_open():
	var terrain := Terrain.from_dict({"width_tiles": 5, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[-1, 1.5], [6, 1.5]]}]},
		{"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0})
	assert_eq(terrain.open_tiles, PackedByteArray([0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	var field := _field(0.5, LASTING, Vector2i(5, 4), terrain.open_tiles)
	field.lay(_tile(2, 1), 10.0)
	_run(field, 5.0)
	assert_eq(field.at(_tile(2, 2)), 0.0)
	terrain.apply_bite(_tile(2, 2), 0.4, 1000.0)
	_run(field, 5.0)
	assert_gt(field.at(_tile(2, 2)), 0.1)


# --- Fading -----------------------------------------------------------------------

func test_half_of_it_is_gone_after_a_half_life_and_nearly_all_after_seven():
	var field := _field(0.02, 30.0)
	field.lay(_tile(10, 7), 100.0)
	_run(field, 30.0)
	assert_almost_eq(field.total(), 50.0, 0.5)
	_run(field, 180.0)
	assert_lt(field.total(), 1.0)


func test_a_trail_is_gone_altogether_in_the_end():
	var field := _field(0.1, 5.0)
	field.lay(_tile(10, 7), 100.0)
	_run(field, 150.0)
	assert_eq(field.total(), 0.0)


# --- Tuning -----------------------------------------------------------------------

func test_new_rates_are_taken_between_ticks():
	var field := _field(0.0, LASTING)
	field.lay(_tile(10, 7), 100.0)
	assert_true(field.retune({"diffusion_rate": 0.0, "forage_half_life": 10.0}))
	_run(field, 10.0)
	assert_almost_eq(field.total(), 50.0, 0.5)


func test_impossible_rates_are_rejected():
	for bad in [[{"diffusion_rate": 0.1}, "missing \"forage_half_life\""],
			[{"diffusion_rate": 0.1, "forage_half_life": 0.0}, "forage_half_life must be above 0"],
			[{"diffusion_rate": 0.9, "forage_half_life": 60.0}, "diffusion_rate must be at most 0.8"]]:
		assert_null(PheromoneField.from_dict(Vector2i(4, 4), PackedByteArray(), bad[0]))
		assert_push_error(bad[1])
