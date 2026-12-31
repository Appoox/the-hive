# Colonies with and without a player who scouts. -- player=0|1 seed=N minutes=N section.key=value
# Each has a nest of its own, as in the game (NestPlan). own=0: the hand-made one for all. rivals=1: with another colony on the land, as in the game since 0.11.4
# ants=0|1|2: some who do both, harvesters, or leaf-cutters (Choice.Ants). The player then cuts leaves for the garden, too.
# founds=N: with a second nest on the same land that a young queen has founded by hand with N eggs, or below 0 one that has founded it by herself. The player lives there then.
# alone=1: begins with a queen alone in the air, who founds her nest first (sim_tests/founder.gd). The minutes count from her first worker on.
# warnings=1 or 2, with rivals=1: whether the player hears of their scouts and raids in time (warnings.gd)
# stands=1: who stands still for long although it has something to do (stands.gd)
extends SceneTree
var world: World
var rng := RandomNumberGenerator.new()
var heading := 0.0
var known := Vector2.INF
var stay := 0   # how many more crumbs it fetches from the same source
var gap_time := 0.0
var side := 0   # which way round a stone it goes
var out_by := 0 # the entrance it goes out by
var alarm := 0   # whether it raises the alarm when it sees the worm, or red at home, and runs home with it when it sees violet strands
var is_running := false
var run_home := 0  # for how many ticks more it runs to the brood, to tell everybody
var who := {}; var deaths := {}
var died_of := {}; var queen_fed := 0; var laid := 0; var queen_out := -1.0; var taken := 0; var queen_died := -1.0; var hungers := [0.0, 0, 0]
var beaten := 0; var came := 0; var lost := 0; var eaten := 0; var killed := 0
var prey: Insect = null  # the insect that it has bitten a piece off, and goes back to
var starving := 0; var starving_at := -1; var warnings: RefCounted; var stands: RefCounted
var raid_log := []; var raid_of := -1; var before := [0, 0]
var meat_mine := 0; var meat_theirs := 0; var insects_home := 0; var helped := 0; var drunk := 0; var up_there := 0
var leaves_mine := 0; var leaves_theirs := 0; var mould_out := 0; var kind := 0; var known_plant: Plant = null; var gives_up_at := 0
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	var player := 1; var minutes := 40; var every := 5; var famine := -1; var trips := 1; var second := 0; var dig := 0; var own := 1; var small := false; var founds := 0; var rivals := false; var alone := false
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		match key:
			"player": player = int(v)
			"minutes": minutes = int(v)
			"every": every = int(v)
			"seed": tuning["sim"]["default_seed"] = int(v)
			"famine": famine = int(v)
			"trips": trips = int(v)
			"second": second = int(v)
			"dig": dig = int(v)
			"alarm": alarm = int(v)
			"own": own = int(v)
			"founds": founds = int(v)
			"ants": kind = int(v)
			"alone": alone = int(v) > 0
			"rivals": rivals = int(v) > 0
			"warnings": warnings = load(get_script().resource_path.get_base_dir() + "/warnings.gd").new(); warnings.sends = int(v) == 1
			"stands": if int(v) > 0: stands = load(get_script().resource_path.get_base_dir() + "/stands.gd").new()
			"small":  # a new colony with a small nest
				if int(v) > 0:
					small = true
					for section: String in tuning["small_start"]:
						if tuning["small_start"][section] is Dictionary: tuning[section].merge(tuning["small_start"][section], true)
			"seasons": if int(v) == 0: tuning.erase("seasons")  # always the same time of the year
			"off": tuning.erase(v)  # without this section, such as off=trees
			"foods": if int(v) == 0: tuning.erase("foods")  # only crumbs, that everybody lives on
			"worms": tuning["worm"]["first_arrival"] = tuning["worm"]["first_arrival"] if int(v) > 0 else 1e9
			_: tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(v)
	rng.seed = int(tuning["sim"]["default_seed"]) * 77
	var whats_in := Choice.with(kind as Choice.Ants)
	if not rivals: whats_in.left_out.append(Choice.Of.RIVALS)
	if own > 0 or small: map = NestPlan.draw_up(int(tuning["sim"]["default_seed"]), small, tuning["nest_plan"], whats_in.has_garden())
	var family := Kin.begin(map, tuning, whats_in, small) if not alone else Kin.begin_alone(tuning, whats_in)  # So that it raises a young queen, as in the game.
	world = family.worlds[0]
	if alone:
		var founder: RefCounted = load("res://sim_tests/founder.gd").new(family); founder.eggs = 10; world.swarming().bird_in = 1e9
		while world.founding != null and founder.go_on(): world.swarming().bird_in = 1e9
		if world.founding != null: print("player seed %d: she has died" % world.world_seed); quit(); return
		world.go_on_as(world.handling().other_to_go_on_as(world.find_ant(world.possessed_id), world))
	if founds != 0:
		# In the second nest of the family: founded by a young queen by hand with so many eggs, or, below 0, by herself.
		var kin := Kin.of(world, tuning)
		if founds > 0:
			var founder: RefCounted = load("res://sim_tests/founder.gd").new(kin); founder.eggs = founds; founder.in_the_air(kin); world.swarming().bird_in = 1e9
			while founder.go_on() and (kin.nests.is_empty() or kin.nests[0].founding != null): kin.world().swarming().bird_in = 1e9
		else: kin._found()
		if kin.nests.is_empty(): print("seed %d: she has died" % world.world_seed); quit(); return
		world.possessed_id = -1; world = kin.nests[0]; kin.lives_with = world; world.take_anybody(); family = kin
	var crowded := 0; var spent := {}
	var line := "%s seed %d%s:" % ["player" if player else "alone ", world.world_seed, "" if founds == 0 else (" founded by hand with %d eggs" % founds if founds > 0 else " founded alone")]
	var mine := 0; var theirs := 0; var died := 0; var outside := 0.0; var idle := 0.0; var n := 0; var first := -1
	var roofs := []; var roofing := 0; var by_min := []; var aphids := []; var tapped := 0; var chased := 0; var most_eggs := 0; var herding := 0
	for tick in range(minutes * 1200):
		if famine >= 0 and tick == famine * 1200:
			var t := tuning.duplicate(true); t["surface"]["food_per_source"] = 0; t["surface"]["food_per_source_far"] = 0; world.retune(t)
		if second > 0 and tick == second * 1200:
			# As a player digs: from the end of the top chamber up to the surface, 14 tiles off to the right.
			var from := Vector2(37.0, 4.6); var to := Vector2(44.0, -0.5)
			for i in range(40): world.nest.terrain.hollow_out(from.lerp(to, i / 39.0), 0.65)
		if dig > 0 and world.nest.is_crowded and tick % (1200 / dig) == 0:
			# As much as a player digs who spends some of the time on it: a bite of 0.65 somewhere in the soil.
			world.nest.terrain.hollow_out(Vector2(4.0 + 1.4 * ((tick / 60) % 12), 27.0 - 1.4 * ((tick / 60 / 12) % 5)), 0.65)
		crowded += 1 if world.nest.is_crowded else 0
		var told := _with_buttons(_steer(trips)) if player else TickInput.away()
		if family.rivals != null or not family.nests.is_empty(): told.tugs = 1 if tick % 3 == 0 else 0; family.tick(told)  # Whoever is held rubs the thumb.
		else: world.tick(told)
		if warnings != null: warnings.note(family, tick)
		if stands != null: stands.note(world, tick)
		if world.colony.is_dead: line += "  DEAD at %.0f min" % (tick / 1200.0); break
		if OS.has_environment("TRACE") and tick % 100 == 0 and tick < 4000:
			var a := world.find_ant(world.possessed_id)
			print(tick / 20, "s scene ", a.scene_id, " at ", a.position, " carried ", a.carried, " input ", world.find_ant(world.possessed_id).move_intent, " state ", a.state, " way ", world.nest.entrances[out_by % world.nest.entrances.size()].way.way_from(a.square, a.segment_index) if a.scene_id == 0 else -1, " in ", world.nest.way_in.way_from(a.square, a.segment_index) if a.scene_id == 0 else -1, " drag_in ", a.drag_in)
		if queen_out < 0.0 and tick % 20 == 0 and world.swarming().offered(world) != null: queen_out = tick / 1200.0
		# What each worm costs: when it came and how strong it was, how many ants and soldiers there were, and how many when it was gone.
		var worm := world.raids().worm
		if worm != null and worm.id != raid_of:
			raid_of = worm.id; before = [world.living_ants().size(), world.living_ants().filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER).size()]; raid_log.append("%d: %.0f against %d+%d" % [tick / 1200, worm.full_health, before[0] - before[1], before[1]])
		elif worm == null and raid_of >= 0 and not raid_log.is_empty() and not "->" in raid_log[-1]:
			var now := [world.living_ants().size(), world.living_ants().filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER).size()]; raid_log[-1] += " -> %d+%d" % [now[0] - now[1], now[1]]
		if tick % 20 == 0:
			outside += world.surface.ants.size(); n += 1
			for ant in world.nest.ants: if ant.state == Ant.State.IDLE and ant.caste == Ant.Caste.WORKER: idle += 1
			for ant in world.living_ants(): hungers[0] += ant.hunger(); hungers[1] += 1 if ant.hunger() > 0.7 else 0; hungers[2] += 1
			# Nobody should be this hungry for long with so much in the store: somebody is stuck then. One that has just come home may be.
			if world.colony.crumbs_stored() > 10: for ant in world.living_ants(): if ant.hunger() > 0.85 and ant.scene_id == SceneSim.SceneId.NEST: starving += 1; starving_at = tick / 1200 if starving_at < 0 else starving_at
			for ant in world.living_ants(): if ant.caste == Ant.Caste.WORKER and ant.id != world.possessed_id: spent[ant.state] = spent.get(ant.state, 0) + 1
		if tick % 4 == 0:
			for a in world.living_ants(): who[a.id] = ["you" if a.id == world.possessed_id else ("S" if a.caste == 1 else "w"), "out" if a.scene_id == 1 else "in", Ant.State.keys()[a.state].to_lower(), "hungry" if a.hunger() > 0.98 else ("old" if a.life > 0.0 and a.age > a.life - 1.0 else "hurt")]
		if tick % 40 == 0:
			for e in world.drain_events():
				if e.type == SimEvent.Type.FOOD_DEPOSITED:
					if e.subject_id == world.possessed_id: mine += 1
					else: theirs += 1
					if first < 0: first = tick / 20
				elif e.type == SimEvent.Type.ANT_DIED:
					died += 1
					var a: Array = who.get(e.subject_id, ["?", "?", "?", "?"]); var how := "%s %s %s %s" % a; deaths[how] = deaths.get(how, 0) + 1; died_of[a[3]] = died_of.get(a[3], 0) + 1
				elif e.type == SimEvent.Type.MEAT_STORED:
					if e.subject_id == world.possessed_id: meat_mine += 1
					else: meat_theirs += 1
				elif e.type == SimEvent.Type.INSECT_HOME: insects_home += 1
				elif e.type == SimEvent.Type.LEAF_LAID:
					if e.subject_id == world.possessed_id: leaves_mine += 1
					else: leaves_theirs += 1
				elif e.type == SimEvent.Type.MOULD_GONE: mould_out += 1
				elif e.type == SimEvent.Type.QUEEN_FED: queen_fed += 1
				elif e.type == SimEvent.Type.LARVA_LAID: laid += 1
				elif e.type == SimEvent.Type.FOOD_TAKEN: taken += 1
				elif e.type == SimEvent.Type.QUEEN_DIED: queen_died = tick / 1200.0
				elif e.type == SimEvent.Type.WORM_SPAWNED: came += 1
				elif e.type == SimEvent.Type.WORM_DIED: killed += 1
				elif e.type == SimEvent.Type.LARVA_DIED: eaten += 1
				elif e.type == SimEvent.Type.APHID_TAPPED: tapped += 1
				elif e.type == SimEvent.Type.LADYBIRD_FLED or e.type == SimEvent.Type.HUNTER_THROWN: chased += 1
			herding += world.surface.ants.filter(func(a: Ant) -> bool: return a.state == Ant.State.CLIMBING and a.errand == Climbing.Errand.HERD).size(); most_eggs = maxi(most_eggs, Aphids.kept_in(world.nest))
		if tick % 40 == 0: roofing += world.living_ants().filter(func(a: Ant) -> bool: return a.state == Ant.State.ROOFING).size()
		if world.roof().is_on and (tick + 1) % 6000 == 0: var e := world.nest.entrances[0]; roofs.append("%d%%%s" % [100.0 * Roof.cover(e), " covered" if e.lid > 0.5 else ""])
		if world.aphids().is_on and (tick + 1) % 6000 == 0: aphids.append("%d in %d" % [world.surface.herds.reduce(func(sum: float, herd: Aphids.Herd) -> float: return sum + herd.count, 0.0), world.surface.herds.size()])
		if (tick + 1) % (1200 * every) == 0:
			line += "  %d:%d(%d+%d)" % [(tick + 1) / 1200, world.living_ants().size(), theirs, mine]
			var fighters := world.living_ants().filter(func(a): return a.caste == Ant.Caste.SOLDIER).size(); line += "s%dl%d" % [fighters, world.colony.larvae.size()]
			if world.garden().is_on: line += "g%d%%" % (100.0 * world.nest.plots.reduce(func(sum: float, p: Garden.Plot) -> float: return sum + world.garden().fullness(p), 0.0) / maxi(world.nest.plots.size(), 1))
	var all := 0.0
	for k in spent: all += spent[k]
	line += "  [time: idle %d%% out %d%% home %d%% dig %d%% haul %d%%]" % [100 * spent.get(0, 0) / all, 100 * spent.get(1, 0) / all, 100 * spent.get(2, 0) / all, 100 * spent.get(3, 0) / all, 100 * spent.get(4, 0) / all]
	if OS.has_environment("DEATHS"): print("DEATHS ", deaths)
	line += "  [up on plants %d s]" % [up_there / 20]
	line += "  [worms: %s]" % ", ".join(raid_log)
	if starving > 60: line += "  [HUNGRY BESIDE A FULL STORE for %d s in all, first at minute %d]" % [starving, starving_at]
	if world.roof().is_on: line += "  [roof every 5 min: %s, ants at it %.1f]" % [", ".join(roofs), roofing / (minutes * 30.0)]
	if world.aphids().is_on: line += "  [aphids every 5 min: %s, tapped %d, chased off %d, eggs kept %d, ants up there %.1f]" % [", ".join(aphids), tapped, chased, most_eggs, herding / (minutes * 30.0)]
	if world.foods().is_on: line += "  [meat %d+%d, insects home %d, pulled %d s, drunk %d, seeds %d, meat left %d]" % [meat_theirs, meat_mine, insects_home, helped / 20, drunk, world.colony.crumbs_stored(), world.colony.pieces_stored()]
	if world.garden().is_on: line += "  [garden: %d plots with %d tufts and %.0f pieces, leaves %d+%d, mould out %d, tiny ones %d]" % [world.nest.plots.size(), world.nest.plots.reduce(func(sum: int, p: Garden.Plot) -> int: return sum + p.tufts.size(), 0), world.nest.plots.reduce(func(sum: float, p: Garden.Plot) -> float: return sum + p.total(), 0.0), leaves_theirs, leaves_mine, mould_out, world.colony.gardeners]
	if family.rivals != null: line += "  [rivals: %d ants, strength %.2f, fallen %d of yours, %d of theirs, raids %d, scouts home %d and lost %d, taken %d, queen %s]" % [family.rivals.world.living_ants().size(), family.rivals.luck, family.rivals.brawl.lost[0], family.rivals.brawl.lost[1],
		family.rivals.raiding.raids, family.rivals.raiding.scouts_home, family.rivals.raiding.scouts_lost, family.rivals.visits.taken[1], "DEAD" if family.rivals.world.colony.is_queen_dead else "lives"]
	if warnings != null: line += warnings.says()
	if stands != null: line += stands.says()
	if queen_out >= 0.0: line += "  [a young queen waits on the hill at minute %.0f]" % queen_out
	line += "  [hunger %.2f, above 0.7 %.1f%%, queen fed %d, laid %d, crumbs taken from the heap %d%s, died %s]" % [hungers[0] / hungers[2], 100.0 * hungers[1] / hungers[2], queen_fed, laid, taken, "" if queen_died < 0.0 else ", queen DEAD at %.1f min" % queen_died, died_of]
	print(line, "  worms %d, killed %d, larvae eaten %d" % [came, killed, eaten], "  first food %d s, dead %d, out %.0f, idle %.0f, store %d, crowded %d%%, room %d, heap %d, sources %s" % [first, died, outside / n, idle / n, world.colony.food, 100 * crowded / (minutes * 1200), world.room(), world.nest.entrances[0].heap, world.surface.sources.map(func(s): return s.crumbs)])
	quit()
