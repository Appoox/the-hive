# Checks the follow camera while the ant
# crawls all over the map. Args after "--": smoothing=<s> zoom=<z> w=<px> h=<px>
extends SceneTree
var _view
var _driver
var _ant
var _cam
var _checks := 0
var _fails := 0
var _args := {}

func _ok(what: String, passed: bool, seen = "") -> void:
	_checks += 1
	if not passed: _fails += 1
	print("%s  %s%s" % ["ok  " if passed else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])

func _initialize():
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	_run()

# The drawn ant's place on screen, through the transform the picture is drawn with.
func _on_screen() -> Vector2:
	# The pose the ant renderer drew in the same frame as this transform.
	return root.get_canvas_transform() * (_mine().pose.position * 32.0)

func _middle() -> Vector2:
	return root.get_visible_rect().size * 0.5

# The tiles the screen shows, through the same transform.
func _shown() -> Rect2:
	var inverse: Transform2D = root.get_canvas_transform().affine_inverse()
	var a: Vector2 = inverse * Vector2.ZERO / 32.0
	var b: Vector2 = inverse * root.get_visible_rect().size / 32.0
	return Rect2(a, b - a)

func _run():
	RenderingServer.render_loop_enabled = false
	await process_frame
	_view = load("res://game/nest_view/nest_view.tscn").instantiate(); _view.begins_at_once = true
	root.add_child(_view)
	_driver = _view._driver
	_ant = _driver.world.find_ant(_driver.world.possessed_id)
	_cam = _view._camera
	if _args.has("smoothing"): _cam.smoothing = float(_args["smoothing"])
	if _args.has("zoom"):
		_cam.zoom = Vector2.ONE * float(_args["zoom"])
		_view._cover_view()
	await process_frame
	await process_frame
	var shown := _shown()
	print("screen %s, zoom %s: shows %.1f x %.1f tiles; ant %.1f mm on the OnePlus 12" % [root.get_visible_rect().size, _cam.zoom.x, shown.size.x, shown.size.y, 0.75 * 157.7 / shown.size.x])
	if not _args.has("zoom"):
		_ok("the ant starts in the middle", _on_screen().distance_to(_middle()) < 0.5, _on_screen() - _middle())

	# A tour: steer by the outline itself, one way round the whole outline of the nest.
	var left := 999.0
	var right := -999.0
	var top := 999.0
	var bottom := -999.0
	var worst_lag := 0.0
	var jitter := 0.0
	var steady_frames := 0
	var offsets := []
	var uncovered := 0
	var previous := []
	var since_edge := 0
	var fps := int(_args.get("fps", "60"))
	var turn := 1.0
	for i in range(60 * fps):
		var d: Vector2 = Vector2(-_ant.normal.y, _ant.normal.x) * turn   # along the outline
		if _ant.position.y < 1.2 and d.y < 0.0:   # not out of the nest
			turn = -turn; d = -d
		_driver.input = TickInput.new(d)
		await process_frame
		shown = _shown()
		left = minf(left, shown.position.x)
		right = maxf(right, shown.end.x)
		top = minf(top, shown.position.y)
		bottom = maxf(bottom, shown.end.y)
		var painted: Rect2 = _view._terrain_renderer.cover_rect
		if not Rect2(painted.position / 32.0, painted.size / 32.0).encloses(shown): uncovered += 1
		var off: Vector2 = (_on_screen() - _middle()) / (32.0 * _cam.zoom.x)
		var at: Vector2 = _mine().pose.position
		var half: Vector2 = shown.size * 0.5
		var inside: bool = at.x > half.x and at.x < 60.0 - half.x and at.y < 32.0 - half.y
		since_edge = since_edge + 1 if inside else 0
		if since_edge > fps:
			worst_lag = maxf(worst_lag, off.length())
		# On long straight runs, is the ant's motion on screen even from frame to frame?
		# Over a garden or a heap it is seen to climb, and the view stays where it is meanwhile.
		var is_lifted: bool = absf((at - _ant.position).dot(_ant.normal)) > 0.02
		previous.append([_on_screen(), _ant.normal, inside and not is_lifted])
		if previous.size() > fps: previous.pop_front()
		if previous.size() == fps and previous.all(func(p): return p[1] == _ant.normal and p[2]):
			steady_frames += 1
			var a: Vector2 = previous[fps - 1][0] - previous[fps - 2][0]
			jitter = maxf(jitter, a.length())
		if i == 60 * 30: offsets.append(off)
	print("toured for 60 s: the screen showed x %.2f to %.2f, y %.2f to %.2f of the 60 x 32 tile map" % [left, right, top, bottom])
	if shown.size.x < 60: _ok("never past the left or right side", left > -0.01 and right < 60.01)
	else: _ok("wider than the map: centred across it", absf((left + right) * 0.5 - 30.0) < 0.01, [left, right])
	_ok("never past the bottom", bottom < 32.01, bottom)
	_ok("sky above ground does show", top < -0.5, "%.1f tiles" % -top)
	_ok("everything on screen was painted, every frame", uncovered == 0, uncovered)
	_ok("the view never turned", _cam.global_rotation == 0.0 and absf(root.get_canvas_transform().get_rotation()) < 1e-6)
	print("furthest the ant got from the middle while crawling at full speed, away from the edges: %.2f tiles" % worst_lag)
	if steady_frames > 0: _ok("on %d frames of straight crawling the ant holds still on screen" % steady_frames, jitter < 0.75, "at most %.2f px between frames" % jitter)
	_driver.input = TickInput.new()
	for i in range(90): await process_frame
	shown = _shown()
	var off: Vector2 = _on_screen() - _middle()
	var inside: bool = shown.position.x > 0.01 and shown.end.x < 59.99 and shown.end.y < 31.99
	print("1.5 s after stopping the ant is (%.2f, %.2f) px from the middle%s" % [off.x, off.y, "" if inside else " (held at an edge of the map)"])
	# And over the surface, into all four corners.
	var size: Vector2 = _driver.world.surface.size
	_driver.world.go_out(_ant)
	_driver.world.surface.obstacles.clear()  # Nothing in the way to the corners.
	for i in range(30): await process_frame
	uncovered = 0
	var out_of_sight := 0
	var beyond := 0.0
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		_ant.position = (Vector2(8, 6) + corner * (size - Vector2(16, 12)))
		_driver.input = TickInput.new((corner * 2.0 - Vector2.ONE).normalized())
		for i in range(4 * fps):
			await process_frame
			shown = _shown()
			if i < 2 * fps: continue
			beyond = maxf(beyond, maxf(maxf(-shown.position.x, -shown.position.y), maxf(shown.end.x - size.x, shown.end.y - size.y)))
			var painted: Rect2 = _view._ground_renderer.cover_rect
			if not Rect2(painted.position / 32.0, painted.size / 32.0).encloses(shown): uncovered += 1
			if not shown.grow(0.03).has_point(_mine().pose.position): out_of_sight += 1
	_ok("on the surface the view stops at all four edges, with the ant in it", beyond < 0.01 and uncovered == 0 and out_of_sight == 0, [beyond, uncovered, out_of_sight])
	print("%d checks, %d failed" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)

func _mine():  # the player's ant as drawn: the last of its layer's
	for layer in _view._layers.values():
		for c in layer.get_children():
			if c is AntRenderer and layer.visible: return c._drawn[-1]
	return null
