# game/worm_renderer.gd
# Draws the worm in one scene, or as much of it as is there (DESIGN.md §9, §11.3): a wormsnake,
# pink, with smooth shiny scales, blunt at both ends. The more it is hurt the more bites are to
# be seen on it. There is no bar for that. What it has swallowed shows too: as a lump that goes
# down its body, and as a thicker belly.
#
# The sim only knows where its head has been. How it crawls is made up from that, as snakes do
# it. Outside it winds from side to side: the windings lie still on the ground, and its body
# slides along them. In a tunnel it presses bends of its body against the walls, pushes its
# front ahead, and pulls the rest after it, by turns. When soldiers bite it, it writhes.
#
# Its body is one band of triangles, and game/worm.gdshader gives that its skin. What lies under
# it, such as its open mouth, and over it, such as its eye, is drawn by nodes of their own.
class_name WormRenderer
extends Node2D

const BODY_SHADER := preload("res://game/worm.gdshader")
# In how many places its body is looked up in the sim, and how many pieces each gap between two
# of them is drawn in.
const PLACES := 34
const PIECES := 3
# How thick it is along its body, as a share of the thickest: at its snout and at its tail, and
# how long both take to get there, measured in how thick it is. Real ones are nearly as thick at
# the ends as in the middle.
const SNOUT := 0.8
const SNOUT_LENGTH := 0.75
const NECK_LENGTH := 2.4
const TAIL := 0.6
# So much of its head is ahead of the place that the sim has for it, measured in the same way.
const AHEAD := 0.55
# OUTSIDE. How far it winds to each side, in tiles, and how long a winding is, both for a worm of
# this length. Its head goes straight, and the windings begin behind it, after so many tiles.
const WINDS := 0.36
const WINDING := 2.7
const WINDS_AT_LENGTH := 5.0
const HEAD_IS_STEADY := 1.3
# IN A TUNNEL. After so many tiles it goes through the same movements again. How much of that
# goes in one push, as a share: at 0 it would glide along evenly. How long a bend is, how far it
# goes at most, and what is left between it and the wall, all in tiles. A passage is a tunnel if
# there is a wall across from it within so many tiles.
const PUSH_EVERY := 1.25
const PUSHES := 0.62
const BEND_LENGTH := 2.3
const BENDS := 0.5
const TUNNEL := 1.45
const TUNNEL_WIDTH := 1.25
# WRITHING, when it is bitten: how far, in tiles, how fast, in radians a second, and how close
# the waves are, in radians a tile. In the nest there is less room for it. How fast it begins and
# ends, for each second.
const WRITHES := 0.24
const WRITHES_IN_NEST := 0.08
const WRITHE_RATE := 7.5
const WRITHE_WAVES := 2.3
const WRITHE_STARTS := 4.0
# Its head sways as it feels its way: how far to the side, in tiles, and how fast.
const SWAYS := 0.05
const SWAY_RATE := 1.9
# Its tongue flicks out so often in a second, for so much of that time.
const FLICKS := 0.42
const FLICK_SHARE := 0.2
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
const NECK := 6
# An ant that it snaps is gone in the mouth after so many seconds.
const SNAP_TIME := 0.45
# For how long a dead one still twitches, in seconds. As it is carried off crumb by crumb it gets
# thinner, down to this share.
const TWITCHES_FOR := 2.5
const LEFT_THIN := 0.4
# DIGGING. The ground cracks open ahead of it: so many cracks, so long and spread so far to both
# sides, in tiles and radians. And so many lumps come loose and fall, each for so many seconds and
# from so far around its snout, in tiles.
const CRACKS := 6
const CRACK_LENGTH := Vector2(0.45, 1.15)
const CRACKS_SPREAD := 1.25
const CRACK_WIDTH := 0.05
const LOOSE_LUMPS := 11
const LUMP_FALLS_FOR := 0.65
const LUMPS_FROM := 0.75
const LUMP_SIZE := Vector2(0.05, 0.12)
# How often its middle line is evened out.
const SMOOTHINGS := 10
const EDGE_WIDTH := 0.035
# One that is about to starve is this thin, as a share, and has so much of the colour of a dead one.
const HUNGRY_THIN := 0.66
const HUNGRY_PALE := 0.45
# Over so many places to either side its shadow is evened out.
const SHADOW_EASED := 7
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
var shadow_colour := Color(0.0, 0.0, 0.0, 0.3)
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
# On which side of its way the wall is that it crawls along, 1 or -1, and since how many tiles
# it has come: the latest last. And how far each place of its body could bend away from that
# wall, in tiles, on the side where the other one is. 0 where there is none.
var _walls: Array[Vector2] = []
var _room: PackedFloat32Array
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
# How much it writhes, from 0 to 1.
var _writhing := 0.0
var _seconds := 0.0
var _head_shape := WormHead.new()
var _ant_shape := AntShape.new()
# The holes it has left: where (x, y), and for how much longer they show (z).
var _holes: Array[Vector3] = []
# Its body as drawn in this frame, from the head to the tail: the middle line in tiles, which
# way its side is, how thick it is there, and how far from its head, both in tiles. Empty if
# none of it is here.
var _middles := PackedVector2Array()
var _sides := PackedVector2Array()
var _radii := PackedFloat32Array()
var _away := PackedFloat32Array()
var _has_head := false
var _under := Node2D.new()
var _body := Node2D.new()
var _front := Node2D.new()
var _skin := ShaderMaterial.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	driver.ticked.connect(_look)
	_room.resize(PLACES)
	_skin.shader = BODY_SHADER
	_skin.set_shader_parameter("back_colour", colour)
	_skin.set_shader_parameter("belly_colour", belly_colour)
	_skin.set_shader_parameter("edge_colour", edge_colour)
	_skin.set_shader_parameter("is_from_above", scene_sim.id == SceneSim.SceneId.SURFACE)
	_under.draw.connect(_draw_under)
	add_child(_under)
	_body.material = _skin
	_body.draw.connect(_draw_body)
	add_child(_body)
	_front.draw.connect(_draw_front)
	add_child(_front)
	_head_shape.colour = belly_colour.lerp(colour, 0.45)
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
		_walls.clear()
		_writhing = 0.0
		if is_outside:
			_holes.append(Vector3(_head.x, _head.y, HOLE_FOR))
	if is_outside and worm.state == Worm.State.SINKING and not _was_sinking:
		_holes.append(Vector3(worm.head.position.x, worm.head.position.y, HOLE_FOR))
	_was_sinking = worm.state == Worm.State.SINKING
	# Through an entrance it jumps from one scene's places to the other's.
	var step := worm.mouth() - _head
	if step.length() < 2.0:
		_come += step.length()
	_head = worm.mouth()
	for place in worm.body(scene_sim.id, PLACES):
		_now[int(place.z)] = Vector2(place.x, place.y)
	if not is_outside:
		_feel_walls(worm, step)
	_look_at_mouth(worm)


