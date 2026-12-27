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
# DIGGING (DESIGN.md §11.3). A burrowing snake holds on to the walls with the bends of its body,
# thrusts its head into the ground, and then shovels from side to side with it. One such movement
# takes about so long, in seconds. Out in the ground there is one for every bite.
const THRUST_EVERY := 0.9
# So much of its neck comes straight from behind when it digs, in tiles, and so long it takes to line
# that up, in seconds.
const LINED_UP := 1.9
const LINES_UP_IN := 0.5
# Outside, where it goes down a hole, it gets darker over so many tiles, and thinner by this share.
const GOES_DOWN := 0.8
const DOWN_THIN := 0.78
# In the nest one still sees what lies outside on the ground close to the hole, from the side. It fades from so many tiles
# away from the middle of the hole to so many.
const OVER_THE_RIM := Vector2(1.0, 2.2)
# What lies further back there is seen this much higher for each tile, or a body that lies straight away from the hole would be
# squeezed into one point.
const TOWARD_HORIZON := 0.4
# How closely it looks for where the ground ends ahead of it, in tiles.
const FEELS_EVERY := 0.1
# It goes from 0, when its head strikes, to 1. Until the first of these it shovels, and until the
# second it draws back. How far ahead of where the sim has it the head strikes, and how far it draws
# back for the next time, in tiles.
const SHOVELS_UNTIL := 0.66
const DRAWS_BACK_UNTIL := 0.86
const STRIKES := 0.2
const DRAWS_BACK := 0.22
# How often its head swings to and fro while it shovels, how far to each side, in tiles, and how much
# of its neck goes along.
const SWINGS := 1.5
const SWING := 0.21
const SWINGS_WITH := 1.3
# In a tunnel of its own there is only so much room to each side of it that its bends can use, in
# tiles. How long one of them is, and how much of it is left while it thrusts.
const BRACE_LENGTH := 1.9
const BRACE_ROOM := 0.03
const STRETCHED := 0.35
# The first so many tiles of its body stretch and draw together with that.
const STRETCHES := 3.2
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
var ant_colour := Color.BLACK
# How long an ant is, in tiles.
var ant_length := 0.0
# How much one sees in the nest of what lies over the rim, from 0 to 1: nothing any more once the view tips over, because then
# one sees the ground itself.
var rim_shows := 1.0
# How the view of the surface leans over now, or null. Set by the view.
var leaning: Leaning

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
# Where it is in a tunnel that it has just dug, with ground close to it on both sides: 1, else 0.
var _is_in_own: PackedFloat32Array
# The earth that it moves when it digs. How far it had come at its last bite, how many thrusts it takes
# for one, how far it is through with this one, and where its last hole was.
var _earth := MovingEarth.new()
var _come_at_bite := 0.0
var _thrusts := 1
var _thrust := 0.0
var _hole_before := Vector2.INF
# Where the ground ends ahead of it, and how much there is left of it until then, in tiles.
var _wall := Vector2.INF
var _ground_left := INF
# How far it has lined up its neck with the way that it digs, from 0 to 1.
var _lined_up := 0.0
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
# The same line on the ground, for its shadow. It is another only while the view leans over: then the middle line is where that is in the
# picture, and as its body is round it is as thick there as from above.
var _on_ground := PackedVector2Array()
var _sides := PackedVector2Array()
var _radii := PackedFloat32Array()
var _away := PackedFloat32Array()
# How much light falls on it there, from 0, down in a hole, to 1. In the nest: how much one sees of it there, over the rim.
var _in_light := PackedFloat32Array()
# The same for each place of its body, by its number.
var _opacity := PackedFloat32Array()
var _has_head := false
var _under := Node2D.new()
var _body := Node2D.new()
var _front := Node2D.new()
var _skin := ShaderMaterial.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	driver.ticked.connect(_look)
	_room.resize(PLACES)
	_is_in_own.resize(PLACES)
	_earth.soil_colour = soil_colour
	_earth.hole_colour = hole_colour
	_earth.is_ground = func(place: Vector2) -> bool:
		var terrain := driver.world.nest.terrain
		return terrain.is_solid(terrain.cell_at(place))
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
		_earth.clear()
		_hole_before = Vector2.INF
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
		_look_over_the_rim(worm)
		_feel_walls(worm, step)
		_look_at_ground(worm)
	_look_at_mouth(worm)


