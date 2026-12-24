# game/surface_view/ground_renderer.gd
# Draws the surface's ground, seen from above, and the entrance in it (DESIGN.md
# §10.1, §11.3), using game/surface_view/ground.gdshader.
class_name GroundRenderer
extends Node2D

const GROUND_SHADER := preload("res://game/surface_view/ground.gdshader")

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it larger
# than the map, so that there is ground beyond the map's edges too.
var cover_rect := Rect2()

var _material := ShaderMaterial.new()


func _init() -> void:
	_material.shader = GROUND_SHADER
	material = _material


func _ready() -> void:
	_material.set_shader_parameter("entrance_px", scene_sim.entrance * tile_render_size)
	_material.set_shader_parameter("entrance_radius_px", scene_sim.entrance_radius * tile_render_size)


# The map's size in pixels, so the owning view can place it.
func pixel_size() -> Vector2:
	return scene_sim.size * tile_render_size


# Colours and look values for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# One quad over the whole cover rect; the shader does the drawing.
func _draw() -> void:
	draw_rect(cover_rect, Color.WHITE)
