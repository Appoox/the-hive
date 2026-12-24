# game/surface_view/ground_renderer.gd
# Draws the surface's ground, seen from above, and the entrances in it (DESIGN.md
# §10.1, §10.3, §11.3), using game/surface_view/ground.gdshader.
class_name GroundRenderer
extends Node2D

const GROUND_SHADER := preload("res://game/surface_view/ground.gdshader")
# The shader has room for this many entrances. Any more would still be there, unseen.
const MOST_ENTRANCES := 16

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it larger
# than the map, so that there is ground beyond the map's edges too.
var cover_rect := Rect2()

var _material := ShaderMaterial.new()
# The entrances as they are drawn now, as the shader takes them.
var _drawn: Array[Vector4] = []


func _init() -> void:
	_material.shader = GROUND_SHADER
	material = _material


# An entrance may have been opened, or dug wider.
func _process(_delta: float) -> void:
	var now: Array[Vector4] = []
	for entrance: Entrance in scene_sim.entrances.slice(0, MOST_ENTRANCES):
		var heap_reach := entrance.radius * (4.5 if entrance.id == 0 else 1.8)
		now.append(Vector4(entrance.place.x, entrance.place.y, entrance.radius, heap_reach) * tile_render_size)
	if now == _drawn:
		return
	_drawn = now
	_material.set_shader_parameter("entrance_count", _drawn.size())
	# The shader's list always has the same length.
	var filled := _drawn.duplicate()
	filled.resize(MOST_ENTRANCES)
	_material.set_shader_parameter("entrances", filled)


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
