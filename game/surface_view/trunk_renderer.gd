# game/surface_view/trunk_renderer.gd
# Draws the oak and the pine at the edges of the surface (Trunk, DESIGN.md §10.9, §11.3), using trunk.gdshader: the bark, the roots, and what
# there is under the leaves. A tree never changes, so each is one mesh, made once.
#
# The sim says how each root runs and how wide it is. How the bark goes up from the ground is made up here.
#
# While the view leans over (Leaning) the one in the north stands there as a wall of bark that goes up out of the picture, and the further away
# it is the paler. The one in the south would be in the way, and fades.
class_name TrunkRenderer
extends Node2D

const TRUNK_SHADER := preload("res://game/surface_view/trunk.gdshader")
const BARK: Array[Texture2D] = [preload("res://game/pictures/bark_oak.png"), preload("res://game/pictures/bark_pine.png")]
const NEEDLES := preload("res://game/pictures/needles.png")

# What the shader knows as what.
enum Part { WALL, ROOT, SHADOW, SHADE, NEEDLES }

# How far out from the middle of a root there are points, as shares of the way to its edge. And how far apart they are along the bark and
# along the edge of the shade, in tiles.
const ACROSS: Array[float] = [-1.0, -0.86, -0.5, 0.0, 0.5, 0.86, 1.0]
const ROUND := 0.7
const ROUND_SHADE := 3.0
# The bark from the ground up: how far from the trunk each ring is, in tiles, where that is on the bark, in tiles from the ground, how steep it
# is there, and how much light gets there. One looks along it from above, so further up it is seen shorter and shorter.
const RINGS: Array[Vector4] = [Vector4(2.5, 0.0, 0.1, 1.0), Vector4(1.7, 0.95, 0.3, 1.0), Vector4(0.9, 2.1, 0.5, 1.0), Vector4(0.2, 3.5, 0.72, 0.95), Vector4(-0.6, 5.9, 0.88, 0.8),
	Vector4(-1.6, 9.5, 0.95, 0.55), Vector4(-3.2, 16.0, 1.0, 0.27), Vector4(-6.0, 28.0, 1.0, 0.05), Vector4(-30.0, 60.0, 1.0, 0.0)]
# Seen from above there is bark only where that is on the map. From the side one sees all of the front.
const ALL_ROUND := 1.5
# A root comes out of the bark over so many tiles, and goes into the ground at its tip over so many.
const COMES_OUT := 2.2
const GOES_IN := 2.4
# How far its shadow falls, in tiles for every tile of height, and how much wider it is than the root.
const SPREADS := 0.3
# The oak loses its leaves in autumn, and gets them back in spring: how many it has, by how far the year has got.
const LEAVES: Array[Vector2] = [Vector2(0.0, 0.25), Vector2(0.4, 1.0), Vector2(2.2, 1.0), Vector2(2.9, 0.15), Vector2(4.0, 0.15)]

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var shadow_colour := Color.BLACK

var _skins: Array[ShaderMaterial] = []
# How the view has tipped, for trees that are put together later.
var _look := {}
var _shows := 0
var _seconds := 0.0


func _process(delta: float) -> void:
	if scene_sim.trunks.size() != _shows:
		_rebuild()
	if _skins.is_empty():
		return
	_seconds += delta * driver.speed if driver.speed <= 1 else delta
	var seasons := driver.world.seasons()
	for i in range(_skins.size()):
		_skins[i].set_shader_parameter("seconds", _seconds)
		_skins[i].set_shader_parameter("snow", seasons.snow)
		_skins[i].set_shader_parameter("leaves", _leaves(seasons.year) if scene_sim.trunks[i].kind == Trunk.Kind.OAK and seasons.is_on else 1.0)


# How the view has tipped (Tipping.relief), and while it leans over what there is beyond the horizon, how far it has leaned, and about which
# line, in pixels (Leaning).
func set_look(relief: Dictionary) -> void:
	_look = relief
	for skin in _skins:
		_take_look(skin)


