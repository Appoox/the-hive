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
# All that are as far away as this, in tiles, wait for their turn on the same list (_flood).
const LEVEL := 0.5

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
# is nearer. Returns null if the ground is closed there. With `goes_through_dirt` it is as if there were no loose dirt: for whoever wants to know how much of it lies on the way.
static func out_at(terrain: Terrain, x: float, reach: float, step_cost: float, goes_through_dirt := false) -> DistanceField:
	var rims := Surface.rims_at(terrain, x)
	if rims.is_empty():
		return null
	return _leading_to(terrain, rims, reach, step_cost, goes_through_dirt)


# One that leads nowhere, from wherever it is asked.
static func nowhere(terrain: Terrain, reach: float) -> DistanceField:
	return _leading_to(terrain, [] as Array[Dictionary], reach, 0.0)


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


# The pieces of outline that the way from one of them leads along, from there to the goal, by their numbers in the graph. None if there is no way.
func _numbers_to_goal(square: Vector2i, index: int) -> PackedInt32Array:
	var numbers := PackedInt32Array()
	var number: int = _graph.numbers.get(Vector3i(square.x, square.y, index), -1)
	while number >= 0 and number < _ways.size() and _ways[number] != Way.NONE and numbers.size() < _ways.size():
		numbers.append(number)
		match _ways[number]:
			Way.HERE:
				return numbers
			Way.FORWARD:
				number = _graph.ahead[number]
			Way.BACKWARD:
				number = _graph.behind[number]
			_:
				number = _landings[number]
	return PackedInt32Array()


# The same, each as Surface.nearest() returns a place.
func places_to_goal(square: Vector2i, index: int) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for number in _numbers_to_goal(square, index):
		places.append({"square": _graph.squares[number], "index": _graph.indices[number], "point": _graph.middles[number]})
	return places


# For how many tiles the way from a piece of outline to the goal leads through loose dirt, or INF if there is no way. Only for one that goes through that.
func dirt_on_way(square: Vector2i, index: int) -> float:
	var numbers := _numbers_to_goal(square, index)
	var lies_there := 0.0
	for number in numbers:
		lies_there += _graph.half_lengths[number] * 2.0 if _graph.is_filled[number] == 1 else 0.0
	return lies_there if not numbers.is_empty() else INF


# Where to step over to from a piece whose way is ACROSS, as Surface.nearest()
# returns a place.
func landing_from(square: Vector2i, index: int) -> Dictionary:
	var landing := _landings[_graph.numbers[Vector3i(square.x, square.y, index)]]
	return {"square": _graph.squares[landing], "index": _graph.indices[landing], "point": _graph.middles[landing]}


# Spreads outward from the goals. Each piece that has got a way, or a shorter one than it
# had, offers its neighbours the way through it. Those that are nearest take their turn first: they
# wait in lists, one for every LEVEL tiles of the way. So nearly every piece gets the shortest
# way at once, and spreads only once. Until v0.14 they took turns in the order in which they had
# got theirs, and each spread five to fifteen times, because a way across a gap was always there first.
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
	# How far away each was when it had its last turn. If it is no nearer now it needs no other.
	var spread_at := distances.duplicate()
	var levels: Array[PackedInt32Array] = [starts.duplicate()]
	for start in starts:
		distances[start] = 0.0
		ways[start] = Way.HERE
	if not later.is_empty():
		levels.resize(int(LATER / LEVEL) + 1)
		levels[-1] = later.duplicate()
		for start in later:
			distances[start] = LATER
			ways[start] = Way.HERE
	var last := levels.size() - 1
	var level := 0
	while level <= last:
		# More of them may come into the same list while it is gone through.
		var waiting := levels[level]
		level += 1
		var turn := 0
		while turn < waiting.size():
			var number := waiting[turn]
			turn += 1
			var distance := distances[number]
			if spread_at[number] == distance:
				continue
			spread_at[number] = distance
			var to_end := distance + half_lengths[number]
			var is_in_dirt := is_filled[number] == 1 and not goes_through_dirt
			var other := ahead[number]
			# The piece ahead has to come backward to get here, and the one behind forward. The same is written out three
			# times, because a loop or a call would take as long as all the rest.
			if other >= 0:
				var through := to_end + half_lengths[other]
				if through < distances[other] and not (is_in_dirt and is_filled[other] == 0):
					distances[other] = through
					ways[other] = Way.BACKWARD
					var on := int(through / LEVEL)
					while on > last:
						levels.append(PackedInt32Array())
						last += 1
					levels[on].append(other)
			other = behind[number]
			if other >= 0:
				var through := to_end + half_lengths[other]
				if through < distances[other] and not (is_in_dirt and is_filled[other] == 0):
					distances[other] = through
					ways[other] = Way.FORWARD
					var on := int(through / LEVEL)
					while on > last:
						levels.append(PackedInt32Array())
						last += 1
					levels[on].append(other)
			# Whatever faces this piece straight across the open can step over to it.
			other = facing[number]
			if other >= 0:
				var through := distance + gaps[number] + step_cost
				if through < distances[other] and not (is_in_dirt and is_filled[other] == 0):
					distances[other] = through
					ways[other] = Way.ACROSS
					landings[other] = number
					var on := int(through / LEVEL)
					while on > last:
						levels.append(PackedInt32Array())
						last += 1
					levels[on].append(other)
	_distances = distances
	_ways = ways
	_landings = landings

