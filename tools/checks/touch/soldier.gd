# Going on as a soldier by the button, biting the worm, and seeds in the ground. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func touch(pressed: bool, is_caste := false, index := 1) -> void:
	var button: Control = view._caste_button if is_caste else view._deed_button; var pos: Vector2 = button.global_position + button.size / 2.0
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * root.size.y / root.get_visible_rect().size.y; Input.parse_input_event(e)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 900.0; var ant := world.find_ant(world.possessed_id)
	var soldier: Ant = nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER)[0]
	put(ant, Vector2(34.0, 5.3)); put(soldier, Vector2(34.7, 5.3)); soldier.rest_left = 100.0; soldier.state = Ant.State.IDLE; view._camera.jump(); await frames(12)
	ok(view._caste_button.visible and view._caste_button.shows_soldier() and view._deed_button.shown_deed() == Handling.Deed.TAKE_ALONG, "near a soldier there is a button to go on as it, and the other one takes it along"); await shot("offered")
	touch(true, true); await frames(5); touch(false, true); await frames(12); ok(world.possessed_id == soldier.id and soldier.is_steered and view._caste_button.visible and not view._caste_button.shows_soldier(), "a tap, and you are the soldier, and can go back"); await shot("soldier")
	var send := TickInput.new(); send.send_worm = true; world.tick(send); var worm := world.raids().worm; worm.entrance_id = 0; world.raids()._go_in(world, nest.entrances[0]); for i in range(140): world.tick(view._driver.input)
	put(soldier, worm.mouth() + Vector2(0.0, -0.6)); view._camera.jump(); await frames(6); ok(world.deed() == Handling.Deed.BITE, "at the worm: bite", world.deed())
	var health := worm.health; touch(true); await frames(50); await shot("biting"); touch(false); await frames(4); ok(worm.health < health - 0.5, "held, it bites", [health, worm.health])
	soldier.health = 12.0; await frames(4); await shot("hurt")
	print("--- seeds"); nest.buried.append(Remains.new(Remains.Of.SEEDS, 3, Vector2(37.2, 8.3), 16, INF)); nest.buried.append(Remains.new(Remains.Of.SEEDS, 5, Vector2(33.4, 7.4), 9, INF)); world.go_on_as(ant); put(ant, Vector2(34.0, 5.3)); worm.health = 0.0; view._camera.jump(); await frames(20); await shot("seeds_buried")
	nest.terrain.hollow_out(Vector2(33.4, 6.4), 0.95); view._terrain_renderer.rebuild(); await frames(12); ok(nest.remains.any(func(body: Remains) -> bool: return body.of == Remains.Of.SEEDS), "dug up, they are food for all"); await shot("seeds_dug_up")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
