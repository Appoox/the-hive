extends GutTest
# Movement and Ant tests (DESIGN.md §6.1, §15 items 5, 6 and 8): crawling on
# the outline, corners, the keep-going rule, turning round, the body swinging
# round corners, stepping across a gap, digging under the feet, going into the
# hole, aiming a dig, re-attaching, and determinism.
# Vector2 is 32-bit float in Godot, so positions are compared to within 1e-4.

const DT := 0.05  # one tick at 20 Hz
# Round numbers so timings are easy to reason about: 1 tile per second,
# turning round (PI radians) takes 1 second, a 90 degree swing 0.5 seconds.
# Steps across a gap are off but in their own tests, so that the others say what
# an ant does on its surface.
const MOVEMENT_TUNING := {"crawl_speed": 1.0, "turn_rate": PI, "corner_ease": 0.5, "perpendicular_deadzone_deg": 20.0,
	"step_across_reach": 0.0, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0, "stroke_dig_time": 0.4}
# The shipped starting values, for tests of what a whole tunnel turns out like.
# Depth scaling is on: it makes the cells of one bite take different times, most
# of all from top to bottom, so digging sideways or up is where a bite that
# opened piecemeal would show.
const TUNNEL_TUNING := {"cells_per_tile": 8, "dig_time_base": 2.0, "dig_depth_multiplier": 0.05, "dig_bite_radius": 0.6,
	"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0, "stroke_dig_time": 0.4}

# 8 x 4 tiles: open above y = 2, soil below. A flat floor at y = 2, the map's
# edges as walls and ceiling.
const FLOOR_MAP := {"width_tiles": 8, "height_tiles": 4,
	"chambers": [{"centre_x": 4, "floor_y": 2.0, "width": 40, "height": 10}]}
# 12 x 5 tiles: a floor at y = 2 that steps down to y = 3 at x = 4, for an
# outside (convex) corner at the top of the step.
const STEP_MAP := {"width_tiles": 12, "height_tiles": 5,
	"chambers": [{"centre_x": 6, "floor_y": 2.0, "width": 40, "height": 10},
		{"centre_x": 8, "floor_y": 3.0, "width": 8, "height": 3}]}

var terrain: Terrain
var movement: Movement


func _setup(map: Dictionary) -> void:
	terrain = Terrain.from_dict(map, TERRAIN_TUNING)
	movement = Movement.from_dict(MOVEMENT_TUNING, TERRAIN_TUNING)


func _ant_at(pos: Vector2) -> Ant:
	var ant := Ant.new(1)
	assert_true(movement.place(ant, terrain, pos), "the ant finds a surface")
	return ant


func _ticks(ant: Ant, count: int) -> void:
	for i in range(count):
		movement.step(ant, terrain, DT)


func _distance_to_surface(ant: Ant) -> float:
	return Surface.nearest(terrain, ant.position)["distance"]


# Holds dig until `count` bites have opened and the ant has crawled to the far
# end of the last hole. Returns where it started and then each far end. Checks on
# the way that it never passes through ground.
func _dig_bites(ant: Ant, count: int) -> Array[Vector2]:
	var places: Array[Vector2] = [ant.position]
	ant.dig_intent = true
	for i in range(3000):
		var was_entering := ant.is_on_its_way()
		movement.step(ant, terrain, DT)
		# Within a cell of the outline a solid cell can still be open ground: the
		# outline is smoothed, so on a slope it cuts through cells.
		if ant.crossing and terrain.is_solid(terrain.cell_at(ant.position)) \
				and _distance_to_surface(ant) > 1.0 / terrain.cells_per_tile:
			fail_test("crossed solid ground at %s, bite %d" % [ant.position, places.size()])
		if was_entering and not ant.is_on_its_way():
			places.append(ant.position)
			if places.size() > count:
				return places
	fail_test("only %d of %d bites opened" % [places.size() - 1, count])
	return places


# A map with a straight corridor, 3 tiles wide if not said otherwise, through
# (12, 12). The surface at (12, 12) + inward * 1.5 faces back along `inward`, so
# digging there goes that way: 0 degrees digs right, 90 down, 180 left, 270 up.
func _corridor_map(inward: Vector2, width := 3.0) -> Dictionary:
	var along := inward.orthogonal() * 7.0
	return {"width_tiles": 24, "height_tiles": 24, "tunnels": [
		{"width": width, "points": [[12 - along.x, 12 - along.y], [12 + along.x, 12 + along.y]]}]}


# --- Placing ----------------------------------------------------------------

func test_place_puts_the_ant_on_the_nearest_surface():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 1.6))
	assert_almost_eq(ant.position, Vector2(3.0, 2.0), Vector2(1e-4, 1e-4))
	assert_almost_eq(ant.normal, Vector2(0, -1), Vector2(1e-4, 1e-4))
	assert_eq(ant.display_normal, ant.normal, "the body starts settled")


func test_place_fails_without_any_surface():
	_setup({"width_tiles": 2, "height_tiles": 2})
	assert_false(movement.place(Ant.new(1), terrain, Vector2(1, 1)))


# --- Crawling ---------------------------------------------------------------

func test_crawls_at_crawl_speed_along_a_floor():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(2.0, 2.0))
	ant.move_intent = Vector2(1, 0)
	_ticks(ant, 20)
	assert_almost_eq(ant.position, Vector2(3.0, 2.0), Vector2(1e-4, 1e-4), "one second at one tile per second")


func test_a_shorter_drag_crawls_slower():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(2.0, 2.0))
	ant.move_intent = Vector2(0.5, 0)
	_ticks(ant, 20)
	assert_almost_eq(ant.position.x, 2.5, 1e-4)


func test_no_drag_no_movement():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(2.0, 2.0))
	_ticks(ant, 20)
	assert_almost_eq(ant.position, Vector2(2.0, 2.0), Vector2(1e-4, 1e-4))


func test_an_outside_corner_is_crossed_without_leaving_the_surface():
	_setup(STEP_MAP)
	var ant := _ant_at(Vector2(1.0, 2.0))
	ant.move_intent = Vector2(1, 0)
	var saw_the_wall := false
	for i in range(120):
		movement.step(ant, terrain, DT)
		assert_lt(_distance_to_surface(ant), 1e-4, "still on the surface at tick %d" % i)
		if ant.normal.x > 0.9:
			saw_the_wall = true
	assert_true(saw_the_wall, "went down the face of the step")
	assert_almost_eq(ant.position.y, 3.0, 1e-4, "on the lower floor")
	assert_gt(ant.position.x, 5.0)
	assert_almost_eq(ant.normal, Vector2(0, -1), Vector2(1e-4, 1e-4))


# --- Keep going -------------------------------------------------------------

func test_a_perpendicular_drag_keeps_the_ant_going():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(2.0, 2.0))
	ant.move_intent = Vector2(0, -1)  # straight up, off a floor
	_ticks(ant, 20)
	assert_almost_eq(ant.position.x, 3.0, 1e-4, "kept going the way it faced")


func test_dragging_into_a_wall_climbs_it():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(6.0, 2.0))
	ant.move_intent = Vector2(1, 0)
	var climbed := false
	for i in range(100):
		movement.step(ant, terrain, DT)
		assert_lt(_distance_to_surface(ant), 1e-4, "still on the surface at tick %d" % i)
		if ant.position.y < 1.0:
			climbed = true
			break
	assert_true(climbed, "went up the map's right edge")
	assert_almost_eq(ant.position.x, 8.0, 1e-4, "on the wall")


