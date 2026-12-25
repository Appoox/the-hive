# How quickly does the colony answer a trail? One ant (the player's or one of the others) brings one crumb home at minute 0; who follows?
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(a.get_slice("=", 1))
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["surface"]["food_per_source"] = 1000; tuning["surface"]["food_per_source_far"] = 1000
	for steered in [true, false]:
		var out30 := 0; var out60 := 0; var out120 := 0; var got := 0; var first := []
		for s in range(8):
			tuning["sim"]["default_seed"] = s + 1
			var world := World.from_dict(map, tuning)
			world.colony.food = 1e5
			var ant := world.find_ant(world.possessed_id)
			world.go_out(ant)
			var src: SurfaceSim.FoodSource = world.surface.sources[0]
			for o in world.surface.sources: if absf(o.position.distance_to(world.surface.entrances[0].place) - 30.0) < absf(src.position.distance_to(world.surface.entrances[0].place) - 30.0): src = o
			ant.position = src.position; ant.carried = Ant.Carried.FOOD
			# Home by itself, but with the player's trail if it is steered.
			if steered: world._foraging.ai_trail_strength = world._foraging.player_trail_strength
			ant.state = Ant.State.RETURNING
			var home := false; var t0 := 0; var followers := {}; var f := -1
			for tick in range(6000):
				world.tick(TickInput.away())
				if not home and ant.carried == Ant.Carried.NOTHING: home = true; t0 = tick; world._foraging.ai_trail_strength = 0.0
				if home:
					ant.state = Ant.State.IDLE; ant.discouraged_left = 1e6
					for a in world.surface.ants: if not followers.has(a.id): followers[a.id] = tick - t0; if f < 0: f = (tick - t0) / 20
					if tick - t0 == 600: out30 += followers.size()
					if tick - t0 == 1200: out60 += followers.size()
					if tick - t0 == 2400: out120 += followers.size(); break
			for e in world.drain_events(): if e.type == SimEvent.Type.FOOD_DEPOSITED: got += 1
			first.append(f)
		print("%s crumb, 5 other workers at home: gone out after 30 s %.1f, 60 s %.1f, 120 s %.1f; crumbs they brought in 2 min %.1f; first left after %s s" % ["player's" if steered else "one ant's", out30 / 8.0, out60 / 8.0, out120 / 8.0, got / 8.0 - 1.0, first])
	quit()