# Which wall its head crawls along, and where on its body there is room for a bend.
func _feel_walls(worm: Worm, step: Vector2) -> void:
	if worm.head.scene_id == scene_sim.id and step.length() > 0.01:
		var side := signf(step.cross(-worm.head.display_normal))
		if side != 0.0 and (_walls.is_empty() or _walls[-1].x != side):
			_walls.append(Vector2(side, _come))
	var spacing := worm.length / (PLACES - 1)
	var free := minf(TUNNEL_WIDTH - worm.radius * 2.0 - 0.06, BENDS)
	for number in range(PLACES):
		_room[number] = 0.0
		if free <= 0.0 or not (_now.has(number) and _now.has(number + 1)):
			continue
		var away := (_now[number] - _now[number + 1]).normalized().orthogonal() * _wall_at(_come - number * spacing)
		var terrain := driver.world.nest.terrain
		if terrain.is_solid(terrain.cell_at(_now[number] + away * (TUNNEL - worm.radius))):
			_room[number] = free


# On which side of its way the wall was at this point of it.
func _wall_at(come: float) -> float:
	for i in range(_walls.size() - 1, -1, -1):
		if _walls[i].y <= come or i == 0:
			return _walls[i].x
	return 1.0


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
	var worm := driver.world.raids().worm
	var was_here := not _middles.is_empty()
	if worm != null:
		_writhing = move_toward(_writhing, 1.0 if worm.is_fighting else 0.0, WRITHE_STARTS * delta)
		_bend_body(worm)
	else:
		_middles.clear()
	if was_here or not _middles.is_empty() or not _holes.is_empty():
		queue_redraw()
		_under.queue_redraw()
		_body.queue_redraw()
		_front.queue_redraw()


