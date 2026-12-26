# game/finds_renderer.gd
# Draws what ants find besides seeds (DESIGN.md §8.8, §11.3), with finds.gdshader: on the surface the
# dead insects and the sweet drops, each on a fallen leaf, and in the nest an insect that has been
# dragged in whole.
class_name FindsRenderer
extends Node2D

const FINDS_SHADER := preload("res://game/finds.gdshader")
# Half the length of the leaf that a drop lies on, in tiles.
const LEAF := 1.15
# The quads are so much larger than what is on them, for legs and wings that stick out, as shares of half
# its length ahead, and to the side.
const AROUND := Vector2(1.3, 1.16)
# How high an insect is, as a share of its width, for how far its shadow falls.
const HIGH := 0.34
const LEAF_HIGH := 0.12
# An insect from the side is drawn this much smaller, or it would not fit into a tunnel.
const INSIDE := 0.62
# A leaf with nothing on it any more: the wind lifts it and carries it off, so much faster every second,
# in tiles a second, turning so far round in a second, in radians, and after so many seconds it is gone.
const BLOWN := 2.6
const TUMBLES := 1.7
const GONE_AFTER := 5.0
# What each of them is for the shader.
const DROP := 3
const SHADOW := 0.5
const FROM_SIDE := 4
# The sap at the foot of a plant that has been cut is a few drops without a leaf (Cutting): where they lie, in tiles, and how large they are.
const SAP: Array[Vector3] = [Vector3(0.0, 0.0, 0.16), Vector3(0.24, 0.09, 0.1), Vector3(-0.2, 0.12, 0.085)]

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SceneSim
var tile_render_size: float = 0.0

# Where each insect was before the last tick and where it is now, by its id, as position and bearing:
# it is dragged along between them, or falls into the nest.
var _before: Dictionary[int, Vector3] = {}
var _now: Dictionary[int, Vector3] = {}
# Where there were drops before the last tick, and leaves without one: where they were, and since when,
# in seconds.
var _had_drops: Array[Vector2] = []
# For the sap of plants, and in which colour.
var sap_colour := Color.WHITE
var _sap := Node2D.new()
var _has_sap := false
var _leaves: Array[Vector3] = []
var _points := PackedVector2Array()
var _colours := PackedColorArray()
var _uvs := PackedVector2Array()


func _init() -> void:
	var skin := ShaderMaterial.new()
	skin.shader = FINDS_SHADER
	material = skin


func _ready() -> void:
	driver.ticked.connect(_look)
	_look()
	if scene_sim is SurfaceSim:
		add_child(_sap)
		_sap.draw.connect(_draw_sap)


func _look() -> void:
	_before = _now
	_now = {}
	if scene_sim is SurfaceSim:
		for insect in (scene_sim as SurfaceSim).insects:
			_now[insect.id] = Vector3(insect.position.x, insect.position.y, insect.bearing)
		var drops: Array[Vector2] = []
		for drop in (scene_sim as SurfaceSim).drops:
			if not drop.is_sap:
				drops.append(drop.position)
		for place in _had_drops:
			if not place in drops:
				_leaves.append(Vector3(place.x, place.y, 0.0))
		_had_drops = drops
	for body in scene_sim.remains:
		if body.of == Remains.Of.INSECT:
			_now[body.subject_id] = Vector3(body.position.x, body.position.y, 0.0)


func _process(delta: float) -> void:
	var passed := delta * driver.speed
	for i in range(_leaves.size()):
		_leaves[i].z += passed
	_leaves = _leaves.filter(func(leaf: Vector3) -> bool: return leaf.z < GONE_AFTER)
	queue_redraw()
	if scene_sim is SurfaceSim:
		var has_sap := (scene_sim as SurfaceSim).drops.any(func(drop: SurfaceSim.FoodSource) -> bool: return drop.is_sap)
		if has_sap or _has_sap:
			_has_sap = has_sap
			_sap.queue_redraw()


