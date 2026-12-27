# game/water_renderer.gd
# Draws the water in the nest (DESIGN.md §10.5), with water.gdshader, and how it runs down from the entrances.
class_name WaterRenderer
extends Node2D

const WATER_SHADER := preload("res://game/water.gdshader")
# The picture of it is made anew this often at most, in seconds: it is as large as the nest.
const PICTURE_EVERY := 0.1
# How wide it is where it runs down, in tiles, from this much a second on, in cells, and how fast it goes, in tiles
# a second.
const RUN_WIDTH := 0.24
const FULL_FLOW := 20.0
const RUN_SPEED := 6.0
# Whoever floats on it goes up and down by so much, in tiles, so often, and not everywhere at the same time.
const BOBS := 0.035
const BOBS_FAST := 2.6
const BOBS_ALONG := 1.4

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: NestSim
var tile_render_size: float = 0.0
var ground: Texture2D
var water_colour := Color.WHITE
var light_colour := Color.WHITE

var _look := ShaderMaterial.new()
var _picture: ImageTexture
var _shows := -1
var _until_picture := 0.0
var _seconds := 0.0
var _runs := Node2D.new()


# How far whoever floats at this place along the nest is above its place now, or below it if that is more than 0, in tiles.
static func bobs(x: float, seconds: float) -> float:
	return sin(seconds * BOBS_FAST + x * BOBS_ALONG) * BOBS


func _ready() -> void:
	_look.shader = WATER_SHADER
	_look.set_shader_parameter("water_colour", water_colour)
	_look.set_shader_parameter("light_colour", light_colour)
	material = _look
	_runs.draw.connect(_draw_runs)
	add_child(_runs)
	visible = false


func _process(delta: float) -> void:
	var water := scene_sim.terrain.water
	visible = water != null and (water.count > 0 or water.runs.any(func(run: PackedVector2Array) -> bool: return not run.is_empty()))
	if not visible or driver.speed == 0:
		return
	_seconds += delta
	_until_picture -= delta
	if _shows != water.changes and _until_picture <= 0.0:
		_until_picture = PICTURE_EVERY
		_shows = water.changes
		_take_picture(water)
	_look.set_shader_parameter("seconds", _seconds)
	_runs.queue_redraw()


func _take_picture(water: Water) -> void:
	var terrain := scene_sim.terrain
	var image := Image.create_from_data(terrain.width, terrain.height, false, Image.FORMAT_R8, water.cells)
	if _picture == null:
		_picture = ImageTexture.create_from_image(image)
		_look.set_shader_parameter("water_data", _picture)
		_look.set_shader_parameter("terrain_data", ground)
		_look.set_shader_parameter("map_size_px", terrain.size_in_tiles() * tile_render_size)
		_look.set_shader_parameter("cell_uv", Vector2(1.0 / terrain.width, 1.0 / terrain.height))
		queue_redraw()
	else:
		_picture.update(image)


func _draw() -> void:
	if _picture != null:
		draw_rect(Rect2(Vector2.ZERO, scene_sim.terrain.size_in_tiles() * tile_render_size), Color.WHITE)


func _draw_runs() -> void:
	var water := scene_sim.terrain.water
	if water == null:
		return
	for i in range(water.runs.size()):
		var much := clampf(water.flows[i] / FULL_FLOW, 0.0, 1.0)
		if much > 0.02:
			Rill.draw(_runs, water.runs[i], tile_render_size, RUN_WIDTH * lerpf(0.4, 1.0, much), water_colour, light_colour, lerpf(0.5, 1.0, much), _seconds, RUN_SPEED)
