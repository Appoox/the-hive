# game/worm_renderer.gd
# Draws the worm in one scene, or as much of it as is there (DESIGN.md §9, §15.4): a
# wormsnake, pink and ringed, blunt at both ends. Its body slides along in the track of its
# head, winding from side to side, as snakes go. The more it is hurt the more bites are to be
# seen on it. There is no bar for that. What it has swallowed shows too: as a lump that goes
# down its body, and as a thicker belly.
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
# What it has just swallowed: how fast that goes down its body, in tiles a second, until it gets
# to the stomach, as a share of its length, how much thicker it is there, and how long the lump
# is, from its middle to its end, in tiles. A larva is the largest lump.
const LUMP_SPEED := 1.3
const STOMACH := 0.5
const LUMP := 0.42
const LUMP_LENGTH := 0.5
# And how much thicker its belly is once it has had its fill, and how far that goes, as a share
# of its length to both sides of the stomach.
const FULL := 0.2
const BELLY := 0.24
# How far its head darts at what it eats, measured in how thick it is, and how many places of its
# body come along. At the queen it darts as far as it has to.
const DARTS := 0.5
const NECK := 5
# An ant that it snaps is gone in the mouth after so many seconds.
const SNAP_TIME := 0.45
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
var larva_colour := Color.WHITE
var crumb_colour := Color.WHITE
var ant_colour := Color.BLACK
# How long an ant is, in tiles.
var ant_length := 0.0

# Its body as it was before the last tick and as it is now, by the number of the place, and
# how far its head has come, in tiles, both times.
var _before: Dictionary[int, Vector2] = {}
var _now: Dictionary[int, Vector2] = {}
var _come_before := 0.0
var _come := 0.0
var _head := Vector2.ZERO
var _worm_id := -1
var _was_sinking := false
# How far it is through with its mouthful, from 0 to 1, before the last tick and now. Below 0 if
# it has none.
var _bite_before := -1.0
var _bite := -1.0
# What it has eaten so far, in larvae, and the lumps in it: how far each has got, in tiles, and
# how large it is, a larva being 1.
var _eaten := 0.0
var _lumps: Array[Vector2] = []
# How long it still has to rest before it can snap again, as it was at the last look, whether it
# has just snapped, and the ant that it has got: where that was, in tiles, and how long ago, in
# seconds.
var _bite_rest := 0.0
var _has_snapped := false
var _snapped_from := Vector2.INF
var _snapped_for := 0.0
var _seconds := 0.0
var _head_shape := WormHead.new()
var _ant_shape := AntShape.new()
# The holes it has left: where (x, y), and for how much longer they show (z).
var _holes: Array[Vector3] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	driver.ticked.connect(_look)
	_head_shape.colour = colour
	_head_shape.edge_colour = edge_colour
	_head_shape.edge_width = EDGE_WIDTH
	_head_shape.larva_colour = larva_colour
	_head_shape.crumb_colour = crumb_colour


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
		_bite = -1.0
		_bite_rest = 0.0
		_eaten = 0.0
		_lumps.clear()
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
	_look_at_mouth(worm)


# What it is eating, and what has gone down since the last tick.
func _look_at_mouth(worm: Worm) -> void:
	_bite_before = _bite
	_bite = 1.0 - worm.swallowing / driver.world.raids().bite_time() if worm.state == Worm.State.EATING and worm.swallowing > 0.0 else -1.0
	if _bite < _bite_before:
		_bite_before = -1.0 if _bite < 0.0 else 0.0  # That is another one.
	if worm.eaten > _eaten:
		_lumps.append(Vector2(0.0, minf(worm.eaten - _eaten, 1.0)))
	_eaten = worm.eaten
	_has_snapped = worm.bite_rest > _bite_rest
	_bite_rest = worm.bite_rest


# An ant has died here, in tiles. If the worm has just snapped, that is the one that it got.
func show_death(place: Vector2) -> void:
	if _has_snapped:
		_has_snapped = false
		_snapped_from = place
		_snapped_for = 0.0


# Where a part of its body is drawn in this frame, in tiles: 0 is its head and 1 the end of its
# tail. Vector2.INF if that is not in this scene.
func drawn_place(along: float) -> Vector2:
	var number := roundi(along * (PLACES - 1))
	if not _now.has(number):
		return Vector2.INF
	return _before.get(number, _now[number]).lerp(_now[number], driver.blend())


func _process(delta: float) -> void:
	delta *= driver.speed  # In a pause everything holds still.
	_seconds += delta
	_snapped_for += delta
	for i in range(_lumps.size()):
		_lumps[i].x += LUMP_SPEED * delta
	for i in range(_holes.size()):
		_holes[i].z -= delta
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
		var along := number / float(PLACES - 1)
		radii.append(worm.radius * thickness(along) * _swollen(worm, along) * withered)
	var bite := _drawn_bite()
	var ahead := (middles[0] - middles[1]).normalized()
	if numbers[0] == 0 and bite >= 0.0:
		# Its head darts at what it eats, and the neck comes along.
		var dart := ahead * WormHead.dart(bite, DARTS) * worm.radius
		if is_in_nest and worm.prey == Worm.Prey.QUEEN:
			var queen := driver.world.nest.queen
			var to_her := queen.place - Vector2(signf(queen.place.x - middles[0].x) * Queen.LENGTH * 0.42, Queen.BODY_HEIGHT * 0.8) - middles[0]
			dart = to_her.normalized() * WormHead.dart(bite, maxf(to_her.length() / worm.radius - 0.7, 0.0)) * worm.radius
		for i in range(mini(NECK, middles.size())):
			middles[i] += dart * (1.0 - i / float(NECK))
	if numbers[0] == 0 and _snapped_for < SNAP_TIME and _snapped_from != Vector2.INF:
		_draw_snapped_ant(middles[0])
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
		if is_in_nest:
			_draw_profile(middles[0], ahead, bite, worm, skin)
		else:
			_draw_head(middles, sides, worm)