# It takes and stores crumbs by the button, and raises the alarm by the other one when a worm is on its screen.
func _with_buttons(input: TickInput) -> TickInput:
	var ant := world.find_ant(world.possessed_id)
	if ant == null: return input
	var deed := world.deed()
	var presses := [Handling.Deed.LAY_LEAF, Handling.Deed.STORE_FOOD, Handling.Deed.STORE_MEAT, Handling.Deed.FEED_QUEEN, Handling.Deed.FEED_LARVAE]
	if ant.scene_id == 1: presses = [Handling.Deed.TAKE_FOOD, Handling.Deed.TAKE_MEAT, Handling.Deed.TAKE_HOLD, Handling.Deed.DRINK]
	if ant.scene_id == 1 and not _wants_meat(): presses = [Handling.Deed.TAKE_FOOD, Handling.Deed.DRINK]
	if ant.scene_id == 1 and world.nest.lives_on_fungus: presses = [Handling.Deed.DRINK]
	# When its ant has been killed it goes on as another one, and that may have something in its jaws that it has no use for. Until 0.13.1 it kept such things for good.
	presses.append_array([Handling.Deed.PUT_DOWN_DIRT, Handling.Deed.PRESS_CLAY, Handling.Deed.BUILD_WALL, Handling.Deed.PUT_DOWN_LITTER, Handling.Deed.PUT_DOWN_ANT, Handling.Deed.PUT_DOWN_WASTE, Handling.Deed.PUT_DOWN_PEBBLE, Handling.Deed.PUT_DOWN_RESIN, Handling.Deed.STICK_RESIN,
		Handling.Deed.PUT_DOWN_APHID, Handling.Deed.PUT_DOWN_APHID_EGGS, Handling.Deed.PUT_DOWN_NEEDLES, Handling.Deed.LAY_ROOF])
	if ant.scene_id == 0: presses.append(Handling.Deed.PUT_DOWN_LARVA)
	if input.is_away: return input
	if ant.insect_id >= 0:
		helped += 1
		for i in world.surface.insects: if i.id == ant.insect_id and i.still_for > 6.0: presses = [Handling.Deed.LET_GO]  # They have all gone away.
	input.act = world.tick_count % 4 == 0 and deed in presses
	if input.act and deed == Handling.Deed.DRINK: drunk += 1
	if input.act and (deed == Handling.Deed.TAKE_MEAT or deed == Handling.Deed.TAKE_HOLD): prey = world.surface.insect_near(ant.position, 1.5)
	var worm := world.raids().worm
	if alarm > 0 and worm != null and worm.is_alive() and worm.state < Worm.State.LEAVING and (run_home <= 0 or is_running) and ant.alarm_left <= 0.0:
		var d := worm.mouth() - ant.position
		var on_screen := worm.head.scene_id == ant.scene_id and absf(d.x) < 6.5 and absf(d.y) < 3.0
		# Violet strands on its screen: on the wind where it is or a little to the side, or a track on the ground.
		var smells := false
		if ant.scene_id == 1:
			for around: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 2), Vector2(0, -2)]:
				smells = smells or world.raids().is_smelled_from(ant.position + around, world.surface) or world.surface.worm_scent.at(ant.position + around) >= 0.3
		if smells and not is_running: is_running = true; run_home = 20 * 25  # Home, and there it raises the alarm.
		if on_screen or (ant.scene_id == 0 and (is_running or world._alarm.rouses(ant, world.nest))):
			input.alarm = true; run_home = 20 * 12; is_running = false
	if run_home <= 0: is_running = false
	run_home -= 1
	return input
