# A player who does anything at all in a colony with several nests, for so many minutes: steers by chance, goes on as soldiers and as the queen, flies young queens, begins nests on foot,
# walks into every hole there is, only watches for a while, loses ants, queens and whole nests, and is kept and taken up again. Looks for errors, for ants and larvae that get lost or are in
# two nests at once, for ants in impossible places, for a kept family that goes on differently, and for slow ticks. args: seed= minutes= ants=0|1|2 rivals=0|1 alone=0|1 log=1 (what it does)
extends SceneTree
const Founder := preload("res://sim_tests/founder.gd")
var kin: Kin; var rng := RandomNumberGenerator.new(); var bad := {}; var did := {}; var logs := false; var tick := 0; var worst := 0.0; var took := 0.0; var slowest := ""; var doing := ""; var suspects := {}
var input := TickInput.new(); var left := 0; var upward := 0; var watches := 0; var buried := {}; var goes_to := Vector2.INF; var founder: RefCounted; var breaks := 0; var twice := 0


func note(what: String) -> void:
	doing = what; did[what] = did.get(what, 0) + 1
	if logs: print("%.1f s %s: nests %s, you %s" % [tick / 20.0, what, kin.all_here().map(func(w: World) -> String: return "%d%s%d" % [w.nest_number, "!" if w == kin.home() else ":", w.living_ants().size()]), _you()])
func _you() -> String:
	var ant := kin.home().find_ant(kin.home().possessed_id); return "nobody" if ant == null else "%d %s in %d at %s" % [ant.id, Ant.Caste.keys()[ant.caste], ant.scene_id, ant.position.snapped(Vector2(0.1, 0.1))]
func wrong(what: String, seen = "") -> void:
	if not bad.has(what): bad[what] = "%.1f s, after %s: %s" % [tick / 20.0, doing, seen]; if logs: print("WRONG ", what, " ", bad[what])


# What the thumb does next by chance, as in anything.gd.
func _thumb() -> TickInput:
	if left <= 0:
		left = rng.randi_range(4, 60); var way := Vector2.from_angle(rng.randf() * TAU); var kind := rng.randf()
		if kind < 0.5: input = TickInput.new(way * rng.randf_range(0.3, 1.0))
		elif kind < 0.85: input = TickInput.new(Vector2.ZERO, true, way if rng.randf() < 0.7 else Vector2.ZERO); left *= 2
		else: input = TickInput.new()
		if rng.randf() < 0.05: upward = 160
	left -= 1; var now := TickInput.new(input.move, input.dig, input.aim)
	if upward > 0: upward -= 1; now = TickInput.new(Vector2.ZERO, true, Vector2(0.1, -1).normalized())
	now.act = rng.randf() < 0.3 if left % 25 != 0 else false; now.alarm = rng.randf() < 0.002; now.strokes = rng.randi_range(0, 1) if now.dig else 0; now.tugs = 1 if rng.randf() < 0.2 else 0
	now.go_on = rng.randf() < 0.004; now.fly = rng.randf() < 0.01; now.arc = rng.randf_range(-0.2, 0.2) if rng.randf() < 0.1 else 0.0
	return now


func _next() -> TickInput:
	if watches > 0: watches -= 1; return TickInput.away()
	var ant := kin.home().find_ant(kin.home().possessed_id)
	if breaks > 0: breaks -= 1; var press := TickInput.new(); press.act = true; return press
	if goes_to != Vector2.INF:
		if ant == null or ant.scene_id != 1 or rng.randf() < 0.004: goes_to = Vector2.INF
		else: return TickInput.new(ant.position.direction_to(goes_to))
	return _thumb()


