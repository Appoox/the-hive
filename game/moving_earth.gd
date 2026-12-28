# game/moving_earth.gd
# The earth that a worm moves when it digs in the nest (DESIGN.md §9, §11.3): what WormRenderer
# draws over the front of it.
#
# A burrowing snake holds on with its body, thrusts its head into the ground, and then shovels
# from side to side with it. So with every thrust the ground cracks open ahead of the snout and a
# piece of it breaks to lumps. Those fill the hole that the simulation has just opened, until the
# head has pushed them aside: some are pressed into the walls, some slide back along its body and
# fall. And where only little ground is left before a tunnel or a chamber, it trickles from the wall
# there: whoever stands on the other side sees that something is coming.
#
# On the surface it is the load that somebody drops (GroundRenderer).
#
# Only looks. All of it is measured in tiles.
class_name MovingEarth
extends RefCounted

# How many lumps a square tile of ground breaks into, how large they are, and how many there can be
# at once.
const LUMPS_PER_TILE := 62.0
const LUMP_SIZE := Vector2(0.045, 0.15)
const MOST_LUMPS := 180
# They are crumbs of earth and no pebbles: each has one of so many shapes with so many corners, that
# are nearer to its middle or further off by chance, by up to this share.
const SHAPES := 8
const CORNERS := 7
const UNEVEN := 0.34
# How long a lump is there, in seconds, and in which last part of that it gets smaller.
const LASTS := Vector2(1.1, 2.3)
const SHRINKS_FROM := 0.55
# How hard they are flung aside and back when the ground breaks, and pushed by the shovelling head,
# in tiles a second. How fast that wears off, and how they fall, in tiles per second squared.
const FLUNG := 0.75
const SHOVELLED := 1.5
const WEARS_OFF := 5.0
const FALLS := 6.0
# Those of a load that is dropped are gone sooner, by this share: they belong to the heap then.
const SPILT_LASTS := 0.55
# Fine crumbs that burst off with a thrust: how many, how fast, and how long they last.
const DUST := 9
const DUST_SPEED := 2.2
const DUST_LASTS := 0.55
# The cracks: how many, how long, how far to both sides of the way ahead, in radians, and how wide
# where they begin. They go in so many steps, turn by up to so much at each, in radians, and get
# thinner on the way. One in so many forks.
const CRACKS := 6
const CRACK_LENGTH := Vector2(0.3, 1.1)
const CRACKS_SPREAD := 1.35
const CRACK_WIDTH := 0.075
const CRACK_STEPS := 5
const CRACK_TURNS := 0.75
const CRACK_FORKS := 0.55
# So long they take to open, and for so long one can see them, in seconds. Before that there are
# usually new ones.
const CRACK_OPENS := 0.14
const CRACKED_FOR := 1.4
# From how far off the wall of a tunnel trickles, in tiles, how many crumbs a second at the most,
# and how far along the wall.
const TRICKLES_FROM := 2.6
const TRICKLE := 26.0
const TRICKLE_SPREAD := 0.75
const TRICKLE_SIZE := Vector2(0.03, 0.11)
# How closely it looks for where the ground ends there, in tiles.
const FEELS_EVERY := 0.06

var soil_colour := Color.WHITE
var hole_colour := Color.BLACK
# How fast its lumps fall. On the surface, which is seen from above, they do not.
var falls := FALLS
# Whether there is ground at a place, in tiles.
var is_ground := func(_place: Vector2) -> bool: return true

var _lumps: Array[Lump] = []
var _rng := RandomNumberGenerator.new()
var _due := 0.0
# The cracks, each as three points from where the snout struck, and how long ago that was.
var _cracks: Array[PackedVector2Array] = []
var _cracked_for := INF
var _shapes: Array[PackedVector2Array] = []


class Lump:
	var place: Vector2
	var speed: Vector2
	var size: float
	var shape: int
	var turned: float
	var turns: float
	var shade: float
	var lasts: float
	var age := 0.0
	var is_dust := false
	# Whether it is in front of the worm, or behind it.
	var is_over := false


func _init() -> void:
	_rng.seed = 5
	for i in range(SHAPES):
		var shape := PackedVector2Array()
		for k in range(CORNERS):
			shape.append(Vector2.from_angle(TAU * (k + _rng.randf_range(-0.25, 0.25)) / CORNERS) * (1.0 - _rng.randf() * UNEVEN))
		_shapes.append(shape)


func is_still() -> bool:
	return _lumps.is_empty() and _cracks.is_empty()


func clear() -> void:
	_lumps.clear()
	_cracks.clear()


