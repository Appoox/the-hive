# A game that begins with a queen alone, by touch: the sign for it, she comes flying in over land where nobody lives, a bird that catches her and the next one who is in the air at once, a game that is left in the air and goes on there, and a nest with a garden in the end.
# The flight itself and founding a second nest have a check of their own (flight.gd). args: out=<dir> for pictures
extends SceneTree
const Founder := preload("res://sim_tests/founder.gd")
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture. That needs --fixed-fps.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
func middle_of(one: Control) -> Vector2: return one.get_global_rect().get_center()
func tap(one: Control, n := 5) -> void: var at := middle_of(one); touch(true, at, 3); await frames(n); touch(false, at, 3); await frames(5)
func until(is_so: Callable, most: int) -> bool:
	for i in range(most):
		if is_so.call(): return true
		await process_frame
	return is_so.call()
func launch() -> void:
	if view != null: root.remove_child(view); view.queue_free(); await frames(2)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(40)
func queen() -> Ant: return view._driver.possessed_ant()
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false; ColonyFile.erase(); await launch(); var p: StartPicture = view._start_picture
	print("--- the sign"); await tap(p.sign_of(StartSign.Kind.NEW)); await frames(4); await tap(p.ants_sign(Choice.Ants.LEAF_CUTTERS)); await frames(4); await tap(p.sign_of(StartSign.Kind.ALONE)); await frames(4); world = view._driver.world
	ok(view._start_picture == null and world.founding != null and world.living_ants().size() == 1 and queen() != null, "one is a queen, and there is nobody else", world.living_ants().size()); ok(queen().altitude > 0.0 and view._shown_scene == SceneSim.SceneId.SURFACE, "in the air", queen().altitude); ok(world.choice.ants == Choice.Ants.LEAF_CUTTERS and world.founding.has_bit, "with a bit of fungus in her mouth")
	ok(view._hud.visible and view._driver.speed == 1 and view._colony_numbers._is_founder and not view._again_button.visible and not view._alarm_button.visible, "with the numbers for a young queen, and no alarm"); ok(view._haze.color.a > 0.8, "she comes out of the mist"); await frames(90); ok(view._haze.color.a < 0.05, "which clears"); await shot("1_flies"); ok(FileAccess.file_exists(ColonyFile.PATH), "the game is kept from the beginning")
	var at := queen().position; touch(true, Vector2(500, 700)); await frames(1); slide(Vector2(500, 560)); await frames(60); touch(false, Vector2(500, 560)); await frames(2); ok(absf(angle_difference(queen().bearing, -PI / 2.0)) < 0.15, "she goes where the thumb goes", queen().bearing); ok(queen().position.distance_to(at) > 4.0, "and gets on", queen().position.distance_to(at))
	print("--- leaving, and coming back"); var seed_before := world.world_seed; root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED); await launch(); ok(view._start_picture.has_colony, "there is a game to go on with"); await shot("2_start"); await tap(view._start_picture.sign_of(StartSign.Kind.GO_ON)); await frames(20); world = view._driver.world
	ok(world.world_seed == seed_before and world.founding != null and queen() != null and queen().altitude > 0.0, "she is still in the air", queen().altitude if queen() != null else -1.0)
	print("--- the bird"); world.swarming().bird_in = 0.01; ok(await until(func() -> bool: return world.swarming().bird != null, 60), "it comes"); ok(await until(func() -> bool: return view._driver.kin.is_lost(), 60 * 40), "and whoever does not swerve is caught"); await frames(3); ok(view._end_picture == null and not view._again_button.visible, "nobody shows the life of a colony that there never was"); ok(not view._alarm_button.visible and not view._deed_button.visible, "and there is nothing to press"); await frames(60); await shot("3_caught")
	view._keep(); ok(not FileAccess.file_exists(ColonyFile.PATH), "if one leaves now there is nothing to go on with"); ok(await until(func() -> bool: return view._driver.world != world, 60 * 4), "after a moment"); await frames(4); world = view._driver.world
	ok(world.founding != null and queen() != null and queen().altitude > 0.0 and world.founding.has_bit and world.choice.ants == Choice.Ants.LEAF_CUTTERS, "the next one is in the air", world.world_seed); ok(world.world_seed != seed_before and view._start_picture == null, "over another land"); ok(FileAccess.file_exists(ColonyFile.PATH), "and that is kept"); await frames(80); await shot("4_next")
	print("--- a nest"); world.swarming().bird_in = 1e9; world.weather().next_in = 1e9; var founder := Founder.new(view._driver.kin); founder.eggs = 5; var she := queen(); var pictures := {"digs down": "5_digs", "takes": "5b_takes", "fills": "5c_fills", "plants": "6_plants", "lays": "6b_lays", "feeds": "7_feeds"}
	var dirt := 0; var most := 0; var fallen := world.surface.strangers.size()
	for i in range(20 * 260):
		view._driver.input = founder._what_next(she, world) if world.founding != null else TickInput.new()
		view._driver._is_acting = view._driver.input.act; if view._driver.input.strokes == 0: view._driver.input.strokes = TickInput.STEADILY
		await physics_frame
		most = maxi(most, world.colony.larvae.size()); dirt = maxi(dirt, world.nest.spoil.reduce(func(sum: int, pile: Hauling.Pile) -> int: return sum + pile.cells.size(), 0)); fallen = maxi(fallen, world.surface.strangers.size())
		for deed: String in pictures.keys():
			if not founder.did.is_empty() and founder.did[-1].begins_with(deed): var picture: String = pictures[deed]; pictures.erase(deed); if out != "": await frames(40 if deed != "fills" else 2); await shot(picture)
		if world.founding == null: break
	view._driver._is_acting = false; view._driver.input = TickInput.new(); ok(world.founding == null, "her first worker is there", founder.did); ok(fallen == 0, "nobody has come out of nowhere to kill her", fallen); ok(dirt > 200, "what she dug out lay there, until it closed the shaft", dirt)
	var before: Vector2 = view._camera.position; await frames(5); ok(view._fade.color.a < 0.05 and view._camera.position.distance_to(before) < 20.0, "nothing goes dark, and the view stays where it is", view._fade.color.a); ok(queen() != null and queen() == world.nest.queen.walker and world.living_ants().size() == 1, "and one is still the queen", world.living_ants().size())
	ok(world.nest.plots.size() == 1 and world.nest.plots[0].total() > 1.0, "beside a garden that has grown from her bit of fungus", world.nest.plots.size()); ok(world.colony.larvae.size() == most - 1, "with the rest of her brood, and nothing else", [world.colony.larvae.size(), most]); ok(world.colony.food == 0.0 and world.colony.meat == 0.0, "no food has come out of nowhere", [world.colony.food, world.colony.meat])
	await frames(60); await shot("8_first_worker"); ok(not view._colony_numbers._is_founder and view._colony_numbers._is_queens and view._colony_numbers._said[21] >= 0, "the numbers at the top are those of a colony, with what she still has to give", view._colony_numbers._said)
	ok(view._caste_button.visible and view._caste_button._next != Ant.Caste.WINGED, "a button shows her first worker"); print("--- to and fro"); var first := world.living_ants()[0]; await tap(view._caste_button, 5); await frames(2); ok(world.possessed_id == first.id and view._fade.color.a < 0.05, "it leads to that one without a break", view._fade.color.a); await frames(90); await shot("9_worker"); ok(view._alarm_button.visible and view._end_picture == null, "that can raise the alarm")
	ok(not world.nest.queen.is_led() and not world.colony.is_queen_dead, "the queen lives on by herself"); ok(view._caste_button.visible and view._caste_button._next == Ant.Caste.WINGED, "the same button shows her now"); first.carried = Ant.Carried.NOTHING; await tap(view._caste_button, 5); await frames(60); ok(world.nest.queen.is_led() and queen() == world.nest.queen.walker, "and leads back to her")
	var stood: Vector2 = world.nest.queen.place; var far := 0.0; touch(true, Vector2(500, 700)); await frames(1); slide(Vector2(380, 700))
	for i in range(60): await frames(1); far = maxf(far, world.nest.queen.place.distance_to(stood))
	touch(false, Vector2(380, 700)); await frames(2); ok(far > 0.8, "she goes where the thumb goes", far); await shot("10_queen_again")
	ColonyFile.erase(); print("%d checks, %d failed" % [checks, failed]); view._clear(); await frames(2); quit(1 if failed > 0 else 0)
