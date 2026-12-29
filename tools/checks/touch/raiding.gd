# How the rivals come to you, by touch: the buttons in the Colony panel, their scout on your hill and the ant that tells you, with an arrow and a buzz, how they gather on theirs, wait before your hole and go in for larvae, the border that the scent button shows, and your patrol, which sees them gather. args: out=<dir> for pictures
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
func quiet(whose: World) -> void:
	whose.raids().next_in = 1e9; whose.weather().next_in = 1e9; whose._foraging.scout_chance = 0.0; whose.nest.queen.stroll_speed = 0.0; whose.climbing().fetchers = 0.0; whose.colony.food = 500.0
	for one: Entrance in whose.surface.entrances: one.roof.clear(); one.lid = 0.0
func tap(at: Vector2) -> void: touch(true, at, 1); await frames(3); touch(false, at, 1); await frames(3)
func middle_of(control: Control) -> Vector2: return control.global_position + control.size / 2.0
func settled() -> void:
	while view._tipping != null: await process_frame
	view._camera.jump(); await frames(4)
# Which way the arrow beside your ant points that shows danger, or zero if there is none.
func arrow() -> Vector2: var shown: AntRenderer = view._ant_renderers[ant.scene_id]; return shown._way_to_danger(shown.last_marked(), shown._view()) if shown.last_marked() != null else Vector2.ZERO
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20)
	world = view._driver.world; var rivals: Rivals = view._driver.rivals(); theirs = rivals.world; ant = world.find_ant(world.possessed_id); var raiding := rivals.raiding; var border := rivals.border
	quiet(world); quiet(theirs); ant.reserve = 1e6; ant.is_steered = true; world.daytime.hour = 0.3; raiding._scouts_at = INF; raiding._fills_at = INF; raiding._moment_day = 1000; rivals.brawl.brawls_from = 1e9
	for whose: World in [world, theirs]:
		for one: Ant in whose.nest.ants.duplicate(): if one != ant: whose.nest.ants.erase(one)
	for i in range(14): one_of(theirs, Ant.Caste.SOLDIER if i % 3 == 0 else Ant.Caste.WORKER, theirs.nest.granary).rest_left = 0.0
	var here: Vector2 = world.surface.entrances[0].place; var there: Vector2 = theirs.surface.entrances[0].place
	print("--- the Colony panel"); var panel: ColonyOverlay = view._colony_overlay; view._watch(true); await frames(20); ok(panel._rival_row.is_visible_in_tree(), "there is a row for the rivals"); await tap(middle_of(panel._rival_row.get_child(0)))
	ok(await until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_GOES, 30), "Scout sends their scout", Raiding.Stage.keys()[raiding.stage]); await frames(20); ok("scout goes" in panel._raid_reading.text, "and it says so", panel._raid_reading.text); await shot("panel"); view._watch(false); await frames(10)
	print("--- their scout"); var scout: Ant = Leading.find(raiding.scout_id, theirs); theirs.go_out(scout) if scout.scene_id == 0 else null; scout.position = here + Vector2(5.0, 1.0); ant.entrance_id = 0; world.go_out(ant) if ant.scene_id == 0 else null
	ant.position = here + Vector2(0.0, 24.0); var witness := one_of(world, Ant.Caste.WORKER, world.nest.granary); world.go_out(witness); witness.position = here + Vector2(4.0, 1.0); witness.bearing = 0.0; witness.state = Ant.State.FORAGING; witness.search_left = 1e6
	ok(await until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_COUNTS, 200), "she walks about on your hill and counts"); ok(await until(func() -> bool: return world.messenger().is_about_strangers() and world.messenger().ant_id == witness.id, 300), "one of yours has seen her")
	ok(await until(func() -> bool: return world.messenger().has_met, 1500), "and comes and tells you"); await settled(); await frames(10); await shot("told")
	ok(world.messenger().told == Messenger.News.SCOUT and arrow().angle_to(scout.position - ant.position) < 0.05 and arrow() != Vector2.ZERO, "an arrow beside your ant points to her", arrow()); ok(view._buzz.last == Buzz.DRUMS and view._buzz.count == 1, "and the phone has drummed once", view._buzz.count)
	ok(await until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_RETURNS, 1500), "then she goes home", raiding.reckoned); await frames(6); ok(arrow() == Vector2.ZERO, "and the arrow is gone")
	print("--- they gather"); raiding.raids_from = 0.01; scout.position = there + Vector2(-2.0, 0.0); ok(await until(func() -> bool: return raiding.stage == Raiding.Stage.GATHERS, 400), "she fetches the others", Raiding.Stage.keys()[raiding.stage]); world.messenger().ant_id = -1; ant.position = there + Vector2(-3.9, 1.6); ant.bearing = 0.0
	var around := func() -> int: return theirs.surface.ants.filter(func(one: Ant) -> bool: return one.position.distance_to(there) < 9.0).size()
	ok(await until(func() -> bool: return around.call() >= 6, 3600), "they walk round and round their hole, for all to see", around.call()); await settled(); await until(func() -> bool: return theirs.surface.ants.filter(func(one: Ant) -> bool: return absf(one.position.x - ant.position.x) < 6.0 and absf(one.position.y - ant.position.y) < 2.6).size() >= 6, 900); await shot("gathering")
	print("--- they come"); raiding._for = 1e6; ok(await until(func() -> bool: return raiding.stage == Raiding.Stage.MARCHES, 200), "they set out"); var row: Array[Ant] = theirs.leading().row; scout = Leading.find(raiding.scout_id, theirs)
	for one: Ant in [scout] + row: if one.scene_id == 0: theirs.go_out(one)
	scout.position = here + Vector2(12.0, 1.0); for i in range(row.size()): row[i].position = scout.position + Vector2(1.2 + i * 1.1, 0.3 * (i % 2)); row[i].bearing = PI
	ant.position = here + Vector2(6.0, 2.4); ant.bearing = -0.4; ant.health = 1e9; await frames(6); await settled()
	ok(await until(func() -> bool: return scout.position.distance_to(here) < Raiding.WAITS_BEFORE + 0.4, 300) and not scout.wants_in, "before your hole she waits", snappedf(scout.position.distance_to(here), 0.1)); await frames(70); await shot("before_your_hole")
	ok(await until(func() -> bool: return scout.is_abroad, 900), "until all of them are there, and then they go in"); ok(raiding.stage == Raiding.Stage.RAIDS, "that is a raid", Raiding.Stage.keys()[raiding.stage])
	world.come_in(ant); world.movement().place(ant, world.nest.terrain, world.nest.floor_below(world.nest.nursery) + Vector2(0.0, -0.2)); await settled(); var larvae := world.colony.larvae.size();
	ok(await until(func() -> bool: return row.any(func(one: Ant) -> bool: return one.carried == Ant.Carried.LARVA) or world.colony.larvae.size() < larvae, 1500), "they take larvae"); await settled(); await shot("in_your_nest"); ok(await until(func() -> bool: return rivals.visits.taken[1] > 0, 3000), "and carry them off", rivals.visits.taken[1])
	print("--- the border"); if ant.scene_id == 0: ant.entrance_id = 0; world.go_out(ant)
	for one: Ant in theirs.surface.ants.duplicate(): theirs.surface.ants.erase(one)
	var middle := here.lerp(there, 0.5); ant.position = middle + Vector2(-2.0, 0.0); ant.bearing = 0.0; border.ground.clear(); await frames(20); await settled()
	ok(view._border_renderer != null and not view._border_renderer.visible, "one does not see whose ground it is"); await tap(middle_of(view._scent_button)); await frames(20); ok(view._border_renderer.visible and view._border_renderer._texture != null, "until one taps the scent button"); await shot("border"); var before := border.at(middle)
	for i in range(2): border.win(middle + Vector2(3.0, 0.0), true)
	await frames(30); ok(border.at(middle) > before + 0.3, "whoever wins a fight there pushes it back", "%.2f %.2f" % [before, border.at(middle)]); await shot("pushed_back"); await tap(middle_of(view._scent_button)); ok(not view._border_renderer.visible, "tapped again it is gone")
	print("--- your patrol"); raiding._call_off(theirs); var patrol := rivals.patrol; border.ground.clear()
	for one: Ant in theirs.nest.ants.duplicate(): theirs.nest.ants.erase(one)
	for one: Ant in world.surface.ants.duplicate() + world.nest.ants.duplicate() + world.nest.visitors.duplicate(): if one != ant: world.surface.ants.erase(one); world.nest.ants.erase(one); world.nest.visitors.erase(one)
	for i in range(12): one_of(theirs, Ant.Caste.SOLDIER if i % 3 == 0 else Ant.Caste.WORKER, theirs.nest.granary).rest_left = 1e6
	for i in range(5): one_of(world, Ant.Caste.WORKER, world.nest.granary)
	raiding._set_out = 0; world.messenger().ant_id = -1; world.messenger().told = Messenger.News.NOTHING; ant.position = here + Vector2(-0.6, 3.0); ant.bearing = -0.8; ant.health = 40.0; patrol.workers_each = 1.0; raiding.from_day = 0.0; world.daytime.hour = 0.2
	ok(await until(func() -> bool: return patrol.rounds.size() == 1 and world.find_ant(patrol.rounds[0].ant_id).scene_id == 1, 1500), "one of yours sets out on patrol"); var walker := world.find_ant(patrol.rounds[0].ant_id); await settled()
	await until(func() -> bool: return patrol.rounds.is_empty() or (patrol.rounds[0].next in [1, 2, 3, 4] and absf(walker.position.x - ant.position.x) < 4.0 and absf(walker.position.y - ant.position.y - 0.4) < 1.6 and walker.position.distance_to(ant.position) > 1.8), 900)
	ok(not patrol.rounds.is_empty() and patrol.rounds[0].next < 6 and walker.position.distance_to(here) < 6.5, "around your hill first", snappedf(walker.position.distance_to(here), 0.1)); await shot("patrol")
	ant.position = here + Vector2(-20.0, 9.0); world.messenger()._rest_left = 0.0; var drummed: int = view._buzz.count; raiding.hurry(theirs, true); ok(raiding.stage == Raiding.Stage.GATHERS, "the others gather for a raid")
	ok(await until(func() -> bool: return world.messenger().told == Messenger.News.TROOP, 60 * 80), "somebody on patrol sees it and tells you", snappedf(raiding._for, 0.1)); ok(raiding.stage == Raiding.Stage.GATHERS and raiding._for < 60.0, "while they are still at it", Raiding.Stage.keys()[raiding.stage]); await frames(60); await settled(); await shot("arrow")
	ok(arrow() != Vector2.ZERO and absf(arrow().angle_to(there - ant.position)) < 0.2, "the arrow points to their hill", arrow()); ok(view._buzz.count == drummed + Buzz.BEATS, "and the phone has drummed three times", view._buzz.count - drummed)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
