# game/nest_view/tipping.gd
# How the view tips over from the nest, which is seen from the side, to the surface, which is seen from
# above, and back (DESIGN.md §10.2).
#
# The nest is a slice through the ground along a line on the surface, from left to right through the
# entrances. So the two are parts of one space: x to the right, y toward whoever looks on, which is south on
# the surface, and z up. Whoever looks on begins in front of the slice and rises until they are right above it.
# All of that is seen without perspective: something on the surface that is y tiles south of the line and z
# high is seen y * sin(angle) - z * cos(angle) below it, and that is all there is to it.
#
# What hides behind the slice, the ground to the north, comes up from the line at once, as far as a horizon
# that rises. What is in front of it, the ground to the south, is cut away at first. In the second half the cut
# moves south and takes the slice with it, down and out of the picture.
class_name Tipping
extends RefCounted

# Seen from the side a flat thing is this high at least, as a share, so that nothing is divided by 0.
const LEAST := 0.002
# When the horizon has reached the top of the picture, and when the cut sets off, as shares of the way. On the
# way in the ant goes down the shaft meanwhile, so there the cut comes earlier, and with it the tunnels: otherwise
# the ant would seem to walk over the soil in front of the hole.
const HORIZON_IS_UP := 0.62
const CUT_SETS_OFF := 0.42
const CUT_SETS_OFF_INWARD := 0.7
# In how many seconds one of these goes over into the other, when the ant turns round halfway.
const TURNS_ROUND_IN := 0.25
# Nothing on the surface is higher than this, in tiles.
const HIGHEST := 2.6
# How fast the player's ant gets from how it was seen last in one scene to how it is seen in the other, in
# seconds.
const COMES_OVER_IN := 0.28

# Where the line is on the surface's map: how far down, and how much further right a place is there than in
# the nest. In tiles.
var line_y := 0.0
var offset_x := 0.0
# How far it has tipped: 0 is seen from the side, and 1 from above.
var share := 0.0
# Whether the camera goes by the surface now, or by the nest.
var is_surface_shown := false
# How far the picture reaches above the line and below it, in tiles.
var reach_up := 3.0
var reach_down := 3.0
# How far it goes by the pace of the way in, from 0 to 1.
var inward := 0.0

# How the player's ant was turned and where it was when it changed scenes, in space, and how long ago that
# was.
var _was_turned := Basis.IDENTITY
var _was_at := Vector3.ZERO
var _came_over_for := INF
# The same as it was drawn last.
var _turned := Basis.IDENTITY
var _at := Vector3.ZERO
var _is_known := false


# How far it is to tip, while this scene is the one to be seen, and whether the view stays like that then. Leaning stops halfway.
func goal(shown: SceneSim.SceneId) -> float:
	return 1.0 if shown == SceneSim.SceneId.SURFACE else 0.0


func stays() -> bool:
	return false


# From 0, straight from the side, to a quarter turn, straight from above.
func angle() -> float:
	return smoothstep(0.0, 1.0, share) * PI / 2.0


# How high something flat in this scene is seen, as a share.
func squash(scene_id: SceneSim.SceneId) -> float:
	return maxf(sin(angle()) if scene_id == SceneSim.SceneId.SURFACE else cos(angle()), LEAST)


# How far above the line the horizon is, and how far below it the slice begins, in tiles of the picture.
func horizon() -> float:
	return reach_up * smoothstep(0.0, HORIZON_IS_UP, share) + LEAST


func cut() -> float:
	return reach_down * smoothstep(lerpf(CUT_SETS_OFF, CUT_SETS_OFF_INWARD, inward), 1.0, share)


# How much one still sees of what is in the nest, from 1 to 0. The slice through it closes before the cut
# moves on: further south there is only soil.
func nest_shows() -> float:
	var sets_off := lerpf(CUT_SETS_OFF, CUT_SETS_OFF_INWARD, inward)
	return 1.0 - smoothstep(sets_off - 0.08, sets_off + 0.2, share)


# Where the line is seen, in tiles of whichever scene the camera goes by, for x = 0 on the surface.
func line_at() -> Vector2:
	return Vector2(0.0, line_y) if is_surface_shown else Vector2(-offset_x, 0.0)


# How this scene lies in the picture, for its layer: `tile` is how many pixels a tile has.
func layout(scene_id: SceneSim.SceneId, tile: float) -> Transform2D:
	var flat := squash(scene_id)
	var from := line_at() + (Vector2(0.0, -line_y * flat) if scene_id == SceneSim.SceneId.SURFACE else Vector2(offset_x, cut()))
	return Transform2D(Vector2(1.0, 0.0), Vector2(0.0, flat), from * tile)


# What there is to see of the surface: from the horizon down to the cut, in its own pixels. Something that is
# `high` tiles high stands up over the horizon.
func surface_shows(tile: float, high := 0.0) -> Rect2:
	var up := horizon() + high * cos(angle())
	var flat := squash(SceneSim.SceneId.SURFACE)
	return Rect2(-1e5, (line_y - up / flat) * tile, 3e5, (up + cut()) / flat * tile)


