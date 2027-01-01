# game/queen_renderer.gd
# Draws the queen (DESIGN.md §7.2, §11.3). Nobody should take her for one of the other
# ants, so she is over twice as long, of another colour, and has the shape of a real
# queen: a thorax that once held wing muscles, and an abdomen swollen with eggs, with
# pale stripes where its plates have been pushed apart.
#
# Where she goes and what she does is up to the sim (Queen). How that looks is made up here:
# that she steps, shifts her weight, breathes, feels about, looks at whoever comes close and
# cleans her feelers. And in the sim a larva is just there, and a crumb gone, from one tick to
# the next. Here she bends down first, and the larva comes out of her (birth_share), or she
# nibbles away at the crumb.
#
# A young queen who founds this nest herself is drawn here too, from when she goes below the ground: she is slender at first, and fills out over the minutes in which her
# colony grows. So nobody takes her place. While the player steers her she has the same bright edge as any ant that the player steers.
class_name QueenRenderer
extends Node2D

# Her shape, in body lengths, laid out as AntShape's is: she faces +x, and height is measured
# away from the ground. Body parts as [centre x, centre height, half length, half height,
# half width].
const HEAD: Array[float] = [0.42, 0.235, 0.075, 0.066, 0.068]
const THORAX: Array[float] = [0.235, 0.262, 0.145, 0.098, 0.085]
const WAIST: Array[float] = [0.075, 0.215, 0.035, 0.04, 0.032]
const ABDOMEN: Array[float] = [-0.225, 0.235, 0.275, 0.172, 0.16]
# The stripes across her abdomen: how far along it each one is, from -1 at its end to
# 1 at the waist.
const STRIPES: Array[float] = [-0.62, -0.26, 0.1, 0.45]
const STRIPE_POINTS := 24
# The scar where her wings were, along the top of the thorax, as [x, height] by turns.
const WING_SCAR: Array[float] = [0.31, 0.322, 0.26, 0.312, 0.2, 0.316]
# One side's legs, front, middle and hind: where the hip is, and where the foot stands when she
# does nothing, as (ahead, height, to the side). The knee is wherever two pieces of these
# lengths meet, and always up.
const LEGS: Array[Array] = [
	[Vector3(0.31, 0.19, 0.05), Vector3(0.535, 0.0, 0.17)],
	[Vector3(0.235, 0.18, 0.06), Vector3(0.215, 0.0, 0.25)],
	[Vector3(0.155, 0.19, 0.05), Vector3(-0.07, 0.0, 0.21)],
]
const UPPER_LEG := 0.17
const LOWER_LEG := 0.33
const LONGEST_LEG := UPPER_LEG + LOWER_LEG - 0.005
# Her neck, about which she moves her head, as (ahead, height).
const NECK := Vector2(0.35, 0.245)
# A feeler: where it begins, how long its two pieces are, and how far each leads to the side.
const FEELER := Vector3(0.455, 0.275, 0.03)
const FEELER_LENGTHS := Vector2(0.11, 0.135)
const FEELER_SPREAD := Vector2(0.05, 0.02)
# Line widths, in body lengths.
const LEG_WIDTH := 0.022
const ANTENNA_WIDTH := 0.014
const STRIPE_WIDTH := 0.02
const EDGE_WIDTH := 0.012
# How much darker her edge and her far legs are than she is.
const EDGE_SHADE := 0.55
const FAR_SHADE := 0.4
# She is seen a little askew, as the others are (AntShape).
const OBLIQUE := AntShape.OBLIQUE
const FAR_IS_LOWER := AntShape.FAR_IS_LOWER

