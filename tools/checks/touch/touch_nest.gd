# Runs nest_view.tscn at 20 Hz and sends
# it real touch and mouse events through Input, as the OS would.
extends SceneTree
var _file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))

var _view
var _driver
var _ant
var _thumb
var _fails := 0
var _checks := 0

func _initialize():
	Engine.physics_ticks_per_second = 20
	_run()

func _ok(what: String, passed: bool, seen = "") -> void:
	_checks += 1
	if not passed: _fails += 1
	print("%s  %s%s" % ["ok  " if passed else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])

func _frames(n: int):
	for i in range(n): await process_frame

func _touch(index: int, pressed: bool, pos: Vector2, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.canceled = canceled
	e.position = pos
	Input.parse_input_event(e)

func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	Input.parse_input_event(e)

func _button(pressed: bool, pos: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.device = InputEvent.DEVICE_ID_MOUSE
	e.button_index = which
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)

func _motion(pos: Vector2, mask := MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.device = InputEvent.DEVICE_ID_MOUSE
	e.button_mask = mask
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)

func _run():
	await process_frame
	_view = load("res://game/nest_view/nest_view.tscn").instantiate(); _view.begins_at_once = true
	root.add_child(_view)
	await _frames(3)
	_driver = _view._driver
	_ant = _driver.world.find_ant(_driver.world.possessed_id)
	for child in _view.get_children():
		if child is ThumbInput: _thumb = child
	print("window ", root.size, "  design area ", root.get_visible_rect().size, "  ticking ", _driver.ticking,
		"  emulate mouse from touch ", Input.emulate_mouse_from_touch)
	var k: float = root.get_visible_rect().size.y / float(root.size.y)   # design px per window px
	var c := Vector2(root.size) * 0.4

	_ok("nothing down: the ant is told nothing", _driver.input.move == Vector2.ZERO and not _driver.input.dig)

	# --- steering
	_driver.world._movement.place(_ant, _driver.world.nest.terrain, Vector2(31.2, 5.3)); _ant.facing_sign = 1; _ant.heading = 0.0; await _frames(3)
	var x0: float = _ant.position.x
	_touch(0, true, c); await _frames(2)
	_drag(0, c + Vector2(135, 0) / k); await _frames(1)
	_ok("a 135 px drag right is full speed right", _driver.input.move.is_equal_approx(Vector2(1, 0)), _driver.input.move)
	await _frames(60)
	_ok("one second of it crawls crawl_speed tiles, give or take a tick", absf(_ant.position.x - x0 - _file["movement"]["crawl_speed"]) <= 0.05 * _file["movement"]["crawl_speed"] + 0.01, "%.2f tiles" % (_ant.position.x - x0))
	_drag(0, c + Vector2(-67.5, 0) / k); await _frames(1)
	_ok("67.5 px the other way is half speed left", _driver.input.move.is_equal_approx(Vector2(-0.5, 0)), _driver.input.move)
	_drag(0, c + Vector2(0, -400) / k); await _frames(1)
	_ok("far past full speed is still full speed", _driver.input.move.is_equal_approx(Vector2(0, -1)), _driver.input.move)
	_drag(0, c + Vector2(16, 0) / k); await _frames(1)
	_ok("just past the dead zone barely moves", _driver.input.move.x > 0.0 and _driver.input.move.x < 0.02, _driver.input.move)
	_drag(0, c + Vector2(5, 0) / k); await _frames(60)
	_ok("dragged back to the centre: stops, and never digs", _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_touch(0, false, c); await _frames(1)
	var rest: Vector2 = _ant.position
	await _frames(30)
	_ok("lifted: the ant stays put", _ant.position == rest and _driver.input.move == Vector2.ZERO)

	# --- digging
	_touch(0, true, c); await _frames(60)
	_ok("held still for a second: nothing", _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_drag(0, c + Vector2(3, 30) / k); await _frames(2)
	_ok("30 px into the ground: not a stroke yet, and no steering either", not _driver.input.dig and _driver.input.move == Vector2.ZERO)
	_drag(0, c + Vector2(0, 60) / k); await _frames(1)
	_ok("60 px: a stroke, straight down", _driver.input.dig and _driver.input.aim.is_equal_approx(Vector2(0, 1)) and _driver.input.move == Vector2.ZERO, _driver.input.aim)
	_drag(0, c + Vector2(120, 90) / k); await _frames(1)
	_ok("straying sideways after it does not steer", _driver.input.move == Vector2.ZERO and _driver.input.aim.is_equal_approx(Vector2(0, 1)))
	_drag(0, c + Vector2(120, 20) / k); await _frames(1); _drag(0, c + Vector2(128, 80) / k); await _frames(1)
	_ok("back and down again, 8 degrees off: the aim holds", _driver.input.aim.is_equal_approx(Vector2(0, 1)), _driver.input.aim)
	_drag(0, c + Vector2(128, 20) / k); await _frames(1); _drag(0, c + Vector2(168, 80) / k); await _frames(1)
	_ok("and 34 degrees off: the aim follows", absf(rad_to_deg(_driver.input.aim.angle_to(Vector2(40, 60)))) < 0.5, _driver.input.aim)
	_touch(0, false, c); await _frames(6)
	_ok("lifted for 0.1 s: the dig goes on, for the next stroke", _driver.input.dig)
	await _frames(45)
	_ok("for 0.8 s: it is over, and no aim is left", not _driver.input.dig and _driver.input.aim == Vector2.ZERO)
	_touch(0, true, c); await _frames(2); _drag(0, c + Vector2(135, 0) / k); await _frames(1)
	_ok("a drag that steers never aims", _driver.input.aim == Vector2.ZERO and _driver.input.move.is_equal_approx(Vector2(1, 0)))
	_drag(0, c + Vector2(0, 135) / k); await _frames(1)
	_ok("nor does it dig when it turns into the ground", not _driver.input.dig and _driver.input.move.is_equal_approx(Vector2(0, 1)))
	_touch(0, false, c); await _frames(1)
	_touch(0, true, c); await _frames(5); _touch(0, false, c); await _frames(30)
	_ok("a quick tap does nothing", not _driver.input.dig and _driver.input.move == Vector2.ZERO)
	_driver.world._movement.place(_ant, _driver.world.nest.terrain, Vector2(33.0, 5.3)); await _frames(3)

	# --- more than one finger
	_touch(0, true, c); await _frames(1)
	_drag(0, c + Vector2(200, 0) / k); await _frames(1)
	_touch(1, true, c + Vector2(100, 200) / k); await _frames(1)
	_drag(1, c + Vector2(-300, 200) / k); await _frames(1)
	_ok("a second finger does not steer", _driver.input.move.is_equal_approx(Vector2(1, 0)), _driver.input.move)
	_touch(1, false, c); await _frames(1)
	_ok("nor stop the first by lifting", _driver.input.move.is_equal_approx(Vector2(1, 0)), _driver.input.move)
	_touch(1, true, c); await _frames(1)
	_touch(0, false, c); await _frames(1)
	_ok("the first lifts: stops, although the second is down", _driver.input.move == Vector2.ZERO)
	_drag(1, c + Vector2(-300, 0) / k); await _frames(30)
	_ok("the second does not take over", _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_touch(1, false, c); await _frames(1)

	# --- touches that end badly
	_touch(0, true, c); await _frames(1); _drag(0, c + Vector2(200, 0) / k); await _frames(1)
	_touch(0, false, c, true); await _frames(1)
	_ok("a touch the system cancels: stops", _driver.input.move == Vector2.ZERO)
	_touch(0, true, c); await _frames(1); _drag(0, c + Vector2(200, 0) / k); await _frames(1)
	_touch(0, true, c + Vector2(0, 100) / k); await _frames(1)
	_ok("landing again without a lift: starts afresh", _driver.input.move == Vector2.ZERO)
	_drag(0, c + Vector2(300, 100) / k); await _frames(1)
	_ok("and steers from the new centre", _driver.input.move.is_equal_approx(Vector2(1, 0)), _driver.input.move)
	notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await _frames(1)
	_ok("the app loses focus: stops", _driver.input.move == Vector2.ZERO)
	_drag(0, c + Vector2(300, 0) / k); await _frames(1)
	_ok("and stays stopped until a new touch", _driver.input.move == Vector2.ZERO)
	_touch(0, false, c); await _frames(1)

	# --- mouse
	_motion(c + Vector2(50, 0) / k, 0); await _frames(1)
	_ok("moving the mouse with no button: nothing", _driver.input.move == Vector2.ZERO)
	_button(true, c, MOUSE_BUTTON_RIGHT); await _frames(1); _motion(c + Vector2(200, 0) / k, MOUSE_BUTTON_MASK_RIGHT); await _frames(20)
	_ok("the right button does nothing", _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_button(false, c, MOUSE_BUTTON_RIGHT); await _frames(1)
	_button(true, c); await _frames(1); _motion(c + Vector2(0, -135) / k); await _frames(1)
	_ok("a left-button drag steers", _driver.input.move.is_equal_approx(Vector2(0, -1)), _driver.input.move)
	_button(false, c); await _frames(1)
	_ok("and stops on release", _driver.input.move == Vector2.ZERO)
	_driver.world._movement.place(_ant, _driver.world.nest.terrain, Vector2(33.0, 5.3)); await _frames(3)
	_button(true, c); await _frames(1); _motion(c + Vector2(0, 80) / k); await _frames(1)
	_ok("a stroke with the left button digs", _driver.input.dig and _driver.input.aim.is_equal_approx(Vector2(0, 1)), _driver.input.aim)
	_button(false, c); await _frames(50)

	# --- emulated duplicates, both ways round
	var seen := []
	for setting in [[true, false], [false, true]]:
		Input.emulate_mouse_from_touch = setting[0]
		Input.emulate_touch_from_mouse = setting[1]
		if setting[0]:
			_touch(0, true, c); await _frames(1)
			seen.append(_thumb._pointer)
			_drag(0, c + Vector2(135, 0) / k); await _frames(1)
		else:
			_button(true, c); await _frames(1)
			seen.append(_thumb._pointer)
			_motion(c + Vector2(135, 0) / k); await _frames(1)
		seen.append(_driver.input.move.is_equal_approx(Vector2(1, 0)))
		if setting[0]: _touch(0, false, c)
		else: _button(false, c)
		await _frames(1)
		seen.append(_driver.input.move == Vector2.ZERO)
	_ok("emulated copies are ignored, whichever way they are made", seen == [0, true, true, -1, true, true], seen)
	Input.emulate_mouse_from_touch = true
	Input.emulate_touch_from_mouse = false

	# Writing the colony down takes a moment. So it waits for the thumb to let go, but not for ever.
	_touch(0, true, c); await _frames(1); _drag(0, c + Vector2(135, 0)); await _frames(2); _view._until_keep = 0.01; await _frames(10)
	var waits: bool = _view._until_keep < 0.0
	_touch(0, false, c); await _frames(3); _ok("the colony is kept as soon as the thumb lets go", waits and _view._until_keep > 50.0, _view._until_keep)
	_touch(0, true, c); await _frames(1); _drag(0, c + Vector2(135, 0)); await _frames(2); _view._until_keep = -14.95; await _frames(10)
	_ok("and after a while also while it steers", _view._until_keep > 50.0, _view._until_keep); _touch(0, false, c); await _frames(2)

	print("%d checks, %d failed" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)
