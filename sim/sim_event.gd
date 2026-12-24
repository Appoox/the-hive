# sim/sim_event.gd
# Events are plain data. The simulation appends; presentation drains and clears.
# This is the ONLY channel from sim to game. Nothing else crosses the boundary.
#
# Copied from DESIGN.md §2.1. The whole enum is here although v0.1 sends only
# TILE_DUG: it is the agreed list, and unused names cost nothing.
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