func _steer(trips: int) -> TickInput:
	var ant := world.find_ant(world.possessed_id)
	if ant == null: return TickInput.new()
	# It climbs and cuts as the others do.
	if ant.state == Ant.State.CLIMBING and ant.errand == Climbing.Errand.LEAF and world.tick_count < gives_up_at and ant.carried == Ant.Carried.NOTHING: return TickInput.away()
	if ant.plant_id >= 0 and ant.carried == Ant.Carried.SNIPPET and world.tick_count < gives_up_at + 400: return TickInput.away()
	if ant.plant_id >= 0:
		# It has climbed a plant by accident. On a leaf that hangs down it would not get down like that, so after ten seconds it falls.
		up_there += 1
		if up_there % 200 == 199: world.climbing().fall(ant, world)
		return TickInput.new(Vector2.DOWN if ant.drag_on == Vector2.ZERO else Vector2.ZERO)
	if world.seasons().is_winter() and run_home <= 0:
		# In winter it stays at home, like the others. With what it carries it goes to the heap first.
		if ant.scene_id == 1: return _round(ant, (world.surface.nearest_entrance(ant.position).place - ant.position).normalized())
		if ant.carried == Ant.Carried.NOTHING and not ant.has_drunk:
			# When it gets hungry it goes where there is something: its usual heap may be empty.
			if ant.segment_index >= 0 or ant.crossing:
				ant.facing_gap_time = gap_time  # See below.
				world._movement.follow(ant, world.nest.terrain, world.nest.way_to_food if ant.hunger() > 0.4 else world.nest.way_in, 0.05)
				gap_time = ant.facing_gap_time
			return TickInput.new()
	if run_home > 0:
		# Home as fast as it can, and through the nest to the brood.
		if ant.scene_id == 1: return _round(ant, (world.surface.nearest_entrance(ant.position).place - ant.position).normalized())
		if world.raids().is_seen_from(ant.position, 0) and world.nest.way_to_worm != null: world._movement.flee(ant, world.nest.terrain, world.nest.way_to_worm, 0.05)
		elif ant.segment_index >= 0 or ant.crossing: world._movement.follow(ant, world.nest.terrain, world.nest.way_to_brood, 0.05)
		return TickInput.new()
	if ant.scene_id == SceneSim.SceneId.NEST:
		var field := world.nest.way_in if ant.carried == Ant.Carried.FOOD or (ant.has_drunk and ant.carried == Ant.Carried.NOTHING) else world.nest.entrances[out_by % world.nest.entrances.size()].way
		if ant.carried == Ant.Carried.SNIPPET and world.garden().is_on: field = world.nest.way_to_place(world.nest.plots[0].place, world._movement)
		if ant.carried == Ant.Carried.MEAT: field = world.nest.way_to_place(world.foods().larder_of(world.nest).place, world._movement)
		if ant.crossing or ant.segment_index < 0 or field.way_from(ant.square, ant.segment_index) != DistanceField.Way.HERE:
			# In the nest it goes as the colony's ants do, at its own speed.
			# (The World takes it for a player who does nothing, and lets it forget how long it has faced a gap.)
			ant.facing_gap_time = gap_time
			var before := NestSim.nose_of(ant)
			world._movement.follow(ant, world.nest.terrain, field, 0.05)
			gap_time = ant.facing_gap_time
			world._foraging.lay_trail(ant, world.nest, NestSim.nose_of(ant), before.distance_to(NestSim.nose_of(ant)))
			return TickInput.new()
		if ant.carried != Ant.Carried.NOTHING: return TickInput.new()
		heading = rng.randf() * TAU; out_by += 1
		var along := Vector2(-ant.normal.y, ant.normal.x)
		return TickInput.new(along if Surface.next_segment(world.nest.terrain, ant.square, Surface.segments_in(world.nest.terrain, ant.square)[ant.segment_index], true).is_empty() else -along)
	var home := (world.surface.nearest_entrance(ant.position).place - ant.position)
	if ant.insect_id >= 0: return TickInput.new(home.normalized())
	if ant.carried != Ant.Carried.NOTHING: return _round(ant, home.normalized())
	# What a phone's screen shows: 13 x 6 tiles around the ant.
	var target := Vector2.INF
	if _wants_leaves():
		var goes_to: Plant = known_plant if known_plant != null and known_plant in world.surface.plants.all and world.harvest().has_leaves(known_plant) else null
		if goes_to == null:
			for plant: Plant in world.surface.plants.all:
				var d := plant.place - ant.position
				if world.harvest().has_leaves(plant) and absf(d.x) < 6.5 and absf(d.y) < 3.0 and (goes_to == null or d.length() < goes_to.place.distance_to(ant.position)): goes_to = plant
		if goes_to != null:
			known_plant = goes_to
			if ant.position.distance_to(goes_to.place) < 1.3 + goes_to.stem():
				world.foraging().take_over(ant); world.climbing().send(ant, goes_to, Climbing.Errand.LEAF); gives_up_at = world.tick_count + 700
				return TickInput.away()
			return _round(ant, (goes_to.place - ant.position).normalized())
	if world.nest.lives_on_fungus:
		heading += rng.randf_range(-0.05, 0.05)
		var on := ant.position + Vector2.from_angle(heading) * 5.0
		if not Rect2(Vector2(3, 3), world.surface.size - Vector2(6, 6)).has_point(on): heading = (world.surface.size / 2.0 - ant.position).angle() + rng.randf_range(-1.2, 1.2)
		return _round(ant, Vector2.from_angle(heading), true)
	if prey != null and (not prey in world.surface.insects or prey.pieces <= 0 or not _wants_meat()): prey = null
	for i in world.surface.insects:
		var d := i.position - ant.position
		if _wants_meat() and i.pieces > 0 and absf(d.x) < 6.5 and absf(d.y) < 3.0: prey = i
	if prey != null: return _round(ant, (prey.position - ant.position).normalized())
	for s in world.surface.drops:
		var d := s.position - ant.position
		if s.crumbs > 0 and world.foods().is_thirsty(ant, world.colony) and absf(d.x) < 6.5 and absf(d.y) < 3.0: return _round(ant, d.normalized())
	for s in world.surface.sources:
		var d := s.position - ant.position
		if s.crumbs > 0 and absf(d.x) < 6.5 and absf(d.y) < 3.0 and (target == Vector2.INF or d.length() < (target - ant.position).length()): target = s.position
	if target != Vector2.INF:
		if known != Vector2.INF and target.distance_to(known) < 1.0 and stay <= 0 and world.surface.sources.filter(func(s): return s.crumbs > 0).size() > 1:
			pass  # It has laid a trail there already, and looks for another.
		else:
			if ant.position.distance_to(target) < world._foraging.food_reach + 0.4:
				if known == Vector2.INF or target.distance_to(known) > 1.0: known = target; stay = trips
				stay -= 1
			return _round(ant, (target - ant.position).normalized())
	elif stay > 0 and known != Vector2.INF:
		return _round(ant, (known - ant.position).normalized())
	heading += rng.randf_range(-0.05, 0.05)
	var ahead := ant.position + Vector2.from_angle(heading) * 5.0
	if not Rect2(Vector2(3, 3), world.surface.size - Vector2(6, 6)).has_point(ahead): heading = (world.surface.size / 2.0 - ant.position).angle() + rng.randf_range(-1.2, 1.2)
	return _round(ant, Vector2.from_angle(heading), true)
