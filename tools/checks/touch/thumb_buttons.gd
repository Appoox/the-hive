# The two buttons for the free thumb: how far apart they are, that a thumb which slides up from the lower one does not raise the alarm, on either side. args: out=<dir> for a picture
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func scale() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(at: Vector2, pressed: bool, index := 1) -> void:
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at * scale(); Input.parse_input_event(e)
func drag(at: Vector2, index := 1) -> void:
	var e := InputEventScreenDrag.new(); e.index = index; e.position = at * scale(); Input.parse_input_event(e)
func middle(button: Control) -> Vector2: return button.global_position + button.size / 2.0
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; world.raids().next_in = 1e9; var ant := world.find_ant(world.possessed_id); var screen := root.get_visible_rect().size
	for side: String in ["steers left", "steers right"]:
		var x := screen.x * (0.2 if side == "steers left" else 0.8)
		touch(Vector2(x, screen.y * 0.5), true, 0); await frames(3); touch(Vector2(x, screen.y * 0.5), false, 0); await frames(5)
		var deed := Rect2(view._deed_button.global_position, view._deed_button.size); var alarm := Rect2(view._alarm_button.global_position, view._alarm_button.size)
		ok(deed.position.y - alarm.end.y >= 149.0, "%s: a thumb's width between them" % side, deed.position.y - alarm.end.y)
		ok(root.get_visible_rect().encloses(alarm) and (alarm.get_center().x > screen.x / 2.0) == (side == "steers left"), "and both on the other side of the screen", alarm)
		ok(alarm.position.y > view._scent_button.global_position.y + view._scent_button.size.y + 150.0, "far below the buttons at the top")
		# A thumb that lies beside the lower button and slides up by 8 mm.
		var from := Vector2(deed.get_center().x, deed.position.y - 6.0)
		touch(from, true); await frames(2)
		for i in range(12): drag(from - Vector2(0.0, 10.0 * i)); await frames(1)
		touch(from - Vector2(0.0, 120.0), false); await frames(5)
		ok(ant.alarm_left <= 0.0, "a thumb that slides up a little raises no alarm")
		if out != "" and side == "steers left": root.get_texture().get_image().save_png("%s/thumb_buttons.png" % out)
		touch(middle(view._alarm_button), true); await frames(3); touch(middle(view._alarm_button), false); await frames(5)
		ok(ant.alarm_left > 0.0, "a tap on it does"); ant.alarm_left = 0.0; await frames(3)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