func test_dragging_along_a_ceiling_crawls_along_it():
	_setup({"width_tiles": 8, "height_tiles": 4,
		"tunnels": [{"width": 2, "points": [[-2, 3], [10, 3]]}]})
	var ant := _ant_at(Vector2(3.0, 2.0))
	assert_almost_eq(ant.normal, Vector2(0, 1), Vector2(1e-4, 1e-4), "on the ceiling")
	ant.move_intent = Vector2(1, 0)
	_ticks(ant, 40)  # one second to turn round, then one second of crawling
	assert_almost_eq(ant.position, Vector2(4.0, 2.0), Vector2(1e-3, 1e-3))


# --- Turning round ----------------------------------------------------------

func test_reversing_turns_on_the_spot_before_crawling():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.move_intent = Vector2(-1, 0)
	_ticks(ant, 19)
	assert_almost_eq(ant.position.x, 3.0, 1e-4, "still turning after 0.95 s")
	assert_gt(ant.facing(), -1.0, "not yet fully round")
	_ticks(ant, 21)
	assert_eq(ant.facing(), -1.0, "fully round")
	assert_lt(ant.position.x, 3.0, "then crawls back")


# --- The body ---------------------------------------------------------------

func test_the_body_swings_ninety_degrees_in_corner_ease():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.display_normal = Vector2(1, 0)  # 90 degrees off the floor's normal
	_ticks(ant, 5)  # a quarter second: half of corner_ease
	assert_almost_eq(ant.display_normal.angle_to(ant.normal), -PI / 4.0, 1e-4, "half way round")
	_ticks(ant, 5)
	assert_almost_eq(ant.display_normal, ant.normal, Vector2(1e-6, 1e-6), "round after corner_ease")
	_ticks(ant, 1)
	assert_eq(ant.display_normal, ant.normal, "and snapped exactly onto it, despite float rounding")


# --- Stepping across a gap ----------------------------------------------------

# As _setup, but the ant steps across gaps up to 1.6 tiles wide.
func _setup_reach(map: Dictionary, crawl_speed := 1.0, terrain_tuning := TERRAIN_TUNING) -> void:
	terrain = Terrain.from_dict(map, terrain_tuning)
	movement = _movement_reaching(1.6, crawl_speed)


func _movement_reaching(reach: float, crawl_speed := 1.0) -> Movement:
	var tuning := MOVEMENT_TUNING.duplicate()
	tuning["step_across_reach"] = reach
	tuning["crawl_speed"] = crawl_speed
	return Movement.from_dict(tuning, TERRAIN_TUNING)


# Drags the ant one way for `ticks` ticks. Returns how often it set off across a
# gap. Checks every tick that it goes no faster than it crawls, that it is on the
# surface or in the air, never in the ground, and that it never steps further
# than its reach.
func _drag(ant: Ant, drag: Vector2, ticks: int) -> int:
	var times := 0
	ant.move_intent = drag
	for i in range(ticks):
		var before := ant.position
		var landing := ant.landing if ant.crossing else Vector2.INF
		movement.step(ant, terrain, DT)
		if ant.crossing and ant.landing != landing:
			times += 1
			if ant.position.distance_to(ant.landing) > movement.step_across_reach:
				fail_test("stepped too far, from %s to %s" % [ant.position, ant.landing])
		var moved := ant.position.distance_to(before)
		if moved > movement.crawl_speed * DT + 1e-4:
			fail_test("moved %s tiles in a tick, at %s" % [moved, ant.position])
		if not ant.crossing and _distance_to_surface(ant) > 1e-4:
			fail_test("off the surface without crossing, at %s" % ant.position)
		# As in _dig_bites, a solid cell can be open ground close to the outline.
		if ant.crossing and terrain.is_solid(terrain.cell_at(ant.position)) \
				and _distance_to_surface(ant) > 1.0 / terrain.cells_per_tile:
			fail_test("crossed solid ground at %s" % ant.position)
	return times


func test_a_drag_straight_away_steps_across_to_the_facing_surface():
	for degrees in range(0, 360, 30):
		var inward := Vector2.from_angle(deg_to_rad(degrees))
		_setup_reach(_corridor_map(inward, 1.25))
		for facing_sign: int in [1, -1]:
			var case := "off a surface facing %d degrees, facing %d: " % [degrees - 180, facing_sign]
			var ant := _ant_at(Vector2(12, 12) + inward * 0.625)
			ant.facing_sign = facing_sign
			ant.heading = 0.0 if facing_sign > 0 else PI
			var start := ant.position
			var way := ant.normal.orthogonal() * -facing_sign  # The way it faces.
			assert_eq(_drag(ant, -inward, 9), 0, case + "first it turns to face across, a quarter turn")
			assert_eq(ant.position, start, case + "standing still")
			assert_eq(_drag(ant, -inward, 30), 1, case + "then it steps across")
			assert_gt((ant.position - start).dot(-inward), 1.0, case + "to the other side")
			var landed := ant.position
			assert_eq(_drag(ant, -inward, 20), 0, case + "and stays there")
			assert_almost_eq((ant.position - landed).dot(way), 1.0, 0.1, case + "going the way it was facing")


func test_only_a_surface_within_reach_is_stepped_across_to():
	# 3 tiles wide, and a reach of 1.6.
	_setup_reach(_corridor_map(Vector2(0, 1)))
	var ant := _ant_at(Vector2(9, 13.5))
	assert_eq(_drag(ant, Vector2(0, -1), 60), 0)
	assert_almost_eq(ant.position, Vector2(12, 13.5), Vector2(1e-3, 1e-3), "it keeps going the way it was")


func test_a_reach_of_0_keeps_an_ant_on_its_surface():
	_setup_reach(_corridor_map(Vector2(0, 1), 1.25))
	movement = _movement_reaching(0.0)
	var ant := _ant_at(Vector2(9, 12.625))
	assert_eq(_drag(ant, Vector2(0, -1), 60), 0)
	assert_almost_eq(ant.position.x, 12.0, 1e-3, "it keeps going the way it was")


func test_a_thumb_that_only_sweeps_past_does_not_send_it_across():
	_setup_reach(_corridor_map(Vector2(0, 1), 1.25))
	var ant := _ant_at(Vector2(10, 12.625))
	assert_eq(_drag(ant, Vector2(1, 0), 10), 0)
	# Twice up for less than the quarter turn. The two do not add up.
	assert_eq(_drag(ant, Vector2(0, -1), 6), 0)
	assert_eq(_drag(ant, Vector2(1, 0), 2), 0)
	assert_eq(_drag(ant, Vector2(0, -1), 6), 0)
	assert_eq(_drag(ant, Vector2(-1, 0), 60), 0, "back the way it came")
	assert_gt(ant.position.y, 12.5, "still on the floor")
	assert_lt(ant.position.x, 10.0)


func test_lifting_the_thumb_does_not_leave_it_half_way_across():
	_setup_reach(_corridor_map(Vector2(0, 1), 1.5))
	var ant := _ant_at(Vector2(12, 12.75))
	_drag(ant, Vector2(0, -1), 15)
	assert_true(ant.crossing)
	_drag(ant, Vector2.ZERO, 30)
	assert_false(ant.crossing)
	assert_almost_eq(ant.position, Vector2(12, 11.25), Vector2(1e-4, 1e-4), "on the ceiling, straight above")
	assert_eq(ant.height(), 1.0, "the right way up on it")


