# game/input/thumb_input.gd
# Turns one thumb on the screen into what the possessed ant is told each tick
# (DESIGN.md §11.1, §15 item 11). A touch does one of two things:
#
# - Dragged away from where it landed, it steers. That spot is the centre of a
#   floating stick: the ant crawls in the direction dragged, faster the further
#   from the centre.
# - Held still where it landed for dig_hold_time, it digs under the ant's feet.
#   From then on, sliding it without lifting aims the dig.
#
# Which one is settled once and then kept until the thumb lifts. So a drag
# brought back to its centre stops the ant without starting a dig, and a thumb
# that drifts during a long dig does not break the dig off.
#
# On desktop, holding the left mouse button stands in for the thumb.
class_name ThumbInput
extends Node

# A thumb has landed that steers from now on, here on the screen in design pixels.
signal landed(at: Vector2)

# What the touch being followed has turned out to be.
enum Gesture {
	NONE,    # No thumb is down.
	LANDED,  # Down, but not yet dragged, nor held for long enough.
	DRAG,    # Steering.
	DIG,     # Digging.
}

# Stands in for a touch index while the left mouse button is down. Real touch
# indices count up from 0.
const MOUSE := -1

# Set by the owning view before this enters the tree.
var driver: WorldDriver
# Whether there is an ant to steer. Off while the whole colony is watched: a thumb on
# the screen means nothing then.
var is_steering := true:
	set(steers):
		is_steering = steers
		_gesture = Gesture.NONE
		_aim = Vector2.ZERO
# From the "input" section of tuning.json, which explains them. The distances
# are in design pixels, as are the positions of events once Godot has fitted
# the screen to the design resolution (DESIGN.md §2.6), so a drag of the same
# length feels the same on any screen of the same size.
var full_speed_drag: float = 0.0
var drag_deadzone: float = 0.0
var dig_hold_time: float = 0.0
var dig_aim_distance: float = 0.0
var dig_aim_step_deg: float = 0.0

var _gesture := Gesture.NONE
# The touch being followed: its index, or MOUSE.
var _pointer := MOUSE
# Where it landed, and how far it is from there now.
var _centre := Vector2.ZERO
var _drag := Vector2.ZERO
# Seconds since it landed, counted only until its gesture is settled.
var _held := 0.0
# Where the dig is aimed, as a unit vector. Zero is not aimed: straight in.
var _aim := Vector2.ZERO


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


# A thumb held still sends no events, so the wait before digging is counted
# here.
func _process(delta: float) -> void:
	if _gesture != Gesture.LANDED:
		return
	_held += delta
	if _held >= dig_hold_time:
		_gesture = Gesture.DIG
		_tell_driver()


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
	_held = 0.0
	_aim = Vector2.ZERO
	landed.emit(at)
	_tell_driver()


func _move(pointer: int, to: Vector2) -> void:
	if _gesture == Gesture.NONE or pointer != _pointer:
		return
	_drag = to - _centre
	if _gesture == Gesture.LANDED and _drag.length() > drag_deadzone:
		_gesture = Gesture.DRAG
	elif _gesture == Gesture.DIG:
		_aim = _aim_after_moving()
	_tell_driver()


func _lift(pointer: int) -> void:
	if pointer != _pointer:
		return
	_gesture = Gesture.NONE
	_aim = Vector2.ZERO
	_tell_driver()


# The only place input is handed over. Always a new TickInput, never the last
# one changed, so each stays a record of what the ant was told (sim/tick_input.gd).
func _tell_driver() -> void:
	if not is_steering:
		return
	driver.input = TickInput.new(_steering(), _gesture == Gesture.DIG, _aim)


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


# Where the dig is aimed now that the thumb has moved. Sliding it as far as
# dig_aim_distance from the centre aims the dig that way; bringing it back
# inside the dead zone digs straight in again. Aiming takes a longer slide than
# steering because a thumb pressed down for a long dig drifts.
#
# Once set, the aim holds until the thumb has swung dig_aim_step_deg away from
# it. Every change of aim brings fresh soil into the bite, and a resting thumb
# trembles by a degree or two: followed exactly, that makes a bite take a
# quarter to a half longer.
func _aim_after_moving() -> Vector2:
	var distance := _drag.length()
	if distance <= drag_deadzone:
		return Vector2.ZERO
	var direction := _drag / distance
	if _aim == Vector2.ZERO:
		return direction if distance >= dig_aim_distance else Vector2.ZERO
	return direction if absf(_aim.angle_to(direction)) >= deg_to_rad(dig_aim_step_deg) else _aim
