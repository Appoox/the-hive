# Aphids, by touch: your ant climbs up to a herd, drinks from them, takes one along to another plant and sets it down there, chases a ladybird off by just being there, and throws its larva off with the button. Then their eggs, in autumn and in the nest, and workers who look after them by themselves. That is only seen, not judged. The rules have tests of their own (sim_tests/test_aphids.gd).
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
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at; Input.parse_input_event(e)
func on_button() -> Vector2: return view._deed_button.get_global_rect().get_center() / k()
func press_button(n := 5) -> void: finger(1, true, on_button()); await frames(n); finger(1, false, on_button()); await frames(8)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
# The thumb pulls `way` until this is so, or for so many frames at the most. Returns for how many.
func pull(way: Vector2, n: int, until := func() -> bool: return false) -> int:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); finger(0, true, from); await frames(2); var took := n
	for i in range(n):
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 12.0, 90.0); drag.relative = way * 12.0; Input.parse_input_event(drag); await frames(1)
		if until.call(): took = i; break
	finger(0, false, from + way * 90.0); await frames(3); return took
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10); RenderingServer.render_loop_enabled = false
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.thieves().next_in = 1e9; world.climbing().fetchers = 0.0; world.climbing().is_on = true; var s := world.surface; var p := s.plants; var aphids := world.aphids()
	aphids.wild = 0.0; aphids.hunters_every = 0.0; aphids.guards = 0.0; aphids.eaten = 0.0; world.nectar().is_on = false; s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear()
	for source in s.sources: source.crumbs = 0
	p.all.clear(); p.changes += 1; s.drops.clear(); s.insects.clear(); s.herds.clear()
	var ant: Ant = view._driver.possessed_ant(); var home: Vector2 = s.entrances[0].place; world.daytime.days = 1; world.daytime.hour = 0.2; await frames(5)
	var plant := p.add(Plant.Species.SUNFLOWER, home + Vector2(9.0, 5.0)); plant.grown = 1.0; plant.leaves = 1.0; var hazel := p.add(Plant.Species.HAZEL, home + Vector2(-9.0, 5.0)); hazel.grown = 1.0; hazel.leaves = 1.0
	aphids._join(plant, 9.0, true, world); var herd := Aphids.herd_on(plant.id, s); herd.ready = 5.0
	ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); ant.position = plant.place + Vector2(0.0, 1.5); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; ant.crop = 0.0; view._camera.jump(); await frames(30)
	ok(view._plant_renderer._drawn[plant.id].herd != null, "the plant has its aphids"); ok(says() == "nothing", "from the ground one gets at none of them", says())
	print("--- drinking"); await pull(Vector2.UP, 200, func() -> bool: return aphids.near(ant, world) != null); await frames(40); await shot("herd")
	ok(says() == "DRINK", "up beside them the button offers a drink", [says(), ant.limb_at, herd.at]); ok(view._tipping is Leaning and view._tipping.nearness_to_leaf() > 0.4, "and the view has come closer", view._tipping.nearness_to_leaf() if view._tipping is Leaning else null)
	var had: float = ant.crop; await press_button(); await shot("tap"); ok(ant.crop > had and ant.has_drunk, "a tap on the button, and it has a drop", ant.crop - had); ok(view._plant_renderer._drawn[plant.id].herd._lifts.size() == 1, "one of them has lifted its hind part")
	for i in range(3): await press_button()
	ok(absf(ant.crop - world.foods().full_crop(world.colony)) < 0.6, "after four its crop is full", ant.crop); ok(says() == "TAKE_APHID", "and now the button takes one of them", says())
	print("--- to another plant"); var many := herd.count; await press_button(); await frames(4); await shot("taken"); ok(ant.carried == Ant.Carried.APHID and herd.count < many, "it has one in its jaws", herd.count - many); ok(says() == "PUT_DOWN_APHID", "which it could set down again", says())
	await pull(Vector2.DOWN, 300, func() -> bool: return ant.plant_id < 0); ok(ant.plant_id < 0 and ant.carried == Ant.Carried.APHID, "down on the ground it still has it"); await frames(60); await shot("carried")
	ant.position = hazel.place + Vector2(0.0, 1.5); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; view._camera.jump(); await frames(4); await pull(Vector2.UP, 200, func() -> bool: return ant.plant_id == hazel.id and ant.limb_at > 0.35); await frames(20)
	ok(ant.plant_id == hazel.id, "up on the other plant", ant.limb_at); await press_button(); await frames(10); await shot("settled"); var its := Aphids.herd_on(hazel.id, s); ok(its != null and ant.carried == Ant.Carried.NOTHING, "it sets it down there")
	ok(its != null and its.limb == ant.limb and its.is_dark, "right where it is, and it is as black as before", [its.limb, ant.limb] if its != null else null); await frames(6); ok(view._plant_renderer._drawn[hazel.id].herd != null, "where one sees it")
	print("--- a ladybird"); await pull(Vector2.DOWN, 300, func() -> bool: return ant.plant_id < 0); ant.position = plant.place + Vector2(0.0, 1.5); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; view._camera.jump(); await frames(4); herd.count = 9.0; herd.ready = 0.0
	var bird := aphids.send_hunter(herd, plant, false, world); await frames(20); ok(bird.lands_in > 0.0 and bird.place.x > 0.5, "it comes flying", bird.place); await frames(100); ok(bird.lands_in <= 0.0 and not bird.is_off, "and lands beside them"); await shot("ladybird")
	await pull(Vector2.UP, 260, func() -> bool: return bird.is_off); ok(bird.is_off, "your ant only has to get there", [ant.perch, bird.place]); await frames(8); await shot("flees"); ok(ant.wipes_left > 0.0, "and then it wipes its mouth", ant.wipes_left); await frames(130); ok(s.hunters.is_empty(), "it is gone")
	print("--- its larva"); await pull(Vector2.DOWN, 60, func() -> bool: return ant.limb_at < 0.3); var larva := aphids.send_hunter(herd, plant, true, world); await frames(30); ok(larva.climbed > 0.0 and larva.place.z < 1.0, "a larva climbs up the stem", larva.place)
	for i in range(900):
		if larva.place.distance_to(ant.perch) < 0.5: break
		await frames(1)
	ok(not larva.is_off, "it does not mind your ant", larva.place); await frames(3); ok(says() == "THROW_OFF", "but the button throws it off", says()); await shot("larva"); await press_button(); ok(larva.is_off, "and there it goes"); await shot("thrown"); await frames(100); ok(larva.place.z == 0.0, "down to the ground", larva.place)
	print("--- eggs"); world.daytime.days = 2; world.daytime.hour = 0.45; await frames(80); ok(herd.eggs > 5, "in autumn they lay eggs", herd.eggs); await pull(Vector2.UP, 200, func() -> bool: return aphids.near(ant, world) != null); herd.ready = 0.0; ant.crop = 30.0; await frames(6); await shot("eggs")
	ok(says() == "TAKE_APHID_EGGS", "the button takes some", says()); await press_button(); ok(ant.carried == Ant.Carried.APHID_EGGS and ant.load_eggs == 4, "four at a time", ant.load_eggs); await pull(Vector2.DOWN, 300, func() -> bool: return ant.plant_id < 0)
	world.come_in(ant); ant.is_steered = true; view._show_scene(0); var nest := world.nest; world.movement().place(ant, nest.terrain, nest.floor_below(nest.nursery) + Vector2(1.5, 0.0)); view._camera.jump(); await frames(20); ok(says() == "PUT_DOWN_APHID_EGGS", "beside the larvae it can lay them down", says())
	await press_button(); await frames(6); ok(nest.egg_heaps.size() == 1 and nest.egg_heaps[0].eggs == 4, "and there they lie", nest.egg_heaps.size()); await shot("heap")
	print("--- workers"); world.daytime.days = 1; world.daytime.hour = 0.2; nest.egg_heaps.clear(); aphids.guards = 2.0; herd.count = 12.0; herd.eggs = 0; herd.has_laid = false; herd.ready = 12.0; var workers := nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one != ant).slice(0, 3)
	for one: Ant in workers: one.entrance_id = 0; world.go_out(one); one.position = plant.place + Vector2(1.2, 0.4 * workers.find(one)); one.state = Ant.State.FORAGING; one.search_left = 1e6; one.crop = 0.0; one.reserve = one.full_reserve
	await frames(1500); var up := workers.filter(func(one: Ant) -> bool: return one.plant_id == plant.id).size(); ok(up == 2, "two of them stay up there by themselves", up)
	world.go_out(ant); view._show_scene(1); ant.carried = Ant.Carried.NOTHING; ant.position = plant.place + Vector2(0.0, 1.5); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; view._camera.jump(); await frames(4); await pull(Vector2.UP, 140, func() -> bool: return ant.perch.z > 1.0); await frames(40); await shot("guards")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
