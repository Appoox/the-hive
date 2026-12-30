# sim/entrance.gd
# One opening between the nest and the surface (DESIGN.md §10.3): the top of a shaft in
# the one, and a hole in the ground in the other. Both scenes hold the same ones, in the
# order they were opened.
class_name Entrance
extends RefCounted

# What WorldState leaves out.
const NOT_KEPT: Array[String] = ["way"]
# A hole in the ground is at least this large, from its middle to its edge in tiles,
# however little has been dug open so far. Ants have to find their way into it.
const SMALLEST_RADIUS := 0.5

# Its place in SceneSim.entrances. An entrance is never taken away, not even when it has fallen in, so that never changes. The
# first is the nest's own.
var id: int
# Where it is in the nest, in tiles from the left: somewhere in the opening, not
# necessarily in its middle once that has been dug wider.
var x: float
# Where it is on the surface: the middle of the hole (SurfaceSim.put_on_the_ground), and
# how far its edge is from there.
var place := Vector2.ZERO
var radius := SMALLEST_RADIUS
# How much spoil lies heaped up around it (§4.3), in handfuls of Hauling.HANDFUL square tiles,
# and how far that reaches from the middle of the hole, in tiles. Hauling adds to it.
var heap := 0.0
var heap_reach := 0.0
# Whether a worm has made it (Raids), and how many ants have gone through it since the last rain. If hardly any have, the
# next one washes some earth into it, from 0 to 1 (Weather). Once it has fallen in only a hollow is left, and nobody can go
# through.
var is_worms := false
# The same for good, whatever has become of it since: with a wall of earth around it, `is_worms` is over.
var made_by_worm := false
var passages := 0
var fallen := 0.0
var is_fallen_in := false
# Whether its shaft leads nowhere any more, because the player has closed it for good (Closing.shut). It counts as fallen in from then on, so nobody goes in. The earth comes down as soon as everybody is out.
var is_falling_in := false
# How full of earth its shaft is that ants of another colony have thrown in, from 0 to 1, whether any has come on this tick, and what closes it once it is full (Plugging).
var filled := 0.0
var filled_lately := false
var stoppers: Array[Closing.Plug] = []
# How wide its hole was, from the middle to the edge, when earth was last cleared out of it.
var cleared := 0.0
# The roof that ants have laid around it (Roof): of what each of its pieces is (Roof.Of), or nothing at all before there are any, and how much of its time
# each has left, from 1 to 0. How far its hole is covered, from 0 to 1. And how much of the cold outside gets in by it, as a share.
var roof := PackedByteArray()
var roof_left := PackedFloat32Array()
var lid := 0.0
var draught := 1.0
# How far the roof reaches from the edge of the hole, in tiles, or will, once there is one. 0 if nobody builds any.
var roof_reach := 0.0
# The way out by it, from everywhere in the nest that an ant can stand (§6.3). Built
# again whenever something has been dug.
var way: DistanceField


func _init(entrance_id: int, nest_x: float) -> void:
	id = entrance_id
	x = nest_x