# --- How it moves ---------------------------------------------------------------------------

# Works out where all of its body is in this frame.
func _bend_body(worm: Worm) -> void:
	_middles.clear()
	var share := driver.blend()
	var come := lerpf(_come_before, _come, share)
	var spacing := worm.length / (PLACES - 1)
	var is_in_nest := scene_sim.id == SceneSim.SceneId.NEST
	# The way its head has taken, as far as it is here.
	var track := PackedVector2Array()
	var first := 0
	for number in range(PLACES):
		if not _now.has(number):
			if not track.is_empty():
				break  # The rest is in the other scene.
			continue
		if track.is_empty():
			first = number
		track.append(_before.get(number, _now[number]).lerp(_now[number], share))
	if track.size() < 3:
		return
	_has_head = first == 0
	_even_out(track, SMOOTHINGS)
	var is_alive := worm.state != Worm.State.DEAD
	var cycle := fposmod(come / PUSH_EVERY, 1.0)
	var twitching := maxf(1.0 - worm.dead_for / TWITCHES_FOR, 0.0) if not is_alive else _writhing
	var bends := _bends(come, cycle, first, track.size(), spacing) if is_in_nest else PackedVector2Array()
	var places := PackedVector2Array()
	for i in range(track.size()):
		var number := first + i
		var along := number / float(PLACES - 1)
		var from_head := number * spacing
		var at := float(i)
		if is_in_nest and is_alive:
			at = minf(i + _lag(cycle + along * 0.5) / spacing, track.size() - 1.0)
		var place := _on_track(track, at)
		var side := (_on_track(track, at - 0.5) - _on_track(track, at + 0.5)).normalized().orthogonal()
		var begins := smoothstep(0.0, HEAD_IS_STEADY, from_head)
		if is_in_nest:
			place += side * bends[i].x
		else:
			var scaled := worm.length / WINDS_AT_LENGTH
			place += side * sin((come - from_head) / (WINDING * sqrt(scaled)) * TAU) * WINDS * sqrt(scaled) * begins
		var writhe := sin(from_head * WRITHE_WAVES - _seconds * WRITHE_RATE) * lerpf(0.35, 1.0, begins)
		place += side * writhe * (WRITHES_IN_NEST if is_in_nest else WRITHES) * twitching
		if is_alive and number < NECK:
			place += side * sin(_seconds * SWAY_RATE) * SWAYS * (1.0 - number / float(NECK))
		places.append(place)
	_even_out(places, 2)
	if _has_head:
		_dart(places, worm)
	_draw_out(places, first, worm)


# How far behind its even pace a part of its body is, in tiles, at this point of its movements.
# It gets ahead in the first half of them and waits in the second.
static func _lag(cycle: float) -> float:
	var at := fposmod(cycle, 1.0)
	return PUSH_EVERY * PUSHES * (0.42 - (smoothstep(0.0, 0.55, at) - at))


# How far each place of its body is bent away from the wall that it is on, in tiles, as x. The
# bends lie still in the tunnel, and its body goes along them. Its hinder half holds on by them
# while the front goes ahead, and then the other way round.
func _bends(come: float, cycle: float, first: int, count: int, spacing: float) -> PackedVector2Array:
	var bends := PackedVector2Array()
	for i in range(count):
		var from_head := (first + i) * spacing
		var holds_on := 0.5 + 0.5 * cos(TAU * (cycle - 0.75 + 0.5 * (first + i) / float(PLACES - 1)))
		var bend := 0.5 + 0.5 * sin((come - from_head) / BEND_LENGTH * TAU)
		bends.append(Vector2(_wall_at(come - from_head) * _room[first + i] * bend * (0.2 + 0.8 * holds_on) * smoothstep(0.0, HEAD_IS_STEADY, from_head), 0.0))
	# Where a tunnel ends, or the wall is on the other side from there on, that goes over evenly.
	_even_out(bends, 6)
	return bends


static func _on_track(track: PackedVector2Array, at: float) -> Vector2:
	var i := clampi(floori(at), 0, track.size() - 2)
	return track[i].lerp(track[i + 1], clampf(at - i, 0.0, 1.0))


# Rounds off the corners of a line. Its ends stay where they are.
static func _even_out(line: PackedVector2Array, times: int) -> void:
	for t in range(times):
		var before := line[0]
		for k in range(1, line.size() - 1):
			var here := line[k]
			line[k] = (before + here * 2.0 + line[k + 1]) / 4.0
			before = here


