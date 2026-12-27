# A young queen flown by the thumb, from the button with the wings to the first worker of her own nest. args: out=<dir> for pictures
extends SceneTree
const Founder := preload("res://sim_tests/founder.gd")
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	# Drawn only for a picture: that is what takes the time here.
	if out != "": RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
func middle_of(button: Control) -> Vector2: return button.get_global_rect().get_center()
func until(is_so: Callable, most: int) -> bool:
	for i in range(most):
		if is_so.call(): return true
		await process_frame
	return is_so.call()
func hold(button: Control, seconds: float) -> void: touch(true, middle_of(button), 3); await frames(roundi(seconds * 60)); touch(false, middle_of(button), 3); await frames(5)
func steer(way: Vector2) -> void: touch(true, Vector2(500, 700)); await frames(1); slide(Vector2(500, 700) + way * 40.0); await frames(1); slide(Vector2(500, 700) + way * 230.0); await frames(1)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var kin: Kin = view._driver.kin; world.raids().next_in = 1e9; world.colony.food = 900.0; world.daytime.hour = 0.2; world.weather().next_in = 1e9 if "next_in" in world.weather() else 0.0
	var ant := world.find_ant(world.possessed_id)
	print("--- the button with the wings"); ok(not view._wings_button.visible, "none yet")
	view._driver.send_queen(); await frames(8); ok(view._wings_button.visible, "there it is, although the ant is in the nest", ant.scene_id)
	var queen := world.swarming().offered(world); await frames(200); await shot("1_button"); await hold(view._wings_button, 0.1)
	ok(world.possessed_id == queen.id and view._shown_scene == SceneSim.SceneId.SURFACE, "one tap, and you are her"); ok(not view._wings_button.visible and not view._alarm_button.visible, "no alarm, and no wings any more")
	ok(view._deed_button.visible and view._deed_button._is_waiting, "she has to wait for the males"); await until(func() -> bool: return queen.mated > 0.4, 900); await shot("2_males")
	ok(await until(func() -> bool: return queen.mated >= 1.0, 1500), "they come to her", world.surface.strangers.size()); await frames(6); ok(view._deed_button.shown_deed() == Handling.Deed.TAKE_OFF and not view._deed_button._is_waiting, "she can fly"); await shot("3_ready")
	print("--- in the air"); var zoom_before: float = view._camera.zoom.x; await hold(view._deed_button, 0.1); ok(queen.altitude > 0.0, "off she goes"); await frames(20); await shot("4_rises")
	world.swarming().bird_in = 1e9; await frames(100); ok(view._camera.zoom.x < zoom_before * 0.4, "from up there one sees more", view._camera.zoom.x / zoom_before); ok(view._deed_button.shown_deed() == Handling.Deed.LAND and view._deed_button._progress > 0.9, "the ring shows her strength")
	var way := Vector2(-kin.side, 0.35).normalized(); await steer(way); await frames(60); ok(absf(angle_difference(queen.bearing, way.angle())) < 0.1, "she goes where the thumb goes", queen.bearing); await shot("5_flies")
	print("--- the bird"); world.swarming().bird_in = 0.01; await until(func() -> bool: return world.swarming().bird != null, 60); await frames(6); await shot("6_bird_far")
	await until(func() -> bool: return world.swarming().bird == null or world.swarming().bird.position.distance_to(queen.position) < 13.0 or world.swarming().bird.is_stooping, 300); await frames(10); await shot("7_bird"); await until(func() -> bool: return world.swarming().bird == null or world.swarming().bird.position.distance_to(queen.position) < 5.0, 300)
	slide(Vector2(500, 700) + way.orthogonal() * 230.0); await frames(2); await shot("8_bird_close"); if world.swarming().bird != null: world.swarming().bird.position += Vector2(0.0, 60.0)
	print("--- over the edge"); await frames(20); touch(false, Vector2(500, 700)); queen.wing_strength = 1.0; queen.position = Vector2(world.surface.size.x - 16.0 if kin.side > 0 else 16.0, 30.0); await frames(40); await steer(Vector2(kin.side, 0.0)); await shot("9_mist")
	var gap := func() -> float: return world.surface.size.x - queen.position.x if kin.side > 0 else queen.position.x
	await until(func() -> bool: return gap.call() < 3.4, 400); ok(view._haze.color.a > 0.2, "mist all around", view._haze.color.a); await shot("10_in_it")
	ok(await until(func() -> bool: return view._driver.world != world, 300), "and over"); var land: World = view._driver.world; var mother := world; world = land; ok(land.founding != null and land.find_ant(queen.id) == queen, "on land where nobody lives"); land.swarming().bird_in = 1e9
	ok(view._haze.color.a > 0.8, "still in the mist", view._haze.color.a); await frames(30); await shot("11_other_land"); ok(queen.air_speed > land.swarming().flies_at * 0.8, "the thumb still steers", queen.air_speed); await frames(50)
	ok(view._haze.color.a < 0.05, "which clears"); ok(not view._again_button.visible, "nobody asks whether to begin anew"); await shot("12_land"); touch(false, Vector2(500, 700))
	print("--- on the ground"); queen.position = land.surface.size / 2.0
	for i in range(200):
		var there := land.surface.size / 2.0 + Vector2.from_angle(i * 2.4) * i * 0.12
		if Founding.has_room_for_nest(there, land.surface): queen.position = there - Vector2.from_angle(queen.bearing) * 2.0; break
	await hold(view._deed_button, 0.1); await until(func() -> bool: return queen.altitude <= 0.0, 200); await frames(30); ok(is_equal_approx(view._camera.zoom.x, zoom_before), "close again", view._camera.zoom.x); await shot("13_landed")
	ok(view._deed_button.shown_deed() == Handling.Deed.SHED_WINGS, "her wings are in the way", Handling.Deed.keys()[view._deed_button.shown_deed()]); await hold(view._deed_button, 0.1); ok(queen.is_wingless, "off with them"); await frames(5); await shot("14_wingless"); ok(view._deed_button.shown_deed() == Handling.Deed.BREAK_GROUND, "and into the ground")
	touch(true, middle_of(view._deed_button), 3); await frames(100); await shot("15_breaks"); await until(func() -> bool: return land.surface.strangers.size() > 0 and land.surface.strangers[0].position.distance_to(queen.position) < 5.0, 100); await shot("16_strangers")
	ok(await until(func() -> bool: return queen.scene_id == land.nest.id, 400), "down she goes"); touch(false, middle_of(view._deed_button), 3); await frames(80); await shot("17_below"); ok(land.surface.entrances[0].place.distance_to(queen.position) < 1e9 and not land.surface.is_wild, "through a hole of her own")
	print("--- the chamber, by strokes"); view._driver.speed = 1; var founder := Founder.new(kin); founder.eggs = 6; var pictures := {"closes": "18_closes", "widens": "19_widens", "lays": "20_lays", "feeds": "21_feeds"}
	for i in range(20 * 240):
		view._driver.input = founder._what_next(queen, land) if founder.queen() != null else TickInput.new()
		view._driver._is_acting = view._driver.input.act; if view._driver.input.strokes == 0: view._driver.input.strokes = TickInput.STEADILY
		await physics_frame
		for deed: String in pictures.keys():
			if not founder.did.is_empty() and founder.did[-1].begins_with(deed): var picture: String = pictures[deed]; pictures.erase(deed); await frames(50); await shot(picture)
		if land.founding == null: break
	view._driver._is_acting = false; view._driver.input = TickInput.new(); ok(land.founding == null, "her first worker is there", founder.did)
	await frames(3); ok(land.find_ant(land.possessed_id) != null and land.find_ant(land.possessed_id).caste == Ant.Caste.WORKER, "and you are that one"); ok(view._colony_numbers._said[1] == land.living_ants().size() and not view._colony_numbers._is_founder, "the numbers are those of a colony", view._colony_numbers._said.slice(0, 3))
	await frames(100); await shot("22_settled"); await frames(200); await shot("23_later"); ok(not view._again_button.visible and view._alarm_button.visible, "with a queen, and alarm")
	ok(mother.tick_count > 1000 and mother.living_ants().size() > 3, "the first colony has lived on", mother.living_ants().size())
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