# How far it is through with its mouthful in this frame, from 0 to 1, or below 0.
func _drawn_bite() -> float:
	return -1.0 if _bite < 0.0 else lerpf(maxf(_bite_before, 0.0), _bite, driver.blend())


# How much thicker it is at a place along its body because of what it has eaten: by the lumps
# that are on their way down, and by what is in its stomach.
func _swollen(worm: Worm, along: float) -> float:
	var thicker := FULL * minf(worm.eaten / maxf(worm.meal, 0.1), 1.0) * maxf(1.0 - absf(along - STOMACH) / BELLY, 0.0)
	for lump in _lumps:
		var left := 1.0 - smoothstep(0.7, 1.0, lump.x / (STOMACH * worm.length))
		var away := (along * worm.length - lump.x) / LUMP_LENGTH
		thicker += LUMP * sqrt(lump.y) * left * maxf(1.0 - away * away, 0.0) * smoothstep(0.0, 0.4, lump.x)
	return 1.0 + thicker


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
			var side := sides[i].lerp(sides[i + 1], at - i).normalized()
			var half := lerpf(radii[i], radii[i + 1], at - i) * 0.95
			# In a tight bend rings run into each other on the inner side, so there they are shorter.
			var before := maxi(i - 1, 0)
			var after := mini(i + 2, middles.size() - 1)
			var bend := sides[before].angle_to(sides[after]) / maxf(middles[before].distance_to(middles[after]), 0.01)
			var inner := minf(half, 0.75 / maxf(absf(bend), 0.01))
			draw_line((place + side * (inner if bend > 0.0 else half)) * tile_render_size, (place - side * (half if bend > 0.0 else inner)) * tile_render_size,
				Color(edge_colour, 0.42), 0.03 * tile_render_size, true)
		along += RING_EVERY


func _draw_bites(middles: PackedVector2Array, sides: PackedVector2Array, numbers: PackedInt32Array, radii: PackedFloat32Array, worm: Worm) -> void:
	var count := ceili((1.0 - maxf(worm.health, 0.0) / worm.full_health) * BITES.size())
	for bite: Vector2 in BITES.slice(0, count):
		var i := roundi(bite.x * (PLACES - 1)) - numbers[0]
		if i >= 0 and i < middles.size():
			draw_circle((middles[i] + sides[i] * radii[i] * bite.y) * tile_render_size, 0.075 * tile_render_size, bite_colour, true, -1.0, true)


# Its head in the nest, from the side: with a jaw, and with what it is eating.
func _draw_profile(place: Vector2, ahead: Vector2, bite: float, worm: Worm, skin: Color) -> void:
	# The jaw is on the side of the ground that it is on.
	var down := ahead.orthogonal()
	if down.dot(-worm.head.display_normal) < 0.0:
		down = -down
	var food := WormHead.Food.NONE
	var larva_size := 0.0
	if worm.state == Worm.State.EATING and worm.prey == Worm.Prey.LARVA and worm.larva != null:
		food = WormHead.Food.LARVA
		larva_size = lerpf(BroodRenderer.SMALLEST, BroodRenderer.LARGEST, driver.world.colony.growth_share(worm.larva)) / worm.radius
	elif worm.state == Worm.State.EATING and worm.prey == Worm.Prey.STORE:
		food = WormHead.Food.CRUMBS
	_head_shape.colour = skin
	if bite < 0.0 and _snapped_for < SNAP_TIME:
		bite = _snapped_for / SNAP_TIME / WormHead.STROKES  # One quick stroke.
	var floor_y := driver.world.nest.floor_below(place).y
	_head_shape.draw(self, place * tile_render_size, worm.radius * tile_render_size, ahead, down, bite, food, larva_size, floor_y * tile_render_size, tile_render_size, _seconds)


# And on the surface, from above: the snout, with two tiny eyes that see next to nothing.
func _draw_head(middles: PackedVector2Array, sides: PackedVector2Array, worm: Worm) -> void:
	var way := (middles[0] - middles[1]).normalized()
	for side: float in [1.0, -1.0]:
		draw_circle((middles[0] + sides[0] * side * worm.radius * 0.34 - way * worm.radius * 0.1) * tile_render_size, 0.032 * tile_render_size, edge_colour, true, -1.0, true)


# The ant that it has snapped goes into its mouth, and gets smaller on the way. Its head is
# drawn over it.
func _draw_snapped_ant(mouth: Vector2) -> void:
	var share := _snapped_for / SNAP_TIME
	var is_from_above := scene_sim.id == SceneSim.SceneId.SURFACE
	var zoom := get_canvas_transform().get_scale().x
	_ant_shape.length_px = ant_length * tile_render_size * zoom
	_ant_shape.begin_frame()
	var size := (1.0 - share * 0.6) / zoom
	draw_set_transform(_snapped_from.lerp(mouth, smoothstep(0.0, 1.0, share)) * tile_render_size, (_snapped_from - mouth).angle() + sin(share * 20.0) * 0.3, Vector2(size, size))
	draw_mesh(_ant_shape.mesh(AntShape.look(is_from_above, false, AntShape.Pose.REST, 0)), null, Transform2D.IDENTITY, ant_colour)
	draw_set_transform_matrix(Transform2D.IDENTITY)