func test_it_rolls_over_on_the_way_across():
	_setup_reach(_corridor_map(Vector2(0, 1), 1.5))
	var ant := _ant_at(Vector2(12, 12.75))
	_drag(ant, Vector2(0, -1), 9)
	assert_eq([ant.display_normal, ant.facing(), ant.height()], [Vector2(0, -1), 1.0, 1.0], "up from the floor, facing right")
	var ticks := 0
	while not ant.crossing and ticks < 5:
		_drag(ant, Vector2(0, -1), 1)
		ticks += 1
	# The same picture, told from the ceiling: hanging down from it, but upside
	# down, so feet to the floor, and going left along its outline, so right.
	assert_almost_eq(ant.display_normal, Vector2(0, 1), Vector2(1e-4, 1e-4))
	assert_almost_eq(ant.facing(), -1.0, 1e-4)
	# corner_ease is 10 ticks for a quarter turn, and this is the first of 20.
	var height := ant.height()
	assert_almost_eq(height, -cos(PI / 20.0), 1e-4)
	for i in range(19):
		_drag(ant, Vector2(0, -1), 1)
		assert_gt(ant.height(), height, "ever further round")
		assert_almost_eq(ant.display_normal, Vector2(0, 1), Vector2(1e-4, 1e-4), "without spinning")
		height = ant.height()
	assert_almost_eq(height, 1.0, 1e-4)


# --- Letting go of a ceiling -------------------------------------------------

func _setup_falling(map: Dictionary, lets_go_in := 0.3) -> void:
	terrain = Terrain.from_dict(map, TERRAIN_TUNING)
	var tuning := MOVEMENT_TUNING.duplicate()
	tuning.merge({"step_across_reach": 1.6, "lets_go_in": lets_go_in, "turn_rate": PI * 4.0}, true)
	movement = Movement.from_dict(tuning, TERRAIN_TUNING)


# As _drag(), but without looking at how far it gets in a tick.
func _pull(ant: Ant, drag: Vector2, ticks: int) -> void:
	ant.move_intent = drag
	_ticks(ant, ticks)


func test_pulled_down_from_a_high_ceiling_it_lets_go_and_falls_to_the_floor():
	_setup_falling(_corridor_map(Vector2(0, 1), 6.0))
	var ant := _ant_at(Vector2(12, 9.0))
	assert_almost_eq(ant.normal, Vector2(0, 1), Vector2(1e-4, 1e-4), "it hangs")
	_pull(ant, Vector2.DOWN, 5)
	assert_almost_eq(ant.position, Vector2(12, 9.0), Vector2(1e-4, 1e-4), "at first it holds on, and still")
	_pull(ant, Vector2.DOWN, 2)
	assert_true(ant.crossing)
	var before := ant.position.y
	var step := 0.0
	while ant.crossing:
		_pull(ant, Vector2.ZERO, 1)
		if ant.crossing:
			assert_gt(ant.position.y - before, step, "ever faster")
		step = ant.position.y - before
		before = ant.position.y
	assert_almost_eq(ant.position, Vector2(12, 15.0), Vector2(1e-4, 1e-4), "straight down")
	assert_almost_eq(ant.normal, Vector2(0, -1), Vector2(1e-4, 1e-4))
	assert_eq(ant.fall_speed, 0.0)
	_pull(ant, Vector2.RIGHT, 10)
	assert_gt(ant.position.x, 12.0, "and goes on from there")


func test_it_lets_go_as_well_when_a_wall_ends_that_it_climbs_down():
	# A shaft that opens into the ceiling of a high chamber.
	_setup_falling({"width_tiles": 24, "height_tiles": 24, "tunnels": [{"width": 3.0, "points": [[12, 2], [12, 12]]}],
		"chambers": [{"centre_x": 12, "floor_y": 19.0, "width": 14, "height": 8}]})
	var ant := _ant_at(Vector2(13.5, 6.0))
	for i in range(400):
		_pull(ant, Vector2.DOWN, 1)
		if ant.position.y > 18.9:
			break
	assert_almost_eq(ant.position.y, 19.0, 0.05, "the thumb pulled down all the while")


func test_from_a_floor_or_a_wall_nobody_falls():
	_setup_falling(_corridor_map(Vector2(0, 1), 6.0))
	var on_floor := _ant_at(Vector2(12, 15.0))
	_pull(on_floor, Vector2.DOWN, 20)
	assert_almost_eq(on_floor.position.y, 15.0, 1e-3)
	_setup_falling(_corridor_map(Vector2(1, 0), 6.0))
	var on_wall := _ant_at(Vector2(9.0, 12))
	_pull(on_wall, Vector2.RIGHT, 20)
	assert_false(on_wall.crossing)
	assert_almost_eq(on_wall.position.x, 9.0, 1e-3)


func test_an_ant_in_an_alarm_lets_go_if_that_is_a_good_deal_shorter():
	_setup_falling(_corridor_map(Vector2(0, 1), 6.0))
	var field := DistanceField.to(terrain, Vector2(12, 15.0), 1.6, movement.step_cost())
	for is_alarmed: bool in [true, false]:
		var ant := _ant_at(Vector2(12, 9.0))
		ant.roused_left = 60.0 if is_alarmed else 0.0
		var ticks := 0
		while not movement.follow(ant, terrain, field, DT) and ticks < 2000:
			ticks += 1
		assert_almost_eq(ant.position, Vector2(12, 15.0), Vector2(0.3, 1e-3))
		if is_alarmed:
			assert_lt(ticks, 40, "straight down")
		else:
			assert_gt(ticks, 200, "round by the wall")
	# Where it hardly saves anything it keeps to its way.
	field = DistanceField.to(terrain, Vector2(12.5, 9.0), 1.6, movement.step_cost())
	var other := _ant_at(Vector2(9.0, 9.0))
	other.roused_left = 60.0
	for i in range(60):
		movement.follow(other, terrain, field, DT)
		assert_eq(other.fall_speed, 0.0)


func test_at_zero_it_never_lets_go():
	_setup_falling(_corridor_map(Vector2(0, 1), 6.0), 0.0)
	var ant := _ant_at(Vector2(12, 9.0))
	_pull(ant, Vector2.DOWN, 40)
	assert_almost_eq(ant.position.y, 9.0, 1e-3)


func test_an_ant_on_the_inner_side_of_a_loop_can_get_off_it():
	# A ring of tunnel round an island of soil, 1.5 tiles wide.
	_setup_reach({"width_tiles": 16, "height_tiles": 16,
		"tunnels": [{"width": 1.5, "points": [[4, 4], [12, 4], [12, 12], [4, 12], [4, 4]]}]})
	for degrees in range(0, 360, 90):
		var away := Vector2.from_angle(deg_to_rad(degrees))
		var ant := _ant_at(Vector2(8, 8) + away * 3.25)
		var start := ant.position
		assert_almost_eq(ant.normal, away, Vector2(1e-3, 1e-3), "on the island")
		assert_eq(_drag(ant, away, 50), 1)
		assert_almost_eq((ant.position - start).dot(away), 1.5, 1e-3, "on the outer side, dragged %d degrees" % degrees)
		assert_almost_eq(ant.normal, -away, Vector2(1e-3, 1e-3), "which faces the island")


