# game/surface_view/obstacle_renderer.gd
# Draws the stones and twigs on the surface (DESIGN.md §10.1, §11.3), using
# game/surface_view/obstacle.gdshader. They never change, so all of them are one mesh,
# made once.
#
# To the sim each is the ground within `radius` of a straight line (Obstacle). Here a
# stone's edge wavers a little and a twig is slightly crooked, but never so much that an
# ant that keeps to that shape would seem to walk over one.
class_name ObstacleRenderer
extends Node2D

const OBSTACLE_SHADER := preload("res://game/surface_view/obstacle.gdshader")
# How the shader knows what is what (its COLOR.r).
const STONE := 0.0
const TWIG := 0.5
const SHADOW := 1.0
# How far apart the points on a stone's edge are, in tiles, and how far it wavers there
# at most: as a share of the stone's radius, and in tiles.
const EDGE_STEP := 0.4
const WAVER := 0.09
const MOST_WAVER := 0.16
# How many waves of which sort there are around the edge.
const WAVES: Array[int] = [2, 3, 5, 7]
# How long the straight pieces of a twig are, in tiles, how far they are out of line, how
# much thinner it is at its thin end, and how many points a round end has.
const TWIG_STEP := 1.6
const CROOKED := 0.5
const THIN_END := 0.72
const CAP_POINTS := 8
# Stubs where side branches have broken off: one every so many tiles, how long and how
# thick they are, in radii of the twig, and which way they point from it.
const STUB_EVERY := 5.0
const STUB_LENGTH := 2.6
const STUB_THICKNESS := 0.42
const STUB_TURN := 0.75
# How far a shadow falls, in tiles for every tile of height, and how much wider than the
# thing itself it is, to fade out. A stone is about as high as this share of its radius.
const SHADOW_FALL := Vector2(0.3, 0.42)
const SHADOW_SPREAD := 0.28
const STONE_HEIGHT := 0.6

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0

var _mesh := ArrayMesh.new()
var _points := PackedVector2Array()
var _out_from := PackedVector2Array()
var _colours := PackedColorArray()
var _triangles := PackedInt32Array()


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = OBSTACLE_SHADER


# Colours for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		material.set_shader_parameter(uniform_name, look[uniform_name])


func _ready() -> void:
	if scene_sim.obstacles.is_empty():
		return
	# All the shadows first, so that none falls on another thing.
	for is_shadow in [true, false]:
		for index in range(scene_sim.obstacles.size()):
			if scene_sim.obstacles[index].kind == Obstacle.Kind.STONE:
				_add_stone(scene_sim.obstacles[index], index, is_shadow)
			else:
				_add_twig(scene_sim.obstacles[index], index, is_shadow)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _out_from
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_INDEX] = _triangles
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _draw() -> void:
	if _mesh.get_surface_count() > 0:
		draw_mesh(_mesh, null)


# A stone is a band of triangles from its line out to its edge.
func _add_stone(stone: Obstacle, index: int, is_shadow: bool) -> void:
	var half := (stone.to - stone.from) / 2.0
	var middle := (stone.from + stone.to) / 2.0
	var across := half.normalized() if half != Vector2.ZERO else Vector2.RIGHT
	var spread := SHADOW_SPREAD if is_shadow else 0.0
	var off := SHADOW_FALL * stone.radius * STONE_HEIGHT if is_shadow else Vector2.ZERO
	var colour := Color(SHADOW if is_shadow else STONE, 0.0, _chance(index, 0))
	var most := minf(stone.radius * WAVER, MOST_WAVER)
	var count := maxi(ceili((TAU * stone.radius + half.length() * 4.0) / EDGE_STEP), 20)
	var first := _points.size()
	for i in range(count + 1):
		var turn := TAU * i / count
		var way := Vector2.from_angle(turn)
		# Of the line's two ends the one on this side.
		var from := middle + (half if way.dot(across) >= 0.0 else -half)
		var waver := 0.0
		for wave in range(WAVES.size()):
			waver += sin(turn * WAVES[wave] + _chance(index, wave + 1) * TAU) * most / WAVES.size()
		_add_point(from + off, Vector2.ZERO, colour)
		_add_point(from + off + way * (stone.radius + waver + spread), way, colour)
		if i > 0:
			_add_square(first + i * 2 - 2)


# A twig is a row of straight pieces, thinner toward one end, with round ends and a few
# stubs.
func _add_twig(twig: Obstacle, index: int, is_shadow: bool) -> void:
	var length := twig.from.distance_to(twig.to)
	var along := (twig.to - twig.from) / length
	var pieces := maxi(ceili(length / TWIG_STEP), 1)
	var middles := PackedVector2Array()
	for i in range(pieces + 1):
		# In line at both ends.
		var crooked := (_chance(index, 20 + i) - 0.5) * CROOKED * twig.radius if i > 0 and i < pieces else 0.0
		middles.append(twig.from + along * length * i / pieces + along.orthogonal() * crooked)
	var stubs := floori(length / STUB_EVERY)
	for i in range(stubs):
		var share := (i + 0.25 + 0.5 * _chance(index, 60 + i)) / stubs
		var base := twig.from + along * length * share
		var side := 1.0 if _chance(index, 80 + i) > 0.5 else -1.0
		var tip := base + along.rotated(side * STUB_TURN) * twig.radius * STUB_LENGTH
		_add_branch(PackedVector2Array([base, tip]), twig.radius * STUB_THICKNESS, index, is_shadow)
	_add_branch(middles, twig.radius, index, is_shadow)


# A piece of wood along these places.
func _add_branch(middles: PackedVector2Array, radius: float, index: int, is_shadow: bool) -> void:
	var spread := SHADOW_SPREAD * 0.6 if is_shadow else 0.0
	var off := SHADOW_FALL * radius * 1.4 if is_shadow else Vector2.ZERO
	var along := (middles[-1] - middles[0]).normalized()
	var colour := Color(SHADOW if is_shadow else TWIG, fposmod(along.angle(), PI) / PI, _chance(index, 0))
	var first := _points.size()
	for i in range(middles.size()):
		var thickness := lerpf(1.0, THIN_END, i / float(middles.size() - 1)) * radius + spread
		for side: float in [-1.0, 0.0, 1.0]:
			var out := along.orthogonal() * side
			_add_point(middles[i] + off + out * thickness, out, colour)
		if i > 0:
			_add_square(first + i * 3 - 3, 3)
			_add_square(first + i * 3 - 2, 3)
	for end in [[middles[0], -along, 1.0], [middles[-1], along, THIN_END]]:
		var start := _points.size()
		_add_point(end[0] + off, Vector2.ZERO, colour)
		for i in range(CAP_POINTS + 1):
			var way: Vector2 = end[1].rotated(PI * (i / float(CAP_POINTS) - 0.5))
			_add_point(end[0] + off + way * (radius * end[2] + spread), way, colour)
			if i > 0:
				_triangles.append_array([start, start + i, start + i + 1])


func _add_point(place: Vector2, out_from: Vector2, colour: Color) -> void:
	_points.append(place * tile_render_size)
	_out_from.append(out_from)
	_colours.append(colour)


# Two triangles between two pairs of points that follow each other, where the second pair
# comes `step` points after the first.
func _add_square(first: int, step := 2) -> void:
	_triangles.append_array([first, first + 1, first + step, first + 1, first + step + 1, first + step])


# A number from 0 to 1 that looks like chance but is always the same: presentation draws
# nothing at random (CLAUDE.md hard rule 3 keeps chance to the sim).
func _chance(index: int, which: int) -> float:
	return (hash(Vector2i(index, which)) % 1000) / 999.0
