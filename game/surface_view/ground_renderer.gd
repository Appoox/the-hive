# game/surface_view/ground_renderer.gd
# Draws the surface's ground, seen from above, and the entrances in it (DESIGN.md
# §10.1, §10.3, §11.3), using game/surface_view/ground.gdshader.
class_name GroundRenderer
extends Node2D

const GROUND_SHADER := preload("res://game/surface_view/ground.gdshader")
# The shader has room for this many entrances. Any more would still be there, unseen.
const MOST_ENTRANCES := 16
# How many clods a load falls to for every tile that it spreads.
const CLODS := 26.0

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it larger
# than the map, so that there is ground beyond the map's edges too.
var cover_rect := Rect2()
var load_colour := Color.WHITE

var _material := ShaderMaterial.new()
# The entrances as they are drawn now, as the shader takes them.
var _drawn: Array[Vector3] = []
# The heights of the earth, one texel for every cell of theirs. And whether some has been moved since
# they were taken.
var _earth: ImageTexture
var _has_earth_moved := true
# The loads that are just being dropped.
var _loads := MovingEarth.new()
var _over := Node2D.new()


func _init() -> void:
	_material.shader = GROUND_SHADER
	material = _material


func _ready() -> void:
	_loads.falls = 0.0
	_loads.is_ground = func(_place: Vector2) -> bool: return false
	_loads.soil_colour = load_colour
	_over.draw.connect(func() -> void:
		_loads.draw(_over, tile_render_size, false)
		_loads.draw(_over, tile_render_size, true))
	add_child(_over)


# Somebody has dropped a load here, in tiles, that spreads so far.
func show_drop(place: Vector2, reach: float) -> void:
	_has_earth_moved = true
	_loads.spill(place, reach, roundi(CLODS * reach))


func _process(delta: float) -> void:
	if not _loads.is_still():
		_loads.move(delta)
		_over.queue_redraw()
	# An entrance may have been opened or dug wider.
	var now: Array[Vector3] = []
	for entrance: Entrance in scene_sim.entrances.slice(0, MOST_ENTRANCES):
		now.append(Vector3(entrance.place.x, entrance.place.y, entrance.radius) * tile_render_size)
	if _has_earth_moved or now != _drawn:
		_take_heights()
	if now == _drawn:
		return
	_drawn = now
	_material.set_shader_parameter("entrance_count", _drawn.size())
	# The shader's list always has the same length.
	var filled := _drawn.duplicate()
	filled.resize(MOST_ENTRANCES)
	_material.set_shader_parameter("entrances", filled)


func _take_heights() -> void:
	_has_earth_moved = false
	var earth := scene_sim.earth
	var image := Image.create_from_data(earth.width, earth.height, false, Image.FORMAT_RF, earth.heights.to_byte_array())
	image.convert(Image.FORMAT_RH)  # Not every phone can blend between texels of whole floats.
	if _earth == null:
		_earth = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("earth", _earth)
		_material.set_shader_parameter("ground_size_px", pixel_size())
		_material.set_shader_parameter("tile_px", tile_render_size)
	else:
		_earth.update(image)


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
