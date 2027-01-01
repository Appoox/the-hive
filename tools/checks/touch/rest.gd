# The button with the moon: what is the matter, the notch that points there, resting until spring, waking up, and round ants in autumn. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out != "": RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 3) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func tap(button: Control) -> void: touch(true, button.get_global_rect().get_center()); await frames(6); touch(false, button.get_global_rect().get_center()); await frames(6)
func until(is_so: Callable, most: int) -> bool:
	for i in range(most):
		if is_so.call(): return true
		await process_frame
	return is_so.call()
func matter() -> int: return view._moon_button.shown_matter()
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.thieves().next_in = 1e9; world.weather().next_in = 1e9; world.colony.food = 900.0; world._foraging.scout_chance = 0.0
	print("--- autumn: they get round"); ok(not view._moon_button.visible, "no moon in spring"); ok(view._colony_numbers._said[19] < 0.0, "and no bar for the fat")
	world.seasons().skipped = 2; world.daytime.hour = 0.62; for ant in nest.ants: ant.reserve = ant.full_reserve
	ok(await until(func() -> bool: return world.fat().share_of(nest.ants, world.colony) > 0.5, 60 * 100), "more than half of the fat is on", world.fat().share_of(nest.ants, world.colony))
	ok(view._colony_numbers._said[19] > 0.45, "and the bar at the top says so", view._colony_numbers._said[19]); await frames(600); await shot("1_autumn")
	print("--- winter: the moon says what is the matter")
	world.seasons().skipped = 3; world.daytime.hour = 0.2; for ant in nest.ants: ant.fat = 10.0
	await frames(120); ok(view._moon_button.visible, "there is the moon"); ok(matter() == Rest.Matter.OPEN_SHAFT, "it is pale, because a shaft is open", matter())
	await tap(view._moon_button); ok(not view._is_resting, "so a tap lets nobody rest"); ok(view._ant_renderers[0]._matter_for > 0.0, "but a notch points there"); await shot("2_open_shaft")
	for entrance in nest.entrances:
		var plug: Closing.Plug = world.wintering()._place_in(entrance, world)
		if plug != null:
			# Whoever is above it when it closes would dig itself in, and rightly so.
			for one in nest.ants: if one.position.y < plug.middle.y + 1.0: world.movement().place(one, nest.terrain, nest.floor_below(nest.nursery))
			world.closing().close(plug, world)
	ok(await until(func() -> bool: return matter() == Rest.Matter.NONE, 600), "with the shaft closed all is well", matter()); await shot("3_all_is_well")
	print("--- resting"); var before := world.tick_count; var born := world.living_ants().size(); await tap(view._moon_button)
	ok(view._is_resting and view._driver.speed == view._rest_speed, "one tap, and the time goes by quickly", view._driver.speed); ok(not view._thumb_buttons.visible, "no other button is in the way"); await frames(120); await shot("4_resting")
	ok(world.tick_count - before > 600, "many ticks a second", world.tick_count - before); touch(true, Vector2(500, 700), 0); await frames(10); ok(world.nest.ants.size() == born, "a thumb steers nobody"); touch(false, Vector2(500, 700), 0)
	await tap(view._moon_button); ok(not view._is_resting and view._driver.speed == 1, "another tap wakes them up"); ok(view._thumb_buttons.visible, "and the buttons are back")
	await tap(view._moon_button); await frames(30); ok(view._is_resting, "to sleep again")
	print("--- something happens"); 
	var ant: Ant = nest.ants[3]; ant.scene_id = SceneSim.SceneId.SURFACE; nest.ants.erase(ant); ant.position = world.surface.entrances[0].place + Vector2(16, 5); ant.state = Ant.State.RETURNING; world.surface.ants.append(ant)
	ok(await until(func() -> bool: return not view._is_resting, 60), "somebody is outside, and they wake up at once"); await frames(6); ok(matter() == Rest.Matter.OUTSIDE, "the moon says what it was", matter()); await shot("5_woken")
	ok(await until(func() -> bool: return world.surface.ants.is_empty(), 60 * 60), "it comes home by itself"); ok(await until(func() -> bool: return matter() == Rest.Matter.OPEN_SHAFT, 60 * 180), "and digs its way through the closed shaft, so that is open again", matter())  # It begins after its next rest, whenever that is.
	for entrance in nest.entrances:
		var plug: Closing.Plug = world.wintering()._place_in(entrance, world)
		if plug != null:
			# Whoever is above it when it closes would dig itself in, and rightly so.
			for one in nest.ants: if one.position.y < plug.middle.y + 1.0: world.movement().place(one, nest.terrain, nest.floor_below(nest.nursery))
			world.closing().close(plug, world)
	ok(await until(func() -> bool: return matter() == Rest.Matter.NONE, 600), "closed once more", matter())
	print("--- until spring"); await tap(view._moon_button); await frames(5); ok(view._is_resting, "to sleep"); var from := Time.get_ticks_msec(); var asleep := 0
	while view._is_resting and asleep < 60 * 120: await process_frame; asleep += 1
	ok(world.seasons().current() == Seasons.Season.SPRING, "they woke up in spring", "%s after %.0f s of the game's frames, %.1f s here" % [world.seasons().year, asleep / 60.0, (Time.get_ticks_msec() - from) / 1000.0])
	await frames(10); ok(not view._moon_button.visible, "and the moon is gone"); ok(world.living_ants().size() >= born - 2, "nearly all of them live", [world.living_ants().size(), born]); await frames(90); ok(view._shade.color.a == 0.0, "it is bright again", view._shade.color.a); await shot("6_spring")
	print("%d checks, %d failed" % [checks, failed]); quit()
