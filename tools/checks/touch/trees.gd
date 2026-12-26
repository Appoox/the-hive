# The oak and the pine by touch: your ant climbs over a root, is stopped by the bark and goes along it, and takes a piece of an acorn with the button. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func press_button() -> void:
	var at: Vector2 = view._deed_button.get_global_rect().get_center() / k()
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new(); e.index = 1; e.pressed = pressed; e.position = at; Input.parse_input_event(e); await frames(5)
# The thumb pulls `way` until `is_there` says so, or for so many frames, and `each` is called on every one.
func pull(way: Vector2, n: int, each: Callable) -> void:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); var down := InputEventScreenTouch.new(); down.index = 0; down.pressed = true; down.position = from; Input.parse_input_event(down); await frames(2)
	for i in range(n):
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 8.0, 90.0); drag.relative = way * 8.0; Input.parse_input_event(drag); await frames(1); each.call()
	var up := InputEventScreenTouch.new(); up.index = 0; up.pressed = false; up.position = from + way * 90.0; Input.parse_input_event(up); await frames(3)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; var s := world.surface; s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear(); s.plants.all.clear(); s.plants.changes += 1
	ok(s.trunks.size() == 2 and s.trunks[0].kind == Trunk.Kind.OAK and s.trunks[0].inward == -s.trunks[1].inward, "an oak and a pine stand at opposite edges", s.trunks.size())
	var oak: Trunk = s.trunks[0]; var ant: Ant = view._driver.possessed_ant(); ant.entrance_id = 0; world.go_out(ant); view._show_scene(1)
	# The widest root, half way out, and across it.
	var root_there := oak.roots[0]
	for r in oak.roots: if r.size() > 9 and r[5].z > (root_there[5].z if root_there.size() > 9 else 0.0): root_there = r
	var here := Vector2(root_there[6].x, root_there[6].y); var across := (Vector2(root_there[7].x, root_there[7].y) - here).normalized().orthogonal(); if across.x < 0.0: across = -across
	ant.position = here - across * (root_there[6].z + 1.1); ant.bearing = across.angle(); view._camera.jump(); await frames(12); await shot("before")
	var seen := {"up": 0.0, "down": 0.0, "high": 0.0, "slow": 9.0, "last": ant.position}
	await pull(across, 200, func() -> void:
		var rise := s.rise(ant.position, Vector2.from_angle(ant.bearing)); seen["up"] = maxf(seen["up"], rise); seen["down"] = minf(seen["down"], rise); seen["high"] = maxf(seen["high"], s.height_at(ant.position)))
	ok((ant.position - here).dot(across) > root_there[6].z, "your ant gets over a root", (ant.position - here).dot(across)); ok(seen["high"] > 0.5 and seen["up"] > 0.2 and seen["down"] < -0.2, "up one side and down the other", seen)
	ant.position = here; ant.bearing = across.angle(); view._camera.jump(); await frames(20); await shot("on_root")
	# Straight at the bark, a little to one side.
	var beside := oak.middle + oak.inward * (oak.radius + 2.0); ant.position = beside; ant.bearing = (-oak.inward).angle(); view._camera.jump(); await frames(6); await pull((-oak.inward).rotated(0.35), 160, func() -> void: pass)
	ok(oak.distance_to(ant.position) > Trunk.HALF_ANT - 0.05, "it does not get up the bark", oak.distance_to(ant.position)); ok(ant.position.distance_to(beside) > 1.5, "but goes along it", ant.position.distance_to(beside)); view._camera.jump(); await frames(10); await shot("at_bark")
	# An acorn
	var source: SurfaceSim.FoodSource = s.sources[0]; source.kind = Crumb.Kind.NUT; world.surface._let_fall_from_tree(source, world._rng); ok(source.kind == Crumb.Kind.ACORN and oak.distance_to(source.position) <= s.crown, "a nut from nowhere is an acorn under the oak", oak.distance_to(source.position))
	var before := source.crumbs; ant.position = source.position + Vector2(-0.4, 0.0); ant.bearing = 0.0; view._camera.jump(); await frames(20); await shot("acorn")
	ok(view._deed_button.shown_deed() == Handling.Deed.TAKE_FOOD, "the button takes a piece of it", view._deed_button.shown_deed()); await press_button(); ok(ant.load_kind == Crumb.Kind.ACORN and source.crumbs == before - 1, "and one less is left", source.crumbs)
	view._camera.jump(); await frames(10); await shot("piece")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
