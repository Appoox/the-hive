# What ants build with, by touch: a stone that is laid on the hill, clay from deep ground that is pressed into a wall for as long as the button is held, and a drop of resin from the pine for the store. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at; Input.parse_input_event(e)
func on_button() -> Vector2: return view._deed_button.get_global_rect().get_center() / k()
func press_button(n := 5) -> void: finger(1, true, on_button()); await frames(n); finger(1, false, on_button()); await frames(6)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
# The thumb pulls `way` for so many frames.
func pull(way: Vector2, n: int) -> void:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); finger(0, true, from); await frames(2)
	for i in range(n): var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 8.0, 90.0); drag.relative = way * 8.0; Input.parse_input_event(drag); await frames(1)
	finger(0, false, from + way * 90.0); await frames(3)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; var s := world.surface; var nest := world.nest; var t := nest.terrain; s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear(); s.plants.all.clear(); world.colony.food = 900.0
	world._hauling.haul_chance = 0.0; world.paving()._until_look = 1e9; var ant: Ant = view._driver.possessed_ant()
	print("--- a stone for the hill"); ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); var hill := world.paving().bare_place(s.entrances[0], s); var out_way := (hill - s.entrances[0].place).normalized()
	s.pebbles = [hill + out_way * 4.0] as Array[Vector2]; s.pebble_changes += 1; ant.position = s.pebbles[0] + out_way * 0.3; ant.bearing = (-out_way).angle(); view._camera.jump(); await frames(20); await shot("stone")
	ok(says() == "TAKE_PEBBLE", "the button offers to take a stone up", says()); await press_button(); ok(ant.carried == Ant.Carried.PEBBLE and s.pebbles.is_empty(), "a tap takes it", ant.carried)
	ant.position = hill + out_way * 0.4; ant.bearing = (-out_way).angle(); await frames(10); ok(says() == "PUT_DOWN_PEBBLE", "another would lay it", says()); await press_button()
	ok(s.earth.stones_at(hill) == 1.0 and ant.carried == Ant.Carried.NOTHING, "it lies on the hill", s.earth.stones_at(hill)); await frames(90); await shot("laid"); ok(view._pebble_renderer._shown[s.earth._tile_of(hill)] > 0.0, "and it is to be seen")
	ok(not world.raids().is_loose(hill, world), "no worm digs in there any more")
	print("--- clay"); world.come_in(ant); ant.is_steered = true; view._show_scene(0); var deep := Vector2(nest.layout.shaft[-1].x, 27.0)
	for i in range(40): t.hollow_out(nest.layout.shaft[-1].lerp(deep, i / 39.0), 0.65)
	var cells := t.apply_bite(deep + Vector2(1.6, 0.0), 1.1, 1e9, 0.8); nest.spoil.append(Hauling.Pile.new(deep + Vector2(1.6, 0.0), cells)); nest._ways_outdated = 1; view._terrain_renderer.rebuild()
	ok(t.count_clay(cells) == cells.size(), "whoever digs down there digs clay", cells.size()); world.movement().place(ant, t, deep + Vector2(0.6, 0.5)); ant.facing_sign = 1; await frames(20); view._camera.jump(); await frames(4); await shot("deep")
	ok(says() == "TAKE_DIRT", "the button takes some up", says()); await press_button(); ok(ant.carried == Ant.Carried.SPOIL and Clay.share_of(ant) > 0.9, "and it is clay", Clay.share_of(ant))
	world.movement().place(ant, t, Vector2(nest.layout.shaft_x(12.0) + 0.6, 12.0)); await frames(20); view._camera.jump(); await frames(6); ok(says() == "PRESS_CLAY", "beside a bare wall it can be pressed on", says()); var had := ant.load_cells
	await press_button(6); var after_tap := had - ant.load_cells; ok(after_tap > 0 and after_tap < had / 3.0, "a tap uses a little of it", after_tap); await shot("tapped")
	finger(1, true, on_button()); await pull(Vector2.UP if ant.position.y > 8.0 else Vector2.DOWN, 90); finger(1, false, on_button()); await frames(10)
	ok(had - ant.load_cells > after_tap * 2.5, "held while your ant runs it coats the wall along its way", had - ant.load_cells); await shot("coated"); var share := t.coated_share(Rect2(ant.position - Vector2(1.5, 1.5), Vector2(3.0, 3.0))); ok(share > 0.15, "so much of the walls around it", share)
	ok(view._terrain_renderer._clay != null and view._terrain_renderer._clay_shows == t.clay_changes, "and the picture knows")
	print("--- resin"); ant.carried = Ant.Carried.NOTHING; ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); var wound: Resin.Wound = s.wounds[1]; var spot := wound.place; ant.position = s.beside_trunks(spot, 0.0); ant.bearing = (spot - ant.position).angle(); view._camera.jump(); await frames(20); await shot("bark")
	ok(says() == "TAKE_RESIN", "at the pine the button offers resin", says()); await press_button(); ok(ant.carried == Ant.Carried.RESIN and wound.drop < 0.1, "a tap takes the drop", wound.drop)
	var bark := ant.position; await pull(Vector2.UP if s.entrances[0].place.y < ant.position.y else Vector2.DOWN, 60); ok(s.forage_scent.at(ant.position) > 0.0 and ant.position.distance_to(bark) > 1.0, "your way home with it is a trail", s.forage_scent.at(ant.position))
	world.come_in(ant); ant.is_steered = true; view._show_scene(0); world.movement().place(ant, t, nest.stores[0].place + Vector2(0.8, 0.4)); await frames(20); view._camera.jump(); await frames(4)
	ok(says() == "STICK_RESIN", "at the store it can be stuck to the ceiling", says()); await press_button(); ok(nest.stores[0].resin.size() == 1 and ant.carried == Ant.Carried.NOTHING, "there it hangs", nest.stores[0].resin); await frames(20); await shot("store")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
