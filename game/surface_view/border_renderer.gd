# game/surface_view/border_renderer.gd
# Shows whose ground it is outside, yours or that of the rivals, and the border between the two (DESIGN.md §9.2), using game/surface_view/border.gdshader. Only while the player asks for scent.
class_name BorderRenderer
extends Node2D

const BORDER_SHADER := preload("res://game/surface_view/border.gdshader")

# Set by the owning view before this enters the tree.
var border: Border
var land_size := Vector2.ZERO  # in tiles
var tile_render_size: float = 0.0
var veil_colour := Color.WHITE
var line_colour := Color.WHITE

var _material := ShaderMaterial.new()
var _texture: ImageTexture
var _seen_changes := -1


func _init() -> void:
	_material.shader = BORDER_SHADER
	material = _material
	visible = false


func _ready() -> void:
	_material.set_shader_parameter("veil_colour", veil_colour)
	_material.set_shader_parameter("line_colour", line_colour)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or border.changes == _seen_changes or border.ground.is_empty():
		return
	_seen_changes = border.changes
	var image := Image.create_from_data(border.across, border.down, false, Image.FORMAT_RF, border.ground.to_byte_array())
	# Phones need not be able to sample 32-bit floats. Half of that is always fine.
	image.convert(Image.FORMAT_RH)
	if _texture != null:
		_texture.update(image)
		return
	_texture = ImageTexture.create_from_image(image)
	_material.set_shader_parameter("ground", _texture)
	_material.set_shader_parameter("squares", Vector2(border.across, border.down))
	_material.set_shader_parameter("map_size_px", Vector2(border.across, border.down) * Border.SQUARE * tile_render_size)
	queue_redraw()


# One quad over the land; the shader does the drawing.
func _draw() -> void:
	if _texture != null:
		draw_rect(Rect2(Vector2.ZERO, land_size * tile_render_size), Color.WHITE)
