# Holds a thumb still over the second chamber until the dig breaks through, goes on holding, lifts, holds again. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var bites := 0
func ok(yes: bool, what: String) -> void:
	checks += 1; failed += 0 if yes else 1
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])
func touch(pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(out: String, name: String) -> void:
	if out == "": return
	await frames(40); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	var view = load("res://game/nest_view/nest_view.tscn").instantiate(); root.add_child(view); await process_frame
	var world: World = view._driver.world; var ant := world.find_ant(world.possessed_id)
	view._driver.events_drained.connect(func(events): for e in events: if e.type == SimEvent.Type.TILE_DUG: bites += 1)
	world._movement.place(ant, world.nest.terrain, Vector2(34.0, 6.2)); await frames(10)
	var c := Vector2(900, 400)
	touch(true, c)
	var waited := 0
	while not ant.is_through and waited < 60 * 40: await process_frame; waited += 1
	ok(ant.is_through, "it breaks through after %.0f seconds and %d bites" % [waited / 60.0, bites])
	await frames(60)
	var at := ant.position; var before := bites
	await frames(60 * 6)
	ok(bites == before and ant.position == at and not ant.digging, "6 more seconds of holding do nothing: it stands at (%.1f, %.1f)" % [at.x, at.y])
	await shot(out, "through")
	touch(false, c); await frames(6); touch(true, c); await frames(60 * 3)
	ok(bites > before, "lifted and held again, it digs on")
	touch(false, c); await frames(3)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