func test_it_steps_over_a_hole_in_its_way():
	for degrees in range(0, 360, 45):
		var inward := Vector2.from_angle(deg_to_rad(degrees))
		var end := Vector2(12, 12) + inward * 5.0
		var map := _corridor_map(inward, 1.25)
		map["tunnels"].append({"width": 1.2, "points": [[12, 12], [end.x, end.y]]})
		_setup_reach(map, 4.0, TUNNEL_TUNING)
		for facing_sign: int in [1, -1]:
			var way := inward.orthogonal() * facing_sign  # With the ground on its right.
			for off in [-10, 0, 10]:
				var case := "in a surface facing %d degrees, facing %d, drag %d off: " % [degrees - 180, facing_sign, off]
				var ant := _ant_at(Vector2(12, 12) + inward * 0.625 - way * 2.5)
				ant.facing_sign = facing_sign
				ant.heading = 0.0 if facing_sign > 0 else PI
				assert_eq(_drag(ant, way.rotated(deg_to_rad(off)), 24), 1, case + "over it")
				assert_gt((ant.position - Vector2(12, 12)).dot(way), 2.0, case + "and on, without a stop")
				assert_eq(ant.facing_sign, facing_sign, case + "never turning round")


func test_it_steps_no_further_than_its_reach():
	# Side tunnels that lean back and on, so the far edge of the mouth can be
	# further off than the far wall below it, for reaches just short of the mouth
	# and up.
	for lean in [-3.0, 0.0, 3.0]:
		var map := _corridor_map(Vector2(0, 1), 1.25)
		map["tunnels"].append({"width": 1.2, "points": [[12, 12], [12 + lean, 17]]})
		for tenths in range(8, 17):
			_setup_reach(map, 4.0, TUNNEL_TUNING)
			movement = _movement_reaching(tenths / 10.0, 4.0)
			var ant := _ant_at(Vector2(9.5, 12.625))
			_drag(ant, Vector2(1, 0), 24)  # Which checks each step.
	assert_gt(movement.step_across_reach, 1.5, "checked at every reach")


func test_it_stays_level_over_a_hole():
	_setup_reach({"width_tiles": 16, "height_tiles": 12,
		"tunnels": [{"width": 1.25, "points": [[2, 4], [14, 4]]}, {"width": 1.2, "points": [[8, 4], [8, 10]]}]},
		1.0, TUNNEL_TUNING)
	var ant := _ant_at(Vector2(6, 4.625))
	var ticks_across := 0
	for i in range(80):
		_drag(ant, Vector2(1, 0), 1)
		assert_eq(ant.height(), 1.0, "tick %d: never rolling over" % i)
		if ant.crossing:
			ticks_across += 1
			# The edge is rounded, so it sets off with its nose down. It comes level
			# at 9 degrees a tick.
			if ticks_across > 7:
				assert_almost_eq(ant.display_normal, Vector2(0, -1), Vector2(0.1, 0.1), "tick %d: level" % i)
	assert_gt(ticks_across, 15)
	assert_gt(ant.position.x, 9.0)


func test_a_held_drag_still_follows_a_bend_round():
	# Right, then straight down. On the inside of the bend the surface turns away
	# from the drag, with the outer wall in reach straight ahead.
	_setup_reach({"width_tiles": 16, "height_tiles": 16,
		"tunnels": [{"width": 1.5, "points": [[2, 4], [8, 4], [8, 14]]}]})
	var ant := _ant_at(Vector2(5, 4.75))
	assert_eq(_drag(ant, Vector2(1, 0), 160), 0)
	assert_gt(ant.normal.x, 0.9, "on the inner wall")
	assert_gt(ant.position.y, 8.0, "and on its way down")


func test_a_ledge_is_walked_down():
	# A step down of 1 tile: the lower floor is within reach of its edge, but
	# hardly nearer straight there than along the surface.
	_setup_reach(STEP_MAP)
	var ant := _ant_at(Vector2(1.0, 2.0))
	assert_eq(_drag(ant, Vector2(1, 0), 120), 0)
	assert_almost_eq(ant.position.y, 3.0, 1e-4, "on the lower floor")


func test_a_held_drag_steps_across_where_the_surface_would_turn_it_back():
	# A shaft down into a chamber. The drag carries the ant round into the shaft
	# and down its near wall, to where that turns back into the chamber's ceiling.
	# On the other side of the shaft the ceiling goes on.
	_setup_reach({"width_tiles": 20, "height_tiles": 16,
		"chambers": [{"centre_x": 10, "floor_y": 14.0, "width": 14, "height": 4}],
		"tunnels": [{"width": 1.25, "points": [[3, 4], [10, 4], [10, 12]]}]}, 4.0)
	var ant := _ant_at(Vector2(7, 4.625))
	assert_eq(_drag(ant, Vector2(1, 0), 60), 1)
	assert_gt(ant.position.x, 11.0, "over the mouth of the shaft and on to the right")
	assert_gt(ant.position.y, 9.0, "in the chamber")


func test_it_does_so_even_if_nothing_goes_on_along_the_drag_there():
	# The shaft again, now with a tunnel off to the left instead of a chamber. The
	# near wall turns back into its ceiling. The far wall just goes on down.
	_setup_reach({"width_tiles": 20, "height_tiles": 18,
		"tunnels": [{"width": 1.25, "points": [[3, 4], [10, 4], [10, 10], [10, 16]]},
			{"width": 1.25, "points": [[10, 10], [3, 10]]}]}, 4.0)
	var ant := _ant_at(Vector2(7, 4.625))
	assert_eq(_drag(ant, Vector2(1, 0), 60), 1)
	assert_lt(ant.normal.x, -0.9, "on the shaft's far wall")
	assert_gt(ant.position.y, 10.5, "and on down it, the way it was going")


# --- Digging ----------------------------------------------------------------

func test_digging_under_the_feet_sinks_the_ant_into_its_hole():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	var below := terrain.cell_at(Vector2(3.0, 2.1))
	_dig_bites(ant, 1)
	assert_false(terrain.is_solid(below), "the ground under its feet is gone")
	assert_gt(ant.position.y, 2.2, "the ant went down into the hole")
	assert_lt(_distance_to_surface(ant), 1e-4, "and is on the hole's surface")


func test_holding_dig_tunnels_straight_down_not_a_crater():
	# Six tiles tall, so there is room to go down.
	_setup({"width_tiles": 8, "height_tiles": 6,
		"chambers": [{"centre_x": 4, "floor_y": 2.0, "width": 40, "height": 10}]})
	var ant := _ant_at(Vector2(3.0, 2.0))
	_dig_bites(ant, 5)
	assert_gt(ant.position.y, 4.0, "two tiles down after several bites")
	assert_almost_eq(ant.position.x, 3.0, 0.3, "straight down, not wandering round a crater")


func test_digging_tunnels_straight_in_from_a_surface_facing_any_way():
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	for degrees in range(0, 360, 30):
		var inward := Vector2.from_angle(deg_to_rad(degrees))
		terrain = Terrain.from_dict(_corridor_map(inward), TUNNEL_TUNING)
		var ant := _ant_at(Vector2(12, 12) + inward * 1.5)
		var places := _dig_bites(ant, 5)
		var dug := places[5] - places[0]
		assert_gt(dug.dot(inward), 4.0, "digging toward %d degrees: at least four tiles in" % degrees)
		assert_lt(absf(rad_to_deg(dug.angle_to(inward))), 15.0, "digging toward %d degrees: straight in" % degrees)


