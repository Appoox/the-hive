# With real touches, digs into surfaces that face different ways, by strokes, and saves a
# picture of each result. Args after "--": case=floor|wall|slope|ceiling aim=x,y bites=N shots=<dir>
extends SceneTree

var _view
var _driver
var _ant
var _args := {}
var _c := Vector2(1200, 700)

func _initialize():
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	Engine.physics_ticks_per_second = 20
	# Only the frames that are saved get rendered.
	RenderingServer.render_loop_enabled = false
	_run()

func _touch(pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = pos
	Input.parse_input_event(e)

func _drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	Input.parse_input_event(e)

# Drags one way until `there` says so. Returns the frames it took, or -1.
func _crawl(direction: Vector2, there: Callable, limit := 900) -> int:
	_touch(true, _c)
	await process_frame
	_drag(_c + direction.normalized() * 200.0)
	for i in range(limit):
		await process_frame
		if there.call():
			_touch(false, _c)
			for k in range(9): await process_frame
			return i
	_touch(false, _c)
	await process_frame
	return -1

func _shot(name: String) -> void:
	if not _args.has("shots"): return
	await process_frame
	RenderingServer.force_draw()
	var image: Image = root.get_texture().get_image()
	var at: Vector2 = root.get_canvas_transform() * (_mine().pose.position * 32.0)
	var region := Rect2i(int(at.x) - 520, int(at.y) - 400, 1040, 800).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	image.get_region(region).save_png("%s/%s.png" % [_args["shots"], name])

func _run():
	await process_frame
	_view = load("res://game/nest_view/nest_view.tscn").instantiate(); _view.begins_at_once = true
	root.add_child(_view)
	for i in range(3): await process_frame
	_driver = _view._driver
	_ant = _driver.world.find_ant(_driver.world.possessed_id)
	var normal_near := func(target: Vector2, degrees: float) -> bool:
		return absf(rad_to_deg(_ant.normal.angle_to(target))) < degrees
	var case: String = _args.get("case", "floor")
	var took := 0
	# Each case starts at its own place in the nest.
	var places := {"floor": Vector2(37.0, 5.4), "wall": Vector2(30.9, 11.4), "slope": Vector2(28.2, 2.2), "ceiling": Vector2(36.0, 3.8)}
	_driver.world._movement.place(_ant, _driver.world.nest.terrain, places[case])
	for i in range(60): await process_frame
	var from: Vector2 = _ant.position
	var face: Vector2 = _ant.normal
	print("%s: crawl took %d frames; ant at (%.2f, %.2f), standing on ground it digs toward (%.2f, %.2f)" % [case, took, from.x, from.y, -face.x, -face.y])
	await _shot(case + "_before")
	var bites := [0]
	_driver.events_drained.connect(func(events): bites[0] += events.filter(func(e): return e.type == SimEvent.Type.TILE_DUG).size())
	var aim := Vector2.ZERO
	if _args.has("aim"):
		var xy = _args["aim"].split(",")
		aim = Vector2(float(xy[0]), float(xy[1])).normalized()
	# Strokes of the thumb, one after the other, toward the aim or else straight into the ground.
	for stroke in range(120):
		var way := aim if aim != Vector2.ZERO else -face
		_touch(true, _c); await process_frame
		for i in range(4): _drag(_c + way * 25.0 * (i + 1)); await process_frame
		_touch(false, _c)
		for i in range(6): await process_frame
		if stroke == 1: await _shot(case + "_during")
		if bites[0] >= int(_args.get("bites", "3")): break
	for i in range(70): await process_frame
	await _shot(case + "_after")
	var moved: Vector2 = _ant.position - from
	if aim == Vector2.ZERO: print("%s: %d bites, moved (%.2f, %.2f): %.1f tiles, %d degrees off straight in" % [case, bites[0], moved.x, moved.y, moved.length(), roundi(rad_to_deg(moved.angle_to(-face)))])
	else: print("%s aimed (%.1f, %.1f): %d bites, moved (%.2f, %.2f): %.1f tiles; now standing on ground toward (%.2f, %.2f), %d degrees off the aim" % [case, aim.x, aim.y, bites[0], moved.x, moved.y, moved.length(), -_ant.normal.x, -_ant.normal.y, roundi(rad_to_deg((-_ant.normal).angle_to(aim)))])
	# The patched picture must be exactly what a full rebuild gives.
	var patched: PackedByteArray = _view._terrain_renderer._image.get_data()
	_view._terrain_renderer.rebuild()
	print("%s: patched texture equals a full rebuild: %s" % [case, patched == _view._terrain_renderer._image.get_data()])
	quit()

func _mine():  # the player's ant as drawn: the last of its layer's
	for layer in _view._layers.values():
		for c in layer.get_children():
			if c is AntRenderer and layer.visible: return c._drawn[-1]
	return null