# Its head darts at what it eats, and the neck comes along.
func _dart(places: PackedVector2Array, worm: Worm) -> void:
	var bite := _drawn_bite()
	if bite < 0.0:
		return
	var ahead := (places[0] - places[1]).normalized()
	var dart := ahead * WormHead.dart(bite, DARTS) * worm.radius
	if scene_sim.id == SceneSim.SceneId.NEST and worm.prey == Worm.Prey.QUEEN:
		var queen := driver.world.nest.queen
		var to_her := queen.place - Vector2(signf(queen.place.x - places[0].x) * Queen.LENGTH * 0.42, Queen.BODY_HEIGHT * 0.8) - places[0]
		dart = to_her.normalized() * WormHead.dart(bite, maxf(to_her.length() / worm.radius - 0.7, 0.0)) * worm.radius
	for i in range(mini(NECK, places.size())):
		places[i] += dart * (1.0 - i / float(NECK))


# Makes a smooth line of these places, with how thick its body is all along, and rounds off both
# ends.
func _draw_out(places: PackedVector2Array, first: int, worm: Worm) -> void:
	_sides.clear()
	_radii.clear()
	_away.clear()
	var spacing := worm.length / (PLACES - 1)
	# With hunger it gets thinner.
	var withered := lerpf(1.0, HUNGRY_THIN, worm.weakness())
	if worm.state == Worm.State.DEAD:
		var left := worm.remains.crumbs / float(maxi(worm.remains.full, 1)) if worm.remains != null else 1.0
		withered *= lerpf(LEFT_THIN, 1.0, left) * clampf(1.0 - worm.faded_for / Raids.FADES_FOR, 0.0, 1.0)
	var line := PackedVector2Array()
	for i in range(places.size() - 1):
		var a := places[maxi(i - 1, 0)]
		var d := places[mini(i + 2, places.size() - 1)]
		for piece in range(PIECES):
			line.append(places[i].cubic_interpolate(places[i + 1], a, d, piece / float(PIECES)))
			_away.append((first + i + piece / float(PIECES)) * spacing)
	line.append(places[-1])
	_away.append((first + places.size() - 1) * spacing)
	if _has_head:
		# The snout is ahead of where the sim has its head.
		var ahead := (line[0] - line[2]).normalized()
		for share: float in [0.25, 0.5, 0.72, 0.88, 0.97, 1.0]:
			line.insert(0, places[0] + ahead * AHEAD * worm.radius * share)
			_away.insert(0, -AHEAD * worm.radius * share)
	for i in range(line.size()):
		_sides.append((line[maxi(i - 1, 0)] - line[mini(i + 1, line.size() - 1)]).normalized().orthogonal())
		_radii.append(worm.radius * _thickness(_away[i], worm) * _swollen(worm, _away[i]) * withered * Footing.larger_at(_ground_height(line[i])))
	_middles = line


# How high the ground is there that it crawls over, in tiles: on a stone or a twig.
func _ground_height(place: Vector2) -> float:
	var ground := (scene_sim as SurfaceSim).obstacle_near(place) if scene_sim is SurfaceSim else null
	return ground.height_at(place) if ground != null else 0.0


# How far it is through with its mouthful in this frame, from 0 to 1, or below 0.
func _drawn_bite() -> float:
	return -1.0 if _bite < 0.0 else lerpf(maxf(_bite_before, 0.0), _bite, driver.blend())


# How much thicker it is at a place of its body, so many tiles from its head, because of what it
# has eaten: by the lumps that are on their way down, and by what is in its stomach.
func _swollen(worm: Worm, from_head: float) -> float:
	var along := from_head / worm.length
	var thicker := FULL * minf(worm.eaten / maxf(worm.meal, 0.1), 1.0) * maxf(1.0 - absf(along - STOMACH) / BELLY, 0.0)
	for lump in _lumps:
		var left := 1.0 - smoothstep(0.7, 1.0, lump.x / (STOMACH * worm.length))
		var away := (from_head - lump.x) / LUMP_LENGTH
		thicker += LUMP * sqrt(lump.y) * left * maxf(1.0 - away * away, 0.0) * smoothstep(0.0, 0.4, lump.x)
	return 1.0 + thicker