# STEPPING. A foot stays where it is until her body has gone on too far from it. Then three of
# them step at a time, as with the others. How far that is, in body lengths, when she hardly
# moves, for every body length a second, and at most. How long a step takes, in seconds, and
# how high the foot goes.
const STEPS_AT := 0.05
const STEPS_LATER := 0.12
const STEPS_AT_MOST := 0.15
const STEP_TIME := Vector2(0.13, 0.3)
const LIFT := 0.06
# When she stands, one foot at a time is moved that is this far off, and all of them are moved
# about by so much, once in so many seconds.
const SHUFFLES_AT := 0.028
const SHUFFLE := 0.034
const SHUFFLE_TIME := 23.0
# She shifts her weight: how far to and fro, how far down, and how fast, in radians a second.
const SWAY := Vector2(0.016, 0.009)
const SWAY_RATE := 0.8
# Her breathing: how much her abdomen swells, and how often, in breaths a second. It gets
# shorter by a share of that.
const BREATH_DEPTH := 0.045
const BREATHS_PER_SECOND := 0.35
const SHORTER := 0.45
# LOOKING. She turns her head to an ant or a larva that is within so many tiles of it, up or
# down by at most so much, in radians, and so fast, in radians a second. When there is nobody
# it moves a little by itself.
const LOOKS_FROM := 1.5
const LOOKS_UP := 0.55
const LOOKS_DOWN := 0.5
const HEAD_RATE := 1.8
const HEAD_IDLES := 0.12
# Her feelers, as the angles of their two pieces: the first from straight up, and the second
# down from straight ahead. At rest, tapping at somebody, laid back on the run, and bent down
# to be cleaned. How far they swing at rest, and how fast they get anywhere, in radians a
# second. And how often they tap in a second, and how far.
const FEELS := Vector2(0.38, 0.2)
const TAPS := Vector2(0.85, 0.35)
const LAID_BACK := Vector2(-0.75, 0.35)
const IS_CLEANED := Vector2(1.3, 1.25)
const FEELER_SWING := Vector2(0.2, 0.34)
const FEELER_RATE := 5.0
const TAPS_PER_SECOND := 3.4
const TAP := 0.4
# CLEANING. She draws a feeler through the crook of her front foot, as real ants do: how long
# that takes, in seconds, how often she does it, and how many strokes she makes.
const CLEANS_FOR := 4.0
const CLEANS_EVERY := 19.0
const STROKES := 4
# LAYING. She bends the end of her abdomen to the ground, the larva comes out, and she
# straightens up: until when, in seconds of Queen.LAYS_FOR. How far she bends, in radians, about
# the place where her waist is, as [x, height]. And how much she swells with pressing, how often.
const BENDS_UNTIL := 0.8
const BORN_UNTIL := 1.8
const BEND := 0.21
const WAIST_JOINT := Vector2(0.05, 0.225)
const PRESS_DEPTH := 0.075
const PRESSES_PER_SECOND := 1.6
# EATING. How often she bites and how far she nods, in radians. Where she holds the crumb, as
# (ahead, height), and how large it is at first, half across, in tiles. And how long it takes to
# get there from the jaws of the ant that has brought it, in seconds.
const BITES := 5
const NOD := 0.16
const CRUMB := Vector2(0.535, 0.185)
const CRUMB_RADIUS := 0.105
const HANDED_OVER_IN := 0.3
# HUNGRY, she gets thinner: her abdomen by up to so much when she starves, from this hunger on. And
# if nobody feeds her she lies there dead for so long, in seconds, paler, with her body so much
# lower, in body lengths, her head down, in radians, and her legs drawn in, before she fades.
const THINNER := 0.32
const THINNER_FROM := 0.35
# One who has founded her nest herself has an abdomen that is only so high at first, as a share.
const SLENDER := 0.72
# STEERED by the player: how wide her edge is, in body lengths of a worker and at least, in pixels, as with any ant (AntRenderer).
const MARK_WIDTH := 0.035
const MIN_MARK_PX := 2.5
# When she digs her head goes up and down so often in a second, and so far, in radians. And she bends down to a larva that she feeds, for so long, in seconds.
const RAKES_PER_SECOND := 3.2
const RAKES := 0.34
const FEEDS_FOR := 0.55
const FEEDS := 0.5
# A load of earth in her jaws, half across, in tiles.
const LOAD_RADIUS := 0.2
# The lumps that show where to bring it: how large, how far apart, both in tiles, and by how much they swell, as a share.
const LUMP_RADIUS := 0.13
const LUMPS_APART := 0.36
const LUMPS_BECKON := 0.18
const LUMPS_FAINT := 0.45
# How fast she fills out again when she has eaten, as a share of the whole in a second.
const FILLS_OUT := 0.55
const LIES_FOR := 90.0
const FADES_FOR := 8.0
const DEAD_PALER := 0.42
const DEAD_LOWER := -0.062
const DEAD_HEAD := 0.62
const LEGS_DRAWN_IN := 0.45
# BITTEN by the worm, she flinches: for so long, in seconds, so far, in body lengths, and so
# often a second. Every bite leaves a wound on her, at these places on her abdomen, along it
# and up, as shares of its size. Once the worm is gone they heal, one in so many seconds.
# There is no other sign of how much more she can take.
const FLINCHES_FOR := 0.5
const FLINCH := 0.022
const FLINCHES_PER_SECOND := 9.0
const WOUNDS: Array[Vector2] = [Vector2(-0.55, 0.15), Vector2(-0.1, -0.35), Vector2(0.3, 0.3), Vector2(-0.3, 0.55), Vector2(0.55, -0.2)]
const WOUND_RADIUS := 0.03
const HEALS_IN := 10.0


# One of her legs, and where its foot is.
class Leg:
	var hip: Vector3
	var rest: Vector3
	# Which side it is on, 1 or -1, and which of the two threes it belongs to.
	var side: float
	var is_second: bool
	# Where the foot is, in tiles: along the floor, and to the side.
	var foot := Vector2.ZERO
	# How far it is on its way from one place to the next, from 0 to 1. At 1 it stands there.
	var from := Vector2.ZERO
	var swung := 1.0
	var takes := 0.2
	# Where it would stand now if she did nothing, and how fast that place moves, in tiles a
	# second.
	var home := Vector2.ZERO
	var home_speed := Vector2.ZERO


# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# Her colours: the owning view's exports.
var colour := Color.BLACK
var stripe_colour := Color.WHITE
var meat_colour := Color.WHITE
var wound_colour := Color.BLACK
var dead_colour := Color.WHITE
# While she is still slender she has the colour that a young queen has outside, and in her jaws there may be earth.
var young_colour := Color.BLACK
var spoil_colour := Color.WHITE
# Her edge while the player steers her, and what that turns into the more she is hurt.
var mark_colour := Color.WHITE
var alarm_colour := Color.RED

var _seconds := 0.0
# Where she was before the last tick and is now, which way she faced, and how much longer she
# did what she did, all as [x, facing, time left].
var _before := Vector3.ZERO
var _now := Vector3.ZERO
var _was_doing := -1
# As drawn in this frame: where the middle of her body is over the floor, in tiles, how far she
# has turned round, from 0 for facing right to PI for facing left, how far she is through
# what she does, in seconds, and how far her body is from where it rests, in body lengths.
var _at := Vector2.ZERO
var _yaw := PI
# On her way to another chamber she goes along walls: where she was there before the last tick and is now, in tiles, how far she leans, in radians, and how far she
# has gone in all, along whatever is under her. Her feet are told from that, because it goes on where the wall bends.
var _places: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leaning: Array[float] = [0.0, 0.0]
var _rolling: Array[float] = [1.0, 1.0]
var _leans := 0.0
var _rolled := 1.0
var _along := 0.0
var _is_at := 0.0
var _shift := Vector2.ZERO
var _legs: Array[Leg] = []
# How far her head is down, in radians, and the angles of her feelers, the near one first.
var _head_down := 0.0
var _feelers: Array[Vector2] = [FEELS, FEELS]
# Whether there is somebody close to her head.
var _is_looking := false
# Until she cleans herself again, and how much longer she does, in seconds.
var _cleans_in := CLEANS_EVERY * 0.5
var _cleans_for := 0.0
# Where the crumb came from that she has been given last, in tiles, and how long ago, in seconds.
var _handed_from := Vector2.INF
var _handed_for := 0.0
# How often the worm that is here has bitten her, how many wounds she still has from any, and
# how much longer she flinches, in seconds.
var _bites := 0
var _wounds := 0.0
var _flinches_for := 0.0
# How long she is, in tiles, and on screen, in pixels, while she is being drawn.
var _length := Queen.LENGTH
var _length_px := 0.0
# How much longer she bends down to a larva, in seconds. And whether only her bright edge is being drawn, so many pixels wide, or 0.
var _feeds_for := 0.0
var _edge_px := 0.0
# How hungry she looks, from 0 to 1.
var _hunger := 0.0
# How long she has been lying there dead, in seconds, and what colour she has.
var _dead_for := 0.0
var _tint := Color.BLACK


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumb.
	driver.ticked.connect(_look)
	_length = world.nest.queen.length()
	_look()
	_look()
	_at = world.nest.queen.place
	_along = _at.x
	_yaw = acos(clampf(_now.y, -1.0, 1.0))
	_hunger = _how_hungry()
	if world.nest.queen.is_starved():
		_dead_for = LIES_FOR  # In a colony that was kept: nobody has to see her lie there again.
	for side: float in [1.0, -1.0]:
		for i in range(LEGS.size()):
			var leg := Leg.new()
			leg.hip = LEGS[i][0]
			leg.rest = LEGS[i][1]
			leg.side = side
			leg.is_second = (i % 2 == 0) != (side > 0.0)
			leg.home = _home_of(leg, _legs.size())
			leg.foot = leg.home
			_legs.append(leg)


# Notes down where she is, after every tick.
func _look() -> void:
	var queen := world.nest.queen
	_before = _now
	_now = Vector3(queen.place.x, queen.facing, queen.time_left)
	_places = [_places[1], queen.place]
	_leaning = [_leaning[1], queen.leans]
	_rolling = [_rolling[1], queen.rolled]
	if _rolling[0] * _rolling[1] < 0.0 and absf(angle_difference(_leaning[0], _leaning[1])) > PI / 2.0:
		# She has set off to another wall, and is told from there from now on (Movement._set_off): she leans the other way, faces the other way along it, and
		# stands on her head there. That looks the same, so what was before has to be told like that too.
		_leaning[0] += PI
		_rolling[0] = -_rolling[0]
		_before.y = -_before.y
		for leg in _legs:
			leg.foot.x = 2.0 * _along - leg.foot.x
			leg.from.x = 2.0 * _along - leg.from.x
			leg.home.x = 2.0 * _along - leg.home.x
	if queen.doing != _was_doing:
		_was_doing = queen.doing
		_before.z = queen.time_left  # It has nothing to do with what she did before.