# Something larger, now and then.
func _event() -> void:
	var home := kin.home(); var ant := home.find_ant(home.possessed_id); var all := kin.all_here(); var what := rng.randi_range(0, 15)
	if what <= 4 and ant != null and ant.caste != Ant.Caste.WINGED and not ant.is_abroad and ant.plant_id < 0 and kin.here == 0:
		# To a hole, of whichever nest it is.
		var holes: Array = []
		for one in all + ([kin.rivals.world] if kin.rivals != null else []): holes.append_array(one.nest.entrances.filter(func(e: Entrance) -> bool: return not e.is_fallen_in))
		if holes.is_empty(): return
		var hole: Entrance = holes[rng.randi_range(0, holes.size() - 1)]
		if ant.scene_id == 0: home.go_out(ant)
		ant.position = (hole.place + Vector2.from_angle(rng.randf() * TAU) * 3.0).clamp(Vector2.ONE, home.surface.size - Vector2.ONE); goes_to = hole.place; note("goes to a hole")
	elif what == 5 and ant != null and ant.caste == Ant.Caste.WORKER and not ant.is_abroad and kin.here == 0:
		var place := Founding.nearest_room(Vector2(rng.randf() * home.surface.size.x, rng.randf() * home.surface.size.y), home.surface)
		if place == Vector2.INF or kin.nests.size() > 5: return
		if ant.scene_id == 0: home.go_out(ant)
		if ant.carried == Ant.Carried.LARVA: return
		ant.plant_id = -1; ant.altitude = 0.0; ant.insect_id = -1; ant.carried = Ant.Carried.NOTHING; ant.position = place; goes_to = Vector2.INF; breaks = 20 * 8; note("breaks the ground open")
	elif what == 6:
		# Larvae from the largest nest for one that has just been begun, as if somebody had carried them there.
		var from := all[0]; for one in all: if one.colony.larvae.size() > from.colony.larvae.size(): from = one
		for one in all:
			if one == from or not one.is_unsettled: continue
			for larva: Colony.Larva in from.colony.larvae.filter(func(l: Colony.Larva) -> bool: return l.is_at_home() and l.carrier_id < 0 and l.nurse_id < 0 and not l.is_carried).slice(0, rng.randi_range(1, 4)):
				from.colony.larvae.erase(larva); one.colony.adopt(larva); larva.bed = -1; larva.scene_id = SceneSim.SceneId.NEST; larva.place = one.nest.floor_below(Vector2(one.nest.entrances[0].x, 1.0)) - Vector2(0.0, 0.2)
			note("larvae in a new hole")
	elif what == 7 and kin.nests.size() < 6 and ant != null and not ant.is_abroad and ant.caste == Ant.Caste.WORKER and kin.here == 0:
		founder = Founder.new(kin); founder.eggs = rng.randi_range(0, 12); Founder.in_the_air(kin); note("flies as a young queen")
	elif what == 8 and kin.nests.size() < 6: kin.worlds[0].flown += 1; kin.founds_in = 0.05; note("a queen founds one")
	elif what == 9: watches = rng.randi_range(100, 1600); note("only watches")
	elif what == 10: _keep()
	elif what == 11: twice = rng.randi_range(40, 400); note("fast forward")
	elif what == 12 and ant != null:
		note("your ant dies")
		if ant != home.nest.queen.walker: home._die(ant)
		else: home.lose_queen()
	elif what == 13 and rng.randf() < 0.3 and all.size() > 1:
		var one: World = all[rng.randi_range(0, all.size() - 1)]
		for other: Ant in one.living_ants(): if other.id != one.possessed_id: one._die(other)
		note("a nest dies out")
	else:
		var sent := TickInput.new(); var name_: String = ["send_worm", "send_rain", "send_season", "send_queen", "send_scout", "send_raid"][rng.randi_range(0, 5)]; sent.set(name_, true); note(name_); _tick(sent)


