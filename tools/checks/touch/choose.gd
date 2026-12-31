# The third way to begin, by touch: the page of signs, what a tap on one of them does, a colony without what was left out, one that is kept and goes on so, and a page that remembers what was chosen last. The rules have tests of their own (sim_tests/test_choice.gd). args: out=<dir> for pictures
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
# Nothing is drawn but for a picture.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func launch() -> void:
	if view != null: root.remove_child(view); view.queue_free(); await frames(2)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(40)
func page() -> ChoicePage: return view._start_picture.choice_page() if view._start_picture != null else null
func start_sign(kind: StartSign.Kind) -> Vector2: return view._start_picture.sign_of(kind).get_global_rect().get_center()
# From the page of signs on over the ants to the page with the nests.
func go_further(ants := Choice.Ants.BOTH) -> void: await hold(start_sign(StartSign.Kind.FURTHER), 5); await frames(3); await hold(view._start_picture.ants_sign(ants).get_global_rect().get_center(), 5); await frames(3)
func sign_of(of: Choice.Of) -> ChoiceSign: return page()._signs.filter(func(one): return one.of == of)[0]
func tap(of: Choice.Of) -> void: await hold(sign_of(of).get_global_rect().get_center(), 4)
func lit() -> Array: return page()._signs.filter(func(one): return one.is_lit).map(func(one): return Choice.Of.keys()[one.of])
func left(these: Array) -> Array[int]: return Choice.without(these).left_out
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false; ColonyFile.erase(); DirAccess.remove_absolute(ChoicePage.PATH)
	print("--- the page"); await launch(); await shot("start"); await hold(start_sign(StartSign.Kind.CHOOSE), 5); await frames(30)
	ok(page() != null and lit().size() == Choice.Of.size(), "a tap on the third sign opens a page, and everything is lit", lit().size()); await shot("page")
	var area := TouchControl.safe_area(root); var rects: Array = page()._signs.map(func(one): return one.get_global_rect()) + page()._lowest.map(func(one): return one.get_global_rect())
	ok(rects.all(func(one: Rect2): return area.encloses(one)), "all of it is on the screen")
	ok(range(rects.size()).all(func(i): return range(i).all(func(k): return not rects[i].grow(-1.0).intersects(rects[k]))), "and no sign lies on another")
	ok(page()._signs.all(func(one): return ThemeDB.fallback_font.get_string_size(ChoiceSign.WORDS[one.of], HORIZONTAL_ALIGNMENT_LEFT, -1, ChoiceSign.FONT_SIZE).x <= ChoiceSign.WIDTH - 8.0), "every word has room")
	await tap(Choice.Of.WORM); ok(not "WORM" in lit() and lit().size() == Choice.Of.size() - 1, "a tap on the worm turns it off, and nothing else"); await tap(Choice.Of.WORM); ok("WORM" in lit(), "and another one on again")
	await tap(Choice.Of.PLANTS); ok(not "PLANTS" in lit() and not "APHIDS" in lit(), "without plants there are no aphids"); await tap(Choice.Of.APHIDS); ok("PLANTS" in lit() and "APHIDS" in lit(), "and aphids bring the plants back")
	var at := sign_of(Choice.Of.RAIN).get_global_rect().get_center(); touch(true, at); await frames(4); touch(false, at + Vector2(0.0, 400.0)); await frames(4); ok("RAIN" in lit(), "a finger that slips off a sign changes nothing")
	await hold(start_sign(StartSign.Kind.GO_BACK), 5); await frames(4); ok(page() == null and view._start_picture.page() == StartPicture.Page.FIRST and view._start_picture._signs.size() == 3, "the arrow goes back")
	await hold(start_sign(StartSign.Kind.CHOOSE), 5); await frames(4); await hold(start_sign(StartSign.Kind.FURTHER), 5); await frames(4); ok(view._start_picture.page() == StartPicture.Page.ANTS, "the other one leads on to the ants"); await hold(start_sign(StartSign.Kind.GO_BACK), 5); await frames(4); ok(page() != null, "and from there one gets back to the signs"); await hold(start_sign(StartSign.Kind.GO_BACK), 5); await frames(4)
	await hold(start_sign(StartSign.Kind.CHOOSE), 5); await frames(4); ok(not quit_on_go_back, "on the page the phone's own way back does not end the game"); root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await frames(4); ok(page() == null and view._start_picture != null and quit_on_go_back, "but leads to the start picture")
	print("--- a colony without some of it"); await hold(start_sign(StartSign.Kind.CHOOSE), 5); await frames(4); for of in [Choice.Of.WORM, Choice.Of.SEASONS, Choice.Of.OLD_AGE]: await tap(of)
	await frames(20); await shot("chosen"); await go_further(); await hold(start_sign(StartSign.Kind.LARGE_NEST), 5); await frames(10); var world: World = view._driver.world
	ok(view._start_picture == null and world.living_ants().size() == 10 and world.nest.layout.chambers.size() == 4, "a tap on the large nest begins the game", world.living_ants().size())
	ok(world.choice.left_out == left([Choice.Of.WORM, Choice.Of.SEASONS, Choice.Of.OLD_AGE]), "without these three", world.choice.left_out)
	view._driver.send_worm(); await frames(10); ok(world.raids().worm == null and not world.seasons().is_on and world.living_ants().all(func(ant): return ant.life == 0.0), "no worm comes, there are no seasons, and nobody grows old")
	ok(view._hud.visible and view._driver.speed == 1, "and the game is on"); view._fade.color.a = 0.0; await frames(3); await shot("game")
	print("--- leaving, and coming back"); root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED); await launch(); await hold(start_sign(StartSign.Kind.GO_ON), 5); await frames(20); world = view._driver.world
	ok(world.choice.left_out.size() == 3 and not world.seasons().is_on, "the colony that was kept goes on without them", world.choice.left_out)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED); await launch(); await hold(start_sign(StartSign.Kind.CHOOSE), 5); await frames(4)
	ok(lit().size() == Choice.Of.size() - 3 and not "WORM" in lit(), "the page remembers what was chosen last", lit().size()); world = view._driver.world
	await tap(Choice.Of.WORM); await go_further(Choice.Ants.HARVESTERS); await hold(start_sign(StartSign.Kind.SMALL_NEST), 6); ok(view._start_picture != null and view._driver.world == world, "a tap is not enough to give up a colony that lives")
	touch(true, start_sign(StartSign.Kind.SMALL_NEST)); await frames(90); touch(false, Vector2(1200, 500)); await frames(10); world = view._driver.world
	ok(view._start_picture == null and world.nest.layout.chambers.size() == 1 and world.choice.left_out == left([Choice.Of.SEASONS, Choice.Of.OLD_AGE]), "held, the small nest begins one, with the worm again", world.choice.left_out); ok(world.choice.ants == Choice.Ants.HARVESTERS and not world.garden().is_on, "and with the ants that were chosen on the way", world.choice.ants)
	print("--- the usual ways"); root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED); await launch(); await hold(start_sign(StartSign.Kind.NEW), 5); await frames(3); await hold(view._start_picture.ants_sign(Choice.Ants.BOTH).get_global_rect().get_center(), 5); await frames(3); touch(true, start_sign(StartSign.Kind.LARGE_NEST)); await frames(90); touch(false, Vector2(1200, 500)); await frames(10); world = view._driver.world
	ok(view._start_picture == null and world.choice.left_out.is_empty() and world.garden().is_on and not world.nest.lives_on_fungus, "whoever does not choose gets all of it, and both kinds of food")
	ColonyFile.erase(); print("%d checks, %d failed" % [checks, failed]); quit(failed)
