# game/surface_view/food_smell_renderer.gd
# Draws the smell of the food on the surface (DESIGN.md §5.5, §6.3), using
# food_smell.gdshader: from every source as far out as ants can smell it. So the player
# can go by it too.
class_name FoodSmellRenderer
extends Node2D

const SMELL_SHADER := preload("res://game/surface_view/food_smell.gdshader")
# A square round each source, from -1 to 1. The shader wants to know where in it a
# pixel is.
const SQUARE: PackedVector2Array = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# How visible the smell is where it is strongest, from the "presentation" section too.
var opacity := 0.0:
	set(new_opacity):
		opacity = new_opacity
		_material.set_shader_parameter("opacity", opacity)

var _material := ShaderMaterial.new()
# What is drawn now: where there is food, and how far it can be smelled, in tiles.
var _drawn: Array[Vector2] = []
var _drawn_reach := 0.0


func _init() -> void:
	_material.shader = SMELL_SHADER
	material = _material


# Colours for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# Drawn again only when a source has come or gone. The shader does the moving.
func _process(_delta: float) -> void:
	var now: Array[Vector2] = []
	for source in scene_sim.sources:
		if source.crumbs > 0:
			now.append(source.position)
	if now != _drawn or scene_sim.food_smell_reach != _drawn_reach:
		_drawn = now
		_drawn_reach = scene_sim.food_smell_reach
		queue_redraw()


func _draw() -> void:
	_material.set_shader_parameter("reach_px", _drawn_reach * tile_render_size)
	for source in _drawn:
		var corners := PackedVector2Array()
		for corner in SQUARE:
			corners.append((source + corner * _drawn_reach) * tile_render_size)
		draw_polygon(corners, [Color.WHITE], SQUARE)
