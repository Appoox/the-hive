# Whether everything outside is there when your ant has gone into the nest and turned round at once, while the view was still tipping over: the same picture as when
# all of it is drawn anew. Until v0.11 roofs, stones and twigs were gone for some seconds then. args: out=<dir> for both pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# One frame that is really drawn, as on a phone: only then the engine works out what each picture covers.
func drawn() -> void: RenderingServer.render_loop_enabled = true; await process_frame; await process_frame; RenderingServer.render_loop_enabled = false
func picture(name: String) -> Image:
	RenderingServer.render_loop_enabled = true; await frames(3); var image := root.get_texture().get_image(); RenderingServer.render_loop_enabled = false
	if out != "": image.save_png("%s/%s.png" % [out, name])
	return image
# How many of a thousand places in the two pictures are different.
func differs(a: Image, b: Image) -> float:
	var n := 0; var wrong := 0
	for y in range(40, a.get_height() - 4, 7):
		for x in range(4, a.get_width() - 4, 7):
			var p := a.get_pixel(x, y); var q := b.get_pixel(x, y); n += 1; wrong += 1 if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.12 else 0
	return 1000.0 * wrong / n
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame; RenderingServer.render_loop_enabled = false
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; var entrance := world.surface.entrances[0]; var ant := world.find_ant(world.possessed_id); ant.is_steered = true
	# A hill with a roof and stones, a stone and a twig beside it.
	for i in range(Roof.PIECES): world.roof().lay(entrance, i, Roof.Of.NEEDLES, world.surface)
	for i in range(14): world.surface.earth.lay_stones(entrance.place + Vector2.from_angle(i) * 2.2)
	if not world.surface.obstacles.is_empty(): var stone := world.surface.obstacles[0]; var by := entrance.place + Vector2(4.2, -0.6) - stone.from; stone.from += by; stone.to += by
	# A waste heap and some food as well, which are higher than wide while the view tips over.
	world.waste().tidiers = 0.0; world.weather().next_in = 1e9; for i in range(6): world.waste().add(Waste.Of.BAD_FOOD if i % 2 == 0 else Waste.Of.SPROUT, world.surface, entrance.place + Vector2(-3.4 + 0.3 * i, 1.6), Crumb.Kind.NUT)
	var source := SurfaceSim.FoodSource.new(); source.position = entrance.place + Vector2(-3.6, -1.2); source.crumbs = 14; source.full = 14; source.kind = Crumb.Kind.NUT; world.surface.sources.append(source); world._foraging.scout_chance = 0.0; view._food_smell_renderer.visible = false  # That moves all the time.
	world.go_out(ant); view._watch(false); await frames(30); view._driver.speed = 0; view._stop_tipping(); view._show_scene(SceneSim.SceneId.SURFACE); view._driver.speed = 1; await frames(150)
	ant.position = entrance.place + Vector2(2.4, 0.6); ant.entrance_id = 0; await frames(90); view._roof_renderer.queue_redraw(); await drawn()
	# The roof is drawn anew every few seconds. That would hide it if it had been missing until then, so this clock stands still.
	view._roof_renderer._wait = 1e9; var redrawn: Array[int] = [0]; view._roof_renderer.draw.connect(func() -> void: redrawn[0] += 1)
	world.come_in(ant); view._driver.input = TickInput.new(Vector2.DOWN); await frames(6); await drawn(); await frames(4); ok(view._tipping != null and ant.scene_id == SceneSim.SceneId.NEST, "on the way in the view tips over")
	source.crumbs -= 1; await frames(2); await drawn()  # Somebody takes some of it just now.
	view._driver.input = TickInput.new(Vector2.UP)
	for i in range(400):
		await process_frame
		if i % 12 == 0: await drawn()
		if ant.scene_id == SceneSim.SceneId.SURFACE: break
	view._driver.input = TickInput.new()
	for i in range(200):
		await process_frame
		if i % 12 == 0: await drawn()
		if view._tipping == null: break
	ok(ant.scene_id == SceneSim.SceneId.SURFACE and view._tipping == null, "and out again"); view._driver.speed = 0; view._camera.is_following = false  # Nothing may jump here: that would draw everything anew, and hide what is missing.
	var before := await picture("right_after"); for shown: CanvasItem in view._layers[SceneSim.SceneId.SURFACE].get_children(): shown.queue_redraw()
	ok(redrawn[0] == 0, "with a roof that has not been drawn anew on the way", redrawn[0]); await drawn(); var after := await picture("drawn_anew"); var wrong := differs(before, after); ok(wrong < 4.0, "nothing outside is missing: so many of 1000 places differ", snappedf(wrong, 0.1))
	# And into the nest for good. The heap in a store looks the same as when it is drawn anew: until v0.11.3 it had spikes for up to a second and a half.
	var heaps: ColonyRenderer = view._colony_renderer; world.colony.food = 1200.0; view._camera.is_following = true; view._driver.speed = 1; await frames(60); heaps._looks_again_in = 1e9
	world.come_in(ant); view._driver.input = TickInput.new(Vector2.DOWN); var is_seen := false
	for i in range(400):
		await process_frame
		# Once on the way it is drawn, as when somebody takes a crumb just then.
		if not is_seen and view._tipping != null and FoodPictures.flatness_of(heaps) > 0.1 and FoodPictures.flatness_of(heaps) < 0.6: is_seen = true; heaps.queue_redraw(); await drawn()
		if ant.scene_id == SceneSim.SceneId.NEST and view._tipping == null: break
	ok(ant.scene_id == SceneSim.SceneId.NEST and view._tipping == null, "in the nest"); ok(is_seen, "the heap was drawn on the way"); view._driver.speed = 0; view._driver.input = TickInput.new(); view._camera.is_following = false
	view._camera.position = (world.nest.stores[0].place + Vector2(0.0, -1.2)) * view._tile_renderer.tile_render_size if "_tile_renderer" in view else world.nest.stores[0].place * 32.0; await frames(2)
	before = await picture("heap_right_after"); heaps.queue_redraw(); await drawn(); after = await picture("heap_drawn_anew"); wrong = differs(before, after); ok(wrong < 4.0, "the heap in the store is no taller than otherwise: so many of 1000 places differ", snappedf(wrong, 0.1))
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
