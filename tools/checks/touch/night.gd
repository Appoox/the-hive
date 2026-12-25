# Day and night on screen: the sun and the moon among the numbers, the sky over the nest, and the dark outside with the scents over it. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func picture() -> Image: await frames(2); return root.get_texture().get_image()
func shot(name: String) -> void: if out != "": (await picture()).save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
# How bright the picture is around a place on the screen, given as shares of it.
func brightness(image: Image, at: Vector2) -> float:
	var sum := 0.0; var middle := Vector2i(at * Vector2(image.get_size()))
	for y in range(-6, 7): for x in range(-6, 7): sum += image.get_pixelv(middle + Vector2i(x, y)).get_luminance()
	return sum / 169.0
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; world.raids().next_in = 1e9; world.colony.food = 900.0; world.daytime.length = 1e6; var ant := world.find_ant(world.possessed_id)
	world.daytime.hour = 0.5; put(ant, Vector2(30.4, 1.0)); view._camera.jump(); await frames(20); var day := brightness(await picture(), Vector2(0.75, 0.1)); await shot("nest_day")
	world.daytime.hour = 0.85; await frames(12); var night := brightness(await picture(), Vector2(0.75, 0.1)); ok(night < day * 0.35, "over the nest the sky gets dark", [snappedf(day, 0.01), snappedf(night, 0.01)]); await shot("nest_night")
	ant.is_steered = true; ant.entrance_id = 0; world.go_out(ant); var source: SurfaceSim.FoodSource = world.surface.sources[0]
	ant.position = world.surface.entrances[0].place + Vector2(7.0, 3.0); source.position = ant.position + Vector2(5.0, -1.5) ; source.crumbs = 200; world.surface.wind = PI; world.surface._wind_goal = PI
	for i in range(60): world.surface.forage_scent.lay(world.surface.entrances[0].place.lerp(source.position + Vector2(-2.0, 3.0), i / 59.0), 4.0)
	world.daytime.hour = 0.5; await frames(12); view._camera.jump(); await frames(20); var by_day := await picture(); await shot("out_day")
	world.daytime.hour = 0.85; await frames(20); var by_night := await picture(); await shot("out_night")
	ok(brightness(by_night, Vector2(0.9, 0.85)) < brightness(by_day, Vector2(0.9, 0.85)) * 0.4, "outside it is dark", [snappedf(brightness(by_day, Vector2(0.9, 0.85)), 0.01), snappedf(brightness(by_night, Vector2(0.9, 0.85)), 0.01)])
	ok(brightness(by_night, Vector2(0.53, 0.56)) > brightness(by_day, Vector2(0.53, 0.56)) * 0.7, "but not around your ant", snappedf(brightness(by_night, Vector2(0.53, 0.56)), 0.01))
	world.daytime.hour = 0.7; await frames(20); await shot("out_dusk")
	ok(view._colony_numbers._said[7] == true or world.daytime.way_across() > 0.98, "the numbers know the hour", view._colony_numbers._said.slice(7))
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
