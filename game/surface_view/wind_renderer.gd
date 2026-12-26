# game/surface_view/wind_renderer.gd
# Shows the wind on the surface (DESIGN.md §6.3, §15.4): dust and seeds that drift over the
# ground with it. The smell of food goes the same way (FoodSmellRenderer).
#
# They are only there to be looked at, and lie wherever this makes them up: a square full of
# them, repeated over the whole ground, that the wind pushes along.
class_name WindRenderer
extends Node2D

# How large that square is, in tiles, and how many specks there are in it.
const SQUARE := 16.0
const SPECKS := 26
# How fast they drift, in tiles a second. Some are slower, down to this share.
const SPEED := 3.2
const SLOWEST := 0.55
# How far a speck reaches along its way, in tiles, how thick it is, and how it dances to the
# side.
const LENGTH := 0.34
const THICKNESS := 0.035
const DANCE := 0.28

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
var driver: WorldDriver
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var colour := Color.WHITE
# How visible they are, from the "presentation" section too.
var opacity := 0.0

# How far the wind has pushed the fastest of them so far, in tiles, and since when.
var _blown := Vector2.ZERO
var _seconds := 0.0


func _process(delta: float) -> void:
	if driver.speed == 0:
		return
	_seconds += delta
	_blown += Vector2.from_angle(scene_sim.wind) * SPEED * delta
	queue_redraw()


func _draw() -> void:
	if opacity <= 0.0:
		return
	var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	view = Rect2(view.position / tile_render_size, view.size / tile_render_size)
	if view.size.x > SQUARE * 4.0:
		return  # From so far away they would be too small to see.
	var way := Vector2.from_angle(scene_sim.wind)
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	for i in range(SPECKS):
		var speed := lerpf(SLOWEST, 1.0, _chance(i, 3))
		var own := Vector2(_chance(i, 1), _chance(i, 2)) * SQUARE + _blown * speed
		own += way.orthogonal() * sin(_seconds * (0.8 + _chance(i, 4)) + i) * DANCE
		# The first of its copies that is in view, and all to the right of it and below.
		var first := (view.position - Vector2.ONE - own).snappedf(SQUARE)
		for y in range(3):
			for x in range(4):
				var place := own + first + Vector2(x - 1, y - 1) * SQUARE
				if view.grow(1.0).has_point(place):
					points.append((place - way * LENGTH * speed * 0.5) * tile_render_size)
					points.append((place + way * LENGTH * speed * 0.5) * tile_render_size)
					colours.append(Color(colour, opacity * lerpf(0.35, 1.0, _chance(i, 5))))
	if not points.is_empty():
		draw_multiline_colors(points, colours, THICKNESS * tile_render_size, true)


# Between 0 and 1, by chance as it looks, but always the same: presentation draws nothing at
# random (CLAUDE.md hard rule 3 keeps chance to the sim).
static func _chance(i: int, which: int) -> float:
	return (hash(Vector2i(i, which)) % 10007) / 10007.0
