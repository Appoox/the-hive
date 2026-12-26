extends GutTest
# DistanceField tests (DESIGN.md §6.3): the way to one place from everywhere on
# the outline, across gaps too, and ants that follow it there (Movement.follow).
# Vector2 is 32-bit float in Godot, so distances are compared to within 1e-3.

const SHIPPED_MAP_PATH := "res://data/maps/handmade_colony.json"
const SHIPPED_TUNING_PATH := "res://data/tuning.json"

const DT := 0.05  # one tick at 20 Hz
# Round numbers: 1 tile per second, turning round (PI radians) takes 1 second,
# and an ant that carries something does both at half that rate.
const MOVEMENT_TUNING := {"crawl_speed": 1.0, "turn_rate": PI, "corner_ease": 0.5, "perpendicular_deadzone_deg": 20.0,
	"step_across_reach": 1.2, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5}
const TERRAIN_TUNING := {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
	"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0, "stroke_dig_time": 0.4}
# Longer than any piece of outline at 4 cells to a tile. Ways are measured from
# the middles of pieces, so a distance can be out by up to half a piece at each
# end.
const PIECE := 0.36

# 8 x 4 tiles: a flat floor at y = 2 and ceiling at y = 0.5, the map's edges as
# walls. Its outline is one loop.
const FLOOR_MAP := {"width_tiles": 8, "height_tiles": 4,
	"tunnels": [{"width": 1.5, "points": [[-2, 1.25], [10, 1.25]]}]}
# 12 x 4 tiles: a tunnel 1 tile wide from (1, 2) to (11, 2), closed at both ends.
# From its floor at y = 2.5 to its ceiling at y = 1.5 is 1 tile across.
const TUNNEL_MAP := {"width_tiles": 12, "height_tiles": 4, "tunnels": [{"width": 1, "points": [[1, 2], [11, 2]]}]}
# 12 x 4 tiles: two chambers with 2 tiles of soil between them.
const APART_MAP := {"width_tiles": 12, "height_tiles": 4,
	"chambers": [{"centre_x": 3, "floor_y": 3.0, "width": 4, "height": 2},
		{"centre_x": 9, "floor_y": 3.0, "width": 4, "height": 2}]}
# 8 x 5 tiles: a shaft 2 tiles wide around x = 4, open at the top, 4 tiles deep.
const SHAFT_MAP := {"width_tiles": 8, "height_tiles": 5, "tunnels": [{"width": 2, "points": [[4, -2], [4, 3]]}]}


# The shipped nest, how ants move in it, the way to its entrance and every piece
# of its outline. Finding all of those takes a second, so it is done once.
var shipped: Terrain
var shipped_movement: Movement
var way_out: DistanceField
var shipped_pieces: Array[Dictionary]


func before_all():
	var map := _load_json(SHIPPED_MAP_PATH)
	var tuning := _load_json(SHIPPED_TUNING_PATH)
	shipped = Terrain.from_dict(map, tuning["terrain"])
	shipped_movement = Movement.from_dict(tuning["movement"], tuning["terrain"])
	way_out = DistanceField.out_at(shipped, map["entrance"][0], shipped_movement.step_across_reach,
		shipped_movement.step_cost())
	shipped_pieces = _all_pieces(shipped)


func _terrain(map: Dictionary) -> Terrain:
	return Terrain.from_dict(map, TERRAIN_TUNING)


func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


# Every piece of outline there is, as Surface.nearest() returns a place, at the
# middle of the piece.
func _all_pieces(terrain: Terrain) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for y in range(-1, terrain.height):
		for x in range(-1, terrain.width):
			var segments := Surface.segments_in(terrain, Vector2i(x, y))
			for index in range(segments.size()):
				pieces.append({"square": Vector2i(x, y), "index": index,
					"point": (segments[index].from + segments[index].to) / 2.0})
	return pieces


# --- The field --------------------------------------------------------------

func test_ways_along_a_floor_lead_to_the_place_from_both_sides():
	var terrain := _terrain(FLOOR_MAP)
	var field := DistanceField.to(terrain, Vector2(3.0, 1.5), 0.0, 0.0)
	assert_almost_eq(field.goals[0], Vector2(3.0, 2.0), Vector2(1e-3, 1e-3), "the place lies on the floor below")
	# A floor points right, with the ground on its right.
	var left := Surface.nearest(terrain, Vector2(1.6, 2.0))
	assert_eq(field.way_from(left["square"], left["index"]), DistanceField.Way.FORWARD)
	assert_almost_eq(field.distance_from(left["square"], left["index"]), 1.4, PIECE)
	var right := Surface.nearest(terrain, Vector2(6.1, 2.0))
	assert_eq(field.way_from(right["square"], right["index"]), DistanceField.Way.BACKWARD)
	assert_almost_eq(field.distance_from(right["square"], right["index"]), 3.1, PIECE)
	var there := Surface.nearest(terrain, Vector2(3.0, 2.0))
	assert_eq(field.way_from(there["square"], there["index"]), DistanceField.Way.HERE)
	assert_eq(field.distance_from(there["square"], there["index"]), 0.0)


# On a single loop the way there is one way round or the other, so the distance
# can be worked out by simply following the outline all the way round.
func test_the_way_round_a_loop_is_the_shorter_one():
	var terrain := _terrain(FLOOR_MAP)
	var start := Surface.nearest(terrain, Vector2(3.0, 2.0))
	var field := DistanceField.to(terrain, Vector2(3.0, 2.0), 0.0, 0.0)
	var pieces: Array[Dictionary] = [start]
	var ahead: Array[float] = [0.0]
	var segment := Surface.segments_in(terrain, start["square"])[start["index"]]
	var length := 0.0
	while true:
		var next := Surface.next_segment(terrain, pieces[-1]["square"], segment, true)
		length += (segment.length() + next["segment"].length()) / 2.0
		if next["square"] == start["square"] and next["index"] == start["index"]:
			break
		pieces.append(next)
		ahead.append(length)
		segment = next["segment"]
	assert_eq(pieces.size(), _all_pieces(terrain).size(), "the outline is one loop")
	for i in range(1, pieces.size()):
		var expected := minf(ahead[i], length - ahead[i])
		assert_almost_eq(field.distance_from(pieces[i]["square"], pieces[i]["index"]), expected, 1e-3)
		# Followed forward from the place, so the short way back is backward until
		# half way round.
		if absf(ahead[i] - length / 2.0) > PIECE:
			assert_eq(field.way_from(pieces[i]["square"], pieces[i]["index"]),
				DistanceField.Way.BACKWARD if ahead[i] < length / 2.0 else DistanceField.Way.FORWARD)


func test_the_way_goes_across_a_tunnel_where_that_is_shorter():
	var terrain := _terrain(TUNNEL_MAP)
	var below := Surface.nearest(terrain, Vector2(6.0, 2.5))
	var around := DistanceField.to(terrain, Vector2(6.0, 1.5), 0.0, 0.0)
	assert_gt(around.distance_from(below["square"], below["index"]), 10.0, "5 tiles to an end, and 5 back")
	var across := DistanceField.to(terrain, Vector2(6.0, 1.5), 1.2, 0.5)
	assert_eq(across.way_from(below["square"], below["index"]), DistanceField.Way.ACROSS)
	assert_almost_eq(across.distance_from(below["square"], below["index"]), 1.0 + 0.5, PIECE,
		"the tunnel's width, and what stepping across costs")
	var landing := across.landing_from(below["square"], below["index"])
	assert_almost_eq(landing["point"], Vector2(6.0, 1.5), Vector2(PIECE, 1e-3), "straight over")


func test_no_step_across_a_gap_wider_than_the_reach():
	var terrain := _terrain(TUNNEL_MAP)
	var field := DistanceField.to(terrain, Vector2(6.0, 1.5), 0.9, 0.0)
	for piece in _all_pieces(terrain):
		assert_ne(field.way_from(piece["square"], piece["index"]), DistanceField.Way.ACROSS,
			"from %s, 1 tile from the other side" % piece["point"])


func test_the_way_out_leads_to_the_nearer_rim():
	var terrain := _terrain(SHAFT_MAP)
	var field := DistanceField.out_at(terrain, 4.0, 0.0, 0.0)
	assert_eq(field.goals.size(), 2)
	for wall_x in [3.0, 5.0]:
		var wall := Surface.nearest(terrain, Vector2(wall_x, 2.0))
		assert_almost_eq(field.distance_from(wall["square"], wall["index"]), 2.0, PIECE, "straight up the wall at x = %s" % wall_x)
	assert_null(DistanceField.out_at(terrain, 1.0, 0.0, 0.0), "the ground is closed there")


func test_there_is_no_way_through_solid_ground():
	var terrain := _terrain(APART_MAP)
	var field := DistanceField.to(terrain, Vector2(3.0, 3.0), 1.2, 0.0)
	var near := Surface.nearest(terrain, Vector2(2.0, 3.0))
	assert_ne(field.way_from(near["square"], near["index"]), DistanceField.Way.NONE)
	var apart := Surface.nearest(terrain, Vector2(9.0, 3.0))
	assert_eq(field.way_from(apart["square"], apart["index"]), DistanceField.Way.NONE)
	assert_eq(field.distance_from(apart["square"], apart["index"]), INF)


func test_solid_ground_has_no_field():
	assert_null(DistanceField.to(_terrain({"width_tiles": 4, "height_tiles": 4}), Vector2(2, 2), 1.0, 0.0))


func test_everywhere_in_the_shipped_nest_leads_to_the_entrance():
	var stuck := 0
	for piece in shipped_pieces:
		# Followed piece by piece, every step of the way has to come nearer.
		var square: Vector2i = piece["square"]
		var index: int = piece["index"]
		while true:
			var way := way_out.way_from(square, index)
			if way == DistanceField.Way.HERE:
				break
			var next := {}
			if way == DistanceField.Way.ACROSS:
				next = way_out.landing_from(square, index)
			elif way != DistanceField.Way.NONE:
				next = Surface.next_segment(shipped, square, Surface.segments_in(shipped, square)[index],
					way == DistanceField.Way.FORWARD)
			if next.is_empty() or way_out.distance_from(next["square"], next["index"]) >= way_out.distance_from(square, index):
				stuck += 1
				break
			square = next["square"]
			index = next["index"]
	assert_gt(shipped_pieces.size(), 500)
	assert_eq(stuck, 0, "of %d pieces of outline" % shipped_pieces.size())


# --- Following it -----------------------------------------------------------

func _movement(changes := {}) -> Movement:
	var tuning := MOVEMENT_TUNING.duplicate()
	tuning.merge(changes, true)
	return Movement.from_dict(tuning, TERRAIN_TUNING)


# Lets an ant follow `field` until it is there. Returns the ticks that took, or
# `limit` if it did not get there.
func _follow(movement: Movement, ant: Ant, terrain: Terrain, field: DistanceField, limit: int) -> int:
	for tick in range(1, limit):
		if movement.follow(ant, terrain, field, DT):
			return tick
	return limit


func test_an_ant_follows_the_field_to_the_place():
	var terrain := _terrain(FLOOR_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(6.0, 2.0), 0.0, 0.0)
	var ant := Ant.new(1)
	movement.place(ant, terrain, Vector2(2.0, 2.0))
	assert_almost_eq(_follow(movement, ant, terrain, field, 400), 80, 5, "4 tiles at 1 tile per second")
	assert_almost_eq(ant.position, Vector2(6.0, 2.0), Vector2(PIECE, 1e-3))
	var there := ant.position
	assert_true(movement.follow(ant, terrain, field, DT), "it is there from then on")
	assert_eq(ant.position, there, "and stays")


func test_an_ant_turns_round_first_if_the_place_is_behind_it():
	var terrain := _terrain(FLOOR_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(2.0, 2.0), 0.0, 0.0)
	var ant := Ant.new(1)
	movement.place(ant, terrain, Vector2(6.0, 2.0))
	assert_almost_eq(_follow(movement, ant, terrain, field, 400), 100, 5, "a second to turn round, then 4 tiles")
	assert_eq(ant.facing_sign, -1)


func test_carrying_something_slows_an_ant():
	var terrain := _terrain(FLOOR_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(2.0, 2.0), 0.0, 0.0)
	var ant := Ant.new(1)
	ant.carried = Ant.Carried.FOOD
	movement.place(ant, terrain, Vector2(6.0, 2.0))
	assert_almost_eq(_follow(movement, ant, terrain, field, 800), 200, 10, "2 seconds to turn round, then 8 for 4 tiles")


func test_carrying_something_slows_a_dragged_ant_too():
	var terrain := _terrain(FLOOR_MAP)
	var movement := _movement()
	var ant := Ant.new(1)
	ant.carried = Ant.Carried.FOOD
	movement.place(ant, terrain, Vector2(2.0, 2.0))
	ant.move_intent = Vector2(1, 0)
	for i in range(20):
		movement.step(ant, terrain, DT)
	assert_almost_eq(ant.position.x, 2.5, 1e-3, "one second at half of 1 tile per second")


func test_an_ant_steps_across_where_the_field_says_so():
	var terrain := _terrain(TUNNEL_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(9.0, 1.5), movement.step_across_reach, movement.step_cost())
	var ant := Ant.new(1)
	movement.place(ant, terrain, Vector2(3.0, 2.5))
	var has_crossed := false
	var ticks := 0
	while ticks < 600 and not movement.follow(ant, terrain, field, DT):
		ticks += 1
		has_crossed = has_crossed or ant.crossing
	assert_true(has_crossed)
	assert_almost_eq(ant.position, Vector2(9.0, 1.5), Vector2(PIECE, 1e-3), "on the ceiling")
	# 6 tiles along, half a second to face the gap and 1 tile across it, and no more
	# than a second to turn round for the rest of the way.
	assert_between(ticks, 145, 175)


# An ant that ran on past the piece where it should step across would turn round,
# run past it again, and never get there.
func test_a_fast_ant_does_not_run_past_the_place_to_step_across():
	var terrain := _terrain(TUNNEL_MAP)
	var movement := _movement({"crawl_speed": 19.0})
	# Stepping across is made to cost nothing, so that where to do it is a toss-up
	# and there are ways that go along both sides of the tunnel.
	var field := DistanceField.to(terrain, Vector2(9.0, 1.5), movement.step_across_reach, 0.0)
	for x in range(2, 11):
		var ant := Ant.new(1)
		movement.place(ant, terrain, Vector2(x, 2.5))
		assert_lt(_follow(movement, ant, terrain, field, 100), 100, "from x = %d" % x)


# Ways are not worked out again in the same moment as the ground changes, so one may lead across to a wall that somebody has just dug away.
func test_it_does_not_step_across_to_a_wall_that_is_gone():
	var terrain := _terrain(TUNNEL_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(6.0, 1.5), movement.step_across_reach, movement.step_cost())
	var ant := Ant.new(1)
	movement.place(ant, terrain, Vector2(6.0, 2.5))
	terrain.hollow_out(Vector2(6.0, 1.5), 0.9)
	assert_eq(Surface.segments_in(terrain, field.landing_from(ant.square, ant.segment_index)["square"]).size(), 0, "that is what it would step to")
	for i in range(40):
		movement.follow(ant, terrain, field, DT)
	assert_false(ant.crossing)
	assert_almost_eq(ant.position, Vector2(6.0, 2.5), Vector2(PIECE, 1e-3), "it waits until the way is worked out again")


func test_an_ant_with_no_way_there_stays_where_it_is():
	var terrain := _terrain(APART_MAP)
	var movement := _movement()
	var field := DistanceField.to(terrain, Vector2(3.0, 3.0), 1.2, 0.0)
	var ant := Ant.new(1)
	movement.place(ant, terrain, Vector2(9.0, 3.0))
	var before := ant.position
	assert_eq(_follow(movement, ant, terrain, field, 50), 50)
	assert_eq(ant.position, before)


func test_ants_find_the_entrance_from_all_over_the_shipped_nest():
	for i in range(0, shipped_pieces.size(), 60):
		var ant := Ant.new(1)
		shipped_movement.place(ant, shipped, shipped_pieces[i]["point"])
		var seconds := way_out.distance_from(ant.square, ant.segment_index) / shipped_movement.crawl_speed
		# A second to spare, for turning round at the start and after stepping across.
		var limit := int((seconds + 1.0) / DT)
		assert_lt(_follow(shipped_movement, ant, shipped, way_out, limit), limit,
			"from %s, %.1f seconds away" % [shipped_pieces[i]["point"], seconds])
