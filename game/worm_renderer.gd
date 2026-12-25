# game/worm_renderer.gd
# Draws the worm in one scene, or as much of it as is there (DESIGN.md §9, §15.4): a
# wormsnake, pink and ringed, blunt at both ends. Its body slides along in the track of its
# head, winding from side to side, as snakes go. The more it is hurt the more bites are to be
# seen on it. There is no bar for that.
class_name WormRenderer
extends Node2D

# In how many places its body is looked up in the sim.
const PLACES := 26
# How thick it is along its body, as a share of the thickest: at its snout, behind the head,
# and at its tail.
const SNOUT := 0.62
const TAIL := 0.38
# How far it winds to each side, in tiles, in the nest and outside, and how long a winding is.
const WIND_IN_NEST := 0.05
const WIND_OUTSIDE := 0.24
const WINDING := 2.6
# The rings: one after every so many tiles.
const RING_EVERY := 0.3
# Where it comes out of the ground and goes back in it leaves a hole for so many seconds, so
# large in tiles.
const HOLE_FOR := 25.0
const HOLE_RADIUS := 0.62
# How long a dead one takes to wither away at the end, in seconds.
const FADES_FOR := 3.0
# How often its middle line is evened out, how wide its edge is, in tiles, and how many discs
# there are for every place along its body.
const SMOOTHINGS := 3
const EDGE_WIDTH := 0.035
const DISCS_BETWEEN := 2
# Where the bites show, as places along its body and across it. As many as it is hurt.
const BITES: Array[Vector2] = [Vector2(0.3, 0.3), Vector2(0.55, -0.4), Vector2(0.2, -0.2), Vector2(0.68, 0.35), Vector2(0.42, 0.1),
	Vector2(0.78, -0.1), Vector2(0.12, 0.35), Vector2(0.48, -0.6), Vector2(0.62, 0.0), Vector2(0.35, -0.5)]

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SceneSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var colour := Color.WHITE
var edge_colour := Color.BLACK
var belly_colour := Color.WHITE
var bite_colour := Color.BLACK
var hole_colour := Color.BLACK
var soil_colour := Color.WHITE

# Its body as it was before the last tick and as it is now, by the number of the place, and
# how far its head has come, in tiles, both times.
var _before: Dictionary[int, Vector2] = {}
var _now: Dictionary[int, Vector2] = {}
var _come_before := 0.0
var _come := 0.0
var _head := Vector2.ZERO
var _worm_id := -1
var _was_sinking := false
# The holes it has left: where (x, y), and for how much longer they show (z).
var _holes: Array[Vector3] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	driver.ticked.connect(_look)


# Notes down where it is, after every tick.
func _look() -> void:
	_before = _now
	_come_before = _come
	_now = {}
	var worm := driver.world.raids().worm
	if worm == null:
		_worm_id = -1
		return
	var is_outside := scene_sim.id == SceneSim.SceneId.SURFACE
	if worm.id != _worm_id:
		_worm_id = worm.id
		_before = {}
		_head = worm.mouth()
		_was_sinking = false
		if is_outside:
			_holes.append(Vector3(_head.x, _head.y, HOLE_FOR))
	if is_outside and worm.state == Worm.State.SINKING and not _was_sinking:
		_holes.append(Vector3(worm.head.position.x, worm.head.position.y, HOLE_FOR))
	_was_sinking = worm.state == Worm.State.SINKING
	# Through an entrance it jumps from one scene's places to the other's.
	var step := worm.mouth().distance_to(_head)
	_come += step if step < 2.0 else 0.0
	_head = worm.mouth()
	for place in worm.body(scene_sim.id, PLACES):
		_now[int(place.z)] = Vector2(place.x, place.y)


# Where a part of its body is drawn in this frame, in tiles: 0 is its head and 1 the end of its
# tail. Vector2.INF if that is not in this scene.
func drawn_place(along: float) -> Vector2:
	var number := roundi(along * (PLACES - 1))
	if not _now.has(number):
		return Vector2.INF
	return _before.get(number, _now[number]).lerp(_now[number], driver.blend())


