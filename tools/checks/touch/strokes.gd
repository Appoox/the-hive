# Digging by strokes of the thumb (input.dig_by_strokes), tried as a thumb would.
extends SceneTree
var checks := 0
var failed := 0
var view
var world: World
var ant: Ant
var bites := 0
var strokes := 0
var c := Vector2(1200, 700)
func ok(what: bool, name: String) -> void:
	checks += 1
	if not what: failed += 1
	print(("  ok    " if what else "  FAIL  ") + name)
func frames(n: int) -> void:
	for i in range(n): await process_frame
func touch(pressed, pos) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func slide(pos) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos; Input.parse_input_event(e)
# A swipe: down, along `way` in a few frames, and up again.
func swipe(way: Vector2, in_frames := 4) -> void:
	touch(true, c); await frames(1)
	for i in range(in_frames): slide(c + way * (i + 1) / in_frames); await frames(1)
	touch(false, c + way); await frames(3)
func put(at: Vector2) -> void:
	world._movement.place(ant, world.nest.terrain, at); view._camera.jump(); await frames(45); bites = 0; strokes = 0
func _initialize() -> void:
	if FileAccess.file_exists("user://tuning_overlay.json"): DirAccess.remove_absolute("user://tuning_overlay.json")
	run()
func run() -> void:
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await frames(10)
	world = view._driver.world; ant = view._driver.possessed_ant(); world.raids().next_in = 1e9
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	ok(float(tuning["input"]["dig_by_strokes"]) == 0.0, "the game starts with digging by holding still")
	await put(Vector2(37.0, 5.4))
	var from := ant.position
	view._driver.events_drained.connect(func(events): bites += events.filter(func(e): return e.type == SimEvent.Type.TILE_DUG).size())
	await swipe(Vector2(0, 90)); ok(world.nest.terrain.changes() >= 0 and not ant.digs_by_strokes, "and then a swipe into the ground is no stroke")
	await put(Vector2(37.0, 5.4)); from = ant.position
	tuning["input"]["dig_by_strokes"] = 1.0; ok(view._change_tuning(tuning), "strokes can be switched on")
	touch(true, c); await frames(90)
	ok(bites == 0 and not ant.digging and ant.position.distance_to(from) < 0.01, "holding still does nothing any more"); touch(false, c); await frames(20)
	# Steering.
	await put(Vector2(32.0, 5.4)); from = ant.position; touch(true, c); await frames(1); slide(c + Vector2(120, 10)); await frames(30); touch(false, c + Vector2(120, 10)); await frames(5)
	ok(ant.position.x > from.x + 1.0, "a drag along the ground steers as before: %.1f tiles" % (ant.position.x - from.x))
	await put(Vector2(32.0, 5.4)); from = ant.position; touch(true, c); await frames(1); slide(c + Vector2(100, 60)); await frames(30); touch(false, c); await frames(5)
	ok(ant.position.x > from.x + 1.0, "and so does one that is only a little toward the ground")
	await put(Vector2(36.0, 5.4)); from = ant.position
	# One stroke: it digs a little and the ant stays where it is.
	await swipe(Vector2(0, 90)); await frames(6)
	ok(ant.position.distance_to(from) < 0.01, "a swipe into the ground does not move the ant")
	ok(world.nest.terrain.soil_within(ant.bite_centre, 0.5).size() > 0 and ant.bite_centre.y > from.y, "it digs there")
	var needed := 1
	while bites == 0 and needed < 9: await swipe(Vector2(randf_range(-8, 8), 90)); await frames(4); needed += 1
	ok(needed >= 2 and needed <= 3, "a few strokes open the hole: %d" % needed)
	await frames(30); ok(ant.position.y > from.y + 0.5, "and the ant goes down into it")
	for i in range(12): await swipe(Vector2(randf_range(-10, 10), 90)); await frames(3)
	await frames(30); ok(bites >= 4 and ant.position.y > from.y + 2.0, "it digs on down: %d bites, %.1f tiles" % [bites, ant.position.y - from.y])
	# To and fro without lifting.
	await put(Vector2(28.5, 9.6)); from = ant.position; touch(true, c); await frames(2)
	for i in range(4):
		for s in range(5): slide(c + Vector2(0, 80.0 * (s + 1) / 5)); await frames(1)
		for s in range(5): slide(c + Vector2(0, 80.0 * (4 - s) / 5)); await frames(1)
	touch(false, c); await frames(40)
	ok(bites >= 1 and bites <= 2 and ant.position.y > from.y + 0.5, "rubbing to and fro without lifting digs too: %d bites in 4 strokes" % bites)
	# One long slow swipe is one stroke.
	await put(Vector2(24.5, 9.6)); from = ant.position; touch(true, c); await frames(2)
	for i in range(30): slide(c + Vector2(0, 14.0 * i)); await frames(1)
	touch(false, c); await frames(20); ok(bites == 0 and ant.position.distance_to(from) < 0.01, "one long swipe is one stroke, not many")
	# Sideways into a wall.
	await put(Vector2(30.9, 11.4)); from = ant.position; var into := -ant.normal
	for i in range(8): await swipe(into * 90.0); await frames(4)
	await frames(30); ok(bites >= 2 and (ant.position - from).dot(into) > 1.0, "into a wall it goes sideways: %d bites, %.1f tiles" % [bites, (ant.position - from).dot(into)])
	# The picture of the ground is right.
	var patched: PackedByteArray = view._terrain_renderer._image.get_data(); view._terrain_renderer.rebuild()
	ok(patched == view._terrain_renderer._image.get_data(), "and the ground is drawn as it is")
	print("%d checks, %d failed" % [checks, failed]); quit(1 if failed else 0)
