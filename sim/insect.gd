# sim/insect.gd
# A dead insect that lies on the surface (DESIGN.md §8.8): meat, and far too large for one ant.
# Several take hold of it around its edge and drag it home together (Foods).
class_name Insect
extends RefCounted

# What it looks like. That makes no difference to the ants.
enum Kind { BEETLE, CATERPILLAR, FLY }

# How long and how wide the smallest and the largest are, in tiles.
const LENGTH := Vector2(1.7, 3.6)
const WIDTH := Vector2(0.95, 2.0)
# There is a place to take hold every so many tiles around its edge, and this far out from there is
# the middle of the ant that has it.
const APART := 0.62
const ANT_STANDS_OUT := 0.3

var id: int
var kind: Kind
# Where its middle is, in tiles, and which way its head points, in radians.
var position: Vector2
var bearing := 0.0
# How many pieces it was when it died, how many are left, and how large it is among insects, from 0
# to 1.
var full: int
var pieces: int
var size_share: float
# Whether it lies at an entrance that is too narrow for it. There it is cut up.
var is_home := false
# How long it has not moved, in seconds, how many ants have hold of it, and how fast it moves, in
# tiles a second.
var still_for := 0.0
var holders := 0
# Whether those are of the colony that is a guest on this land (Rivals). As long as one colony has it, ants of the other cannot take hold: first they have to drive those away.
var is_guests := false
# And which nest of their colony they bring it to (World.nest_number).
var nest := 0
var speed := Vector2.ZERO
# Round which side of a stone it is being dragged, 1 or -1, or 0 while none is in the way.
var way_round := 0


func _init(insect_id: int, what: Kind, place: Vector2, amount: int, share: float) -> void:
	id = insect_id
	kind = what
	position = place
	full = amount
	pieces = amount
	size_share = share


func length() -> float:
	return lerpf(LENGTH.x, LENGTH.y, size_share)


func width() -> float:
	return lerpf(WIDTH.x, WIDTH.y, size_share)


# How many ants can take hold of it at once.
func places() -> int:
	return floori(PI * (length() + width()) / 2.0 / APART)


# Where the middle of the ant is that has the place with this number, from the middle of the insect and
# as if its head pointed to the right.
func hold(number: int) -> Vector2:
	var turn := TAU * number / places()
	return Vector2(cos(turn) * (length() / 2.0 + ANT_STANDS_OUT), sin(turn) * (width() / 2.0 + ANT_STANDS_OUT))


# How far a place is from its edge, in tiles. Below 0 is on it.
func distance_to(place: Vector2) -> float:
	var off := (place - position).rotated(-bearing)
	var half := Vector2(length(), width()) / 2.0
	# Good enough for an ellipse that is not very long.
	var out := (off / half).length()
	return (out - 1.0) * off.length() / maxf(out, 0.001) if out > 0.001 else -half.y