# What lies outside, close to the hole, as it is seen from the nest: from the side, on the ground.
func _look_over_the_rim(worm: Worm) -> void:
	var surface := driver.world.surface
	var first := surface.entrances[0]
	_opacity.resize(PLACES)
	_opacity.fill(1.0)
	for place in worm.body(SceneSim.SceneId.SURFACE, PLACES):
		var there := Vector2(place.x, place.y)
		var away := there.distance_to(surface.nearest_entrance(there).place)
		if away >= OVER_THE_RIM.y:
			continue
		var number := int(place.z)
		_opacity[number] = 1.0 - smoothstep(OVER_THE_RIM.x, OVER_THE_RIM.y, away)
		var high := surface.earth.height_at(Vector2(there.x, first.place.y)) + worm.radius + TOWARD_HORIZON * absf(there.y - first.place.y)
		_now[number] = Vector2(there.x - first.place.x + first.x, -high)


# What it has dug since the last tick, and what is ahead of it.
func _look_at_ground(worm: Worm) -> void:
	_ground_left = INF
	if worm.state != Worm.State.DIGGING:
		_hole_before = Vector2.INF
		return
	var ahead := Vector2.from_angle(worm.head.bearing)
	if worm.dug_at != _hole_before and worm.dug_at != Vector2.INF:
		_earth.break_ground(worm.dug_at, ahead, worm.radius + Raids.WIDER, _hole_before)
		_hole_before = worm.dug_at
		_come_at_bite = _come
		_thrusts = maxi(roundi(Raids.BITE_EVERY / driver.world.raids().digs_at() / THRUST_EVERY), 1)
	# A tunnel or a chamber that it is about to break into.
	var terrain := driver.world.nest.terrain
	var is_in_ground := false
	var far := worm.radius
	while far < worm.radius + Raids.WIDER + MovingEarth.TRICKLES_FROM:
		far += FEELS_EVERY
		var is_solid := terrain.is_solid(terrain.cell_at(_head + ahead * far))
		if is_in_ground and not is_solid:
			_wall = _head + ahead * far
			_ground_left = maxf(far - worm.radius - Raids.WIDER, 0.0)
			return
		is_in_ground = is_in_ground or is_solid


