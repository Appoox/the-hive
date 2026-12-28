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

# How many rows of cells are worked out at once when a whole nest is made ready.
const ROWS_IN_PIECE := 10
const TERRAIN_SHADER := preload("res://game/terrain.gdshader")
# It shows what is heaped up on top of the ground this far beyond the map to both sides, in tiles.
const MOUNDS_BEYOND := 16
# While ants press clay into the walls it is drawn anew no more often than this, in seconds.
const CLAY_EVERY := 0.1

var terrain: Terrain
# The ground above it. The nest is a slice through that, from left to right through its first
# entrance, and so whatever earth lies along there is heaped up on top.
var surface: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it
# larger than the map, so sky and soil beyond the map edges are drawn too.
var cover_rect := Rect2()

var _material := ShaderMaterial.new()
# The heights of that earth, from left to right. And whether some has been moved since they were
# taken.
var _mounds: ImageTexture
var _has_earth_moved := true
# And how far all holes were covered then.
var _lids := 0.0
# What the texture holds, one pixel per cell. Kept so that rebuild_around() can
# change a few cells of it and leave the rest as they are.
var _image: Image
var _texture: ImageTexture
# What the cells were made of when that was brought up to date last, and how many rows of it there are already (rebuild_a_piece).
var _shows := PackedByteArray()
var _pieces_done := 0
# Where there is clay on walls and in loose dirt, for which of its changes that is, and when it is looked at again, in seconds.
var _clay: ImageTexture
var _clay_shows := -1
var _clay_wait := 0.0
# And from which row on the ground is clay, for every column of cells.
var _clay_begins := PackedInt32Array()
# How cold it is in every tile, now and before that, for which look of the sim that is, and how long ago that was, in
# seconds.
var _frost: ImageTexture
var _frost_before: ImageTexture
var _frost_image: Image
var _frost_shows := -1
var _frost_for := 0.0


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


# How cold it is in there now. `seconds` have gone by in the game since this was called last.
func take_frost(frost: Frost, seconds: float) -> void:
	_frost_for += seconds
	_material.set_shader_parameter("frost_share", clampf(_frost_for / Frost.LOOKS_EVERY, 0.0, 1.0))
	if frost.changes == _frost_shows or frost.felt.is_empty():
		return
	_frost_shows = frost.changes
	_frost_for = 0.0
	var size := Vector2i(terrain.width_tiles(), terrain.height_tiles())
	var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, frost.felt.to_byte_array())
	image.convert(Image.FORMAT_R8)
	if _frost == null:
		_frost = ImageTexture.create_from_image(image)
		_frost_before = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("frost", _frost)
		_material.set_shader_parameter("frost_before", _frost_before)
	else:
		_frost_before.update(_frost_image)
		_frost.update(image)
	_frost_image = image
	_material.set_shader_parameter("frost_share", 0.0)
	_material.set_shader_parameter("has_frost", frost.is_any)


# Somebody has dropped a load outside.
func earth_has_moved() -> void:
	_has_earth_moved = true


func _process(delta: float) -> void:
	_clay_wait -= delta
	if terrain != null and terrain.clay_changes != _clay_shows and _clay_wait <= 0.0:
		_take_clay()
	if surface == null:
		return
	var lids := 0.0
	for entrance in surface.entrances:
		lids += entrance.lid * (entrance.id + 1.0)
	if not _has_earth_moved and lids == _lids:
		return
	_has_earth_moved = false
	_lids = lids
	var first := surface.entrances[0]
	var from := first.place + Vector2(-first.x - MOUNDS_BEYOND, 0.0)
	var tiles := terrain.size_in_tiles().x + MOUNDS_BEYOND * 2.0
	var image := Image.create_empty(int(tiles) * EarthField.CELLS_PER_TILE, 1, false, Image.FORMAT_RGBAH)
	for x in range(image.get_width()):
		var place := from + Vector2((x + 0.5) / EarthField.CELLS_PER_TILE, 0.0)
		image.set_pixel(x, 0, Color(surface.earth.height_at(place), surface.earth.clay_at(place), _covered_at(place)))
	if _mounds == null:
		_mounds = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("mounds", _mounds)
		_material.set_shader_parameter("mounds_px", Vector2(-MOUNDS_BEYOND, int(tiles)) * tile_render_size)
		_material.set_shader_parameter("tile_px", tile_render_size)
	else:
		_mounds.update(image)