func test_a_held_dig_carries_straight_on():
	# From slopes that fall awkwardly on the cells, where the piece of outline at
	# a hole's far end can face 15 degrees off the way the hole was dug.
	for degrees in [20, 40, 110, 160, 205, 290, 335]:
		var inward := Vector2.from_angle(deg_to_rad(degrees))
		terrain = Terrain.from_dict(_corridor_map(inward), TUNNEL_TUNING)
		movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
		var ant := _ant_at(Vector2(12, 12) + inward * 1.5)
		var straight_in := -ant.normal
		ant.dig_intent = true
		var bites := 0
		for i in range(1500):
			# As the last tick of a bite begins, the ant stands where it dug from.
			var feet := ant.position
			if movement.step(ant, terrain, DT).is_empty():
				continue
			bites += 1
			assert_almost_eq((ant.bite_centre - feet).normalized(), straight_in, Vector2(1e-3, 1e-3),
				"from %d degrees, bite %d" % [degrees, bites])
			if bites == 5:
				break
		assert_eq(bites, 5, "from %d degrees: all the bites opened" % degrees)


func test_a_new_dig_starts_straight_into_the_ground_again():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.dig_aim = Vector2.from_angle(deg_to_rad(60.0))  # 30 degrees off straight down
	_dig_bites(ant, 1)
	ant.dig_intent = false
	ant.dig_aim = Vector2.ZERO
	_ticks(ant, 1)
	var straight_in := -ant.normal
	ant.dig_intent = true
	_ticks(ant, 1)
	assert_almost_eq((ant.bite_centre - ant.position).normalized(), straight_in, Vector2(1e-3, 1e-3),
		"not on along the last dig's way")


# Digs so many bites this way as a player does, with a thumb that is not quite steady: each stroke goes up to 17 degrees askew.
func _dig_askew(ant: Ant, count: int, way: Vector2) -> void:
	var askew: Array[float] = [0.3, -0.25, 0.1, -0.3, 0.2, 0.28, -0.1]
	var bites := 0
	ant.dig_intent = true
	for i in range(4000):
		ant.dig_aim = way.rotated(askew[bites % askew.size()])
		if not movement.step(ant, terrain, DT).is_empty():
			bites += 1
		if bites == count and not ant.is_on_its_way():
			ant.dig_intent = false
			return
	fail_test("Only %d bites opened" % bites)


# "Currently workers can build good looking chambers while ours look like worm bites."
func test_a_dig_to_the_side_keeps_the_level_of_the_floor():
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
		terrain = Terrain.from_dict({"width_tiles": 24, "height_tiles": 14, "chambers": [{"centre_x": 12, "floor_y": 8.0, "width": 6, "height": 1.6}]}, TUNNEL_TUNING)
		var ant := _ant_at(Vector2(12.0 + way.x * 3.2, 7.4))
		_dig_askew(ant, 6, way)
		assert_gt((ant.position.x - 12.0) * way.x, 7.0, "it has got on")
		var cell := 1.0 / terrain.cells_per_tile
		for i in range(1, 8):
			var x := 12.0 + way.x * (2.8 + i * 0.5)
			assert_true(terrain.is_solid(terrain.cell_at(Vector2(x, 8.0 + cell * 0.5))), "the floor goes on at %.1f" % x)
			assert_false(terrain.is_solid(terrain.cell_at(Vector2(x, 8.0 - cell * 0.5))), "with no step in it at %.1f" % x)
			assert_true(terrain.is_solid(terrain.cell_at(Vector2(x, 8.0 - Digging.CHAMBER_RADIUS * 2.0 - cell * 0.5))), "and so does the ceiling at %.1f" % x)
			assert_false(terrain.is_solid(terrain.cell_at(Vector2(x, 8.0 - Digging.CHAMBER_RADIUS * 2.0 + cell * 0.5))), "with no notch in it at %.1f" % x)


func test_the_walls_of_a_shaft_are_smooth():
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	terrain = Terrain.from_dict({"width_tiles": 24, "height_tiles": 14, "chambers": [{"centre_x": 12, "floor_y": 4.0, "width": 12, "height": 1.6}]}, TUNNEL_TUNING)
	var ant := _ant_at(Vector2(12.0, 4.0))
	_dig_askew(ant, 7, Vector2.DOWN)
	assert_gt(ant.position.y, 8.5)
	# Where its walls are in each row of cells, and how far they jump from one row to the next.
	var before := Vector2i(-1, -1)
	for y in range(roundi(4.8 * 8), roundi(8.0 * 8)):
		var walls := Vector2i(-1, -1)
		for x in range(8 * 8, 16 * 8):
			if not terrain.is_solid(Vector2i(x, y)):
				walls = Vector2i(x if walls.x < 0 else walls.x, x)
		assert_gte(walls.y - walls.x, 7, "wide enough in row %d" % y)
		if before.x >= 0:
			assert_lte(maxi(absi(walls.x - before.x), absi(walls.y - before.y)), 1, "no scallops in row %d" % y)
		before = walls


func test_up_on_a_wall_a_dig_goes_where_it_is_aimed():
	# No floor is near, so there is nothing whose level it could keep.
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	terrain = Terrain.from_dict({"width_tiles": 24, "height_tiles": 20, "tunnels": [{"width": 1.6, "points": [[8, 1], [8, 18]]}]}, TUNNEL_TUNING)
	var ant := _ant_at(Vector2(8.8, 9.0))
	var feet := ant.position
	ant.dig_intent = true
	ant.dig_aim = Vector2.from_angle(-0.2)
	for i in range(400):
		if not movement.step(ant, terrain, DT).is_empty():
			break
	assert_almost_eq((ant.last_bite - feet).normalized(), Vector2.from_angle(-0.2), Vector2(1e-3, 1e-3))
	# From there on it has a floor to stand on, and goes on level with that.
	_dig_askew(ant, 3, Vector2.RIGHT)
	var floor_y := ant.last_bite.y
	_dig_askew(ant, 3, Vector2.RIGHT)
	assert_almost_eq(ant.last_bite.y, floor_y, 1e-4)


func test_a_held_dig_stops_when_it_breaks_through():
	# From one corridor through 2.4 tiles of ground into the next, whichever way that
	# is. Three bites are enough. Held on for as long again, there must be no more.
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	for degrees in range(0, 360, 30):
		var inward := Vector2.from_angle(deg_to_rad(degrees))
		var along := inward.orthogonal() * 7.0
		var map := _corridor_map(inward)
		var beyond := Vector2(12, 12) + inward * (1.5 + 2.4 + 1.0)
		map["tunnels"].append({"width": 2.0, "points": [[beyond.x - along.x, beyond.y - along.y], [beyond.x + along.x, beyond.y + along.y]]})
		terrain = Terrain.from_dict(map, TUNNEL_TUNING)
		var ant := _ant_at(Vector2(12, 12) + inward * 1.5)
		var bites := _bites_while_held(ant, 700)
		assert_eq(bites, 3, "digging toward %d degrees" % degrees)
		assert_true(ant.is_through)
		assert_false(ant.digging, "nor does it look as if it still dug")
		assert_lt(_distance_to_surface(ant), 1e-3)
		assert_gt((ant.position - Vector2(12, 12)).dot(inward), 1.5 + 1.2, "it stands where it came out, not where it went in")
		# The thumb lifts, and the ant can dig again, from where it is.
		ant.dig_intent = false
		_ticks(ant, 1)
		assert_gt(_bites_while_held(ant, 200), 0, "digging toward %d degrees: a new dig" % degrees)


