# Plays a colony for some minutes and writes its file, as the app does when it is left. old_colony.sh runs this in an older version. args: seed= minutes= second=0|1
extends SceneTree
func _initialize() -> void:
	var a := {"seed": 5.0, "minutes": 14.0, "second": 0.0}
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = int(a["seed"])
	var world := World.from_dict(NestPlan.draw_up(int(a["seed"]), false, tuning["nest_plan"]), tuning); var kin := Kin.of(world, tuning)
	if a["second"] > 0: world.flown = 1  # A young queen is on her way already.
	for i in range(int(a["minutes"] * 1200)): kin.tick(TickInput.away())
	ColonyFile.write(kin); print("kept: ants ", kin.worlds.map(func(one): return one.living_ants().size()), " food ", kin.worlds.map(func(one): return one.colony.food)); quit()