# How much of the daylight a roof keeps out here because it lies over the hole (Roof), from 0 to 1.
func _covered_at(place: Vector2) -> float:
	for entrance in surface.entrances:
		if entrance.lid > 0.0 and absf(place.x - entrance.place.x) <= entrance.radius + 1.0:
			return entrance.lid
	return 0.0


# Where there is clay, and where it begins in the ground.
func _take_clay() -> void:
	_clay_shows = terrain.clay_changes
	_clay_wait = CLAY_EVERY
	_material.set_shader_parameter("has_clay", not terrain.clay_from.is_empty())
	if terrain.clay_from.is_empty():
		return
	var image := Image.create_from_data(terrain.width, terrain.height, false, Image.FORMAT_R8, terrain.clay)
	if _clay == null:
		_clay = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("clay_data", _clay)
	else:
		_clay.update(image)
	if terrain.clay_from == _clay_begins:
		return
	_clay_begins = terrain.clay_from.duplicate()
	var tops := Image.create_empty(terrain.width, 1, false, Image.FORMAT_RF)
	for x in range(terrain.width):
		tops.set_pixel(x, 0, Color(terrain.clay_from[x] / float(terrain.cells_per_tile), 0.0, 0.0))
	_material.set_shader_parameter("clay_top", ImageTexture.create_from_image(tops))


# Rebuilds the terrain texture from the sim's current state.
func rebuild() -> void:
	_image = _smoothed(Rect2i(0, 0, terrain.width, terrain.height))
	_shows = terrain.materials_snapshot()
	_pieces_done = terrain.height
	if _texture == null or _texture.get_size() != Vector2(_image.get_size()):
		_texture = ImageTexture.create_from_image(_image)
	else:
		_texture.update(_image)
	_material.set_shader_parameter("terrain_data", _texture)
	_material.set_shader_parameter("map_size_px", pixel_size())
	queue_redraw()


# The same a piece at a time, for a nest that will be shown soon: a whole map takes long enough to stutter. Returns whether there is still more to do. Until then there is nothing but solid ground.
func rebuild_a_piece() -> bool:
	if _texture == null:
		_image = Image.create_empty(terrain.width, terrain.height, false, Image.FORMAT_RGBA8)
		_image.fill(Color(1.0, 0.0, 0.0, 0.0))
		_texture = ImageTexture.create_from_image(_image)
		_shows = terrain.materials_snapshot()
		_material.set_shader_parameter("terrain_data", _texture)
		_material.set_shader_parameter("map_size_px", pixel_size())
	if _pieces_done < terrain.height:
		rebuild_cells(Rect2i(0, _pieces_done, terrain.width, ROWS_IN_PIECE))
		_pieces_done += ROWS_IN_PIECE
	return _pieces_done < terrain.height


# Shows whatever has been dug or filled in since nobody has looked. Only those rows are worked out anew in which anything is different.
func catch_up() -> void:
	while rebuild_a_piece():
		pass
	var now := terrain.materials_snapshot()
	var from := -1
	for y in range(terrain.height + 1):
		var is_changed := y < terrain.height and now.slice(y * terrain.width, (y + 1) * terrain.width) != _shows.slice(y * terrain.width, (y + 1) * terrain.width)
		if is_changed and from < 0:
			from = y
		elif not is_changed and from >= 0:
			rebuild_cells(Rect2i(0, from, terrain.width, y - from))
			from = -1
	_shows = now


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
