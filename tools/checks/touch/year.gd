# The four seasons: what the sign at the top says, and that the ground looks different in each. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func seconds(n: float) -> void:
	RenderingServer.render_loop_enabled = false; var until := world.tick_count + n * 20
	while world.tick_count < until: await process_frame
	RenderingServer.render_loop_enabled = true; await frames(3)
func looks(area := Rect2(0.05, 0.55, 0.3, 0.35)) -> Color:
	await RenderingServer.frame_post_draw; var image := root.get_texture().get_image(); var size := Vector2(image.get_size()); var sum := Color(0, 0, 0, 0); var n := 0
	for y in range(int(area.position.y * size.y), int(area.end.y * size.y), 4):
		for x in range(int(area.position.x * size.x), int(area.end.x * size.x), 4): sum += image.get_pixel(x, y); n += 1
	return sum / n
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; var ant := world.find_ant(world.possessed_id); var place := world.surface.entrances[0].place + Vector2(-8.0, 5.0)
	ant.entrance_id = 0; world.go_out(ant); ant.position = place; view._show_scene(1); var seen: Array[Color] = []
	for season in range(4):
		world.daytime.days = season; world.daytime.hour = 0.4; world.seasons().snow = 1.0 if season == 3 else 0.0; ant.position = place; ant.reserve = ant.full_reserve; await frames(6); view._camera.jump(); await frames(3); seen.append(await looks()); await shot("season_%d" % season)
		ok(view._colony_numbers._said[13] == season and view._colony_numbers._said[14] == (season == 3), "the sign says which season it is", season)
	ok(seen[1].r / seen[1].g > seen[0].r / seen[0].g + 0.05, "summer is yellower than spring", [seen[0], seen[1]]); ok(seen[2].r / seen[2].g > seen[0].r / seen[0].g + 0.12 and seen[2].r > seen[2].g * 0.97, "autumn is brown", [seen[2], seen[0]]); ok(seen[3].get_luminance() > 0.75, "and winter white", seen[3].get_luminance())
	# Snow that falls, and melts
	world.weather().next_in = 0.01; await seconds(0.3); world.weather().left = 1e4; await seconds(6.0); var drops: Node2D = view._layers[1].get_children().filter(func(shown): return shown is RainRenderer and shown.are_drops)[0]
	ok(drops.visible and world.weather().snows and drops._rain.get_shader_parameter("snows") and world.weather().wet == 0.0, "flakes fall, and nothing gets wet"); await shot("flakes"); world.weather().left = 0.1; await seconds(6.0)
	world.daytime.days = 4; world.daytime.hour = 0.2; await seconds(35.0); ok(world.seasons().snow > 0.0 and world.seasons().snow < 0.7 and world.weather().wet > 0.2, "in spring it melts, and the ground gets wet", [world.seasons().snow, world.weather().wet]); await shot("melting")
	world.come_in(ant); view._show_scene(0); await frames(3); ok(view._terrain_renderer._material.get_shader_parameter("snow") > 0.0, "it lies on top of the nest as well")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
