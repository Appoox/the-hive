# sim/spatial_index.gd
# Which ants are near a place (DESIGN.md §6.5). Whoever wants to know that asks here
# (CLAUDE.md hard rule 7), so that how it is found out can change without anybody
# noticing.
#
# So far it simply looks at every ant. The questions asked yet come up when an ant dies and
# while there is a worm, and the grid that §6.5 describes would cost more to keep than it
# saves.
#
# For what stands still, such as plants, there is such a grid (`over`). There can be many hundreds of
# them, and each looks at its neighbours every second.
class_name SpatialIndex
extends RefCounted

# The grid: how long a side of its squares is, in tiles, how many there are beside each other, and what
# stands on each, row by row.
var _side := 1.0
var _across := 1
var _down := 1
var _squares: Array[Array] = []


# --- What stands still ------------------------------------------------------------------------------

# An empty grid over ground of this size.
static func over(size: Vector2, side: float) -> SpatialIndex:
	var index := SpatialIndex.new()
	index._side = side
	index._across = ceili(size.x / side)
	index._down = ceili(size.y / side)
	for i in range(index._across * index._down):
		index._squares.append([])
	return index


func note(thing: RefCounted, place: Vector2) -> void:
	_squares[_square(place)].append(thing)


func forget(thing: RefCounted, place: Vector2) -> void:
	_squares[_square(place)].erase(thing)


# Everything that may stand within `reach` tiles of a place, always in the same order, and some that stand a
# little further off. How far each really is, whoever asks has to see.
func around(place: Vector2, reach: float) -> Array:
	var found := []
	for y in range(maxi(floori((place.y - reach) / _side), 0), mini(floori((place.y + reach) / _side), _down - 1) + 1):
		for x in range(maxi(floori((place.x - reach) / _side), 0), mini(floori((place.x + reach) / _side), _across - 1) + 1):
			found.append_array(_squares[y * _across + x])
	return found


func _square(place: Vector2) -> int:
	return clampi(floori(place.y / _side), 0, _down - 1) * _across + clampi(floori(place.x / _side), 0, _across - 1)


# --- Ants -------------------------------------------------------------------------------------------

# The ant nearest to `place`, no further than `reach` tiles from it, among those that fit. Null if
# there is none. Of two just as near, the one that comes first.
static func nearest_of(ants: Array[Ant], place: Vector2, reach: float, fits: Callable) -> Ant:
	var found: Ant = null
	for ant in ants:
		var gap := ant.position.distance_to(place)
		if (gap < reach or (found == null and gap <= reach)) and fits.call(ant):
			reach = gap
			found = ant
	return found


# All that are no further than `reach` tiles from `place`, in the order in which they come.
static func all_near(ants: Array[Ant], place: Vector2, reach: float) -> Array[Ant]:
	var found: Array[Ant] = []
	for ant in ants:
		if ant.position.distance_to(place) <= reach:
			found.append(ant)
	return found


# The ant of this caste nearest to `place`, or null if there is none. Of two just as
# near, the one that comes first.
static func nearest(ants: Array[Ant], caste: Ant.Caste, place: Vector2) -> Ant:
	var found: Ant = null
	for ant in ants:
		if ant.caste == caste and (found == null or ant.position.distance_to(place) < found.position.distance_to(place)):
			found = ant
	return found
