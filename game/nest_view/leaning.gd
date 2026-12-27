# game/nest_view/leaning.gd
# How the view leans over when the player's ant climbs a plant (Climbing, DESIGN.md §10.10), and rises again when it is down. It is the same
# as when the view tips over between nest and surface (Tipping), but it stops halfway: one looks at the plant from the side and a little from
# above, with the ground around it and the horizon behind.
#
# `share` goes from 1, straight from above, to 0. What it turns about is the line from left to right through the foot of the plant.
class_name Leaning
extends Tipping

# How far above the foot of the plant the horizon is, in tiles of the picture, and when it has come down there, as a share of the way.
const HORIZON := 1.75
const HORIZON_COMES := 0.45
# How fast the line gets to another plant, if the ant climbs that before the view has risen, in tiles a second.
const GOES_OVER := 14.0

# While the ant cuts a leaf (Cutting) one looks down on that more steeply, as far as this share, and for so long after it is through, in seconds.
# The view comes closer then too, so many times as close, in so many seconds.
const ONTO_LEAF := 0.42
const LOOKS_ON_FOR := 0.9
const CLOSER := 2.3
const COMES_IN := 0.5
# At a herd of aphids (Aphids) it comes closer too, by this share of that.
const TO_HERD := 0.5

# Whether the ant is up on a plant, and where the foot of that is, in tiles. And whether it is cutting a leaf, and how long ago it has.
var is_up := true
var foot := Vector2.ZERO
var is_slicing := false
var since_slice := INF
var is_at_herd := false
# How far the view has come closer, from 0 to 1.
var _near := 0.0


func goal(_shown: SceneSim.SceneId) -> float:
	if not is_up:
		return 1.0
	return ONTO_LEAF if since_slice < LOOKS_ON_FOR else 0.0


func stays() -> bool:
	return is_up


func angle() -> float:
	return lerpf(Climbing.LOOKS_DOWN, PI / 2.0, smoothstep(0.0, 1.0, share))


# One sees nothing of the nest.
func squash(scene_id: SceneSim.SceneId) -> float:
	return sin(angle()) if scene_id == SceneSim.SceneId.SURFACE else LEAST


func horizon() -> float:
	return lerpf(HORIZON, maxf(reach_up, HORIZON), smoothstep(0.0, HORIZON_COMES, share))


# In front of the plant there is ground as far as one sees.
func cut() -> float:
	return reach_down


func nest_shows() -> float:
	return 0.0


# How far the view has come closer to the leaf that the ant is cutting, from 0 to 1, or to the aphids that it is at.
func nearness_to_leaf() -> float:
	return smoothstep(0.0, 1.0, _near)


# How far it has leaned over, from 0 to 1.
func leaned() -> float:
	return 1.0 - smoothstep(0.0, 1.0, share)


# How much nearer to whoever looks on something is that is so far away in this direction, in tiles, when the view has leaned over.
static func nearness(way: Vector3) -> float:
	return Climbing.nearer(way)


# What plants and trees need to know besides (relief), because one sees them beyond the horizon too: where that is in the picture, in pixels,
# and what colour the air is there. Its alpha is how far the view has leaned over.
func distance(tile: float, sky: Color) -> Dictionary:
	return {"horizon": (line_at().y - horizon()) * tile, "haze": Color(sky, leaned())}


func go_on(delta: float) -> void:
	super(delta)
	since_slice = 0.0 if is_slicing else since_slice + delta
	var goes := (1.0 if since_slice < LOOKS_ON_FOR else (TO_HERD if is_at_herd else 0.0)) if is_up else 0.0
	_near = move_toward(_near, goes, delta / COMES_IN)
	line_y = move_toward(line_y, foot.y, GOES_OVER * delta)
