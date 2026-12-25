# Many raids on ready-made colonies. -- ants= soldiers= larvae= health= seeds= at=far|home|close second=0|1 section.key=value, and LOG=1 for one raid second by second
# far: the player's ant is far out and does nothing. home: it sees the worm 16 tiles out, raises the alarm and runs to the brood. close: it closes the shaft on the way as well.
extends SceneTree
# Down to the brood, as a thumb would take it. The World takes this for a player who does nothing, and lets the ant forget how long it has faced a gap.
var gap_time := 0.0
func _run(world: World, ant: Ant) -> void:
	ant.facing_gap_time = gap_time
	world._movement.follow(ant, world.nest.terrain, world.nest.way_to_brood, 0.05)
	gap_time = ant.facing_gap_time
func _init() -> void:
	var o := {"ants": 26, "soldiers": 8, "larvae": 8, "health": 140.0, "seeds": 4, "from": 1, "at": "far", "second": 0, "food": 400, "settle": 200, "sees": 16}
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	for a in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		if k == "at": o[k] = v
		elif o.has(k): o[k] = float(v)
		else: tuning[k.get_slice(".", 0)][k.get_slice(".", 1)] = float(v)
	tuning["worm"]["first_arrival"] = 1e9; tuning["worm"]["health_first"] = o["health"]; tuning["colony"]["starting_food"] = o["food"]; tuning["colony"]["starting_larvae"] = 0
	tuning["colony"]["starting_ants"] = int(o["ants"]); tuning["colony"]["soldier_ratio_default"] = float(o["soldiers"]) / float(o["ants"]); tuning["nestwork"]["room_per_ant"] = 0.5
	tuning["colony"]["soldier_ratio_most"] = maxf(float(tuning["colony"]["soldier_ratio_most"]), float(tuning["colony"]["soldier_ratio_default"]))
	tuning["colony"]["egg_interval"] = 1e6
	var sum := {"eaten": 0.0, "crumbs": 0.0, "workers": 0.0, "soldiers": 0.0, "killed": 0, "driven off": 0, "queen": 0, "got a larva": 0, "time": 0.0}
	var outside := 0; var closed := 0
	for s in range(int(o["seeds"])):
		tuning["sim"]["default_seed"] = int(o["from"]) + s
		var world := World.from_dict(map, tuning); var me := world.find_ant(world.possessed_id)
		for i in range(int(o["settle"]) * 20): world.colony.intake = 0.5; world.tick(TickInput.away())
		if o["second"] > 0:
			var from := Vector2(37.0, 4.6); var to := Vector2(44.0, -0.5)
			for i in range(40): world.nest.terrain.apply_bite(from.lerp(to, i / 39.0), 0.65, 1e6)
			for i in range(40): world.tick(TickInput.away())
		me = world.find_ant(world.possessed_id)
		if me.scene_id == 0: world.go_out(me)
		me.state = Ant.State.IDLE; me.is_steered = true
		var hole := world.surface.entrances[0].place
		# So many larvae, of all ages.
		while world.colony.larvae.size() > int(o["larvae"]): world.colony.larvae.pop_back()
		while world.colony.larvae.size() < int(o["larvae"]): world.brood().put_to_bed(world.colony._add_larva(), world.colony, world.nest)
		for i in range(world.colony.larvae.size()): world.colony.larvae[i].growth = 200.0 * i / world.colony.larvae.size(); world.colony.larvae[i].hunger = 0.0
		outside += world.surface.ants.size()
		
		world.drain_events(); var send := TickInput.new(); send.send_worm = true; world.tick(send); var worm := world.raids().worm
		me.position = hole + (hole - worm.head.position).normalized() * 28.0; me.position = me.position.clamp(Vector2(2, 2), world.surface.size - Vector2(2, 2))
		var castes := {}; var eaten := 0; var lost := [0, 0]
		for a in world.living_ants(): castes[a.id] = a.caste
		var told := false; var shut := false; var dead := false; var ticks := 0
		while ticks < 20 * 240 and world.raids().worm != null and worm.state < Worm.State.SINKING:
			ticks += 1; me = world.find_ant(world.possessed_id); var input := TickInput.new()
			if me != null and o["at"] != "far":
				if not told and worm.head.scene_id == 1 and worm.head.position.distance_to(hole) < float(o["sees"]):
					told = true; input.alarm = true
					if me.scene_id == 1: me.position = worm.head.position + (hole - worm.head.position).normalized() * 4.0
				elif told and me.scene_id == 1: input = TickInput.new((hole - me.position).normalized())
				elif told:
					# To the brood. In the shaft just above it whoever closes it stops for that.
					var above := me.position.y > 10.4 and me.position.y < 13.2 and world.deed() == Handling.Deed.CLOSE_TUNNEL
					if o["at"] == "close" and not shut and (above or me.closing_time > 0.0) and (worm.head.scene_id == 1 or worm.head.position.y < me.position.y - 0.5): input.act = true
					else: _run(world, me)
					if not shut and not world.nest.plugs.is_empty(): shut = true; closed += 1
				if told and me.alarm_left <= 0.5 and worm.state < Worm.State.LEAVING: input.alarm = true
			world.tick(input)
			for a in world.living_ants(): castes[a.id] = a.caste
			if OS.has_environment("LOG") and ticks % 20 == 0:
				var n_in := 0; var n_out := 0; var att := 0; var bite := 0; var sol := []
				for a in world.living_ants():
					if a.caste == 1:
						if a.scene_id == 0: n_in += 1
						else: n_out += 1
						if a.state == Ant.State.ATTACKING: att += 1
						if a.is_biting: bite += 1
						sol.append("%s(%d,%d)" % ["n" if a.scene_id == 0 else "o", a.position.x, a.position.y])
				print("%3d s %-13s sc %d (%.0f,%.0f) hp %3.0f meal %.2f | soldiers in %d out %d roused %d biting %d | raised %.0f uproar %s alarmed %s | larvae home %d | workers out %d | %s" % [ticks / 20, Worm.State.keys()[worm.state] + "/" + Worm.Prey.keys()[worm.prey].to_lower().left(5), worm.head.scene_id, worm.head.position.x, worm.head.position.y, worm.health, worm.eaten, n_in, n_out, att, bite, world.alarm()._raised, world.alarm().is_uproar(), world.nest.is_alarmed, world.colony.larvae.filter(func(l): return l.is_at_home()).size(), world.surface.ants.filter(func(a): return a.caste == 0).size(), " ".join(sol)])
			for e in world.drain_events():
				if e.type == SimEvent.Type.WORM_DIED: dead = true
				elif e.type == SimEvent.Type.LARVA_DIED: eaten += 1
				elif e.type == SimEvent.Type.ANT_DIED: lost[castes.get(e.subject_id, 0)] += 1
		sum["workers"] += lost[0]; sum["soldiers"] += lost[1]; sum["eaten"] += eaten; sum["crumbs"] += worm.eaten
		sum["killed"] += 1 if dead else 0; sum["driven off"] += 1 if not dead and worm.eaten < worm.meal else 0; sum["queen"] += 1 if world.colony.is_queen_dead else 0; sum["got a larva"] += 1 if eaten > 0 else 0; sum["time"] += ticks / 20.0
	var n := float(o["seeds"])
	print("%2d ants %2d soldiers %2d larvae, worm %4d, %-5s%s | meal %.1f larvae %.1f workers %.1f soldiers %.1f | killed %d off %d of %d, got larvae in %d, queen dead %d | %.0f s, %.0f out, closed %d%s" % [o["ants"], o["soldiers"], o["larvae"], o["health"], o["at"], " 2nd entrance" if o["second"] > 0 else "",
		sum["crumbs"] / n, sum["eaten"] / n, sum["workers"] / n, sum["soldiers"] / n, sum["killed"], sum["driven off"], n, sum["got a larva"], sum["queen"], sum["time"] / n, outside / n, closed, "  " + " ".join(Array(OS.get_cmdline_user_args()).filter(func(a): return "." in a.get_slice("=", 0)))])
	quit()
