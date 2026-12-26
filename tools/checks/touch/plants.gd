# Plants by touch: a seed put down with the button takes root, one sees through the leaves around one's ant, walks round the stem, and takes up a seed that has fallen. args: out=<dir>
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
# The thumb goes down in the left half and pulls `way` for so many frames.
func pull(way: Vector2, n: int) -> void:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); var down := InputEventScreenTouch.new(); down.index = 0; down.pressed = true; down.position = from; Input.parse_input_event(down); await frames(2)
	for i in range(n):
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 8.0, 90.0); drag.relative = way * 8.0; Input.parse_input_event(drag); await frames(1)
	var up := InputEventScreenTouch.new(); up.index = 0; up.pressed = false; up.position = from + way * 90.0; Input.parse_input_event(up); await frames(3)
func colour_at(place: Vector2) -> Color:
	await RenderingServer.frame_post_draw; var at: Vector2 = view._views[1].get_global_transform_with_canvas() * (place * view._tile_size) if "_views" in view else (view._plant_renderer.get_global_transform_with_canvas() * (place * view._tile_size))
	return root.get_texture().get_image().get_pixelv(Vector2i(at / k()).clamp(Vector2i.ZERO, root.size - Vector2i.ONE))
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.daytime.hour = 0.2; var s := world.surface; var p := s.plants; var line: Vector2 = s.entrances[0].place
	ok(p.all.size() >= 30 and p.all.all(func(plant): return plant.place.distance_to(line) > 4.0), "wild plants and flowers stand there from the beginning, and none at the entrance", p.all.size())
	for a in world.nest.ants: a.reserve = a.full_reserve
	s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear(); p.all.clear(); p.changes += 1
	for source in s.sources: source.crumbs = 0
	var ant: Ant = view._driver.possessed_ant(); var spot := line + Vector2(11.0, 8.0); ant.entrance_id = 0; world.go_out(ant); ant.position = spot; ant.carried = Ant.Carried.FOOD; ant.load_kind = Crumb.Kind.SUNFLOWER_SEED; view._show_scene(1); view._camera.jump(); await frames(20)
	ok(view._deed_button.shown_deed() == Handling.Deed.PUT_DOWN_FOOD, "with a seed in its jaws the button puts it down", view._deed_button.shown_deed()); await press_button()
	ok(ant.carried == Ant.Carried.NOTHING and s.loose_crumbs.size() == 1 and s.is_left_alone(0), "it lies there, and workers leave it alone"); await shot("seed")
	ant.position = spot + Vector2(-2.0, 0.0); await seconds(p.roots_in + 2.0)
	ok(p.all.size() == 1 and p.all[0].species == Plant.Species.SUNFLOWER and s.loose_crumbs.is_empty(), "after half a minute it has taken root", p.all.size())
	var plant: Plant = p.all[0]; await seconds(60.0); var young := plant.grown; await shot("young"); ok(young > 0.09, "it grows", young); ok(view._plant_renderer._drawn.has(plant.id), "and is drawn")
	plant.grown = 1.0; ant.position = plant.place + Vector2(-1.0, 0.7); view._camera.jump(); await frames(50); await shot("under")
	ok(view._plant_renderer._clear > 0.95, "around your ant one sees through the leaves", view._plant_renderer._clear)
	var body: Vector2 = view._driver.drawn_pose(ant).position; var seen := await colour_at(body); ok(seen.get_luminance() < 0.3, "so it can be seen under them", seen)
	ant.position = plant.place + Vector2(-1.6, 0.36); ant.bearing = 0.0; await frames(5); await pull(Vector2.RIGHT, 110)  # Straight against it your ant would climb it (on_plants).
	ok(ant.position.x > plant.place.x + 0.3 and absf(ant.position.y - plant.place.y) > plant.stem(), "it walks round the stem, not through it", ant.position - plant.place)
	world.daytime.days = 1; world.daytime.hour = 0.62; world.tick(TickInput.new()); await seconds(3.0); ok(plant.seeds > 0, "late in summer it carries seeds", plant.seeds); view._camera.jump(); await frames(12); await shot("ripe")
	world.daytime.days = 2; world.daytime.hour = 0.1; for a in s.ants: if a != ant: a.reserve = a.full_reserve
	await seconds(75.0); ok(s.loose_crumbs.size() > 0, "in autumn they fall, one by one", s.loose_crumbs.size())
	if s.loose_crumbs.size() > 0: ant.position = s.loose_crumbs[0] + Vector2(-0.25, 0.0); ant.bearing = 0.0; await frames(12)
	ok(view._deed_button.visible and view._deed_button.shown_deed() == Handling.Deed.TAKE_FOOD, "the button takes one up", view._deed_button.shown_deed()); await press_button()
	ok(ant.carried == Ant.Carried.FOOD and ant.load_kind == Crumb.Kind.SUNFLOWER_SEED, "and it is a sunflower's", ant.load_kind); view._camera.jump(); await frames(12); await shot("autumn")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
