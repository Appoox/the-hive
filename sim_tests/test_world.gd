extends GutTest
# World tests (DESIGN.md §3, §15 items 7 and 8): building a world from the map
# and tuning, the tick, input reaching the possessed ant, TILE_DUG events, new
# tuning between ticks, and determinism: the same seed and inputs give a
# byte-identical world.

const SHIPPED_MAP_PATH := "res://data/maps/handmade_colony.json"
const SHIPPED_TUNING_PATH := "res://data/tuning.json"

# Round numbers so timings are easy to reason about: 20 ticks is one second,
# the ant crawls 1 tile per second, and one dig bite takes 1 second.
# Deliberately not data/tuning.json: these tests pin behaviour, and tuning
# values are meant to move.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 1.0, "turn_rate": PI, "corner_ease": 0.5, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 0.0, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5},
	"terrain": {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
		"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0},
}
# 12 x 5 tiles: a floor at y = 2 that steps down to y = 3 at x = 4, so a run
# crosses an outside corner. The ant starts on the upper floor at x = 1.
const STEP_MAP := {"width_tiles": 12, "height_tiles": 5, "ant_start": [1.0, 1.5],
	"chambers": [{"centre_x": 6, "floor_y": 2.0, "width": 40, "height": 10},
		{"centre_x": 8, "floor_y": 3.0, "width": 8, "height": 3}]}


func _load_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "%s should parse to a JSON object" % path)
	return parsed if parsed is Dictionary else {}


func _world(map: Dictionary = STEP_MAP, tuning: Dictionary = TUNING) -> World:
	return World.from_dict(map, tuning)


func _possessed(world: World) -> Ant:
	return world.find_ant(world.possessed_id)


# A fixed run of 300 ticks: right across the step's corner, a wiggle, back
# left, then holding dig for long enough to open several bites, the later ones
# aimed.
func _run() -> Array[TickInput]:
	var inputs: Array[TickInput] = []
	for i in range(300):
		if i < 80:
			inputs.append(TickInput.new(Vector2(1, 0)))
		elif i < 100:
			inputs.append(TickInput.new(Vector2(0.3, -1)))
		elif i < 150:
			inputs.append(TickInput.new(Vector2(-1, 0.2)))
		elif i < 230:
			inputs.append(TickInput.new(Vector2.ZERO, true))
		else:
			inputs.append(TickInput.new(Vector2.ZERO, true, Vector2(1, 0.4)))
	return inputs


# Everything a world's outcome is made of, as bytes: the tick, the RNG, every
# ant field, every cell's material and dig progress, and the undrained events.
# Drains the events, so call it once, at the end.
func _fingerprint(world: World) -> PackedByteArray:
	var state := [world.tick_count, world.world_seed, world.rng_state(), world.possessed_id]
	for scene in world.scenes:
		state.append(scene.id)
		for ant in scene.ants:
			state.append([ant.id, ant.position, ant.square, ant.segment_index, ant.normal,
				ant.display_normal, ant.facing_sign, ant.heading, ant.move_intent, ant.dig_intent, ant.dig_aim,
				ant.digging, ant.bite_centre, ant.dig_direction, ant.crossing, ant.landing, ant.hole_distance,
				ant.roll, ant.followed_drag, ant.followed_normal, ant.facing_gap_time])
		state.append(scene.terrain.materials_snapshot())
		var progress := PackedFloat64Array()
		for y in range(scene.terrain.height):
			for x in range(scene.terrain.width):
				progress.append(scene.terrain.dig_progress_at(Vector2i(x, y)))
		state.append(progress)
	for event in world.drain_events():
		state.append([event.type, event.scene_id, event.position, event.subject_id])
	return var_to_bytes(state)


# --- Building ---------------------------------------------------------------

func test_shipped_map_and_tuning_build_a_world():
	var tuning := _load_json(SHIPPED_TUNING_PATH)
	var world := World.from_dict(_load_json(SHIPPED_MAP_PATH), tuning)
	assert_not_null(world)
	if world == null:
		return
	assert_eq(world.tick_hz, int(tuning["sim"]["tick_hz"]))
	assert_eq(world.world_seed, int(tuning["sim"]["default_seed"]))
	assert_eq(world.scenes.size(), 1, "v0.1 has the nest only")
	assert_eq(world.scenes[0].id, SceneSim.SceneId.NEST)
	var ant := _possessed(world)
	assert_not_null(ant, "the possessed ant exists")
	if ant == null:
		return
	assert_true(ant.is_on_surface())
	assert_almost_eq(ant.normal, Vector2(0, -1), Vector2(1e-4, 1e-4), "it starts standing on a chamber floor")


func test_the_ant_starts_on_the_surface_nearest_ant_start():
	var ant := _possessed(_world())
	assert_almost_eq(ant.position, Vector2(1.0, 2.0), Vector2(1e-4, 1e-4), "dropped onto the floor below [1, 1.5]")


