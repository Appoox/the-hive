# The surface with its stones and twigs. args: out= name= at=all|stone|twig|small minute= seed=
extends SceneTree
var opts := {"out": "", "name": "x", "minute": "0", "seed": "", "at": "all"}
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	run()
func run() -> void:
	await process_frame
	var view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await process_frame
	var world: World = view._driver.world
	world.raids().next_in = 1e9  # No worms: it is about a colony that has grown.
	while world.tick_count < int(opts["minute"]) * 1200: world.tick(TickInput.away())
	var at: String = opts["at"]
	if at == "all":
		view._watch(true); view._show_scene(1); view._colony_overlay._panel.visible = false
	else:
		var best: Obstacle = null
		for o in world.surface.obstacles:
			if at == "twig" and o.kind == Obstacle.Kind.TWIG and (best == null or o.from.distance_to(o.to) < best.from.distance_to(best.to)): best = o
			if at == "stone" and o.kind == Obstacle.Kind.STONE and (best == null or absf(o.radius - 2.4) < absf(best.radius - 2.4)): best = o
			if at == "small" and o.kind == Obstacle.Kind.STONE and (best == null or o.radius < best.radius): best = o
		var mine := world.find_ant(world.possessed_id)
		if mine.scene_id == 0: world.go_out(mine)
		mine.position = best.beside((best.from + best.to) / 2.0 + Vector2(0.3, 1.0) * 0.1, 0.36); mine.bearing = best.away_from(mine.position).orthogonal().angle(); mine.wanted_bearing = mine.bearing; mine.carried = Ant.Carried.FOOD
		var i := 0
		for a in world.living_ants():
			if a != mine and a.caste == 0 and i < 5:
				if a.scene_id == 0: world.go_out(a)
				a.position = best.beside(best.from + Vector2.from_angle(1.2 + i * 1.1) * 0.1, 0.36 + 0.3 * (i % 2)); a.bearing = best.away_from(a.position).orthogonal().angle() + (PI if i % 2 else 0.0); a.wanted_bearing = a.bearing; i += 1
		view._driver.input = TickInput.new(); view._show_scene(1); view._driver.speed = 0
	for i in range(50): await process_frame
	print("%s: %d obstacles" % [at, world.surface.obstacles.size()])
	root.get_texture().get_image().save_png("%s/%s.png" % [opts["out"], opts["name"]]); quit()
