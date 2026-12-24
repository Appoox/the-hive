# game/camera_controller.gd
# The view of one scene (DESIGN.md §2.5, §11.1): follows one ant at a fixed
# zoom. The ant stays in the middle, the view easing after it, and the view
# never turns: up on the screen is always up in the nest, so a drag means the
# same thing whichever surface the ant is on.
#
# At the map's sides and bottom the view stops, so it never shows ground that
# is not there. It does not stop at the top, where there is sky.
class_name CameraController
extends Camera2D

# Set by the owning view before this enters the tree.
var driver: WorldDriver
# The ant to follow, or -1 for none.
var ant_id := -1
# Pixels per tile at 1x zoom, and seconds for the view to close about two
# thirds of its distance to the ant (0 locks it to the ant), both from the
# "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var smoothing: float = 0.0
# The map's size in pixels at 1x zoom. Its top left is at the origin.
var map_size := Vector2.ZERO


# Starts on the ant rather than gliding to it from the map's corner.
func _ready() -> void:
	position = _target()
	make_current()


# Eased by elapsed time rather than by a share of the distance each frame, so
# the view moves the same at any frame rate.
func _process(delta: float) -> void:
	var share := 1.0 - exp(-delta / smoothing) if smoothing > 0.0 else 1.0
	# Between two places on the map the easing stays on the map. It is held to
	# it again only for a view that has just grown, as when a window is resized.
	position = _held_to_map(position.lerp(_target(), share))


# How much of the scene fits on screen, in pixels at 1x zoom.
func view_size() -> Vector2:
	return get_viewport_rect().size / zoom


# Where the middle of the view belongs: on the ant as it is drawn this frame, as
# nearly as the map's edges allow. If the ant has gone, or there is none to
# follow, the view stays put.
func _target() -> Vector2:
	var ant := driver.world.find_ant(ant_id)
	if ant == null:
		return _held_to_map(position)
	return _held_to_map(driver.drawn_pose(ant).position * tile_render_size)


# The nearest place to `middle` that keeps the view half a screen in from the
# map's sides and bottom. If the whole map fits in the view, it is centred
# across it and stands on the bottom edge, with whatever height is left over
# showing as sky.
func _held_to_map(middle: Vector2) -> Vector2:
	var half_view := view_size() * 0.5
	var lowest := map_size.y - half_view.y
	var held := middle
	if half_view.x * 2.0 >= map_size.x:
		held.x = map_size.x * 0.5
	else:
		held.x = clampf(middle.x, half_view.x, map_size.x - half_view.x)
	held.y = lowest if half_view.y * 2.0 >= map_size.y else minf(middle.y, lowest)
	return held