func _take_look(skin: ShaderMaterial) -> void:
	for uniform_name: String in ["slant", "between", "haze", "leaned", "line_px"]:
		if _look.has(uniform_name):
			skin.set_shader_parameter(uniform_name, _look[uniform_name])


static func _leaves(year: float) -> float:
	for i in range(1, LEAVES.size()):
		if year <= LEAVES[i].x:
			return remap(year, LEAVES[i - 1].x, LEAVES[i].x, LEAVES[i - 1].y, LEAVES[i].y)
	return LEAVES[-1].y


func _rebuild() -> void:
	_shows = scene_sim.trunks.size()
	_skins.clear()
	for child in get_children():
		child.queue_free()
	for trunk in scene_sim.trunks:
		var skin := ShaderMaterial.new()
		skin.shader = TRUNK_SHADER
		skin.set_shader_parameter("bark", BARK[trunk.kind])
		skin.set_shader_parameter("needles", NEEDLES)
		skin.set_shader_parameter("shadow_colour", shadow_colour)
		skin.set_shader_parameter("root_high", Trunk.HIGH[trunk.kind])
		skin.set_shader_parameter("root_eased", Trunk.EASED)
		skin.set_shader_parameter("tile_px", tile_render_size)
		skin.set_shader_parameter("middle_px", trunk.middle * tile_render_size)
		skin.set_shader_parameter("radius_px", trunk.radius * tile_render_size)
		_take_look(skin)
		_skins.append(skin)
		var foot := _Foot.new()
		foot.material = skin
		foot.mesh = _Shape.new(trunk, scene_sim, tile_render_size).to_mesh()
		add_child(foot)


class _Foot:
	extends Node2D

	var mesh: ArrayMesh

	func _draw() -> void:
		# While the view leans over it is seen much higher up than it lies here.
		RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-1e5, -1e5, 2e5, 2e5))
		draw_mesh(mesh, null)