# Which wall its head crawls along, and where on its body there is room for a bend.
func _feel_walls(worm: Worm, step: Vector2) -> void:
	if worm.head.scene_id == scene_sim.id and step.length() > 0.01:
		var side := signf(step.cross(-worm.head.display_normal))
		if side != 0.0 and (_walls.is_empty() or _walls[-1].x != side):
			_walls.append(Vector2(side, _come))
	var spacing := worm.length / (PLACES - 1)
	var free := minf(TUNNEL_WIDTH - worm.radius * 2.0 - 0.06, BENDS)
	var terrain := driver.world.nest.terrain
	for number in range(PLACES):
		_room[number] = 0.0
		_is_in_own[number] = 0.0
		if not (_now.has(number) and _now.has(number + 1)) or _now[number].y < 0.0:
			continue
		var away := (_now[number] - _now[number + 1]).normalized().orthogonal() * _wall_at(_come - number * spacing)
		var close := away * (worm.radius + Raids.WIDER + 0.14)
		if terrain.is_solid(terrain.cell_at(_now[number] + close)) and terrain.is_solid(terrain.cell_at(_now[number] - close)):
			_is_in_own[number] = 1.0
			continue
		if free <= 0.0:
			continue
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
	var is_earth_moving := not _earth.is_still()
	var was_here := not _middles.is_empty()
	if worm != null:
		_lined_up = move_toward(_lined_up, 1.0 if worm.state == Worm.State.DIGGING else 0.0, delta / LINES_UP_IN)
		_writhing = move_toward(_writhing, 1.0 if worm.is_fighting or worm.pinned_for > 0.0 else 0.0, WRITHE_STARTS * delta)
		_bend_body(worm)
	else:
		_middles.clear()
	_move_earth(worm, delta)
	if was_here or is_earth_moving or not _middles.is_empty() or not _holes.is_empty():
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
	_line_up(track, worm, spacing)
	_even_out(track, SMOOTHINGS)
	var is_alive := worm.state != Worm.State.DEAD
	var cycle := fposmod(come / PUSH_EVERY, 1.0)
	var twitching := maxf(1.0 - worm.dead_for / TWITCHES_FOR, 0.0) if not is_alive else _writhing
	var bends := _bends(come, cycle, first, track.size(), spacing) if is_in_nest else PackedVector2Array()
	var is_digging := worm.state == Worm.State.DIGGING and _has_head
	var phase := _thrust_at(come) if is_digging else 0.0
	var ahead := _thrust_ahead(phase, Raids.BITE_EVERY / _thrusts) if is_digging else 0.0
	var aside := _swing_at(phase) if is_digging else 0.0
	var places := PackedVector2Array()
	for i in range(track.size()):
		var number := first + i
		var along := number / float(PLACES - 1)
		var from_head := number * spacing
		var at := float(i)
		if is_in_nest and is_alive:
			at = i + _lag(cycle + along * 0.5) * (smoothstep(STRETCHES * 0.5, STRETCHES * 1.5, from_head) if is_digging else 1.0) / spacing
		var place := _on_track(track, at)
		var side := (_on_track(track, at - 0.5) - _on_track(track, at + 0.5)).normalized().orthogonal()
		var begins := smoothstep(0.0, HEAD_IS_STEADY, from_head)
		if is_in_nest:
			place += side * bends[i].x
			if is_digging:
				place += (_on_track(track, at - 0.5) - _on_track(track, at + 0.5)).normalized() * ahead * (1.0 - smoothstep(0.0, STRETCHES, from_head))
				place += side * aside * pow(maxf(1.0 - from_head / SWINGS_WITH, 0.0), 1.5)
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


# When it digs its neck comes straight from behind, whatever way its head has taken to get there: to a
# tunnel that has been closed it crawls along the wall, and then across to the middle.
func _line_up(track: PackedVector2Array, worm: Worm, spacing: float) -> void:
	if _lined_up <= 0.0 or not _has_head:
		return
	var head := track[0]
	var back := -Vector2.from_angle(worm.head.bearing)
	for i in range(1, track.size()):
		var share := (1.0 - smoothstep(0.35, 1.0, i * spacing / LINED_UP)) * _lined_up
		if share <= 0.0:
			return
		track[i] = track[i].lerp(head + back * i * spacing, share)


# How far it is through with a thrust when it has come so far, from 0, when its head strikes, to 1.
func _thrust_at(come: float) -> float:
	return fposmod(clampf((come - _come_at_bite) / Raids.BITE_EVERY, 0.0, 0.9999) * _thrusts, 1.0)


# How far ahead of where the sim has it its head is then, in tiles, if it comes ahead by `advance` with
# every thrust. While it shovels, its head stays where it struck, and its body comes after. Then it
# draws back, and strikes again.
static func _thrust_ahead(phase: float, advance: float) -> float:
	if phase < DRAWS_BACK_UNTIL:
		return STRIKES - advance * phase - DRAWS_BACK * smoothstep(SHOVELS_UNTIL, DRAWS_BACK_UNTIL, phase)
	var share := (phase - DRAWS_BACK_UNTIL) / (1.0 - DRAWS_BACK_UNTIL)
	return lerpf(STRIKES - advance * DRAWS_BACK_UNTIL - DRAWS_BACK, STRIKES, share * share)


# How far to the side its head is then, in tiles.
static func _swing_at(phase: float) -> float:
	var share := clampf(phase / SHOVELS_UNTIL, 0.0, 1.0)
	return sin(TAU * SWINGS * share) * sqrt(sin(PI * share)) * SWING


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
		var out := _wall_at(come - from_head) * _room[first + i] * bend * (0.2 + 0.8 * holds_on)
		if _is_in_own[first + i] > 0.0:
			# There it presses against both walls by turns.
			out = sin((come - from_head) / BRACE_LENGTH * TAU) * (Raids.WIDER - BRACE_ROOM) * _braced(from_head, come)
		bends.append(Vector2(out * smoothstep(0.0, HEAD_IS_STEADY, from_head), 0.0))
	# Where a tunnel ends, or the wall is on the other side from there on, that goes over evenly.
	_even_out(bends, 6)
	return bends


