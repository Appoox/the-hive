# In the nest of the rivals, by touch: walking in, the view that tips over into it, taking a larva with the button, being caught and rubbing oneself loose, coming out with the larva, and that your own nest looks as before afterwards. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var theirs: World; var ant: Ant
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture.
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
func settled() -> void:
	while view._tipping != null: await process_frame
	view._camera.jump(); await frames(4)
func button() -> Vector2: return view._deed_button.global_position + view._deed_button.size / 2.0
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func put(who: Ant, at: Vector2) -> void: theirs.movement().place(who, theirs.nest.terrain, at)
# One of theirs that has nothing to do.
func one_of_theirs(at: Vector2) -> Ant: var one := theirs._add_colony_ant(Ant.Caste.WORKER, at); one.reserve = 1e6; one.rest_left = 1e6; one.age = one.life * 0.3; put(one, at); return one
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; view.debug_tools = false; root.add_child(view); await frames(20)
	world = view._driver.world; theirs = view._driver.rivals().world; ant = world.find_ant(world.possessed_id); var hole: Entrance = theirs.surface.entrances[0]
	for one: World in [world, theirs]: one.raids().next_in = 1e9; one.weather().next_in = 1e9; one.colony.food = 900.0; one._foraging.scout_chance = 0.0; one.nest.queen.stroll_speed = 0.0
	hole.roof.clear(); hole.lid = 0.0; world.daytime.hour = 0.3; theirs.daytime.hour = 0.3; ant.reserve = 1e6
	for one: Ant in theirs.nest.ants.duplicate(): theirs.nest.ants.erase(one)
	var numbers: Array = view._colony_numbers._said.duplicate(); ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); ant.position = hole.place + Vector2(-12.0, 0.0); ant.bearing = 0.0; await frames(100); await settled(); await shot("hill")
	print("--- in"); ok(await drag(Vector2.RIGHT, func() -> bool: return ant.is_abroad, 400), "one walks into their hole"); ok(view._driver.world == theirs and view._nest_of == theirs and view._driver.home == world, "their nest is on the screen")
	ok(view._tipping != null, "the view tips over into it"); await frames(14); await shot("tipping"); await settled(); ok(view.terrain == theirs.nest.terrain and view._shown_scene == 0, "and is there")
	ok(view._colony_numbers._said[1] == numbers[1], "the numbers are still those of your colony", view._colony_numbers._said.slice(0, 3))
	print("--- a larva"); var larva: Colony.Larva = theirs.colony.larvae.filter(func(one: Colony.Larva) -> bool: return one.scene_id == 0 and not one.is_carried and one.growth > 60.0)[0]
	put(ant, theirs.nest.floor_below(larva.place) + Vector2(-2.2, -0.2)); ant.facing_sign = 1; await frames(8); view._camera.jump(); await shot("brood"); ok(await drag(Vector2.RIGHT, func() -> bool: return says() == "TAKE_LARVA", 200), "the button offers to take one", says())
	touch(true, button(), 1); await frames(4); touch(false, button(), 1); await frames(8); ok(ant.carried == Ant.Carried.LARVA, "and it has it", says()); var mine := world.colony.larvae.size(); await shot("theft")
	print("--- the app is left in there, and opened again"); ColonyFile.write(view._driver.kin); root.remove_child(view); view.queue_free(); await frames(2)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(40); ok(view._nest_of == view._driver.home and view.terrain == view._driver.home.nest.terrain, "the picture behind the signs is one of your own nest"); await shot("left")
	var go_on: Vector2 = view._start_picture._signs[StartSign.Kind.GO_ON].position + Vector2.ONE * StartSign.SIZE / 2.0; touch(true, go_on); await frames(5); touch(false, go_on); await frames(20); view._fade.color.a = 0.0; ColonyFile.erase()
	world = view._driver.home; theirs = view._driver.rivals().world; hole = theirs.surface.entrances[0]; ant = (world.abroad + world.living_ants())[0]
	ok(ant.id == world.possessed_id and ant.carried == Ant.Carried.LARVA and view._driver.world == theirs and view._nest_of == theirs and not view._alarm_button.visible, "and then one is in theirs again, with the larva"); await shot("back")
	print("--- caught"); var other := one_of_theirs(ant.position + Vector2(-1.3, 0.0)); var n := 0
	while not ant.was_held and n < 200: await process_frame; n += 1
	ok(ant.was_held and other.is_biting, "whoever smells it takes hold of it", n); await frames(20); await shot("caught"); var health := ant.health; await frames(30); ok(ant.health < health, "and bites", snappedf(health - ant.health, 0.1)); ok(ant.carried == Ant.Carried.LARVA, "it keeps the larva")
	n = 0; touch(true, AT); await frames(1)
	while ant.was_held and n < 40: slide(AT + Vector2(150 if n % 2 == 0 else -20, 0)); await frames(4); n += 1
	touch(false, AT); ok(n < 14 and other.dazed_left > 0.0, "rubbing gets it loose", n); theirs.nest.ants.erase(other)
	print("--- out"); put(ant, theirs.nest.rim_toward(theirs.nest.entrances[0], -1.0) + Vector2(0.0, 1.5)); await frames(10); view._camera.jump(); ok(await drag(Vector2.UP, func() -> bool: return not ant.is_abroad, 400), "up the shaft and out"); await frames(16); await shot("out"); await settled()
	ok(ant.scene_id == 1 and ant.position.distance_to(hole.place) < 6.0 and view._driver.world == world, "beside their hill", snappedf(ant.position.distance_to(hole.place), 0.1)); ok(world.colony.larvae.size() == mine + 1 and ant.larva in world.colony.larvae, "and the larva is one of yours"); await shot("home")
	print("--- your own nest"); ant.position = world.surface.entrances[0].place + Vector2(-2.0, 0.0); ant.bearing = 0.0; await frames(6); ok(await drag(Vector2.RIGHT, func() -> bool: return ant.scene_id == 0, 300), "home again"); await settled(); ok(view._nest_of == world and view.terrain == world.nest.terrain, "your own nest is on the screen")
	var shows: Image = view._terrain_renderer._image; var again: Image = view._terrain_renderer._smoothed(Rect2i(0, 0, world.nest.terrain.width, world.nest.terrain.height)); var differs := 0
	for i in range(0, shows.get_data().size(), 4): if shows.get_data()[i] != again.get_data()[i]: differs += 1; break
	ok(differs == 0, "as it is now"); await shot("own")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
