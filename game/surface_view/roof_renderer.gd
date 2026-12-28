# game/surface_view/roof_renderer.gd
# Draws the roofs that ants lay over the hills around their entrances (Roof, DESIGN.md §4.10, §11.3), from above. Or, in the nest, what the cut goes
# through of them, from the side.
#
# The sim knows of what each piece is and how much of its time it has left. Each is drawn as a few needles or leaves, which lie over those further down the
# hill, as on every roof. The older they are the darker they get, and in the end they get thinner. What lies over a hole slides there from its edge.
class_name RoofRenderer
extends Node2D

const SHADER := preload("res://game/surface_view/pebble.gdshader")
# Half of what one picture is wide, in tiles, by Roof.Of, and how much of that differs from one to the next, as a share.
const HALF: Array[float] = [0.0, 0.62, 0.42, 0.4]
const DIFFERS := 0.16
# How far apart two pictures in a ring are at the most, in tiles: further out there is room for more of them.
const APART := 0.36
# How far they lie beside each other, as a share of the room that a piece has, and how far out of line, in radians.
const ASIDE := 0.62
const OUT_OF_LINE := 0.3
# When a piece has this share of its time left it is dark, and from that on it gets thinner.
const OLD := 0.35
const DARK := Color(0.55, 0.51, 0.47)
const SHADOW_FALLS := Vector2(0.05, 0.07)
const HIGHEST := 4.0
# How much of it snow never covers, as a share.
const STAYS_BARE := 0.62
# Over the hole: so many pictures on a hole that is one tile wide to each side, and half of what one of them is wide, in tiles.
const OVER_HOLE := 9.0
const HALF_OVER_HOLE := 0.55
# It is drawn anew for what gets older every so many seconds.
const EVERY := 8.0
# In the nest one sees pieces that lie no further than this in front of the cut or behind it, in tiles, and how thick they are, seen from the side.
const BESIDE_CUT := 0.75
const FROM_SIDE := 0.5

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
# If it shows the roofs along the cut from the side, the nest that is below them.
var nest: NestSim

var _changes := -1
var _lids := -1.0
var _wait := 0.0
var _points := PackedVector2Array()
var _colours := PackedColorArray()
var _uvs := PackedVector2Array()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("tile_px", tile_render_size)
	material.set_shader_parameter("stays_bare", STAYS_BARE)


# How the view has tipped (Tipping.relief), or how much snow lies.
func set_look(look: Dictionary) -> void:
	for key: String in ["slant", "between", "snow"]:
		if look.has(key):
			material.set_shader_parameter(key, look[key])


# `seconds` have gone by in the game since this was called last.
func go_on(seconds: float) -> void:
	_wait -= seconds
	var lids := 0.0
	for entrance in _holes():
		lids += entrance.lid * (entrance.id + 1.0)
	if scene_sim.roof_changes == _changes and lids == _lids and _wait > 0.0:
		return
	_changes = scene_sim.roof_changes
	_lids = lids
	_wait = EVERY
	queue_redraw()


# From above those of every colony that lives there, and along the cut through a nest only its own.
func _holes() -> Array[Entrance]:
	return scene_sim.land.holes if nest == null else scene_sim.entrances


func _draw() -> void:
	_points.clear()
	_colours.clear()
	_uvs.clear()
	for entrance in _holes():
		if entrance.roof.is_empty() or entrance.is_fallen_in:
			continue
		# From the edge of the roof inward, so that each ring lies over the one below it.
		for ring in range(Roof.RINGS - 1, -1, -1):
			for i in range(Roof.AROUND):
				var number := ring * Roof.AROUND + i
				if entrance.roof[number] != Roof.Of.NOTHING:
					_add_piece(entrance, number, ring)
		if entrance.lid > 0.02:
			_cover_hole(entrance)
	if not _points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(range(_points.size())), _points, _colours, _uvs, PackedInt32Array(), PackedFloat32Array(),
			ThatchPictures.PICTURE.get_rid())


