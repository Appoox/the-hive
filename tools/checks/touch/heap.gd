# Crumbs that are laid on the heap, taken from it and dropped, by touch. And another larder, and an ant that dies on a wall. args: out=<dir> for pictures: strips of frames
extends SceneTree
const TOP := Vector2(34.0, 5.0)  # In the top chamber of the hand-made nest.
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func touch(pressed: bool, index := 1) -> void:
	var pos: Vector2 = view._deed_button.global_position + view._deed_button.size / 2.0
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * root.size.y / root.get_visible_rect().size.y; Input.parse_input_event(e)
# So many pictures of the middle of the screen, one every so many frames, side by side. `half` is for a screen 810 pixels high.
func strip(name: String, count: int, every: int, half: Vector2i) -> void:
	var all: Image = null; half = Vector2i(Vector2(half) * root.size.y / 810.0)
	for i in range(count):
		await frames(every)
		if out == "": continue
		var image := root.get_texture().get_image(); var middle := image.get_size() / 2
		if all == null: all = Image.create(half.x * 2 * count, half.y * 2, false, image.get_format())
		all.blit_rect(image, Rect2i(middle - half, half * 2), Vector2i(half.x * 2 * i, 0))
	if all != null: all.save_png("%s/%s.png" % [out, name])
func pieces(store: NestSim.Store) -> int: return roundi(store.food / world.colony.food_per_crumb())
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 230.0; var ant := world.find_ant(world.possessed_id); var heap: ColonyRenderer = view._colony_renderer
	for other in world.living_ants(): if other != ant: other.rest_left = 1e6; other.reserve = other.full_reserve; put(other, nest.nursery)
	put(ant, nest.granary + Vector2(1.35, 0.3)); ant.facing_sign = -1; ant.heading = PI; ant.carried = Ant.Carried.FOOD; ant.load_kind = Crumb.Kind.BERRY; view._camera.jump(); await frames(20)
	var before := heap._places[0].duplicate(); var count := heap._crumbs[0]
	ok(view._deed_button._kind == Crumb.Kind.BERRY and view._colony_numbers._said[10] == Crumb.Kind.BERRY, "the button and the numbers show a berry", view._deed_button._kind)
	touch(true); await frames(5); ok(heap._flights.size() == 1 and heap._flights[0].kind == Crumb.Kind.BERRY, "and that is what goes to the heap", heap._flights.map(func(f): return f.kind)); await strip("put_down", 7, 4, Vector2i(150, 95)); touch(false)
	ok(ant.carried == Ant.Carried.NOTHING and world.colony.crumbs_stored() == count + 1, "a tap lays the crumb down", world.colony.crumbs_stored())
	await frames(40); ok(heap._crumbs[0] == count + 1 and heap._flights.is_empty() and heap._places[0] == before, "it lies there, and no other has moved", heap._crumbs[0])
	nest.stores[0].ages[-1] = world.foods().fresh_lasts * 0.9; ok(heap._how_bad(nest.stores[0].ages[-1]) > 0.5 and heap._how_bad(10.0) == 0.0, "an old berry looks as if it had gone bad", heap._how_bad(nest.stores[0].ages[-1]))
	touch(true); await frames(5); ok(heap._flights.size() == 1 and heap._flights[0].is_out, "another tap takes one", heap._flights.size()); await strip("taken", 5, 3, Vector2i(150, 95)); touch(false); await frames(30)
	ok(ant.carried == Ant.Carried.FOOD and heap._flights.is_empty() and ant.load_kind == Crumb.Kind.BERRY, "and it has it: the berry, because that is fresh", ant.load_kind)
	put(ant, nest.granary + Vector2(3.4, -1.2)); view._camera.jump(); await frames(20); touch(true); await strip("dropped", 7, 4, Vector2i(130, 120)); touch(false); await frames(20)
	ok(nest.loose_crumbs.size() == 1 and nest.loose_kinds[0] == Crumb.Kind.BERRY and absf(nest.loose_crumbs[0].y - nest.floor_below(ant.position + ant.normal * 0.3).y) < 0.1, "from the ceiling it falls to the floor", nest.loose_crumbs)
	print("--- another larder"); while not nest.loose_crumbs.is_empty(): nest.take_loose_crumb(0)
	var first := world.foods().larder_of(nest); var old := pieces(first)
	for i in range(3):
		put(ant, nest.floor_below(TOP)); ant.carried = Ant.Carried.MEAT; if i == 0: view._camera.jump()
		await frames(20); var shown: int = view._deed_button.shown_deed()
		ok(shown == (Handling.Deed.FOUND_LARDER if i == 0 else Handling.Deed.STORE_MEAT) and view._deed_button._laid == i, ["with a piece of meat in another chamber the button offers that", "then it shows the one that lies there", "and the two"][i], [Handling.Deed.keys()[shown], view._deed_button._laid])
		if i == 2: await shot("larder_third")
		touch(true); await frames(5); touch(false); await frames(20)
	var larder := world.foods().larder_of(nest); ok(larder != first and larder == nest.chosen_larder and pieces(larder) == 3, "with the third that is the larder", pieces(larder))
	for other in world.living_ants(): if other != ant: other.rest_left = 0.5
	view._driver.speed = 4; for i in range(60 * 40): await process_frame; if pieces(larder) >= 3 + old / 2: break
	view._driver.speed = 1; ok(pieces(larder) >= 3 + old / 2, "and the others carry over what lies beside the brood", [pieces(larder), old]); await frames(30); await shot("larder_others")
	print("--- what dies on a wall"); var one: Ant = nest.ants.filter(func(other: Ant) -> bool: return other != ant)[0]; var high := 1.0
	while high < 8.0:
		put(one, Vector2(nest.entrances[0].x + 0.5, high)); if absf(one.normal.y) < 0.4 and nest.rests_at(one.position + one.normal * 0.2).y > one.position.y + 1.5: break
		high += 0.25
	var hung := one.position; put(ant, hung + Vector2(-0.6, 0.4)); view._camera.jump(); await frames(10); world._die(one); await strip("falls", 7, 5, Vector2i(150, 170)); await frames(90)
	var lies: Vector2 = nest.waste[-1].place if not nest.waste.is_empty() else nest.remains[-1].position; ok(lies.y > hung.y + 1.0 and nest.floor_beside(lies) > 0.2, "drops off, and lies on a floor in the end", lies.y - hung.y)
	print("--- a shaft straight up from the store"); var up := nest.granary.y
	while up > -0.5: nest.terrain.hollow_out(Vector2(nest.granary.x, up), 0.5); up -= 0.3
	await frames(5); ok(heap._height_above(nest.floor_below(nest.granary)) < nest.granary.y + 2.0 and heap._places[0].size() > 0, "the heap ends where the sky begins", heap._height_above(nest.floor_below(nest.granary)))
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