func _process(delta: float) -> void:
	for i in range(_holes.size()):
		_holes[i].z -= delta if driver.speed > 0 else 0.0
	_holes = _holes.filter(func(hole: Vector3) -> bool: return hole.z > 0.0)
	if not _now.is_empty() or not _before.is_empty() or not _holes.is_empty():
		queue_redraw()


func _draw() -> void:
	for hole in _holes:
		_draw_hole(Vector2(hole.x, hole.y), minf(hole.z / 5.0, 1.0))
	var worm := driver.world.raids().worm
	if worm == null or _now.size() < 2:
		return
	_draw_worm(worm)


func _draw_hole(place: Vector2, opacity: float) -> void:
	var middle := place * tile_render_size
	for i in range(14):
		var way := Vector2.from_angle(TAU * i / 14.0 + 0.3 * sin(i * 2.4))
		var crumb := middle + way * HOLE_RADIUS * (1.05 + 0.18 * sin(i * 5.1)) * tile_render_size
		draw_circle(crumb, (0.15 + 0.05 * sin(i * 3.3)) * tile_render_size, Color(soil_colour, opacity), true, -1.0, true)
	draw_circle(middle, HOLE_RADIUS * tile_render_size, Color(hole_colour, opacity), true, -1.0, true)


func _draw_worm(worm: Worm) -> void:
	var share := driver.blend()
	var come := lerpf(_come_before, _come, share)
	var spacing := worm.length / (PLACES - 1)
	var is_in_nest := scene_sim.id == SceneSim.SceneId.NEST
	# Its middle line, from the head to the tail, as far as it is here.
	var middles := PackedVector2Array()
	var numbers := PackedInt32Array()
	for number in range(PLACES):
		if not _now.has(number):
			if not middles.is_empty():
				break  # The rest is in the other scene.
			continue
		var place: Vector2 = _now[number]
		if _before.has(number):
			place = _before[number].lerp(place, share)
		middles.append(place)
		numbers.append(number)
	if middles.size() < 2:
		return
	# Where its head has turned a corner its body goes round in a curve.
	for i in range(SMOOTHINGS):
		var rough := middles.duplicate()
		for k in range(1, middles.size() - 1):
			middles[k] = (rough[k - 1] + rough[k] * 2.0 + rough[k + 1]) / 4.0
	var sides := PackedVector2Array()
	for i in range(middles.size()):
		var along := (middles[maxi(i - 1, 0)] - middles[mini(i + 1, middles.size() - 1)]).normalized()
		sides.append(along.orthogonal())
	if worm.state != Worm.State.DEAD:
		for i in range(middles.size()):
			# The windings lie still on the ground, and the body slides along them.
			var wind := (WIND_IN_NEST if is_in_nest else WIND_OUTSIDE) * minf(numbers[i] / 4.0, 1.0)
			middles[i] += sides[i] * sin((come - numbers[i] * spacing) / WINDING * TAU) * wind

	var grey := 0.0
	var withered := 1.0
	if worm.state == Worm.State.DEAD:
		grey = minf(worm.dead_for / 2.0, 1.0)
		withered = clampf((Raids.LIES_FOR - worm.dead_for) / FADES_FOR, 0.0, 1.0)
	var skin := colour.lerp(Color(0.5, 0.47, 0.44), grey * 0.8)
	var radii := PackedFloat32Array()
	for number in numbers:
		radii.append(worm.radius * thickness(number / float(PLACES - 1)) * withered)
	# Discs that overlap, first the edge and then the skin. So it can lie as close to itself
	# as it likes, in the tightest bend.
	for pass_colour: Color in [edge_colour, skin]:
		var wider := EDGE_WIDTH if pass_colour == edge_colour else 0.0
		for i in range(middles.size() - 1, -1, -1):
			for k in range(DISCS_BETWEEN if i > 0 else 1):
				var share_back := k / float(DISCS_BETWEEN)
				var middle := middles[i].lerp(middles[maxi(i - 1, 0)], share_back)
				draw_circle(middle * tile_render_size, (lerpf(radii[i], radii[maxi(i - 1, 0)], share_back) + wider) * tile_render_size, pass_colour, true, -1.0, true)
	_draw_rings(middles, sides, numbers, radii, worm)
	# Paler along its back, where the light falls.
	var back := PackedVector2Array()
	for i in range(middles.size()):
		back.append((middles[i] + sides[i] * radii[i] * 0.35) * tile_render_size)
	draw_polyline(back, Color(belly_colour, 0.45), worm.radius * 0.3 * withered * tile_render_size, true)
	_draw_bites(middles, sides, numbers, radii, worm)
	if numbers[0] == 0 and withered >= 1.0:
		_draw_head(middles, sides, worm)


