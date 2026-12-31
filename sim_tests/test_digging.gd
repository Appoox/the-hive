extends GutTest
# Digging tests (DESIGN.md §4.4, §8.3): how many ants the nest has room for, a queen who
# waits when it is crowded, and workers who then widen chambers and dig new ones.

# Round numbers: 20 ticks to a second, 4 tiles crawled in one. Whoever has rested takes up
# work, and workers dig as fast as the player's ant: a bite in half a second. Nobody goes
# out, and nobody goes hungry unless a test says so.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 4.0, "turn_rate": 20.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 1.3, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5},
	"terrain": {"cells_per_tile": 8, "dig_time_base": 0.5, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.5,
		"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0, "stroke_dig_time": 0.4},
	"colony": {"starting_ants": 5, "starting_larvae": 0, "starting_food": 1e5, "egg_interval": 1.0,
		"intake_time": 1e6, "intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 5.0, "larva_starve_time": 20.0, "food_upkeep_per_ant": 0.1,
		"ant_starve_time_min": 20.0, "ant_starve_time_max": 40.0, "soldier_ratio_default": 0.2, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0, "food_per_crumb": 10, "crumbs_per_dead_ant": 0, "remains_last": 240.0, "egg_share": 0.0, "pupa_share": 0.0, "fed_lasts": 0.0, "life_min": 0.0, "life_max": 0.0},
	"surface": {"width_tiles": 80, "height_tiles": 40, "food_source_count": 1, "food_per_source": 0,
		"food_respawn_interval": 1e6, "food_distance_min": 15.0, "food_smell_reach": 0.01, "food_smell_near": 3.0, "food_smell_widening": 0.0, "wind_turn_interval": 1e9, "wind_turn_deg": 0.0,
		"food_per_source_far": 0, "stone_count": 0, "stone_radius_min": 1.0, "stone_radius_max": 2.0, "twig_count": 0,
		"twig_length_min": 5.0, "twig_length_max": 10.0, "twig_radius": 0.3, "earth_steepness": 0.6},
	"worm": {"first_arrival": 1e9, "spawn_interval": 1e9, "spawn_interval_min": 1.0, "spawn_interval_decay": 1.0, "health_first": 60.0,
		"first_few": 0, "weakest": 1.0, "health_per_ant": 0.0, "health_most": 200.0, "damage_per_second": 15.0, "retreat_health_pct": 0.2, "move_speed": 1.5, "nest_speed_mult": 1.0, "meal": 3.0,
		"crumbs_per_bite": 5.0, "crumbs_fill": 0.5, "ant_fill": 0.25, "bite_time": 1.0, "bite_reach": 0.8, "snap_rest": 5.0, "patience": 5.0, "starve_time": 0.0, "comes_back_after": 0.0, "hungry_vigour": 1.0, "smell_reach": 0.0, "scent_strength": 0.0, "digs_from": 99, "searches_for": 30.0, "digs_chance": 0.0, "dig_speed": 0.6, "through_time": 20.0, "crumbs_most": 0},
	"combat": {"soldier_health": 40.0, "soldier_damage_per_second": 8.0, "soldier_attack_range": 1.0, "soldier_holds": 1.0, "soldier_heal_time": 90.0,
		"worm_sight": 3.0, "dares_from": 0.0, "roused_time": 4.0, "worm_felt": 5.0, "messenger_speed": 1.3, "messenger_rest": 45.0, "messenger_felt_from": 3.5},
	"queen": {"stroll_speed": 0.0, "hurry_speed": 1.0, "rest_time": 10.0, "sees_worm_from": 5.0, "sees_crumb_from": 4.0, "moves_speed": 0.0, "led_pace": 0.5, "fills_out_in": 300.0},
	"nestwork": {"spoil_load": 0.25, "spoil_haul_time": 0.0, "haul_chance": 0.0, "heap_spread": 0.1, "heap_share": 0.0,
		"room_per_ant": 5.0, "worker_dig_speed": 1.0, "dig_chance": 1.0, "chamber_width_max": 12.0,
		"chamber_spacing": 4.4, "close_time": 1.0, "tunnel_width_max": 1.45, "tunnel_width_most": 3.0, "scrape_rate": 1.0, "dirt_reach": 4.0, "player_load": 0.5, "plug_radius": 0.85},
	"foraging": {"idle_walk": 1.0, "idle_rest": 0.5, "idle_speed_mult": 0.5, "scout_chance": 0.0, "join_scent": 1e6,
		"discouraged_time": 0.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
		"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0,
		"wander_noise": 0.3, "search_time": 20.0, "food_reach": 1.0, "granary_reach": 1.0, "take_reach": 1.0, "go_on_reach": 3.0},
	"pheromone": {"diffusion_rate": 0.0, "forage_half_life": 1e9, "forage_half_life_in_nest": 1e9, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 1.0, "player_trail_strength": 5.0,
		"gradient_sample_radius": 2.0},
}
# 40 x 24 tiles: a shaft 1.25 tiles wide around x = 20 down to y = 9, and two chambers off
# it: one to the right with its floor at 5, and one to the left with its floor at 10. Each
# goes 6 tiles from the shaft. A rock lies to the right of the upper one.
const NEST_MAP := {"width_tiles": 40, "height_tiles": 24,
	"ant_start": [22.0, 4.8], "entrance": [20.0, 0.0], "granary": [23.0, 4.8], "nursery": [17.0, 9.8], "queen": [16.0, 9.8],
	"chambers": [{"centre_x": 23, "floor_y": 5.0, "width": 6, "height": 1.6}, {"centre_x": 17, "floor_y": 10.0, "width": 6, "height": 1.6}],
	"tunnels": [{"width": 1.25, "points": [[20.0, -2.0], [20.0, 9.0]]}],
	"rocks": [{"centre": [31.0, 4.4], "radius": [1.5, 1.5]}]}

