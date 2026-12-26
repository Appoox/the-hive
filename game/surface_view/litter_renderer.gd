# game/surface_view/litter_renderer.gd
# Draws the small sticks that lie about on the surface (Litter, DESIGN.md §10.7). The leaves are part of the ground
# (ground.gdshader).
class_name LitterRenderer
extends Node2D

# How thick a stick is, in tiles, how far it is crooked, as a share of its length, and how far its shadow falls.
const THICKNESS := 0.085
const CROOKED := 0.07
const SHADOW_OFFSET := Vector2(0.035, 0.05)

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
var colour := Color.WHITE
var shadow_colour := Color.BLACK

var _shows := -1


func _process(_delta: float) -> void:
	if scene_sim.litter != null and scene_sim.litter.stick_changes != _shows:
		_shows = scene_sim.litter.stick_changes
		queue_redraw()


func _draw() -> void:
	if scene_sim.litter == null:
		return
	for is_shadow: bool in [true, false]:
		for stick in scene_sim.litter.lying:
			draw_set_transform((stick.place + (SHADOW_OFFSET if is_shadow else Vector2.ZERO)) * tile_render_size, stick.bearing)
			LitterRenderer.draw_stick(self, stick.length * tile_render_size, THICKNESS * tile_render_size, shadow_colour if is_shadow else colour, hash(stick.length), is_shadow)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# A plain one, slanting, as a sign.
static func draw_sign(canvas: CanvasItem, middle: Vector2, length: float, tint: Color) -> void:
	canvas.draw_set_transform(middle, -0.5)
	draw_stick(canvas, length, length * 0.11, tint, 0)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# One stick around the origin, along x. `number` says which way it is crooked.
static func draw_stick(canvas: CanvasItem, length: float, thickness: float, tint: Color, number: int, is_shadow := false) -> void:
	var side := 1.0 if number % 2 == 0 else -1.0
	var points := PackedVector2Array([Vector2(-0.5, 0.0), Vector2(-0.12, CROOKED * side), Vector2(0.2, -CROOKED * 0.4 * side), Vector2(0.5, CROOKED * 0.5 * side)])
	for i in range(points.size()):
		points[i] *= length
	# A stub of a side branch.
	var stub := points[2] + Vector2(length * 0.12, -length * 0.11 * side)
	if is_shadow:
		canvas.draw_polyline(points, tint, thickness * 1.2, true)
		canvas.draw_line(points[2], stub, tint, thickness * 0.8, true)
		return
	canvas.draw_line(points[2], stub, tint.darkened(0.3), thickness * 0.7, true)
	canvas.draw_polyline(points, tint.darkened(0.45), thickness * 1.25, true)
	canvas.draw_polyline(points, tint, thickness * 0.85, true)
	for i in range(points.size()):
		points[i] += Vector2(0.0, -thickness * 0.2)
	canvas.draw_polyline(points, tint.lightened(0.28), thickness * 0.22, true)
