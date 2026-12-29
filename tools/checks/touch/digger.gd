# A worm that digs in from above, one that gets away through the ground, what is left of the dead, and the ant that comes to fetch you. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
# Nothing is drawn meanwhile: that is most of what it costs.
func run_until(is_so: Callable, seconds: float) -> bool:
	RenderingServer.render_loop_enabled = false
	for i in range(roundi(seconds * 20)):
		if is_so.call(): break
		world.tick(view._driver.input)
		if i % 20 == 0: await process_frame
	RenderingServer.render_loop_enabled = true
	return is_so.call()
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 900.0; var ant := world.find_ant(world.possessed_id)
	world.raids()._tuning["digs_from"] = 1; world.raids()._tuning["digs_chance"] = 1.0
	print("--- from above"); world.raids().visits = 6; var send := TickInput.new(); send.send_worm = true; world.tick(send); await frames(8); var worm := world.raids().worm
	ok(worm != null and worm.head.scene_id == SceneSim.SceneId.SURFACE and worm.digs_in, "it comes over the ground, and means to dig", worm.head.position if worm != null else ""); if worm == null: quit(1); return
	var line: Vector2 = world.surface.entrances[0].place; worm.entrance_id = 0; worm.head.position = line + Vector2(-8, 4); worm.path.clear(); worm.path_scenes.clear(); worm.drag_body()
	ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); ant.position = line + Vector2(1.5, 5.5); world.daytime.hour = 0.3; view._camera.jump()
	ok(await run_until(func() -> bool: return worm.state == Worm.State.SEARCHING, 20.0), "it noses about above the nest"); await run_until(func() -> bool: return false, 4.0); view._camera.jump(); await frames(12); await shot("searching")
	ok(await run_until(func() -> bool: ant.position = line + Vector2(1.5, 5.5); return worm.state == Worm.State.DIGGING, 40.0), "it digs in where the earth is loose", "after %.1f s" % worm.searched); await frames(3); await shot("breaks_in")
	ok(nest.entrances.size() == 2 and nest.entrances[1].is_worms, "that is a new entrance", nest.entrances.map(func(e): return snappedf(e.x, 0.1))); await frames(20); await shot("hole")
	world.come_in(ant); await run_until(func() -> bool: return worm.mouth().y > 6.0, 40.0)
	put(ant, worm.mouth() + (Vector2(6, 0) if worm.mouth().x < 30.0 else Vector2(-6, 0))); view._camera.jump(); await frames(30); await shot("digging_1"); await frames(20); await shot("digging_2")
	var drawn: WormRenderer = view._worm_renderers[0]; var least := INF; var most := -INF; var cracks := 0
	for i in range(100):
		await process_frame
		if worm.state != Worm.State.DIGGING: break
		var ahead: float = (drawn._middles[0] - worm.mouth()).dot(Vector2.from_angle(worm.head.bearing)); least = minf(least, ahead); most = maxf(most, ahead); cracks = maxi(cracks, drawn._earth._cracks.size())
	ok(most - least > 0.35, "its head thrusts, draws back and thrusts again", "%.2f to %.2f tiles ahead" % [least, most]); ok(cracks > 0 and drawn._earth._lumps.size() > 10, "the ground cracks and breaks to crumbs", [cracks, drawn._earth._lumps.size()])
	ok(await run_until(func() -> bool: return worm.state != Worm.State.DIGGING, 60.0), "it comes out in the nest"); await frames(20); await shot("through")
	print("--- the dead"); ant = world.find_ant(world.possessed_id); worm.health = 0.0; await frames(200); ok(worm.state == Worm.State.DEAD and nest.remains.size() >= 1, "killed, it stays and is food", nest.remains.map(func(b): return b.crumbs))
	put(ant, worm.head.position + Vector2(0, 0)); view._camera.jump(); var dead: Ant = world._add_colony_ant(Ant.Caste.WORKER, nest.nursery); put(dead, nest.floor_below(ant.position + Vector2(-2.5, 0.3))); world.kill(dead); await frames(30); await shot("dead")
	ok(world.deed() == Handling.Deed.TAKE_MEAT, "your ant can take some of it", world.deed())
	worm.remains.crumbs = ceili(worm.remains.full * 0.3); await frames(10); await shot("dead_half_eaten"); worm.remains.crumbs = 0; await frames(260); ok(world.raids().worm == null, "and it is gone when all of it has been taken")
	print("--- the ant that fetches you"); ant = world.find_ant(world.possessed_id); ant.carried = Ant.Carried.NOTHING; ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); ant.position = world.surface.entrances[0].place + Vector2(16, 4); view._camera.jump(); await frames(10)
	var caller: Ant = world._add_colony_ant(Ant.Caste.WORKER, Vector2(29.4, 4.0)); var met := false; world._add_colony_ant(Ant.Caste.WORKER, Vector2(29.4, 4.0))
	for i in range(1500):
		if i % 30 == 0: world.alarm().raise(caller, world)
		await process_frame
		var messenger := world.find_ant(world.messenger().ant_id)
		if messenger != null and world.messenger().has_met: met = true; await frames(6); await shot("called"); break
	ok(met, "an ant comes running")
	var shown: AntRenderer = view._ant_renderers[1]; var way := shown._way_to_danger(shown.last_marked(), shown._view()); ok(world.messenger().told == Messenger.News.ALARM and way != Vector2.ZERO and absf(way.angle_to(world.surface.entrances[0].place - ant.position)) < 0.05, "and from then on an arrow points home", way); ok(view._buzz.last == Buzz.DRUMS, "and the phone has drummed", view._buzz.last)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