func test_a_held_dig_that_passes_a_chamber_goes_on():
	# Straight down close beside a chamber. The bites open its side wall, but there is
	# still ground ahead.
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	terrain = Terrain.from_dict({"width_tiles": 24, "height_tiles": 24, "tunnels": [
		{"width": 3.0, "points": [[-1, 5], [25, 5]]}, {"width": 3.0, "points": [[14, 9], [14, 14]]}]}, TUNNEL_TUNING)
	var ant := _ant_at(Vector2(12.0, 6.5))
	_dig_bites(ant, 7)
	assert_almost_eq(ant.position.x, 12.0, 0.4)
	assert_gt(ant.position.y, 11.5)
	assert_false(terrain.is_solid(terrain.cell_at(Vector2(12.5, 10.0))), "it is open to the chamber")


# How many bites open in this many ticks of a held dig.
func _bites_while_held(ant: Ant, ticks: int) -> int:
	ant.dig_intent = true
	var bites := 0
	for i in range(ticks):
		if not movement.step(ant, terrain, DT).is_empty():
			bites += 1
	return bites


# One tick of a dig by strokes, with this many of them made since the last tick.
func _stroke(ant: Ant, strokes: int) -> Dictionary:
	ant.dig_intent = true
	ant.digs_by_strokes = true
	ant.strokes_due += strokes
	return movement.step(ant, terrain, DT)


func test_a_stroke_does_as_much_as_holding_for_so_long():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	# A bite takes a second here, and a stroke does the work of 0.4.
	for strokes in range(2):
		assert_true(_stroke(ant, 1).is_empty(), "stroke %d opens nothing yet" % (strokes + 1))
		assert_true(ant.digging)
		for i in range(20):
			assert_true(_stroke(ant, 0).is_empty(), "between the strokes nothing gives way, however long that is")
			assert_false(ant.digging)
	assert_false(_stroke(ant, 1).is_empty(), "the third one opens it")


func test_several_strokes_in_one_tick_all_count():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	assert_true(_stroke(ant, 1).is_empty())
	assert_false(_stroke(ant, 2).is_empty())


func test_a_stroke_made_on_the_way_into_the_hole_waits_until_it_is_there():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	_stroke(ant, 3)
	assert_true(ant.is_on_its_way())
	_stroke(ant, 1)
	assert_false(ant.digging, "it has no ground under it yet")
	assert_eq(ant.strokes_due, 1)
	for i in range(100):
		_stroke(ant, 0)
		if ant.digging:
			break
	assert_true(ant.digging, "and then it digs")
	assert_eq(ant.strokes_due, 0)


func test_strokes_that_were_not_done_are_forgotten_when_the_dig_is_over():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	_stroke(ant, 3)
	_stroke(ant, 1)
	ant.dig_intent = false
	movement.step(ant, terrain, DT)
	assert_eq(ant.strokes_due, 0)


func test_bites_overlap_by_a_share_of_their_width():
	# A quarter of a bite 0.6 tiles wide lies behind the ant's feet: the bite is
	# centred half a radius in, and the ant comes out a radius beyond that.
	var tuning := TERRAIN_TUNING.duplicate()
	tuning["cells_per_tile"] = 16
	tuning["dig_bite_overlap"] = 0.25
	terrain = Terrain.from_dict(FLOOR_MAP, tuning)
	movement = Movement.from_dict(MOVEMENT_TUNING, tuning)
	var ant := _ant_at(Vector2(3.0, 2.0))
	_dig_bites(ant, 1)
	assert_almost_eq(ant.bite_centre, Vector2(3.0, 2.15), Vector2(1e-4, 1e-4))
	assert_almost_eq(ant.position, Vector2(3.0, 2.45), Vector2(0.03, 0.03), "at the far side of the bite")


func test_overlapping_bites_leave_a_tunnel_that_is_not_pinched():
	# Straight down through a flat floor, then the width of the tunnel at every
	# row of cells between the first bite and the last.
	terrain = Terrain.from_dict({"width_tiles": 8, "height_tiles": 12,
		"chambers": [{"centre_x": 4, "floor_y": 2.0, "width": 40, "height": 10}]}, TUNNEL_TUNING)
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	var ant := _ant_at(Vector2(4.0, 2.0))
	_dig_bites(ant, 6)
	for y in range(terrain.cell_at(Vector2(0, 2.0)).y, terrain.cell_at(ant.position).y - 3):
		var open := 0
		for x in range(terrain.width):
			if not terrain.is_solid(Vector2i(x, y)):
				open += 1
		# A bite is 1.2 tiles across. Two that overlap by a quarter meet 0.79 wide.
		assert_gte(open / float(terrain.cells_per_tile), 0.75, "row %d" % y)


func test_digging_needs_the_ant_to_stand_still():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.dig_intent = true
	ant.move_intent = Vector2(1, 0)
	_ticks(ant, 40)
	assert_almost_eq(ant.position.y, 2.0, 1e-4, "crawled along the floor instead")


func test_step_reports_each_bite_it_opens():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.dig_intent = true
	var reports := []
	for i in range(25):  # one bite takes dig_time_base, 1 second: 20 ticks
		var dug := movement.step(ant, terrain, DT)
		if not dug.is_empty():
			reports.append(dug)
	assert_eq(reports.size(), 1, "only the tick that opened the bite reports it")
	assert_almost_eq(reports[0]["centre"], Vector2(3.0, 2.3), Vector2(1e-4, 1e-4),
		"centred a bite radius into the floor, under where the ant stood")


func test_an_ant_is_digging_on_every_tick_that_soil_gives_way():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	_ticks(ant, 1)
	assert_false(ant.digging, "standing still")
	ant.dig_intent = true
	ant.move_intent = Vector2(1, 0)
	_ticks(ant, 1)
	assert_false(ant.digging, "crawling instead")
	ant.move_intent = Vector2.ZERO
	var feet := ant.position
	for i in range(20):  # one bite, up to and including the tick that opens it
		_ticks(ant, 1)
		assert_true(ant.digging, "tick %d of the bite" % i)
		assert_almost_eq(ant.bite_centre, feet + Vector2(0, 0.3), Vector2(1e-4, 1e-4))
	while ant.is_on_its_way():
		_ticks(ant, 1)
		assert_false(ant.digging, "crawling into the hole")
	_ticks(ant, 1)
	assert_true(ant.digging, "at the hole's far end, digging again")
	ant.dig_intent = false
	_ticks(ant, 1)
	assert_false(ant.digging, "not told to dig")


func test_an_ant_told_to_dig_rock_is_not_digging():
	_setup(FLOOR_MAP)
	# On the map's left edge, where the ground is rock (Terrain.material_at).
	var ant := _ant_at(Vector2(0.0, 1.0))
	assert_almost_eq(ant.normal, Vector2(1, 0), Vector2(1e-4, 1e-4), "standing on the wall")
	ant.dig_intent = true
	_ticks(ant, 40)
	assert_false(ant.digging)


# --- Going into the hole ------------------------------------------------------

