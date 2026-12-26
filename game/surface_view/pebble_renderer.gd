# game/surface_view/pebble_renderer.gd
# Draws the small stones on the surface (Paving, DESIGN.md §4.9): those that lie about, and those that ants have laid on their hills. Or,
# in the nest, those on the hills that the cut goes through, from the side, and any that somebody has dropped in there.
#
# The sim only knows which tiles of a hill are covered, and how well. Where each stone lies there is made up here, always the same, so it
# must never be read as something the sim said. An ant brings one, the largest. The smaller ones around it have been in the earth all the
# time, and come to light bit by bit when wind and rain take what is finer.
class_name PebbleRenderer
extends Node2D

const PEBBLE_SHADER := preload("res://game/surface_view/pebble.gdshader")
# How large those are that lie about, those that an ant has laid, and those that come to light around them, from the middle to the side, in
# tiles. And how many cover a tile.
const LIES_ABOUT := Vector2(0.12, 0.17)
const LAID := Vector2(0.17, 0.22)
const AROUND := Vector2(0.07, 0.16)
const FOR_A_TILE := 15
# How long it takes until all of them have come to light, in seconds.
const COMES_TO_LIGHT_IN := 40.0
# The further round the next one lies, as a share of the tile, the less it looks like rows.
const GOLDEN := 0.618
# How far beyond the edge of a tile some lie, as a share.
const OVER_THE_EDGE := 0.08
const SHADOW_FALLS := Vector2(0.28, 0.38)
const HIGHEST := 4.0
# Nothing lies on earth that is thinner than this, in tiles.
const LIES_ON := 0.03
# It is drawn anew no more often than this, in seconds.
const EVERY := 0.4
# In the nest one sees those that lie no further than this in front of the cut or behind it, in tiles. And how far above the ground the
# middle of one is, as a share of how large it is.
const BESIDE_CUT := 0.6
const STICKS_OUT := 0.3

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
# If it shows the hills along the cut from the side, the nest that is below them.
var nest: NestSim

# How much of every tile it shows as covered.
var _shown := PackedFloat32Array()
var _is_growing := false
var _shows := Vector2i(-1, -1)
var _wait := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material = ShaderMaterial.new()
	material.shader = PEBBLE_SHADER
	material.set_shader_parameter("tile_px", tile_render_size)


# How the view has tipped (Tipping.relief), or how much snow lies.
func set_look(look: Dictionary) -> void:
	for key: String in ["slant", "between", "snow"]:
		if look.has(key):
			material.set_shader_parameter(key, look[key])


# `seconds` have gone by in the game since this was called last.
func go_on(seconds: float) -> void:
	_wait -= seconds
	var now := Vector2i(nest.pebble_changes if nest != null else scene_sim.pebble_changes, scene_sim.earth.stone_changes)
	if (now == _shows and not _is_growing) or _wait > 0.0:
		return
	var stones := scene_sim.earth.stones
	# All of those that were there before the game was opened have come to light already.
	var step := (EVERY - minf(_wait, 0.0)) / COMES_TO_LIGHT_IN if _shows.x >= 0 else 1.0
	_shows = now
	_wait = EVERY
	_shown.resize(stones.size())
	_is_growing = false
	for tile in range(stones.size()):
		_shown[tile] = minf(_shown[tile] + step, stones[tile])
		_is_growing = _is_growing or _shown[tile] < stones[tile]
	queue_redraw()


func _draw() -> void:
	# The place of each, how large it is (z), and how high the ground is there (w).
	var stones: Array[Vector4] = []
	if nest == null:
		for pebble in scene_sim.pebbles:
			stones.append(Vector4(pebble.x, pebble.y, _size_of(pebble), scene_sim.height_at(pebble)))
	var across := int(scene_sim.size.x)
	var line := scene_sim.entrances[0].place
	for tile in range(_shown.size()):
		var corner := Vector2i(tile % across, floori(tile / float(across)))
		if _shown[tile] > 0.0 and (nest == null or absf(corner.y + 0.5 - line.y) < BESIDE_CUT + 0.5):
			_add_stones(corner, _shown[tile], stones)
	if nest != null:
		stones.assign(stones.filter(func(stone: Vector4) -> bool: return absf(stone.y - line.y) < BESIDE_CUT))
	# From the north down, so that whoever lies further down lies in front.
	stones.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	if nest != null:
		# As seen from the side. They stick in the earth a little.
		for i in range(stones.size()):
			stones[i] = Vector4(stones[i].x - line.x + scene_sim.entrances[0].x, -stones[i].w - stones[i].z * STICKS_OUT, stones[i].z, 0.0)
		for pebble in nest.pebbles:
			stones.append(Vector4(pebble.x, pebble.y - _size_of(pebble) * STICKS_OUT, _size_of(pebble), 0.0))
	_draw_all(stones)


static func _size_of(pebble: Vector2) -> float:
	return lerpf(LIES_ABOUT.x, LIES_ABOUT.y, _chance(Vector2i(pebble * 16.0), 0))


# Those on one tile of a hill.
func _add_stones(corner: Vector2i, share: float, stones: Array[Vector4]) -> void:
	for i in range(maxi(ceili(FOR_A_TILE * share), 1)):
		# One in each part of the tile, a little out of line, and some lie over the edge. The first is the one that an ant has laid.
		var inside := Vector2(fposmod(i * GOLDEN + _chance(corner, i) * 0.3, 1.0), (i + _chance(corner, 40 + i)) / FOR_A_TILE) * (1.0 + 2.0 * OVER_THE_EDGE) - Vector2.ONE * OVER_THE_EDGE
		var large := AROUND
		if i == 0:
			inside = Vector2(0.35 + 0.3 * _chance(corner, 0), 0.35 + 0.3 * _chance(corner, 40))
			large = LAID
		var place := Vector2(corner) + inside
		var high := scene_sim.earth.height_at(place)
		if high > LIES_ON:
			stones.append(Vector4(place.x, place.y, lerpf(large.x, large.y, pow(_chance(corner, 80 + i), 1.7)), high))


func _draw_all(stones: Array[Vector4]) -> void:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	var whole := Vector2(PebblePictures.SIZE)
	for is_shadow: bool in ([false] if nest != null else [true, false]) as Array[bool]:
		for stone in stones:
			var middle := Vector2(stone.x, stone.y)
			var number := roundi(_chance(Vector2i(middle * 64.0), 7) * 1008.0)
			var region := PebblePictures.region(number)
			var high := stone.w / HIGHEST
			var tint := Color(0.0, 0.0, 0.0, high) if is_shadow else Color(Color.WHITE.darkened(0.16 * _chance(Vector2i(middle * 64.0), 3)), high)
			if is_shadow:
				middle += SHADOW_FALLS * stone.z
			var first := points.size()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				points.append((middle + corner * stone.z * PebblePictures.LARGER) * tile_render_size)
				uvs.append((region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5))) / whole)
				tints.append(tint)
			order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if not order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, points, tints, uvs, PackedInt32Array(), PackedFloat32Array(), PebblePictures.PICTURE.get_rid())


# A number from 0 to 1 that looks like chance but is always the same (CLAUDE.md hard rule 3).
static func _chance(place: Vector2i, which: int) -> float:
	return (hash(Vector3i(place.x, place.y, which)) % 1009) / 1008.0
