# The hands that show the strokes: when each comes, and that it never comes again once it has been done. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func touch(pressed: bool, pos: Vector2, index := 0) -> void:
	var k := root.get_visible_rect().size.y / float(root.size.y)
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos / k; Input.parse_input_event(e)
func slide(pos: Vector2) -> void:
	var k := root.get_visible_rect().size.y / float(root.size.y)
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos / k; Input.parse_input_event(e)
func swipe(way: Vector2, n: int) -> void:
	var c := Vector2(700, 700); touch(true, c); await frames(1)
	for i in range(1, n + 1): slide(c + way * i / n); await frames(1)
	touch(false, c); await frames(8)
func tap(control: Control) -> void: touch(true, control.global_position + control.size / 2.0, 1); await frames(6); touch(false, control.global_position + control.size / 2.0, 1); await frames(4)
func shot(name: String) -> void: if out != "": await frames(1); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func shows() -> String: return "none" if view._hands.shown() == "" else view._hands.shown()
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func launch() -> void:
	if view != null: root.remove_child(view); view.queue_free(); await frames(2)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(20)
	view._start_picture.show_page(StartPicture.Page.NESTS); await frames(3); var at: Vector2 = view._start_picture.sign_of(StartSign.Kind.LARGE_NEST).get_global_rect().get_center(); touch(true, at); await frames(80); touch(false, at); await frames(5); world = view._driver.world
