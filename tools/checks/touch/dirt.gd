# Loose dirt, wide tunnels and stores by touch. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func k() -> float: return root.get_visible_rect().size.y / float(root.size.y)
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos / k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos / k(); Input.parse_input_event(e)
func swipe(way: Vector2, n: int) -> void:
	var c := Vector2(700, 700); touch(true, c); await frames(1)
	for i in range(1, n + 1): slide(c + way * i / n); await frames(1)
	touch(false, c); await frames(6)
func hold(control: Control, n: int) -> void: touch(true, control.global_position + control.size / 2.0, 1); await frames(n); touch(false, control.global_position + control.size / 2.0, 1); await frames(5)
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at); await frames(12)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 500.0; world._hauling.haul_chance = 0.0; var ant := world.find_ant(world.possessed_id)
	await put(ant, Vector2(33.0, 5.3)); for i in range(9): await swipe(Vector2(0, 110), 4)
	await frames(30); ok(nest.spoil.size() >= 2 and ant.position.y > 6.0, "digging leaves loose dirt, and the ant is in the hole", [nest.spoil.size(), nest.dirt_area(), ant.position.y]); await shot("dirt_dug")
	ok(says() == "TAKE_DIRT", "the button offers to take some up", says()); var dirt := nest.dirt_area()
	await hold(view._deed_button, 4); await frames(8); ok(ant.carried == Ant.Carried.SPOIL and nest.dirt_area() < dirt - 0.3 and says() in ["PUT_DOWN_DIRT", "BUILD_WALL"], "a tap takes up a load", [nest.dirt_area(), says()]); await shot("dirt_taken")
	await put(ant, Vector2(29.2, 7.2)); await hold(view._deed_button, 4); await frames(10); ok(ant.carried == Ant.Carried.NOTHING and nest.dirt_area() > dirt - 0.1, "another puts it down, in the shaft", nest.dirt_area()); await shot("dirt_put_down")
	print("--- a store"); await put(ant, Vector2(35.6, 5.3)); ant.carried = Ant.Carried.FOOD; await frames(12)
	ok(says() == "FOUND_STORE", "with a crumb on a free floor: a new store", says()); await shot("store_offered")
	await hold(view._deed_button, 4); for i in range(4): world.store_crumb(ant)
	await frames(20); ok(nest.stores.size() == 2 and nest.stores[1].food > 40.0, "there it is, with a heap", nest.stores.size()); await shot("store_founded")
	print("--- a wide tunnel"); nest.take_dirt(Vector2(29.2, 7.2), 9999, 3.0)
	for i in range(8): nest.terrain.hollow_out(Vector2(30.9, 6.5 + i * 0.2), 0.7)
	view._terrain_renderer.rebuild(); world.send_worm_for_check() if world.has_method("send_worm_for_check") else null; nest.is_alarmed = true; await put(ant, Vector2(28.8, 6.4))
	ant.facing_sign = 1 if Vector2(-ant.normal.y, ant.normal.x).y < 0.0 else -1; await frames(6); var plug := world.closing().plug_behind(ant, world)
	ok(plug != null and plug.width > 1.6, "a tunnel wider than an ant digs", plug.width if plug != null else 0.0); await shot("wide_before")
	if plug != null:
		var needs := world.closing().time_for(plug, world); world._raids.send(world, world._rng)
		touch(true, view._deed_button.global_position + view._deed_button.size / 2.0, 1); await frames(roundi(needs * 60) + 12); touch(false, view._deed_button.global_position + view._deed_button.size / 2.0, 1); await frames(12)
		ok(nest.plugs.size() == 1, "held for %.1f s it is closed" % needs, says()); await shot("wide_closed")
	print("--- outside"); ant = world.find_ant(world.possessed_id); var surface := world.surface; world.raids().worm = null; nest.is_alarmed = false; ant.carried = Ant.Carried.NOTHING; ant.entrance_id = 0; world.go_out(ant)
	ant.position = surface.entrances[0].place + Vector2(5.5, 0.0); ant.bearing = 0.0; ant.wanted_bearing = 0.0; view._camera.jump(); await frames(12); var there := surface.jaws_place(ant)
	for i in range(4):
		ant.carried = Ant.Carried.SPOIL; ant.load_cells = world.hauling().cells_per_load(nest.terrain, true); await frames(8)
		if i == 0: ok(says() == "PUT_DOWN_DIRT", "outside the button offers to drop the load", says())
		await hold(view._deed_button, 4); if i == 0: await shot("hill_begun")
	ok(surface.height_at(there) > 0.4 and ant.carried == Ant.Carried.NOTHING, "four loads in one place are a hill", surface.height_at(there)); await frames(20); await shot("hill")
	var ground: Image = view._ground_renderer._earth.get_image(); var texel := Vector2i((there * EarthField.CELLS_PER_TILE).floor()); ok(absf(ground.get_pixelv(texel).r - surface.earth.heights[texel.y * surface.earth.width + texel.x]) < 0.01, "it is drawn just as high", ground.get_pixelv(texel).r)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
