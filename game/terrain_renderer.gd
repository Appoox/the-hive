# game/terrain_renderer.gd
# Draws a sim Terrain as a cross-section through the soil (DESIGN.md §15 item 9,
# §11.3), using game/terrain.gdshader.
#
# The tile-to-pixel mapping lives here, on the presentation side: the sim
# works in tiles of 1.0 x 1.0 and never sees a pixel (CLAUDE.md hard rule 4).
# Shared by any view that shows terrain, so it sits in game/ rather than in
# nest_view/.
class_name TerrainRenderer
extends Node2D

const TERRAIN_SHADER := preload("res://game/terrain.gdshader")
# The shader has room for this many mounds.
const MOST_MOUNDS := 16
# How high a mound is for how far it reaches to both sides.
const MOUND_STEEPNESS := 0.2

var terrain: Terrain
# The nest's own list of entrances: at each the spoil is heaped up on top of the ground.
var entrances: Array[Entrance] = []
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it
# larger than the map, so sky and soil beyond the map edges are drawn too.
var cover_rect := Rect2()

var _material := ShaderMaterial.new()
# The mounds as they are drawn now, as the shader takes them.
var _mounds: Array[Vector3] = []
# What the texture holds, one pixel per cell. Kept so that rebuild_around() can
# change a few cells of it and leave the rest as they are.
var _image: Image
var _texture: ImageTexture


func _init() -> void:
	_material.shader = TERRAIN_SHADER
	material = _material


# The map's size in pixels, so the owning view can place it.
func pixel_size() -> Vector2:
	if terrain == null:
		return Vector2.ZERO
	return Vector2(terrain.width, terrain.height) / float(terrain.cells_per_tile) * tile_render_size


# The texture the shader draws from, one texel per cell, for whoever else needs to know
# where the ground is open. rebuild() makes it.
func texture() -> Texture2D:
	return _texture


# Colours and look values for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# An entrance may have been opened, and its heap grows.
func _process(_delta: float) -> void:
	var now: Array[Vector3] = []
	for entrance: Entrance in entrances.slice(0, MOST_MOUNDS):
		var reach := maxf(entrance.heap_reach, entrance.radius)
		now.append(Vector3(entrance.x, reach, reach * MOUND_STEEPNESS) * tile_render_size)
	if now == _mounds:
		return
	_mounds = now
	_material.set_shader_parameter("mound_count", _mounds.size())
	# The shader's list always has the same length.
	var filled := _mounds.duplicate()
	filled.resize(MOST_MOUNDS)
	_material.set_shader_parameter("mounds", filled)


# Rebuilds the terrain texture from the sim's current state.
func rebuild() -> void:
	_image = _smoothed(Rect2i(0, 0, terrain.width, terrain.height))
	if _texture == null or _texture.get_size() != Vector2(_image.get_size()):
		_texture = ImageTexture.create_from_image(_image)
	else:
		_texture.update(_image)
	_material.set_shader_parameter("terrain_data", _texture)
	_material.set_shader_parameter("map_size_px", pixel_size())
	queue_redraw()


# Brings the texture up to date after ground changed within `radius` tiles of
# `centre`, as it does on every tick of a dig. rebuild() takes long enough over a
# whole map to stutter, so this works out only the cells near the change. The
# result is the same as rebuild() would give. Call rebuild() once first.
func rebuild_around(centre: Vector2, radius: float) -> void:
	var reach := Vector2(radius, radius)
	var low := terrain.cell_at(centre - reach)
	var high := terrain.cell_at(centre + reach)
	rebuild_cells(Rect2i(low, high - low + Vector2i.ONE))


# The same after cells in this rectangle have changed. It goes one cell further out than the
# change itself, because each cell's texel is a count over the 3x3 block around it.
func rebuild_cells(changed: Rect2i) -> void:
	var cells := changed.grow(1).intersection(Rect2i(0, 0, terrain.width, terrain.height))
	if not cells.has_area():
		return
	_image.blit_rect(_smoothed(cells), Rect2i(Vector2i.ZERO, cells.size), cells.position)
	_texture.update(_image)


