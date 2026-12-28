# game/buzz.gd
# What one feels in the hand while one's own ant cuts a plant (Cutting, DESIGN.md §10.11), or is held by a stranger (Brawl). The jaw of a leaf-cutting ant trembles as it cuts, about
# a thousand times a second, so the phone buzzes softly with every bit that it gets through, and more when something gives way.
#
# Android asks for a permission for that, in export_presets.cfg. Without a motor in it nothing happens.
class_name Buzz
extends RefCounted

# For how long, in milliseconds (x), and how strongly, from 0 to 1 (y).
const SLICES := Vector2(60.0, 0.22)
const GNAWS := Vector2(30.0, 0.4)
const COMES_OFF := Vector2(45.0, 0.6)
const BREAKS := Vector2(70.0, 0.8)
const HITS_GROUND := Vector2(120.0, 1.0)
# A stranger takes hold of one's ant (Brawl), and one tugs.
const IS_HELD := Vector2(90.0, 0.7)
const TUGS := Vector2(22.0, 0.35)
# Earth sticks to a wall (Walling).
const LAYS := Vector2(18.0, 0.22)
# From how far one feels a plant fall, in tiles.
const FELT_FROM := 9.0

# Set by the view.
var driver: WorldDriver
# How strong all of it is, from 0 to 1, from the "presentation" section of tuning.json. At 0 it is off.
var strength := 1.0
# The last one, for how long and how strongly, and how many there have been: so that a check can ask.
var last := Vector2.ZERO
var count := 0


func feel(event: SimEvent) -> void:
	var ant := driver.possessed_ant()
	if strength <= 0.0 or ant == null or driver.input.is_away or driver.speed != 1:
		return
	var is_its_own := event.subject_id == ant.id
	match event.type:
		SimEvent.Type.LEAF_SLICED when is_its_own:
			_buzz(SLICES)
		SimEvent.Type.STEM_GNAWED when is_its_own:
			_buzz(GNAWS)
		SimEvent.Type.LEAF_CUT when is_its_own:
			_buzz(COMES_OFF)
		SimEvent.Type.ANT_HELD when is_its_own:
			_buzz(IS_HELD)
		SimEvent.Type.ANT_TUGGED when is_its_own:
			_buzz(TUGS)
		SimEvent.Type.EARTH_LAID when is_its_own:
			_buzz(LAYS)
		SimEvent.Type.STEM_BROKE, SimEvent.Type.STEM_LIES:
			if ant.scene_id == event.scene_id and ant.position.distance_to(event.position) <= FELT_FROM:
				_buzz(BREAKS if event.type == SimEvent.Type.STEM_BROKE else HITS_GROUND)


func _buzz(how: Vector2) -> void:
	last = how
	count += 1
	Input.vibrate_handheld(roundi(how.x), clampf(how.y * strength, 0.01, 1.0))
