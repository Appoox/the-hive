# How soon the player's alarm rouses the nest: share of the others roused 3, 6, 10 and 15 s after a tap at the top of the shaft, by an ant that then runs to the brood (run=1) or stays; and when all is quiet again
extends SceneTree
# Down to the brood, as a thumb would take it. The World takes this for a player who does nothing, and lets the ant forget how long it has faced a gap.
var gap_time := 0.0
func _run(world: World, ant: Ant) -> void:
	ant.facing_gap_time = gap_time
	world._movement.follow(ant, world.nest.terrain, world.nest.way_to_brood, 0.05)
	gap_time = ant.facing_gap_time
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["worm"]["first_arrival"] = 1e9; tuning["colony"]["starting_food"] = 1e5; tuning["foraging"]["scout_chance"] = 0.0
	var ants := 12; var run := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("ants="): ants = int(a.get_slice("=", 1))
		elif a.begins_with("run="): run = int(a.get_slice("=", 1))
		else: tuning[a.get_slice("=", 0).get_slice(".", 0)][a.get_slice("=", 0).get_slice(".", 1)] = float(a.get_slice("=", 1))
	tuning["colony"]["starting_ants"] = ants
	var sums := {3: 0.0, 6: 0.0, 10: 0.0, 15: 0.0}; var soldiers := {3: 0.0, 6: 0.0, 10: 0.0, 15: 0.0}; var quiet := 0.0; var seeds := 5
	for s in range(seeds):
		tuning["sim"]["default_seed"] = s + 1
		var world := World.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json")), tuning)
		for i in range(1200): world.tick(TickInput.new())
		var me := world.find_ant(0); world._movement.place(me, world.nest.terrain, Vector2(29.0, 1.0)); var ever := {}; var was_loud := false
		for i in range(20 * 200):
			var input := TickInput.new(); input.alarm = i == 0
			if run > 0 and i < 200: _run(world, me)
			world.tick(input)
			for ant in world.living_ants(): if ant.id != 0 and ant.roused_left > 0.0: ever[ant.id] = ant.caste
			for t in sums: if i == t * 20:
				var n := world.living_ants().size() - 1; var m := world.living_ants().filter(func(a): return a.caste == 1).size()
				sums[t] += ever.size() / float(n) / seeds; soldiers[t] += ever.values().count(1) / float(m) / seeds
			was_loud = was_loud or world.nest.is_alarmed
			if was_loud and not world.nest.is_alarmed: quiet += i / 20.0 / seeds; break
	print("%s: all %s  soldiers %s  quiet after %.0f s" % [" ".join(OS.get_cmdline_user_args()), sums.values().map(func(v): return "%d%%" % roundi(v * 100)), soldiers.values().map(func(v): return "%d%%" % roundi(v * 100)), quiet])
	quit()
