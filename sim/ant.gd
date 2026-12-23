# sim/ant.gd
# One ant, as data (DESIGN.md §7.1, §15 item 6; CLAUDE.md hard rule 6). Minimal
# for v0.1: where it is on the surface, which way it faces, and what the player
# wants it to do. Movement moves it; nothing here moves itself.
class_name Ant
extends RefCounted

var id: int

# Where it is: a point on the terrain's outline (Surface), in tiles, and which
# piece of outline that point lies on. segment_index is -1 until Movement has
# placed the ant on a surface.
var position := Vector2.ZERO
var square := Vector2i.ZERO
var segment_index := -1

# The surface normal under the ant, out of the ground (DESIGN.md §6.1).
var normal := Vector2(0, -1)
# The normal the body is drawn with. It swings toward `normal` at a rate set by
# corner_ease, so corners read as curves rather than snaps (DESIGN.md §6.1).
var display_normal := Vector2(0, -1)

# Which way along the surface the ant faces: +1 along the outline's pointing
# direction (ground on its right), -1 against it. Turning round takes time:
# heading goes from 0 (facing +1) to PI (facing -1) at turn_rate.
var facing_sign := 1
var heading := 0.0

# What the player wants, set by input and read by Movement. move_intent is a
# direction in tile space, length 0 to 1, where the length scales speed.
# dig_intent digs under the ant's feet while it is standing still, toward
# dig_aim if that is not zero (TickInput.aim).
var move_intent := Vector2.ZERO
var dig_intent := false
var dig_aim := Vector2.ZERO

# Whether it dug soil on the latest tick, and the centre of the bite it was
# taking, in tiles. Set by Movement, for presentation to show the work. An ant
# told to dig rock is not digging: nothing there gives way.
var digging := false
var bite_centre := Vector2.ZERO
# The way its last bite went, as a unit vector, for as long as it goes on
# digging; zero before the first. Set by Movement, so that a held dig carries
# straight on.
var dig_direction := Vector2.ZERO

# Its way into the hole it has just dug (DESIGN.md §4.2). While `crossing`, the
# ground has gone from under it and it is making for `hole_wall`, a place on the
# hole's wall. From there it is `hole_distance` tiles along the wall to the
# hole's far end. Set and followed by Movement.
var crossing := false
var hole_wall := Vector2.ZERO
var hole_distance := 0.0


func _init(ant_id: int) -> void:
	id = ant_id


# DESIGN.md §6.1's facing: +1 or -1 when settled, passing through 0 while
# turning round, so presentation can use it directly as a horizontal flip.
func facing() -> float:
	return cos(heading)


func is_on_surface() -> bool:
	return segment_index >= 0


func is_entering_hole() -> bool:
	return crossing or hole_distance > 0.0
