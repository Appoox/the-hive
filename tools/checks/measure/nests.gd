# A colony with several nests that nobody steers. -- seed=N ants=0|1|2 rivals=0|1 found=3,8 (at which minutes a young queen founds one by herself) foot=5 (at which ones somebody digs one on foot and lays three larvae there) until=30 every=5 worm=0|1 keep=<path>@20,30 (writes the family to <path>_m20.hive after 20 minutes) section.key=value
extends SceneTree
func _count(one: World, caste: Ant.Caste) -> int: return one.living_ants().filter(func(a: Ant) -> bool: return a.caste == caste).size()
func _on_foot(kin: Kin) -> void:
	# As a player would do it: a worker walks to the nearest place where there is room, and three of the brood are brought there.
	var home := kin.worlds[0]; var ant: Ant = null
	for one in home.nest.ants: if one.caste == Ant.Caste.WORKER and one.carried == Ant.Carried.NOTHING and ant == null: ant = one
	var place := Founding.nearest_room(home.surface.entrances[0].place, home.surface)
	if ant == null or place == Vector2.INF or home.colony.larvae.size() < 3: print("nobody could begin one on foot"); return
	ant.entrance_id = 0; home.go_out(ant); ant.position = place; kin.introduce(); kin._begin_nest(ant, home); var one: World = kin.nests[-1]
	for larva: Colony.Larva in home.colony.larvae.filter(func(l: Colony.Larva) -> bool: return l.is_at_home() and l.carrier_id < 0 and l.nurse_id < 0).slice(0, 3):
		home.colony.larvae.erase(larva); one.colony.adopt(larva); larva.is_carried = false; larva.carrier_id = -1; larva.bed = -1; larva.scene_id = SceneSim.SceneId.NEST; larva.place = one.nest.floor_below(Vector2(one.nest.entrances[0].x, 1.0)) - Vector2(0.0, 0.2)
func _initialize() -> void:
	var o := {"seed": 3.0, "ants": 0.0, "rivals": 0.0, "until": 30.0, "every": 5.0, "worm": 1.0}; var found: PackedStringArray = []; var foot: PackedStringArray = []; var keeps := ""; var keep_at: PackedStringArray = []
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	for arg in OS.get_cmdline_user_args():
		var key := arg.get_slice("=", 0); var v := arg.get_slice("=", 1)
		if key == "found": found = v.split(",")
		elif key == "keep": keeps = v.get_slice("@", 0); keep_at = v.get_slice("@", 1).split(",")
		elif key == "foot": foot = v.split(",")
		elif "." in key: tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(v)
		else: o[key] = float(v)
	tuning["sim"]["default_seed"] = int(o["seed"])
	var whats_in := Choice.with(int(o["ants"]) as Choice.Ants)
	if o["rivals"] < 1.0: whats_in.left_out.append(Choice.Of.RIVALS)
	if o["worm"] < 1.0: whats_in.left_out.append(Choice.Of.WORM)
	var kin := Kin.begin(NestPlan.draw_up(int(o["seed"]), false, tuning["nest_plan"], whats_in.has_garden()), tuning, whats_in)
	var took := 0; var longest := 0; var every := int(o["every"]) * 1200; var sums := []
	for i in range(int(o["until"]) * 1200):
		if i % 1200 == 0 and str(floori(i / 1200.0)) in found: kin._found()
		if i % 1200 == 0 and str(floori(i / 1200.0)) in foot: _on_foot(kin)
		var t := Time.get_ticks_usec(); kin.tick(TickInput.away()); t = Time.get_ticks_usec() - t; took += t; longest = maxi(longest, t)
		if (i + 1) % every == 0:
			var line := ""; var sum := 0
			for one in kin.all_here():
				var c := one.colony; sum += one.living_ants().size()
				line += "| %d%s: %d+%d ants %d brood %d crumbs %d meat %d fungus room %d " % [one.nest_number, " DEAD" if c.is_dead else " no queen" if c.is_queen_dead else "", one.living_ants().size() - _count(one, Ant.Caste.SOLDIER), _count(one, Ant.Caste.SOLDIER), c.larvae.size(), c.crumbs_stored(), c.pieces_stored(), one.garden().to_spare, one.room()]
			sums.append(sum); print("%3d min %d ants in %d nests, %.2f ms a step, longest %.0f %s| gone over %s" % [(i + 1) / 1200, sum, kin.nests.size() + 1, took / 1000.0 / every, longest / 1000.0, line, kin.commuting.moved]); took = 0; longest = 0
		if keeps != "" and i % 1200 == 1199 and str(floori((i + 1) / 1200.0)) in keep_at: FileAccess.open("%s_m%02d.hive" % [keeps, (i + 1) / 1200], FileAccess.WRITE).store_buffer(WorldState.keep(kin))
	print("seed %d, %s%s: ants after every %d minutes %s" % [int(o["seed"]), ["both", "harvesters", "leaf-cutters"][int(o["ants"])], ", rivals %d" % kin.rivals.world.living_ants().size() if kin.rivals != null else "", int(o["every"]), sums]); quit()
