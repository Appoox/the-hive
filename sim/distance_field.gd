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

# So much further away, in tiles, counts a place that can wait (to_dirt).
const LATER := 80.0

# The places all ways lead to: points on the outline, in tiles. One, or the two
# rims of an opening.
var goals := PackedVector2Array()

# The pieces of outline and how they lie next to each other. All fields share it, and it
# goes on changing with the terrain after this one is built.
var _graph: OutlineGraph
# One entry for each piece that there was then, by its number in the graph: from the
# middle of the piece to the goal, in tiles of crawling, which way that is, and, where
# that is ACROSS, the number of the piece to step over to.
var _distances := PackedFloat64Array()
var _ways := PackedByteArray()
var _landings := PackedInt32Array()


# The way to the point of the outline nearest to `place`, for ants that can step
# across `reach` tiles. Setting off across a gap takes as long as crawling
# `step_cost` tiles (Movement.step_cost), so a way that saves less than that is
# not taken. Returns null if the terrain has no outline at all.
#
# Whoever digs there goes through loose dirt as well.
static func to(terrain: Terrain, place: Vector2, reach: float, step_cost: float, goes_through_dirt := false) -> DistanceField:
	var found := Surface.nearest(terrain, place)
	if found.is_empty():
		return null
	var places: Array[Dictionary] = [found]
	return _leading_to(terrain, places, reach, step_cost, goes_through_dirt)


# The way to whichever of these places is nearest. Null if the terrain has no outline at all.
static func to_any(terrain: Terrain, places: PackedVector2Array, reach: float, step_cost: float) -> DistanceField:
	var found: Array[Dictionary] = []
	for place in places:
		var nearest := Surface.nearest(terrain, place)
		if nearest.is_empty():
			return null
		found.append(nearest)
	return _leading_to(terrain, found, reach, step_cost)


# The way to whichever of these places is nearer, from either side of something that lies
# between them. Null if the terrain has no outline at all.
static func to_either(terrain: Terrain, places: PackedVector2Array, reach: float, step_cost: float) -> DistanceField:
	var found: Array[Dictionary] = []
	for place in places:
		var nearest := Surface.nearest(terrain, place)
		if nearest.is_empty():
			return null
		found.append(nearest)
	return _leading_to(terrain, found, reach, step_cost, true)


# The way out of the opening to the outside around `x`, to whichever of its rims
# is nearer. Returns null if the ground is closed there.
static func out_at(terrain: Terrain, x: float, reach: float, step_cost: float) -> DistanceField:
	var rims := Surface.rims_at(terrain, x)
	if rims.is_empty():
		return null
	return _leading_to(terrain, rims, reach, step_cost)


# The way to where the loose dirt begins, wherever that is nearest. Null if there is none that
# anybody could get at.
#
# What lies in one of these areas comes first: whatever else there is counts as if it were LATER tiles further away.
static func to_dirt(terrain: Terrain, reach: float, step_cost: float, first: Array[Rect2] = []) -> DistanceField:
	var field := DistanceField.new()
	field._graph = OutlineGraph.of(terrain, reach)
	var starts := field._graph.edges_of_dirt()
	if starts.is_empty():
		return null
	var now := PackedInt32Array()
	var later := PackedInt32Array()
	for number in starts:
		var middle := field._graph.middles[number]
		field.goals.append(middle)
		if first.any(func(area: Rect2) -> bool: return area.has_point(middle)):
			now.append(number)
		else:
			later.append(number)
	field._flood(now if not now.is_empty() else later, step_cost, false, later if not now.is_empty() else PackedInt32Array())
	return field


# The field for these places on the outline, as Surface.nearest() returns one.
static func _leading_to(terrain: Terrain, places: Array[Dictionary], reach: float, step_cost: float, goes_through_dirt := false) -> DistanceField:
	var field := DistanceField.new()
	field._graph = OutlineGraph.of(terrain, reach)
	var starts := PackedInt32Array()
	for place in places:
		field.goals.append(place["point"])
		starts.append(field._graph.include(terrain, place["square"], place["index"]))
	field._flood(starts, step_cost, goes_through_dirt)
	return field


