# Young queens with wings, and walking over to the second nest and back by touch. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
func walk(way: int, until: Callable, most: int) -> bool:
	touch(true, Vector2(900, 700)); await frames(1); slide(Vector2(900 + 20 * way, 700)); await frames(1); slide(Vector2(900 + 220 * way, 700))
	for i in range(most):
		await process_frame
		if until.call(): touch(false, Vector2(900 + 220 * way, 700)); await frames(8); return true
	touch(false, Vector2(900 + 220 * way, 700)); await frames(2); return false
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var kin: Kin = view._driver.kin; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 900.0; var ant := world.find_ant(world.possessed_id); world.daytime.hour = 0.4
	print("--- a young queen"); var queen := world._add_colony_ant(Ant.Caste.WINGED, Vector2(32.0, 5.3)); queen.rest_left = 5.0; put(queen, Vector2(33.0, 5.3)); put(ant, Vector2(31.0, 5.3)); view._camera.jump(); await frames(20); await shot("queen_nest")
	queen.age = 100.0; queen.state = Ant.State.SWARMING; queen.entrance_id = 0; world.go_out(queen); queen.bearing = 0.3; ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); ant.position = world.surface.entrances[0].place + Vector2(1.0, 2.6); view._camera.jump(); await frames(14); await shot("queen_out")
	var i := 0
	while queen.flight < 1.2 and i < 600: await process_frame; i += 1
	await shot("queen_flies"); while world.flown == 0 and i < 1200: await process_frame; i += 1
	ok(world.flown == 1, "she flies off"); kin.founds_in = 0.05; await frames(12); ok(kin.worlds.size() == 2, "and has a nest of her own")
	print("--- over to it"); ant.position = Vector2(world.surface.size.x - 7.0 if kin.side > 0 else 7.0, 30.0); await frames(6); view._camera.jump(); await frames(12); await shot("notch")
	var mine := world.living_ants().size()
	ok(await walk(kin.side, func() -> bool: return view._driver.world != world, 500), "over the edge by dragging that way"); await frames(40)
	var other: World = view._driver.world; ok(other == kin.worlds[1] and view.terrain == other.nest.terrain, "and there is the other ground", other.living_ants().size()); await shot("over")
	ok(world.living_ants().size() == mine - 1 and other.find_ant(other.possessed_id) == ant, "with the same ant")
	ok(view._colony_numbers._said[1] == other.living_ants().size(), "the numbers are those of the other colony", view._colony_numbers._said.slice(0, 3))
	var ticks := world.tick_count; await frames(30); ok(world.tick_count > ticks and other.tick_count > 0, "the first one lives on")
	ant.position = other.surface.entrances[0].place + Vector2(2.0, 0.0); view._camera.jump(); await frames(10); ant.entrance_id = 0; other.come_in(ant); await frames(60); await shot("other_nest")
	print("--- and back"); other.nest.ants.erase(ant); other._movement.leave(ant); other.surface.add_ant(ant); ant.position = Vector2(4.0 if kin.side > 0 else other.surface.size.x - 4.0, 30.0); view._camera.jump(); await frames(12)
	ok(await walk(-kin.side, func() -> bool: return view._driver.world == world, 500), "home again"); await frames(30); ok(view.terrain == world.nest.terrain and view._driver.ticking, "and all goes on"); await shot("back")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