# A piece of ground has just been opened here, as wide as `reach` to each side of `place`. It
# breaks to lumps: only what was not open before, which is a crescent ahead of the last hole.
func break_ground(place: Vector2, ahead: Vector2, reach: float, last: Vector2) -> void:
	var tries := roundi(LUMPS_PER_TILE * PI * reach * reach)
	for i in range(tries):
		var from := place + Vector2.from_angle(_rng.randf_range(-PI, PI)) * reach * sqrt(_rng.randf()) * 0.97
		if last != Vector2.INF and from.distance_to(last) < reach * 0.94:
			continue  # That was open.
		var lump := _new_lump(from)
		var aside := ahead.orthogonal() * (1.0 if (from - place).dot(ahead.orthogonal()) > 0.0 else -1.0)
		lump.speed = (aside * _rng.randf_range(0.2, 1.0) - ahead * _rng.randf_range(0.0, 0.8)) * FLUNG
		_lumps.append(lump)
	while _lumps.size() > MOST_LUMPS:
		_lumps.pop_front()


# The snout strikes the ground, in a hole that reaches so far around `middle`: the ground cracks, and
# crumbs burst off.
func strike(snout: Vector2, middle: Vector2, ahead: Vector2, reach: float) -> void:
	_cracks.clear()
	_cracked_for = 0.0
	# They begin where the hole ends.
	for i in range(CRACKS):
		var way := ahead.rotated(lerpf(-CRACKS_SPREAD, CRACKS_SPREAD, (i + _rng.randf()) / CRACKS))
		var crack := _crack_from(middle + way * reach, way, lerpf(CRACK_LENGTH.x, CRACK_LENGTH.y, _rng.randf()))
		_cracks.append(crack)
		if _rng.randf() < CRACK_FORKS and crack.size() > 3:
			var at := _rng.randi_range(1, crack.size() - 2)
			var on := (crack[at + 1] - crack[at]).normalized().rotated((0.6 + _rng.randf() * 0.5) * (1.0 if _rng.randf() < 0.5 else -1.0))
			_cracks.append(_crack_from(crack[at], on, CRACK_LENGTH.x + _rng.randf() * 0.25))
	for i in range(DUST):
		var crumb := _new_lump(snout)
		crumb.is_dust = true
		crumb.size = _rng.randf_range(0.02, 0.045)
		crumb.lasts = DUST_LASTS * _rng.randf_range(0.6, 1.0)
		crumb.speed = (-ahead).rotated(_rng.randf_range(-1.35, 1.35)) * DUST_SPEED * _rng.randf_range(0.3, 1.0)
		_lumps.append(crumb)


# It ends where the ground does.
func _crack_from(place: Vector2, way: Vector2, long: float) -> PackedVector2Array:
	var crack := PackedVector2Array([place])
	for i in range(CRACK_STEPS):
		place += way.rotated(_rng.randf_range(-CRACK_TURNS, CRACK_TURNS)) * long / CRACK_STEPS
		if i > 0 and not is_ground.call(place):
			break
		crack.append(place)
	return crack


# The head pushes aside whatever lies around the snout, toward `aside`: that is how it shovels.
func shovel(snout: Vector2, aside: Vector2, ahead: Vector2, radius: float) -> void:
	for lump in _lumps:
		if not lump.is_dust and lump.place.distance_to(snout) < radius * 1.35 and (lump.place - snout).dot(aside) > -radius * 0.3:
			lump.speed = lump.speed.lerp((aside * 0.8 - ahead * 0.75) * SHOVELLED, 0.35)


# There is only so much ground left, in tiles, between the snout and the open at `wall`. It trickles
# from there. `out` is the way out of that wall, and `share` how hard the worm is at work, from 0 to 1.
func trickle(wall: Vector2, out: Vector2, left: float, share: float, delta: float) -> void:
	_due += TRICKLE * clampf(1.0 - left / TRICKLES_FROM, 0.0, 1.0) * share * delta
	while _due >= 1.0:
		_due -= 1.0
		# From the wall itself, wherever that is on this side or the other.
		var from := wall + out.orthogonal() * _rng.randf_range(-TRICKLE_SPREAD, TRICKLE_SPREAD) - out * 0.6
		var steps := 24
		while steps > 0 and is_ground.call(from):
			from += out * FEELS_EVERY
			steps -= 1
		if steps == 0 or steps == 24:
			continue
		var crumb := _new_lump(from)
		crumb.is_over = true
		crumb.size = lerpf(TRICKLE_SIZE.x, TRICKLE_SIZE.y, pow(_rng.randf(), 1.8))
		crumb.lasts = _rng.randf_range(0.7, 1.2)
		crumb.speed = out * _rng.randf_range(0.1, 0.6)
		_lumps.append(crumb)


# A load is dropped here, seen from above. It tumbles apart to all sides, up to so far, and lies.
func spill(place: Vector2, reach: float, count: int) -> void:
	for i in range(count):
		var way := Vector2.from_angle(_rng.randf_range(-PI, PI))
		var lump := _new_lump(place + way * reach * 0.15)
		lump.speed = way * reach * sqrt(_rng.randf()) * WEARS_OFF * 0.85
		lump.lasts *= SPILT_LASTS
		_lumps.append(lump)


