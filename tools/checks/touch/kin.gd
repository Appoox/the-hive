# Several nests of one colony on the same land, by touch: over to a second one and back, the golden notch that points there, and a third one that a worker digs far from both. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var kin: Kin
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	# Drawn only for a picture: that is what takes the time here.
	if out != "": RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
func middle_of(button: Control) -> Vector2: return button.get_global_rect().get_center()
func until(is_so: Callable, most: int) -> bool:
	for i in range(most):
		if is_so.call(): return true
		await process_frame
	return is_so.call()
func steer(way: Vector2) -> void: touch(true, Vector2(500, 700)); await frames(1); slide(Vector2(500, 700) + way * 40.0); await frames(1); slide(Vector2(500, 700) + way * 230.0); await frames(1)
func lift() -> void: touch(false, Vector2(500, 700)); await frames(4)
func yours() -> Ant: return view._driver.possessed_ant()
# The player's ant outside, at this place, facing that way.
func put(at: Vector2, way := 0.0) -> void:
	var ant := yours()
	if ant.scene_id == SceneSim.SceneId.NEST: ant.entrance_id = 0; view._driver.home.go_out(ant)
	ant.position = at; ant.bearing = way; ant.wanted_bearing = way; await frames(8); await until(func() -> bool: return view._tipping == null, 200); view._camera.jump(); await frames(4)
func gold() -> int:
	# How many golden notches the ant has now, by where they are drawn from.
	var count := 0
	for one in kin.all_here(): count += 1 if one != view._driver.home and not one.surface.is_wild else 0
	return count
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; kin = view._driver.kin; world.raids().next_in = 1e9; world.colony.food = 900.0; world.daytime.hour = 0.3; kin.commuting.is_on = false; if kin.rivals != null: kin.rivals.raiding.is_on = false
	var first := world
	print("--- a second nest"); world.flown = 1; kin.founds_in = 0.05; await frames(12); ok(kin.nests.size() == 1, "a young queen nobody steers has founded one", kin.nests.size()); var second: World = kin.nests[0]; var hole := second.surface.entrances[0].place
	ok(second.surface.land == first.surface.land and view._driver.ticking, "on the same land", hole.snapped(Vector2.ONE))
	var home := first.surface.entrances[0].place; await put(home + home.direction_to(hole) * 9.0, home.angle_to_point(hole)); ok(gold() == 1, "a golden notch points there"); await shot("1_notch")
	await put(hole + Vector2(-7.0, 1.0)); await frames(30); ok(view._nests.has(second), "its picture is made ready on the way"); await shot("2_hill")
	var before := first.living_ants().size(); var there := second.living_ants().size(); var ant := yours(); await put(hole + Vector2(-2.5, 0.0)); await steer(Vector2.RIGHT)
	ok(await until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 200), "in by dragging that way"); await lift(); await frames(50); await shot("3_inside")
	ok(view._driver.home == second and view._nest_of == second and view.terrain == second.nest.terrain, "that is the nest on the screen now")
	ok(view._driver.possessed_ant() == ant and first.living_ants().size() == before - 1 and second.living_ants().size() == there + 1, "and the ant lives there")
	ok(view._colony_numbers._said[1] == second.living_ants().size(), "the numbers are those of that nest", view._colony_numbers._said.slice(0, 3))
	ok(not view._again_button.visible and view._alarm_button.visible, "with a queen of its own")
	print("--- and back"); second.go_out(ant); await put(home + Vector2(-2.5, 0.0)); await steer(Vector2.RIGHT); ok(await until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 200), "in at home again"); await lift(); await frames(50); ok(view._driver.home == first and view._nest_of == first, "and that is on the screen"); await shot("4_home")
	print("--- another one, on foot"); var place := Vector2.INF
	for y in range(8, int(first.surface.size.y) - 8, 2):
		for x in range(8, int(first.surface.size.x) - 8, 2):
			if place == Vector2.INF and Founding.has_room_for_nest(Vector2(x, y), first.surface) and first.surface.sources.all(func(one: SurfaceSim.FoodSource) -> bool: return one.position.distance_to(Vector2(x, y)) > 2.5): place = Vector2(x, y)
	await put(place); ok(view._deed_button.shown_deed() == Handling.Deed.BREAK_GROUND, "far from both the button offers it", Handling.Deed.keys()[view._deed_button.shown_deed()]); await shot("5_far")
	touch(true, middle_of(view._deed_button), 3); await frames(90); ok(first.closing_share() > 0.1, "the ring fills while it is held", first.closing_share()); await shot("6_breaks"); ok(await until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 500), "down it goes"); touch(false, middle_of(view._deed_button), 3); await frames(60)
	var third: World = kin.nests[-1]; ok(kin.nests.size() == 2 and view._driver.home == third and view._nest_of == third and third.is_unsettled, "into a hole of its own"); await shot("7_hole")
	print("--- with three larvae they move in"); var larvae: Array[Colony.Larva] = []
	for i in range(3):
		var larva := first.colony.larvae[0]; first.colony.larvae.erase(larva); third.colony.adopt(larva); larva.is_carried = false; larva.carrier_id = -1; larva.scene_id = SceneSim.SceneId.NEST; larva.place = third.nest.floor_below(Vector2(third.nest.entrances[0].x, 1.0)) - Vector2(0.0, 0.2); larvae.append(larva)
	await frames(30); ok(not third.is_unsettled and not third.colony.is_dead, "it is a nest like any other now"); ok(third.colony.is_queen_dead and not view._again_button.visible, "without a queen, but nobody asks whether to begin anew"); await shot("8_settled")
	kin.commuting.is_on = true; view._driver.speed = 4; ok(await until(func() -> bool: return third.living_ants().size() >= 3, 60 * 90), "others come", third.living_ants().size()); view._driver.speed = 1; await frames(20); await shot("9_others")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