# In the middle of a chamber, just above its floor. Every game has a nest of its own.
func floor_of(i: int) -> Vector2: var chamber: Digging.Chamber = world.nest.layout.chambers[i]; return Vector2((world.nest.layout.shaft_x(chamber.floor_y) + chamber.far_end) / 2.0, chamber.floor_y - 0.3)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	for path in [ColonyFile.PATH, Hands.MEMORY_PATH, "user://tuning_overlay.json"]: if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	await launch(); world.raids().next_in = 1e9; world.colony.food = 300.0; world._foraging.scout_chance = 0.0; var ant := world.find_ant(world.possessed_id)
	ok(shows() == "none", "at first there is none")
	await frames(140); ok(shows() == "WALK", "then a hand walks", shows()); await shot("hand_walk")
	await swipe(Vector2(200, 0), 70); await frames(20); ok(view._hands.is_done(Hands.Lesson.WALK) and shows() == "none", "after walking it is gone", shows())
	view._hands._played_for = 100.0; put(ant, floor_of(0)); for i in range(400):
		await process_frame
		if shows() == "DIG": break  # If a soldier passes the hand for going on as one comes first.
	ok(shows() == "DIG", "standing in the nest after a while: how to dig", shows()); await shot("hand_dig")
	for i in range(6): await swipe(Vector2(0, 110), 4)
	await frames(60); ok(view._hands.is_done(Hands.Lesson.DIG) and shows() in ["none", "TAKE_DIRT"], "after the first bite it is gone, but for one that may show how to take up the dirt", shows())
	world.go_out(ant); ant.is_steered = true; ant.state = Ant.State.IDLE; ant.position = world.surface.sources[0].position + Vector2(0.4, 0.0); await frames(120)
	ok(shows() == "TAKE", "at a source: how to take a crumb", shows()); await shot("hand_take")
	await tap(view._deed_button); await frames(10); ok(ant.carried == Ant.Carried.FOOD and view._hands.is_done(Hands.Lesson.TAKE), "taken")
	world.come_in(ant); ant.is_steered = true; put(ant, world.nest.granary); await frames(120); ok(shows() == "GIVE", "at the store: how to put it down", shows())
	await tap(view._deed_button); await frames(10); ok(ant.carried == Ant.Carried.NOTHING and shows() == "none", "stored", shows())
	world.go_out(ant); ant.is_steered = true; ant.state = Ant.State.IDLE; world.surface.obstacles.clear(); world.surface._note_all_tiles(); world.surface.plants.all.clear(); world.surface.plants.changes += 1  # Nothing is in the way.
	var there := Vector2.ZERO; var hole: Vector2 = world.surface.entrances[0].place
	for i in range(24):  # Where neither a root nor a puddle is in the way home, and far from a second entrance. They all open on one line, and beside another hole it is home at once.
		there = hole + Vector2.from_angle(i * 0.7) * 9.0
		if world.surface.entrances.all(func(one: Entrance) -> bool: return one.place.distance_to(there) > 6.0) and Rect2(Vector2(3, 3), world.surface.size - Vector2(6, 6)).has_point(there) and range(9).all(func(k: int) -> bool: return not world.surface.has_root_at(there.lerp(hole, k / 10.0)) and world.surface.pace_at(there.lerp(hole, k / 10.0)) > 0.7): break
	ant.position = there; var bush := world.surface.plants.add(Plant.Species.HAZEL, there + Vector2(1.5, 0.0)); bush.grown = 1.0; bush.leaves = 1.0; world.surface.plants.changes += 1; await frames(120); ok(shows() == "CLIMB", "beside a plant: how to climb it", shows()); await shot("hand_climb")
	touch(true, Vector2(700, 700)); await frames(1)
	for i in range(90):
		slide(Vector2(700 + mini(i * 20, 180), 700)); await frames(1)
		if ant.plant_id >= 0: break
	touch(false, Vector2(880, 700)); await frames(8); ok(ant.plant_id >= 0 and view._hands.is_done(Hands.Lesson.CLIMB), "up it goes", ant.plant_id); world.climbing()._leave(ant); world.surface.plants.all.clear(); world.surface.plants.changes += 1; view._show_scene(1); await frames(70)
	var beetle := Insect.new(90, Insect.Kind.BEETLE, there, 8, 0.0); world.surface.insects.append(beetle); ant.position = beetle.position + Vector2(0.0, 0.9); await frames(120)
	ok(shows() == "PULL", "at an insect that one can drag: how to take hold", shows()); await tap(view._deed_button); await frames(110); ok(ant.insect_id == 90 and shows() == "PULL", "and then how to drag it home", shows()); await shot("hand_pull")
	var at := beetle.position; var homeward := at.direction_to(hole); var c := Vector2(700, 700); touch(true, c); await frames(1); var steps := 0; var until := world.tick_count + 50  # Two and a half seconds: when frames come slowly it takes a while until the thumb has gone far enough to pull.
	while world.tick_count < until: steps += 1; slide(c + homeward * minf(steps * 4.0, 160.0)); await frames(1)
	touch(false, c); await frames(8); ok(view._hands.is_done(Hands.Lesson.PULL) and shows() == "none" and (beetle.position - at).dot(homeward) > 0.2, "dragged", [shows(), beetle.position - at, "seed", world.world_seed, "rises", world.surface.rise(at, homeward), "from", at, "hole", hole]); ant.insect_id = -1; world.surface.insects.erase(beetle)
	var send := TickInput.new(); send.send_worm = true; world.tick(send); var worm := world.raids().worm; worm.head.position = world.surface.entrances[0].place + Vector2(2, 0); worm.entrance_id = 0; worm.path.clear(); worm.path_scenes.clear()
	world.come_in(ant); ant.is_steered = true; put(ant, floor_of(2)); for i in range(600): await process_frame; if shows() == "ALARM": break
	ok(shows() == "ALARM", "a worm in the nest: how to raise the alarm", shows()); await frames(50); await shot("hand_alarm")
	await tap(view._alarm_button); await frames(10); ok(view._hands.is_done(Hands.Lesson.ALARM) and shows() != "ALARM", "raised")
	var closed := world.nest.terrain.cells_closed; world.report(SimEvent.Type.TILE_COLLAPSED, 0, ant.position); await frames(4); ok(not view._hands.is_done(Hands.Lesson.CLOSE) and closed == world.nest.terrain.cells_closed, "a tunnel that others close teaches nothing")
	world.report(SimEvent.Type.TILE_COLLAPSED, 0, ant.position, ant.id); await frames(4); ok(view._hands.is_done(Hands.Lesson.CLOSE), "but one that you close does")
	world.raids().worm = null; view._driver.send_queen(); for i in range(400):
		await process_frame
		if shows() == "FLY": break
	ok(shows() == "FLY", "a young queen waits: which button that is", shows()); await frames(60); await shot("hand_fly")
	await tap(view._wings_button); await frames(6); ok(view._hands.is_done(Hands.Lesson.FLY) and world.find_ant(world.possessed_id).caste == Ant.Caste.WINGED, "pressed")
	print("--- the next time"); await launch(); world.raids().next_in = 1e9; await frames(200); ok(shows() == "none", "nobody is shown again how to walk", shows())
	print("--- new things, each once"); ant = world.find_ant(world.possessed_id); world.weather().next_in = 1e9; world.thieves().next_in = 1e9; ant.carried = Ant.Carried.FOOD
	for chamber in world.nest.layout.chambers:
		var its: Vector2 = world.nest.floor_ends(world.nest.floor_below(chamber.middle()))
		for share: float in [0.5, 0.3, 0.7]:
			if world.deed() != Handling.Deed.FOUND_STORE: put(ant, Vector2(lerpf(its.x, its.y, share), chamber.middle().y)); await frames(6)
	await frames(120); ok(world.deed() == Handling.Deed.FOUND_STORE and shows() == "FOUND_STORE", "with a crumb in an empty chamber: that it can begin a store", [shows(), world.deed(), "seed", world.world_seed, "ant at", ant.position, "scene", ant.scene_id, "dirt", ant.is_in_dirt, "stores", world.nest.stores.map(func(store): return store.place), "brood", world.nest.nursery, "chambers", world.nest.layout.chambers.map(func(one): return one.middle())]); await tap(view._deed_button); await frames(10); ok(view._hands.is_deed_done(Handling.Deed.FOUND_STORE) and shows() == "none", "done", shows())
	var larva := Colony.Larva.new(990); larva.growth = 120.0; larva.fed_for = 40.0; world.colony.larvae.append(larva); world.brood().put_to_bed(larva, world.colony, world.nest); put(ant, larva.place); ant.carried = Ant.Carried.MEAT; world.queens_wanted = 1; await frames(120)
	ok(shows() == "RAISE_QUEEN", "with meat beside a larva: that it can become a queen", [shows(), world.deed()]); await tap(view._deed_button); await frames(10); ok(larva.pieces == 1 and view._hands.is_deed_done(Handling.Deed.RAISE_QUEEN), "one piece of five"); world.colony.larvae.erase(larva)
	world.seasons().skipped += 3; world.daytime.hour = 0.3; await frames(60); for entrance in world.nest.entrances: var plug: Closing.Plug = world.wintering()._place_in(entrance, world); if plug != null: world.closing().close(plug, world)
	for i in range(1500):
		await process_frame
		# A nest with two shafts takes two of them.
		if i % 200 == 199 and view._moon_button.shown_matter() == Rest.Matter.OPEN_SHAFT: for entrance in world.nest.entrances: var plug: Closing.Plug = world.wintering()._place_in(entrance, world); if plug != null: world.closing().close(plug, world); break
		if shows() == "REST": break
	ok(shows() == "REST", "in winter, when all is well: the bright moon", [shows(), view._moon_button.shown_matter()]); await tap(view._moon_button); await frames(10); ok(view._hands.is_done(Hands.Lesson.REST) and view._is_resting, "pressed"); await tap(view._moon_button); await frames(6); world.seasons().skipped -= 3; await frames(60)
	print("%d checks, %d failed" % [checks, failed]); ColonyFile.erase(); DirAccess.remove_absolute(Hands.MEMORY_PATH); quit(failed)
