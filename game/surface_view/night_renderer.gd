# game/surface_view/night_renderer.gd
# The dark over the surface at night (DESIGN.md §10.4). Around the player's ant one still sees a
# little, and further away nothing but what can be smelled: the scents are drawn over the dark.
class_name NightRenderer
extends Node2D

const NIGHT_SHADER := preload("res://game/surface_view/night.gdshader")
# From how far to how far away from the ant it gets dark, in tiles.
const RADII := Vector2(1.6, 5.2)
# Whoever looks on without an ant of their own sees through the dark as well as this, as a share of
# its opacity.
const LOOKING_ON := 0.45
# In which order things are drawn: the dark over everything, and what is smelled over the dark.
const OVER_ALL := 1
const OVER_THE_DARK := 2
# From this darkness on scents are drawn over everything else.
const DARK_FROM := 0.25

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var tile_render_size: float = 0.0
var colour := Color.BLACK
# How dark it gets, from the "presentation" section of tuning.json.
var opacity := 0.0
# Whatever is smelled rather than seen.
var scents: Array[CanvasItem] = []
# Whether the player only looks on.
var is_watching := false
# How the view leans over now, or null. Set by the view.
var leaning: Leaning

var _dark := ShaderMaterial.new()


func _ready() -> void:
	_dark.shader = NIGHT_SHADER
	_dark.set_shader_parameter("night_colour", colour)
	material = _dark
	z_index = OVER_ALL


func _process(_delta: float) -> void:
	var darkness := driver.world.daytime.darkness()
	visible = darkness > 0.0
	for scent in scents:
		scent.z_index = OVER_THE_DARK if darkness > DARK_FROM else 0
	if not visible:
		return
	var ant := driver.possessed_ant()
	var is_there := ant != null and ant.scene_id == SceneSim.SceneId.SURFACE and not is_watching
	_dark.set_shader_parameter("opacity", opacity * darkness * (LOOKING_ON if is_watching else 1.0))
	_dark.set_shader_parameter("radii", RADII if is_there else Vector2(-1.0, -1.0))
	if is_there:
		var pose := driver.drawn_pose(ant)
		var seen_from := pose.position
		if leaning != null:
			# As high up as it is, that is further north on the ground.
			seen_from.y -= pose.high * cos(leaning.angle()) / leaning.squash(SceneSim.SceneId.SURFACE)
		_dark.set_shader_parameter("seen_from", seen_from)
		_dark.set_shader_parameter("flatness", leaning.squash(SceneSim.SceneId.SURFACE) if leaning != null else 1.0)
	queue_redraw()


# All of the screen, and a little more.
func _draw() -> void:
	var view := (get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()).grow(tile_render_size)
	var corners := PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)])
	var places := PackedVector2Array()
	for corner in corners:
		places.append(corner / tile_render_size)
	draw_polygon(corners, PackedColorArray([Color.WHITE]), places)
