# Plays a colony for some minutes and writes its file, as the app does when it is left. old_colony.sh runs this in an older version. args: seed= minutes= second=0|1
extends SceneTree
func _initialize() -> void:
	var a := {"seed": 5.0, "minutes": 14.0, "second": 0.0}
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = int(a["seed"])
	# Versions before 0.13 knew nothing of gardens, and this has to run in those as well.
	var plan: GDScript = load("res://sim/nest_plan.gd"); var wants := [int(a["seed"]), false, tuning["nest_plan"]]
	for method in plan.get_script_method_list(): if method["name"] == "draw_up" and method["args"].size() > 3: wants.append(true)
	var nest_map: Dictionary = plan.callv("draw_up", wants); var family: GDScript = load("res://sim/kin.gd")
	# Since 0.11.4 a game begins with rivals. Older versions do not know of that.
	var has_rivals: bool = family.get_script_method_list().any(func(method: Dictionary) -> bool: return method["name"] == "begin")
	var kin: Kin = family.call("begin", nest_map, tuning) if has_rivals else Kin.of(World.from_dict(nest_map, tuning), tuning)
	if a["second"] > 0: kin.worlds[0].flown = 1  # A young queen is on her way already.
	for i in range(int(a["minutes"] * 1200)): kin.tick(TickInput.away())
	ColonyFile.write(kin); print("kept", " with rivals" if has_rivals else "", ": ants ", (kin.worlds + (kin.nests if "nests" in kin else [])).map(func(one): return one.living_ants().size()), " food ", kin.worlds.map(func(one): return one.colony.food)); quit()