# Which way to go from a piece of outline, named as Surface.nearest() names one. NONE too
# if the piece is newer than this field, or if the one to step over to is gone.
func way_from(square: Vector2i, index: int) -> Way:
	var number: int = _graph.numbers.get(Vector3i(square.x, square.y, index), -1)
	if number < 0 or number >= _ways.size():
		return Way.NONE
	var way := _ways[number] as Way
	return Way.NONE if way == Way.ACROSS and _graph.is_gone[_landings[number]] == 1 else way


# How far it is to the goal from the middle of a piece of outline, in tiles of
# crawling, or INF if there is no way.
func distance_from(square: Vector2i, index: int) -> float:
	var number: int = _graph.numbers.get(Vector3i(square.x, square.y, index), -1)
	return _distances[number] if number >= 0 and number < _distances.size() else INF


# Where to step over to from a piece whose way is ACROSS, as Surface.nearest()
# returns a place.
func landing_from(square: Vector2i, index: int) -> Dictionary:
	var landing := _landings[_graph.numbers[Vector3i(square.x, square.y, index)]]
	return {"square": _graph.squares[landing], "index": _graph.indices[landing], "point": _graph.middles[landing]}


# Spreads outward from the goals. Each piece that has got a way, or a shorter one than it
# had, offers its neighbours the way through it. They take turns in the order they got it.
# So now and then one spreads that will get a shorter way later, and then it spreads
# again. That is still much quicker than always looking for the nearest of all that wait.
#
# Loose dirt fills some of them. From there a way leads out, but none leads in from outside.
#
# Everything is kept in local variables here: this loop goes through thousands of pieces,
# and it is what a colony's ways cost.
#
# What is in `later` is a goal too, but only for those who are LATER tiles further from any other, or cannot get there.
func _flood(starts: PackedInt32Array, step_cost: float, goes_through_dirt := false, later := PackedInt32Array()) -> void:
	var ahead := _graph.ahead
	var behind := _graph.behind
	var facing := _graph.facing
	var gaps := _graph.gaps
	var half_lengths := _graph.half_lengths
	var is_filled := _graph.is_filled
	var count := ahead.size()
	var distances := PackedFloat64Array()
	distances.resize(count)
	distances.fill(INF)
	var ways := PackedByteArray()
	ways.resize(count)
	ways.fill(Way.NONE)
	var landings := PackedInt32Array()
	landings.resize(count)
	landings.fill(-1)
	var waiting := PackedInt32Array()
	var is_waiting := PackedByteArray()
	is_waiting.resize(count)
	is_waiting.fill(0)
	for start in starts:
		distances[start] = 0.0
		ways[start] = Way.HERE
		waiting.append(start)
		is_waiting[start] = 1
	for start in later:
		distances[start] = LATER
		ways[start] = Way.HERE
		waiting.append(start)
		is_waiting[start] = 1
	var turn := 0
	while turn < waiting.size():
		var number := waiting[turn]
		turn += 1
		is_waiting[number] = 0
		var to_end := distances[number] + half_lengths[number]
		var is_in_dirt := is_filled[number] == 1 and not goes_through_dirt
		# The piece ahead has to come backward to get here, and the one behind forward.
		var other := ahead[number]
		if other >= 0 and to_end + half_lengths[other] < distances[other] and not (is_in_dirt and is_filled[other] == 0):
			distances[other] = to_end + half_lengths[other]
			ways[other] = Way.BACKWARD
			if is_waiting[other] == 0:
				is_waiting[other] = 1
				waiting.append(other)
		other = behind[number]
		if other >= 0 and to_end + half_lengths[other] < distances[other] and not (is_in_dirt and is_filled[other] == 0):
			distances[other] = to_end + half_lengths[other]
			ways[other] = Way.FORWARD
			if is_waiting[other] == 0:
				is_waiting[other] = 1
				waiting.append(other)
		# Whatever faces this piece straight across the open can step over to it.
		other = facing[number]
		if other >= 0 and distances[number] + gaps[number] + step_cost < distances[other] and not (is_in_dirt and is_filled[other] == 0):
			distances[other] = distances[number] + gaps[number] + step_cost
			ways[other] = Way.ACROSS
			landings[other] = number
			if is_waiting[other] == 0:
				is_waiting[other] = 1
				waiting.append(other)
	_distances = distances
	_ways = ways
	_landings = landings