func test_a_tick_is_one_tick_hz_th_of_a_second():
	var world := _world()
	assert_almost_eq(world.tick_seconds, 0.05, 1e-12)
	world.tick(TickInput.new())
	world.tick(TickInput.new())
	assert_eq(world.tick_count, 2)


# --- Input ------------------------------------------------------------------

func test_input_steers_the_possessed_ant():
	var world := _world()
	var ant := _possessed(world)
	for i in range(20):
		world.tick(TickInput.new(Vector2(1, 0)))
	assert_almost_eq(ant.position.x, 2.0, 1e-4, "one second at 1 tile per second, from x = 1")


func test_input_holds_for_its_own_tick_only():
	var world := _world()
	var ant := _possessed(world)
	world.tick(TickInput.new(Vector2(1, 0)))
	var after_drag := ant.position
	world.tick(TickInput.new())
	assert_eq(ant.position, after_drag, "no drag this tick, so no movement")


# --- Events -----------------------------------------------------------------

func test_digging_reports_one_tile_dug_event_per_bite():
	var world := _world()
	var ant := _possessed(world)
	var feet := ant.position
	for i in range(25):  # one bite takes 20 ticks
		world.tick(TickInput.new(Vector2.ZERO, true))
	var events := world.drain_events()
	assert_eq(events.size(), 1)
	if events.size() != 1:
		return
	var event := events[0]
	assert_eq(event.type, SimEvent.Type.TILE_DUG)
	assert_eq(event.scene_id, SceneSim.SceneId.NEST)
	assert_eq(event.subject_id, ant.id, "the subject is the ant that dug")
	assert_almost_eq(event.position, feet + Vector2(0, 0.3), Vector2(1e-4, 1e-4),
		"at the bite's centre, a bite radius below the ant's feet")


func test_input_aims_the_possessed_ants_dig():
	var world := _world()
	var feet := _possessed(world).position
	for i in range(25):  # one bite takes 20 ticks
		world.tick(TickInput.new(Vector2.ZERO, true, Vector2(1, 2)))
	var events := world.drain_events()
	assert_eq(events.size(), 1)
	if events.size() != 1:
		return
	assert_almost_eq(events[0].position, feet + Vector2(1, 2).normalized() * 0.3, Vector2(1e-4, 1e-4),
		"the bite went toward the aim, not straight down")


func test_a_bite_opens_cells_only_within_dig_bite_radius_of_its_event():
	# After a TILE_DUG event game/ redraws this circle and nothing else, so a
	# cell opened outside it would go on being drawn as solid ground.
	var world := _world()
	var terrain := world.scenes[0].terrain
	var before := terrain.materials_snapshot()
	for i in range(25):  # one bite takes 20 ticks
		world.tick(TickInput.new(Vector2.ZERO, true))
	var after := terrain.materials_snapshot()
	var events := world.drain_events()
	assert_eq(events.size(), 1)
	if events.size() != 1:
		return
	var opened := 0
	for y in range(terrain.height):
		for x in range(terrain.width):
			if after[y * terrain.width + x] == before[y * terrain.width + x]:
				continue
			opened += 1
			var distance := terrain.cell_centre(Vector2i(x, y)).distance_to(events[0].position)
			assert_lte(distance, world.dig_bite_radius(), "cell (%d, %d)" % [x, y])
	assert_gt(opened, 0, "the bite opened something")


func test_no_digging_no_events():
	var world := _world()
	for i in range(40):
		world.tick(TickInput.new(Vector2(1, 0)))
	assert_eq(world.drain_events().size(), 0)


func test_draining_empties_the_list():
	var world := _world()
	for i in range(25):
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_eq(world.drain_events().size(), 1)
	assert_eq(world.drain_events().size(), 0, "already drained")


# --- New tuning between ticks ------------------------------------------------

# A copy of TUNING with one value changed.
func _tuned(section: String, key: String, value) -> Dictionary:
	var tuning := TUNING.duplicate(true)
	tuning[section][key] = value
	return tuning


func test_new_movement_values_are_in_force_from_the_next_tick():
	var world := _world()
	var ant := _possessed(world)
	world.tick(TickInput.new(Vector2(1, 0)))
	assert_almost_eq(ant.position.x, 1.05, 1e-4)
	assert_true(world.retune(_tuned("movement", "crawl_speed", 2.0)))
	assert_almost_eq(ant.position.x, 1.05, 1e-4, "retuning moves nothing by itself")
	world.tick(TickInput.new(Vector2(1, 0)))
	assert_almost_eq(ant.position.x, 1.15, 1e-4, "2 tiles per second now")


func test_a_new_dig_time_carries_on_a_dig_in_progress():
	var world := _world()
	for i in range(10):  # half of a one-second bite
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_true(world.retune(_tuned("terrain", "dig_time_base", 4.0)))
	for i in range(39):  # the other half takes two seconds, 40 ticks
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_eq(world.drain_events().size(), 0, "not open yet")
	for i in range(2):  # one to spare, for rounding
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_eq(world.drain_events().size(), 1)


