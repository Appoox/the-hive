# Your ant walks over a stone and over a twig by the thumb: how it tilts, how high it gets and how fast it is. args: out=<dir> for pictures: strips of frames. ants=1: with others on it
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var many := false; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
# Walks over it, straight through its middle. Returns [height, pitch, speed over the ground] in ever so many places, by how far it is from the middle.
func over(o: Obstacle, way: Vector2, name: String, pictures: int, half: Vector2i) -> Array:
	var ant := world.find_ant(world.possessed_id); var middle := (o.from + o.to) / 2.0; var far := o.radius + 1.0; var seen := []
	ant.position = middle - way * far; ant.bearing = way.angle(); ant.wanted_bearing = ant.bearing; ant.carried = Ant.Carried.NOTHING; view._camera.jump(); view._driver.speed = 1; await frames(12)
	var all: Image = null; var n := 0; half = Vector2i(Vector2(half) * root.size.y / 810.0)
	while (ant.position - middle).dot(way) < far and seen.size() < 2000:
		view._driver.input = TickInput.new(way); var before := ant.position; var tick := world.tick_count; await process_frame
		if world.tick_count == tick: continue
		var footing := Footing.on(world.surface, ant.position, ant.bearing, view.ant_length_tiles); var at := (ant.position - middle).dot(way)
		seen.append([at, footing.height, footing.pitch, before.distance_to(ant.position) * 20.0 / (world.tick_count - tick), footing.shadow.length()])
		if out != "" and at >= -far + 2.0 * far * (n + 0.5) / pictures and n < pictures:
			await RenderingServer.frame_post_draw; var image := root.get_texture().get_image(); var c := Vector2i(root.get_final_transform() * view.get_canvas_transform() * (view._driver.drawn_pose(ant).position * view._tile_size))
			if all == null: all = Image.create(half.x * 2 * pictures, half.y * 2, false, image.get_format())
			all.blit_rect(image, Rect2i(c - half, half * 2), Vector2i(half.x * 2 * n, 0)); n += 1
	view._driver.input = TickInput.new()
	if all != null: all.save_png("%s/%s.png" % [out, name])
	return seen
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.trim_prefix("out=")
		if a == "ants=1": many = true
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20)
	world = view._driver.world; world.raids().next_in = 1e9; var mine := world.find_ant(world.possessed_id); world.go_out(mine); view._show_scene(1); await frames(20)
	var stone: Obstacle = null; var twig: Obstacle = null
	for o in world.surface.obstacles:
		if o.kind == Obstacle.Kind.STONE and (stone == null or absf(o.radius - 2.2) < absf(stone.radius - 2.2)): stone = o
		if o.kind == Obstacle.Kind.TWIG and twig == null: twig = o
	var full := world.movement().crawl_speed
	var s: Array = await over(stone, (stone.to - stone.from).orthogonal().normalized() if stone.from != stone.to else Vector2(1.0, 0.25).normalized(), "stone", 9, Vector2i(105, 105))
	var up := s.filter(func(x): return x[2] > 0.5); var top := s.filter(func(x): return absf(x[0]) < stone.radius * 0.2); var down := s.filter(func(x): return x[2] < -0.5)
	var mean := func(rows: Array) -> float: return rows.reduce(func(sum, x): return sum + x[3], 0.0) / maxi(rows.size(), 1)
	ok(up.size() > 2 and down.size() > 2 and s.map(func(x): return x[1]).max() > stone.radius * 0.4, "it tilts up, gets to the top and tilts down", [stone.radius, s.map(func(x): return snappedf(x[1], 0.01)).max()])
	ok(mean.call(top) > full * 0.9 and mean.call(up) < full * 0.65 and mean.call(down) > mean.call(up) * 1.15, "slow on the way up, at full speed on top, and faster down than up", [mean.call(up), mean.call(top), mean.call(down), full])
	var t: Array = await over(twig, (twig.to - twig.from).orthogonal().normalized(), "twig", 9, Vector2i(105, 105))
	ok(t.map(func(x): return x[2]).max() > 0.3 and t.map(func(x): return x[2]).min() < -0.3, "it rocks over a twig", [snappedf(t.map(func(x): return x[2]).max(), 0.01), snappedf(t.map(func(x): return x[2]).min(), 0.01)])
	ok(t.map(func(x): return x[4]).max() > t[0][4] * 1.15, "and from up there its shadow falls further", [t[0][4], t.map(func(x): return x[4]).max()])
	if out != "":
		# Along the flank, and several at once.
		var i := 0
		for a in world.living_ants():
			if a.scene_id == 0: world.go_out(a)
			var way := Vector2.from_angle(0.5 + i * 0.78); a.position = stone.to + way * stone.radius * [0.75, 0.5, 0.9, 0.25][i % 4]; a.bearing = way.orthogonal().angle() + (PI if i % 2 else 0.4); a.wanted_bearing = a.bearing; a.carried = Ant.Carried.FOOD if i % 3 == 1 else Ant.Carried.NOTHING; i += 1
		var until := world.tick_count + 2
		while world.tick_count < until: await process_frame
		view._driver.speed = 0; await frames(8); view._camera.jump(); await frames(30); root.get_texture().get_image().save_png("%s/many.png" % out)
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
