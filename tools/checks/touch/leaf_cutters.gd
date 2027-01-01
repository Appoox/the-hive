# The game with leaf-cutters by touch: the numbers at the top without seeds and meat, the button that goes on as each of the three sizes in turn, a tiny gardener who weeds and stays small outside too, and a leaf that is brought home. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var nest: NestSim; var garden: Garden
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture. That needs --fixed-fps.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at / k(); Input.parse_input_event(e)
func slide(at: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = at / k(); Input.parse_input_event(e)
func tap(button: Control) -> void: var at: Vector2 = button.get_global_rect().get_center(); finger(1, true, at); await frames(5); finger(1, false, at); await frames(6)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func you() -> Ant: return view._driver.possessed_ant()
func rub(way: Vector2, times: int, long := 80.0) -> void:
	var from := Vector2(520.0, 640.0); finger(0, true, from); await frames(1)
	for t in range(times):
		for i in range(1, 4): slide(from + way * long * i / 3.0); await frames(1)
		for i in range(1, 4): slide(from + way * long * (1.0 - i / 3.0)); await frames(1)
	finger(0, false, from); await frames(4)
func put(ant: Ant, at: Vector2) -> void: world.movement().place(ant, nest.terrain, nest.floor_below(at - Vector2(0.0, 0.3)) - Vector2(0.0, 0.15)); ant.state = Ant.State.IDLE; ant.carried = Ant.Carried.NOTHING
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10); RenderingServer.render_loop_enabled = false
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = 4; tuning["garden"]["mould_every"] = 1e9; tuning["worm"]["first_arrival"] = 1e9
	var choice := Choice.with(Choice.Ants.LEAF_CUTTERS); choice.left_out.append(Choice.Of.RIVALS)
	view._clear(); view._start(tuning, NestPlan.draw_up(4, false, tuning["nest_plan"], true), null, choice); await frames(5); world = view._driver.world; nest = world.nest; garden = world.garden(); var plot := nest.plots[0]
	print("--- what there is"); ok(view._colony_numbers.lives_on_fungus and view._colony_numbers._said[20] == garden.to_spare and garden.to_spare > 0, "the garden is what they live on", garden.to_spare); var wide: float = view._colony_numbers.size.x
	var by_caste := func(caste: Ant.Caste) -> Array: return world.living_ants().filter(func(a: Ant) -> bool: return a.caste == caste)
	ok(by_caste.call(Ant.Caste.GARDENER).size() >= 2 and by_caste.call(Ant.Caste.SOLDIER).size() == 4, "there are tiny gardeners, workers and four soldiers", [by_caste.call(Ant.Caste.GARDENER).size(), by_caste.call(Ant.Caste.WORKER).size(), by_caste.call(Ant.Caste.SOLDIER).size()])
	print("--- three sizes"); var worker := you(); var tiny: Ant = by_caste.call(Ant.Caste.GARDENER)[0]; var soldier: Ant = by_caste.call(Ant.Caste.SOLDIER)[0]
	for a in world.living_ants(): if a != worker: a.busy_left = 1e9; a.plot = null; a.state = Ant.State.IDLE
	for a: Ant in nest.ants.duplicate(): if a != worker and a != tiny and a != soldier: nest.ants.erase(a)
	var there := plot.place; put(worker, there); put(tiny, there + Vector2(0.9, 0.0)); put(soldier, there + Vector2(-1.1, 0.0)); view._camera.jump(); await frames(20); await shot("three")
	ok(view._caste_button.visible and view._caste_button.shows_soldier(), "beside a soldier and a gardener the button shows the soldier first"); await tap(view._caste_button); ok(you() == soldier, "a tap goes on as that one", Ant.Caste.keys()[you().caste])
	ok(view._caste_button.visible and view._caste_button._next == Ant.Caste.GARDENER, "then it shows the gardener", view._caste_button._next); await shot("soldier"); await tap(view._caste_button); ok(you() == tiny, "and goes on as her", Ant.Caste.keys()[you().caste]); await frames(40); await shot("gardener")
	ok(tiny.build < 0.7 * worker.build, "she is much smaller", [tiny.build, worker.build])
	print("--- what a gardener does"); var tuft := plot.tufts[plot.tufts.size() / 2]; tuft.mould = 0.6; put(tiny, tuft.place); await frames(6); var changes := nest.terrain.changes(); await rub(Vector2.DOWN, 5); ok(tuft.is_healthy() and nest.terrain.changes() == changes, "she pulls mould out", tuft.mould)
	nest.waste.clear(); await frames(4); ok(says() == "TAKE_FUNGUS", "and takes a piece of the fungus", says()); await tap(view._deed_button); ok(tiny.carried == Ant.Carried.FUNGUS, "into her jaws", tiny.carried)
	var larva := world.colony.larvae[0]; larva.growth = 120.0; larva.fed_for = 5.0; larva.grows_for = 0.0; larva.place = nest.floor_below(nest.nursery - Vector2(0.0, 0.3)); put(tiny, larva.place); tiny.carried = Ant.Carried.FUNGUS; await frames(6); ok(says() in ["FEED_LARVAE", "RAISE_QUEEN"], "for a larva", says()); await tap(view._deed_button); ok(tiny.carried == Ant.Carried.NOTHING and larva.grows_for > 10.0, "which has eaten", larva.grows_for)
	world.go_out(tiny); view._show_scene(1); await frames(30); await shot("outside"); ok(says() in ["nothing", "DRINK"], "outside there is nothing for her to carry", says()); world.come_in(tiny); view._show_scene(0); await frames(6)
	print("--- a leaf"); put(tiny, there + Vector2(0.9, 0.0)); put(worker, there + Vector2(0.4, 0.0)); tiny.carried = Ant.Carried.NOTHING; await frames(10); ok(view._caste_button.visible and view._caste_button._next == Ant.Caste.WINGED, "after the gardener the button leads to the queen", view._caste_button._next); await tap(view._caste_button); ok(you() == nest.queen.walker, "from wherever one is in the nest", Ant.Caste.keys()[you().caste]); await frames(40); await shot("queen"); ok(view._caste_button._next == Ant.Caste.WORKER, "and from her to a worker", view._caste_button._next); await tap(view._caste_button); ok(you() == worker, "the one that is nearest to the gardener", Ant.Caste.keys()[you().caste])
	var piece := Cutting.Snippet.new(); piece.is_half_moon = true; piece.species = Plant.Species.HAZEL; piece.part = Limbs.Part.LEAF; piece.year = 1.2; piece.length = 1.1; piece.moon = Vector3(0.5, 1.0, 0.4); worker.carried = Ant.Carried.SNIPPET; worker.snippet = piece; await frames(8); ok(says() == "LAY_LEAF", "and that one lays a leaf on it", says()); await shot("leaf"); await tap(view._deed_button); ok(plot.leaves.size() == 1, "there it is", plot.leaves.size())
	ok(is_equal_approx(view._colony_numbers.size.x, wide), "nothing at the top has moved"); print("%d checks, %d failed" % [checks, failed]); view._clear(); await frames(2); quit(1 if failed > 0 else 0)