# Kept and taken up again, and both go on in the same way: to the last byte after five seconds.
func _keep() -> void:
	note("is kept"); var again := WorldState.give_back_kin(WorldState.keep(kin))
	if again == null: wrong("a kept family could not be read"); return
	var before := kin
	# All ways through the nests are found anew on that occasion, those to the alarm and away from it as well, and a row of ants lines up anew. So as long as some of them are out of date, or there
	# is alarm or a row, the two do not go on quite alike.
	var settled := true; var ones := before.all_here() + ([before.rivals.world] if before.rivals != null else []); var others := again.all_here() + ([again.rivals.world] if again.rivals != null else [])
	for i in range(ones.size()): settled = settled and ones[i].nest._ways_outdated == 0 and ones[i].nest._ways_changes == ones[i].nest.terrain.changes() and not ones[i].nest.is_alarmed and not ones[i].raids().is_about() and ones[i].leading().row.is_empty(); others[i].nest.ways_built = ones[i].nest.ways_built
	for i in range(ones.size()):
		# Which beds are free is only looked at again when the ground has changed.
		others[i].nest.beds = ones[i].nest.beds.duplicate(); others[i].nest.beds_for = ones[i].nest.beds_for; others[i].nest.beds_at = ones[i].nest.beds_at.duplicate(true); others[i].nest.beds_at_for = ones[i].nest.beds_at_for.duplicate()
	if settled and WorldState.keep(before) != WorldState.keep(again): wrong("the kept one differs at once")
	if rng.randf() < 0.5:
		for i in range(100):
			var told := _thumb(); var same := TickInput.new(told.move, told.dig, told.aim); for key in ["act", "alarm", "strokes", "tugs", "go_on", "fly", "arc"]: same.set(key, told.get(key))
			before.tick(told); again.tick(same)
		for i in range(ones.size()):
			# What is only there for the eye: how often the water has looked different, and by which shaft the cold gets to the brood.
			if ones[i].nest.terrain.water != null: others[i].nest.terrain.water.changes = ones[i].nest.terrain.water.changes
			others[i].frost().gets_to_them = ones[i].frost().gets_to_them
			# Somebody has dug in between, and then the two renew their ways in another order.
			settled = settled and ones[i].nest._ways_outdated == 0 and others[i].nest._ways_outdated == 0
		if WorldState.keep(before) != WorldState.keep(again) and settled: wrong("the kept one goes on differently", kin.all_here().size())
	kin = again


func _tick(told: TickInput) -> void:
	var t := Time.get_ticks_usec()
	if twice > 0: twice -= 1; kin.tick_twice(told)
	else: kin.tick(told)
	var ms := (Time.get_ticks_usec() - t) / 1000.0; took += ms
	if ms > worst: worst = ms; slowest = "%.1f s, after %s" % [tick / 20.0, doing]


