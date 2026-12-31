# game/surface_view/food_smell_renderer.gd
# Draws the smell of the food on the surface (DESIGN.md §5.5, §6.3), using
# food_smell.gdshader: from every source as far as the wind carries it, just as far as ants
# can smell it. So the player can go by it too.
class_name FoodSmellRenderer
extends Node2D

const SMELL_SHADER := preload("res://game/surface_view/food_smell.gdshader")
# The smell of an insect that is dragged along follows it in steps of this many tiles.
const SNAPS := 0.5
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
var _drawn: Array[Vector4] = []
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
	_material.set_shader_parameter("reach", _reach())
	_material.set_shader_parameter("near", _near())
	_material.set_shader_parameter("widening", scene_sim.food_smell_widening)
	var now := _origins()
	if now != _drawn or scene_sim.wind != _drawn_wind:
		_drawn = now
		_drawn_wind = scene_sim.wind
		queue_redraw()


# Where the smell comes from now, in tiles, what it is that smells there, 0 for seeds, 0.5 for
# something sweet and 1 for meat, and a number that makes the strands of each strip its own. Leaf-cutters go for nothing but what is sweet, so they smell nothing else.
func _origins() -> Array[Vector4]:
	var origins: Array[Vector4] = []
	for source in scene_sim.sources if not scene_sim.wants_only_sweet else [] as Array[SurfaceSim.FoodSource]:
		if source.crumbs > 0 and not source.is_buried:
			origins.append(Vector4(source.position.x, source.position.y, 0.0, _own(hash(source.position))))
	for drop in scene_sim.drops:
		if drop.crumbs > 0:
			origins.append(Vector4(drop.position.x, drop.position.y, 0.5, _own(hash(drop.position))))
	for herd in scene_sim.herds:
		# Aphids' drops, once there are a few.
		var plant := scene_sim.plants.find(herd.plant_id) if herd.ready >= Aphids.DROPS_TO_FILL and scene_sim.plants != null else null
		if plant != null:
			origins.append(Vector4(plant.place.x, plant.place.y, 0.5, _own(hash(plant.place))))
	for insect in scene_sim.insects if not scene_sim.wants_only_sweet else [] as Array[Insect]:
		if insect.pieces > 0:
			# In steps, because all of it is drawn again whenever one of them has moved.
			var place := insect.position.snappedf(SNAPS)
			origins.append(Vector4(place.x, place.y, 1.0, _own(insect.id)))
	return origins


# How far the wind carries it, and how far it gets all round.


func _reach() -> float:
	return scene_sim.food_smell_reach


func _near() -> float:
	return scene_sim.food_smell_near


# A number from 0 to 1 for each of them.
static func _own(of: int) -> float:
	return fposmod(of * 0.618034, 1.0)


# Each strip is drawn as the shape that holds it, narrow at the food and wide at the end. The
# shader is told where in it a pixel is, in tiles along the wind and across it.
func _draw() -> void:
	_material.set_shader_parameter("half_width", SurfaceSim.SMELL_HALF_WIDTH)
	var near := _near()
	# Both as wide as the strip is there, or as the haze all round it.
	var start := maxf(SurfaceSim.SMELL_HALF_WIDTH, near)
	var end := maxf(SurfaceSim.SMELL_HALF_WIDTH + _reach() * scene_sim.food_smell_widening, near)
	var strip := PackedVector2Array([Vector2(-near, -start), Vector2(maxf(_reach(), near), -end),
		Vector2(maxf(_reach(), near), end), Vector2(-near, start)])
	var along := Vector2.from_angle(_drawn_wind)
	for i in range(_drawn.size()):
		var source := Vector2(_drawn[i].x, _drawn[i].y)
		var corners := PackedVector2Array()
		for corner in strip:
			corners.append((source + along * corner.x + along.orthogonal() * -corner.y) * tile_render_size)
		var own := Color(_drawn[i].w, fposmod(_drawn[i].w * 7.31, 1.0), _drawn[i].z)
		draw_polygon(corners, PackedColorArray([own, own, own, own]), strip)
