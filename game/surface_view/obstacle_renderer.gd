# game/surface_view/obstacle_renderer.gd
# Draws the stones and twigs on the surface (DESIGN.md §10.1, §11.3), using
# game/surface_view/obstacle.gdshader. They hardly ever change, so all of them are one mesh,
# made once (rebuild).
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
const GREEN_STEM := 0.375  # And everything between that and a twig is a stem that dries (Cutting).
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
# How far out from its middle line a stone or a twig has points, as shares of the way to its edge, so that its
# back is round while the view tips over. And what counts as 1 for how high a point is (obstacle.gdshader).
const RINGS: Array[float] = [0.0, 0.45, 0.75, 0.93, 1.0]
const SHADOW_RINGS: Array[float] = [0.0, 1.0]
const ACROSS: Array[float] = [-1.0, -0.8, 0.0, 0.8, 1.0]
const HIGHEST := 4.0

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# There is a second one of these over the worm. That has the driver, and draws nothing but the stem that holds the worm down (Cutting), if any.
var driver: WorldDriver
var _over: Obstacle
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0

var _mesh := ArrayMesh.new()
# For which changes of the obstacles that is.
var _shows := 0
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
	material.set_shader_parameter("tile_px", tile_render_size)
	rebuild()


# Makes the mesh anew, after something has come, gone or moved.
func rebuild() -> void:
	_mesh.clear_surfaces()
	_points.clear()
	_out_from.clear()
	_colours.clear()
	_triangles.clear()
	queue_redraw()
	if scene_sim.obstacles.is_empty() or (driver != null and _over == null):
		return
	# All the shadows first, so that none falls on another thing.
	for is_shadow in [true, false]:
		for index in range(scene_sim.obstacles.size()):
			if driver != null and scene_sim.obstacles[index] != _over:
				continue
			if scene_sim.obstacles[index].kind == Obstacle.Kind.STONE:
				_add_stone(scene_sim.obstacles[index], index, is_shadow)
			else:
				_add_twig(scene_sim.obstacles[index], index, is_shadow)
	if _points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _out_from
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_INDEX] = _triangles
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _process(_delta: float) -> void:
	if driver != null:
		var worm := driver.kin.with_worm().raids().worm
		var over := worm.pinned_by if worm != null else null
		if over == _over:
			return
		_over = over
		rebuild()
	elif scene_sim.obstacle_changes != _shows:
		_shows = scene_sim.obstacle_changes
		rebuild()


func _draw() -> void:
	if _mesh.get_surface_count() > 0:
		draw_mesh(_mesh, null)


