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
	LEAF_SLICED,    # An ant has got a little further through a leaf.
	LEAF_CUT,       # It is through.
	STEM_GNAWED,    # An ant has bitten into a stem.
	STEM_BROKE,     # And that has given way, and begins to fall. The id of the plant is in subject_id.
	STEM_LIES,      # It has hit the ground, with its tip here. The same.
	SNIPPET_FELL,   # A piece of a leaf lies there now. From how high up, as for a seed.
	WORM_CRUSHED,   # The stem of a plant has come down on the worm, here.
	APHID_TAPPED,   # An ant drinks the drop of an aphid.
	APHID_SETTLED,  # An ant has set one down on a plant.
	LADYBIRD_FLED,  # An ant has bitten a ladybird, and it flies off.
	HUNTER_THROWN,  # An ant has thrown the larva of one off a plant.
	ROOF_LAID,      # An ant has laid a piece of the roof around an entrance.
	QUEEN_MATED,    # A young queen has mated on the hill, and can fly now.
	QUEEN_TOOK_OFF,
	QUEEN_LANDED,
	BIRD_CAME,      # A bird has seen her. It begins here.
	QUEEN_CAUGHT,   # And it has got her.
	WINGS_SHED,     # She has thrown them off.
	GROUND_BROKEN,  # She has opened the ground for a nest of her own.
	LARVA_ROYAL,    # The player has given a larva enough meat: it becomes a queen.
	ANT_HELD,       # A stranger has taken hold of the player's ant.
	ANT_TUGGED,     # And that has tugged, to get loose.
	EARTH_LAID,     # An ant has pressed loose earth against a wall.
	ANT_CALLED,     # The player has touched an ant, and it comes along.
	LEAF_LAID,      # A piece of a leaf lies in the garden now.
	LEAF_CHEWED,    # The player's ant has chewed a little more of one.
	FUNGUS_TAKEN,   # An ant has taken a piece of the fungus out of a garden.
	FUNGUS_LAID,    # And laid one down there.
	GARDEN_BEGUN,   # There is a garden here from now on.
	MOULD_PULLED,   # The player's ant has loosened some mould.
	MOULD_GONE,     # It is out.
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
