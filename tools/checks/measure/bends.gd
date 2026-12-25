# Of 60 followers, how many get to the food in time, on several layouts and seeds, with the shipped values.
# The trail is laid by carriers of the colony (kind=ants) or by one steered ant that goes round in its own way (kind=player).
extends SceneTree
var tuning: Dictionary; var movement: Movement; var foraging: Foraging; var hauling: Hauling
func _init() -> void:
	tuning = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var seeds := 6; var kind := "ants"
	for a in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		if k == "seeds": seeds = int(v)
		elif k == "kind": kind = v
		elif k.contains("."): tuning[k.get_slice(".", 0)][k.get_slice(".", 1)] = float(v)
	movement = Movement.from_dict(tuning["movement"], tuning["terrain"]); foraging = Foraging.from_dict(tuning["foraging"], tuning["pheromone"]); hauling = Hauling.from_dict(tuning["nestwork"], tuning["terrain"])
	var T := Obstacle.Kind.TWIG; var O := Obstacle.Kind.STONE
	var layouts := {"open": [], "twig across": [Obstacle.new(T, Vector2(76, 35), Vector2(76, 46), 0.35)], "twig, near its end": [Obstacle.new(T, Vector2(76, 39), Vector2(76, 53), 0.35)],
		"twig aslant": [Obstacle.new(T, Vector2(70, 36), Vector2(82, 45), 0.35)], "large stone": [Obstacle.new(O, Vector2(75, 40.5), Vector2(75, 40.5), 3.8)], "small stone": [Obstacle.new(O, Vector2(75, 40.2), Vector2(75, 40.2), 1.2)],
		"two": [Obstacle.new(O, Vector2(69, 39.5), Vector2(69, 39.5), 2.2), Obstacle.new(T, Vector2(80, 36), Vector2(80, 48), 0.35)]}
	var line := " ".join(OS.get_cmdline_user_args()).rpad(34)
	for name in layouts:
		var in_time := [0.0, 0.0, 0.0]
		for s in range(seeds):
			var got := one(layouts[name], 100 + s, kind)
			for i in range(3): in_time[i] += got[i] * 100.0 / 60.0 / seeds
		line += "| %s %d %d %d " % [name, in_time[0], in_time[1], in_time[2]]
	print(line); quit()
func one(things: Array, seed_: int, kind: String) -> Array:
	var rng := Rng.new(seed_)
	var entrance := Entrance.new(0, 10.0); entrance.radius = 0.8
	var surface := SurfaceSim.from_dict(tuning["surface"].merged({"stone_count": 0, "twig_count": 0}, true), [entrance], rng)
	surface.forage_scent = PheromoneField.from_dict(Vector2i(120, 80), PackedByteArray(), tuning["pheromone"])
	for t in things: surface.obstacles.append(t)
	for i in range(things.size()): surface._note_tiles(i)
	for s in surface.sources: s.crumbs = 0
	surface.sources[0].position = Vector2(90, 40)
	var dt := 0.05
	if kind == "ants":
		# Two carriers a second for 20 seconds, as on a busy trail.
		for i in range(400):
			if i % 10 == 0:
				var a := Ant.new(i); a.state = Ant.State.RETURNING; a.carried = Ant.Carried.FOOD; a.position = Vector2(90, 40.0 + rng.float_between(-1, 1)); a.bearing = PI; surface.ants.append(a)
			for a in surface.update_ants(movement, foraging, hauling, dt, rng, []): surface.ants.erase(a)
			surface.forage_scent.update(dt)
	else:
		# One steered ant: home, but past whatever is in the way with some room, as people do.
		var a := Ant.new(0); a.is_steered = true; a.carried = Ant.Carried.FOOD; a.position = Vector2(90, 40); a.bearing = PI; surface.ants = [a]
		var goals: Array[Vector2] = []
		for t in things: 
			var end: Vector2 = t.from if t.from.y < t.to.y else t.to
			goals.append(Vector2(end.x, end.y - t.radius - 0.9))
		goals.sort_custom(func(p, q): return p.x > q.x); goals.append(entrance.place)
		for i in range(1000):
			if goals.size() > 1 and a.position.distance_to(goals[0]) < 1.0: goals.pop_front()
			a.move_intent = (goals[0] - a.position).normalized()
			var home := surface.update_ants(movement, foraging, hauling, dt, rng, []); surface.forage_scent.update(dt)
			if not home.is_empty(): break
	surface.ants = []
	surface.sources[0].crumbs = 10000
	for i in range(60):
		var a := Ant.new(i); a.state = Ant.State.FORAGING; surface.ants.append(a); foraging.set_out(a, surface, rng); a.search_left = 1e6
	var got := []
	for i in range(600):
		for a in surface.update_ants(movement, foraging, hauling, dt, rng, []): surface.ants.erase(a)
		for a in surface.ants.duplicate(): if a.state == Ant.State.RETURNING: surface.ants.erase(a)
		if i % 20 == 0: surface.forage_scent.update(dt * 20)
		if i in [199, 339, 599]: got.append(10000 - surface.sources[0].crumbs)
	return got
