# Closing a tunnel that a worm has dug, by touch, with other ants about: the button closes it although some stand beside yours, a tap takes one of them along, it stays closed, its hole falls in, and nobody gets stuck. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var nest: NestSim; var ant: Ant
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture.
func shot(name: String) -> void:
	if out == "": return
	view._camera.jump(); RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / float(root.size.y)
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos / k(); Input.parse_input_event(e)
func button() -> Vector2: return view._deed_button.global_position + view._deed_button.size / 2.0
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
# As the game does it, but as fast as it goes.
func run_until(is_so: Callable, seconds: float) -> bool:
	for i in range(roundi(seconds * 20)):
		if is_so.call(): break
		world.tick(view._driver.input if ant.is_steered else TickInput.away())
		if i % 20 == 0: await process_frame
	return is_so.call()
func is_open(entrance: Entrance) -> bool: return Closing.is_joined(Closing.joined_to_brood(nest), Closing.hole_of(entrance), nest)
# Puts your ant where the button closes the way to this hole and to no other, with the plug above it or below it. Returns whether there is such a place.
func stand(hole: Entrance, is_above: bool) -> bool:
	for i in range(70):
		var y := 1.4 + i * 0.15; var wall := Surface.nearest(nest.terrain, Vector2(hole.x, y))
		for side: float in [-0.7, 0.7]:
			world.movement().place(ant, nest.terrain, wall["point"] + Vector2(side, 0.0))
			for facing: int in [1, -1]:
				ant.facing_sign = facing; ant.heading = 0.0 if facing > 0 else PI; var plug := world.closing().plug_behind(ant, world)
				if plug == null or (plug.middle.y > ant.position.y) != is_above: continue
				var left := nest.terrain.tiles_joined_to(nest.nursery, plug.middle, maxf(world.closing().plug_radius, plug.width / 2.0 + Closing.WIDER))
				if left[floori(hole.x)] == 0 and nest.entrances.any(func(e: Entrance) -> bool: return e != hole and not e.is_fallen_in and left[floori(e.x)] == 1): return true
	return false
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; view.debug_tools = false; root.add_child(view); await frames(20)
	world = view._driver.world; nest = world.nest; ant = world.find_ant(world.possessed_id); world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.colony.food = 5000.0
	for i in range(14): world._add_colony_ant(Ant.Caste.WORKER, nest.granary)
	world.raids()._tuning["digs_from"] = 1; world.raids()._tuning["digs_chance"] = 1.0
	print("--- a worm digs in, and out again"); ant.is_steered = false; var send := TickInput.away(); send.send_worm = true; world.tick(send); await run_until(func() -> bool: return world.raids().worm == null, 400.0)
	var holes := nest.entrances.filter(func(e: Entrance) -> bool: return e.made_by_worm); ok(holes.size() >= 1 and is_open(holes[0]), "it has left a hole, and a tunnel into the nest", nest.entrances.map(func(e): return "%.1f" % e.x)); if holes.is_empty(): quit(1); return
	await run_until(func() -> bool: return not nest.is_alarmed and not world.raids().is_about(), 200.0); var hole: Entrance = holes[0]
	if ant.scene_id != nest.id: world.surface.ants.erase(ant); nest.ants.append(ant); ant.scene_id = nest.id
	world.daytime.hour = 0.3; view._terrain_renderer.rebuild(); ant.is_steered = true; ant.reserve = 1e6; await frames(6)
	print("--- others stand about"); ok(stand(hole, false), "somewhere in there the button closes the way to its hole"); var other: Ant = nest.ants.filter(func(a: Ant) -> bool: return a != ant and a.caste == Ant.Caste.WORKER)[0]; var here := ant.position
	other.state = Ant.State.IDLE; other.carried = Ant.Carried.NOTHING; other.reserve = other.full_reserve; other.stride_left = 1e6; other.rest_left = 1e6; world.movement().place(other, nest.terrain, here + Vector2(0.0, 0.5)); await frames(8); ok(world.leading().who_could_come(ant, world) == other, "one with nothing to do is right beside yours", ant.position.distance_to(other.position)); ok(says() == "CLOSE_TUNNEL", "and the button closes the tunnel all the same", says()); await shot("beside_you")
	touch(true, button(), 1); await frames(3); touch(false, button(), 1); await frames(6); ok(world.leading().has(other) and nest.plugs.is_empty(), "a tap takes that one along"); world.leading().disband(world); other.state = Ant.State.IDLE; other.stride_left = 1e6; other.rest_left = 1e6
	await frames(4); await shot("open"); touch(true, button(), 1); await frames(30); await shot("holding"); await frames(45); touch(false, button(), 1); await frames(40); view._camera.jump()
	ok(not is_open(hole), "held for a second, it is closed"); ok(hole.is_fallen_in, "its hole has fallen in"); ok(nest.plugs.is_empty(), "and nobody is to open it"); await shot("closed")
	var alive := world.living_ants().size(); var stuck := {}; await run_until(func() -> bool:
		for one in nest.ants: if one != ant and one.is_on_surface() and nest.way_in.distance_from(one.square, one.segment_index) == INF: stuck[one.id] = stuck.get(one.id, 0) + 1
		return is_open(hole), 180.0)
	ok(not is_open(hole), "three minutes later it still is"); ok(stuck.values().all(func(ticks: int) -> bool: return ticks < 300), "nobody got stuck behind it", stuck); ok(world.living_ants().size() >= alive - 3, "and the colony lives on", [alive, world.living_ants().size()]); view._terrain_renderer.rebuild(); await frames(4); await shot("later")
	print("--- outside"); ant.state = Ant.State.IDLE; ant.entrance_id = nest.nearest_entrance(ant).id; world.go_out(ant); ant.position = hole.place + Vector2(1.6, 1.4); world.daytime.hour = 0.3; await frames(70); while view._tipping != null: await process_frame
	await shot("outside"); ok(world.surface.nearest_entrance(hole.place) != hole, "outside there is only a hollow, and nobody goes in there")
	print("--- one of your own"); world.come_in(ant); await frames(30); while view._tipping != null: await process_frame
	var shaft: Entrance = nest.entrances[0]; var plug: Closing.Plug = null; var y := 3.0
	while plug == null and y < 14.0: plug = world.closing().plug_in_shaft(shaft, y, world); y += 0.3
	world.movement().place(ant, nest.terrain, plug.middle + Vector2(0.4, 1.5)); for facing: int in [1, -1]: ant.facing_sign = facing; if world.closing().plug_behind(ant, world) != null and world.closing().plug_behind(ant, world).middle.y < ant.position.y: break
	await frames(6); var offered := says(); touch(true, button(), 1)
	for i in range(400): if nest.plugs.is_empty(): await process_frame  # A wide one takes longer.
	touch(false, button(), 1); ok(offered == "CLOSE_TUNNEL" and nest.plugs.size() == 1, "the shaft that you have dug closes too", [offered, nest.plugs.size()]); world.movement().place(ant, nest.terrain, nest.floor_below(nest.nursery))
	ok(await run_until(func() -> bool: return nest.plugs.is_empty() and is_open(shaft), 120.0), "and that one the others open again")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