# Its place is up to the sim. Which picture it has, and how it lies there, is made up here, and always the same (CLAUDE.md hard rule 3).
func _add_piece(entrance: Entrance, number: int, ring: int) -> void:
	var of := entrance.roof[number] as Roof.Of
	var way := Roof.way_of(number)
	var middle := driver.world.roof().place_of(entrance, number)
	var room := TAU / Roof.AROUND * middle.distance_to(entrance.place)
	var left := entrance.roof_left[number]
	var tint := DARK.lerp(Color.WHITE, smoothstep(0.0, 1.0, (left - OLD) / (1.0 - OLD)))
	tint.a = 1.0
	var count := clampi(ceili(room / APART), 1, 5)
	for k in range(count):
		if left < OLD and _chance(entrance, number, 30 + k) > left / OLD:
			continue  # Some of it has rotted away already.
		var aside := (k - (count - 1) / 2.0) / count * 2.0 * ASIDE * room
		var place := middle + Vector2.from_angle(way + PI / 2.0) * aside + Vector2.from_angle(way) * 0.16 * (_chance(entrance, number, k) - 0.5)
		var half := HALF[of] * (1.0 + DIFFERS * 2.0 * (_chance(entrance, number, 10 + k) - 0.5))
		_add(ThatchPictures.region(ThatchPictures.ROWS[of], floori(_chance(entrance, number, 20 + k) * 4.0)), place, half,
			way + OUT_OF_LINE * 2.0 * (_chance(entrance, number, 40 + k) - 0.5), ThatchPictures.TURNED[of], tint.darkened(0.14 * _chance(entrance, number, 50 + k)), entrance,
			ring == Roof.RINGS - 1)


# Needles over the hole. They come from all sides.
func _cover_hole(entrance: Entrance) -> void:
	var count := ceili(OVER_HOLE * maxf(entrance.radius * entrance.radius, 0.35))
	for k in range(count):
		var way := k * 2.39996
		var place := entrance.place + Vector2.from_angle(way) * entrance.radius * lerpf(1.15, 0.85 * sqrt((k + 0.4) / count), smoothstep(0.0, 1.0, entrance.lid))
		_add(ThatchPictures.region(ThatchPictures.OVER_HOLE, k), place, HALF_OVER_HOLE * (0.9 + 0.2 * _chance(entrance, 70 + k, 0)), way * 1.7, 0.0,
			Color(1.0, 1.0, 1.0).darkened(0.12 * _chance(entrance, 70 + k, 1)), entrance)


# One picture, `half` of it so large, that points this way. In the nest it is seen from the side, if it is close to the cut.
func _add(region: Rect2, place: Vector2, half: float, way: float, turned: float, tint: Color, entrance: Entrance, has_shadow := false) -> void:
	var high := scene_sim.height_at(place)
	var along := Vector2.from_angle(way + turned) * half
	var down := Vector2(-along.y, along.x)
	if nest != null:
		var line := scene_sim.entrances[0].place
		if absf(place.y - line.y) > BESIDE_CUT:
			return
		var ahead := place + Vector2(0.3 * signf(place.x - entrance.place.x), 0.0)
		var slope := Vector2(0.3, high - scene_sim.height_at(ahead)).angle() if place.distance_to(entrance.place) > entrance.radius else 0.0
		along = Vector2.from_angle(slope).rotated(turned) * half
		along.x *= signf(place.x - entrance.place.x) if place.x != entrance.place.x else 1.0
		down = Vector2(-along.y, along.x) * FROM_SIDE * (signf(along.x) if along.x != 0.0 else 1.0)
		place = Vector2(place.x - line.x + scene_sim.entrances[0].x, -high)
		high = 0.0
	elif has_shadow:
		_put(region, place + SHADOW_FALLS, along, down, Color(0.0, 0.0, 0.0, high / HIGHEST))
	_put(region, place, along, down, Color(tint, high / HIGHEST))


func _put(region: Rect2, middle: Vector2, along: Vector2, down: Vector2, tint: Color) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_points.append((middle + along * corner.x + down * corner.y) * tile_render_size)
		_uvs.append(region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5)))
		_colours.append(tint)


# A number from 0 to 1 that looks like chance but is always the same.
static func _chance(entrance: Entrance, number: int, which: int) -> float:
	return (hash(Vector3i(entrance.id * 97 + number, which, 11)) % 1009) / 1008.0