# How much a part of its body is bent, as a share, in a tunnel of its own: less while it stretches for a
# thrust.
func _braced(from_head: float, come: float) -> float:
	var worm := driver.world.raids().worm
	if worm == null or worm.state != Worm.State.DIGGING:
		return 1.0
	var phase := _thrust_at(come)
	var stretched := maxf(smoothstep(DRAWS_BACK_UNTIL, 1.0, phase), 1.0 - smoothstep(0.0, SHOVELS_UNTIL, phase))
	return lerpf(1.0, STRETCHED, stretched * (1.0 - smoothstep(STRETCHES * 0.6, STRETCHES * 1.4, from_head)))


# The earth around its head: with every thrust the ground cracks, and its head pushes the lumps aside.
func _move_earth(worm: Worm, delta: float) -> void:
	_earth.move(delta)
	if worm == null or worm.state != Worm.State.DIGGING or not _has_head or _middles.is_empty() or delta <= 0.0:
		return
	var ahead := Vector2.from_angle(worm.head.bearing)
	var phase := _thrust_at(lerpf(_come_before, _come, driver.blend()))
	if phase < _thrust - 0.5:
		_earth.strike(_middles[0], worm.mouth(), ahead, worm.radius + Raids.WIDER)
	elif phase < SHOVELS_UNTIL:
		_earth.shovel(_middles[0], ahead.orthogonal() * signf(_swing_at(phase) - _swing_at(_thrust)), ahead, worm.radius)
	_thrust = phase
	if _ground_left < INF:
		_earth.trickle(_wall, ahead, _ground_left, 1.0, delta)


# Behind the end of the track it goes on straight: a tail that lags behind is further back than where
# the sim has its end, and would be squeezed into one point otherwise.
static func _on_track(track: PackedVector2Array, at: float) -> Vector2:
	var i := clampi(floori(at), 0, track.size() - 2)
	return track[i].lerp(track[i + 1], maxf(at - i, 0.0))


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
	_in_light.clear()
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
	# Outside, the rest of it is down in a hole wherever its body ends too soon.
	var is_outside := scene_sim.id == SceneSim.SceneId.SURFACE
	_on_ground = line
	if leaning != null and is_outside:
		line = _seen_from_side(line, worm.radius)
	var is_front_down := is_outside and first > 0
	var is_back_down := is_outside and first + places.size() < PLACES
	for i in range(line.size()):
		var out := 1.0
		if not is_outside and line[i].y < 0.0:
			var number := clampf(_away[i] / spacing, 0.0, PLACES - 1.0)
			out = lerpf(_opacity[floori(number)], _opacity[ceili(number)], fposmod(number, 1.0)) * rim_shows
		if is_front_down:
			out = minf(out, (_away[i] - _away[0]) / GOES_DOWN)
		if is_back_down:
			out = minf(out, (_away[-1] - _away[i]) / GOES_DOWN)
		_in_light.append(out)
		_sides.append((line[maxi(i - 1, 0)] - line[mini(i + 1, line.size() - 1)]).normalized().orthogonal())
		_radii.append(worm.radius * _thickness(_away[i], worm) * _swollen(worm, _away[i]) * withered * Footing.larger_at(_ground_height(_on_ground[i])) \
			* (lerpf(DOWN_THIN, 1.0, out) if is_outside else 1.0))
	_middles = line


# Where in the picture this line is while the view leans over. Its body is as high above the ground as it is thick.
func _seen_from_side(line: PackedVector2Array, radius: float) -> PackedVector2Array:
	var there := PackedVector2Array()
	for place in line:
		there.append(leaning.seen(leaning.in_space(scene_sim.id, place, _ground_height(place) + radius)))
	return there


