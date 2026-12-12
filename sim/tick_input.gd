# sim/tick_input.gd
# What the possessed ant is told to do for one tick (DESIGN.md §3.2, §11.1).
#
# game/ turns touch into one of these and passes it to World.tick(); nothing
# else from input reaches the sim. A run is therefore its seed plus the list of
# TickInputs it was given, which is what makes a replay a few kilobytes and
# lets a test feed two worlds the same run.
class_name TickInput
extends RefCounted

# The drag, as a direction in tile space of length 0 to 1. The length scales
# speed up to crawl_speed (DESIGN.md §6.1).
var move := Vector2.ZERO
# Dig under the feet. Acts only while the ant is standing still (§11.1).
var dig := false


func _init(move_direction := Vector2.ZERO, dig_held := false) -> void:
	move = move_direction
	dig = dig_held