# A stone is rings of triangles from its line out to its edge. Those on its far side come first, so that its near
# side hides them when it is seen aslant.
func _add_stone(stone: Obstacle, index: int, is_shadow: bool) -> void:
	var half := (stone.to - stone.from) / 2.0
	var middle := (stone.from + stone.to) / 2.0
	var across := half.normalized() if half != Vector2.ZERO else Vector2.RIGHT
	var spread := SHADOW_SPREAD if is_shadow else 0.0
	var off := SHADOW_FALL * stone.radius * STONE_HEIGHT if is_shadow else Vector2.ZERO
	var colour := Color(SHADOW if is_shadow else STONE, 0.0, _chance(index, 0))
	var most := minf(stone.radius * WAVER, MOST_WAVER)
	var count := maxi(ceili((TAU * stone.radius + half.length() * 4.0) / EDGE_STEP), 20)
	var rings := SHADOW_RINGS if is_shadow else RINGS
	var first := _points.size()
	for i in range(count + 1):
		# From the north round to the north.
		var turn := TAU * i / count - PI / 2.0
		var way := Vector2.from_angle(turn)
		# Of the line's two ends the one on this side.
		var from := middle + (half if way.dot(across) >= 0.0 else -half)
		var waver := 0.0
		for wave in range(WAVES.size()):
			waver += sin(turn * WAVES[wave] + _chance(index, wave + 1) * TAU) * most / WAVES.size()
		for ring in rings:
			var high := 0.0 if is_shadow else stone.height_at(from + way * stone.radius * ring)
			_add_point(from + off + way * (stone.radius + waver + spread) * ring, way * ring, Color(colour, high / HIGHEST))
	# From the outside in on its far side, which is hidden behind its top, and from the inside out on the near one.
	var order: Array[int] = []
	for i in range(1, count + 1):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - (count + 1) / 2.0) > absf(b - (count + 1) / 2.0))
	for i in order:
		var is_far := absf(i - (count + 1) / 2.0) > count / 4.0
		for ring in range(rings.size() - 1):
			_add_square(first + (i - 1) * rings.size() + (rings.size() - 2 - ring if is_far else ring), rings.size())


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
	var stubs := floori(length / STUB_EVERY) if not twig.is_green else 0
	for i in range(stubs):
		var share := (i + 0.25 + 0.5 * _chance(index, 60 + i)) / stubs
		var base := twig.from + along * length * share
		var side := 1.0 if _chance(index, 80 + i) > 0.5 else -1.0
		var tip := base + along.rotated(side * STUB_TURN) * twig.radius * STUB_LENGTH
		_add_branch(PackedVector2Array([base, tip]), twig.radius * STUB_THICKNESS, index, is_shadow)
	var is_what := TWIG
	if twig.is_green:
		# It is dry when half of its time is over.
		is_what = lerpf(TWIG, GREEN_STEM, clampf(twig.left / twig.lasts * 2.0 - 1.0, 0.0, 1.0) if twig.lasts > 0.0 else 1.0)
	_add_branch(middles, twig.radius, index, is_shadow, is_what)


# A piece of wood along these places.
func _add_branch(middles: PackedVector2Array, radius: float, index: int, is_shadow: bool, is_what := TWIG) -> void:
	var spread := SHADOW_SPREAD * 0.6 if is_shadow else 0.0
	var off := SHADOW_FALL * radius * 1.4 if is_shadow else Vector2.ZERO
	var along := (middles[-1] - middles[0]).normalized()
	var colour := Color(SHADOW if is_shadow else is_what, fposmod(along.angle(), PI) / PI, _chance(index, 0))
	var first := _points.size()
	for i in range(middles.size()):
		var thickness := lerpf(1.0, THIN_END, i / float(middles.size() - 1)) * radius + spread
		for side in ACROSS:
			# The far side first.
			var out := along.orthogonal() * side * (1.0 if along.orthogonal().y > 0.0 else -1.0)
			_add_point(middles[i] + off + out * thickness, out, Color(colour, 0.0 if is_shadow else _round(absf(side)) * thickness / HIGHEST))
	for across in range(ACROSS.size() - 1):
		for i in range(1, middles.size()):
			_add_square(first + (i - 1) * ACROSS.size() + across, ACROSS.size())
	for end in [[middles[0], -along, 1.0], [middles[-1], along, THIN_END]]:
		var start := _points.size()
		_add_point(end[0] + off, Vector2.ZERO, Color(colour, 0.0 if is_shadow else _round(0.0) * radius * end[2] / HIGHEST))
		for i in range(CAP_POINTS + 1):
			var way: Vector2 = end[1].rotated(PI * (i / float(CAP_POINTS) - 0.5))
			_add_point(end[0] + off + way * (radius * end[2] + spread), way, Color(colour, 0.0))
			if i > 0:
				_triangles.append_array([start, start + i, start + i + 1])


# How high the back of a twig is so far out from its middle, as a share of its radius (Obstacle.height_at).
static func _round(out: float) -> float:
	var up := sqrt(maxf(1.0 - out * out, 0.0))
	var eased := Obstacle.EDGE_EASED[Obstacle.Kind.TWIG]
	return Obstacle.STEEPNESS[Obstacle.Kind.TWIG] * (up - eased * log((up + eased) / eased))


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
