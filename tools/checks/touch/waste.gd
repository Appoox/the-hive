# Waste by touch: a husk taken up with the button, carried out, and dropped where the heap is to be; workers bring theirs there. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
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
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func press_button() -> void:
	var at: Vector2 = view._deed_button.get_global_rect().get_center() / k()
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new(); e.index = 1; e.pressed = pressed; e.position = at; Input.parse_input_event(e); await frames(5)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; var nest := world.nest; var s := world.surface; var w := world.waste(); w.tidiers = 0.0; w.sprouts_in = 0.0; var e: Entrance = s.entrances[0]
	var ant: Ant = view._driver.possessed_ant(); var floor_there := nest.floor_below(nest.granary); var ends := nest.floor_ends(floor_there); var place := nest.floor_below(Vector2(ends.y - 1.0, floor_there.y - 0.4))
	var husk := w.add(Waste.Of.HUSK, nest, place, Crumb.Kind.NUT); world._movement.place(ant, nest.terrain, place - Vector2(0.3, 0.0)); view._camera.jump(); await frames(30)
	ok(view._deed_button.visible and view._deed_button.shown_deed() == Handling.Deed.TAKE_WASTE and view._deed_button._piece == husk, "beside a husk the button shows it", view._deed_button.shown_deed()); await shot("husk")
	await press_button(); ok(ant.piece == husk and nest.waste.is_empty(), "a tap takes it up"); await frames(20); await shot("in_jaws"); ok(view._colony_numbers._said[3] == Ant.Carried.WASTE, "and the numbers at the top show it")
	ant.entrance_id = 0; world.go_out(ant); ant.position = e.place + Vector2(9.0, -4.0); view._show_scene(1); await frames(20); ok(view._deed_button.shown_deed() == Handling.Deed.PUT_DOWN_WASTE, "outside the button drops it"); await press_button(); ok(w.heap.distance_to(ant.position) < 1.0 and s.waste.size() == 1, "and there the heap is from now on", w.heap); await shot("dropped")
	ant.position = w.heap + Vector2(-3.0, 0.0); await frames(10); ok(not view._deed_button.visible, "further off there is nothing to do")
	for i in range(3): w.add([Waste.Of.HUSK, Waste.Of.BAD_FOOD, Waste.Of.SPROUT][i], nest, place, [Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.BERRY, Crumb.Kind.NUT][i]).age = 1000.0
	w.tidiers = 3.0; await seconds(100.0); ok(s.waste.size() >= 4 and s.waste.all(func(piece): return piece.place.distance_to(w.heap) < 1.3), "workers bring theirs there", s.waste.size()); view._camera.jump(); await frames(5); await shot("heap")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