func _look() -> void:
	kin.introduce()  # As at the beginning of every tick: the nest that you have just left forgets that one of its ants was yours.
	var all := kin.all_here(); var seen := {}; var larvae := {}; var steered := 0
	for world: World in all + ([kin.rivals.world] if kin.rivals != null else []):
		var nest := world.nest; var mine := kin.rivals == null or world != kin.rivals.world
		if world.surface.land != all[0].surface.land: wrong("a nest on other land")
		if mine and world.possessed_id >= 0:
			steered += 1
			if world != kin.home(): wrong("somebody is steered in another nest", [world.nest_number, kin.home().nest_number])
		for scene: SceneSim in world.scenes:
			for ant in scene.ants:
				if seen.has(ant.id): wrong("an ant in two places", [ant.id, seen[ant.id], world.nest_number, scene.id])
				seen[ant.id] = [world.nest_number, scene.id]
				if ant.scene_id != scene.id: wrong("an ant listed in the wrong scene", [ant.id, ant.scene_id, scene.id, Ant.State.keys()[ant.state]])
				if ant.carried == Ant.Carried.LARVA and (ant.larva == null or ant.larva.carrier_id != ant.id): wrong("an ant carries a larva that is not its own", [ant.id, Ant.State.keys()[ant.state]])
				if ant.larva != null and not ant.larva in world.colony.larvae and ant.carried == Ant.Carried.LARVA and not ant.is_abroad: wrong("an ant carries a larva of nobody", [ant.id, Ant.State.keys()[ant.state]])
				if ant.bound_for != null and not ant.bound_for in all: wrong("an ant on its way to a nest that is gone", ant.id)
				if scene.id == 1 and (ant.position.x < -0.1 or ant.position.y < -0.1 or ant.position.x > world.surface.size.x + 0.1 or ant.position.y > world.surface.size.y + 0.1) and ant.caste != Ant.Caste.WINGED: wrong("an ant beyond the land", [ant.id, ant.position])
				if scene.id == 0 and not (ant.crossing or ant.fall_speed > 0.0 or ant.afloat or ant.was_eaten or ant.is_abroad):
					if ant.segment_index < 0: wrong("no ground under an ant", [ant.id, Ant.State.keys()[ant.state]]); continue
					var kept := Surface.segments_in(nest.terrain, ant.square)
					if ant.segment_index < kept.size() and kept[ant.segment_index].closest_point(ant.position).distance_to(ant.position) > 0.02: suspects[ant.id] = [tick, world]
		for larva in world.colony.larvae:
			if larvae.has(larva): wrong("a larva in two nests", world.nest_number)
			larvae[larva] = true
			if larva.is_carried and larva.carrier_id != Worm.IN_ITS_MOUTH and larva.carrier_id >= 0 and not _has(world, larva): wrong("a larva carried by nobody", [world.nest_number, larva.carrier_id, larva.scene_id])
			# Earth may have been pressed against the wall beside it just now. Then somebody comes for it.
			if larva.is_carried or larva.scene_id != 0 or not nest.terrain.is_solid(nest.terrain.cell_at(larva.place - Vector2(0, 0.15))): buried.erase(larva)
			elif tick - buried.get_or_add(larva, tick) > 400: wrong("a larva in the ground", [world.nest_number, larva.place, larva.bed])
		for store in nest.stores + nest.larders: if store.food < -0.01: wrong("less than nothing in a store", store.food)
		for name_ in ["food", "meat"]:
			var lying := 0.0; for store in (nest.stores if name_ == "food" else nest.larders): lying += store.food
			if absf(lying - world.colony.get(name_)) > world.colony.food_per_crumb() * 0.5 and not world.is_unsettled and world.founding == null: wrong("the heaps and the sum of %s differ" % name_, [world.nest_number, lying, world.colony.get(name_)])
		var worm := world.raids().worm
		if worm != null and worm.head.scene_id == 0 and worm.state < Worm.State.SINKING and not worm.head.crossing and worm.head.segment_index < 0: wrong("the worm off the outline")
	var yours := kin.home().find_ant(kin.home().possessed_id) if kin.home().possessed_id >= 0 else null
	# She may be in the nest of the rivals, or the queen who lives by herself while nobody steers her.
	if yours == null and kin.home().possessed_id >= 0: yours = kin.world().find_ant(kin.home().possessed_id)
	if yours == null and kin.home().possessed_id == kin.home().nest.queen.ant_id and not kin.home().colony.is_queen_dead: yours = kin.home().nest.queen.as_ant()
	if steered > 1: wrong("two ants steered", steered)
	if yours == null and kin.here == 0 and all.any(func(w: World) -> bool: return w.living_ants().any(func(a: Ant) -> bool: return a.caste == Ant.Caste.WORKER and not a.is_abroad)) and not kin.home().founding != null:
		if not suspects.has("nobody"): suspects["nobody"] = [tick, null]
		elif tick - suspects["nobody"][0] > 60: wrong("you are nobody, and there are workers", [kin.home().possessed_id, kin.home().nest_number])
	else: suspects.erase("nobody")


func _has(world: World, larva: Colony.Larva) -> bool:
	var ant := world.find_ant(larva.carrier_id)
	if ant == null and kin.rivals != null: ant = kin.rivals.world.find_ant(larva.carrier_id)
	if ant == null: for one in kin.all_here(): if one.find_ant(larva.carrier_id) != null: ant = one.find_ant(larva.carrier_id)
	return ant != null and ant.larva == larva


