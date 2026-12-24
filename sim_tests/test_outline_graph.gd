extends GutTest
# OutlineGraph tests (DESIGN.md §6.3): the net of the nest's outline, kept while the ground
# changes, has to be what a new one would be.

# 8 cells to a tile, so that these are as fine as the game's.
const TERRAIN_TUNING := {"cells_per_tile": 8, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0}
# 20 x 12 tiles: a shaft from the top, and a chamber on each side of it.
const MAP := {"width_tiles": 20, "height_tiles": 12, "tunnels": [{"width": 1.25, "points": [[10, -2], [10.4, 4], [9.8, 9]]}],
	"chambers": [{"centre_x": 13, "floor_y": 5, "width": 7, "height": 1.6}, {"centre_x": 7, "floor_y": 8.4, "width": 6, "height": 1.6}]}
const REACH := 1.3
const GOAL := Vector2(12.0, 4.8)

var terrain: Terrain
var rng: Rng


func before_each():
	terrain = Terrain.from_dict(MAP, TERRAIN_TUNING)
	rng = Rng.new(8471)


# A bite somewhere at the edge of what is open.
func _dig_somewhere() -> void:
	var near := Surface.nearest(terrain, Vector2(rng.float_between(1.0, 19.0), rng.float_between(1.0, 11.0)))
	terrain.apply_bite(near["point"], rng.float_between(0.3, 1.0), 1e6)


# Every piece's distance to the goal, by name.
func _distances(field: DistanceField) -> Dictionary:
	var distances := {}
	var graph := field._graph
	for key in graph.numbers:
		var distance := field.distance_from(Vector2i(key.x, key.y), key.z)
		if distance < INF:
			distances[key] = snappedf(distance, 1e-6)
	return distances


func test_every_piece_knows_the_two_beside_it():
	DistanceField.to(terrain, GOAL, REACH, 0.5)
	var graph := terrain.outline_graph
	assert_gt(graph.squares.size(), 300)
	var ends := 0
	for number in range(graph.squares.size()):
		if graph.ahead[number] >= 0:
			assert_eq(graph.behind[graph.ahead[number]], number)
		else:
			ends += 1
		if graph.behind[number] >= 0:
			assert_eq(graph.ahead[graph.behind[number]], number)
	assert_eq(ends, 1, "it ends only at the rim of the opening")


func test_ways_share_one_net():
	var first := DistanceField.to(terrain, GOAL, REACH, 0.5)
	var second := DistanceField.to(terrain, Vector2(6.0, 8.0), REACH, 0.5)
	assert_eq(first._graph, second._graph)
	assert_ne(DistanceField.to(terrain, GOAL, 0.8, 0.5)._graph, first._graph, "but not with ants that step further")


func test_after_any_digging_it_is_what_a_new_one_would_be():
	for i in range(40):
		for bite in range(rng.int_between(1, 3)):
			_dig_somewhere()
		if i == 20:
			terrain.apply_bite(Vector2(4.0, 0.3), 0.8, 1e6)  # Through the top as well.
		var kept := DistanceField.to(terrain, GOAL, REACH, 0.5)
		var kept_distances := _distances(kept)
		var graph := terrain.outline_graph
		terrain.outline_graph = null
		assert_eq_deep(kept_distances, _distances(DistanceField.to(terrain, GOAL, REACH, 0.5)))
		terrain.outline_graph = graph
		terrain.dug_areas.clear()


func test_only_what_is_close_is_worked_out_anew():
	DistanceField.to(terrain, GOAL, REACH, 0.5)
	var graph := terrain.outline_graph
	var before := graph.squares.size()
	terrain.apply_bite(Vector2(16.3, 4.2), 0.6, 1e6)
	DistanceField.to(terrain, GOAL, REACH, 0.5)
	assert_eq(terrain.outline_graph, graph)
	assert_between(graph.squares.size() - before, 5, 60, "new pieces, at the end of the chamber")
	assert_between(graph.is_gone.count(1), 5, 60, "for those that are gone")


func test_a_way_from_before_does_not_know_what_is_new():
	var old := DistanceField.to(terrain, GOAL, REACH, 0.5)
	var far_off := Surface.nearest(terrain, Vector2(5.0, 8.3))
	var way := old.way_from(far_off["square"], far_off["index"])
	assert_ne(way, DistanceField.Way.NONE)
	terrain.apply_bite(Vector2(16.3, 4.2), 0.6, 1e6)
	DistanceField.to(terrain, Vector2(6.0, 8.0), REACH, 0.5)  # The net has been looked at again for another way.
	var new_piece := Surface.nearest(terrain, Vector2(16.9, 4.2))
	assert_eq(old.way_from(new_piece["square"], new_piece["index"]), DistanceField.Way.NONE)
	assert_eq(old.distance_from(new_piece["square"], new_piece["index"]), INF)
	assert_eq(old.way_from(far_off["square"], far_off["index"]), way, "and is as good as before elsewhere")


func test_nobody_steps_over_to_a_piece_that_is_gone():
	# Two walls of a shaft, 1.25 tiles apart. The right one is dug away.
	var field := DistanceField.to(terrain, Vector2(10.9, 2.0), REACH, 0.0)
	var left := Surface.nearest(terrain, Vector2(9.5, 2.0))
	assert_eq(field.way_from(left["square"], left["index"]), DistanceField.Way.ACROSS)
	terrain.apply_bite(Vector2(10.9, 2.0), 0.9, 1e6)
	OutlineGraph.of(terrain, REACH)
	assert_eq(field.way_from(left["square"], left["index"]), DistanceField.Way.NONE)
