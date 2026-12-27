# How much is drawn per frame in each view of a grown colony. -- minute=N
extends SceneTree
func _initialize() -> void: run()
func run() -> void:
	await process_frame
	var view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true
	root.add_child(view)
	await process_frame
	var world: World = view._driver.world
	world.raids().next_in = 1e9  # No worms: it is about a colony that has grown.
	view._driver.speed = 0
	while world.tick_count < 35 * 1200: world.tick(TickInput.away())
	world.drain_events()  # Or all that has been stored in that time would fly to the heaps now, at once.
	view._driver.speed = 1
	print("%d ants, %d on the surface, %d crumbs out there, %d in store" % [world.living_ants().size(), world.surface.ants.size(), world.surface.crumbs_left(), world.colony.crumbs_stored()])
	for what in ["your ant in the nest", "your ant on the surface", "all of the nest", "all of the surface", "a young queen in the air"]:
		var ant := world.find_ant(world.possessed_id)
		view._watch(what.begins_with("all"))
		if what == "your ant in the nest":
			if ant.scene_id == 1: world.come_in(ant)
			world._movement.place(ant, world.nest.terrain, Vector2(26.5, 9.5))
		if what == "your ant on the surface":
			if ant.scene_id == 0: world.go_out(ant)
			ant.position = world.surface.entrances[0].place + Vector2(3, 1)
		if what.begins_with("a young"):
			world._send_young_queen(); var queen := world.swarming().offered(world); world.go_on_as(queen); queen.mated = 1.0; queen.altitude = Swarming.HIGH; queen.is_steered = true; queen.wing_strength = 1.0
			queen.position = world.surface.size / 2.0 + Vector2(12, 4); world.swarming().bird_in = 1e9; for i in range(60): await process_frame
		if what.begins_with("all"): view._show_scene(0 if what.ends_with("nest") else 1)
		view._driver.input = TickInput.new() if not what.begins_with("all") else TickInput.away()
		for i in range(8): await process_frame
		print("%-24s %5d draw calls, %6d objects, %.1f ms script+physics" % [what, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), 1000.0 * Performance.get_monitor(Performance.TIME_PROCESS)])
	quit()
