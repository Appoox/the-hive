# sim/remains.gd
# What is left of an ant or a worm that has died (DESIGN.md §7.5). It lies where it fell, and it
# is food: the workers carry it home crumb by crumb. What nobody has come for withers away.
#
# Seeds that somebody has buried long ago (§4.8) are no different once they have been dug up, only
# that they keep for ever.
class_name Remains
extends RefCounted

enum Of { WORKER, SOLDIER, WORM, SEEDS, INSECT }

# Whose they are: its id, among ants or among worms.
var of: Of
var subject_id: int
# Where they lie, in tiles, and which way round: on the surface in radians, and in the nest
# whether its head is to the right, as +1 or -1.
var position: Vector2
var bearing := 0.0
var facing_sign := 1
# The places along the body of a worm, in tiles: ants get at any part of it. Of an ant it is just the
# one.
var parts := PackedVector2Array()
# What an insect looked like that has been dragged into the nest whole. Else null.
var insect: Insect
# How fast it is falling, in tiles a second, on its way down into the nest (Foods).
var falls := 0.0
# What buried seeds are of.
var kind := Crumb.Kind.GRASS_SEED
# How much there was, and how much is left.
var full: int
var crumbs: int
# How long until they have withered, in seconds.
var left_for: float


func _init(whose: Of, whose_id: int, place: Vector2, amount: int, seconds: float) -> void:
	of = whose
	subject_id = whose_id
	position = place
	parts = [place]
	full = amount
	crumbs = amount
	left_for = seconds


# Whether it is meat (Foods). Only seeds are not.
func is_meat() -> bool:
	return of != Of.SEEDS


# How far it is from a place to the nearest part, in tiles.
func distance_to(place: Vector2) -> float:
	var nearest := INF
	for part in parts:
		nearest = minf(nearest, part.distance_to(place))
	return nearest
