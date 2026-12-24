# game/surface_view/food_smell_renderer.gd
# Draws the smell of the food on the surface (DESIGN.md §5.5, §6.3), using
# food_smell.gdshader: from every source as far as the wind carries it, just as far as ants
# can smell it. So the player can go by it too.
class_name FoodSmellRenderer
extends Node2D

const SMELL_SHADER := preload("res://game/surface_view/food_smell.gdshader")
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
# What is drawn now: where there is food, and where the wind blows to.
var _drawn: Array[Vector2] = []
var _drawn_wind := INF


func _init() -> void:
	_material.shader = SMELL_SHADER
	material = _material


# Colours for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# Drawn again when a source has come or gone, and while the wind turns. The shader does the
# drifting.
func _process(_delta: float) -> void:
	_material.set_shader_parameter("reach", scene_sim.food_smell_reach)
	_material.set_shader_parameter("near", scene_sim.food_smell_near)
	_material.set_shader_parameter("widening", scene_sim.food_smell_widening)
	var now: Array[Vector2] = []
	for source in scene_sim.sources:
		if source.crumbs > 0:
			now.append(source.position)
	if now != _drawn or scene_sim.wind != _drawn_wind:
		_drawn = now
		_drawn_wind = scene_sim.wind
		queue_redraw()


# Each strip is drawn as the shape that holds it, narrow at the food and wide at the end. The
# shader is told where in it a pixel is, in tiles along the wind and across it.
func _draw() -> void:
	_material.set_shader_parameter("half_width", SurfaceSim.SMELL_HALF_WIDTH)
	var near := scene_sim.food_smell_near
	var end := maxf(SurfaceSim.SMELL_HALF_WIDTH + scene_sim.food_smell_reach * scene_sim.food_smell_widening, near)
	var strip := PackedVector2Array([Vector2(-near, -near), Vector2(maxf(scene_sim.food_smell_reach, near), -end),
		Vector2(maxf(scene_sim.food_smell_reach, near), end), Vector2(-near, near)])
	var along := Vector2.from_angle(_drawn_wind)
	for source in _drawn:
		var corners := PackedVector2Array()
		for corner in strip:
			corners.append((source + along * corner.x + along.orthogonal() * -corner.y) * tile_render_size)
		var own := Color((hash(source) % 997) / 997.0, (hash(source + Vector2.ONE) % 991) / 991.0, 0.0)
		draw_polygon(corners, PackedColorArray([own, own, own, own]), strip)
