# One raid of the rivals many times over, each in another nest: what it costs both. args: yw= and ys= (workers and soldiers of yours at home) w= and s= (theirs that come) n= (how many times) log=1 (second by second) and section.key=value
extends SceneTree
var kin: Kin; var yours: World; var theirs: World; var r: Raiding
func make(world: World, workers: int, soldiers: int) -> void:
	for scene in world.scenes: scene.ants = [] as Array[Ant]
	var places := [world.nest.granary, world.nest.nursery]
	for i in range(workers + soldiers):
		var one := world._add_colony_ant(Ant.Caste.WORKER if i < workers else Ant.Caste.SOLDIER, places[i % places.size()] + Vector2(-2.0 + (i % 8) * 0.5, 0.0)); one.age = one.life * 0.2
	kin.rivals.introduce([yours] as Array[World])
func _initialize() -> void:
	var o := {"yw": 12, "ys": 4, "w": 5, "s": 4, "n": 6, "log": 0}; for a in OS.get_cmdline_user_args(): if not "." in a.get_slice("=", 0): o[a.get_slice("=", 0)] = int(a.get_slice("=", 1))
	var sum := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]; var each := []
	for time in range(o["n"]):
		var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
		for a in OS.get_cmdline_user_args(): if "." in a.get_slice("=", 0): tuning[a.get_slice("=", 0).get_slice(".", 0)][a.get_slice("=", 0).get_slice(".", 1)] = float(a.get_slice("=", 1))
		for section in ["waste", "paving", "roof", "resin", "aphids", "litter"]: tuning.erase(section)
		tuning["worm"]["first_arrival"] = 1e9; tuning["thieves"]["first_arrival"] = 1e9; tuning["foraging"]["scout_chance"] = 0.0; tuning["weather"]["first_rain"] = 1e9; tuning["nestwork"]["dig_chance"] = 0.0; tuning["raiding"]["fills_chance"] = 0.0; tuning["raiding"]["from_day"] = 0; tuning["sim"]["default_seed"] = 100 + time
		kin = Kin.begin(NestPlan.draw_up(100 + time, false, tuning["nest_plan"], true), tuning); yours = kin.worlds[0]; theirs = kin.rivals.world; r = kin.rivals.raiding
		for w: World in [yours, theirs]: w.surface.entrances[0].roof.clear(); w.surface.entrances[0].lid = 0.0; w.colony.food = 400.0
		for i in range(4): yours.colony.add_larva()
		for i in range(2): kin.tick(TickInput.away())
		r._scouts_at = INF; make(yours, o["yw"], o["ys"]); make(theirs, o["w"] + 4, o["s"] + 1); r._send_out(theirs, Raiding.Stage.GATHERS); r.want = Raiding.Want.BROOD; var scout := Leading.find(r.scout_id, theirs); var left := {0: o["w"], 1: o["s"]}; var hole: Entrance = yours.surface.entrances[0]
		for one: Ant in theirs.nest.ants.duplicate():
			if one != scout and left.get(one.caste, 0) > 0: left[one.caste] -= 1; theirs.leading().take_along(one, scout)
		for one: Ant in theirs.leading().row + [scout]: theirs.go_out(one); one.position = hole.place + Vector2(-4.0 - 0.6 * theirs.leading().row.find(one), 0.2)
		r._set_out = o["w"] + o["s"]; r._enter(Raiding.Stage.MARCHES); var larvae := yours.colony.larvae.size(); var a := yours.living_ants().size(); var b := theirs.living_ants().size(); var ran := 0; var over := 0
		for i in range(20 * 200):
			kin.tick(TickInput.away()); ran += 1
			if o["log"] > 0 and i % 40 == 0 and not yours.nest.visitors.is_empty(): print("   %.0f s %s in %d (soldiers %d) held %d loaded %d | yours at them %d running %d, hurt %d | dead %d %d larvae %d taken %d queen %.2f" % [i / 20.0, Raiding.Stage.keys()[r.stage], yours.nest.visitors.size(), yours.nest.visitors.filter(func(v: Ant) -> bool: return v.caste == 1).size(), yours.nest.visitors.filter(func(v: Ant) -> bool: return v.was_held).size(), yours.nest.visitors.filter(func(v: Ant) -> bool: return v.carried != 0).size(), yours.nest.ants.filter(func(v: Ant) -> bool: return v.state == Ant.State.BRAWLING and v.runs_for <= 0).size(), yours.nest.ants.filter(func(v: Ant) -> bool: return v.state == Ant.State.BRAWLING and v.runs_for > 0).size(), yours.nest.ants.filter(func(v: Ant) -> bool: return kin.rivals.brawl.is_badly_hurt(v, yours)).size(), a - yours.living_ants().size(), b - theirs.living_ants().size(), yours.colony.larvae.size(), kin.rivals.visits.taken[1], yours.nest.queen.health])
			if r.stage == Raiding.Stage.NOTHING and yours.nest.visitors.is_empty(): over += 1
			if over > 400: break
		var got := [a - yours.living_ants().size(), b - theirs.living_ants().size(), larvae - yours.colony.larvae.size(), kin.rivals.visits.taken[1], 1 if yours.colony.is_queen_dead else 0, yours.nest.queen.health, ran / 20.0]
		each.append("%d:%d L%d T%d%s" % [got[0], got[1], got[2], got[3], " Q" if got[4] else ""])
		for i in range(7): sum[i] += got[i]
	print("yours %d+%d against %d+%d: fallen %.1f of yours, %.1f of theirs, larvae gone %.1f, brought out %.1f, queens dead %.2f (health %.2f), %.0f s   %s" % [o["yw"], o["ys"], o["w"], o["s"], sum[0] / o["n"], sum[1] / o["n"], sum[2] / o["n"], sum[3] / o["n"], sum[4] / o["n"], sum[5] / o["n"], sum[6] / o["n"], each]); quit()