# How thick it is at a place of its body, so many tiles from its head, as a share of the thickest.
static func _thickness(from_head: float, worm: Worm) -> float:
	var from_snout := from_head / worm.radius + AHEAD
	var from_tail := (worm.length - from_head) / worm.radius
	var thick := lerpf(SNOUT, 1.0, smoothstep(SNOUT_LENGTH, NECK_LENGTH, from_snout)) * lerpf(TAIL, 1.0, smoothstep(0.0, 0.35, from_tail * worm.radius / worm.length))
	for from_end: float in [from_snout / SNOUT_LENGTH, from_tail / 0.5]:
		if from_end < 1.0:
			thick *= sqrt(maxf(1.0 - (1.0 - maxf(from_end, 0.0)) ** 2.0, 0.0))
	return thick


# --- Drawing it -----------------------------------------------------------------------------

# What is under its body: the holes it has left, its shadow, and an ant that it has snapped.
func _draw() -> void:
	for hole in _holes:
		_draw_hole(Vector2(hole.x, hole.y), minf(hole.z / 5.0, 1.0))
	if _middles.is_empty():
		return
	if scene_sim.id == SceneSim.SceneId.SURFACE:
		# On a stone its shadow lies on that, or falls down beside it, as those of the ants do. From one
		# place to the next it changes only gently, or the line would fold over itself.
		var falls := PackedVector2Array()
		for i in range(4, _middles.size() - 2):
			falls.append(Footing.shadow_of(_middles[i], _ground_height(_middles[i]) + _radii[i], (scene_sim as SurfaceSim).obstacle_near(_middles[i])))
		var shadow := PackedVector2Array()
		for i in range(falls.size()):
			var sum := Vector2.ZERO
			var first := maxi(i - SHADOW_EASED, 0)
			var last := mini(i + SHADOW_EASED, falls.size() - 1)
			for k in range(first, last + 1):
				sum += falls[k]
			shadow.append((_middles[i + 4] + sum / (last - first + 1)) * tile_render_size)
		if shadow.size() > 1:
			draw_polyline(shadow, shadow_colour, _radii[int(_radii.size() / 2.0)] * 1.9 * tile_render_size, true)
	if _has_head and _snapped_for < SNAP_TIME and _snapped_from != Vector2.INF:
		_draw_snapped_ant(_middles[6])


func _draw_hole(place: Vector2, opacity: float) -> void:
	var middle := place * tile_render_size
	for i in range(14):
		var way := Vector2.from_angle(TAU * i / 14.0 + 0.3 * sin(i * 2.4))
		var crumb := middle + way * HOLE_RADIUS * (1.05 + 0.18 * sin(i * 5.1)) * tile_render_size
		draw_circle(crumb, (0.15 + 0.05 * sin(i * 3.3)) * tile_render_size, Color(soil_colour, opacity), true, -1.0, true)
	draw_circle(middle, HOLE_RADIUS * tile_render_size, Color(hole_colour, opacity), true, -1.0, true)


# The band, with what the shader wants to know at every point of it. From the tail to the head,
# so that where it lies on itself the front is on top.
func _draw_body() -> void:
	if _middles.size() < 2:
		return
	var worm := driver.world.raids().worm
	var withered := HUNGRY_PALE * worm.weakness() if worm != null else 0.0
	if worm != null and worm.state == Worm.State.DEAD:
		withered = lerpf(withered, 0.85, minf(worm.dead_for / 2.0, 1.0))
	_skin.set_shader_parameter("withered", withered)
	# While it eats, the lower half of its head is its jaw, which is drawn by itself.
	var is_open := _has_head and _mouthful() >= 0.0
	var ahead := (_middles[0] - _middles[7]).normalized() if is_open else Vector2.ZERO
	var down := _down(worm, ahead) if is_open else Vector2.ZERO
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var places := PackedVector2Array()
	var corners := PackedInt32Array()
	for i in range(_middles.size() - 1, -1, -1):
		var side := _sides[i]
		var told := Color(side.x * 0.5 + 0.5, side.y * 0.5 + 0.5, _radii[i])
		# On the inner side of a tight bend it goes no further than the middle of that, or the band
		# would fold over there.
		var before := maxi(i - 3, 0)
		var after := mini(i + 3, _middles.size() - 1)
		var bend := _sides[before].angle_to(_sides[after]) / maxf(_middles[before].distance_to(_middles[after]), 0.01)
		for across: float in [-1.0, 1.0]:
			var reach := 1.0
			if bend * across > 0.0:
				reach = minf(0.94 / (absf(bend) * maxf(_radii[i], 0.01)), 1.0)
			if is_open and side.dot(down) * across > 0.0:
				# The throat begins where the jaw ends, however far the head darts.
				var behind := (_middles[6] - _middles[i]).dot(ahead) / worm.radius
				reach = minf(reach, lerpf(WormHead.UPPER_LIP.y, 1.0, smoothstep(0.36, 0.56, behind)) / maxf(_radii[i] / worm.radius, 0.2))
			points.append((_middles[i] + side * _radii[i] * across * reach) * tile_render_size)
			places.append(Vector2(_away[i], across * reach))
			colours.append(told)
		if i > 0:
			var k := points.size() - 2
			corners.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	RenderingServer.canvas_item_add_triangle_array(_body.get_canvas_item(), corners, points, colours, places)


