# Tunnels that are too wide, by touch: laying earth along a wall with the button held, workers that go on, and three loads that close one from wall to wall. args: out=<dir> for pictures
extends SceneTree
const X := 41.0
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var nest: NestSim; var ant: Ant
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture.
func shot(name: String) -> void:
	if out == "": return
	view._camera.jump(); RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / float(root.size.y)
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos / k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos / k(); Input.parse_input_event(e)
func button() -> Vector2: return view._deed_button.global_position + view._deed_button.size / 2.0
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func put(at: Vector2) -> void: world.movement().place(ant, nest.terrain, at); await frames(8)
func give(cells := 102) -> void: ant.carried = Ant.Carried.SPOIL; ant.load_cells = cells; ant.load_clay = 0; await frames(6)
func wide(y: float) -> float:
	var open := 0
	for x in range(int((X - 4.0) * 8), int((X + 4.0) * 8)): if not nest.terrain.is_solid(Vector2i(x, int(y * 8))): open += 1
	return open / 8.0
func is_through() -> bool: return nest.terrain.tiles_joined_to(Vector2(X, 6.0))[16 * nest.terrain.width_tiles() + int(X)] == 1
# Everybody has a load of earth and nothing better to do.
func busy(until: Callable, most: int) -> int:
	for i in range(most):
		if until.call(): return i
		for one in world.living_ants():
			one.reserve = one.full_reserve
			if one != ant and one.caste == Ant.Caste.WORKER and one.state == Ant.State.IDLE and one.scene_id == 0 and one.carried == 0 and one.position.x < 36.0: one.state = Ant.State.HAULING_SPOIL; one.carried = Ant.Carried.SPOIL; one.load_cells = 32; one.load_clay = 0
		view._driver.kin.tick(TickInput.away() if not ant.is_steered else TickInput.new())
	return most
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; view.debug_tools = false; root.add_child(view); await frames(20)
	world = view._driver.world; nest = world.nest; ant = world.find_ant(world.possessed_id); world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.colony.food = 5000.0; world._foraging.scout_chance = 0.0; world._digging.dig_chance = 0.0
	for y in range(40): for x in range(17): nest.terrain.hollow_out(Vector2(X - 1.6 + 3.2 * x / 16.0, 4.6 + y * 0.34), 0.4)
	for x in range(20): nest.terrain.hollow_out(Vector2(36.0 + x * 0.3, 4.7), 0.7)
	view._terrain_renderer.rebuild(); await frames(60); print("--- laying earth along a wall"); await put(Vector2(X - 2.0, 9.0)); ok(world.closing().plug_behind(ant, world) == null, "nothing closes a tunnel %.1f tiles wide" % wide(9.5), says())
	await give(); ok(says() == "BUILD_WALL", "with earth in the jaws the button offers to build", says()); var before := wide(10.0); await shot("wide")
	touch(true, button(), 1); await frames(3); touch(true, Vector2(900, 500)); await frames(1); slide(Vector2(900, 530)); await frames(1); slide(Vector2(900, 720)); await frames(75); await shot("laying"); touch(false, Vector2(900, 720)); touch(false, button(), 1); await frames(10)
	ok(wide(10.0) < before - 0.12, "running along the wall makes it thicker", [before, wide(10.0)]); ok(nest.sites.size() > 0 and not nest.sites[0].is_fill, "and the others are to go on"); ok(ant.carried != Ant.Carried.NOTHING or ant.load_cells == 0, "it has used up some of its load", ant.load_cells)
	var y: float = nest.sites[0].root.y; await put(Vector2(35.0, 5.3)); var took := busy(func() -> bool: return nest.sites.is_empty(), 6000); ok(nest.sites.is_empty() and wide(y) < world._closing.tunnel_width_max + 0.1, "until it is as narrow as others", [wide(y), "%d s" % (took / 20)])
	view._terrain_renderer.rebuild(); ant.carried = Ant.Carried.NOTHING; await put(Vector2(X + 0.6, y + 0.4)); await shot("narrow")
	print("--- three loads"); y = 14.5
	for i in range(3):
		await put(Vector2(X - 2.0, y)); await give(110); if i == 2: await shot("third_load")
		if i == 1: ok(view._deed_button._laid == 1, "the sign counts the loads", view._deed_button._laid)
		touch(true, button(), 1); await frames(5); touch(false, button(), 1); await frames(8)
	ok(nest.sites.size() == 1 and nest.sites[0].is_fill and nest.sites[0].is_begun, "with the third the others begin to bring theirs", nest.sites.size()); ok(is_through(), "there is still a way through"); await shot("filling")
	await put(Vector2(35.0, 5.3)); took = busy(func() -> bool: return nest.sites.is_empty(), 6000); ok(nest.sites.is_empty() and not is_through(), "and then there is none", "%d s" % (took / 20))
	view._terrain_renderer.rebuild(); ant.carried = Ant.Carried.NOTHING; await put(Vector2(X - 2.0, 12.3)); await shot("closed"); ok(nest.plugs.is_empty(), "nobody digs it open again: there is nothing behind it that they need")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
