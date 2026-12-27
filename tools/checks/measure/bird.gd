# How often a young queen gets away from the bird, by when she turns aside (sim/swarming.gd). -- turns=14 (how close it is then, in tiles, 0 for never, or -1: when it stoops) passes=200 flight.key=value
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); var turns := 14.0; var wanted := 200; var late := 0
	tuning["worm"]["first_arrival"] = 1e9; tuning["weather"]["first_rain"] = 1e9; tuning["flight"].merge({"bird_every": 1.0, "flies_for": 1e9}, true)
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		match key:
			"turns": turns = float(v)
			"passes": wanted = int(v)
			"late": late = int(v)  # and so many ticks after that
			_: tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(v)
	var world := World.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json")), tuning)
	var swarming := world.swarming(); var rng := Rng.new(5); var caught := 0; var passes := 0; var nearest := 0.0; var queen: Ant = null; var side := 0.0; var closest := INF; var seen := 0; var warned := 0.0
	while passes < wanted:
		if queen == null or not queen in world.surface.ants:
			queen = Ant.new(9000 + passes); queen.caste = Ant.Caste.WINGED; queen.is_steered = true; queen.mated = 1.0; queen.position = world.surface.size / 2.0; queen.altitude = Swarming.HIGH; queen.air_speed = swarming.flies_at; queen.reserve = 1e9; queen.full_reserve = 1e9
			world.surface.add_ant(queen); side = 0.0; seen = 0
		var bird := swarming.bird
		var way := Vector2.from_angle(queen.bearing)  # On as she goes, and back to the middle of the land in time.
		if not Rect2(Vector2(20, 15), world.surface.size - Vector2(40, 30)).has_point(queen.position): way = (world.surface.size / 2.0 - queen.position).normalized()
		if bird != null:
			var off := queen.position - bird.position; closest = minf(closest, off.length())
			if (bird.is_stooping if turns < 0.0 else off.length() < turns): seen += 1
			if seen > late and turns != 0.0:
				var across := Vector2.from_angle(bird.bearing).orthogonal()
				if side == 0.0: side = 1.0 if across.dot(Vector2.from_angle(queen.bearing)) >= 0.0 else -1.0
				way = across * side
		queen.move_intent = way
		swarming.update(world, 0.05, rng)
		if not queen in world.surface.ants: caught += 1; passes += 1; closest = INF; swarming.bird = null; swarming.bird_in = 1.0
		elif bird != null and swarming.bird == null: passes += 1; nearest += closest; closest = INF; side = 0.0; seen = 0
	print("turns aside at %.0f tiles, %d ticks late: caught in %d of %d passes; otherwise it came as close as %.1f tiles" % [turns, late, caught, passes, nearest / maxi(passes - caught, 1)]); quit()
