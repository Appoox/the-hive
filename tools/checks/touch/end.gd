# How a colony ends: without its queen, and when the last ant is gone. args: minutes= out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var minutes := 6.0
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func touch(pressed: bool, pos: Vector2) -> void:
	var k := root.get_visible_rect().size.y / float(root.size.y)
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos / k; Input.parse_input_event(e)
func tap(pos: Vector2) -> void: touch(true, pos); await frames(5); touch(false, pos); await frames(5)
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.trim_prefix("out=")
		if a.begins_with("minutes="): minutes = float(a.trim_prefix("minutes="))
	await process_frame; ColonyFile.erase()
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(20)
	view._start_picture.show_page(StartPicture.Page.NESTS); await frames(3); await tap(view._start_picture.sign_of(StartSign.Kind.LARGE_NEST).get_global_rect().get_center()); await frames(20)
	var world: World = view._driver.world; view._driver.speed = 0
	# It lives well, and with some worms.
	for i in range(roundi(minutes * 1200)): world.colony.food = maxf(world.colony.food, 200.0); world.colony.intake = maxf(world.colony.intake, 0.05 * world.living_ants().size()); world.tick(TickInput.away())
	var chronicle := world.chronicle; print("%d ants, %d bites dug, %d worms, %d larvae raised" % [world.living_ants().size(), chronicle.bites_at.size(), chronicle.worms_at.size(), chronicle.larvae_raised])
	ok(chronicle.ants.size() >= int(minutes * 6.0) and chronicle.larvae_raised > 0, "its life has been written down")
	print("--- without its queen")
	view._driver.speed = 1; await frames(10); ok(not view._again_button.visible, "as long as she lives there is no button for another colony")
	world.colony.lose_queen(); world.report(SimEvent.Type.QUEEN_DIED, 0, world.nest.queen.place); world.chronicle.queen_died_at = roundi(chronicle.seconds)
	await frames(20); ok(view._again_button.visible and not world.colony.is_dead and view._end_picture == null, "when she is dead there is one, and the ants live on")
	await shot("end_no_queen")
	await tap(view._again_button.position + view._again_button.size / 2.0); await frames(20)
	ok(view._start_picture != null and view._start_picture.has_colony, "it leads to the start picture, and one can still go on")
	await tap(view._start_picture.sign_of(StartSign.Kind.GO_ON).get_global_rect().get_center()); await frames(30); world = view._driver.world; chronicle = world.chronicle
	ok(view._start_picture == null and world.colony.is_queen_dead and chronicle.queen_died_at > 0, "with the same colony")
	print("--- the end")
	for i in range(roundi(minutes * 200)): world.tick(TickInput.away())
	for ant in world.living_ants(): world._die(ant)
	await frames(10); ok(view._end_picture != null and not FileAccess.file_exists(ColonyFile.PATH), "when the last ant is gone its life is shown, and there is no file any more")
	await frames(40); var open_at_first: int = view._past.materials_snapshot().count(Terrain.TileMaterial.OPEN)
	await frames(180); await shot("end_half"); var open_now: int = view._past.materials_snapshot().count(Terrain.TileMaterial.OPEN)
	ok(chronicle.bites_at.is_empty() or open_now > open_at_first or view._past_bites == 0, "the nest grows again", [open_at_first, open_now, view._past_bites])
	ok(not view._end_picture._again.visible, "the sign for another colony is not there yet")
	await tap(Vector2(600, 300)); await frames(200); ok(view._end_picture._share == 1.0 and view._end_picture._again.visible, "a touch goes straight to the numbers, and then there is the sign")
	ok(view._past_bites == chronicle.bites_at.size(), "all that was dug is there", view._past_bites)
	await shot("end_numbers")
	await tap(view._end_picture._again.position + Vector2(120, 120)); await frames(20)
	ok(view._start_picture != null and not view._start_picture.has_colony and view._end_picture == null, "that leads to the start picture")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
