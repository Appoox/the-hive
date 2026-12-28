# The roof over the hill, by touch: needles taken from under the pine with the button and laid on the hill, a hole that workers cover at night and that your ant pushes through, one that is open again in the morning, and a larva that is laid down in the warm chamber below it. That is only seen, not judged. The rules have tests of their own (sim_tests/test_roof.gd).
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nothing is drawn but for a picture.
func shot(name: String) -> void:
	if out == "": return
	RenderingServer.render_loop_enabled = true; await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at; Input.parse_input_event(e)
func on_button() -> Vector2: return view._deed_button.get_global_rect().get_center() / k()
func press_button(n := 5) -> void: finger(1, true, on_button()); await frames(n); finger(1, false, on_button()); await frames(8)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
# The thumb pulls `way` until this is so, or for so many frames at the most. Returns for how many.
func pull(way: Vector2, n: int, until := func() -> bool: return false) -> int:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); finger(0, true, from); await frames(2); var took := n
	for i in range(n):
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 12.0, 90.0); drag.relative = way * 12.0; Input.parse_input_event(drag); await frames(1)
		if until.call(): took = i; break
	finger(0, false, from + way * 90.0); await frames(3); return took
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10); RenderingServer.render_loop_enabled = false
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.thieves().next_in = 1e9; world.aphids().is_on = false; var s := world.surface; var roof := world.roof(); roof.builders = 0.0; s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear(); s.litter.leaves.fill(0.0)
	for source in s.sources: source.crumbs = 0
	s.drops.clear(); s.insects.clear(); s.pebbles.clear(); s.plants.all.clear(); s.plants.changes += 1
	var ant: Ant = view._driver.possessed_ant(); var e := s.entrances[0]; world.daytime.days = 1; world.daytime.hour = 0.2; await frames(80)
	print("--- needles"); ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); ant.position = roof.nearest_needles(e.place, s); view._camera.jump(); await frames(20)
	ok(says() == "TAKE_NEEDLES", "under the pine the button takes needles", says()); await press_button(); ok(ant.carried == Ant.Carried.NEEDLES, "and it has a few in its jaws"); await shot("needles"); ok(says() == "PUT_DOWN_NEEDLES", "which it could let go of again", says())
	print("--- laying them"); ant.position = e.place + Vector2(0.0, e.radius + 2.6); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; view._camera.jump(); await frames(4); await pull(Vector2.UP, 60, func() -> bool: return ant.position.y < e.place.y + e.radius + 0.9); await frames(6)
	ok(says() == "LAY_ROOF", "on the hill it lays them", says()); await shot("before"); var changes := s.roof_changes; await press_button(); ok(Roof.cover(e) > 0.0 and ant.carried == Ant.Carried.NOTHING, "one piece of the roof is there", Roof.cover(e)); await frames(4)
	ok(s.roof_changes > changes and view._roof_renderer._changes == s.roof_changes, "and one sees it"); await shot("laid")
	print("--- at night"); for i in range(Roof.PIECES): if e.roof[i] == Roof.Of.NOTHING: roof.lay(e, i, [Roof.Of.NEEDLES, Roof.Of.NEEDLES, Roof.Of.LEAF, Roof.Of.NEEDLES, Roof.Of.CUT_LEAF][i % 5], s)
	await frames(10); await shot("done"); ok(e.lid == 0.0, "by day the hole is open"); world.daytime.hour = 0.85
	for i in range(1500):
		await frames(1)
		if e.lid >= 1.0: break
	ok(e.lid >= 1.0, "at night a worker covers it", e.lid); await frames(4); await shot("night"); ant.position = e.place + Vector2(0.0, e.radius + 1.0); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; await frames(3)
	var took := await pull(Vector2.UP, 200, func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST); ok(ant.scene_id == SceneSim.SceneId.NEST and took > 60, "your ant pushes through, and that takes it a second", took / 60.0); await frames(50); await shot("below")
	world.daytime.days = 2; world.daytime.hour = 0.2
	for i in range(1500):
		await frames(1)
		if e.lid <= 0.0: break
	ok(e.lid <= 0.0, "in the morning it is open again", e.lid)
	print("--- the warm chamber"); world.daytime.days = 1; world.daytime.hour = 0.3; var nest := world.nest; var top: Digging.Chamber = nest.layout.chambers[0]
	for chamber in nest.layout.chambers: if chamber.floor_y < top.floor_y: top = chamber
	var larva: Colony.Larva = world.colony.larvae[0]; world.movement().place(ant, nest.terrain, nest.floor_below(top.middle())); world.brood().take(ant, larva); view._camera.jump(); await frames(20)
	ok(says() == "PUT_DOWN_LARVA" and view._deed_button._laid == 0, "below the roof the brood could move in, and the sign counts them", [says(), view._deed_button._laid])
	for i in range(2): var other := Colony.Larva.new(960 + i); other.growth = 120.0; other.fed_for = 40.0; other.yours_for = 60.0; other.place = nest.floor_below(ant.position + Vector2(0.7 * (i + 1), -0.3)); world.colony.larvae.append(other)
	await frames(8); ok(says() == "FOUND_NURSERY", "with two that lie there already this is the third", [says(), top.floor_y]); await shot("larva"); await press_button(); ok(absf(nest.nursery.y - top.floor_y) < 1.5 and ant.carried == Ant.Carried.NOTHING, "and now it does", nest.nursery); await frames(90)
	ok(larva.warmth > 0.1, "where it is warm", larva.warmth); await shot("nursery")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
