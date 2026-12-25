# sim/spatial_index.gd
# Which ants are near a place (DESIGN.md §6.5). Whoever wants to know that asks here
# (CLAUDE.md hard rule 7), so that how it is found out can change without anybody
# noticing.
#
# So far it simply looks at every ant. The questions asked yet come up when an ant dies and
# while there is a worm, and the grid that §6.5 describes would cost more to keep than it
# saves.
class_name SpatialIndex
extends RefCounted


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


# The ant of this caste nearest to `place`, or null if there is none. Of two just as
# near, the one that comes first.
static func nearest(ants: Array[Ant], caste: Ant.Caste, place: Vector2) -> Ant:
	var found: Ant = null
	for ant in ants:
		if ant.caste == caste and (found == null or ant.position.distance_to(place) < found.position.distance_to(place)):
			found = ant
	return found
