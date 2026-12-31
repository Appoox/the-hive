# Plays the founding of a second nest by a young queen on the land of her colony, headless. -- seed=N eggs=5 after=10 (minutes that both nests live on by themselves) section.key=value
extends SceneTree
const Founder := preload("res://sim_tests/founder.gd")
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); var eggs := 5; var after := 0; var shows := 0
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		match key:
			"seed": tuning["sim"]["default_seed"] = int(v)
			"eggs": eggs = int(v)
			"after": after = int(v)
			"shows": shows = int(v)
			_: tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(v)
	var world := World.from_dict(NestPlan.draw_up(int(tuning["sim"]["default_seed"]), false, tuning["nest_plan"], true), tuning); var kin := Kin.of(world, tuning)
	var founder := Founder.new(kin); founder.eggs = eggs; Founder.in_the_air(kin); world.swarming().bird_in = 1e9
	var i := 0; var line := ""
	while i < 20 * 400 and founder.go_on() and (kin.nests.is_empty() or kin.nests[0].founding != null):
		i += 1
		if kin.world().founding != null: kin.world().swarming().bird_in = 1e9
		var she := founder.queen(); var w := kin.world()
		if shows > 0 and i % (20 * shows) == 0 and she != null: print("%5.1f %s at (%.1f,%.1f) normal (%.1f,%.1f) deed %s floor %.1f body %.0f health %.2f larvae %s strangers %d log %s" % [i / 20.0, "in" if she.scene_id == 0 else ("AIR %.1f" % she.altitude if she.altitude > 0.0 else "out"), she.position.x, she.position.y, she.normal.x, she.normal.y, Handling.Deed.keys()[w.deed()], w.founding.floor_length(she, w) if w.founding != null else 0.0, w.founding.body_left if w.founding != null else 0.0, w.founding.health if w.founding != null else 1.0, w.colony.larvae.map(func(l): return "%s %.0f%%" % [Colony.Stage.keys()[w.colony.stage_of(l)][0], w.colony.growth_share(l) * 100]), w.surface.strangers.size(), founder.did.slice(-1)])
	var w := kin.world(); print("after %.0f s nests %d log %s | ants %d build %s larvae %d queen %s eggs %d reserve %.0f" % [i / 20.0, kin.nests.size() + 1, founder.did, w.living_ants().size(), w.living_ants().map(func(a): return snappedf(a.build, 0.01)), w.colony.larvae.size(), "dead" if w.colony.is_queen_dead else "alive", w.nest.queen.eggs, w.nest.queen.reserve])
	if after > 0 and not kin.nests.is_empty():
		var said := ""; var hers: World = kin.nests[0]
		for m in range(after):
			for t in range(1200): kin.tick(TickInput.away())
			said += " %d:%d(%d)+%d" % [m + 1, hers.living_ants().size(), hers.colony.crumbs_stored(), world.living_ants().size()]
			if hers.colony.is_dead: said += " DEAD"; break
		print("  lives on, ants (crumbs) + those at home:", said, " queen ", "dead" if hers.colony.is_queen_dead else "alive", " gone over: nothing, crumb, meat, larva, fungus ", kin.commuting.moved)
	quit()
