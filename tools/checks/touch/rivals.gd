# Another colony on your land, by touch: their hill and their ants, the haze around a stranger that is close, biting with the button, being held, rubbing the thumb to get loose, and that they are kept. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var theirs: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func slide(pos: Vector2) -> void: var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos * k(); Input.parse_input_event(e)
# One of theirs that stands there and does nothing by itself.
func stranger(at: Vector2, caste := Ant.Caste.WORKER) -> Ant:
	var ant := theirs._add_colony_ant(caste, theirs.nest.granary); ant.entrance_id = 0; theirs.go_out(ant); ant.position = at; ant.reserve = 1e6; ant.busy_left = 1e6; ant.bearing = PI; ant.age = ant.life * 0.3; return ant
func settled() -> void:
	while view._tipping != null: await process_frame
	view._camera.jump(); await frames(4)
func hazy() -> Array: return view._ant_renderers[1]._drawn.filter(func(one) -> bool: return one.strange > 0.5).map(func(one) -> int: return one.number)
func drawn() -> Array: return view._ant_renderers[1]._drawn.map(func(one) -> int: return one.number)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false; DirAccess.remove_absolute("user://hands.json")
	ColonyFile.erase(); view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(20)
	view._start_picture.show_page(StartPicture.Page.NESTS); await frames(3); var large: Vector2 = view._start_picture.sign_of(StartSign.Kind.LARGE_NEST).get_global_rect().get_center(); touch(true, large); await frames(80); touch(false, large); await frames(20)
	world = view._driver.world; var rivals: Rivals = view._driver.rivals(); ok(rivals != null, "there is another colony"); theirs = rivals.world
	for one: World in [world, theirs]: one.raids().next_in = 1e9; one.weather().next_in = 1e9; one._foraging.scout_chance = 0.0; one.climbing().fetchers = 0.0; one.paving()._until_look = 1e9; one.roof().builders = 0.0
	world.daytime.hour = 0.3; world.colony.food = 900.0; theirs.colony.food = 900.0
	var ant := world.find_ant(world.possessed_id); ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); var hole: Vector2 = theirs.surface.entrances[0].place
	print("--- their hill"); ant.position = hole + Vector2(-5.5, 1.5); ant.bearing = 0.0; stranger(hole + Vector2(-2.5, 1.0)); stranger(hole + Vector2(0.5, 3.0)); stranger(hole + Vector2(2.0, -2.0), Ant.Caste.SOLDIER); await frames(10); await settled(); await shot("hill")
	ok(view._ground_renderer._drawn.size() == world.surface.land.holes.size() and world.surface.land.holes.size() >= 2, "their hole is in the ground", view._ground_renderer._drawn.size())
	ok(drawn().filter(func(id: int) -> bool: return id >= World.FIRST_OF_GUESTS).size() >= 3, "their ants can be seen", drawn()); ok(hazy().is_empty(), "and from there nobody can tell that they are strangers")
	print("--- a stranger close by"); for one: Ant in theirs.surface.ants.duplicate(): theirs.surface.ants.erase(one)
	var middle := Vector2((hole.x + world.surface.entrances[0].place.x) / 2.0, 40.0); for stone in world.surface.obstacles.duplicate(): if stone.distance_to(middle) < 9.0: world.surface.obstacles.erase(stone)
	world.surface._note_all_tiles(); for plant in world.surface.plants.all.duplicate(): if plant.place.distance_to(middle) < 9.0: world.surface.plants.all.erase(plant)
	world.surface.plants.changes += 1; for things: Array in [world.surface.sources, world.surface.drops, world.surface.insects]: for thing: Variant in things.duplicate(): if thing.position.distance_to(middle) < 9.0: things.erase(thing)
	ant.position = middle; var other := stranger(middle + Vector2(1.5, 0.1)); rivals.brawl.brawls_from = 1e9; rivals.brawl.smelled_from = 0.01; view._ant_renderers[1].smelled_from = 1.7; await frames(30); view._camera.jump(); await frames(4)
	ok(hazy() == [other.id], "it has a haze around it", hazy()); await shot("haze")
	other.position = middle + Vector2(3.0, 0.1); await frames(30); ok(hazy().is_empty(), "that is gone when it is further off")
	print("--- biting"); other.position = middle + Vector2(0.9, 0.0); await frames(8); ok(view._deed_button.shown_deed() == Handling.Deed.BITE, "the button offers to bite", Handling.Deed.keys()[view._deed_button.shown_deed()])
	var before := other.health; var at: Vector2 = view._deed_button.global_position + view._deed_button.size / 2.0; touch(true, at, 1); await frames(40); await shot("bite"); touch(false, at, 1); await frames(6); ok(other.health < before - 1.0, "and holding it hurts the other one", snappedf(before - other.health, 0.1)); ok(not ant.is_biting, "until it is let go")
	print("--- being held"); other.busy_left = 0.0; other.state = Ant.State.BRAWLING; other.foe_id = ant.id; other.position = ant.position + Vector2(0.6, 0.0); await frames(12); ok(ant.was_held, "it has hold of the player's ant"); ok(view._hands.shown() == "TUG", "a hand shows at once what to do", view._hands.shown()); await frames(40); await shot("held")
	ok(view._buzz.count > 0, "and one feels it in the hand", view._buzz.last); var from := ant.position; var way := Vector2(640, 700); touch(true, way); await frames(1); slide(way + Vector2(-30, 0)); await frames(1); slide(way + Vector2(-230, 0)); await frames(30)
	ok(from.x - ant.position.x < 1.4 and ant.was_held, "it can hardly walk", snappedf(from.x - ant.position.x, 0.01))
	var rubs := 0
	while ant.was_held and rubs < 40:
		slide(way + Vector2(-230 if rubs % 2 == 1 else -110, 0)); await frames(4); rubs += 1
	await frames(4); ok(rubs < 14 and other.dazed_left > 0.0, "rubbing the thumb to and fro gets it loose", rubs); await shot("loose")
	slide(way + Vector2(-230, 0)); await frames(3); from = ant.position; await frames(30); touch(false, way); ok(from.x - ant.position.x > 1.7, "and then it runs again", snappedf(from.x - ant.position.x, 0.01))
	print("--- their trails"); theirs.surface.forage_scent.lay(ant.position + Vector2(1.0, 1.0), 30.0); for i in range(40): theirs.surface.forage_scent.lay(ant.position + Vector2(-4.0 + i * 0.2, 1.5), 6.0)
	await frames(10); ok(view._rival_scent != null and not view._rival_scent.is_plain, "their trails do not show"); view._show_scent_plainly(true); await frames(12); ok(view._rival_scent.is_plain, "until scent is shown plainly"); await shot("trail"); view._show_scent_plainly(false)
	print("--- kept"); var kept: Kin = WorldState.give_back_kin(WorldState.keep(view._driver.kin)); ok(kept != null and kept.rivals != null and kept.rivals.world.living_ants().size() == theirs.living_ants().size(), "they are kept with your colony")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
