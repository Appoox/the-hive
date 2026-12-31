# Rain: clouds and wet ground, the rills at a gap in the wall, water in the nest, and a pause in all of it. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Nobody sees these frames, so nothing is drawn: that takes most of the time.
func seconds(n: float) -> void:
	RenderingServer.render_loop_enabled = false; var until := world.tick_count + n * 20
	while world.tick_count < until: await process_frame
	RenderingServer.render_loop_enabled = true; await frames(3)
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
# How the middle of the screen looks, but for the ant there: its mean colour.
func looks(area := Rect2(0.55, 0.55, 0.2, 0.2)) -> Color:
	await RenderingServer.frame_post_draw; var image := root.get_texture().get_image(); var size := Vector2(image.get_size()); var sum := Color(0, 0, 0, 0); var n := 0
	for y in range(int(area.position.y * size.y), int(area.end.y * size.y), 4):
		for x in range(int(area.position.x * size.x), int(area.end.x * size.x), 4): sum += image.get_pixel(x, y); n += 1
	return sum / n
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20)
	world = view._driver.world; world.raids().next_in = 1e9; world.daytime.hour = 0.2; var weather := world.weather(); var ant := world.find_ant(world.possessed_id); var entrance: Entrance = world.surface.entrances[0]; var layer: Node2D = view._layers[1]
	var rains := layer.get_children().filter(func(shown): return shown is RainRenderer)
	ant.entrance_id = 0; world.go_out(ant); ant.position = entrance.place + Vector2(2.4, 1.6); view._show_scene(1); await frames(20); var dry: Color = await looks()
	ok(rains.size() == 2 and not rains[0].visible and not rains[1].visible and view._colony_numbers._said[11] == 0.0, "when it is dry there is nothing of it")
	weather.next_in = 10.0; await seconds(0.3)
	ok(rains[1].visible and not rains[0].visible and view._colony_numbers._said[11] > 0.4 and not view._colony_numbers._said[12], "it clouds over, and the top says so", view._colony_numbers._said[11])
	weather.next_in = 0.01; await seconds(0.2); weather.left = 1e4; await seconds(14.0); var soaked: Color = await looks(); await shot("outside")
	ok(rains[0].visible and view._colony_numbers._said[12], "it rains"); ok(soaked.get_luminance() < dry.get_luminance() * 0.9, "and the ground gets dark", [dry.get_luminance(), soaked.get_luminance()])
	# A gap in the wall
	ok(weather.openings.size() >= 16 and Array(weather.openings).max() < 0.1, "a whole wall lets nothing in", Array(weather.openings).max()); var kept := world.nest.terrain.water.count
	for y in range(world.surface.earth.height):
		for x in range(world.surface.earth.width):
			var from := Vector2(x + 0.5, y + 0.5) / EarthField.CELLS_PER_TILE - entrance.place
			if absf(from.angle()) < PI / 3.0: world.surface.earth.heights[y * world.surface.earth.width + x] = 0.0
	view._ground_renderer._has_earth_moved = true; await seconds(3.0); await shot("gap")
	ok(weather.openings[0] > 0.9 and weather.openings[8] < 0.1 and world.nest.terrain.water.count > kept, "through a gap it runs in", [weather.open_shares[0], kept, world.nest.terrain.water.count])
	# In the nest
	world.surface.earth.heights.fill(0.0); await seconds(16.0); world.come_in(ant); world._movement.place(ant, world.nest.terrain, Vector2(entrance.x + 0.4, 2.2)); view._show_scene(0); await frames(20); var water: Node2D = view._layers[0].get_children().filter(func(shown): return shown is WaterRenderer)[0]
	await shot("shaft"); ok(water.visible and not world.nest.terrain.water.runs[0].is_empty() and world.nest.terrain.water.flows[0] > 5.0, "down the shaft it runs", world.nest.terrain.water.flows[0])
	# The middle of the lowest row of cells that are full.
	var wide := world.nest.terrain.width; var i := world.nest.terrain.water.cells.rfind(Water.FULL); i = floori((i + world.nest.terrain.water.cells.find(Water.FULL, floori(float(i) / wide) * wide)) / 2.0); var pool := world.nest.terrain.cell_centre(Vector2i(i % world.nest.terrain.width, floori(float(i) / world.nest.terrain.width)))
	world._movement.place(ant, world.nest.terrain, world.nest.floor_below(pool - Vector2(0.0, 0.3))); view._camera.jump(); await frames(12); await shot("pool")
	ok(ant.is_in_water and water._picture != null and water._shows >= 0, "into a pool, where the ant is in the water", world.nest.terrain.water.count)
	# A pause
	view._driver.toggle_pause(); await frames(3); var stands: float = water._seconds; var rain: float = view._rain_seconds; await frames(30); ok(water._seconds == stands and view._rain_seconds == rain, "in a pause all of it stands still"); view._driver.toggle_pause()
	weather.left = 0.1; await seconds(11.0); view._show_scene(1); await frames(2); ok(weather.rain == 0.0 and not rains[0].visible and world.nest.terrain.water.runs[0].is_empty(), "and then it stops, and nothing runs down any more")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
