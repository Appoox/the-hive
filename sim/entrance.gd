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

# Its place in SceneSim.entrances. An entrance never closes, so that never changes. The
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
# How wide its hole was, from the middle to the edge, when earth was last cleared out of it.
var cleared := 0.0
# The way out by it, from everywhere in the nest that an ant can stand (§6.3). Built
# again whenever something has been dug.
var way: DistanceField


func _init(entrance_id: int, nest_x: float) -> void:
	id = entrance_id
	x = nest_x