var world: World
var nest: NestSim


func before_each():
	_build()


func _build(changes := {}, map := NEST_MAP) -> void:
	var tuning := TUNING.duplicate(true)
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	world = World.from_dict(map, tuning)
	nest = world.nest


func _run(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


func _diggers() -> int:
	return nest.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.DIGGING).size()


# --- Room --------------------------------------------------------------------------

func test_there_is_room_for_an_ant_in_so_many_tiles_of_open_ground():
	var open := nest.terrain.open_area()
	assert_between(open, 26.0, 33.0, "two chambers of 6 x 1.6 and 10 tiles of shaft")
	assert_eq(world.room(), floori(open / 5.0))
	nest.terrain.hollow_out(Vector2(26.5, 4.2), 0.8)
	assert_gt(nest.terrain.open_area(), open + 0.5, "whoever dug it")
	assert_eq(world.room(), floori(nest.terrain.open_area() / 5.0))


func test_the_queen_waits_while_it_is_crowded_and_lays_as_soon_as_it_is_not():
	# Room for 6 or so and 5 ants, and nobody digs.
	_build({"nestwork": {"dig_chance": 0.0}})
	world.colony.intake = 1000.0
	_run(30.0)
	var room := world.room()
	assert_eq(world.living_ants().size() + world.colony.larvae.size(), room, "no more than there is room for")
	assert_true(nest.is_crowded)
	# Room for one more, dug by somebody.
	for x in [26.5, 27.3, 28.1]:
		nest.terrain.hollow_out(Vector2(x, 4.2), 0.8)
	assert_gt(world.room(), room)
	_run(0.1)
	assert_eq(world.living_ants().size() + world.colony.larvae.size(), room + 1)


# --- Who digs ----------------------------------------------------------------------

func test_nobody_digs_while_there_is_room():
	_build({"nestwork": {"room_per_ant": 1.0}})
	var open := nest.terrain.open_area()
	_run(20.0)
	assert_eq(_diggers(), 0)
	assert_eq(nest.terrain.open_area(), open)


func test_one_worker_digs_when_it_is_crowded():
	_build({"nestwork": {"room_per_ant": 8.0}})
	assert_lt(world.room(), 5)
	var open := nest.terrain.open_area()
	var most := 0
	for i in range(400):
		world.tick(TickInput.away())
		most = maxi(most, _diggers())
	assert_eq(most, 1, "one at a time")
	assert_gt(nest.terrain.open_area(), open + 4.0)
	var digger: Array[Ant] = nest.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.DIGGING)
	for ant in digger:
		assert_eq(ant.caste, Ant.Caste.WORKER)
	assert_gt(nest.spoil.size(), 3, "and leaves spoil")


