# Does an entrance dug toward a far find pay? One find 45 tiles to the right, 20 ants at home. The player fetches a few crumbs
# from it, by the first entrance (second=0) or by one that it has dug 30 tiles to the right (second=1). args: second= seeds=a,b,c trips= key=value
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	var second := 0; var seeds := [1, 2, 3, 4]; var trips := 3; var label := ""; var off := Vector2(45, -8)
	for a in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		if k == "second": second = int(v)
		elif k == "seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
		elif k == "trips": trips = int(v)
		elif k == "off": off = Vector2(float(v.get_slice(",", 0)), float(v.get_slice(",", 1)))
		else: tuning[k.get_slice(".", 0)][k.get_slice(".", 1)] = float(v); label += " " + a
	tuning["colony"].merge({"starting_ants": 20, "starting_larvae": 0, "starting_food": 100000, "egg_interval": 1e9}, true)
	tuning["worm"]["first_arrival"] = 1e9  # A raid in the middle would tell nothing about entrances.
	tuning["surface"]["food_respawn_interval"] = 1e9; tuning["nestwork"]["haul_chance"] = 0.0; tuning["nestwork"]["room_per_ant"] = 0.01
	var sums := [0.0, 0.0, 0.0]; var took := 0.0
	for s in seeds:
		tuning["sim"]["default_seed"] = s
		var world := World.from_dict(map, tuning)
		for src in world.surface.sources: src.crumbs = 0
		var food: Vector2 = world.surface.entrances[0].place + off
		for o in world.surface.obstacles: food = o.beside(food, 1.6)
		world.surface.sources[0].position = food; world.surface.sources[0].crumbs = 100000
		if second == 1:
			for leg in [[Vector2(36.8, 4.6), Vector2(57.5, 4.6)], [Vector2(57.5, 4.6), Vector2(59.8, -0.5)]]:
				var n := int(leg[0].distance_to(leg[1]) / 0.2)
				for i in range(n + 1): world.nest.terrain.apply_bite(leg[0].lerp(leg[1], i / float(n)), 0.65, 1e9)
			world.tick(TickInput.new())
			assert(world.nest.entrances.size() == 2)
		var entrance: Entrance = world.nest.entrances[-1]
		var ant := world.find_ant(world.possessed_id); var gap := 0.0; var side := 0; var done := 0; var theirs := 0; var last := 0
		for tick in range(12000):
			var input := TickInput.new()
			if done >= trips: input = TickInput.away()
			elif ant.scene_id == 0:
				var field: DistanceField = world.nest.way_in if ant.carried == 1 else entrance.way
				if ant.crossing or ant.segment_index < 0 or field.way_from(ant.square, ant.segment_index) != DistanceField.Way.HERE:
					ant.facing_gap_time = gap; var before := NestSim.nose_of(ant)
					world._movement.follow(ant, world.nest.terrain, field, 0.05); gap = ant.facing_gap_time
					world._foraging.lay_trail(ant, world.nest, NestSim.nose_of(ant), before.distance_to(NestSim.nose_of(ant)))
				elif ant.carried != 1:
					var along := Vector2(-ant.normal.y, ant.normal.x)
					input = TickInput.new(along if Surface.next_segment(world.nest.terrain, ant.square, Surface.segments_in(world.nest.terrain, ant.square)[ant.segment_index], true).is_empty() else -along)
			else:
				var way := ((entrance.place if ant.carried == 1 else food) - ant.position).normalized()
				var o := world.surface.obstacle_near(ant.position)
				if o != null and o.distance_to(ant.position) < 1.1 and way.dot(o.away_from(ant.position)) < 0.0:
					var away := o.away_from(ant.position); var along := away.orthogonal()
					if side == 0: side = 1 if along.dot(way) >= 0.0 else -1
					way = (along * side + away * (0.8 - o.distance_to(ant.position))).normalized()
				else: side = 0
				input = TickInput.new(way)
			# Crumbs are taken up and stored with the button.
			var deed := world.deed()
			input.act = tick % 4 == 0 and (deed == Handling.Deed.STORE_FOOD or (deed == Handling.Deed.TAKE_FOOD and ant.scene_id == 1))
			world.tick(input)
			for e in world.drain_events():
				if e.type == SimEvent.Type.FOOD_DEPOSITED:
					if e.subject_id == ant.id and done < trips: done += 1; last = tick
					else: theirs += 1
			if tick in [3599, 5999, 11999]: sums[[3599, 5999, 11999].find(tick)] += theirs / float(seeds.size())
		took += last / 20.0 / seeds.size()
	print("%s, find at %s%s: the others brought %.0f in 3 min, %.0f in 5, %.0f in 10; the player's %d trips took %.0f s" % ["second entrance" if second else "first entrance ", off, label, sums[0], sums[1], sums[2], trips, took]); quit()
