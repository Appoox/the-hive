# Digs down over the second chamber until it breaks through, goes on with the strokes, pauses, and digs again. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var bites := 0
func ok(yes: bool, what: String) -> void:
	checks += 1; failed += 0 if yes else 1
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])
func touch(pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func slide(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos; Input.parse_input_event(e)
# A stroke that way, in a sixth of a second.
func stroke(way := Vector2.DOWN) -> void:
	var c := Vector2(900, 400); touch(true, c); await frames(1)
	for i in range(4): slide(c + way * 25.0 * (i + 1)); await frames(1)
	touch(false, c); await frames(5)
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(out: String, name: String) -> void:
	if out == "": return
	await frames(40); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	var view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await process_frame
	var world: World = view._driver.world; var ant := world.find_ant(world.possessed_id)
	view._driver.events_drained.connect(func(events): for e in events: if e.type == SimEvent.Type.TILE_DUG: bites += 1)
	world._movement.place(ant, world.nest.terrain, Vector2(34.0, 6.2)); await frames(10)
	var strokes := 0
	while not ant.is_through and strokes < 200: await stroke(); strokes += 1
	ok(ant.is_through, "it breaks through after %d strokes and %d bites" % [strokes, bites])
	for i in range(4): await stroke()
	var at := ant.position; var before := bites
	for i in range(20): await stroke()
	ok(bites == before and ant.position == at and not ant.digging, "20 more strokes without a pause do nothing: it stands at (%.1f, %.1f)" % [at.x, at.y])
	await shot(out, "through"); await frames(50)
	var into := -ant.normal
	for i in range(6): await stroke(into)
	ok(bites > before, "after a pause it digs on, into whatever it stands on")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
