# sim/tick_input.gd
# What the possessed ant is told to do for one tick (DESIGN.md §3.2, §11.1).
#
# game/ turns touch into one of these and passes it to World.tick(); nothing
# else from input reaches the sim. A run is therefore its seed plus the list of
# TickInputs it was given, which is what makes a replay a few kilobytes and
# lets a test feed two worlds the same run.
class_name TickInput
extends RefCounted

const STEADILY := -1

# The drag, as a direction in tile space of length 0 to 1. The length scales
# speed up to crawl_speed (DESIGN.md §6.1).
var move := Vector2.ZERO
# Dig under the feet. Acts only while the ant is standing still (§11.1).
var dig := false
# Which way to dig, as a direction in tile space; its length does not matter.
# Zero is not aimed: straight into the ground under the feet (§4.2).
var aim := Vector2.ZERO
# How it digs, while `dig` says that it does: by strokes of the thumb (DESIGN.md §11.1), how
# many of them since the last tick, each so much work as Movement.stroke_dig_time says. Or
# STEADILY, a tick's work on every tick. No thumb does that any more, but it is how to tell
# in a test how much work has gone into a dig.
var strokes := STEADILY
# How many times it has been jerked to and fro since the last tick while strangers have hold of the ant (Brawl).
var tugs := 0
# How far the thumb's way has turned since the last tick while it draws an arc on a leaf (Cutting), in radians: above 0 is clockwise on the screen.
var arc := 0.0
# Whether the button for taking up and putting down is held (Handling), and whether the one
# for alarm has been tapped since the last tick (Alarm).
var act := false
var alarm := false
# Whether the button for going on as another ant has been tapped since the last tick.
var go_on := false
# Whether the button with the wings has been tapped since the last tick: the player goes on as the young queen (Swarming).
var fly := false
# Sends the next worm at once, for trying things out (tools/colony_overlay.gd).
var send_worm := false
# The same for rain, and for the next season.
var send_rain := false
var send_season := false
# And for a young queen who waits on the hill for the player (Swarming).
var send_queen := false
# And for the scout of the rivals, or a raid whatever she has seen (Raiding).
var send_scout := false
var send_raid := false
# Whether the player has let go of the ant altogether, as when watching the whole
# colony. Then it lives as any other does, and the rest of this means nothing. A thumb
# that is merely not on the screen is something else: the ant stands still and waits.
var is_away := false


func _init(move_direction := Vector2.ZERO, dig_held := false, dig_aim := Vector2.ZERO) -> void:
	move = move_direction
	dig = dig_held
	aim = dig_aim


# Whether there is something in it that is only told once, and that is of any concern to more nests than the one where the player is (Kin).
func tells_everybody() -> bool:
	return send_worm or send_rain or send_season or send_queen or send_scout or send_raid


# What a colony is told that is left to itself.
static func away() -> TickInput:
	var input := TickInput.new()
	input.is_away = true
	return input
