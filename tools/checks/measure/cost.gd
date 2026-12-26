# What a tick costs, in a nest that has grown by itself. args: ants= season=0..3
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	var many := 80
	for a in OS.get_cmdline_user_args():
		if a.begins_with("ants="): many = int(a.get_slice("=", 1))
	tuning["colony"]["starting_ants"] = many; tuning["colony"]["starting_food"] = 4000.0  # Not much more than there ever is: every crumb in a store is looked at now and then.
	var world := World.from_dict(map, tuning)
	var rng := Rng.new(3); var pieces := 0
	while world.room() <= many + 3 and pieces < 60:
		pieces += 1
		var bites := world._digging._plan(world.nest, rng)
		if bites.is_empty(): break
		for b in bites:
			var cells := world.nest.terrain.apply_bite(b.centre, b.radius, 1e9, b.half_height)
			world.nest.terrain.clear_spoil(cells)
	for k in range(1200): world.tick(TickInput.away())
	# What it costs when somebody digs: a player who takes a bite a second.
	if world.nest.bites.is_empty(): world.nest.bites = world._digging._plan(world.nest, rng)
	for doors in [1, 3]:
		while world.nest.entrances.size() < doors:
			var x := 12.0 if world.nest.entrances.size() == 1 else 50.0
			for i in range(60): world.nest.terrain.apply_bite(Vector2(lerpf(29.8, x, i / 59.0), 2.6), 0.6, 1e9)
			for i in range(12): world.nest.terrain.apply_bite(Vector2(x, 2.6 - i * 0.3), 0.6, 1e9)
			world.tick(TickInput.away())
		var ticks: Array[float] = []
		for i in range(600):
			if i % 20 == 0: world.nest.terrain.apply_bite(Vector2(8.0 + i * 0.03, 29.0 - doors * 0.7), 0.65, 1e9)
			var a := Time.get_ticks_usec(); world.tick(TickInput.away()); ticks.append((Time.get_ticks_usec() - a) / 1000.0)
		ticks.sort()
		print("with a bite a second and %d entrances: %.2f ms a tick, 95%% under %.1f, 99%% under %.1f, at most %.1f" % [world.nest.entrances.size(), ticks.reduce(func(x, y): return x + y) / ticks.size(), ticks[570], ticks[594], ticks[-1]])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("season="): world.daytime.days = int(a.get_slice("=", 1)); world.daytime.hour = 0.2; world.seasons().snow = 1.0 if a.ends_with("3") else 0.0
	var all: Array[float] = []; var by := {}; var opened := world.nest.terrain.cells_opened; var built := 0
	for k in range(2400):
		var before := world.nest.ways_built
		var a := Time.get_ticks_usec(); world.tick(TickInput.away()); var took := (Time.get_ticks_usec() - a) / 1000.0
		all.append(took)
		if world.nest.ways_built != before: built += 1; by["built"] = maxf(by.get("built", 0.0), took)
	all.sort()
	var sum := 0.0
	for v in all: sum += v
	print("%d ants (%d outside), %d chambers, %.0f tiles open, %d entrances: %.2f ms a tick, 99%% under %.1f, at most %.1f; ways rebuilt %d times in 2 minutes, at most %.1f ms with it" % [world.living_ants().size(), world.surface.ants.size(),
		world.nest.layout.chambers.size(), world.nest.terrain.open_area(), world.nest.entrances.size(), sum / all.size(), all[int(all.size() * 0.99)], all[-1], built, by.get("built", 0.0)])
	quit()
