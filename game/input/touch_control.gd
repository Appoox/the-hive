# game/input/touch_control.gd
# A control that follows one finger, whichever finger it is. Every button and slider
# is built from this because Godot's own only listen to the mouse that it emulates
# from the first finger down. They would be dead while a thumb steers the ant, which
# is just when the scent is worth a look and tuning is worth doing.
#
# What the finger does here is up to _landed, _moved and _lifted. On desktop,
# holding the left mouse button stands in for a finger.
class_name TouchControl
extends Control

# Stands in for a touch index while the left mouse button is down, as in
# ThumbInput. Real touch indices count up from 0.
const MOUSE := -1

# The look they share.
const TEXT_COLOUR := Color(0.93, 0.9, 0.84)
const DIM_COLOUR := Color(0.93, 0.9, 0.84, 0.4)
# For whatever differs from tuning.json.
const CHANGED_COLOUR := Color(1.0, 0.72, 0.25)
const FILL_COLOUR := Color(1.0, 1.0, 1.0, 0.12)
const LIT_FILL_COLOUR := Color(1.0, 1.0, 1.0, 0.3)
# Behind the game's own signs and numbers: dark, so that they can be read on the pale
# surface too.
const DARK_FILL_COLOUR := Color(0.06, 0.04, 0.03, 0.5)

# Whether a finger is down here, and if so which: its touch index, or MOUSE.
var _is_held := false
var _pointer := MOUSE


func _init() -> void:
	# An event that _gui_input does not accept goes on to whatever is behind.
	# So a drag that started on the game keeps steering the ant when it wanders
	# over a tool.
	mouse_filter = Control.MOUSE_FILTER_PASS


func _gui_input(event: InputEvent) -> void:
	# Godot sends every touch a second time as a mouse event, marked as emulated.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(MOUSE, event.position)
		else:
			_release(MOUSE, event.position, event.canceled)
	elif event is InputEventMouseMotion:
		_drag(MOUSE, event.position)


func _notification(what: int) -> void:
	# If the app loses focus with a finger down, the lift may never be reported.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _is_held:
		_is_held = false
		_lifted(Vector2.ZERO, true)


# The first finger to land is followed until it lifts, and any other is ignored
# meanwhile. If the same one lands again, its lift was never reported.
func _press(pointer: int, at: Vector2) -> void:
	if _is_held and pointer != _pointer:
		return
	_is_held = true
	_pointer = pointer
	accept_event()
	_landed(at)


func _drag(pointer: int, to: Vector2) -> void:
	if not _is_held or pointer != _pointer:
		return
	accept_event()
	_moved(to)


func _release(pointer: int, at: Vector2, canceled: bool) -> void:
	if not _is_held or pointer != _pointer:
		return
	_is_held = false
	accept_event()
	_lifted(at, canceled)


# Whether a finger is on it now.
func is_held() -> bool:
	return _is_held


# For the kinds of control to fill in. Positions are measured from the control's
# top left corner, and may be outside it.
func _landed(_at: Vector2) -> void:
	pass


func _moved(_to: Vector2) -> void:
	pass


# `canceled` when the phone took the touch over, for a system gesture say, or it
# ended unreported.
func _lifted(_at: Vector2, _canceled: bool) -> void:
	pass


# The part of the screen that controls keep to, in design pixels: all of it, but
# for a strip at the end where a phone held sideways has the hole for its camera.
static func safe_area(viewport: Viewport) -> Rect2:
	var screen := viewport.get_visible_rect()
	if not OS.has_feature("mobile"):
		return screen
	# Given in the screen's own pixels.
	var design_pixels := screen.size.x / DisplayServer.window_get_size().x
	var area := DisplayServer.get_display_safe_area()
	return Rect2(Vector2(area.position) * design_pixels, Vector2(area.size) * design_pixels)