# What the shaders of the surface need to know to draw what lies high as high as it is, by the names of their
# uniforms: how far up something is seen, in the surface's own squashed space, for every tile that it is high,
# and between which lines there is ground.
func relief(tile: float) -> Dictionary:
	var shows := surface_shows(tile)
	return {"slant": cos(angle()) / squash(SceneSim.SceneId.SURFACE), "between": Vector2(shows.position.y, shows.end.y)}


# Where a place in space is seen, in tiles of whichever scene the camera goes by.
func seen(place: Vector3) -> Vector2:
	return line_at() + Vector2(place.x, (place.y - line_y) * sin(angle()) - place.z * cos(angle()))


# The same for a way in space rather than a place.
func seen_way(way: Vector3) -> Vector2:
	return Vector2(way.x, way.y * sin(angle()) - way.z * cos(angle()))


# Where in space a place in this scene is, that is so high above the ground there.
func in_space(scene_id: SceneSim.SceneId, place: Vector2, height := 0.0) -> Vector3:
	if scene_id == SceneSim.SceneId.SURFACE:
		return Vector3(place.x, place.y, height)
	return Vector3(place.x + offset_x, line_y, -place.y)


# How an ant is turned in space: which way is ahead, up, and to its LEFT. (Told like that it is a rotation, and
# told with its right side it would be a mirror image, which cannot be turned from one into the other.) In the nest
# it stands on the outline with its feet to the ground, and `yaw` is how far it has turned round there.
static func turned_in(pose: AntPose, yaw: float, footing: Footing) -> Basis:
	if pose.is_up:
		return Basis(pose.ahead, pose.up, pose.ahead.cross(pose.up)).orthonormalized()
	if pose.scene_id == SceneSim.SceneId.SURFACE:
		var ahead := Vector3(cos(pose.bearing), sin(pose.bearing), 0.0)
		var left := Vector3(sin(pose.bearing), -cos(pose.bearing), 0.0)
		var up := Vector3(0.0, 0.0, 1.0)
		if footing != null:
			# Its front goes up by the pitch, and its right side by the roll.
			ahead = ahead * cos(footing.pitch) + up * sin(footing.pitch)
			left = left * cos(footing.roll) - up * sin(footing.roll)
		return Basis(ahead, left.cross(ahead) * signf(left.cross(ahead).z), left).orthonormalized()
	var out := Vector3(pose.normal.x, 0.0, -pose.normal.y)
	var along := Vector3(-pose.normal.y, 0.0, -pose.normal.x)
	var near := Vector3(0.0, 1.0, 0.0)
	# As AntShape sees it: it turns round toward whoever looks on, and then rolls over.
	var roll := acos(clampf(pose.height, -1.0, 1.0))
	var right := near * cos(yaw) - along * sin(yaw)
	return Basis(along * cos(yaw) + near * sin(yaw), out * cos(roll) + right * sin(roll), out * sin(roll) - right * cos(roll))


# How an ant that is turned like this lies to whoever looks on. `length` is that of its body, in pixels, and
# `larger` how much closer it is because it stands on something high (Footing), as seen from above.
func lies(turned: Basis, length: float, larger := 1.0) -> AntShape.Seen:
	var lying := AntShape.Seen.new()
	lying.from_side = cos(angle())
	length *= lerpf(1.0, larger, sin(angle()))
	lying.ahead = seen_way(turned.x) * length
	lying.up = seen_way(turned.y) * length
	lying.aside = seen_way(-turned.z) * length
	lying.nearer = Vector3(turned.x.y, turned.y.y, -turned.z.y)
	# From the side, whatever is nearer is seen further along the ground that it stands on.
	var level := Vector2(turned.y.z, turned.y.x)
	lying.askew = (Vector2(level.x, level.y) if level.length() > 0.1 else Vector2.RIGHT).normalized() * length
	return lying


# The player's ant as it is to be drawn: it does not jump from how it was seen in the one scene to how it is
# seen in the other. Returns how it is turned, with where it is as the origin.
func come_over(turned: Basis, at: Vector3) -> Transform3D:
	if _came_over_for < COMES_OVER_IN:
		var gone := smoothstep(0.0, 1.0, _came_over_for / COMES_OVER_IN)
		turned = Basis(_was_turned.get_rotation_quaternion().slerp(turned.get_rotation_quaternion(), gone))
		at = _was_at.lerp(at, gone)
	_turned = turned
	_at = at
	_is_known = true
	return Transform3D(turned, at)


# Its scene has just changed.
func change_scene() -> void:
	if not _is_known:
		return
	_was_turned = _turned
	_was_at = _at
	_came_over_for = 0.0


func go_on(delta: float) -> void:
	_came_over_for += delta
	inward = move_toward(inward, 0.0 if is_surface_shown else 1.0, delta / TURNS_ROUND_IN)