# Ground dug away under an ant that has moved already on this tick: it must stand firm again after its next.
func _look_again() -> void:
	for id in suspects.keys():
		if id is String or suspects[id][0] >= tick - 1: continue
		var world: World = suspects[id][1]; suspects.erase(id); var it := world.find_ant(id)
		if it == null or it.scene_id != 0 or it.is_abroad or it.crossing or it.segment_index < 0 or it.fall_speed > 0.0 or it.afloat: continue
		var now := Surface.segments_in(world.nest.terrain, it.square)
		if it.segment_index >= now.size() or now[it.segment_index].closest_point(it.position).distance_to(it.position) > 0.02: wrong("an ant off its outline for longer than a tick", [id, Ant.State.keys()[it.state], world.nest_number, world.stride])


func _initialize() -> void:
	var o := {"seed": 1, "minutes": 8, "ants": 0, "rivals": 1, "alone": 0, "log": 0}
	for a in OS.get_cmdline_user_args(): o[a.get_slice("=", 0)] = int(a.get_slice("=", 1))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); tuning["sim"]["default_seed"] = o["seed"]; rng.seed = o["seed"] * 31 + 7; logs = o["log"] > 0
	tuning["worm"]["first_arrival"] = 60.0; tuning["thieves"]["first_arrival"] = 200.0; tuning["weather"]["first_rain"] = 90.0; tuning["day"]["length"] = 240.0
	var choice := Choice.with(o["ants"] as Choice.Ants)
	if o["rivals"] == 0: choice.left_out.append(Choice.Of.RIVALS)
	kin = Kin.begin(NestPlan.draw_up(o["seed"], false, tuning["nest_plan"], choice.has_garden()), tuning, choice) if o["alone"] == 0 else Kin.begin_alone(tuning, choice)
	if o["alone"] > 0: founder = Founder.new(kin); founder.eggs = 10
	var until := rng.randi_range(200, 600)
	while tick < o["minutes"] * 1200:
		tick += 1
		if kin.is_over(): note("all is over"); break
		if founder != null:
			# She goes on until she is through, or until the thumb does something else by chance.
			if not founder.go_on() or rng.randf() < 0.0008: founder = null
			if kin.is_lost(): note("she is lost"); break
		else: _tick(_next())
		if tick >= until and founder == null: until = tick + rng.randi_range(60, 500); _event()
		_look_again()
		if tick % 10 == 0: _look()
		if tick % 40 == 0:
			for world in kin.all_here(): world.drain_events()
			if kin.rivals != null: kin.rivals.world.drain_events()
	var at := {}
	for world in kin.all_here(): for ant in world.living_ants(): at[ant.id] = [ant.position, ant.scene_id, ant.state]
	doing = "the end"; founder = null
	for k in range(1800 if not kin.is_over() else 0): kin.tick(TickInput.away()); tick += 1; if k % 20 == 0: _look()
	var stuck := []
	for world in kin.all_here(): for ant in world.living_ants(): if at.has(ant.id) and at[ant.id][0].distance_to(ant.position) < 0.01 and at[ant.id][2] == ant.state and ant.state != Ant.State.IDLE and ant.caste == 0: stuck.append([world.nest_number, Ant.State.keys()[ant.state], ant.scene_id, ant.position])
	print("seed %d: %.1f min, %d nests, ants %s, %.1f ms a tick, at worst %.0f ms (%s)\n   did %s" % [o["seed"], tick / 1200.0, kin.all_here().size(), kin.all_here().map(func(w: World) -> int: return w.living_ants().size()), took / maxi(tick, 1), worst, slowest, did])
	for what: String in bad: print("   WRONG %s: %s" % [what, bad[what]])
	print("   stuck: %s, %s" % [stuck, "nothing wrong" if bad.is_empty() else "%d things wrong" % bad.size()]); quit()
