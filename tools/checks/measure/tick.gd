# What a tick costs in a living colony with many ants, by what they do. args: ants= foods=0 seed=
extends SceneTree
func _initialize() -> void:
	var a := {"ants": 50.0, "foods": 1.0, "seed": 1.0, "minutes": 4.0}; var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	tuning["colony"].merge({"starting_ants": int(a["ants"]), "starting_soldiers": int(a["ants"] / 5), "starting_food": 1500, "starting_larvae": 6}, true); tuning["sim"]["default_seed"] = int(a["seed"]); tuning["worm"]["first_arrival"] = 1e9
	if a["foods"] == 0 and tuning.has("foods"): tuning.erase("foods")
	var world := World.from_dict(NestPlan.draw_up(int(a["seed"]), false, tuning["nest_plan"], true), tuning); var times: Array[float] = []; var out := 0.0; var pulling := 0.0
	for i in range(int(a["minutes"] * 1200)):
		var t := Time.get_ticks_usec(); world.tick(TickInput.away()); times.append((Time.get_ticks_usec() - t) / 1000.0); world.drain_events()
		out += world.surface.ants.size(); if a["foods"] > 0 and "insects" in world.surface: for x in world.surface.ants: pulling += 1 if x.state == 13 else 0
	var n := times.size(); var sum := 0.0
	for t in times: sum += t
	times.sort(); print("%d ants, foods %d: mean %.2f ms, median %.2f, 95%% under %.2f, 99%% under %.2f, most %.1f | outside %.1f, pulling %.1f, ants at the end %d" % [a["ants"], a["foods"], sum / n, times[n / 2], times[int(n * 0.95)], times[int(n * 0.99)], times[-1], out / n, pulling / n, world.living_ants().size()]); quit()