# Digs from the corridor's wall until the hole has just opened.
func _just_opened(degrees: int, facing_sign: int) -> Ant:
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	var inward := Vector2.from_angle(deg_to_rad(degrees))
	terrain = Terrain.from_dict(_corridor_map(inward), TUNNEL_TUNING)
	var ant := _ant_at(Vector2(12, 12) + inward * 1.5)
	ant.facing_sign = facing_sign
	ant.dig_intent = true
	for i in range(200):
		if not movement.step(ant, terrain, DT).is_empty():
			return ant
	fail_test("no bite opened, digging toward %d degrees" % degrees)
	return ant


func test_the_ant_crawls_into_its_hole_no_faster_than_it_crawls():
	for degrees in range(0, 360, 30):
		for facing_sign in [1, -1]:
			var case := "digging toward %d degrees, facing %d: " % [degrees, facing_sign]
			var ant := _just_opened(degrees, facing_sign)
			var start := ant.position
			var across := 0.0
			var ticks := 0
			while ant.is_on_its_way() and ticks < 200:
				var before := ant.position
				_ticks(ant, 1)
				ticks += 1
				# 1 tile per second. Round a bend the straight line is shorter.
				assert_lte(ant.position.distance_to(before), 0.05 + 1e-4, case + "tick %d" % ticks)
				if ant.crossing:
					across += ant.position.distance_to(before)
				else:
					assert_lt(_distance_to_surface(ant), 1e-4, case + "on the wall at tick %d" % ticks)
			assert_false(ant.is_on_its_way(), case + "gets to the end")
			assert_lt(across, 0.7, case + "most of the way is along the wall")
			# A bite is 1.2 tiles across, a quarter of it behind where the ant stood.
			var inward := Vector2.from_angle(deg_to_rad(degrees))
			assert_almost_eq((ant.position - start).dot(inward), 0.9, 0.1, case + "to the far end")
			assert_almost_eq((ant.position - start).dot(inward.orthogonal()), 0.0, 0.2, case + "straight in")


func test_it_goes_in_head_first():
	# From a floor, the way it faces leads down the wall behind it.
	for facing_sign in [1, -1]:
		var ant := _just_opened(90, facing_sign)
		var start := ant.position
		var furthest_back := 0.0
		while ant.is_on_its_way():
			_ticks(ant, 1)
			furthest_back = minf(furthest_back, (ant.position.x - start.x) * facing_sign)
			assert_lt((ant.position.x - start.x) * facing_sign, 0.05, "never the wall ahead")
		assert_lt(furthest_back, -0.4, "out to the wall behind")
		assert_eq(ant.facing_sign, facing_sign, "without turning round")


func test_lifting_the_thumb_does_not_leave_it_half_way():
	var ant := _just_opened(90, 1)
	var start := ant.position
	ant.dig_intent = false
	_ticks(ant, 60)
	assert_gt(ant.position.y - start.y, 0.8, "went on to the far end")
	assert_false(ant.digging, "and stands there")


func test_a_drag_takes_it_elsewhere():
	var ant := _just_opened(90, 1)
	var floor_y := ant.position.y
	ant.dig_intent = false
	ant.move_intent = Vector2(-1, -1)  # back up and out, to the left
	var crossed := false
	for i in range(100):
		_ticks(ant, 1)
		crossed = crossed or not ant.crossing
		if crossed:
			assert_lt(_distance_to_surface(ant), 1e-4, "tick %d: on the surface once it has got to the wall" % i)
	assert_almost_eq(ant.position.y, floor_y, 1e-3, "out on the floor again")
	assert_lt(ant.position.x, 11.0, "and off to the left")


# --- Aiming a dig ------------------------------------------------------------

# The centre of the first bite an ant opens from (3, 2) on a flat floor.
func _first_bite(aim: Vector2, facing_sign := 1) -> Vector2:
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	ant.facing_sign = facing_sign
	ant.dig_intent = true
	ant.dig_aim = aim
	for i in range(25):  # one bite takes 20 ticks
		var dug := movement.step(ant, terrain, DT)
		if not dug.is_empty():
			return dug["centre"]
	fail_test("no bite opened, aiming %s" % aim)
	return Vector2.ZERO


func test_an_aimed_bite_goes_the_way_it_is_aimed():
	var aim := Vector2.from_angle(deg_to_rad(60.0))  # 30 degrees off straight down
	for length in [0.01, 1.0, 50.0]:
		assert_almost_eq(_first_bite(aim * length), Vector2(3.0, 2.0) + aim * 0.3, Vector2(1e-4, 1e-4),
			"a bite radius along the aim, whatever its length (%s)" % length)


func test_a_bite_leans_no_further_than_the_aim_limit():
	# Along the floor and up off it: there is only air that way, so the bite
	# goes into the ground at the limit, 45 degrees, on the side aimed at.
	for degrees in [0.0, -30.0, -80.0]:
		assert_almost_eq(_first_bite(Vector2.from_angle(deg_to_rad(degrees))),
			Vector2(3.0, 2.0) + Vector2.from_angle(PI * 0.25) * 0.3, Vector2(1e-4, 1e-4), "aimed right, at %d degrees" % degrees)
	for degrees in [180.0, 210.0, 260.0]:
		assert_almost_eq(_first_bite(Vector2.from_angle(deg_to_rad(degrees))),
			Vector2(3.0, 2.0) + Vector2.from_angle(PI * 0.75) * 0.3, Vector2(1e-4, 1e-4), "aimed left, at %d degrees" % degrees)


func test_an_aim_straight_out_of_the_ground_goes_the_way_the_ant_faces():
	assert_gt(_first_bite(Vector2(0, -1), 1).x, 3.1, "facing right")
	assert_lt(_first_bite(Vector2(0, -1), -1).x, 2.9, "facing left")


func test_a_tunnel_bends_to_any_aim():
	movement = Movement.from_dict(MOVEMENT_TUNING, TUNNEL_TUNING)
	for degrees in range(0, 360, 30):
		# From one flat floor: four bites straight down, then nine toward the aim.
		# Turning right round, to dig up again, takes six of the nine. The chamber
		# is narrow so that such a tunnel comes up beside it, not into it.
		terrain = Terrain.from_dict({"width_tiles": 28, "height_tiles": 28,
			"chambers": [{"centre_x": 14, "floor_y": 8.0, "width": 4, "height": 3}]}, TUNNEL_TUNING)
		var ant := _ant_at(Vector2(14.0, 8.0))
		var aim := Vector2.from_angle(deg_to_rad(degrees))
		_dig_bites(ant, 4)
		ant.dig_aim = aim
		var places := _dig_bites(ant, 9)
		for i in [7, 8, 9]:
			var way := places[i] - places[i - 1]
			assert_lt(absf(rad_to_deg(way.angle_to(aim))), 5.0, "aiming at %d degrees: gets there" % degrees)


func test_an_ant_whose_ground_is_dug_away_re_attaches():
	_setup(FLOOR_MAP)
	var ant := _ant_at(Vector2(3.0, 2.0))
	terrain.apply_bite(Vector2(3.0, 2.5), 0.6, 100.0)  # someone else digs it out
	movement.step(ant, terrain, DT)
	assert_true(ant.is_on_surface())
	assert_lt(_distance_to_surface(ant), 1e-4)


# --- Determinism ------------------------------------------------------------