# In the game with leaf-cutters it cuts whenever the garden has room, and in the one with both when there is less for the larvae than for the others.
func _wants_leaves() -> bool:
	if not world.garden().is_on or world.garden().leaves_wanted(world.nest) <= 0: return false
	return world.nest.lives_on_fungus or (world.colony.pieces_stored() < 8 and world.garden().fullness(world.nest.plots[0]) < 0.6)
# It goes by the two numbers at the top: for meat if there is less of that than of the rest.
func _wants_meat() -> bool:
	return world.foods().is_on and (world.colony.pieces_stored() < 12 or world.colony.pieces_stored() < world.colony.crumbs_stored() * 0.5)
# Goes round what is in the way with a little room, on the side it leans to, as a person would.
func _round(ant: Ant, way: Vector2, free := false) -> TickInput:
	var o := world.surface.obstacle_near(ant.position)
	if o != null and o.distance_to(ant.position) < 1.1 and way.dot(o.away_from(ant.position)) < 0.0:
		var away := o.away_from(ant.position); var along := away.orthogonal()
		if side == 0: side = 1 if along.dot(way) >= 0.0 else -1
		var dir := (along * side + away * (0.8 - o.distance_to(ant.position))).normalized()
		if free: heading = dir.angle()
		return TickInput.new(dir)
	var plant := _plant_ahead(ant, way)
	if plant != null:
		# Around it as well: whoever pulls straight against a stem climbs it.
		var to := plant.place - ant.position; var turned := 1.0 if to.cross(way) >= 0.0 else -1.0
		return TickInput.new(to.normalized().rotated(turned * 1.1))
	side = 0
	return TickInput.new(way)
# The plant that it would run into, if any.
func _plant_ahead(ant: Ant, way: Vector2) -> Plant:
	if world.surface.plants == null: return null
	for plant: Plant in world.surface.plants.near(ant.position, 1.1):
		var to := plant.place - ant.position
		if to.length() < 1.0 and Climbing.carries(plant) and absf(to.angle_to(way)) < 0.75: return plant
	return null