# What is over its body: its wounds, its eyes, its tongue and its mouth.
func _draw_front() -> void:
	var worm := driver.world.raids().worm
	if _middles.is_empty() or worm == null:
		return
	_draw_bites(worm)
	if not _has_head or (worm.state == Worm.State.DEAD and worm.faded_for > 0.0):
		return
	if worm.state == Worm.State.DIGGING:
		_draw_moving_earth(worm)
	# After the points of the snout comes the place that the sim has for its head.
	var place := _middles[6]
	var ahead := (_middles[0] - _middles[7]).normalized()
	if _mouthful() < 0.0 and worm.state != Worm.State.DEAD:
		_draw_tongue(_middles[0], ahead, worm.radius)
	if scene_sim.id == SceneSim.SceneId.NEST:
		_head_shape.draw_face(_front, place * tile_render_size, worm.radius * tile_render_size, ahead, _down(worm, ahead), _mouthful() >= 0.0, tile_render_size)
		return
	# From above it has two tiny eyes, that see next to nothing, and two nostrils.
	for side: float in [1.0, -1.0]:
		var aside := ahead.orthogonal() * side
		_front.draw_circle((place + aside * worm.radius * 0.36 + ahead * worm.radius * 0.02) * tile_render_size, worm.radius * 0.085 * tile_render_size, edge_colour, true, -1.0, true)
		_front.draw_circle((place + aside * worm.radius * 0.17 + ahead * worm.radius * 0.4) * tile_render_size, worm.radius * 0.03 * tile_render_size, edge_colour, true, -1.0, true)


# The ground gives way ahead of its snout: it cracks, and lumps come loose and fall.
func _draw_moving_earth(worm: Worm) -> void:
	var ahead := (_middles[0] - _middles[7]).normalized()
	var snout := _middles[0]
	# The cracks are others after every bite, and open wider until the next.
	var bite := floori(_come / Raids.BITE_EVERY)
	var open := lerpf(0.35, 1.0, fposmod(_come / Raids.BITE_EVERY, 1.0))
	for i in range(CRACKS):
		var chance := _by_chance(bite * 31 + i * 7)
		var way := ahead.rotated(lerpf(-CRACKS_SPREAD, CRACKS_SPREAD, (i + chance) / CRACKS))
		var bend := way.rotated((_by_chance(bite * 17 + i * 5) - 0.5) * 1.1)
		var reach := lerpf(CRACK_LENGTH.x, CRACK_LENGTH.y, _by_chance(bite * 13 + i * 3)) * open
		var from := snout + way * worm.radius * 0.35
		var middle := from + way * reach * 0.5
		_front.draw_polyline(PackedVector2Array([from * tile_render_size, middle * tile_render_size, (middle + bend * reach * 0.5) * tile_render_size]),
			Color(hole_colour, 0.75 * open), CRACK_WIDTH * tile_render_size * lerpf(0.6, 1.0, chance), true)
	for i in range(LOOSE_LUMPS):
		var time := _seconds / LUMP_FALLS_FOR + i / float(LOOSE_LUMPS)
		var share := fposmod(time, 1.0)
		var which := floori(time) * 19 + i * 11
		var from := snout + ahead.rotated((_by_chance(which) - 0.5) * PI) * worm.radius * lerpf(0.7, 1.0 + LUMPS_FROM, _by_chance(which + 1))
		var place := from + Vector2((_by_chance(which + 2) - 0.5) * 0.5 * share, share * share * 0.55)
		var shade := lerpf(0.35, 0.0, _by_chance(which + 3))
		_front.draw_circle(place * tile_render_size, lerpf(LUMP_SIZE.x, LUMP_SIZE.y, _by_chance(which + 4)) * tile_render_size,
			Color(soil_colour.darkened(shade), 1.0 - share * share), true, -1.0, true)


