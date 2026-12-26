# The view that tips over when the player's ant goes out and in: by touch, with nothing that jumps. args: out=<dir> for pictures of the way
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World; var ant: Ant
var places: Array[Vector2] = []; var shares: Array[float] = []
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func touch(pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func slide(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = pos; Input.parse_input_event(e)
# Where the player's ant is on the screen, in the design's pixels, and how far the view has tipped.
func note() -> void:
	var tile: float = view._tile_size
	var at: Vector2 = view._tipping.seen(view._tipping._at) * tile if view._tipping != null else view._driver.drawn_pose(ant).position * tile
	places.append(view.get_canvas_transform() * at); shares.append(view._tipping.share if view._tipping != null else -1.0)
func frames(n: int) -> void:
	for i in range(n): await process_frame; await RenderingServer.frame_post_draw; note()
func until(what: Callable, most: int) -> int:
	var n := 0
	while not what.call() and n < most: await frames(1); n += 1
	return n
func farthest() -> float:
	var most := 0.0
	for i in range(1, places.size()): most = maxf(most, places[i].distance_to(places[i - 1]))
	return most
func shot(name: String) -> void:
	if out != "": root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
# Whether just this scene is there, as if the view had never tipped.
func is_plain(scene_id: int) -> bool:
	for id in view._layers:
		var layer: Node2D = view._layers[id]
		if layer.visible != (id == scene_id) or layer.transform != Transform2D.IDENTITY or layer.z_index != 0 or view._ant_renderers[id].tipping != null: return false
		for shown in layer.get_children(): if shown.modulate.a != 1.0: return false
	return view._tipping == null and view._camera.tipping == null and not view._sky.visible
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await process_frame
	world = view._driver.world; world.raids().next_in = 1e9; ant = world.find_ant(world.possessed_id); var entrance: Entrance = world.surface.entrances[0]; var thumb := Vector2(420, 700)
	world._movement.place(ant, world.nest.terrain, Vector2(entrance.x + 0.4, 1.8)); await frames(4); view._camera.jump(); await frames(2); places.clear(); shares.clear()
	# Out, straight up
	touch(true, thumb); await frames(1); slide(thumb + Vector2(20, -200))
	await until(func(): return view._tipping != null, 200); ok(ant.scene_id == SceneSim.SceneId.SURFACE and view._layers[0].visible and view._layers[1].visible, "when it goes out both are to be seen", view._tipping != null)
	var began := places.size(); slide(thumb + Vector2(200, 0)); await frames(20); shot("out_a"); await frames(15); shot("out_b"); await until(func(): return view._tipping == null, 200)
	ok(absf((places.size() - began) / 60.0 - view.tip_time) < 0.1, "it takes as long as it should", (places.size() - began) / 60.0)
	ok(farthest() < 30.0, "the ant never jumps on the screen: at most so many pixels from frame to frame", farthest())
	var rises := true
	for i in range(began + 1, shares.size() - 1): rises = rises and shares[i] > shares[i - 1]
	ok(rises, "and the view tips one way only"); await frames(2); ok(is_plain(1), "then the nest is gone, and nothing is left of it")
	# In
	ant.position = entrance.place + Vector2(2.4, 0.2); ant.bearing = PI; ant.wanted_bearing = PI; places.clear(); shares.clear(); slide(thumb + Vector2(-200, -20)); await frames(2)
	await until(func(): return ant.scene_id == SceneSim.SceneId.NEST, 200); await frames(12); shot("in_a"); await frames(12); shot("in_b"); ok(view._tipping != null and view._tipping.share < 0.75, "in again it tips back", view._tipping.share if view._tipping != null else -1.0)
	# And out again before it is done
	var turned: float = view._tipping.share; world._movement.place(ant, world.nest.terrain, Vector2(entrance.x + 0.4, 0.4)); slide(thumb + Vector2(20, -200)); await frames(1); places.clear()
	await until(func(): return ant.scene_id == SceneSim.SceneId.SURFACE, 100); var from: float = view._tipping.share if view._tipping != null else -1.0; await frames(10)
	ok(from > 0.0 and from < turned and view._tipping.share > from, "whoever turns round halfway makes the view turn round halfway", [turned, from, view._tipping.share]); ok(farthest() < 30.0, "without a jump", farthest())
	# A pause
	view._driver.toggle_pause(); var stands: float = view._tipping.share; await frames(30); ok(view._tipping.share == stands, "in a pause it stands still", stands); view._driver.toggle_pause()
	await until(func(): return view._tipping == null, 200); touch(false, thumb); await frames(5); ok(is_plain(1), "and then only the surface is there")
	# Another ant, somewhere else
	var other: Ant = world.nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.WORKER)[0]; ant.is_steered = false; other.is_steered = true; world.possessed_id = other.id; ant = other; await until(func(): return view._shown_scene == 0, 30)
	ok(view._tipping == null and view._fade.color.a > 0.0 and is_plain(0), "to another ant in the nest it does not tip, but fades in", view._fade.color.a)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