func _new_lump(place: Vector2) -> Lump:
	var lump := Lump.new()
	lump.place = place
	# More small ones than large ones.
	lump.size = lerpf(LUMP_SIZE.x, LUMP_SIZE.y, pow(_rng.randf(), 1.6))
	lump.shape = _rng.randi_range(0, SHAPES - 1)
	lump.turned = _rng.randf_range(-PI, PI)
	lump.turns = _rng.randf_range(-4.0, 4.0)
	lump.shade = _rng.randf_range(0.0, 0.34)
	lump.lasts = _rng.randf_range(LASTS.x, LASTS.y)
	lump.is_over = _rng.randf() < 0.45
	return lump


func move(delta: float) -> void:
	_cracked_for += delta
	if _cracked_for > CRACKED_FOR:
		_cracks.clear()
	for lump in _lumps:
		lump.age += delta
		lump.speed *= maxf(1.0 - WEARS_OFF * delta * (0.4 if lump.is_dust else 1.0), 0.0)
		lump.speed.y += falls * delta
		var on := lump.place + lump.speed * delta
		if is_ground.call(on + lump.speed.normalized() * lump.size * 0.5):
			lump.speed = Vector2.ZERO  # The ground holds it: there it is pressed in, or lies.
			continue
		lump.place = on
		lump.turned += lump.turns * delta * minf(lump.speed.length(), 1.0)
	_lumps = _lumps.filter(func(lump: Lump) -> bool: return lump.age < lump.lasts)


# Draws what is in front of the worm, or behind it: there are the cracks as well. `tile` is how many
# pixels a tile has.
func draw(canvas: CanvasItem, tile: float, is_over: bool) -> void:
	var open := 1.0 - smoothstep(CRACKED_FOR * 0.6, CRACKED_FOR, _cracked_for)
	if not is_over and open > 0.0:
		for crack in _cracks:
			_draw_crack(canvas, crack, tile, open)
	# All the lumps in one go: one by one they would be a hundred draw calls.
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for lump in _lumps:
		if lump.is_over != is_over:
			continue
		var share := lump.age / lump.lasts
		var size := lump.size * (1.0 - smoothstep(SHRINKS_FROM, 1.0, share))
		var shaded := soil_colour.darkened(lump.shade)
		if lump.is_dust:
			_add_lump(points, colours, corners, _shapes[lump.shape], lump.place * tile, lump.turned, size * tile, Color(shaded, 1.0 - share))
			continue
		# Lit from above, as everything in the nest is: a dark one, and a lighter one a little higher.
		_add_lump(points, colours, corners, _shapes[lump.shape], lump.place * tile, lump.turned, size * tile, shaded.darkened(0.38))
		_add_lump(points, colours, corners, _shapes[lump.shape], (lump.place - Vector2(0.0, size * 0.16)) * tile, lump.turned, size * 0.8 * tile, shaded)
	if not points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), corners, points, colours)


static func _add_lump(points: PackedVector2Array, colours: PackedColorArray, corners: PackedInt32Array, shape: PackedVector2Array, at: Vector2, turned: float, size: float, colour: Color) -> void:
	var first := points.size()
	var along := Vector2.from_angle(turned) * size
	var across := along.orthogonal()
	for corner in shape:
		points.append(at + along * corner.x + across * corner.y)
		colours.append(colour)
	for i in range(1, shape.size() - 1):
		corners.append(first)
		corners.append(first + i)
		corners.append(first + i + 1)


# One crack, wide where it begins and thin where it ends. It opens from there.
func _draw_crack(canvas: CanvasItem, crack: PackedVector2Array, tile: float, open: float) -> void:
	var there := clampf(_cracked_for / CRACK_OPENS, 0.0, 1.0) * (crack.size() - 1)
	if there <= 0.2:
		return
	# As a strip of triangles. As one polygon it could not always be drawn: where a crack is thin and bends, its two edges may cross.
	var edges := PackedVector2Array()
	var corners := PackedInt32Array()
	for i in range(ceili(there) + 1):
		var at := minf(i, there)
		var k := mini(floori(at), crack.size() - 2)
		var place := crack[k].lerp(crack[k + 1], at - k)
		var across := (crack[k + 1] - crack[k]).normalized().orthogonal() * CRACK_WIDTH * 0.5 * open * maxf(1.0 - at / there, 0.04)
		if i > 0:
			var last := edges.size() - 2
			corners.append_array([last, last + 1, last + 2, last + 1, last + 3, last + 2])
		edges.append((place + across) * tile)
		edges.append((place - across) * tile)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), corners, edges, PackedColorArray([Color(hole_colour, 0.85 * open)]))
