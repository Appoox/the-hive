# game/input/thumb_input.gd
# Turns one thumb on the screen into what the possessed ant is told each tick
# (DESIGN.md §11.1, §15 item 11). A touch does one of two things:
#
# - Dragged along the ground, or away from it, it steers. Where it landed is the centre of a
#   floating stick: the ant crawls in the direction dragged, faster the further from the
#   centre.
# - Dragged into the ground under the ant it digs, by strokes: each one is a bite, that way. Outside the same goes for
#   something that lies under the snow right beside it (Snow).
#   The thumb can lift in between, or rub to and fro. (Until v0.5 it dug while it was held
#   still. The player tried both, and strokes feel better.)
#
# Up on a plant (Climbing) there are two more, both for cutting it (Cutting):
# - Strokes into a stem or a twig gnaw at it. But a thumb that stays out there instead of coming back wants to get round it, and steers.
# - On a leaf a thumb that sets off in an arc cuts: the ant turns with it.
#
# And while strangers have hold of the ant (Brawl) the thumb still steers, but each time that it is jerked to or fro the ant tugs as well, to get loose.
#
# In the garden (Garden) strokes into the ground pull out mould instead of digging, where there is some, and a thumb that rubs to and fro where a leaf lies chews that.
#
# Which one is settled once and then kept until the thumb lifts. So a drag brought back to
# its centre stops the ant without starting a dig, and a thumb that strays while it rubs
# does not make the ant run off.
#
# On desktop, holding the left mouse button stands in for the thumb.
class_name ThumbInput
extends Node

# A thumb has landed that steers from now on, here on the screen in design pixels.
signal landed(at: Vector2)

# What the touch being followed has turned out to be.
enum Gesture {
	NONE,    # No thumb is down.
	LANDED,  # Down, but not yet dragged far enough to tell which it is.
	DRAG,    # Steering.
	STROKE,  # Digging, or gnawing at a stem.
	ARC,     # Cutting round through a leaf.
}

# Stands in for a touch index while the left mouse button is down. Real touch
# indices count up from 0.
const MOUSE := -1
# How long after a stroke of the thumb the next one belongs to the same dig, in seconds, and
# how far its way may then differ from the last one's, in radians, whatever the ant stands on
# by now: it may be on its way into the hole.
const DIGS_ON_FOR := 0.6
const SAME_WAY := PI / 3.0
# How much of a stroke's length the thumb has to come back before it can make another without
# lifting, as a share.
const COMES_BACK := 0.5
# At a stem a thumb that has not come back so long after a stroke steers, in seconds.
const HOLDS_ON := 0.16
# The thumb's way is looked at again every so many design pixels: a millimetre. It draws an arc if it has turned by so much before it has got that
# far, in radians and in design pixels, and none of that was a corner, sharper than this. Further on it steers.
const ARC_STEP := 15.0
const ARC_FROM := 0.6
const ARC_WITHIN := 170.0
const CORNER := 1.1

# Set by the owning view before this enters the tree.
var driver: WorldDriver
# Whether there is an ant to steer. Off while the whole colony is watched: a thumb on
# the screen means nothing then.
var is_steering := true:
	set(steers):
		is_steering = steers
		_gesture = Gesture.NONE
		_aim = Vector2.ZERO
		_since_stroke = INF
# From the "input" section of tuning.json, which explains them. The distances
# are in design pixels, as are the positions of events once Godot has fitted
# the screen to the design resolution (DESIGN.md §2.6), so a drag of the same
# length feels the same on any screen of the same size.
var full_speed_drag: float = 0.0
var drag_deadzone: float = 0.0
var dig_aim_step_deg: float = 0.0
# How long a stroke is, and how far its way may be from straight into the ground, in radians,
# for a drag to be one.
var stroke_length: float = 0.0
var stroke_angle: float = 0.0

var _gesture := Gesture.NONE
# The touch being followed: its index, or MOUSE.
var _pointer := MOUSE
# Where it landed, and how far it is from there now.
var _centre := Vector2.ZERO
var _drag := Vector2.ZERO
# Where the dig is aimed, as a unit vector. Zero is not aimed: straight in.
var _aim := Vector2.ZERO
# How long ago the last stroke was, in seconds, where on the screen the next one sets off, or
# how far the last one went, and whether the thumb is still on that.
var _since_stroke := INF
# Of an arc: where the thumb's way was last looked at, which way it went there, in radians, or INF, how far it has come since it landed, and how
# far it has turned, in radians.
var _arc_at := Vector2.ZERO
var _arc_way := INF
var _arc_length := 0.0
var _arc_turned := 0.0
var _stroke_from := Vector2.ZERO
var _is_stroke_made := false
# Where on the screen the last jerk ended or the next one begins, and which way that went, or zero before the first.
var _jerk_from := Vector2.ZERO
var _jerk_way := Vector2.ZERO