# Where an insect is drawn in this frame, and which way it lies.
func _drawn(insect_id: int, at: Vector2, bearing: float) -> Vector3:
	var now: Vector3 = _now.get(insect_id, Vector3(at.x, at.y, bearing))
	var before: Vector3 = _before.get(insect_id, now)
	var share := driver.blend()
	return Vector3(lerpf(before.x, now.x, share), lerpf(before.y, now.y, share), lerp_angle(before.z, now.z, share))


func _draw() -> void:
	_points.clear()
	_colours.clear()
	_uvs.clear()
	if scene_sim is SurfaceSim:
		var surface := scene_sim as SurfaceSim
		for i in range(surface.drops.size()):
			var drop := surface.drops[i]
			if drop.is_sap:
				continue
			_add_leaf(drop.position, clampf(drop.crumbs / float(maxi(driver.world.foods().drop_drinks, 1)), 0.0, 1.0), 0.0)
		for leaf in _leaves:
			_add_leaf(Vector2(leaf.x, leaf.y), 0.0, leaf.z)
		for insect in surface.insects:
			var at := _drawn(insect.id, insect.position, insect.bearing)
			_add(insect.kind, Vector2(at.x, at.y), at.z, insect.length() / 2.0, insect.pieces / float(insect.full), fposmod(insect.id * 0.618, 1.0),
				insect.width() * HIGH + surface.height_at(insect.position))
	else:
		for body in scene_sim.remains:
			if body.of == Remains.Of.INSECT and body.insect != null:
				var insect := body.insect
				var at := _drawn(body.subject_id, body.position, 0.0)
				_add(insect.kind + FROM_SIDE, Vector2(at.x, at.y), 0.0, insect.length() / 2.0 * INSIDE, body.crumbs / float(insect.full), fposmod(insect.id * 0.618, 1.0), 0.0)
	if not _points.is_empty():
		var corners := PackedInt32Array()
		for i in range(0, _points.size(), 4):
			corners.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, _points, _colours, _uvs)


# Drawn plainly, on a node of its own, because this one has a shader.
func _draw_sap() -> void:
	for drop in (scene_sim as SurfaceSim).drops:
		if not drop.is_sap:
			continue
		var full := sqrt(drop.crumbs / maxf(driver.world.cutting().sap, 1.0))
		for one in SAP:
			var at := (drop.position + Vector2(one.x, one.y)) * tile_render_size
			var radius := one.z * full * tile_render_size
			_sap.draw_circle(at + Vector2(0.25, 0.35) * radius, radius * 1.05, Color(0.0, 0.0, 0.0, 0.22), true, -1.0, true)
			_sap.draw_circle(at, radius, Color(sap_colour.darkened(0.12), 0.85), true, -1.0, true)
			_sap.draw_circle(at + Vector2(0.18, 0.22) * radius, radius * 0.6, Color(sap_colour.lightened(0.25), 0.75), true, -1.0, true)
			_sap.draw_circle(at - Vector2(0.34, 0.38) * radius, radius * 0.22, Color(1.0, 1.0, 1.0, 0.85), true, -1.0, true)


# A leaf, with a drop on it or without one. `blown` is for how long the wind has had it, in seconds.
func _add_leaf(at: Vector2, left: float, blown: float) -> void:
	var own := fposmod(at.x * 0.37 + at.y * 0.61, 1.0)
	var off := Vector2.from_angle((scene_sim as SurfaceSim).wind) * 0.5 * BLOWN * blown * blown
	_add(DROP, at + off, own * TAU + blown * blown * TUMBLES * 0.4, LEAF, left, own, LEAF_HIGH + minf(blown * 0.35, 0.9))


# One of them, and first its shadow if it is `high` up.
func _add(is_what: float, at: Vector2, bearing: float, half_length: float, left: float, own: float, high: float) -> void:
	for is_shadow: bool in ([true, false] if high > 0.0 else [false]):
		var middle := at + (ObstacleRenderer.SHADOW_FALL * high if is_shadow else Vector2.ZERO)
		var told := Color((is_what + (SHADOW if is_shadow else 0.0)) / 8.0, left, own, fposmod(bearing / TAU, 1.0))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var uv := corner * AROUND
			_points.append((middle + (uv * half_length).rotated(bearing)) * tile_render_size)
			_uvs.append(uv)
			_colours.append(told)
