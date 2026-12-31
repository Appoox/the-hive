# The garden by touch: a piece of fungus out of it and back by the button, a leaf laid on it, rubbing that chews it, strokes that pull out mould and do not dig, three pieces that begin another garden, the numbers at the top, the hands and the buzz.
# args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var nest: NestSim; var ant: Ant; var garden: Garden
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture. That needs --fixed-fps.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at / k(); Input.parse_input_event(e)
func slide(at: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = at / k(); Input.parse_input_event(e)
func press_button() -> void: var at: Vector2 = view._deed_button.get_global_rect().get_center(); finger(1, true, at); await frames(5); finger(1, false, at); await frames(6)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func shows() -> String: return "none" if view._hands.shown() == "" else view._hands.shown()
func rub(way: Vector2, times: int, long := 80.0) -> void:
	var from := Vector2(520.0, 640.0); finger(0, true, from); await frames(1)
	for t in range(times):
		for i in range(1, 4): slide(from + way * long * i / 3.0); await frames(1)
		for i in range(1, 4): slide(from + way * long * (1.0 - i / 3.0)); await frames(1)
	finger(0, false, from); await frames(4)
func put(at: Vector2) -> void: world.movement().place(ant, nest.terrain, at - Vector2(0.0, 0.15)); view._camera.jump(); await frames(8)
# Everybody else sleeps, so that nobody is quicker than the thumb.
func still() -> void:
	for one in nest.ants: if one != ant: one.state = Ant.State.IDLE; one.busy_left = 1e9; one.plot = null
func moon(size: float) -> Cutting.Snippet: var piece := Cutting.Snippet.new(); piece.is_half_moon = true; piece.species = Plant.Species.HAZEL; piece.part = Limbs.Part.LEAF; piece.year = 1.2; piece.length = 1.1; piece.moon = Vector3(0.5, 1.0, size); return piece
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10); RenderingServer.render_loop_enabled = false
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = 4; tuning["garden"]["mould_every"] = 1e9; tuning["worm"]["first_arrival"] = 1e9
	view._clear(); view._start(tuning, NestPlan.draw_up(4, false, tuning["nest_plan"], true), null, Choice.without([Choice.Of.RIVALS])); await frames(5)
	if FileAccess.file_exists(Hands.MEMORY_PATH): DirAccess.remove_absolute(Hands.MEMORY_PATH)
	var hands := Hands.new(); hands.driver = view._driver; hands.tile_render_size = view._tile_size; hands.deed_button = view._deed_button; hands.alarm_button = view._alarm_button; hands.caste_button = view._caste_button; hands.moon_button = view._moon_button; hands.wings_button = view._wings_button; view._hands = hands; view._thumb_buttons.get_parent().add_child(hands)
	hands._learn(Hands.Lesson.WALK)  # Otherwise that comes first.
	world = view._driver.world; nest = world.nest; garden = world.garden(); ant = view._driver.possessed_ant(); still(); var plot := nest.plots[0]
	print("--- a piece of it"); await put(plot.tufts[2].place); await frames(20); ok(says() == "TAKE_FUNGUS", "in the garden the button takes a piece", says()); await frames(70); ok(shows() == "TAKE_FUNGUS", "and a hand shows that", shows()); await shot("take")
	ok(view._colony_numbers._said[20] == garden.to_spare and garden.to_spare > 0, "how many there are to be had is at the top", view._colony_numbers._said[20]); var had := plot.total(); await press_button(); ok(ant.carried == Ant.Carried.FUNGUS and absf(plot.total() - had + 1.0) < 0.01, "it is in its jaws, and gone from there", [ant.carried, plot.total() - had]); ok(says() == "PUT_DOWN_FUNGUS", "now it puts it back", says()); await shot("holds")
	await press_button(); ok(ant.carried == Ant.Carried.NOTHING and absf(plot.total() - had) < 0.02, "and there it is again", plot.total() - had)
	print("--- a leaf"); ant.carried = Ant.Carried.SNIPPET; ant.snippet = moon(0.4); await frames(8); ok(says() == "LAY_LEAF", "with a leaf the button lays that on it", says()); await shot("lay_leaf"); await press_button(); ok(plot.leaves.size() == 1 and ant.carried == Ant.Carried.NOTHING, "it lies there", plot.leaves.size()); var leaf := plot.leaves[0]
	await put(leaf.place); await frames(100); ok(shows() == "CHEW", "a hand shows rubbing", shows()); await shot("hand_chew"); var x := ant.position.x; var buzzed: int = view._buzz.count
	finger(0, true, Vector2(500, 640)); await frames(1)
	for i in range(1, 9): slide(Vector2(500 + i * 25, 640)); await frames(1)
	await frames(12); finger(0, false, Vector2(700, 640)); await frames(4); ok(leaf.chewed == 0.0 and absf(ant.position.x - x) > 0.5, "whoever only walks past does not chew", [leaf.chewed, ant.position.x - x])
	await put(leaf.place); x = ant.position.x; await rub(Vector2.RIGHT, 3); ok(leaf.chewed > 0.25 and leaf.chewed < 1.0, "rubbing chews it", leaf.chewed); ok(absf(ant.position.x - x) < 0.6, "and the ant stays there", ant.position.x - x); await shot("half_chewed"); await rub(Vector2.RIGHT, 6); ok(plot.leaves.is_empty() and leaf.tuft.pulp > 0.8, "until it is pulp", [plot.leaves.size(), leaf.tuft.pulp])
	ok(view._buzz.count > buzzed + 6, "one feels it", view._buzz.count - buzzed); ok(view._hands.is_done(Hands.Lesson.CHEW), "the hand has done its work")
	print("--- mould"); var tuft := plot.tufts[1]; tuft.mould = 0.6; await put(tuft.place); await frames(100); ok(shows() == "WEED", "where there is mould a hand shows strokes", shows()); await shot("mould"); var changes := nest.terrain.changes(); await rub(Vector2.DOWN, 2); ok(tuft.loosened > 0.2 or tuft.is_healthy(), "strokes loosen it", tuft.loosened)
	await rub(Vector2.DOWN, 3); ok(tuft.is_healthy(), "and pull it out", tuft.mould); ok(nest.waste.any(func(p: Waste.Piece) -> bool: return p.of == Waste.Of.MOULD), "it lies there now"); ok(nest.terrain.changes() == changes, "nobody has dug a hole", nest.terrain.changes() - changes); ok(view._hands.is_done(Hands.Lesson.WEED), "that hand has done its work, too"); await frames(20); await shot("weeded")
	ok(says() == "TAKE_WASTE", "the button takes it up, to carry it out", says())
	print("--- another garden"); nest.waste.clear(); var there := Vector2.INF
	for chamber in nest.layout.chambers:
		var place := nest.floor_below(chamber.middle()); await put(place)
		if there == Vector2.INF and garden.laid_here(ant, nest) == 0: there = place
	ok(there != Vector2.INF, "there is a chamber with room for one"); await put(there); var said: Array[String] = []
	for i in range(3):
		ant.carried = Ant.Carried.FUNGUS; await frames(6); said.append(says())
		if i == 2: await shot("third")
		await press_button()
	ok(" ".join(said) == "PUT_DOWN_FUNGUS PUT_DOWN_FUNGUS FOUND_GARDEN", "three pieces there", said); ok(nest.plots.size() == 2 and nest.plots[1].is_tended, "are a garden that the others go on with"); await frames(60); await shot("two")
	print("%d checks, %d failed" % [checks, failed]); view._clear(); await frames(2); quit(1 if failed > 0 else 0)
