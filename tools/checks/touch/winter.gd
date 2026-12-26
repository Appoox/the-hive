# Winter by touch: frost in the nest, digging nuts out of the snow by strokes, an ant that goes stiff, and carrying it home with the button. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var c := Vector2(1200, 700)
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func seconds(n: float) -> void:
	RenderingServer.render_loop_enabled = false; var until := world.tick_count + n * 20
	while world.tick_count < until: await process_frame
	RenderingServer.render_loop_enabled = true; await frames(3)
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func looks(area: Rect2) -> Color:
	await RenderingServer.frame_post_draw; var image := root.get_texture().get_image(); var size := Vector2(image.get_size()); var sum := Color(0, 0, 0, 0); var n := 0
	for y in range(int(area.position.y * size.y), int(area.end.y * size.y), 3):
		for x in range(int(area.position.x * size.x), int(area.end.x * size.x), 3): sum += image.get_pixel(x, y); n += 1
	return sum / n
func touch(pressed: bool, at: Vector2, finger := 0) -> void:
	var e := InputEventScreenTouch.new(); e.index = finger; e.pressed = pressed; e.position = at / k(); Input.parse_input_event(e)
func slide(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = at / k(); Input.parse_input_event(e)
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func swipe(way: Vector2) -> void:
	touch(true, c); await frames(1)
	for i in range(4): slide(c + way * (i + 1) / 4.0); await frames(1)
	touch(false, c + way); await frames(4)
func press_button() -> void:
	var at: Vector2 = view._deed_button.get_global_rect().get_center(); touch(true, at, 1); await frames(5); touch(false, at, 1); await frames(5)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.frost().closes_after = 1e9; var nest := world.nest; var s := world.surface; var e: Entrance = s.entrances[0]
	# In the nest
	var ant: Ant = view._driver.possessed_ant(); world._movement.place(ant, nest.terrain, Vector2(e.x + 0.5, 3.2)); view._camera.jump(); await frames(20); var area := Rect2(0.36, 0.2, 0.28, 0.45); var warm := await looks(area); await shot("warm")
	world.daytime.days = 3; world.daytime.hour = 0.3; world.seasons().snow = 1.0; await seconds(75.0); world._movement.place(ant, nest.terrain, Vector2(e.x + 0.5, 3.2)); view._camera.jump(); await frames(20); var cold := await looks(area); await shot("frozen")
	ok(world.frost().is_frozen(ant.position), "cold air has come down the open shaft", world.frost().at(ant.position)); ok(cold.b / cold.r > warm.b / warm.r + 0.2, "and one sees it: the walls are white with frost", [warm, cold])
	ok(ant.chill > 0.3, "the ant is stiff there", ant.chill)
	# Out in the snow, beside a nut that lies buried
	var source: SurfaceSim.FoodSource = s.sources[0]; source.position = e.place + Vector2(7.0, 2.0); source.kind = Crumb.Kind.NUT; source.crumbs = 9; source.full = 9; source.is_buried = true
	ant.entrance_id = 0; world.go_out(ant); ant.position = source.position + Vector2(-3.6, 0.0); ant.warmth = 1.0; view._show_scene(1); await frames(10)
	ok(view._buried_smell_renderer._origins().is_empty(), "nobody smells it from far off"); ok(not view._deed_button.visible, "and there is nothing to do yet")
	ant.position = source.position + Vector2(-0.85, 0.0); view._camera.jump(); await frames(10); ok(view._buried_smell_renderer._origins().size() == 1, "beside it one does"); await shot("buried")
	var from := ant.position; await swipe(Vector2(0, -150)); await frames(10); ok(ant.position.y < from.y - 0.05 and source.is_buried, "a drag past it steers", ant.position - from); ant.position = from; await frames(4)
	for i in range(3): await swipe(Vector2(150, 0))
	await frames(6); ok(not source.is_buried and world.snow().pits.size() == 1, "three strokes toward it dig it out", world.snow().pits); ok(view._deed_button.visible and view._deed_button.shown_deed() == Handling.Deed.TAKE_FOOD, "and the button takes a nut"); await shot("dug_out")
	# It stays out too long
	ant.position = e.place + Vector2(5.0, 1.0); ant.warmth = 0.02; await seconds(4.0); ok(ant in s.stiff and view._driver.possessed_ant() != ant, "it goes stiff, and you are another one"); ok(view._shown_scene == 0, "which is at home")
	var other: Ant = view._driver.possessed_ant(); other.warmth = 1.0; other.chill = 0.0; other.entrance_id = 0; world.go_out(other); other.position = ant.position + Vector2(-0.5, 0.0); other.bearing = 0.0; view._show_scene(1); await frames(10)
	ok(view._deed_button.shown_deed() == Handling.Deed.TAKE_ANT, "beside it the button shows an ant to take up"); await shot("stiff"); await press_button(); ok(other.burden == ant and s.stiff.is_empty(), "a tap takes it up"); await frames(10); await shot("carried")
	var was := other.position; touch(true, c); await frames(1); slide(c + Vector2(-150, 0)); await frames(90); touch(false, c); await frames(3); ok(other.position.x < was.x - 0.5, "and it walks with it", other.position - was)
	# At home, where it is warm
	world.frost().cold.fill(0.0); world.frost().felt.fill(0.0); for y: float in [3.2, 3.9, 4.6, 5.3, 6.0]:
		var plug := world.closing().plug_in_shaft(e, y, world)
		if plug != null: world.closing().close(plug, world); break
	world.come_in(other); nest.ants.erase(other); world._enter_nest(other, nest.granary + Vector2(4.0, 0.0)); view._show_scene(0); await frames(20); ok(view._deed_button.shown_deed() == Handling.Deed.PUT_DOWN_ANT, "in the nest the button puts it down"); await press_button(); await frames(10); await shot("put_down")
	ok(ant in nest.stiff, "it lies there"); await seconds(world.snow().wakes_in + 1.0); ok(ant in nest.ants, "and wakes up in the warm"); await shot("awake")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
