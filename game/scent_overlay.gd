# game/scent_overlay.gd
# Shows one kind of scent in one scene (DESIGN.md §5.5), using game/scent.gdshader:
# faintly at all times, or plainly while the player asks for it.
class_name ScentOverlay
extends Node2D

const SCENT_SHADER := preload("res://game/scent.gdshader")
# Scent changes slowly, so it is enough to look at it every so many times the world
# has ticked.
const TICKS_BETWEEN_LOOKS := 4

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var field: PheromoneField
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# How visible scent is at its strongest: as wisps, and shown plainly. From the
# "presentation" section too.
var wisp_opacity := 0.0:
	set(opacity):
		wisp_opacity = opacity
		_use_opacity()
var plain_opacity := 0.0:
	set(opacity):
		plain_opacity = opacity
		_use_opacity()
var is_plain := false:
	set(plain):
		is_plain = plain
		_use_opacity()

var _material := ShaderMaterial.new()
var _texture: ImageTexture
var _ticks_until_look := 0
# Whether there was any scent at the last look. Without any there is nothing to draw.
var _is_any := true


func _init() -> void:
	_material.shader = SCENT_SHADER
	material = _material


func _ready() -> void:
	_material.set_shader_parameter("map_size_tiles", Vector2(field.width, field.height))
	_material.set_shader_parameter("map_size_px", Vector2(field.width, field.height) * tile_render_size)
	_look()
	driver.ticked.connect(_count_down)
	visibility_changed.connect(_count_down)


# Colours for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# In the nest: the texture the terrain is drawn from, which says where it is open.
func keep_to_open(terrain_texture: Texture2D) -> void:
	_material.set_shader_parameter("terrain_data", terrain_texture)
	_material.set_shader_parameter("has_terrain", true)


# Not while another scene is on screen: nobody would see it.
func _count_down() -> void:
	_ticks_until_look -= 1
	if _ticks_until_look <= 0 and is_visible_in_tree():
		_look()


func _look() -> void:
	_ticks_until_look = TICKS_BETWEEN_LOOKS
	if _is_any == field.is_empty:
		_is_any = not field.is_empty
		queue_redraw()
	if field.is_empty and _texture != null:
		return
	var image := Image.create_from_data(field.width, field.height, false, Image.FORMAT_RF, field.snapshot().to_byte_array())
	# Phones need not be able to sample 32-bit floats. Half of that is always fine.
	image.convert(Image.FORMAT_RH)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("scent", _texture)
	else:
		_texture.update(image)


func _use_opacity() -> void:
	_material.set_shader_parameter("opacity", plain_opacity if is_plain else wisp_opacity)
	_material.set_shader_parameter("wispiness", 0.0 if is_plain else 1.0)


# One quad over the map; the shader does the drawing.
func _draw() -> void:
	if not _is_any:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(field.width, field.height) * tile_render_size), Color.WHITE)