func test_they_stop_once_there_is_room_and_the_work_is_done():
	# As it is there is room for 4, and one more piece of work makes room for the fifth.
	_build({"nestwork": {"room_per_ant": 7.0, "haul_chance": 1.0, "spoil_load": 1.0}})
	assert_eq(world.room(), 4)
	_run(150.0)
	assert_gt(world.room(), 5)
	assert_eq(nest.bites.size(), 0)
	assert_eq(_diggers(), 0)
	var open := nest.terrain.open_area()
	_run(20.0)
	assert_eq(nest.terrain.open_area(), open)


func test_hungry_ants_stop_digging_and_others_go_on_with_it_later():
	_build({"nestwork": {"room_per_ant": 8.0}})
	while nest.bites.size() < 4 or _diggers() == 0:
		world.tick(TickInput.away())
	world.colony.food = 0.0
	_run(1.0)
	assert_eq(_diggers(), 0)
	var left := nest.bites.size()
	assert_gt(left, 0)
	world.colony.food = 1e5
	_run(20.0)
	assert_lt(nest.bites.size(), left)


func test_when_the_digger_becomes_the_players_ant_somebody_else_goes_on():
	_build({"nestwork": {"room_per_ant": 8.0}})
	while _diggers() == 0:
		world.tick(TickInput.away())
	for ant in nest.ants:
		if ant.state == Ant.State.DIGGING:
			world.possessed_id = ant.id
	for i in range(200):
		world.tick(TickInput.new())
	assert_eq(_diggers(), 0 if nest.bites.is_empty() else 1)
	assert_ne(world.find_ant(world.possessed_id).state, Ant.State.DIGGING)
	assert_gt(nest.terrain.cells_opened, 0)


# --- What they dig -----------------------------------------------------------------

# Everything that is dug in this many pieces of work, one after the other, as if somebody
# had taken the bites at once.
func _dig_everything(pieces: int, seed_number: int) -> int:
	var rng := Rng.new(seed_number)
	var done := 0
	for i in range(pieces):
		var bites := world._digging._plan(nest, rng)
		if bites.is_empty():
			break
		for bite in bites:
			nest.terrain.apply_bite(bite.centre, bite.radius, 1e6, bite.half_height)
		done += 1
	return done


func test_a_nest_grows_in_low_chambers_with_walls_between_them():
	for seed_number in range(12):
		_build()
		assert_gt(_dig_everything(8, seed_number), 4, "seed %d" % seed_number)
		var terrain := nest.terrain
		assert_eq(nest.entrances.size(), 1)
		assert_eq(Surface.openings(terrain).size(), 1, "nothing breaks through the top")
		for chamber in nest.layout.chambers:
			var shaft_x := nest.layout.shaft_x(chamber.floor_y)
			assert_lte((chamber.far_end - shaft_x) * chamber.side, 12.0 + Digging.SHAFT_WANDER, "not too wide")
			# From near the shaft to near the end: open from floor to roof, and ground above
			# and below.
			var x := shaft_x + chamber.side * 1.2
			while (chamber.far_end - x) * chamber.side > 1.0:
				for height in [0.2, 0.8, 1.35]:
					assert_false(terrain.is_solid(terrain.cell_at(Vector2(x, chamber.floor_y - height))), "seed %d, chamber at %.1f, x = %.1f" % [seed_number, chamber.floor_y, x])
				for height in [-0.3, -0.9, 1.8, 2.4]:
					assert_true(terrain.is_solid(terrain.cell_at(Vector2(x, chamber.floor_y - height))), "seed %d, wall by the chamber at %.1f, x = %.1f" % [seed_number, chamber.floor_y, x])
				x += chamber.side * 0.5


func test_no_two_nests_grow_alike():
	var shapes := {}
	for seed_number in range(6):
		_build()
		_dig_everything(6, seed_number)
		shapes[hash(nest.terrain.materials_snapshot())] = true
	assert_gt(shapes.size(), 3)


