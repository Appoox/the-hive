# game/surface_view/mist_renderer.gd
# Mist over the edge of the land where the other one begins (Kin), as long as a young queen who can go there is in the air (DESIGN.md §8.7). So one sees from
# above where to fly to. The view goes into it before she comes out over the other land (NestView).
class_name MistRenderer
extends Node2D

# How far it reaches in over the land, and beyond the edge, in tiles, and how thick it is there, as an opacity.
const REACHES := 7.0
const BEYOND := 30.0
const THICK := 0.94
# Its puffs: how many of them for every tile of the edge, how large they are, in tiles, and how fast they drift, in tiles a second.
const PUFFS := 0.55
const PUFF_SIZE := Vector2(1.6, 3.4)
const DRIFTS := 0.35

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var tile_render_size := 0.0
var colour := Color.WHITE
# How much of it there is now, from 0 to 1.
var share := 0.0:
	set(new_share):
		if new_share != share:
			share = new_share
			visible = share > 0.0
			queue_redraw()

var _seconds := 0.0
var _puff: GradientTexture2D


func _ready() -> void:
	visible = false
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gradient.add_point(0.45, Color(1.0, 1.0, 1.0, 0.72))
	_puff = GradientTexture2D.new()
	_puff.gradient = gradient
	_puff.fill = GradientTexture2D.FILL_RADIAL
	_puff.fill_from = Vector2(0.5, 0.5)
	_puff.fill_to = Vector2(1.0, 0.5)


func _process(delta: float) -> void:
	if visible and driver.speed > 0:
		_seconds += delta
		queue_redraw()


# How deep a place is in it, from 0 to 1: at the edge it is all there is to see.
func depth_at(place: Vector2) -> float:
	var size := driver.world.surface.size
	var gap := size.x - place.x if driver.world.kin_side > 0 else place.x
	return smoothstep(REACHES * 0.75, 1.0, gap)


func _draw() -> void:
	var size := driver.world.surface.size
	var side := driver.world.kin_side
	var edge := size.x if side > 0 else 0.0
	var clear := Color(colour, 0.0)
	var thick := Color(colour, THICK * share)
	var band := PackedVector2Array([Vector2(edge - side * REACHES, -BEYOND), Vector2(edge - side * REACHES * 0.35, -BEYOND), Vector2(edge, -BEYOND), Vector2(edge + side * BEYOND, -BEYOND),
		Vector2(edge + side * BEYOND, size.y + BEYOND), Vector2(edge, size.y + BEYOND), Vector2(edge - side * REACHES * 0.35, size.y + BEYOND), Vector2(edge - side * REACHES, size.y + BEYOND)])
	for i in range(band.size()):
		band[i] *= tile_render_size
	var half := Color(colour, THICK * share * 0.55)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array([0, 1, 7, 1, 6, 7, 1, 2, 6, 2, 5, 6, 2, 3, 5, 3, 4, 5]), band,
		PackedColorArray([clear, half, thick, thick, thick, thick, half, clear]))
	for i in range(ceili(size.y * PUFFS)):
		# Always the same ones, that drift along the edge (CLAUDE.md hard rule 3 keeps chance to the sim).
		var one := hash(i * 7919)
		var large := lerpf(PUFF_SIZE.x, PUFF_SIZE.y, (one % 97) / 96.0)
		var y := fposmod(i / PUFFS + _seconds * DRIFTS * (0.6 + (one % 13) / 13.0), size.y + 8.0) - 4.0
		var at := Vector2(edge - side * ((one >> 8) % 100) / 100.0 * REACHES * 0.75, y)
		draw_texture_rect(_puff, Rect2((at - Vector2(large, large * 0.7)) * tile_render_size, Vector2(large, large * 0.7) * 2.0 * tile_render_size), false, Color(colour, 0.5 * share))
