# game/camera_controller.gd
# The view of one scene (DESIGN.md §2.5, §11.1): follows the player's ant at a fixed
# zoom. The ant stays in the middle, the view easing after it, and the view
# never turns: up on the screen is always up in the nest, so a drag means the
# same thing whichever surface the ant is on. Or it stays where it is, to show the
# whole scene.
#
# At the map's edges the view stops, so it never shows ground that is not there. In
# the nest it does not stop at the top, where there is sky.
class_name CameraController
extends Camera2D

# When the ant is up on a plant (Leaning): how high the middle of the picture would be then, in tiles, and how far from the ant the view goes
# toward that, as a share.
const HALF_WAY_UP := 1.5
const TO_PLANT := 0.45

# Set by the owning view before this enters the tree.
var driver: WorldDriver
# Whether it follows the player's ant.
var is_following := true
# Pixels per tile at 1x zoom, and seconds for the view to close about two
# thirds of its distance to the ant (0 locks it to the ant), both from the
# "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var smoothing: float = 0.0
# The map's size in pixels at 1x zoom. Its top left is at the origin.
var map_size := Vector2.ZERO
# Whether there is sky above the map, as there is in the nest.
var has_sky := true
# Whether it may show what is beyond the map's edges, for a picture of the nest with room for
# something else beside it (NestView._show_portrait).
var is_free := false
# While the view tips over from one scene to the other: how, or null.
var tipping: Tipping


func _ready() -> void:
	make_current()


# Puts the view where it belongs at once. For the start, and for a view of another
# scene: gliding there from somewhere else would make no sense.
func jump() -> void:
	position = _target()


# Eased by elapsed time rather than by a share of the distance each frame, so
# the view moves the same at any frame rate.
func _process(delta: float) -> void:
	var share := 1.0 - exp(-delta / smoothing) if smoothing > 0.0 else 1.0
	# Between two places on the map the easing stays on the map. It is held to
	# it again only for a view that has just grown, as when a window is resized. While it tips over
	# it comes from the other scene's map, and may still be beyond the edge of this one.
	var eased := position.lerp(_target(), share)
	position = eased if tipping != null else _held_to_map(eased)


# How much of the scene fits on screen, in pixels at 1x zoom.
func view_size() -> Vector2:
	return get_viewport_rect().size / zoom


# Where the middle of the view belongs: on the ant as it is drawn this frame, as
# nearly as the map's edges allow. If there is none, or none to follow, the view
# stays put.
func _target() -> Vector2:
	var ant := driver.possessed_ant() if is_following else null
	if ant == null:
		return _held_to_map(position)
	var pose := driver.drawn_pose(ant)
	if tipping is Leaning:
		# Not right at the ant, but some of the way toward the middle of the plant, so that one sees more of that.
		var leaning := tipping as Leaning
		var at := leaning.seen(leaning.in_space(pose.scene_id, pose.position, pose.high))
		var middle := leaning.seen(Vector3(leaning.foot.x, leaning.foot.y, HALF_WAY_UP))
		# While it cuts a leaf the leaf is what one wants to see.
		return _held_to_map(at.lerp(middle, TO_PLANT * leaning.leaned() * (1.0 - leaning.nearness_to_leaf())) * tile_render_size)
	if tipping != null:
		return _held_to_map(tipping.seen(tipping.in_space(pose.scene_id, pose.position)) * tile_render_size)
	return _held_to_map(pose.position * tile_render_size)


# The nearest place to `middle` that keeps the view half a screen in from the
# map's edges, but for the top if that is sky. If the whole map fits in the view, it
# is centred in it, or, under a sky, stands on the bottom edge, with whatever height
# is left over showing as sky.
func _held_to_map(middle: Vector2) -> Vector2:
	if is_free:
		return middle
	var half_view := view_size() * 0.5
	var lowest := map_size.y - half_view.y
	var held := middle
	if half_view.x * 2.0 >= map_size.x:
		held.x = map_size.x * 0.5
	else:
		held.x = clampf(middle.x, half_view.x, map_size.x - half_view.x)
	if half_view.y * 2.0 >= map_size.y:
		held.y = lowest if has_sky else map_size.y * 0.5
	else:
		held.y = minf(middle.y, lowest) if has_sky else clampf(middle.y, half_view.y, lowest)
	return held