# The thumb that has been steering stays down while everything that is shown is built anew (NestView._show_other_nest). This one goes on where that one was.
func go_on_from(before: ThumbInput) -> void:
	if before._gesture != Gesture.DRAG:
		return
	_gesture = Gesture.DRAG
	_pointer = before._pointer
	_centre = before._centre
	_drag = before._drag
	_tell_driver()


# Unhandled, so that anything on top of the game, such as the sliders of the
# tuning overlay (§15 item 12), gets a touch first, and moving a slider does
# not also steer the ant.
func _unhandled_input(event: InputEvent) -> void:
	# By default Godot sends every touch a second time as a mouse event, marked
	# as emulated. Skipping those keeps one thumb from being followed twice.
	if event.device == InputEvent.DEVICE_ID_EMULATION or not is_steering:
		return
	if event is InputEventScreenTouch:
		# A touch the phone takes over, for a system gesture say, also arrives
		# as no longer pressed.
		if event.pressed:
			_land(event.index, event.position)
		else:
			_lift(event.index)
	elif event is InputEventScreenDrag:
		_move(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_land(MOUSE, event.position)
		else:
			_lift(MOUSE)
	elif event is InputEventMouseMotion:
		_move(MOUSE, event.position)


# A dig is over when no other stroke has followed for a while, and there is no event for that.
func _process(delta: float) -> void:
	if not _is_stroking():
		return
	_since_stroke += delta
	if _gesture == Gesture.STROKE and _is_stroke_made and _since_stroke >= HOLDS_ON and _is_on_plant():
		_gesture = Gesture.DRAG
		_since_stroke = INF
	if not _is_stroking():
		_aim = Vector2.ZERO
		_tell_driver()  # The next stroke is a new dig.


func _notification(what: int) -> void:
	# If the app loses focus with a thumb down, the lift may never be reported,
	# and the ant would crawl on with nobody steering it.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_lift(_pointer)


# One thumb steers (§11.1): the first to land, until it lifts. Any other finger
# is ignored meanwhile. If the same one lands again, its lift was never
# reported, so it starts afresh instead of staying stuck.
func _land(pointer: int, at: Vector2) -> void:
	if _gesture != Gesture.NONE and pointer != _pointer:
		return
	_pointer = pointer
	_gesture = Gesture.LANDED
	_centre = at
	_drag = Vector2.ZERO
	if not _is_stroking():
		_aim = Vector2.ZERO
	_stroke_from = at
	_is_stroke_made = false
	_arc_at = at
	_arc_way = INF
	_arc_length = 0.0
	_arc_turned = 0.0
	_jerk_from = at
	_jerk_way = Vector2.ZERO
	landed.emit(at)
	_tell_driver()


func _move(pointer: int, to: Vector2) -> void:
	if _gesture == Gesture.NONE or pointer != _pointer:
		return
	_drag = to - _centre
	if _gesture == Gesture.LANDED and _drag.length() > drag_deadzone:
		if not _is_into_ground(_drag):
			_gesture = Gesture.DRAG
			_since_stroke = INF
		elif _drag.length() >= stroke_length:
			_gesture = Gesture.STROKE
			_make_stroke(to)
	elif _gesture == Gesture.STROKE:
		_go_on_stroking(to)
	if _gesture in [Gesture.LANDED, Gesture.DRAG, Gesture.ARC]:
		_may_draw_arc(to)
	_may_jerk(to)
	_tell_driver()


func _lift(pointer: int) -> void:
	if pointer != _pointer:
		return
	_gesture = Gesture.NONE
	if not _is_stroking():
		_aim = Vector2.ZERO
	_tell_driver()


# Whether there is a thumb on the screen that does something.
func is_down() -> bool:
	return _gesture != Gesture.NONE


func _is_stroking() -> bool:
	return _since_stroke < DIGS_ON_FOR


# Whether a drag sets off into the ground under the ant, or goes on with the strokes that the
# thumb has been making.
func _is_into_ground(drag: Vector2) -> bool:
	if _is_stroking() and absf(_aim.angle_to(drag)) <= SAME_WAY:
		return true
	var ant := driver.possessed_ant()
	if ant == null or ant.was_held:
		return false
	if ant.plant_id >= 0:
		var into := driver.world.cutting().way_to_gnaw(ant, driver.world)
		return into != Vector2.ZERO and absf(into.angle_to(drag)) <= stroke_angle
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		# Outside there is nothing to dig but what lies under the snow, and only right beside the ant.
		var way := driver.world.snow().way_to_dig(ant, driver.world)
		return way != Vector2.ZERO and absf(way.angle_to(drag)) <= stroke_angle
	return ant.is_on_surface() and absf((-ant.normal).angle_to(drag)) <= stroke_angle


# The thumb has gone as far as a stroke is long, and is here now. Its way is where the ant digs.
func _make_stroke(to: Vector2) -> void:
	var way := (to - _stroke_from).normalized()
	# A thumb never makes the same stroke twice. The aim stays until one has swung
	# dig_aim_step_deg away from it, because every change of aim brings fresh soil into the
	# bite. Followed exactly, that makes a bite take a quarter to a half longer.
	if not _is_stroking() or absf(_aim.angle_to(way)) >= deg_to_rad(dig_aim_step_deg):
		_aim = way
	_since_stroke = 0.0
	_is_stroke_made = true
	_stroke_from = to
	driver.stroke()


# The thumb is still down after a stroke. It has to come back some of the way before it can
# make another, or one long one would be many.
func _go_on_stroking(to: Vector2) -> void:
	var ahead := (to - _stroke_from).dot(_aim)
	if _is_stroke_made:
		if ahead > 0.0:
			_stroke_from = to
		elif -ahead >= stroke_length * COMES_BACK:
			_is_stroke_made = false
			_stroke_from = to
	elif ahead < 0.0:
		_stroke_from = to  # It is still coming back.
	elif to.distance_to(_stroke_from) >= stroke_length:
		_make_stroke(to)


# A stroke any way at all while the ant is held. The next one has to go back again, or a long one would be many.
#
# Over a leaf that lies in the garden the same is rubbing (Garden): the first stroke of it only says which way, because whoever just walks past makes one as well.
func _may_jerk(to: Vector2) -> void:
	var ant := driver.possessed_ant()
	var is_rubbing := ant != null and not ant.was_held and driver.world.garden().can_rub(ant, driver.world.nest)
	if ant == null or not (ant.was_held or is_rubbing):
		_jerk_from = to
		_jerk_way = Vector2.ZERO
		return
	var way := to - _jerk_from
	if way.dot(_jerk_way) > 0.0:
		_jerk_from = to
	elif way.length() >= stroke_length:
		var is_first := _jerk_way == Vector2.ZERO
		_jerk_way = way.normalized()
		_jerk_from = to
		if ant.was_held or not is_first:
			driver.tug()


func _is_on_plant() -> bool:
	var ant := driver.possessed_ant()
	return ant != null and ant.plant_id >= 0


# On a leaf a thumb that sets off in an arc cuts from then on, until it lifts, and whatever it turns the ant turns too.
func _may_draw_arc(to: Vector2) -> void:
	var step := to - _arc_at
	if step.length() < ARC_STEP or (_gesture != Gesture.ARC and _arc_length > ARC_WITHIN):
		return
	var way := step.angle()
	var turned := angle_difference(_arc_way, way) if _arc_way < INF else 0.0
	_arc_at = to
	_arc_way = way
	_arc_length += step.length()
	if absf(turned) > CORNER:
		turned = 0.0
		if _gesture != Gesture.ARC:
			_arc_turned = 0.0
	if _gesture == Gesture.ARC:
		# Back and forth is no arc: what goes the other way round does not count, and neither does more than it takes.
		if signf(turned) == signf(_arc_turned) and absf(_arc_turned) < Cutting.HALF_ROUND:
			driver.arc(turned)
			_arc_turned += turned
		return
	_arc_turned += turned
	if absf(_arc_turned) < ARC_FROM:
		return
	var ant := driver.possessed_ant()
	if ant == null or not driver.world.cutting().can_slice(ant, driver.world):
		_arc_length = INF  # There is nothing to cut here, so it steers.
		return
	_gesture = Gesture.ARC
	driver.arc(_arc_turned)


# The only place input is handed over. Always a new TickInput, never the last
# one changed, so each stays a record of what the ant was told (sim/tick_input.gd).
func _tell_driver() -> void:
	if not is_steering:
		return
	driver.input = TickInput.new(_steering(), _is_stroking(), _aim)
	driver.input.strokes = 0  # The driver counts them.


# The drag as the sim takes it: a direction in tile space, of length 0 to 1.
# Screen and tile space point the same way, so only the length changes. It
# grows from 0 at the edge of the dead zone, so the ant eases into a crawl
# there rather than jumping to part of its speed.
func _steering() -> Vector2:
	var distance := _drag.length()
	if _gesture != Gesture.DRAG or distance <= drag_deadzone:
		return Vector2.ZERO
	var strength := 1.0
	if distance < full_speed_drag:
		strength = (distance - drag_deadzone) / (full_speed_drag - drag_deadzone)
	return _drag / distance * strength
