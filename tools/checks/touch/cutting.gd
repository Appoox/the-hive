# Cutting plants by touch: an arc of the thumb takes a half-moon out of a leaf, short strokes gnaw through a stem until the plant falls over, a thumb that stays out there goes round the stem instead, the phone buzzes with it, and hands show how. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture. That takes a third of the time.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at / k(); Input.parse_input_event(e)
func slide(at: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = at / k(); Input.parse_input_event(e)
func press_button() -> void: var at: Vector2 = view._deed_button.get_global_rect().get_center(); finger(1, true, at); await frames(5); finger(1, false, at); await frames(6)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
func shows() -> String: return "none" if view._hands.shown() == "" else view._hands.shown()
# The thumb draws an arc so many degrees round, as large as this, in design pixels, in so many frames.
func arc(degrees: float, radius := 95.0, n := 24) -> void:
	var middle := Vector2(520.0, 700.0); finger(0, true, middle + Vector2(0.0, -radius)); await frames(2)
	for i in range(1, n + 1): slide(middle + Vector2.from_angle(-PI / 2.0 + deg_to_rad(degrees) * i / n) * radius); await frames(1)
	await frames(2); finger(0, false, middle); await frames(2)
# One short stroke this way, and back again if the thumb stays down.
func stroke(way: Vector2, long := 70.0) -> void:
	var from := Vector2(520.0, 700.0); finger(0, true, from); await frames(1)
	for i in range(1, 5): slide(from + way * long * i / 4.0); await frames(1)
	finger(0, false, from + way * long); await frames(6)
func rub(way: Vector2, times: int, long := 70.0) -> void:
	var from := Vector2(520.0, 700.0); finger(0, true, from); await frames(1)
	for t in range(times):
		for i in range(1, 5): slide(from + way * long * i / 4.0); await frames(1)
		for i in range(1, 5): slide(from + way * long * (1.0 - i / 4.0)); await frames(1)
	finger(0, false, from); await frames(4)
func hold(way: Vector2, n: int) -> void:
	var from := Vector2(520.0, 700.0); finger(0, true, from); await frames(1)
	for i in range(1, 7): slide(from + way * 100.0 * i / 6.0); await frames(1)
	await frames(n); finger(0, false, from); await frames(3)
func put(plant: Plant, limb: int, at: float, side := 1) -> void:
	var ant: Ant = view._driver.possessed_ant(); ant.plant_id = plant.id; ant.limb = limb; ant.limb_at = at; ant.limb_side = side; ant.limb_way = 1; ant.fall_speed = 0.0; ant.position = plant.place; await frames(8)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10); RenderingServer.render_loop_enabled = false
	# The hands only come in a game that began with the start picture.
	if FileAccess.file_exists(Hands.MEMORY_PATH): DirAccess.remove_absolute(Hands.MEMORY_PATH)
	var hands := Hands.new(); hands.driver = view._driver; hands.tile_render_size = view._tile_size; hands.deed_button = view._deed_button; hands.alarm_button = view._alarm_button; hands.caste_button = view._caste_button; hands.moon_button = view._moon_button; hands.wings_button = view._wings_button; view._hands = hands; view._thumb_buttons.get_parent().add_child(hands)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.climbing().fetchers = 0.0; world.cutting().helpers = 0.0; world.nectar().is_on = false; world.aphids().is_on = false; var s := world.surface; var p := s.plants; s.obstacles.clear(); s._note_all_tiles(); p.all.clear(); p.changes += 1; s.insects.clear()
	for source in s.sources: source.crumbs = 0
	var ant: Ant = view._driver.possessed_ant(); var home: Vector2 = s.entrances[0].place; world.daytime.days = 1; world.daytime.hour = 0.3; await frames(5)
	var plant := p.add(Plant.Species.SUNFLOWER, home + Vector2(9.0, 5.0)); plant.grown = 1.0; plant.leaves = 1.0
	ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); var limbs := world.climbing().limbs_of(plant, world); var leaf: Limbs.Limb = null
	for one in limbs.of_part(Limbs.Part.LEAF): if one.way_at(0.6).x > 0.75 and one.points[-1].z > 1.0 and (leaf == null or one.points[-1].z < leaf.points[-1].z): leaf = one
	await put(plant, leaf.id, 0.5); view._camera.jump(); await frames(50); ok(view._tipping is Leaning, "the view leans over"); var before: int = view._buzz.count
	print("--- a leaf"); await frames(40); ok(shows() == "SLICE" or view._hands.is_done(Hands.Lesson.SLICE), "a hand shows an arc", shows()); await frames(70); await shot("hand_arc")
	var zoom: float = view._camera.zoom.x; await arc(180.0, 95.0, 10); var turned := ant.sliced; ok(ant.is_slicing and turned > 0.0, "an arc of the thumb cuts", [ant.is_slicing, turned]); await frames(40); await shot("slit"); ok(ant.is_slicing, "for more than a second, however fast the thumb was", ant.sliced)
	ok(view._camera.zoom.x > zoom * 2.0 and view._tipping.angle() > deg_to_rad(40.0), "the view comes closer and looks down on the leaf", [view._camera.zoom.x / zoom, rad_to_deg(view._tipping.angle())]); await frames(50)
	ok(ant.carried == Ant.Carried.SNIPPET and ant.snippet.is_half_moon, "and a half-moon comes off, into its jaws", ant.carried); ok(plant.bites.has(leaf.id) and absf(ant.limb_at - 0.5) < 0.12, "without the ant having walked far", ant.limb_at)
	ok(view._buzz.count >= before + 6, "the phone buzzes on the way", view._buzz.count - before); ok(view._hands.is_done(Hands.Lesson.SLICE), "the hand has done its work"); await shot("sail")
	ok(says() == "PUT_DOWN_SNIPPET", "the button lets go of it", says()); await press_button(); await frames(6); await shot("flutters"); ok(view._snippet_renderer._falling.size() == 1, "it flutters down"); await frames(150); ok(absf(view._camera.zoom.x - zoom) < 0.01 and view._tipping.share == 0.0, "the view goes back", view._camera.zoom.x / zoom)
	ok(view._snippet_renderer._falling.is_empty() and s.snippets.size() == 1, "and lies there", s.snippets.size())
	await put(plant, leaf.id, 0.5); await hold(Vector2.RIGHT, 6); ok(ant.limb_at > 0.6 and not ant.is_slicing, "a straight drag still walks", ant.limb_at); var bites: int = plant.bites[leaf.id].size()
	await put(plant, leaf.id, 0.5); await arc(60.0); await frames(80); ok(plant.bites[leaf.id].size() == bites and not ant.is_slicing, "half an arc cuts nothing off"); await arc(-200.0); await frames(100); ok(plant.bites[leaf.id].size() == bites + 1, "the other way round it goes as well", plant.bites[leaf.id].size())
	print("--- a stem"); ant.carried = Ant.Carried.NOTHING; ant.snippet = null; plant.full = 12; plant.seeds = 12; plant.has_carried = true; await put(plant, 0, 0.12, 1); await frames(120); ok(shows() == "GNAW", "a hand shows a stroke", shows()); await shot("hand_stroke")
	await stroke(Vector2.LEFT); ok(plant.notches.has(0) and ant.limb == 0 and ant.limb_side == 1, "a stroke against the stem bites into it", plant.notches); await frames(200); ok(not plant.notches.has(0), "one by itself closes again")
	await hold(Vector2.LEFT, 40); ok(ant.limb_side == -1 or ant.limb != 0, "a thumb that stays out there goes round it", [ant.limb, ant.limb_side]); await put(plant, 0, 0.12, 1)
	before = view._buzz.count; var strokes := 0
	while not plant.notches.has(0) or plant.notches[0].y < 0.75: await stroke(Vector2.LEFT); strokes += 1; if strokes > 60: break
	ok(plant.tipped.has(0) and plant.tipped[0].w > 0.1, "the deeper the notch the more it leans over", plant.tipped); await shot("leans"); ok(absf(ant.limb_at - 0.12) < 0.02, "and the ant has stayed where it is", ant.limb_at); var rubbed := 0
	while not world.cutting().is_falling(plant, 0) and not plant.cut.has(0) and rubbed < 20: await rub(Vector2.LEFT, 1); rubbed += 1
	ok(strokes + rubbed <= 34, "rubbing to and fro does it too: the stem gives way", [strokes, rubbed]); await frames(16); await shot("falls"); await frames(90); ok(plant.cut.has(0) and s.obstacles.size() == 1 and s.snippets.size() > 6, "it lies there with its leaves", [s.obstacles.size(), s.snippets.size()])
	ok(s.loose_crumbs.size() == 12, "and its seeds", s.loose_crumbs.size()); ok(ant.plant_id == plant.id, "the ant is still on the stub", ant.plant_id); ok(view._buzz.last == Buzz.HITS_GROUND and view._buzz.count >= before + 25, "one feels each stroke, and the fall most of all", [view._buzz.last, view._buzz.count - before]); await shot("lies")
	ok(view._plant_renderer._leaning.is_empty(), "nothing is left of how it leaned"); ok(s.drops.any(func(drop): return drop.is_sap), "sweet sap runs out")
	print("--- on the worm"); world.raids().send(world, world._rng); var worm := world.raids().worm; var other := p.add(Plant.Species.SUNFLOWER, plant.place + Vector2(0.0, -6.0)); other.grown = 1.0; other.leaves = 1.0; worm.state = Worm.State.SEARCHING; worm.path = PackedVector2Array([other.place + Vector2(2.0, 2.0), other.place + Vector2(2.0, -2.0)]); worm.path_scenes = PackedByteArray([1, 1]); worm.head.position = worm.path[1]; var health := worm.health
	other.notches[0] = Vector4(0.15, 0.99, 1.0, 0.0); other.tipped[0] = Vector4(0.15, 1.0, 0.0, 1.45); await put(other, 0, 0.07, 1); await stroke(Vector2.LEFT); await frames(50); ok(worm.pinned_for > 3.0 and worm.health < health - 10.0, "a plant that falls on the worm hurts it and holds it down", [worm.pinned_for, health - worm.health]); ok(view._stem_over_worm._mesh.get_surface_count() == 1, "its stem is drawn over the worm"); await frames(20); await shot("worm")
	world.raids()._forget(world); world.raids().worm = null; world.raids().next_in = 1e9; await frames(10); ok(view._stem_over_worm._mesh.get_surface_count() == 0, "and no longer when that is gone"); await put(plant, 0, 0.5, 1)
	print("--- on the ground"); await hold(Vector2.DOWN, 50); await frames(60); ok(ant.plant_id == -1 and view._tipping == null, "down again one looks from above", ant.plant_id); var lies: Vector2 = s.snippets.filter(func(one): return one.reach() < 1.3)[0].place; ant.position = lies
	for things: Array in [s.drops, s.sources, s.insects]: for thing: Variant in things.duplicate(): if thing.position.distance_to(lies) < 3.0: things.erase(thing)  # Nothing else is within reach.
	await frames(20)
	ok(says() == "TAKE_SNIPPET", "a piece can be taken up", says()); await shot("above"); await press_button(); ok(ant.carried == Ant.Carried.SNIPPET, "and is", ant.carried); await frames(20); await shot("carries"); await press_button(); ok(ant.carried == Ant.Carried.NOTHING, "and put down again")
	view._buzz.strength = 0.0; before = view._buzz.count; world.report(SimEvent.Type.STEM_LIES, 1, ant.position, 0); await frames(5); ok(view._buzz.count == before, "with the slider at 0 it does not buzz")
	DirAccess.remove_absolute(Hands.MEMORY_PATH); print("%d checks, %d failed" % [checks, failed]); quit(1 if failed > 0 else 0)