# The texels for a rectangle of cells, as an image of that size: how much of
# the ground around each cell is solid (red), rock (green) and spoil (blue), and
# how far the cell itself has been dug (alpha).
func _smoothed(cells: Rect2i) -> Image:
	var width := cells.size.x
	var height := cells.size.y
	var materials := terrain.materials_snapshot()
	var dug := terrain.dig_progress_snapshot()

	# Per-cell flags with a one-cell border all round. Beyond the map's edge the
	# border is solid rock, but for the top, where it is open air: the sim's rule
	# for outside the grid (Terrain.material_at).
	var padded := cells.grow(1)
	var padded_width := padded.size.x
	var padded_height := padded.size.y
	var solid := PackedByteArray()
	var rock := PackedByteArray()
	var spoil := PackedByteArray()
	solid.resize(padded_width * padded_height)
	rock.resize(padded_width * padded_height)
	spoil.resize(padded_width * padded_height)
	solid.fill(1)
	rock.fill(1)
	spoil.fill(0)
	if padded.position.y < 0:
		for i in range(-padded.position.y * padded_width):
			solid[i] = 0
			rock[i] = 0
	var on_map := padded.intersection(Rect2i(0, 0, terrain.width, terrain.height))
	for y in range(on_map.position.y, on_map.end.y):
		for x in range(on_map.position.x, on_map.end.x):
			var material_here := materials[y * terrain.width + x]
			var i := (y - padded.position.y) * padded_width + (x - padded.position.x)
			solid[i] = 1 if material_here == Terrain.TileMaterial.SOIL or material_here == Terrain.TileMaterial.ROCK else 0
			rock[i] = 1 if material_here == Terrain.TileMaterial.ROCK else 0
			spoil[i] = 1 if material_here == Terrain.TileMaterial.SPOIL_PILE else 0

	# 3x3 counts, the same neighbourhood as Terrain.density_at, so the edge
	# drawn here is the outline the sim's ants walk. Summed in two passes,
	# across then down, because nine lookups per cell is slow in GDScript.
	var solid_across := _sum_across(solid, padded_width, padded_height)
	var rock_across := _sum_across(rock, padded_width, padded_height)
	var spoil_across := _sum_across(spoil, padded_width, padded_height)
	var data := PackedByteArray()
	data.resize(width * height * 4)
	for y in range(height):
		for x in range(width):
			var centre := (y + 1) * padded_width + (x + 1)
			var k := (y * width + x) * 4
			data[k] = _to_byte(solid_across[centre - padded_width] + solid_across[centre] + solid_across[centre + padded_width])
			data[k + 1] = _to_byte(rock_across[centre - padded_width] + rock_across[centre] + rock_across[centre + padded_width])
			data[k + 2] = _to_byte(spoil_across[centre - padded_width] + spoil_across[centre] + spoil_across[centre + padded_width])
			data[k + 3] = roundi(dug[(cells.position.y + y) * terrain.width + cells.position.x + x] * 255.0)
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)


# One quad over the whole cover rect; the shader does the drawing.
func _draw() -> void:
	draw_rect(cover_rect, Color.WHITE)


# Each cell's value plus its left and right neighbours. Edge columns are left
# at zero; they are only the border and are never read as a centre.
static func _sum_across(flags: PackedByteArray, padded_width: int, padded_height: int) -> PackedByteArray:
	var sums := PackedByteArray()
	sums.resize(flags.size())
	sums.fill(0)
	for y in range(padded_height):
		var row := y * padded_width
		for x in range(1, padded_width - 1):
			sums[row + x] = flags[row + x - 1] + flags[row + x] + flags[row + x + 1]
	return sums


# A 3x3 count (0 to 9) as a texture byte. Counts are never 4.5, so the shader's
# 0.5 threshold always falls between two counts, as the sim's does.
static func _to_byte(count: int) -> int:
	return roundi(count * 255.0 / 9.0)
