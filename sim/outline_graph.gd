# sim/outline_graph.gd
# The outline of the nest as a net (DESIGN.md §6.3): every piece of it that ants can get
# to (Surface), which pieces it goes on into at its two ends, and which one it faces
# across the open. Every way through the nest is found on it (DistanceField).
#
# Working out the net takes much longer than finding a way on it. So all ways share one,
# which stays with the terrain, and when something is dug only the pieces around it are
# worked out anew. Before that, each bite that opened in a grown nest stopped the game
# for a quarter of a second, and longer with every entrance more.
class_name OutlineGraph
extends RefCounted

# How much further than they can step ants' surroundings are looked at again after a
# bite, in cells: a piece lies half a cell off its square, and a line can graze the next.
const MARGIN := 3
# How many pieces there can be in one square.
const MOST_IN_SQUARE := 2

# How far ants can step across, in tiles: that is what `facing` goes by.
var reach: float

# One entry for each piece, by its number. One that is gone keeps its number, because
# ways that were found before still have it. Nothing leads there any more.
var squares: Array[Vector2i] = []
var indices := PackedInt32Array()
var middles := PackedVector2Array()
var half_lengths := PackedFloat64Array()
var is_gone := PackedByteArray()
# The numbers of the pieces that it goes on into, the way it points and the other way, and
# of the one that it faces straight across the open, with the distance there. -1 is none.
var ahead := PackedInt32Array()
var behind := PackedInt32Array()
var facing := PackedInt32Array()
var gaps := PackedFloat64Array()
# Each piece's number, by its square (x, y) and its index there (z). Looked up, never
# iterated.
var numbers: Dictionary[Vector3i, int] = {}

# Those whose neighbours have not been looked up yet, or have to be again.
var _unlinked := PackedInt32Array()


# The one that is kept with this terrain, for ants that can step across `step_reach`
# tiles, as the ground is now.
static func of(terrain: Terrain, step_reach: float) -> OutlineGraph:
	var graph := terrain.outline_graph
	if graph == null or graph.reach != step_reach:
		graph = OutlineGraph.new()
		graph.reach = step_reach
		terrain.outline_graph = graph
	else:
		graph._look_again(terrain, terrain.dug_areas)
	terrain.dug_areas.clear()
	return graph


# The number of a piece, named as Surface.nearest() names one. It is in the net from now
# on, and so is everything that it is connected with.
func include(terrain: Terrain, square: Vector2i, index: int) -> int:
	var number := _number(square, index, Surface.segments_in(terrain, square)[index])
	_link(terrain)
	return number


# Drops the pieces that digging in these areas, in cells, has changed, and finds out what
# is there now.
func _look_again(terrain: Terrain, areas: Array[Rect2i]) -> void:
	if areas.is_empty():
		return
	# The same squares as Surface.forget_around() names.
	for area in areas:
		for key in _keys_in(Rect2i(area.position - Vector2i(2, 2), area.size + Vector2i(3, 3))):
			is_gone[numbers[key]] = 1
			numbers.erase(key)
	# Those further off are as they were, but they may go on into another piece now, or
	# face another. The new ones turn up as their neighbours.
	var around := ceili(reach * terrain.cells_per_tile) + MARGIN
	for area in areas:
		for key in _keys_in(area.grow(around)):
			_unlinked.append(numbers[key])
	_link(terrain)


# The names of the pieces in an area, in squares.
func _keys_in(area: Rect2i) -> Array[Vector3i]:
	var keys: Array[Vector3i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			for index in range(MOST_IN_SQUARE):
				var key := Vector3i(x, y, index)
				if numbers.has(key):
					keys.append(key)
	return keys


# Looks up the neighbours of every piece that is waiting for it, and then those of the
# pieces that this has turned up, and so on.
func _link(terrain: Terrain) -> void:
	while not _unlinked.is_empty():
		var number := _unlinked[-1]
		_unlinked.resize(_unlinked.size() - 1)
		var square := squares[number]
		var segment: Surface.Segment = Surface.segments_in(terrain, square)[indices[number]]
		var next := Surface.next_segment(terrain, square, segment, true)
		var found := -1 if next.is_empty() else _number(next["square"], next["index"], next["segment"])
		ahead[number] = found
		next = Surface.next_segment(terrain, square, segment, false)
		found = -1 if next.is_empty() else _number(next["square"], next["index"], next["segment"])
		behind[number] = found
		facing[number] = -1
		if reach > 0.0:
			next = Surface.first_hit(terrain, middles[number], segment.normal(), reach)
			if not next.is_empty():
				found = _number(next["square"], next["index"], Surface.segments_in(terrain, next["square"])[next["index"]])
				facing[number] = found
				gaps[number] = next["distance"]


# The number of a piece, giving it the next one if it has none yet.
func _number(square: Vector2i, index: int, segment: Surface.Segment) -> int:
	var key := Vector3i(square.x, square.y, index)
	var known: int = numbers.get(key, -1)
	if known >= 0:
		return known
	var number := squares.size()
	numbers[key] = number
	squares.append(square)
	indices.append(index)
	middles.append((segment.from + segment.to) / 2.0)
	half_lengths.append(segment.length() / 2.0)
	is_gone.append(0)
	ahead.append(-1)
	behind.append(-1)
	facing.append(-1)
	gaps.append(0.0)
	_unlinked.append(number)
	return number