# Without her colony she does not live either.
func _process(delta: float) -> void:
	if world.colony.is_dead and not world.colony.is_queen_dead:
		return
	delta *= driver.speed  # In a pause everything holds still.
	if world.nest.queen.is_starved():
		if _dead_for < LIES_FOR:
			_dead_for += delta
			queue_redraw()
		return
	_seconds += delta
	var queen := world.nest.queen
	_length = queen.length()
	_feeds_for = maxf(_feeds_for - delta, 0.0)
	var drawn := _before.lerp(_now, driver.blend())
	var was_at := _at
	_at = _places[0].lerp(_places[1], driver.blend())
	_leans = lerp_angle(_leaning[0], _leaning[1], driver.blend())
	_rolled = lerpf(_rolling[0], _rolling[1], driver.blend())
	var gone := (_at - was_at).dot(Vector2.from_angle(_leans)) if was_at.distance_to(_at) < _length else 0.0
	_along += gone
	_at.y += WaterRenderer.bobs(_at.x, _seconds) - queen.lift if queen.lift > 0.05 else 0.0
	_yaw = acos(clampf(drawn.y, -1.0, 1.0))
	_is_at = drawn.z
	_shift = Vector2(sin(_seconds * SWAY_RATE) * SWAY.x + sin(_seconds * SWAY_RATE * 2.3 + 1.0) * SWAY.x * 0.4,
		-absf(sin(_seconds * SWAY_RATE * 0.5)) * SWAY.y)
	_feel_bites(delta)
	_hunger = maxf(_how_hungry(), _hunger - FILLS_OUT * delta)
	if delta > 0.0:
		_step(delta)
		_clean(delta)
		_look_about(delta)
		_handed_for += delta
	queue_redraw()


func _feel_bites(delta: float) -> void:
	var worm := world.raids().worm
	var bites := worm.queen_bites if worm != null else 0
	if bites > _bites:
		_flinches_for = FLINCHES_FOR
		_wounds = maxf(_wounds, bites)
	elif bites == 0:
		_wounds = maxf(_wounds - delta / HEALS_IN, 0.0)
	_bites = bites
	_flinches_for = maxf(_flinches_for - delta, 0.0)


# Somebody has given her a crumb: it was here, in tiles.
func take_crumb(from: Vector2) -> void:
	_handed_from = from
	_handed_for = 0.0


# She gives something to a larva in front of her.
func feed() -> void:
	_feeds_for = FEEDS_FOR


# How much of a larva is out of her, from 0 to 1.
func birth_share(larva_id: int) -> float:
	var queen := world.nest.queen
	if queen.doing != Queen.Doing.LAYING or queen.larva_id != larva_id:
		return 1.0
	return clampf((_laying_for() - BENDS_UNTIL) / (BORN_UNTIL - BENDS_UNTIL), 0.0, 1.0)


# Where the end of her abdomen is now, in tiles.
func birth_place() -> Vector2:
	var end := _bent(Vector2(ABDOMEN[0] - ABDOMEN[2] * 0.9, ABDOMEN[1]))
	return _at + (Vector2(end.x * cos(_yaw), -end.y) * _length).rotated(_leans)


func _laying_for() -> float:
	return Queen.LAYS_FOR - _is_at


# How far her abdomen is bent to the ground now, in radians.
func _bend() -> float:
	if world.nest.queen.doing != Queen.Doing.LAYING:
		return 0.0
	return BEND * smoothstep(0.0, BENDS_UNTIL, _laying_for()) * (1.0 - smoothstep(BORN_UNTIL, Queen.LAYS_FOR, _laying_for()))


# --- How she moves --------------------------------------------------------------------------

# Her feet. Each stands where it is while her body goes on or turns, and steps on when it is
# too far behind.
func _step(delta: float) -> void:
	var longest := 0.0
	var next: Leg = null
	var is_stepping := false
	for i in range(_legs.size()):
		var leg := _legs[i]
		var home := _home_of(leg, i)
		if leg.home.distance_to(home) > _length * 0.5:
			# She lives too fast to be seen stepping.
			leg.foot = home
			leg.home_speed = Vector2.ZERO
			leg.swung = 1.0
		else:
			leg.home_speed = leg.home_speed.lerp((home - leg.home) / delta, minf(delta * 12.0, 1.0))
		leg.home = home
		if leg.swung < 1.0:
			leg.swung = minf(leg.swung + delta / leg.takes, 1.0)
			# It comes down as far ahead of where it belongs as it was behind.
			var ahead := leg.home_speed.limit_length(STEPS_AT_MOST * _length * 4.0) * leg.takes * (1.6 - leg.swung)
			leg.foot = leg.from.lerp(home + ahead, smoothstep(0.0, 1.0, leg.swung))
			is_stepping = is_stepping or leg.swung < 1.0
		var behind := leg.foot.distance_to(home)
		if behind > longest:
			longest = behind
			next = leg
	# Those that stand wait for the others to come down, unless one is so far behind that her leg
	# would not reach it any more.
	if next == null or next.swung < 1.0 or (is_stepping and longest < STEPS_AT_MOST * 1.2 * _length):
		return
	var speed := next.home_speed.length() / _length
	var is_moving := speed > 0.05
	if longest / _length < (minf(STEPS_AT + speed * STEPS_LATER, STEPS_AT_MOST) if is_moving else SHUFFLES_AT):
		return
	for leg in _legs:
		if leg == next or (is_moving and leg.is_second == next.is_second and leg.swung >= 1.0):
			leg.from = leg.foot
			leg.swung = 0.0
			leg.takes = clampf(longest / maxf(next.home_speed.length(), 1e-3) * 0.8, STEP_TIME.x, STEP_TIME.y)