func test_everything_that_is_dug_can_be_reached():
	_dig_everything(10, 5)
	nest.build_ways(world._movement)
	var ant := nest.ants[0]
	for chamber in nest.layout.chambers:
		world._movement.place(ant, nest.terrain, Vector2(chamber.far_end - chamber.side, chamber.floor_y - 0.1))
		assert_almost_eq(ant.position.y, chamber.floor_y, 0.15, "on its floor")
		assert_lt(nest.distance_to(nest.entrances[0], ant), 60.0, "the chamber at %.1f" % chamber.floor_y)


# Digs a tunnel 1.2 tiles high right across the map at this height, on both sides of the
# shaft, as the player might.
func _dig_across_the_map(y: float) -> void:
	for x in range(6, 35):
		for off in [0.0, 0.5]:
			nest.terrain.hollow_out(Vector2(x + off, y), 0.6)


func test_nothing_is_dug_into_a_rock_or_close_to_what_somebody_else_has_dug():
	# The upper chamber ends at x = 26 and the rock begins at 29.5: too little for a wall
	# and anything worth digging. And 0.6 tiles above where the roof of the next chamber
	# would be, the player has dug a tunnel.
	for seed_number in range(8):
		_build()
		_dig_across_the_map(11.6)
		_dig_everything(20, seed_number)
		var terrain := nest.terrain
		for x in range(7, 34):
			if absi(x - 20) > 2:
				for y in [10.6, 12.6, 13.2]:
					assert_true(terrain.is_solid(terrain.cell_at(Vector2(x, y))), "seed %d: the wall by the tunnel at (%d, %.1f)" % [seed_number, x, y])
		assert_true(terrain.is_solid(terrain.cell_at(Vector2(28.9, 4.2))), "and beside the rock")
		assert_gt(nest.layout.deepest().floor_y, 14.0, "but the shaft goes on down through that tunnel")


func test_a_chamber_that_workers_dig_has_a_level_floor_and_roof():
	_dig_everything(1, 0)
	_dig_everything(6, 1)
	for chamber: Digging.Chamber in nest.layout.chambers.slice(2):
		var x := nest.layout.shaft_x(chamber.floor_y) + chamber.side * 1.5
		while (chamber.far_end - x) * chamber.side > 1.2:
			var ant := nest.ants[0]
			for side in [1.0, -1.0]:
				world._movement.place(ant, nest.terrain, Vector2(x, chamber.floor_y - 0.8 + side * 0.7))
				assert_almost_eq(ant.position.y, chamber.floor_y - 0.8 + side * 0.8, 0.07, "at x = %.1f" % x)
			x += chamber.side * 0.2


func test_bites_that_somebody_else_has_taken_are_left_out():
	_build({"nestwork": {"room_per_ant": 8.0}})
	while nest.bites.size() < 3:
		world.tick(TickInput.away())
	for bite in nest.bites:
		nest.terrain.apply_bite(bite.centre, bite.radius, 1e6, bite.half_height)
	world.tick(TickInput.away())
	assert_eq(nest.bites.size(), 0, "all at once")


func test_with_nowhere_left_to_dig_the_colony_makes_do():
	# Rock all round.
	var map := NEST_MAP.duplicate(true)
	map["rocks"] = [{"centre": [33, 7], "radius": [6, 9]}, {"centre": [7, 7], "radius": [6, 9]}, {"centre": [20, 19], "radius": [19, 7.5]}]
	_build({"nestwork": {"room_per_ant": 8.0}}, map)
	_run(20.0)
	assert_eq(_diggers(), 0)
	assert_true(nest.is_crowded)
	assert_eq(world.living_ants().size(), 5)


# --- Tuning ------------------------------------------------------------------------

func test_missing_and_impossible_values_are_rejected():
	var tuning: Dictionary = TUNING["nestwork"].duplicate()
	tuning.erase("room_per_ant")
	assert_null(Digging.from_dict(tuning))
	assert_push_error("missing \"room_per_ant\"")
	assert_null(Digging.from_dict(TUNING["nestwork"].merged({"worker_dig_speed": 0.0}, true)))
	assert_push_error("worker_dig_speed must be above 0")
	assert_null(Digging.from_dict(TUNING["nestwork"].merged({"dig_chance": 1.5}, true)))
	assert_push_error("dig_chance must be at most 1")