# How high the ground is there that it crawls over, in tiles: on a stone or a twig.
func _ground_height(place: Vector2) -> float:
	return (scene_sim as SurfaceSim).height_at(place) if scene_sim is SurfaceSim else 0.0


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
	# What it is drawn on is squashed then, and it is not.
	var unsquashed := leaning.layout(scene_sim.id, tile_render_size).affine_inverse() if leaning != null else Transform2D.IDENTITY
	_body.transform = unsquashed
	_front.transform = unsquashed
	if scene_sim.id == SceneSim.SceneId.SURFACE:
		# On a stone its shadow lies on that, or falls down beside it, as those of the ants do. From one
		# place to the next it changes only gently, or the line would fold over itself.
		var falls := PackedVector2Array()
		# What is down in a hole has none.
		var from := 4
		var to := _middles.size() - 2
		while from < to and _in_light[from] < 0.7:
			from += 1
		while to > from and _in_light[to - 1] < 0.7:
			to -= 1
		for i in range(from, to):
			falls.append(Footing.shadow_of(_on_ground[i], _ground_height(_on_ground[i]) + _radii[i], scene_sim as SurfaceSim))
		var shadow := PackedVector2Array()
		for i in range(falls.size()):
			var sum := Vector2.ZERO
			var first := maxi(i - SHADOW_EASED, 0)
			var last := mini(i + SHADOW_EASED, falls.size() - 1)
			for k in range(first, last + 1):
				sum += falls[k]
			shadow.append((_on_ground[i + from] + sum / (last - first + 1)) * tile_render_size)
		if shadow.size() > 1:
			draw_polyline(shadow, shadow_colour, _radii[int(_radii.size() / 2.0)] * 1.9 * tile_render_size, true)
	if _has_head and _snapped_for < SNAP_TIME and _snapped_from != Vector2.INF:
		_draw_snapped_ant(_on_ground[6])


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
	# Its face goes with its head when that is seen over the rim.
	_front.modulate.a = _in_light[mini(6, _in_light.size() - 1)] if _has_head and scene_sim.id == SceneSim.SceneId.NEST else 1.0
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
		var told := Color(side.x * 0.5 + 0.5, side.y * 0.5 + 0.5, _radii[i], _in_light[i])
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
	_earth.draw(_front, tile_render_size, true)
	if _middles.is_empty() or worm == null:
		return
	_draw_bites(worm)
	if not _has_head or (worm.state == Worm.State.DEAD and worm.faded_for > 0.0):
		return
	# After the points of the snout comes the place that the sim has for its head.
	var place := _middles[6]
	var ahead := (_middles[0] - _middles[7]).normalized()
	if _mouthful() < 0.0 and worm.state != Worm.State.DEAD and worm.state != Worm.State.DIGGING:
		_draw_tongue(_middles[0], ahead, worm.radius)
	if scene_sim.id == SceneSim.SceneId.NEST:
		_head_shape.draw_face(_front, place * tile_render_size, worm.radius * tile_render_size, ahead, _down(worm, ahead), _mouthful() >= 0.0, tile_render_size)
		return
	# From above it has two tiny eyes, that see next to nothing, and two nostrils.
	for side: float in [1.0, -1.0]:
		var aside := ahead.orthogonal() * side
		_front.draw_circle((place + aside * worm.radius * 0.36 + ahead * worm.radius * 0.02) * tile_render_size, worm.radius * 0.085 * tile_render_size, edge_colour, true, -1.0, true)
		_front.draw_circle((place + aside * worm.radius * 0.17 + ahead * worm.radius * 0.4) * tile_render_size, worm.radius * 0.03 * tile_render_size, edge_colour, true, -1.0, true)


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
	_earth.draw(_under, tile_render_size, false)
	var worm := driver.world.raids().worm
	if _middles.is_empty() or worm == null or not _has_head or _mouthful() < 0.0:
		return
	var food := WormHead.Food.NONE
	var larva_size := 0.0
	if worm.state == Worm.State.EATING and worm.prey == Worm.Prey.LARVA and worm.larva != null:
		food = WormHead.Food.LARVA
		larva_size = lerpf(BroodRenderer.SMALLEST, BroodRenderer.LARGEST, driver.world.colony.size_share(worm.larva)) / worm.radius
	elif worm.state == Worm.State.EATING and worm.prey == Worm.Prey.STORE:
		_head_shape.crumb_kinds = driver.world.nest.store_near(worm.mouth()).kinds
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