# Where a foot belongs now, in tiles, along the floor and to the side. When she stands around
# that wanders a little, each foot's by itself, so that she takes a small step now and then.
func _home_of(leg: Leg, i: int) -> Vector2:
	var ahead := leg.rest.x + SHUFFLE * sin(_seconds * TAU / SHUFFLE_TIME + i * 2.1)
	var aside := leg.rest.z * leg.side
	return Vector2(_along, 0.0) + Vector2(ahead * cos(_yaw) - aside * sin(_yaw), aside * cos(_yaw) + ahead * sin(_yaw)) * _length


# She cleans herself when there is nothing else to do.
func _clean(delta: float) -> void:
	if world.nest.queen.doing != Queen.Doing.STANDING or _is_looking or _yaw * (PI - _yaw) > 1e-3:
		_cleans_for = maxf(_cleans_for - delta * 4.0, 0.0) if _cleans_for < 0.5 else 0.5
		return
	_cleans_in -= delta
	if _cleans_in <= 0.0:
		_cleans_in = CLEANS_EVERY
		_cleans_for = CLEANS_FOR
	_cleans_for = maxf(_cleans_for - delta, 0.0)


# From 0 to 1. One who founds a nest lives on her own body, so she gets thinner the less is left of that.
func _how_hungry() -> float:
	var founding := world.founding
	return clampf(1.0 - founding.body_left / founding.queen_body, 0.0, 1.0) if founding != null else world.nest.queen.hunger()


# How far her front foot is up at her feeler, from 0 to 1.
func _cleaning() -> float:
	return smoothstep(0.0, 0.5, _cleans_for) * (1.0 - smoothstep(CLEANS_FOR - 0.5, CLEANS_FOR, _cleans_for))


# Her head and her feelers, which go to whoever is close.
func _look_about(delta: float) -> void:
	var queen := world.nest.queen
	var head_down := HEAD_IDLES * (sin(_seconds * 0.53) * 0.6 + sin(_seconds * 1.31 + 1.0) * 0.4)
	var neck := _at + (Vector2(NECK.x * cos(_yaw), -NECK.y) * _length).rotated(_leans)
	var there := _somebody_near(neck + Vector2(cos(_yaw) * 0.2, 0.0) * _length)
	_is_looking = there != Vector2.INF
	if _is_looking:
		var ahead := (there.x - neck.x) * signf(cos(_yaw))
		head_down = clampf(atan2(there.y - neck.y, maxf(ahead, 0.15)), -LOOKS_UP, LOOKS_DOWN)
	if queen.doing == Queen.Doing.EATING:
		head_down = 0.12 + absf(sin((Queen.EATS_FOR - _is_at) / Queen.EATS_FOR * BITES * PI)) * NOD
	head_down = lerpf(head_down, 0.28, _cleaning())
	var is_digging := queen.walker != null and queen.walker.digging
	if is_digging:
		head_down = 0.1 + RAKES * sin(_seconds * RAKES_PER_SECOND * TAU)
	if _feeds_for > 0.0:
		head_down = FEEDS * sin(PI * _feeds_for / FEEDS_FOR)
	_head_down = move_toward(_head_down, head_down, HEAD_RATE * delta * (4.0 if queen.doing == Queen.Doing.EATING or is_digging or _feeds_for > 0.0 else 1.0))
	for i in range(_feelers.size()):
		var goal := FEELS + Vector2(sin(_seconds * (1.1 + i * 0.37)), sin(_seconds * (1.7 - i * 0.29) + 0.8)) * FEELER_SWING
		if queen.doing == Queen.Doing.FLEEING or queen.doing == Queen.Doing.BITTEN:
			goal = LAID_BACK + Vector2(sin(_seconds * 9.0 + i), 0.0) * 0.08
		elif _is_looking or queen.doing == Queen.Doing.COMING:
			goal = TAPS + Vector2(0.3, 1.0) * sin(_seconds * TAPS_PER_SECOND * TAU + i * 2.2) * TAP
		if i == 0:
			goal = goal.lerp(IS_CLEANED, _cleaning())
		_feelers[i] = _feelers[i].move_toward(goal, FEELER_RATE * delta)


# The nearest ant or larva that is close to her head and not behind it, in tiles, or INF.
func _somebody_near(head: Vector2) -> Vector2:
	var nearest := Vector2.INF
	var reach := LOOKS_FROM
	for ant in world.nest.ants:
		if ant.position.distance_to(head) < reach and (ant.position.x - head.x) * cos(_yaw) > -0.25:
			reach = ant.position.distance_to(head)
			nearest = ant.position
	for larva in world.colony.larvae:
		if larva.is_at_home() and larva.place.distance_to(head) < reach * 0.6 and (larva.place.x - head.x) * cos(_yaw) > -0.1:
			reach = larva.place.distance_to(head)
			nearest = larva.place
	return nearest


# --- Drawing her ----------------------------------------------------------------------------