func test_the_same_drags_give_bit_identical_results():
	var finals := []
	for run in range(2):
		_setup(STEP_MAP)
		var ant := _ant_at(Vector2(1.0, 2.0))
		for i in range(200):
			# A fixed script of drags: right, a wiggle, back, a dig, then aimed.
			if i < 80:
				ant.move_intent = Vector2(1, 0)
			elif i < 100:
				ant.move_intent = Vector2(0.3, -1)
			elif i < 150:
				ant.move_intent = Vector2(-1, 0.2)
			else:
				ant.move_intent = Vector2.ZERO
				ant.dig_intent = true
				ant.dig_aim = Vector2(1, 0.4) if i >= 175 else Vector2.ZERO
			movement.step(ant, terrain, DT)
		finals.append([ant.position, ant.square, ant.segment_index, ant.normal, ant.display_normal, ant.heading])
	assert_eq(finals[0], finals[1])


func test_the_same_steps_across_give_bit_identical_results():
	var finals := []
	for run in range(2):
		_setup_reach(_corridor_map(Vector2(0.6, 0.8), 1.25))
		var ant := _ant_at(Vector2(12, 12))
		var path := []
		var times := 0
		for i in range(12):
			times += _drag(ant, ant.normal.rotated(0.2 if i % 3 == 0 else -0.1), 27)
			path.append([ant.position, ant.display_normal, ant.heading, ant.roll, ant.facing_gap_time, ant.followed_drag])
		assert_gt(times, 3, "it does step across")
		finals.append(path)
	assert_eq(finals[0], finals[1])


# --- Tuning -----------------------------------------------------------------

func test_missing_tuning_is_rejected():
	assert_null(Movement.from_dict({"crawl_speed": 1.0}, TERRAIN_TUNING))
	assert_push_error("missing \"turn_rate\"")


func test_a_ninety_degree_deadzone_is_rejected():
	var tuning := MOVEMENT_TUNING.duplicate()
	tuning["perpendicular_deadzone_deg"] = 90.0
	assert_null(Movement.from_dict(tuning, TERRAIN_TUNING))
	assert_push_error("perpendicular_deadzone_deg must be from 0 to under 90")


func test_a_ninety_degree_aim_limit_is_rejected():
	var tuning := TERRAIN_TUNING.duplicate()
	tuning["dig_aim_limit_deg"] = 90.0
	assert_null(Movement.from_dict(MOVEMENT_TUNING, tuning))
	assert_push_error("dig_aim_limit_deg must be from 0 to under 90")


func test_a_bite_wholly_behind_the_ant_is_rejected():
	var tuning := TERRAIN_TUNING.duplicate()
	tuning["dig_bite_overlap"] = 1.0
	assert_null(Movement.from_dict(MOVEMENT_TUNING, tuning))
	assert_push_error("dig_bite_overlap must be from 0 to under 1")


func test_a_stroke_that_does_nothing_is_rejected():
	var tuning := TERRAIN_TUNING.duplicate()
	tuning["stroke_dig_time"] = 0.0
	assert_null(Movement.from_dict(MOVEMENT_TUNING, tuning))
	assert_push_error("stroke_dig_time must be above 0")


func test_a_negative_reach_is_rejected():
	assert_null(_movement_reaching(-0.1))
	assert_push_error("step_across_reach must not be negative")


func test_shipped_tuning_is_accepted():
	var tuning = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	assert_not_null(Movement.from_dict(tuning["movement"], tuning["terrain"]))


# --- Openings to the outside ----------------------------------------------------

func test_an_ant_stops_at_the_rim_of_an_opening():
	# A shaft 1 tile wide around x = 3, open at the top.
	terrain = Terrain.from_dict({"width_tiles": 6, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[3, -2], [3, 3]]}]}, TERRAIN_TUNING)
	var ant := _ant_at(Vector2(2.5, 2.0))
	ant.move_intent = Vector2(0, -1)
	_ticks(ant, 100)
	assert_almost_eq(ant.position, Vector2(2.4, 0.125), Vector2(0.15, 1e-3), "5 seconds are enough for 2 tiles, and there it stays")
	ant.move_intent = Vector2(0, 1)
	_ticks(ant, 60)
	assert_gt(ant.position.y, 1.0, "and goes back down")


func test_digging_up_through_the_ground_opens_it_to_the_outside():
	# A closed tunnel under 1 tile of ground.
	terrain = Terrain.from_dict({"width_tiles": 8, "height_tiles": 4, "tunnels": [{"width": 1.0, "points": [[-1, 1.5], [9, 1.5]]}]}, TERRAIN_TUNING)
	assert_eq(Surface.rims_at(terrain, 4.0).size(), 0)
	var ant := _ant_at(Vector2(4.0, 1.0))
	ant.dig_intent = true
	for i in range(400):
		movement.step(ant, terrain, DT)
		assert_lt(_distance_to_surface(ant) if not ant.crossing else 0.0, 1e-3, "always on the outline or on its way there")
	var rims := Surface.rims_at(terrain, 4.0)
	assert_eq(rims.size(), 2, "it is through")
	assert_lt(rims[1]["point"].x - rims[0]["point"].x, 1.6, "and has not gone on along the top")
	assert_false(ant.digging)
	ant.dig_intent = false
	ant.move_intent = Vector2(0, 1)
	_ticks(ant, 60)
	assert_gt(ant.position.y, 0.9, "it finds its way back down")


# --- Open ground --------------------------------------------------------------

func test_an_ant_walks_the_way_it_faces_and_curves_round_to_where_it_wants_to_go():
	var ant := Ant.new(1)
	ant.position = Vector2(5, 5)
	for i in range(20):
		movement.walk(ant, 1.0, DT)
	assert_almost_eq(ant.position, Vector2(6, 5), Vector2(1e-4, 1e-4), "one second at 1 tile per second, to the right")
	# A quarter turn takes half a second here, and it walks on meanwhile.
	ant.wanted_bearing = PI / 2.0
	for i in range(10):
		movement.walk(ant, 1.0, DT)
	assert_almost_eq(ant.bearing, PI / 2.0, 1e-6)
	assert_almost_eq(ant.position, Vector2(6, 5) + Vector2(1, 1) / PI, Vector2(0.03, 0.03), "a quarter of a circle")
	for i in range(20):
		movement.walk(ant, 0.5, DT)
	assert_almost_eq(ant.position.y, 5.0 + 1.0 / PI + 0.5, 0.03, "at half its speed, down the screen")


func test_a_carrying_ant_walks_and_turns_more_slowly():
	var ant := Ant.new(1)
	ant.carried = Ant.Carried.FOOD
	ant.wanted_bearing = -PI / 2.0
	for i in range(10):
		movement.walk(ant, 1.0, DT)
	assert_almost_eq(ant.bearing, -PI / 4.0, 1e-6)
	assert_almost_eq(ant.position.length(), 0.25, 0.01)


func test_an_ant_turns_the_shorter_way_round():
	var ant := Ant.new(1)
	ant.bearing = PI - 0.1
	ant.wanted_bearing = -PI + 0.1
	movement.walk(ant, 1.0, DT)
	assert_almost_eq(absf(angle_difference(ant.bearing, PI)), PI * DT - 0.1, 1e-6, "past straight left")


func test_an_ant_that_leaves_the_nest_is_off_the_outline():
	var ant := _ant_at(Vector2(1.0, 1.5))
	movement.leave(ant)
	assert_false(ant.is_on_surface())
