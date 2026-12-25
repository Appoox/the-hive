# Pictures of a grown colony. args: out= name= what=nest|surface|stone|dig minute= seed=
extends SceneTree
var opts := {"out": "", "name": "x", "what": "nest", "minute": "36", "seed": "3"}
var gap := 0.0; var side := 0
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	run()
func steer(world: World, ant: Ant, entrance: Entrance, food: Vector2) -> TickInput:
	if ant.scene_id == 0:
		var field: DistanceField = world.nest.way_in if ant.carried == 1 else entrance.way
		if ant.crossing or ant.segment_index < 0 or field.way_from(ant.square, ant.segment_index) != DistanceField.Way.HERE:
			ant.facing_gap_time = gap; var before := NestSim.nose_of(ant)
			world._movement.follow(ant, world.nest.terrain, field, 0.05); gap = ant.facing_gap_time
			world._foraging.lay_trail(ant, world.nest, NestSim.nose_of(ant), before.distance_to(NestSim.nose_of(ant)))
			return TickInput.new()
		if ant.carried == 1: return TickInput.new()
		var out := Vector2(-ant.normal.y, ant.normal.x)
		return TickInput.new(out if Surface.next_segment(world.nest.terrain, ant.square, Surface.segments_in(world.nest.terrain, ant.square)[ant.segment_index], true).is_empty() else -out)
	var way := ((entrance.place if ant.carried == 1 else food) - ant.position).normalized()
	var o := world.surface.obstacle_near(ant.position)
	if o != null and o.distance_to(ant.position) < 1.1 and way.dot(o.away_from(ant.position)) < 0.0:
		var away := o.away_from(ant.position); var along := away.orthogonal()
		if side == 0: side = 1 if along.dot(way) >= 0.0 else -1
		way = (along * side + away * (0.8 - o.distance_to(ant.position))).normalized()
	else: side = 0
	return TickInput.new(way)
func run() -> void:
	await process_frame
	var view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await process_frame
	var world: World = view._driver.world; view._driver.speed = 0; var nest := world.nest; var what: String = opts["what"]
	world.raids().next_in = 1e9  # Left alone for so long, a colony may not live through the worms.
	while world.tick_count < int(opts["minute"]) * 1200: world.tick(TickInput.away())
	# An entrance the player has dug: on from the end of the topmost chamber on the right.
	var top: Digging.Chamber = null
	for c in nest.layout.chambers: if c.side == 1 and (top == null or c.floor_y < top.floor_y): top = c
	var path := [Vector2(top.far_end - 0.6, top.floor_y - 0.8), Vector2(top.far_end + 4.5, top.floor_y - 1.0), Vector2(top.far_end + 7.5, top.floor_y - 2.6), Vector2(top.far_end + 9.0, -0.6)]
	for i in range(3):
		var n := int(path[i].distance_to(path[i + 1]) / 0.2)
		for k in range(n + 1): nest.terrain.apply_bite(path[i].lerp(path[i + 1], k / float(n)), 0.65, 1e9)
	for i in range(20): world.tick(TickInput.away())
	# It fetches three crumbs from a find on that side, and some of the others follow.
	var ant := world.find_ant(world.possessed_id); ant.state = Ant.State.IDLE; ant.carried = 0
	if ant.scene_id == 1: world.come_in(ant)
	var door: Entrance = nest.entrances[-1]; var best: SurfaceSim.FoodSource = null
	for s in world.surface.sources: if s.crumbs > 25 and (best == null or s.position.distance_to(door.place) < best.position.distance_to(door.place)): best = s
	var done := 0
	for i in range(4000):
		var had := ant.carried
		# Crumbs are taken up and stored with the button.
		var input := steer(world, ant, door, best.position); var deed := world.deed()
		input.act = i % 4 == 0 and (deed == Handling.Deed.STORE_FOOD or (deed == Handling.Deed.TAKE_FOOD and ant.scene_id == 1))
		world.tick(input)
		if had == 1 and ant.carried == 0: done += 1
		if done == 3: break
	for i in range(700): world.tick(TickInput.away())
	print("%d ants, room for %d, %d entrances, %d outside, find at %s with %d crumbs, door %s" % [world.living_ants().size(), world.room(), nest.entrances.size(), world.surface.ants.size(), best.position, best.crumbs, door.place])
	view._terrain_renderer.rebuild()
	if what in ["nest", "surface"]:
		view._show_scene(0); view._watch(true); if what == "surface": view._colony_overlay._choose_scene()
		view._colony_overlay._panel.visible = false
	elif what == "stone":
		# Where the way to the find comes close to a stone or a twig.
		if ant.scene_id == 0: world.go_out(ant)
		var near: Obstacle = null; var place := best.position
		for k in range(200):
			var p: Vector2 = door.place.lerp(best.position, k / 199.0)
			for o in world.surface.obstacles: if near == null or o.distance_to(p) < near.distance_to(place): near = o; place = p
		place = near.beside(place, 0.36)
		ant.position = place; var along := near.away_from(place).orthogonal(); ant.bearing = (along if along.dot(best.position - door.place) > 0 else -along).angle(); ant.wanted_bearing = ant.bearing; ant.carried = 0
		view._show_scene(1); view._driver.input = TickInput.new()
	else:
		var digger: Ant = null
		for i in range(30000):
			world.tick(TickInput.away())
			for a in nest.ants: if a.digging: digger = a
			if digger != null and nest.terrain.dig_progress_at(nest.terrain.cell_at(digger.bite_centre)) > 0.5: break
			digger = null
		if ant.scene_id == 1: world.come_in(ant)
		ant.carried = 0; ant.state = Ant.State.IDLE
		var way: Vector2 = nest.bites[0].direction
		world._movement.place(ant, nest.terrain, digger.position - way * 2.3 + Vector2(0, 0.5)); ant.facing_sign = 1 if way.x > 0 else -1; ant.heading = 0.0 if way.x > 0 else PI
		view._terrain_renderer.rebuild(); view._show_scene(0); view._driver.input = TickInput.new()
	view._fade.color.a = 0.0; view._driver.speed = 1
	for i in range(40): await process_frame
	for o in view._scent_overlays: o._look()
	for i in range(8): await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [opts["out"], opts["name"]]); quit()
