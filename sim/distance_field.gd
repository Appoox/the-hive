# sim/distance_field.gd
# The way to one place in the nest from everywhere an ant can stand (DESIGN.md
# §6.3). A flood spreads outward from that place, and each piece of outline
# (Surface) keeps the way back it came by. An ant looks up the piece it stands on
# and goes that way, so finding its way costs it next to nothing, however far it
# has to go and however many others are going there.
#
# The flood runs where ants go: along the outline, and across gaps they can step
# over. Spreading it over the open tiles between, as a flood fill usually does,
# finds the shortest way through the air, and an ant cannot take that. Below a
# tunnel mouth high in a chamber wall it points straight up off the floor, and
# there ants stopped and got no further.
#
# Nothing here changes once it is built. When the terrain does, another is built
# (§3.3 step 4).
class_name DistanceField
extends RefCounted

# Which way to go from a piece of outline.
enum Way {
	NONE,      # Nowhere: the place cannot be reached from here.
	HERE,      # The place itself lies on this piece.
	FORWARD,   # Along the outline, the way it points.
	BACKWARD,  # Along it, the other way.
	ACROSS,    # Off it, straight over to landing_from().
}

# The places all ways lead to: points on the outline, in tiles. One, or the two
# rims of an opening.
var goals := PackedVector2Array()

# One entry for each piece of outline the flood has reached, in the order it
# first got there. A piece is known by its place in that order, its number.
var _squares: Array[Vector2i] = []
var _indices := PackedInt32Array()
var _middles := PackedVector2Array()
var _lengths := PackedFloat64Array()
# From the middle of the piece to the goal, in tiles of crawling.
var _distances := PackedFloat64Array()
var _ways := PackedByteArray()
# The number of the piece to step over to, where the way is ACROSS.
var _landings := PackedInt32Array()
# Each piece's number, by its square (x, y) and its index there (z). Looked up,
# never iterated.
var _numbers: Dictionary[Vector3i, int] = {}
# The pieces the flood has yet to spread from, the nearest last, and how near each
# is: its distance below zero, since a sorted array runs upward. Empty once built.
var _waiting := PackedInt32Array()
var _waiting_nearness := PackedFloat64Array()


# The way to the point of the outline nearest to `place`, for ants that can step
# across `reach` tiles. Setting off across a gap takes as long as crawling
# `step_cost` tiles (Movement.step_cost), so a way that saves less than that is
# not taken. Returns null if the terrain has no outline at all.
static func to(terrain: Terrain, place: Vector2, reach: float, step_cost: float) -> DistanceField:
	var found := Surface.nearest(terrain, place)
	if found.is_empty():
		return null
	var places: Array[Dictionary] = [found]
	return _leading_to(terrain, places, reach, step_cost)


# The way out of the opening to the outside around `x`, to whichever of its rims
# is nearer. Returns null if the ground is closed there.
static func out_at(terrain: Terrain, x: float, reach: float, step_cost: float) -> DistanceField:
	var rims := Surface.rims_at(terrain, x)
	if rims.is_empty():
		return null
	return _leading_to(terrain, rims, reach, step_cost)


# The field for these places on the outline, as Surface.nearest() returns one.
static func _leading_to(terrain: Terrain, places: Array[Dictionary], reach: float, step_cost: float) -> DistanceField:
	var field := DistanceField.new()
	for place in places:
		field.goals.append(place["point"])
		var start := field._number(place["square"], place["index"], Surface.segments_in(terrain, place["square"])[place["index"]])
		field._distances[start] = 0.0
		field._ways[start] = Way.HERE
		field._waiting_nearness.append(0.0)
		field._waiting.append(start)
	field._flood(terrain, reach, step_cost)
	return field


# Which way to go from a piece of outline, named as Surface.nearest() names one.
func way_from(square: Vector2i, index: int) -> Way:
	var number: int = _numbers.get(Vector3i(square.x, square.y, index), -1)
	return _ways[number] as Way if number >= 0 else Way.NONE


# How far it is to the goal from the middle of a piece of outline, in tiles of
# crawling, or INF if there is no way.
func distance_from(square: Vector2i, index: int) -> float:
	var number: int = _numbers.get(Vector3i(square.x, square.y, index), -1)
	return _distances[number] if number >= 0 else INF


# Where to step over to from a piece whose way is ACROSS, as Surface.nearest()
# returns a place.
func landing_from(square: Vector2i, index: int) -> Dictionary:
	var landing := _landings[_numbers[Vector3i(square.x, square.y, index)]]
	return {"square": _squares[landing], "index": _indices[landing], "point": _middles[landing]}


# Spreads outward from the pieces that are waiting, always from the nearest piece
# it has not spread from yet. By then nothing can make that one's own way any
# shorter, so once from each piece is enough.
func _flood(terrain: Terrain, reach: float, step_cost: float) -> void:
	while not _waiting.is_empty():
		var number := _waiting[-1]
		var is_outdated := -_waiting_nearness[-1] > _distances[number]
		_waiting.resize(_waiting.size() - 1)
		_waiting_nearness.resize(_waiting_nearness.size() - 1)
		if is_outdated:
			continue  # A shorter way to it was found since, and spread from.
		var square := _squares[number]
		var segment := Surface.segments_in(terrain, square)[_indices[number]]
		# The piece ahead has to come backward to get here, and the one behind forward.
		for forward: bool in [true, false]:
			var beside := Surface.next_segment(terrain, square, segment, forward)
			if beside.is_empty():
				continue
			var other := _number(beside["square"], beside["index"], beside["segment"])
			_offer(other, _distances[number] + (_lengths[number] + _lengths[other]) / 2.0,
					Way.BACKWARD if forward else Way.FORWARD, -1)
		# Whatever faces this piece straight across the open can step over to it.
		if reach > 0.0:
			var facing := Surface.first_hit(terrain, _middles[number], segment.normal(), reach)
			if not facing.is_empty():
				var other := _number(facing["square"], facing["index"], Surface.segments_in(terrain, facing["square"])[facing["index"]])
				_offer(other, _distances[number] + facing["distance"] + step_cost, Way.ACROSS, number)


# Gives a piece a way of this distance, unless the one it has is as short.
func _offer(number: int, distance: float, way: Way, landing: int) -> void:
	if distance >= _distances[number]:
		return
	_distances[number] = distance
	_ways[number] = way
	_landings[number] = landing
	var place := _waiting_nearness.bsearch(-distance)
	_waiting_nearness.insert(place, -distance)
	_waiting.insert(place, number)


# The number of a piece of outline, giving it the next one if it has none yet.
func _number(square: Vector2i, index: int, segment: Surface.Segment) -> int:
	var key := Vector3i(square.x, square.y, index)
	var known: int = _numbers.get(key, -1)
	if known >= 0:
		return known
	var number := _squares.size()
	_numbers[key] = number
	_squares.append(square)
	_indices.append(index)
	_middles.append((segment.from + segment.to) / 2.0)
	_lengths.append(segment.length())
	_distances.append(INF)
	_ways.append(Way.NONE)
	_landings.append(-1)
	return number
