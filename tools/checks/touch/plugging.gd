# At the hole of the rivals, by touch: filling it with the earth around it while the button is held, one that has been closed and is dug open from inside, a worm that goes to their nest and not to yours, and others who settle there when their queen is dead. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var theirs: World; var ant: Ant
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func button() -> Vector2: return view._deed_button.global_position + view._deed_button.size / 2.0
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func until(done: Callable, most: int) -> bool:
	for i in range(most):
		if done.call(): return true
		await process_frame
	return done.call()
func at_their_hole(off: Vector2) -> void: var hole: Entrance = theirs.surface.entrances[0]; ant.position = hole.place + off; ant.bearing = (-off).angle(); await frames(100); view._camera.jump(); await frames(4)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; view.debug_tools = false; root.add_child(view); await frames(20)
	world = view._driver.world; theirs = view._driver.rivals().world; ant = world.find_ant(world.possessed_id); var hole: Entrance = theirs.surface.entrances[0]
	for one: World in [world, theirs]: one.raids().next_in = 1e9; one.weather().next_in = 1e9; one.colony.food = 900.0; one._foraging.scout_chance = 0.0
	hole.roof.clear(); hole.lid = 0.0; ant.reserve = 1e6; ant.is_steered = true; world.go_out(ant); theirs.surface.ants.clear()
	print("--- filling it"); await at_their_hole(Vector2(-hole.radius - 0.5, 0.0)); ok(says() == "FILL_HOLE", "at their hole the button offers to fill it", says()); await shot("hole")
	touch(true, button(), 1); await frames(200); ok(hole.filled > 0.2 and hole.filled < 0.7, "the longer it is held the fuller it gets", snappedf(hole.filled, 0.01)); await shot("filling"); ok(view._deed_button._progress > 0.2, "and the button shows how far one has got")
	ok(await until(func() -> bool: return hole.filled >= 1.0, 500), "until it is full"); await frames(10); touch(false, button(), 1); await frames(4); ok(theirs.nest.plugs.size() > 0 and says() != "FILL_HOLE", "and closed", theirs.nest.plugs.size()); await shot("full")
	view._driver.speed = 10; ok(await until(func() -> bool: return hole.filled <= 0.0, 2400), "whoever lives there digs it open again"); view._driver.speed = 1; ok(theirs.nest.plugs.is_empty(), "all of it")
	print("--- a worm for them"); theirs.raids().take_over(world.raids(), theirs, Rng.new(4), hole.place + Vector2(-9.0, 5.0)); await at_their_hole(Vector2(-3.5, -4.5)); var worm: Worm = theirs.raids().worm; await frames(30); ok(worm != null and world.raids().worm == null and world.raids().is_elsewhere, "it is with them and not with you"); await shot("worm")
	ok(view._their_worm_renderer.drawn_place(0.0) != Vector2.INF, "and one sees it outside", view._their_worm_renderer.drawn_place(0.0)); theirs.raids()._die(theirs); theirs.raids().worm = null; await frames(6); ok(not world.raids().is_elsewhere, "when it has gone the next one may come to you")
	print("--- others settle there"); theirs.colony.lose_queen(); view._driver.rivals().settled_in = 0.2; await frames(30); ok(view._driver.rivals().generation == 1, "not while you are there to see it")
	var own: Entrance = world.surface.entrances[0]; ant.position = own.place + Vector2(-3.0, 0.0); await frames(60); var now: World = view._driver.rivals().world
	ok(view._driver.rivals().generation == 2 and now != theirs and now.living_ants().size() == 4, "a young queen lives there now, with four workers", now.living_ants().size()); ok(view._driver.world.surface.others == now.surface.ants and view._nests.size() == 1, "and the view knows them")
	theirs = now; world = view._driver.home; ant = view._driver.possessed_ant(); await at_their_hole(Vector2(-4.5, 1.0)); await shot("settlers"); ok(theirs.surface.entrances[0] != hole, "in a nest of their own")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
