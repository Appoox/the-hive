# game/water_renderer.gd
# Draws the water in the nest (DESIGN.md §10.5), with water.gdshader, and how it runs down from the entrances.
#
# As long as some of it moves there is another picture in every frame, with each cell where it has got to by then. When all of it is at rest the picture stays.
class_name WaterRenderer
extends Node2D

const WATER_SHADER := preload("res://game/water.gdshader")
# So many rows of cells more are drawn above and below it, because waves go a little further than what is full.
const ROWS_AROUND := 3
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
# From which row of cells to which there is any water now, with some room around it.
var _rows := Vector2i.ZERO
var _picture: ImageTexture
var _shows := -1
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
	if _shows != water.changes or not water.moves.is_empty():
		_shows = water.changes
		_take_picture(water)
	_look.set_shader_parameter("seconds", _seconds)
	_runs.queue_redraw()


func _take_picture(water: Water) -> void:
	var terrain := scene_sim.terrain
	var full := _on_its_way(water)
	var image := Image.create_from_data(terrain.width, terrain.height, false, Image.FORMAT_R8, full)
	var first := full.find(Water.FULL)
	var rows := Vector2i(floori(first / float(terrain.width)) - ROWS_AROUND, floori(full.rfind(Water.FULL) / float(terrain.width)) + 1 + ROWS_AROUND) if first >= 0 else Vector2i.ZERO
	if rows != _rows:
		_rows = rows
		queue_redraw()
	if _picture == null:
		_picture = ImageTexture.create_from_image(image)
		_look.set_shader_parameter("water_data", _picture)
		_look.set_shader_parameter("terrain_data", ground)
		_look.set_shader_parameter("map_size_px", terrain.size_in_tiles() * tile_render_size)
		_look.set_shader_parameter("cell_uv", Vector2(1.0 / terrain.width, 1.0 / terrain.height))
		queue_redraw()
	else:
		_picture.update(image)


# Which cells are full by now, this far between the last tick and the next: what the last tick has only done after that is taken back.
func _on_its_way(water: Water) -> PackedByteArray:
	if water.moves.is_empty():
		return water.cells
	var full := water.cells.duplicate()
	var by_now := floori(driver.blend() * 255.0)
	for i in range(water.moves.size() - 1, -1, -1):
		var move := water.moves[i]
		if (move & 255) > by_now:
			full[floori(move / 512.0)] = 0 if (move & 256) != 0 else Water.FULL
	return full


# Only as far up and down as there is any: the rest of the map would cost as much for nothing.
func _draw() -> void:
	if _picture != null and _rows.y > _rows.x:
		var cell := tile_render_size / scene_sim.terrain.cells_per_tile
		draw_rect(Rect2(0.0, _rows.x * cell, scene_sim.terrain.width * cell, (_rows.y - _rows.x) * cell), Color.WHITE)


func _draw_runs() -> void:
	var water := scene_sim.terrain.water
	if water == null:
		return
	for i in range(water.runs.size()):
		var much := clampf(water.flows[i] / FULL_FLOW, 0.0, 1.0)
		if much > 0.02:
			Rill.draw(_runs, water.runs[i], tile_render_size, RUN_WIDTH * lerpf(0.4, 1.0, much), water_colour, light_colour, lerpf(0.5, 1.0, much), _seconds, RUN_SPEED)
