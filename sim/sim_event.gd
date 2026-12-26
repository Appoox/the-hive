# sim/sim_event.gd
# Events are plain data. The simulation appends; presentation drains and clears.
# This is the ONLY channel from sim to game. Nothing else crosses the boundary.
#
# Copied from DESIGN.md §2.1.
class_name SimEvent
extends RefCounted

enum Type {
	ANT_BORN,
	ANT_DIED,
	LARVA_MATURED,
	LARVA_DIED,
	FOOD_DEPOSITED,
	TILE_DUG,
	TILE_COLLAPSED,
	SPOIL_TAKEN,
	SPOIL_DROPPED,
	WORM_SPAWNED,
	WORM_DIED,
	POSSESSED_ANT_DIED,
	LARVA_LAID,
	WORM_LEFT,
	QUEEN_DIED,
	QUEEN_FED,
	DIRT_PUT_DOWN,
	WORM_DUG,
	POSSESSED_ANT_CALLED,
	LARVA_FED,
	POSSESSED_ANT_CHANGED,
	LARVA_STOLEN,
	THIEF_DIED,
	GALLERY_CLOSED,
	QUEEN_FLEW,
	FOOD_TAKEN,
	CRUMB_DROPPED,
	NEST_FOUNDED,
	MEAT_CUT,
	MEAT_STORED,
	MEAT_TAKEN,
	CRUMB_SPOILED,  # What it was of is in subject_id (Crumb.Kind).
	INSECT_HOME,
	RAIN_BEGAN,
	RAIN_ENDED,
	LARVA_DROWNED,
	EARTH_WASHED,
	LARVA_FROZE,
	ANT_GOT_STIFF,
	ANT_WOKE_UP,
	SNOW_DUG,
	WORM_BROKE_GROUND,
	SEED_FELL,  # It lies there now. From how high up is in subject_id, in hundredths of a tile.
}

var type: Type
var scene_id: int      # which scene this happened in — NEST or SURFACE
var position: Vector2  # tile-space position, for presentation to place effects
var subject_id: int    # ant / larva / worm id, where applicable


# Not in DESIGN.md §2.1: a constructor, so the sim makes an event in one line.
# scene_id takes a SceneSim.SceneId. subject_id is -1 where no ant, larva or
# worm applies.
func _init(event_type: Type, event_scene_id: int, event_position: Vector2, event_subject_id: int = -1) -> void:
	type = event_type
	scene_id = event_scene_id
	position = event_position
	subject_id = event_subject_id
