extends GutTest
# Movement and Ant tests (DESIGN.md §6.1, §15 items 5, 6 and 8): crawling on
# the outline, corners, the keep-going rule, turning round, the body swinging
# round corners, digging under the feet, going into the hole, aiming a dig,
# re-attaching, and determinism.
# Vector2 is 32-bit float in Godot, so positions are compared to within 1e-4.

const DT := 0.05  # one tick at 20 Hz
# Round numbers so timings are easy to reason about: 1 tile per second,
# turning round (PI radians) takes 1 second, a 90 degree swing 0.5 seconds.
const MOVEMENT_TUNING := {"crawl_speed": 1.0, "turn_rate": PI, "corner_ease": 0.5, "perpendicular_deadzone_deg": 20.0}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0}
# The shipped starting values, for tests of what a whole tunnel turns out like.
# Depth scaling is on: it makes the cells of one bite take different times, most
# of all from top to bottom, so digging sideways or up is where a bite that
# opened piecemeal would show.
const TUNNEL_TUNING := {"cells_per_tile": 8, "dig_time_base": 2.0, "dig_depth_multiplier": 0.05, "dig_bite_radius": 0.6,
	"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0}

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
		var was_entering := ant.is_entering_hole()
		movement.step(ant, terrain, DT)
		# Within a cell of the outline a solid cell can still be open ground: the
		# outline is smoothed, so on a slope it cuts through cells.
		if ant.crossing and terrain.is_solid(terrain.cell_at(ant.position)) \
				and _distance_to_surface(ant) > 1.0 / terrain.cells_per_tile:
			fail_test("crossed solid ground at %s, bite %d" % [ant.position, places.size()])
		if was_entering and not ant.is_entering_hole():
			places.append(ant.position)
			if places.size() > count:
				return places
	fail_test("only %d of %d bites opened" % [places.size() - 1, count])
	return places


# A map with a straight corridor 3 tiles wide through (12, 12). The surface at
# (12, 12) + inward * 1.5 faces back along `inward`, so digging there goes that
# way: 0 degrees digs right, 90 down, 180 left, 270 up.
func _corridor_map(inward: Vector2) -> Dictionary:
	var along := inward.orthogonal() * 7.0
	return {"width_tiles": 24, "height_tiles": 24, "tunnels": [
		{"width": 3.0, "points": [[12 - along.x, 12 - along.y], [12 + along.x, 12 + along.y]]}]}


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
	while ant.is_entering_hole():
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
			while ant.is_entering_hole() and ticks < 200:
				var before := ant.position
				_ticks(ant, 1)
				ticks += 1
				# 1 tile per second. Round a bend the straight line is shorter.
				assert_lte(ant.position.distance_to(before), 0.05 + 1e-4, case + "tick %d" % ticks)
				if ant.crossing:
					across += ant.position.distance_to(before)
				else:
					assert_lt(_distance_to_surface(ant), 1e-4, case + "on the wall at tick %d" % ticks)
			assert_false(ant.is_entering_hole(), case + "gets to the end")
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
		while ant.is_entering_hole():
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


func test_shipped_tuning_is_accepted():
	var tuning = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	assert_not_null(Movement.from_dict(tuning["movement"], tuning["terrain"]))