func test_new_values_are_taken_all_together_or_not_at_all():
	# Good values for both classes that check some, along with one bad one.
	for bad in [["terrain", "dig_time_base", 0.0, "dig_time_base must be above 0"],
			["terrain", "dig_bite_radius", 0.0, "dig_bite_radius must be above 0"],
			["movement", "turn_rate", 0.0, "turn_rate must be above 0"]]:
		var world := _world()
		var tuning := _tuned("movement", "crawl_speed", 2.0)
		tuning["terrain"]["dig_bite_radius"] = 0.5
		tuning["terrain"]["dig_time_base"] = 3.0
		tuning[bad[0]][bad[1]] = bad[2]
		assert_false(world.retune(tuning), bad[1])
		assert_push_error(bad[3])
		world.tick(TickInput.new(Vector2(1, 0)))
		assert_almost_eq(_possessed(world).position.x, 1.05, 1e-4, "still 1 tile per second")
		assert_eq(world.dig_bite_radius(), 0.3)
		assert_eq(world.scenes[0].terrain.dig_time_at(Vector2i.ZERO), 1.0)


func test_what_the_world_was_built_from_cannot_be_retuned():
	for change in [["sim", "tick_hz", 30, "tick_hz and default_seed cannot change"],
			["sim", "default_seed", 1, "tick_hz and default_seed cannot change"],
			["terrain", "cells_per_tile", 8, "cells_per_tile cannot change"]]:
		var world := _world()
		assert_false(world.retune(_tuned(change[0], change[1], change[2])), change[1])
		assert_push_error(change[3])
		assert_eq(world.tick_hz, 20)


func test_retuning_to_the_same_values_changes_nothing():
	var first := _world()
	var second := _world()
	for input in _run():
		first.tick(input)
		assert_true(second.retune(TUNING))
		second.tick(input)
	assert_true(_fingerprint(first) == _fingerprint(second))


# --- Determinism ------------------------------------------------------------

func test_the_same_seed_and_inputs_give_byte_identical_worlds():
	# Side by side, tick for tick, so that any state the two worlds shared
	# would show up as a difference.
	var first := _world()
	var second := _world()
	for input in _run():
		first.tick(input)
		second.tick(input)
	var first_bytes := _fingerprint(first)
	assert_gt(first_bytes.size(), 0)
	assert_true(first_bytes == _fingerprint(second), "byte-identical after the same run")


func test_a_different_run_gives_a_different_world():
	# Guards the test above: if the fingerprint left out what the run changes,
	# any two runs would look identical.
	var first := _world()
	var second := _world()
	for input in _run():
		first.tick(input)
		second.tick(TickInput.new(input.move * 0.5, input.dig, input.aim))
	assert_false(_fingerprint(first) == _fingerprint(second))


func test_the_seed_comes_from_tuning_and_sets_the_rng():
	var other_seed := TUNING.duplicate(true)
	other_seed["sim"]["default_seed"] = 8472
	var world := _world()
	assert_eq(world.world_seed, 8471)
	assert_ne(world.rng_state(), _world(STEP_MAP, other_seed).rng_state())


# --- Rejections -------------------------------------------------------------

func test_missing_sim_tuning_is_rejected():
	var tuning := TUNING.duplicate(true)
	tuning["sim"].erase("tick_hz")
	assert_null(_world(STEP_MAP, tuning))
	assert_push_error("missing \"tick_hz\"")


func test_fractional_tick_hz_is_rejected():
	var tuning := TUNING.duplicate(true)
	tuning["sim"]["tick_hz"] = 20.5
	assert_null(_world(STEP_MAP, tuning))
	assert_push_error("tick_hz must be a whole number")


func test_zero_tick_hz_is_rejected():
	var tuning := TUNING.duplicate(true)
	tuning["sim"]["tick_hz"] = 0
	assert_null(_world(STEP_MAP, tuning))
	assert_push_error("tick_hz must be a whole number")


func test_fractional_seed_is_rejected():
	var tuning := TUNING.duplicate(true)
	tuning["sim"]["default_seed"] = 1.5
	assert_null(_world(STEP_MAP, tuning))
	assert_push_error("default_seed must be a whole number")


func test_missing_ant_start_is_rejected():
	var map := STEP_MAP.duplicate(true)
	map.erase("ant_start")
	assert_null(_world(map))
	assert_push_error("needs \"ant_start\"")


func test_ant_start_must_be_a_pair():
	var map := STEP_MAP.duplicate(true)
	map["ant_start"] = [1.0]
	assert_null(_world(map))
	assert_push_error("needs \"ant_start\"")


func test_a_map_with_no_surface_is_rejected():
	assert_null(_world({"width_tiles": 4, "height_tiles": 2, "ant_start": [1, 1]}))
	assert_push_error("no surface to put the ant on")


func test_bad_terrain_tuning_is_rejected():
	var tuning := TUNING.duplicate(true)
	tuning["terrain"].erase("cells_per_tile")
	assert_null(_world(STEP_MAP, tuning))
	assert_push_error("missing \"cells_per_tile\"")
