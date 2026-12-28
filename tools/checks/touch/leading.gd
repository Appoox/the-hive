# Ants that walk behind yours, by touch: touching them at home with the button held, the row through the nest and over the land, into the nest of the rivals, a worker that brings a larva home by itself, and sending them home. args: out=<dir> for pictures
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
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
const AT := Vector2(760, 620)
func drag(way: Vector2, until: Callable, most: int) -> bool:
	touch(true, AT); await frames(1); slide(AT + way * 30.0); await frames(1); slide(AT + way * 220.0); var done := false
	for i in range(most):
		await process_frame
		if until.call(): done = true; break
	touch(false, AT + way * 220.0); await frames(3); return done
func until(done: Callable, most: int) -> bool:
	for i in range(most):
		if done.call(): return true
		await process_frame
	return done.call()
func button() -> Vector2: return view._deed_button.global_position + view._deed_button.size / 2.0
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func one_of(whose: World, caste: Ant.Caste, at: Vector2) -> Ant: var one := whose._add_colony_ant(caste, at); one.reserve = 1e6; one.rest_left = 1e6; one.age = one.life * 0.3; whose.movement().place(one, whose.nest.terrain, at); return one
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; view.debug_tools = false; root.add_child(view); await frames(20)
	world = view._driver.world; theirs = view._driver.rivals().world; ant = world.find_ant(world.possessed_id); var hole: Entrance = theirs.surface.entrances[0]; var row: Array[Ant] = world.leading().row
	for one: World in [world, theirs]: one.raids().next_in = 1e9; one.weather().next_in = 1e9; one._foraging.scout_chance = 0.0; one.nest.queen.stroll_speed = 0.0
	hole.roof.clear(); hole.lid = 0.0; ant.reserve = 1e6; ant.is_steered = true
	for one: Ant in world.nest.ants.duplicate(): if one != ant: world.nest.ants.erase(one)
	for one: Ant in theirs.nest.ants.duplicate(): theirs.nest.ants.erase(one)
	theirs.surface.ants.clear(); world.colony.food = 0.0; world.nest.share_out(0.0)
	print("--- at home"); var there: Vector2 = world.nest.floor_below(world.nest.granary) + Vector2(-2.0, -0.2); world.movement().place(ant, world.nest.terrain, there); ant.facing_sign = 1
	var some: Array[Ant] = []; for i in range(5): some.append(one_of(world, Ant.Caste.SOLDIER if i in [1, 3] else Ant.Caste.WORKER, there + Vector2(1.1 + i * 0.75, 0.0)))
	await frames(12); view._camera.jump(); ok(says() == "TAKE_ALONG", "beside an ant that has nothing to do the button offers to take it along", says()); await shot("one")
	touch(true, button(), 1); await frames(6); ok(row.size() >= 1 and row[0].state == Ant.State.FOLLOWING, "touched, it comes along", row.size()); ok(await drag(Vector2.RIGHT, func() -> bool: return row.size() == 5, 200), "held, all that yours comes past come along", row.size()); await shot("all"); touch(false, button(), 1); await frames(3)
	print("--- out"); ant.entrance_id = 0; world.movement().place(ant, world.nest.terrain, world.nest.rim_toward(world.nest.entrances[0], -1.0) + Vector2(0.0, 2.5)); for one in some: world.movement().place(one, world.nest.terrain, ant.position + Vector2(0.0, 1.0 + 0.8 * some.find(one)))
	await frames(10); view._camera.jump(); await shot("shaft"); ok(await drag(Vector2.UP, func() -> bool: return ant.scene_id == 1, 400), "yours goes out"); await drag(Vector2.UP, func() -> bool: return false, 60); ok(await until(func() -> bool: return some.all(func(one: Ant) -> bool: return one.scene_id == 1), 600), "and all of them after it", some.filter(func(one: Ant) -> bool: return one.scene_id == 1).size())
	while view._tipping != null: await process_frame
	await drag(Vector2.RIGHT, func() -> bool: return false, 70); await frames(6); await shot("row"); ok(some.all(func(one: Ant) -> bool: return one.position.distance_to(ant.position) < 9.0), "in a row behind it", some.map(func(one: Ant) -> float: return snappedf(one.position.distance_to(ant.position), 0.1)))
	print("--- into their nest"); ant.position = hole.place + Vector2(-6.0, 0.0); ant.bearing = 0.0; for one in some: one.position = ant.position + Vector2(-1.0 - some.find(one) * 0.9, 0.2)
	await frames(60); view._camera.jump(); await shot("at_their_hole"); ok(await drag(Vector2.RIGHT, func() -> bool: return ant.is_abroad, 300), "yours goes in"); ok(await until(func() -> bool: return some.all(func(one: Ant) -> bool: return one.is_abroad), 600), "and all of them after it", some.filter(func(one: Ant) -> bool: return one.is_abroad).size())
	while view._tipping != null: await process_frame
	view._camera.jump(); await shot("inside"); var larva: Colony.Larva = theirs.colony.larvae.filter(func(one: Colony.Larva) -> bool: return one.scene_id == 0 and not one.is_carried)[0]; var mine := world.colony.larvae.size(); var lay: Vector2 = theirs.nest.floor_below(larva.place)
	theirs.movement().place(ant, theirs.nest.terrain, lay + Vector2(-1.8, -0.2)); for one in some: theirs.movement().place(one, theirs.nest.terrain, lay + Vector2(-2.4 + 0.5 * some.find(one), -0.2))
	view._camera.jump(); await frames(50); view._camera.jump(); await shot("grabbing"); ok(some.any(func(one: Ant) -> bool: return one.carried == Ant.Carried.LARVA), "a worker takes a larva by itself")
	ok(await until(func() -> bool: return world.colony.larvae.size() > mine, 1800), "and brings it out", world.colony.larvae.size() - mine)
	print("--- home"); world.leading().disband(world); await frames(10); ok(row.is_empty() and some.all(func(one: Ant) -> bool: return one.state != Ant.State.FOLLOWING or one.is_abroad), "sent home, nobody walks behind yours any more"); ok(await until(func() -> bool: return world.abroad.size() <= 1, 1800), "and all of them get out by themselves", world.abroad.size())
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
