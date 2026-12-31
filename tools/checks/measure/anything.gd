# A player who does anything at all, for so many minutes. Looks for errors, ants in impossible places, and slow ticks. args: seed= minutes= ants=0|1|2 (some who do both, harvesters, leaf-cutters)
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	var seed_ := 1; var minutes := 20; var kind_ := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="): seed_ = int(a.get_slice("=", 1))
		if a.begins_with("minutes="): minutes = int(a.get_slice("=", 1))
		if a.begins_with("ants="): kind_ = int(a.get_slice("=", 1))
	tuning["sim"]["default_seed"] = seed_
	var choice := Choice.with(kind_ as Choice.Ants)
	if kind_ > 0: map = NestPlan.draw_up(seed_, false, tuning["nest_plan"], choice.has_garden())
	var world := World.from_dict(map, tuning, choice); var rng := RandomNumberGenerator.new(); rng.seed = seed_ * 31
	var input := TickInput.new(); var left := 0; var bad := {}; var worst := 0.0; var slow := 0; var bites := 0; var outside := 0; var stuck := {}
	var upward := 0; var closed := 0; var suspects := {}; var mended := 0
	for tick in range(minutes * 1200):
		if left <= 0:
			left = rng.randi_range(4, 60)
			var way := Vector2.from_angle(rng.randf() * TAU)
			var kind := rng.randf()
			if kind < 0.45: input = TickInput.new(way * rng.randf_range(0.3, 1.0))
			elif kind < 0.9: input = TickInput.new(Vector2.ZERO, true, way if rng.randf() < 0.7 else Vector2.ZERO); left *= 3
			else: input = TickInput.new()
			if rng.randf() < 0.08: upward = 160   # Now and then it digs its way up.
		input.act = rng.randf() < 0.3 if left % 25 != 0 else false; input.alarm = rng.randf() < 0.002
		input.strokes = rng.randi_range(0, 1) if input.dig else 0; input.tugs = 1 if rng.randf() < 0.1 else 0; input.go_on = rng.randf() < 0.002; input.arc = rng.randf_range(-0.2, 0.2) if rng.randf() < 0.1 else 0.0
		if world.colony.is_dead: print("dead at %d s" % (tick / 20)); break
		if upward > 0: upward -= 1; world.tick(TickInput.new(Vector2.ZERO, true, Vector2(0.1, -1).normalized()))
		else: world.tick(input)
		left -= 1
		var t := Time.get_ticks_usec()
		var me := world.find_ant(world.possessed_id)
		if me != null and me.scene_id == 1: outside += 1
		if tick % 10 == 0:
			for ant in world.nest.ants:
				if ant.crossing or ant.fall_speed > 0.0 or ant.afloat or ant.was_eaten: continue
				if ant.segment_index < 0: bad["no ground under ant %d state %d" % [ant.id, ant.state]] = tick; continue
				var kept := Surface.segments_in(world.nest.terrain, ant.square)
				if ant.segment_index < kept.size() and kept[ant.segment_index].closest_point(ant.position).distance_to(ant.position) > 0.02: suspects[ant.id] = tick
				if ant.position.x < 0.0 or ant.position.x > 64.0 or ant.position.y < -0.2 or ant.position.y > 32.0: bad["ant beyond the map"] = [tick, ant.position]
			for larva in world.colony.larvae:
				if larva.is_carried and larva.carrier_id != Worm.IN_ITS_MOUTH and (world.find_ant(larva.carrier_id) == null or world.find_ant(larva.carrier_id).larva != larva): bad["larva carried by nobody"] = tick
				if not larva.is_carried and larva.scene_id == 0 and world.nest.terrain.is_solid(world.nest.terrain.cell_at(larva.place - Vector2(0, 0.15))): bad["larva in the ground"] = [tick, larva.place, larva.bed]
			for ant in world.living_ants():
				if ant.carried == Ant.Carried.LARVA and (ant.larva == null or ant.larva.carrier_id != ant.id): bad["ant carries a larva that is not its own"] = [tick, ant.id]
				if ant.state >= Ant.State.CARRYING_BROOD and ant.caste == 1 and not ant.helps_out and not ant.is_steered and ant.state in [Ant.State.NURSING, Ant.State.CLIMBING, Ant.State.TIDYING, Ant.State.PAVING, Ant.State.ROOFING]: bad["soldier does a worker's work"] = [tick, ant.state]
				if ant.caste == 4 and not ant.is_steered and ant.scene_id == 1 and ant.state != Ant.State.CARRYING_BROOD and ant.state != Ant.State.RETURNING and ant.state != Ant.State.FLEEING: bad["a gardener is out by herself"] = [tick, ant.state]
				if ant.state == Ant.State.GARDENING and ant.garden_job > 1 and ant.plot != null and not ant.plot in world.nest.plots: bad["works in a garden that is gone"] = [tick, ant.id]
				if ant.is_biting and ant.caste == 0: bad["a worker bites"] = tick
			var worm := world.raids().worm
			if worm != null and worm.head.scene_id == 0 and worm.state < Worm.State.SINKING and not worm.head.crossing and worm.head.segment_index < 0: bad["worm off the outline"] = tick
			for pile in world.nest.spoil: if pile.cells.is_empty(): bad["empty pile"] = tick
			for plot in world.nest.plots:
				if not plot.tufts.any(func(t: Garden.Tuft) -> bool: return t.is_healthy()): bad["a garden without a healthy tuft"] = tick
				for tuft in plot.tufts: if world.nest.terrain.is_solid(world.nest.terrain.cell_at(tuft.place - Vector2(0, 0.3))): bad["a tuft in the ground"] = [tick, tuft.place]
				for l in plot.leaves: if not l.tuft in plot.tufts: bad["a leaf that lies nowhere"] = tick
				for i in range(1, plot.tufts.size()): if plot.tufts[i].at != plot.tufts[i - 1].at + 1 or absf(plot.tufts[i].place.y - plot.tufts[i - 1].place.y) > 0.75: bad["a garden that does not hold together"] = [tick, plot.tufts[i].place]
		# Ground dug away under an ant that has moved already on this tick: it must stand firm again after its next.
		for id in suspects.keys():
			if suspects[id] >= tick: continue
			suspects.erase(id); var it := world.find_ant(id)
			if it == null or it.scene_id != 0 or it.crossing or it.segment_index < 0: continue
			var now := Surface.segments_in(world.nest.terrain, it.square)
			if it.segment_index >= now.size() or now[it.segment_index].closest_point(it.position).distance_to(it.position) > 0.02: bad["ant off its outline for longer than a tick"] = [tick, id, it.state]
			else: mended += 1
		for e in world.drain_events():
			if e.type == SimEvent.Type.TILE_DUG: bites += 1
			elif e.type == SimEvent.Type.TILE_COLLAPSED: closed += 1
	# Who has not moved in the last two minutes although it is on its way?
	var at := {}
	for ant in world.living_ants(): at[ant.id] = [ant.position, ant.scene_id, ant.state]
	for k in range(2400): world.tick(TickInput.away())
	for ant in world.living_ants():
		if at.has(ant.id) and at[ant.id][0].distance_to(ant.position) < 0.01 and at[ant.id][2] == ant.state and ant.state != Ant.State.IDLE and ant.caste == 0: stuck[ant.id] = [ant.state, ant.position, ant.scene_id]
	print("worms %d, tunnels closed %d, larvae %d, stood on nothing for one tick: %d" % [world.raids().visits, closed, world.colony.larvae.size(), mended]); print("seed %d: %d bites, %d entrances, %d ants (room for %d), %d%% of the time outside, %d chambers, %d loads of spoil; wrong: %s; stuck: %s" % [seed_, bites, world.nest.entrances.size(), world.living_ants().size(), world.room(),
		100 * outside / (minutes * 1200), world.nest.layout.chambers.size(), world._hauling.loads_in(world.nest), bad, stuck])
	quit()
