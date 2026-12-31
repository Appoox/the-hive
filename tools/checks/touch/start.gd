# The start picture, and that a colony is kept, tried as a thumb would. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func touch(pressed: bool, pos: Vector2) -> void:
	var k := root.get_visible_rect().size.y / float(root.size.y)
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos / k; Input.parse_input_event(e)
func hold(pos: Vector2, n: int) -> void: touch(true, pos); await frames(n); touch(false, pos); await frames(4)
func shot(name: String) -> void: if out != "": await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
# Starts the app, as if it had been closed before.
func launch() -> void:
	if view != null: root.remove_child(view); view.queue_free(); await frames(2)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(40)
func at(kind: StartSign.Kind) -> Vector2: return view._start_picture.sign_of(kind).get_global_rect().get_center()
# From the first picture over the ants to the one with the nests.
func to_nests(ants := Choice.Ants.BOTH) -> void: await hold(at(StartSign.Kind.NEW), 5); await frames(3); await hold(view._start_picture.ants_sign(ants).get_global_rect().get_center(), 5); await frames(3)
# In the middle of a chamber, just above its floor. Every game has a nest of its own.
func floor_of(i: int) -> Vector2: var chamber: Digging.Chamber = view._driver.world.nest.layout.chambers[i]; return Vector2((view._driver.world.nest.layout.shaft_x(chamber.floor_y) + chamber.far_end) / 2.0, chamber.floor_y - 0.3)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; ColonyFile.erase(); DirAccess.remove_absolute("user://tools_shown")
	if FileAccess.file_exists("user://tuning_overlay.json"): DirAccess.remove_absolute("user://tuning_overlay.json")
	print("--- the first time")
	await launch(); await shot("start_first")
	var world: World = view._driver.world; var t := world.tick_count
	ok(view._start_picture != null, "the start picture is there")
	await frames(60); ok(world.tick_count == t, "and the world behind it stands still", world.tick_count)
	ok(not view._hud.visible and not view._tuning_overlay.visible and not view._colony_overlay.visible, "without buttons and numbers")
	await hold(at(StartSign.Kind.GO_ON), 5); ok(view._start_picture != null, "there is nothing to go on with")
	await hold(Vector2(300, 900), 5); ok(view._driver.input.move == Vector2.ZERO and view._start_picture != null, "a touch beside the signs does nothing")
	var shown: PackedByteArray = world.nest.terrain.materials_snapshot()
	var p: StartPicture = view._start_picture; ok(quit_on_go_back, "from the first picture the phone's own way back ends the game"); await hold(at(StartSign.Kind.NEW), 5); await frames(40); ok(p.page() == StartPicture.Page.ANTS and p.ants_sign(Choice.Ants.LEAF_CUTTERS) != null, "a tap on the new colony shows three kinds of ants"); await shot("start_ants")
	var area := TouchControl.safe_area(root); ok(p._signs.all(func(one): return area.encloses(one.get_global_rect())), "all of them on the screen"); ok(not quit_on_go_back, "from here the way back does not end the game"); root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await frames(4); ok(p.page() == StartPicture.Page.FIRST and quit_on_go_back, "but leads to the first picture")
	await to_nests(Choice.Ants.LEAF_CUTTERS); ok(p.page() == StartPicture.Page.NESTS and p.sign_of(StartSign.Kind.ALONE) != null, "after the ants come the ways to begin"); await frames(30); await shot("start_nests"); ok(p._signs.all(func(one): return area.encloses(one.get_global_rect().grow_individual(0.0, 0.0, 0.0, 60.0))), "with room for their words"); await hold(at(StartSign.Kind.GO_BACK), 5); await frames(3); ok(p.page() == StartPicture.Page.ANTS, "the arrow goes one step back"); await hold(p.ants_sign(Choice.Ants.BOTH).get_global_rect().get_center(), 5); await frames(3)
	await hold(at(StartSign.Kind.LARGE_NEST), 5); await frames(10); world = view._driver.world
	ok(view._start_picture == null and world.living_ants().size() == 10 and world.nest.layout.chambers.size() == 4, "a tap on the large nest begins a colony with 10 ants and 3 chambers, and one for the garden", world.living_ants().size())
	ok(world.chronicle.first_ground == shown, "in the nest that was behind the signs"); ok(world.garden().is_on and world.nest.plots.size() == 1 and not world.nest.lives_on_fungus and world.choice.ants == Choice.Ants.BOTH, "with a garden, and with the ants that were chosen last", world.choice.ants)
	ok(FileAccess.file_exists(ColonyFile.PATH), "which is kept at once")
	ok(view._hud.visible and view._driver.speed == 1 and view._thumb_input.is_steering, "and the game is on")
	print("--- the tools")
	var numbers := func() -> Vector2: return view._colony_numbers.global_position + view._colony_numbers.size / 2.0
	var tools := func() -> bool: return view._tuning_overlay.visible and view._colony_overlay.visible
	ok(not tools.call(), "nobody sees the tools at first")
	await hold(numbers.call(), 60); await frames(10); ok(not tools.call(), "a finger on the numbers for a second changes nothing")
	await hold(numbers.call(), 170); ok(not tools.call(), "nor for not quite three")
	await hold(numbers.call(), 200); ok(tools.call(), "after three seconds they are there")
	view._watch(true); await hold(numbers.call(), 200); ok(not tools.call() and not view._is_watching, "another three, and they are gone, and the view is back at the ant")
	await hold(numbers.call(), 200); ok(tools.call(), "and again they are there")
	print("--- leaving, and coming back")
	await frames(180); view._driver.speed = 0; await frames(3)
	var ant := world.find_ant(world.possessed_id); world._movement.place(ant, world.nest.terrain, floor_of(0)); world.colony.food = 123.0; var stood := ant.position
	var seed_before := world.world_seed; t = world.tick_count
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED); await frames(2)
	await launch(); await shot("start_again"); world = view._driver.world; shown = world.nest.terrain.materials_snapshot()
	ok(world.tick_count == t and world.world_seed == seed_before and world.colony.food == 123.0, "the start picture shows the same colony, just as it was", [world.tick_count, t, world.colony.food])
	await hold(at(StartSign.Kind.GO_ON), 5); await frames(30); world = view._driver.world; ant = world.find_ant(world.possessed_id)
	ok(view._start_picture == null and world.tick_count > t and ant.position.distance_to(stood) < 0.3, "go on: it goes on from there", world.tick_count)
	ok(tools.call(), "this device remembers that the tools are to be seen")
	view._driver.speed = 60; await frames(120); view._driver.speed = 1; ok(world.living_ants().size() >= 3, "and lives", world.living_ants().size())
	print("--- another colony")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await launch(); world = view._driver.world
	await to_nests(); await hold(at(StartSign.Kind.SMALL_NEST), 6); ok(view._start_picture != null and view._driver.world == world and view._start_picture.sign_of(StartSign.Kind.SMALL_NEST)._share > 0.05, "a tap is not enough to give up a colony that lives")
	await frames(40); touch(true, at(StartSign.Kind.SMALL_NEST)); await frames(40); await shot("start_held"); await frames(50); touch(false, Vector2(1200, 500)); await frames(10); world = view._driver.world
	ok(view._start_picture == null and world.living_ants().size() == 6 and world.colony.larvae.size() == 2 and world.nest.layout.chambers.size() == 2, "held, the sign for a small nest begins one with 6 ants, 2 larvae and 1 chamber, and one for the garden", [world.living_ants().size(), world.colony.larvae.size()])
	ok(world.nest.terrain.materials_snapshot() != shown and world.world_seed != seed_before, "in a nest of its own")
	ok(world.living_ants().filter(func(a): return a.caste == Ant.Caste.SOLDIER).size() == 2, "two of them soldiers")
	view._fade.color.a = 0.0; await frames(3); await shot("start_small_nest")
	print("--- when there is nothing left")
	for a in world.living_ants(): world._die(a)
	view._driver.speed = 1; await frames(20)
	ok(world.colony.is_dead and view._end_picture != null, "the life of a dead colony is shown (see end.gd)")
	await frames(60); await hold(Vector2(600, 300), 5); await frames(200); await hold(view._end_picture._again.position + Vector2(120, 120), 5); await frames(10)
	ok(view._start_picture != null and not view._start_picture.has_colony, "that leads to the start picture, with nothing to go on with")
	view._start_picture.queue_free()
	var file := FileAccess.open(ColonyFile.PATH, FileAccess.WRITE); file.store_string("this is no colony"); file.close()
	await launch(); ok(view._start_picture != null and not view._start_picture.has_colony, "a broken file counts as none")
	ColonyFile.erase(); print("%d checks, %d failed" % [checks, failed]); quit(failed)
