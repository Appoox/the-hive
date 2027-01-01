# Taps its way through the colony view as a finger would, and checks what the world does.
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
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func slide(index, pos) -> void:
	var e := InputEventScreenDrag.new(); e.index = index; e.position = pos; Input.parse_input_event(e)
func tap(control: Control) -> void:
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	touch(3, true, at / k); await frames(2); touch(3, false, at / k); await frames(3)
func child(type, of: Node = null) -> Node:
	for c in (of if of != null else view).get_children():
		if is_instance_of(c, type): return c
		var deeper := child(type, c)
		if deeper != null: return deeper
	return null
func shot(name: String) -> void:
	if arg.has("out"):
		await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [arg["out"], name])
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	if FileAccess.file_exists("user://tuning_overlay.json"): DirAccess.remove_absolute("user://tuning_overlay.json")
	run()
func run() -> void:
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true
	root.add_child(view)
	await frames(10)
	k = root.get_visible_rect().size.y / float(root.size.y)
	var world: World = view._driver.world
	world.raids().next_in = 1e9
	var ant: Ant = view._driver.possessed_ant()
	var overlay: ColonyOverlay = view._colony_overlay
	ok(ant != null and ant.scene_id == 0 and world.living_ants().size() == 10, "it starts with your ant, one of a colony of 10, in the nest")
	ok(overlay._switch_button.text == "Colony" and not overlay._panel.visible and not overlay._scene_button.visible, "with a button for the colony, and nothing else of it")
	ok(child(ColonyRenderer) != null and child(QueenRenderer) != null, "food, brood and queen are there")
	await shot("1_your_ant")
	var from := ant.position
	await frames(60)
	ok(ant.position.distance_to(from) < 1e-3 and ant.is_steered, "your ant waits for the thumb")
	await tap(overlay._switch_button)
	ok(overlay._switch_button.text == "Your ant" and overlay._panel.visible and view._driver.world == world, "a tap on Colony shows all of the same world")
	var seen := Rect2(view._camera.position - view._camera.view_size() * 0.5, view._camera.view_size())
	ok(seen.encloses(Rect2(Vector2.ZERO, view._terrain_renderer.pixel_size())), "the whole nest is on screen: %s of %s" % [seen, view._terrain_renderer.pixel_size()])
	await frames(6)
	ok(not ant.is_steered, "and your ant lives by itself")
	touch(0, true, Vector2(1200, 500) / k); await frames(2)
	for i in range(8): slide(0, (Vector2(1200, 500) + Vector2(20 * i, 0)) / k); await frames(1)
	await frames(20)
	ok(view._driver.input.is_away and not ant.is_steered, "a thumb on the picture steers nobody")
	touch(0, false, Vector2(1360, 500) / k); await frames(2)
	await tap(overlay._scene_button)
	var ground: GroundRenderer = child(GroundRenderer)
	seen = Rect2(view._camera.position - view._camera.view_size() * 0.5, view._camera.view_size())
	ok(ground.is_visible_in_tree() and not view._terrain_renderer.is_visible_in_tree() and overlay._scene_button.text == "Nest", "a tap on Surface shows the surface, and the button leads back")
	ok(seen.encloses(Rect2(Vector2.ZERO, ground.pixel_size())), "all of it is on screen: %s of %s" % [seen, ground.pixel_size()])
	var plain := func() -> bool: return view._scent_overlays.all(func(o): return o.is_plain)
	await tap(view._scent_button)
	ok(plain.call(), "the scent button shows scent plainly, in both scenes")
	await tap(overlay._scene_button)
	ok(view._terrain_renderer.is_visible_in_tree() and not ground.is_visible_in_tree() and plain.call(), "back in the nest it still does")
	await tap(view._scent_button)
	ok(not plain.call() and not view._scent_button.is_on, "and another tap ends it")
	var at := world.tick_count
	await frames(120)
	ok(absi(world.tick_count - at - 40) <= 4, "in 2 seconds it ticks about 40 times: %d" % (world.tick_count - at))
	var takes := []
	for i in range(41): var started := Time.get_ticks_usec(); view._driver.kin.tick(TickInput.away()); takes.append((Time.get_ticks_usec() - started) / 1000.0)
	takes.sort()
	ok(view._driver.tick_msec > takes[20] * 0.4 and view._driver.tick_msec < takes[20] * 4.0, "and says how long all of a tick takes, with every colony in it: %.2f ms, and by itself %.2f" % [view._driver.tick_msec, takes[20]])
	await tap(overlay._speed_buttons[0])
	at = world.tick_count
	await frames(60)
	ok(world.tick_count == at, "paused, it does not tick")
	ok(overlay._speed_buttons[0].is_chosen and not overlay._speed_buttons[1].is_chosen, "and Pause is lit")
	for i in [2, 3, 4]:
		await tap(overlay._speed_buttons[i])
		at = world.tick_count
		await frames(180)
		var reached: float = (world.tick_count - at) / 60.0
		# At the fastest speed a machine without a graphics card is at its limit.
		# At 60x a tick has half a millisecond, and a slow machine needs longer. Then it goes as fast as it can.
		var can := minf(ColonyOverlay.SPEEDS[i], WorldDriver.LONGEST_STEP_USEC / 1000.0 / maxf(view._driver.tick_msec, 0.01))
		ok(reached > can * (0.9 if ColonyOverlay.SPEEDS[i] < 60 else 0.8) and reached < ColonyOverlay.SPEEDS[i] * 1.1, "at %dx it lives %.1f times as fast, where this machine can do %.1f" % [ColonyOverlay.SPEEDS[i], reached, can])
	while world.tick_count < 12 * 1200 + 20: await process_frame
	await tap(overlay._speed_buttons[0])
	await frames(30)
	print("        ", overlay._numbers.text.replace("\n", " | "))
	ok(overlay._numbers.text.contains("%d ants" % world.living_ants().size()) and overlay._numbers.text.contains("minute 12"), "the numbers are the world's")
	await shot("2_colony")
	await tap(overlay._switch_button)
	ant = view._driver.possessed_ant()
	ok(view._driver.world == world and view._driver.speed == 0 and view._pause_button.is_paused and not overlay._panel.visible and view._shown_scene == ant.scene_id, "Your ant goes back to it, and a pause stays one")
	await tap(view._pause_button)
	ok(view._driver.speed == 1, "until the game's own button ends it, and then it goes at the game's speed: %d" % view._driver.speed)
	ok(view._driver.input.is_away == false, "and the thumb steers again")
	# Out through the entrance and in again, by thumb.
	if ant.scene_id == 0: world.go_out(ant)
	ant.position = world.surface.entrances[0].place + Vector2(0, 5); ant.carried = Ant.Carried.NOTHING; ant.insect_id = -1; ant.plant_id = -1; ant.altitude = 0.0  # It may be up on a plant, where it looks after aphids.
	print("        it faced %.0f degrees, with up at -90" % rad_to_deg(ant.bearing)); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing
	await frames(12)
	ok(view._shown_scene == 1 and ground.is_visible_in_tree(), "the view goes along to the surface")
	var c := Vector2(1200, 500)
	touch(0, true, c / k); await frames(2); slide(0, (c + Vector2(0, -150)) / k)
	var waited := 0
	while ant.scene_id == 1 and waited < 300: await process_frame; waited += 1
	await frames(4)
	ok(ant.scene_id == 0 and view._shown_scene == 0 and view._terrain_renderer.is_visible_in_tree() and view._tipping != null, "steered onto the entrance it is in the nest, and so is the view, which tips over")
	await frames(24)
	ok(view._fade.color.a == 0.0 and ant.scene_id == 0 and ant.position.y > 0.5, "with the thumb still up it goes on in: %.1f tiles deep" % ant.position.y)
	touch(0, false, (c + Vector2(0, -150)) / k); await frames(4)
	touch(0, true, c / k); await frames(2); slide(0, (c + Vector2(0, -150)) / k)
	waited = 0
	while ant.scene_id == 0 and waited < 300: await process_frame; waited += 1
	await frames(4)
	ok(ant.scene_id == 1 and view._shown_scene == 1, "thumb lifted and up again, it comes out")
	await frames(50)
	ok(ant.position.y < world.surface.entrances[0].place.y - 3.0, "and walks on up the screen: %.1f tiles" % (world.surface.entrances[0].place.y - ant.position.y))
	while view._tipping != null: await process_frame
	await frames(2)
	var drawn = view._layers[1].get_children().filter(func(r): return r is AntRenderer)[0]._drawn[-1]
	ok(drawn.is_marked, "it is drawn last, and marked")
	var middle: Vector2 = root.get_canvas_transform() * (drawn.pose.position * 32.0)
	ok(middle.distance_to(root.get_visible_rect().size / 2.0) < 240.0, "in the middle of the screen, but for what the view lags behind")
	touch(0, false, (c + Vector2(0, -150)) / k); await frames(4)
	# Its death.
	var dead := ant.id
	world.colony.food = 0.0; ant.crop = 0.0; ant.reserve = 0.0
	await frames(6)
	ok(view._driver.possessed_ant() != null and view._driver.possessed_ant().id != dead and view._shown_scene == view._driver.possessed_ant().scene_id, "when it dies you are another worker, on screen")
	# Another colony.
	await tap(overlay._switch_button)
	await tap(overlay._restart_button)
	ok(overlay._restart_button.text == "Sure?" and view._driver.world == world, "Restart asks first")
	await tap(overlay._restart_button); await frames(4)
	ok(view._driver.world != world and view._driver.world.world_seed == 2 and view._driver.world.tick_count < 20 and view._is_watching, "and then starts another colony, from the next seed")
	await sliders()
	print("%d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
func slider(name: String) -> TouchSlider:
	for tab in child(TuningOverlay)._sliders:
		for s in child(TuningOverlay)._sliders[tab]: if s.value_name == name: return s
	return null
func pull(name: String, pixels: float) -> void:
	for tab in child(TuningOverlay)._sliders:
		if slider(name) in child(TuningOverlay)._sliders[tab]: await open_page(tab)
	var s := slider(name)
	var at: Vector2 = s.get_global_transform_with_canvas() * Vector2(s.size.x * 0.5, 80.0)
	touch(4, true, at / k); await frames(1)
	for i in range(1, 11): slide(4, (at + Vector2(signf(pixels) * 12.0 + pixels * i / 10.0, 0.0)) / k); await frames(1)
	touch(4, false, at / k); await frames(2)
func open_page(tab: String) -> void:
	var tune: TuningOverlay = child(TuningOverlay)
	for group in TuningOverlay.SLIDERS:
		if TuningOverlay.SLIDERS[group].has(tab):
			while not tune._group_tabs[group].visible: await tap(tune._next_tab)
			await tap(tune._group_tabs[group])
			while not tune._tabs[tab].visible: await tap(tune._next_pages[group])
			await tap(tune._tabs[tab])
func remembered() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("user://tuning_overlay.json"))
func sliders() -> void:
	var tune: TuningOverlay = child(TuningOverlay)
	await tap(tune._corner_button)
	var count := 0
	var fits := true
	for tab in tune._sliders:
		await open_page(tab)
		for s: TouchSlider in tune._sliders[tab]:
			count += 1
			var bottom: float = (s.get_global_transform_with_canvas() * s.size).y
			var is_right := s.is_visible_in_tree() and bottom <= root.get_visible_rect().size.y and s._written(s.value) == JSON.stringify(float(s.file_value))
			if not is_right: print("      %s: visible %s, bottom %.0f, written %s, in the file %s" % [s.value_name, s.is_visible_in_tree(), bottom, s._written(s.value), JSON.stringify(float(s.file_value))])
			fits = fits and is_right
			var on_grid := (s.file_value - s.lowest) / s.step
			if absf(on_grid - roundf(on_grid)) > 1e-6: ok(false, "%s cannot be set back to %s by hand" % [s.value_name, s.file_value])
		if tab in ["movement", "go out"]: await shot("3_" + tab.replace(" ", "_"))
	ok(fits and count > 45, "all %d sliders are on screen with the file's values" % count)
	var widest := 0.0
	for group: String in tune.SLIDERS:
		for page: String in [tune.SLIDERS[group].keys()[0], tune.SLIDERS[group].keys()[-1]]: await open_page(page); widest = maxf(widest, tune._panel.size.x)
	ok(widest <= TuningOverlay.PANEL_WIDTH, "no group makes the panel wider: %.0f" % widest)
	var button: TouchButton = child(ColonyOverlay)._scene_button
	ok(not button.get_global_rect().intersects(tune._copy_button.get_global_rect()) and not child(ColonyOverlay)._panel.get_global_rect().intersects(tune._panel.get_global_rect()), "nothing lies on top of anything else")
	var world: World = view._driver.world
	await pull("food_respawn_interval", -60.0)
	var food: float = slider("food_respawn_interval").value
	# Two colonies live on this land, so food comes back twice as fast (Rivals).
	ok(food < 270.0 and world.surface._food_respawn_interval == food / 2.0, "pulling a slider changes the living colony: food every %s s" % food)
	await pull("ant_starve_time_min", 520.0)
	ok(world.colony._ant_starve_time_min == 450.0 and slider("ant_starve_time_min").value == 450.0, "the shortest time without food stops at the longest: %s" % slider("ant_starve_time_min").value)
	ok(remembered()["surface"].has("food_respawn_interval"), "they are remembered")
	await tap(child(ColonyOverlay)._restart_button); await tap(child(ColonyOverlay)._restart_button); await frames(4)
	world = view._driver.world
	ok(world.world_seed == 3 and world.surface._food_respawn_interval == food / 2.0, "and in force in the next colony")
	tune = child(TuningOverlay)
	await tap(tune._corner_button); await tap(tune._reset_button); await tap(tune._reset_button)
	ok(world.surface._food_respawn_interval == 135.0 and world.colony._ant_starve_time_min == 150.0 and not tune._corner_button.is_marked, "Reset puts the file's back")