func _draw() -> void:
	var queen := world.nest.queen
	var is_starved := queen.is_starved() and world.founding == null
	if _dead_for >= LIES_FOR or (queen.walker == null if world.founding != null else world.colony.is_queen_dead and not is_starved):
		return  # The worm has eaten her, or she has been lying there for long enough. Or she has still to come.
	_tint = young_colour.lerp(colour, queen.filled_out)
	if is_starved:
		_tint = Color(colour.lerp(dead_colour, DEAD_PALER * minf(_dead_for, 1.0)), clampf((LIES_FOR - _dead_for) / FADES_FOR, 0.0, 1.0))
		_lie_down(minf(_dead_for * 1.5, 1.0))
	# At the size she has on screen, then scaled back down, as in AntRenderer._draw_ant.
	var zoom := get_canvas_transform().get_scale().x
	_length_px = _length * tile_render_size * zoom
	var flinch := sin(_flinches_for * FLINCHES_PER_SECOND * TAU) * FLINCH * _flinches_for / FLINCHES_FOR
	draw_set_transform((_at + Vector2(flinch * _length, 0.0)) * tile_render_size, _leans, Vector2(1.0, _rolled) / zoom)
	if queen.is_led():
		# The bright edge first, all of it: the same as she is, only wider.
		var hurt := 1.0 - (world.founding.health if world.founding != null else queen.health)
		var own := _tint
		_tint = mark_colour.lerp(alarm_colour, clampf(hurt, 0.0, 1.0))
		_edge_px = maxf(MARK_WIDTH * _length_px * 0.5, MIN_MARK_PX)
		_draw_all_of_her()
		_edge_px = 0.0
		_tint = own
	_draw_all_of_her()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if world.founding != null and queen.is_led():
		if queen.walker.carried == Ant.Carried.SPOIL:
			_draw_where_it_goes(true)
		elif world.founding.shows_goal(queen.walker, world):
			_draw_where_it_goes(false)


# With earth in her jaws, while the shaft over her chamber is still open: the place where that belongs, as so many lumps as it takes. Those that lie there already are full, and the others beckon.
#
# As soon as she has a chamber one sees them faintly with nothing in her jaws as well, until she is shut in. So one knows what is still missing.
func _draw_where_it_goes(has_some: bool) -> void:
	var goal := world.founding.goal_for_dirt(world)
	if goal == Vector2.INF:
		return
	var needed := world.founding.loads_to_close
	for i in range(needed):
		var at := (goal + Vector2((i - (needed - 1) / 2.0) * LUMPS_APART, 0.0)) * tile_render_size
		var is_there := i < world.founding.loads
		var radius := LUMP_RADIUS * tile_render_size * (1.0 if is_there or not has_some else 1.0 + LUMPS_BECKON * sin(_seconds * 4.0 - i * 0.7))
		var plain := 1.0 if has_some else LUMPS_FAINT
		draw_circle(at, radius, Color(mark_colour, (0.85 if is_there else 0.16) * plain), true, -1.0, true)
		draw_arc(at, radius, 0.0, TAU, 24, Color(mark_colour, 0.9 * plain), 0.035 * tile_render_size, true)


func _draw_all_of_her() -> void:
	var edge_colour := _tint.darkened(EDGE_SHADE) if _edge_px == 0.0 else _tint
	# Whether the side is the near one that counts as 1 (Leg.side).
	var near := 1.0 if _yaw < PI / 2.0 else -1.0
	for leg in _legs:
		if leg.side != near:
			_draw_leg(leg, _tint.darkened(FAR_SHADE) if _edge_px == 0.0 else _tint, edge_colour)
	_draw_feeler(1, -near, _tint.darkened(FAR_SHADE) if _edge_px == 0.0 else _tint)
	_draw_abdomen(edge_colour)
	_draw_part(WAIST, edge_colour)
	_draw_part(THORAX, edge_colour)
	_draw_line([_seen(_body(WING_SCAR[0], WING_SCAR[1])), _seen(_body(WING_SCAR[2], WING_SCAR[3])), _seen(_body(WING_SCAR[4], WING_SCAR[5]))],
		edge_colour, LEG_WIDTH * _length_px)
	for leg in _legs:
		if leg.side == near and leg.hip != LEGS[0][0]:
			_draw_leg(leg, _tint, edge_colour)
	if _edge_px == 0.0:
		_draw_crumb()
	_draw_load()
	_draw_part(HEAD, edge_colour)
	_draw_feeler(0, near, _tint.lightened(0.08) if _edge_px == 0.0 else _tint)
	for leg in _legs:
		if leg.side == near and leg.hip == LEGS[0][0]:
			_draw_leg(leg, _tint, edge_colour)


# She has starved: her body sinks to the ground, and her legs go under it. `share` is how far that
# has got, from 0 to 1.
func _lie_down(share: float) -> void:
	_shift = Vector2(0.0, DEAD_LOWER * share)
	_head_down = maxf(_head_down, DEAD_HEAD * share)
	_flinches_for = 0.0
	_cleans_for = 0.0
	for i in range(_feelers.size()):
		_feelers[i] = _feelers[i].lerp(IS_CLEANED, share)
	for leg in _legs:
		leg.swung = 1.0
		var ahead := lerpf(leg.rest.x, lerpf(leg.rest.x, leg.hip.x, LEGS_DRAWN_IN), share)
		var aside := lerpf(leg.rest.z, leg.rest.z * (1.0 - LEGS_DRAWN_IN), share) * leg.side
		leg.foot = Vector2(_along, 0.0) + Vector2(ahead * cos(_yaw) - aside * sin(_yaw), aside * cos(_yaw) + ahead * sin(_yaw)) * _length