# How thick it is at a place along its body, 0 being its snout and 1 the end of its tail.
static func thickness(along: float) -> float:
	if along < 0.08:
		return lerpf(SNOUT, 1.0, sqrt(along / 0.08))
	return 1.0 if along < 0.6 else lerpf(1.0, TAIL, pow((along - 0.6) / 0.4, 1.5))


func _draw_rings(middles: PackedVector2Array, sides: PackedVector2Array, numbers: PackedInt32Array, radii: PackedFloat32Array, worm: Worm) -> void:
	var spacing := worm.length / (PLACES - 1)
	var along := RING_EVERY * 1.5
	while along < worm.length - RING_EVERY:
		var at := along / spacing - numbers[0]
		var i := floori(at)
		if i >= 0 and i < middles.size() - 1:
			var place := middles[i].lerp(middles[i + 1], at - i)
			var side := sides[i].lerp(sides[i + 1], at - i).normalized() * lerpf(radii[i], radii[i + 1], at - i) * 0.95
			draw_line((place + side) * tile_render_size, (place - side) * tile_render_size, Color(edge_colour, 0.42), 0.03 * tile_render_size, true)
		along += RING_EVERY


func _draw_bites(middles: PackedVector2Array, sides: PackedVector2Array, numbers: PackedInt32Array, radii: PackedFloat32Array, worm: Worm) -> void:
	var count := ceili((1.0 - maxf(worm.health, 0.0) / worm.full_health) * BITES.size())
	for bite: Vector2 in BITES.slice(0, count):
		var i := roundi(bite.x * (PLACES - 1)) - numbers[0]
		if i >= 0 and i < middles.size():
			draw_circle((middles[i] + sides[i] * radii[i] * bite.y) * tile_render_size, 0.075 * tile_render_size, bite_colour, true, -1.0, true)


# The snout, with two tiny eyes that see next to nothing, and its mouth, open when it eats.
func _draw_head(middles: PackedVector2Array, sides: PackedVector2Array, worm: Worm) -> void:
	var way := (middles[0] - middles[1]).normalized()
	var front := middles[0] + way * worm.radius * SNOUT * 0.55
	for side: float in [1.0, -1.0]:
		draw_circle((middles[0] + sides[0] * side * worm.radius * 0.34 - way * worm.radius * 0.1) * tile_render_size, 0.032 * tile_render_size, edge_colour, true, -1.0, true)
	if worm.swallowing <= 0.0 or worm.state == Worm.State.DEAD:
		return
	if worm.state == Worm.State.EATING and worm.prey == Worm.Prey.LARVA:
		draw_circle((front + way * worm.radius * 0.35) * tile_render_size, worm.radius * 0.42 * tile_render_size, Color(0.95, 0.91, 0.8), true, -1.0, true)
	var gape := absf(sin(worm.swallowing * 9.0)) * 0.6 + 0.4
	draw_circle(front * tile_render_size, worm.radius * 0.36 * gape * tile_render_size, edge_colour.darkened(0.4), true, -1.0, true)
