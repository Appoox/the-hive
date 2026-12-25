# The buttons for the free thumb, and the worm, tried as fingers would. args: out=<dir>
extends SceneTree
var checks := 0
var failed := 0
var view
var k := 1.0
var arg := {}
func ok(what: bool, name: String) -> void:
	checks += 1
	if not what: failed += 1
	print(("  ok    " if what else "  FAIL  ") + name)
func frames(n: int) -> void:
	for i in range(n): await process_frame
func touch(index, pressed, pos) -> void:
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos / k; Input.parse_input_event(e)
func slide(index, pos) -> void:
	var e := InputEventScreenDrag.new(); e.index = index; e.position = pos / k; Input.parse_input_event(e)
func middle(control: Control) -> Vector2: return control.get_global_transform_with_canvas() * (control.size * 0.5)
func tap(control: Control) -> void:
	touch(3, true, middle(control)); await frames(2); touch(3, false, middle(control)); await frames(5)
func shot(name: String) -> void:
	if arg.has("out"): await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [arg["out"], name])
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	if FileAccess.file_exists("user://tuning_overlay.json"): DirAccess.remove_absolute("user://tuning_overlay.json")
	run()
func run() -> void:
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	k = root.get_visible_rect().size.y / float(root.size.y)
	var driver: WorldDriver = view._driver; var world: World = driver.world; var screen := root.get_visible_rect()
	var deed: DeedButton = view._deed_button; var alarm: AlarmButton = view._alarm_button; var ant := driver.possessed_ant()
	world.raids().next_in = 1e9
	var put := func(at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at); view._camera.jump()
	put.call(Vector2(35.0, 5.3)); await frames(6)
	ok(not deed.visible and alarm.visible, "nothing to do in the middle of a chamber: only the alarm button is there")
	ok(screen.encloses(Rect2(deed.global_position, deed.size)) and screen.encloses(Rect2(alarm.global_position, alarm.size)), "both have room on the screen")
	# Sides.
	touch(0, true, Vector2(screen.size.x * 0.25, 500)); await frames(3)
	ok(alarm.global_position.x > screen.size.x / 2.0, "steered on the left, the buttons are on the right")
	touch(0, false, Vector2(screen.size.x * 0.25, 500)); await frames(3)
	touch(0, true, Vector2(screen.size.x * 0.75, 500)); await frames(3)
	ok(alarm.global_position.x < screen.size.x / 2.0, "steered on the right, they are on the left")
	touch(0, false, Vector2(screen.size.x * 0.75, 500)); await frames(3)
	# Taking a larva while the other thumb steers.
	put.call(Vector2(31.0, 13.9)); await frames(5)
	var from := Vector2(screen.size.x * 0.25, 500); touch(0, true, from); await frames(2); slide(0, from + Vector2(60, 0)); await frames(3)
	ok(ant.move_intent.x > 0.1 and alarm.global_position.x > screen.size.x / 2.0, "the left thumb steers")
	ok(deed.visible and world.deed() == Handling.Deed.TAKE_LARVA, "and there is a larva to take")
	await tap(deed)
	ok(ant.carried == Ant.Carried.LARVA and ant.move_intent.x > 0.1, "a tap with the other thumb takes it, and the ant crawls on meanwhile")
	touch(0, false, from + Vector2(60, 0)); await frames(3)
	await tap(deed)
	ok(ant.carried == Ant.Carried.NOTHING and world.colony.larvae.all(func(l): return l.bed >= 0), "another tap puts it to bed")
	# A very short tap.
	put.call(Vector2(31.0, 13.9)); await frames(5)
	touch(3, true, middle(deed)); touch(3, false, middle(deed)); await frames(6)
	ok(ant.carried == Ant.Carried.LARVA, "a tap that is over before the next tick counts too")
	await tap(deed)
	# Closing a tunnel.
	put.call(Vector2(31.3, 11.0)); ant.facing_sign = 1 if ant.along().y < 0 == (ant.facing_sign > 0) else -1; ant.heading = 0.0 if ant.facing_sign > 0 else PI; await frames(5)
	ok(world.deed() == Handling.Deed.CLOSE_TUNNEL and deed.visible, "in the shaft it closes the tunnel")
	touch(3, true, middle(deed)); await frames(30)
	ok(world.nest.plugs.is_empty() and deed._progress > 0.3, "half a second: not yet, and the ring says how far it is: %.2f" % deed._progress)
	await shot("worm_closing")
	await frames(40)
	ok(world.nest.plugs.size() == 1, "a second: closed")
	touch(3, false, middle(deed)); await frames(10); await shot("worm_closed")
	var image: Image = view._terrain_renderer._image.duplicate(); view._terrain_renderer.rebuild()
	ok(image.get_data() == view._terrain_renderer._image.get_data(), "and what is drawn equals a full rebuild")
	# Alarm.
	put.call(Vector2(33.0, 5.3)); await tap(alarm)
	ok(ant.alarm_left > 4.0 and alarm._left > 0.8, "one tap on the other button and the ant lays alarm")
	await frames(60); await shot("worm_alarm")
	ok(world.nest.alarm_scent.total() > 20.0 and view._alarm_overlays[0]._is_any, "it is there and drawn: %.0f" % world.nest.alarm_scent.total())
	# The worm eats your ant.
	var overlay: ColonyOverlay = view._colony_overlay
	await tap(overlay._switch_button); ok(not view._thumb_buttons.visible, "no such buttons while you watch the colony")
	var worm_button: Control = overlay._restart_button.get_parent().get_child(6)
	await tap(worm_button); ok(world.raids().worm != null, "the Worm button sends one")
	await tap(overlay._switch_button); ok(view._thumb_buttons.visible, "and they are back")
	var worm := world.raids().worm; worm.head.position = world.surface.entrances[0].place + Vector2(4, 0); worm.entrance_id = 0
	world.go_out(ant) if ant.scene_id == 0 else null
	ant.position = worm.head.position + Vector2(0.5, 0.0); worm.bite_rest = 0.0
	var before: int = world.possessed_id; await frames(6)
	ok(world.possessed_id != before and world.find_ant(before) == null, "your ant is eaten and you go on as another")
	ok(view._fade.color.a > 0.3 or view._shown_scene == driver.possessed_ant().scene_id, "the view starts again from the dark")
	await frames(40); var now := driver.possessed_ant()
	ok(view._camera.position.distance_to(view._camera._target()) < 60.0, "and is where that one is")
	# The end.
	world.colony.lose_queen(); await frames(8); await shot("worm_end")
	ok(view._again_button.visible, "without a queen there is a button to begin again")
	await tap(view._again_button); await frames(10)
	ok(view._driver.world != world and not view._driver.world.colony.is_dead and not view._again_button.visible, "and it does: seed %d" % view._driver.world.world_seed)
	print("%d checks, %d failed" % [checks, failed]); quit()
