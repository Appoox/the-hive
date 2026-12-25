# How well do ants follow a trail? Section.key=value changes a number.
extends SceneTree
var tuning: Dictionary
func _init() -> void:
	tuning = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var changes := ""
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(a.get_slice("=", 1)); changes += a + " "
	print("== ", changes if changes != "" else "as in tuning.json")
	var line := "  one trail of 40 tiles, share that gets to the food within 40 s:"
	for strength in [0.0, 1.0, 2.0, 5.0, 10.0, 30.0]:
		line += "  %d:" % strength
		for age in ([10, 180] if strength > 0.0 else [10]): line += " %.0f%%" % (100.0 * follow([[0.35, strength]], age)[0])
	print(line, "   (after 10 s and after 180 s)")
	line = "  two trails 70 degrees apart, share of those that got anywhere:"
	for pair in [[1.0, 1.0], [2.0, 1.0], [5.0, 1.0], [5.0, 3.0], [20.0, 5.0], [20.0, 15.0]]:
		var got := follow([[0.35, pair[0]], [0.35 + 1.22, pair[1]]], 30)
		line += "  %d:%d %.0f/%.0f%%" % [pair[0], pair[1], 100.0 * got[0] / maxf(got[0] + got[1], 1e-6), 100.0 * got[1] / maxf(got[0] + got[1], 1e-6)]
	print(line)
	quit()
func follow(trails: Array, age: float) -> Array:
	var rng := Rng.new(5)
	var t := tuning.duplicate(true)
	t["surface"]["food_source_count"] = trails.size(); t["surface"]["food_per_source"] = 100000; t["surface"]["food_per_source_far"] = 100000; t["surface"]["stone_count"] = 0; t["surface"]["twig_count"] = 0
	t["pheromone"]["ai_trail_strength"] = 0.0
	var movement := Movement.from_dict(t["movement"], t["terrain"])
	var foraging := Foraging.from_dict(t["foraging"], t["pheromone"])
	var door := Entrance.new(0, 29.8); door.radius = 0.65; var surface := SurfaceSim.from_dict(t["surface"], [door], rng)
	surface.forage_scent = PheromoneField.from_dict(Vector2i(surface.size), PackedByteArray(), t["pheromone"])
	for i in range(trails.size()):
		var way := Vector2.from_angle(trails[i][0])
		surface.sources[i].position = surface.entrances[0].place + way * 40.0
		for step in range(int(39.0 / 0.14)):
			surface.forage_scent.lay(surface.sources[i].position - way * (1.0 + step * 0.14), trails[i][1] * 0.14)
	for i in range(int(age / 0.05)): surface.forage_scent.update(0.05)
	var got := []; got.resize(trails.size()); got.fill(0.0)
	var n := 300
	for i in range(n):
		var ant := Ant.new(i); ant.state = Ant.State.FORAGING; foraging.set_out(ant, surface, rng); surface.add_ant(ant)
	var hauling := Hauling.from_dict(t["nestwork"], t["terrain"])
	for i in range(700):
		for home in surface.update_ants(movement, foraging, Hauling.from_dict(t["nestwork"], t["terrain"]) if i == 0 else hauling, 0.05, rng, []): surface.ants.erase(home)
	for i in range(trails.size()): got[i] = (100000 - surface.sources[i].crumbs) / float(n)
	return got
