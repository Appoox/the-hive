# Your colony and that of the rivals on one land, both left alone, with every scout and every raid noted. args: seed= minutes= and any number of the tuning file as section.key=value
extends SceneTree
func _initialize() -> void:
	var a := {"seed": 3.0, "minutes": 40.0}; for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = int(a["seed"])
	for s in OS.get_cmdline_user_args(): if "." in s.get_slice("=", 0): tuning[s.get_slice("=", 0).get_slice(".", 0)][s.get_slice("=", 0).get_slice(".", 1)] = float(s.get_slice("=", 1))
	var kin := Kin.begin(NestPlan.draw_up(int(a["seed"]), false, tuning["nest_plan"], true), tuning); var out := ""; var was := 0; var r := kin.rivals.raiding; var one := kin.worlds[0]; var began := 0; var larvae := 0; var food := 0.0; var taken := 0; var lost := [0, 0]; var filled := false; var raid_yours := 0; var raid_theirs := 0
	for i in range(int(a["minutes"] * 1200)):
		kin.tick(TickInput.away()); r = kin.rivals.raiding; var two := kin.rivals.world
		if r.stage != was:
			if r.stage == Raiding.Stage.GATHERS: out += "  %.1f min: scout home, reckons %.0f (you are %d, they %d), wants %s%s\n" % [i / 1200.0, r.reckoned, one.living_ants().size(), two.living_ants().size(), Raiding.Want.keys()[r.want], ", you are weak" if r.weak_for > 0 else ""]
			elif was == Raiding.Stage.SCOUT_RETURNS: out += "  %.1f min: scout home, reckons %.0f (you are %d, they %d), wants %s: they stay\n" % [i / 1200.0, r.reckoned, one.living_ants().size(), two.living_ants().size(), Raiding.Want.keys()[r.want]]
			elif r.stage == Raiding.Stage.NOTHING and was in [Raiding.Stage.SCOUT_GOES, Raiding.Stage.SCOUT_COUNTS]: out += "  %.1f min: scout driven off\n" % [i / 1200.0]
			elif r.stage == Raiding.Stage.RAIDS: began = i; larvae = one.colony.larvae.size(); food = one.colony.food; taken = kin.rivals.visits.taken[1]; lost = Array(kin.rivals.brawl.lost); raid_yours = one.living_ants().size(); raid_theirs = r._set_out + 1
			elif was == Raiding.Stage.RAIDS: out += "  %.1f min: RAID by %d for %d s: larvae %d -> %d, taken %d, fallen %d of yours and %d of theirs, queen %s\n" % [i / 1200.0, raid_theirs, (i - began) / 20, larvae, one.colony.larvae.size(), kin.rivals.visits.taken[1] - taken, kin.rivals.brawl.lost[0] - lost[0], kin.rivals.brawl.lost[1] - lost[1], "DEAD" if one.colony.is_queen_dead else "ok"]
			elif r.stage == Raiding.Stage.FILLS: out += "  %.1f min: one fills the hole\n" % [i / 1200.0]
			elif was == Raiding.Stage.MARCHES or was == Raiding.Stage.GATHERS: out += "" if r.stage == Raiding.Stage.MARCHES else "  %.1f min: called off\n" % [i / 1200.0]
			was = r.stage
		if (i + 1) % 12000 == 0: out += " MIN %d: %d ants (%d larvae, food %.0f) and %d (%d)\n" % [(i + 1) / 1200, one.living_ants().size(), one.colony.larvae.size(), one.colony.food, two.living_ants().size(), two.colony.larvae.size()]
		if one.colony.is_dead: out += "  DEAD\n"; break
	print("seed %d luck %.2f\n%s" % [a["seed"], kin.rivals.luck, out]); quit()