# A leg, with an edge, so that it can be told from the body behind it.
func _draw_leg(leg: Leg, leg_colour: Color, edge_colour: Color) -> void:
	var hip := _turned(_body(leg.hip.x, leg.hip.y, leg.hip.z * leg.side))
	var foot := Vector3((leg.foot.x - _along) / _length, LIFT * sin(PI * leg.swung) if leg.swung < 1.0 else 0.0, leg.foot.y / _length)
	var is_cleaning := _cleaning() > 0.0 and leg.hip == LEGS[0][0] and leg.side == (1.0 if _yaw < PI / 2.0 else -1.0)
	if is_cleaning:
		# Down the feeler from its elbow to its tip, and quickly back up again.
		var share := fposmod((CLEANS_FOR - _cleans_for) / CLEANS_FOR * STROKES, 1.0)
		var along := smoothstep(0.0, 0.7, share) * (1.0 - smoothstep(0.7, 1.0, share))
		var feeler := _feeler(0, leg.side)
		foot = foot.lerp(_turned(feeler[1].lerp(feeler[2], along)), _cleaning())
	foot = hip + (foot - hip).limit_length(LONGEST_LEG)
	var points := [_seen_at(hip), _seen_at(knee(hip, foot)), _seen_at(foot)]
	_draw_line(points, edge_colour, (LEG_WIDTH + EDGE_WIDTH) * _length_px)
	_draw_line(points, leg_colour, (LEG_WIDTH - EDGE_WIDTH * 0.5) * _length_px)


# Where the knee is between a hip and a foot: as far up as the two pieces of the leg let it.
static func knee(hip: Vector3, foot: Vector3) -> Vector3:
	var reach := foot - hip
	var distance := clampf(reach.length(), LOWER_LEG - UPPER_LEG + 0.01, LONGEST_LEG)
	var way := reach.normalized()
	var along := (UPPER_LEG * UPPER_LEG - LOWER_LEG * LOWER_LEG + distance * distance) / (2.0 * distance)
	var out := (Vector3.UP - way * way.y).normalized()
	return hip + way * along + out * sqrt(maxf(UPPER_LEG * UPPER_LEG - along * along, 0.0))


# A feeler as its base, elbow and tip, on her body. `i` is 0 for the near one.
func _feeler(i: int, side: float) -> Array[Vector3]:
	var angles := _feelers[i]
	var elbow := FEELER + Vector3(sin(angles.x) * FEELER_LENGTHS.x, cos(angles.x) * FEELER_LENGTHS.x, FEELER_SPREAD.x)
	var tip := elbow + Vector3(cos(angles.y) * FEELER_LENGTHS.y, -sin(angles.y) * FEELER_LENGTHS.y, FEELER_SPREAD.y)
	var points: Array[Vector3] = []
	for point: Vector3 in [FEELER, elbow, tip]:
		var on_head := _nodded(Vector2(point.x, point.y))
		points.append(_body(on_head.x, on_head.y, point.z * side))
	return points


func _draw_feeler(i: int, side: float, feeler_colour: Color) -> void:
	var points := _feeler(i, side).map(func(point: Vector3) -> Vector2: return _seen(point))
	_draw_line(points, feeler_colour, ANTENNA_WIDTH * _length_px)


# One part of her body, with its edge.
func _draw_part(part: Array[float], edge_colour: Color, swell := 1.0, tilt := 0.0) -> void:
	var centre := Vector2(part[0], part[1])
	if part == HEAD:
		centre = _nodded(centre)
		tilt = _head_down
	elif part == ABDOMEN:
		centre = _bent(centre)
	# Seen from ahead only its width shows, and from the side its length.
	var half := Vector2(Vector2(part[2] * (1.0 - (swell - 1.0) * SHORTER) * cos(_yaw), part[4] * swell * sin(_yaw)).length(), part[3] * swell)
	var middle := _seen(_body(centre.x, centre.y))
	var outline := PackedVector2Array()
	for point in AntShape.ellipse(Vector2.ZERO, half * _length_px + Vector2.ONE * _edge_px):
		outline.append(middle + point.rotated(tilt * cos(_yaw)))
	draw_colored_polygon(outline, _tint)
	outline.append(outline[0])
	draw_polyline(outline, edge_colour, maxf(EDGE_WIDTH * _length_px, AntShape.MIN_LINE_PX), true)