# Puts one tree together, the lowest things first.
class _Shape:
	var _trunk: Trunk
	var _surface: SurfaceSim
	var _tile: float
	var _points := PackedVector2Array()
	var _uvs := PackedVector2Array()
	var _told := PackedColorArray()
	var _triangles := PackedInt32Array()
	# How far round there is any bark on the map, to either side of where it comes furthest.
	var _side := 0.0

	func _init(trunk: Trunk, surface: SurfaceSim, tile: float) -> void:
		_trunk = trunk
		_surface = surface
		_tile = tile
		var from_edge := absf(trunk.middle.y - trunk.edge)
		_side = acos(clampf(from_edge / (trunk.radius + RINGS[0].x), 0.0, 1.0)) + 0.06

	func to_mesh() -> ArrayMesh:
		_add_ground(Part.SHADE)
		if _trunk.kind == Trunk.Kind.PINE:
			_add_ground(Part.NEEDLES)
		_add_shadow_of_wall()
		for root in _trunk.roots:
			_add_root(root, true)
		_add_wall()
		for root in _trunk.roots:
			_add_root(root, false)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_COLOR] = _told
		arrays[Mesh.ARRAY_INDEX] = _triangles
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	# Everything as far as its leaves reach.
	func _add_ground(part: Part) -> void:
		var reach := _trunk.radius + _surface.crown
		var side := acos(clampf(absf(_trunk.middle.y - _trunk.edge) / reach, 0.0, 1.0)) + 0.05
		var count := ceili(side * 2.0 * reach / ROUND_SHADE)
		var rings := ceili((_surface.crown + 2.0) / ROUND_SHADE)
		var first := _points.size()
		for i in range(count + 1):
			var way := _trunk.inward.rotated(lerpf(-side, side, i / float(count)))
			for ring in range(rings + 1):
				var place := _trunk.middle + way * lerpf(_trunk.radius - 2.0, reach, ring / float(rings))
				_add(place, place, Color(part / 5.0, 0.0, 0.0, _trunk.cover(place, _surface.crown)))
		_add_net(first, count, rings)

	# The light comes from the upper left, so a tree in the south throws its shadow off the map, and one in the north onto the ground.
	func _add_shadow_of_wall() -> void:
		var count := ceili(_side * 2.0 * _trunk.radius / ROUND)
		var first := _points.size()
		for i in range(count + 1):
			var way := _trunk.inward.rotated(lerpf(-_side, _side, i / float(count)))
			var falls := maxf(way.dot(ObstacleRenderer.SHADOW_FALL.normalized()), 0.0)
			for ring: Vector2 in [Vector2(1.6, 1.0), Vector2(2.6 + 1.2 * falls, 0.75), Vector2(3.2 + 3.4 * falls, 0.0)]:
				_add(_trunk.middle + way * (_trunk.radius + ring.x), Vector2.ZERO, Color(Part.SHADOW / 5.0, 0.0, 0.0, ring.y))
		_add_net(first, count, 2)

	func _add_wall() -> void:
		var count := ceili(ALL_ROUND * 2.0 * _trunk.radius / ROUND)
		var first := _points.size()
		for i in range(count + 1):
			var turn := lerpf(-ALL_ROUND, ALL_ROUND, i / float(count))
			var way := _trunk.inward.rotated(turn)
			# It bulges where a root goes out, and draws back between two of them.
			var bulge := _bulge(way)
			var up := fposmod((-way).angle() / TAU, 1.0)
			for ring in RINGS:
				var out := ring.x + (bulge * 1.5 - 0.5) * clampf(1.0 - absf(ring.x - 1.4) / 3.2, 0.0, 1.0)
				_add(_trunk.middle + way * (_trunk.radius + out), Vector2(ring.y, turn * _trunk.radius), Color(Part.WALL / 5.0, up, ring.z, ring.w))
		_add_net(first, count, RINGS.size() - 1)

	# How much of a root goes out from the bark in this direction, from 0 to 1.
	func _bulge(way: Vector2) -> float:
		var most := 0.0
		for root in _trunk.roots:
			var from := Vector2(root[0].x, root[0].y) - _trunk.middle
			if from.length() < _trunk.radius:
				var off := absf(way.angle_to(from)) * _trunk.radius / (root[0].z + 0.6)
				most = maxf(most, exp(-off * off))
		return most

	# A strip along it, or under it as its shadow.
	func _add_root(root: PackedVector3Array, is_shadow: bool) -> void:
		var first := _points.size()
		# A branch begins inside another root, and those of the trunk inside the bark.
		var long := (root.size() - 1) * Trunk.STEP
		for i in range(root.size()):
			var here := Vector2(root[i].x, root[i].y)
			var way := (Vector2(root[mini(i + 1, root.size() - 1)].x, root[mini(i + 1, root.size() - 1)].y) - Vector2(root[maxi(i - 1, 0)].x, root[maxi(i - 1, 0)].y)).normalized()
			var along := i * Trunk.STEP
			var out := clampf(along / COMES_OUT, 0.0, 1.0) * clampf((long - along) / GOES_IN, 0.0, 1.0)
			var half := root[i].z
			for share in ACROSS:
				if is_shadow:
					var off := ObstacleRenderer.SHADOW_FALL * Trunk.HIGH[_trunk.kind] * half * 1.1
					_add(here + off + way.orthogonal() * -share * (half + SPREADS), Vector2.ZERO, Color(Part.SHADOW / 5.0, 0.0, 0.0, out * (1.0 - smoothstep(0.55, 1.0, absf(share)))))
				else:
					_add(here + way.orthogonal() * -share * half, Vector2(along, share), Color(Part.ROOT / 5.0, fposmod(way.angle() / TAU, 1.0), half / 4.0, out))
		_add_net(first, root.size() - 1, ACROSS.size() - 1)

	func _add(place: Vector2, uv: Vector2, told: Color) -> void:
		_points.append(place * _tile)
		_uvs.append(uv)
		_told.append(told)

	# Two triangles in every mesh of a net of points that begins at `first`: so many meshes long, and so many across.
	func _add_net(first: int, long: int, across: int) -> void:
		for i in range(long):
			for k in range(across):
				var at := first + i * (across + 1) + k
				_triangles.append_array([at, at + 1, at + across + 1, at + 1, at + across + 2, at + across + 1])