# A number from 0 to 1 that is always the same for the same `which`, and quite another for the
# next.
static func _by_chance(which: int) -> float:
	return fposmod(sin(which * 12.9898) * 43758.5453, 1.0)


func _draw_bites(worm: Worm) -> void:
	var count := ceili((1.0 - maxf(worm.health, 0.0) / worm.full_health) * BITES.size())
	for bite: Vector2 in BITES.slice(0, count):
		var from_head := bite.x * worm.length
		if from_head < _away[0] or from_head > _away[-1]:
			continue
		var i := _away.bsearch(from_head)
		var at := (_middles[i] + _sides[i] * _radii[i] * bite.y) * tile_render_size
		_front.draw_circle(at, 0.085 * tile_render_size, Color(edge_colour, 0.55), true, -1.0, true)
		_front.draw_circle(at, 0.06 * tile_render_size, bite_colour, true, -1.0, true)


# It smells its way with its tongue, which is forked. Now and then that flicks out.
func _draw_tongue(tip: Vector2, ahead: Vector2, radius: float) -> void:
	var phase := fposmod(_seconds * FLICKS + _worm_id * 0.3, 1.0) / FLICK_SHARE
	if phase >= 1.0:
		return
	var out := sin(PI * phase) * radius * 0.95
	var wave := sin(_seconds * 38.0) * 0.35
	var tongue_colour := edge_colour.lerp(bite_colour, 0.35)
	var fork := tip + ahead.rotated(wave * 0.4) * out * 0.65
	_front.draw_line((tip - ahead * radius * 0.1) * tile_render_size, fork * tile_render_size, tongue_colour, radius * 0.075 * tile_render_size, true)
	for side: float in [1.0, -1.0]:
		_front.draw_line(fork * tile_render_size, (fork + ahead.rotated(wave + side * 0.4) * out * 0.4) * tile_render_size, tongue_colour, radius * 0.05 * tile_render_size, true)


# How far it is through with a mouthful, from 0 to 1, or below 0. Snapping an ant is one quick
# stroke of its jaw.
func _mouthful() -> float:
	if scene_sim.id != SceneSim.SceneId.NEST:
		return -1.0  # From above nobody sees its mouth.
	var bite := _drawn_bite()
	return _snapped_for / SNAP_TIME / WormHead.STROKES if bite < 0.0 and _snapped_for < SNAP_TIME and _snapped_from != Vector2.INF else bite


# The side of its head that its jaw is on: that of the ground it is on.
func _down(worm: Worm, ahead: Vector2) -> Vector2:
	var down := ahead.normalized().orthogonal()
	return down if down.dot(-worm.head.display_normal) >= 0.0 else -down


# Its open mouth, with what it is eating, behind the upper half of its head.
func _draw_under() -> void:
	var worm := driver.world.raids().worm
	if _middles.is_empty() or worm == null or not _has_head or _mouthful() < 0.0:
		return
	var food := WormHead.Food.NONE
	var larva_size := 0.0
	if worm.state == Worm.State.EATING and worm.prey == Worm.Prey.LARVA and worm.larva != null:
		food = WormHead.Food.LARVA
		larva_size = lerpf(BroodRenderer.SMALLEST, BroodRenderer.LARGEST, driver.world.colony.size_share(worm.larva)) / worm.radius
	elif worm.state == Worm.State.EATING and worm.prey == Worm.Prey.STORE:
		food = WormHead.Food.CRUMBS
	var ahead := (_middles[0] - _middles[7]).normalized()
	var floor_y := driver.world.nest.floor_below(_middles[6]).y
	_head_shape.draw_mouth(_under, _middles[6] * tile_render_size, worm.radius * tile_render_size, ahead, _down(worm, ahead), _mouthful(), food, larva_size,
		floor_y * tile_render_size, tile_render_size, _seconds)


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