# Her abdomen swells and sinks as she breathes, or as she presses when she lays.
func _draw_abdomen(edge_colour: Color) -> void:
	var bend := _bend()
	var swell := 1.0 + lerpf(sin(_seconds * BREATHS_PER_SECOND * TAU) * BREATH_DEPTH,
		sin(_laying_for() * PRESSES_PER_SECOND * TAU) * PRESS_DEPTH, bend / BEND)
	swell *= 1.0 - THINNER * smoothstep(THINNER_FROM, 1.0, _hunger)
	swell *= lerpf(SLENDER, 1.0, world.nest.queen.filled_out)
	_draw_part(ABDOMEN, edge_colour, swell, -bend)
	if _edge_px > 0.0:
		return
	for along in STRIPES:
		# It goes all the way round her, and what is seen of it is the half that faces us.
		var ring := sqrt(1.0 - along * along) * 0.97
		var points: Array[Vector2] = []
		for i in range(STRIPE_POINTS + 1):
			var round_her := PI * (float(i) / STRIPE_POINTS * 2.0 - 1.0) * 0.5
			var aside := cos(round_her) * ring * (1.0 if _yaw < PI / 2.0 else -1.0)
			var place := _bent(Vector2(ABDOMEN[0] + ABDOMEN[2] * along, ABDOMEN[1] + ABDOMEN[3] * swell * ring * sin(round_her) * 0.96))
			points.append(_seen(_body(place.x, place.y, aside * ABDOMEN[4] * 0.6)))
		# When she faces us they lie one inside the other, and are hardly seen.
		_draw_line(points, Color(stripe_colour, clampf(absf(cos(_yaw)) * 1.6, 0.25, 1.0) * _tint.a), STRIPE_WIDTH * _length_px)
	for i in range(mini(ceili(_wounds), WOUNDS.size())):
		var wound := _bent(Vector2(ABDOMEN[0] + WOUNDS[i].x * ABDOMEN[2], ABDOMEN[1] + WOUNDS[i].y * ABDOMEN[3]))
		draw_circle(_seen(_body(wound.x, wound.y)), WOUND_RADIUS * _length_px, Color(wound_colour, minf(_wounds - i, 1.0)), true, -1.0, true)


# What she has been given. It comes over from the ant's jaws, waits until she has time for it,
# and gets smaller with every bite.
func _draw_crumb() -> void:
	var queen := world.nest.queen
	if queen.crumbs <= 0:
		return
	var left := _is_at / Queen.EATS_FOR if queen.doing == Queen.Doing.EATING else 1.0
	var held := _nodded(CRUMB)
	var middle := _seen(_body(held.x, held.y))
	if _handed_for < HANDED_OVER_IN and _handed_from != Vector2.INF:
		var from := (_handed_from - _at).rotated(-_leans) * _length_px / _length
		middle = from.lerp(middle, smoothstep(0.0, 1.0, _handed_for / HANDED_OVER_IN))
	var radius := CRUMB_RADIUS / _length * _length_px * sqrt(clampf(left, 0.0, 1.0))
	# She eats the seeds first (Queen).
	if world.foods().is_on and queen.seeds == 0:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(middle, radius * 1.2), false, meat_colour)
	else:
		FoodPictures.draw(self, queen.crumb_kind, 1, middle, radius)


# The earth that she has dug, or taken up.
func _draw_load() -> void:
	var walker := world.nest.queen.walker
	if walker == null or walker.carried != Ant.Carried.SPOIL:
		return
	var held := _nodded(CRUMB)
	var full := clampf(sqrt(walker.load_cells / float(world.hauling().cells_per_load(world.nest.terrain, true))), 0.5, 1.0)
	var middle := _seen(_body(held.x + 0.03, held.y))
	var half := Vector2.ONE * (LOAD_RADIUS / _length * _length_px * full + _edge_px)
	draw_texture_rect(CrumbTexture.get_texture(), Rect2(middle - half, half * 2.0), false, spoil_colour if _edge_px == 0.0 else _tint)


func _draw_line(points: Array, line_colour: Color, width: float) -> void:
	draw_polyline(PackedVector2Array(points), line_colour, maxf(width, AntShape.MIN_LINE_PX) + 2.0 * _edge_px, true)


# --- Where things are on her ----------------------------------------------------------------

# A point of her head when that is down or up, as (ahead, height).
func _nodded(point: Vector2) -> Vector2:
	return NECK + (point - NECK).rotated(-_head_down)


# And one of her abdomen when that is bent to the ground.
func _bent(point: Vector2) -> Vector2:
	return WAIST_JOINT + (point - WAIST_JOINT).rotated(_bend())


# A point of her body when she has shifted her weight, as (ahead, height, to the side).
func _body(ahead: float, height: float, aside := 0.0) -> Vector3:
	return Vector3(ahead + _shift.x, height + _shift.y, aside)


# The same as it lies in her chamber: (along the floor, height, toward us).
func _turned(point: Vector3) -> Vector3:
	return Vector3(point.x * cos(_yaw) - point.z * sin(_yaw), point.y, point.z * cos(_yaw) + point.x * sin(_yaw))


# Where such a point is seen, in pixels from the place where she stands.
func _seen_at(point: Vector3) -> Vector2:
	return Vector2(point.x + point.z * OBLIQUE, -point.y * (1.0 + minf(point.z, 0.0) * FAR_IS_LOWER)) * _length_px


func _seen(point: Vector3) -> Vector2:
	return _seen_at(_turned(point))
