extends GutTest
# Entrance tests (DESIGN.md §10.3, §15.3): a shaft dug up through the top of the ground
# is a way out, where it comes out on the surface, and which entrance ants go by.

# Round numbers: 20 ticks to a second, 2 tiles crawled in one, half of that when
# carrying. Nobody is born, goes hungry, or goes out unless a test says so, and scent
# neither spreads nor fades.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 1.2, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5},
	"terrain": {"cells_per_tile": 8, "dig_time_base": 0.2, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.5,
		"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0, "stroke_dig_time": 0.4},
	"colony": {"starting_ants": 5, "starting_larvae": 0, "starting_food": 1e5, "egg_interval": 1e6,
		"intake_time": 100.0, "intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 10.0, "larva_starve_time": 20.0, "food_upkeep_per_ant": 0.1,
		"ant_starve_time_min": 20.0, "ant_starve_time_max": 40.0, "soldier_ratio_default": 0.2, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0, "food_per_crumb": 10, "crumbs_per_dead_ant": 0, "remains_last": 240.0, "egg_share": 0.0, "pupa_share": 0.0, "fed_lasts": 0.0, "life_min": 0.0, "life_max": 0.0},
	"surface": {"width_tiles": 60, "height_tiles": 40, "food_source_count": 1, "food_per_source": 3,
		"food_respawn_interval": 1e6, "food_distance_min": 15.0, "food_smell_reach": 0.01, "food_smell_near": 3.0, "food_smell_widening": 0.0, "wind_turn_interval": 1e9, "wind_turn_deg": 0.0,
		"food_per_source_far": 3, "stone_count": 0, "stone_radius_min": 1.0, "stone_radius_max": 2.0, "twig_count": 0,
		"twig_length_min": 5.0, "twig_length_max": 10.0, "twig_radius": 0.3, "earth_steepness": 0.6},
	"worm": {"first_arrival": 1e9, "spawn_interval": 1e9, "spawn_interval_min": 1.0, "spawn_interval_decay": 1.0, "health_first": 60.0,
		"first_few": 0, "weakest": 1.0, "health_per_ant": 0.0, "health_most": 200.0, "damage_per_second": 15.0, "retreat_health_pct": 0.2, "move_speed": 1.5, "nest_speed_mult": 1.0, "meal": 3.0,
		"crumbs_per_bite": 5.0, "crumbs_fill": 0.5, "ant_fill": 0.25, "bite_time": 1.0, "bite_reach": 0.8, "snap_rest": 5.0, "patience": 5.0, "starve_time": 0.0, "comes_back_after": 0.0, "hungry_vigour": 1.0, "smell_reach": 0.0, "scent_strength": 0.0, "digs_from": 99, "searches_for": 30.0, "digs_chance": 0.0, "dig_speed": 0.6, "through_time": 20.0, "crumbs_most": 0},
	"combat": {"soldier_health": 40.0, "soldier_damage_per_second": 8.0, "soldier_attack_range": 1.0, "soldier_holds": 1.0, "soldier_heal_time": 90.0,
		"worm_sight": 3.0, "dares_from": 0.0, "roused_time": 4.0, "worm_felt": 5.0, "messenger_speed": 1.3, "messenger_rest": 45.0, "messenger_felt_from": 3.5},
	"queen": {"stroll_speed": 0.0, "hurry_speed": 1.0, "rest_time": 10.0, "sees_worm_from": 5.0, "sees_crumb_from": 4.0, "moves_speed": 0.0, "led_pace": 0.5, "fills_out_in": 300.0},
	"nestwork": {"spoil_load": 0.25, "spoil_haul_time": 1.0, "haul_chance": 0.0, "heap_spread": 0.1, "heap_share": 0.0,
		"room_per_ant": 0.01, "worker_dig_speed": 0.5, "dig_chance": 0.0, "chamber_width_max": 12.0,
		"chamber_spacing": 4.4, "close_time": 1.0, "tunnel_width_max": 1.45, "tunnel_width_most": 3.0, "scrape_rate": 1.0, "dirt_reach": 4.0, "player_load": 0.5, "plug_radius": 0.85},
	"foraging": {"idle_walk": 1.0, "idle_rest": 1.0, "idle_speed_mult": 0.5, "scout_chance": 0.0, "join_scent": 1e6,
		"discouraged_time": 0.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
		"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0,
		"wander_noise": 0.3, "search_time": 20.0, "food_reach": 1.0, "granary_reach": 1.0, "take_reach": 1.0, "go_on_reach": 3.0},
	"pheromone": {"diffusion_rate": 0.0, "forage_half_life": 1e9, "forage_half_life_in_nest": 1e9, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 1.0, "player_trail_strength": 5.0,
		"gradient_sample_radius": 2.0},
}
# 24 x 6 tiles: one chamber with a flat floor at y = 4 and its roof at y = 1.6, from
# x = 2 to x = 22, and the way out up a shaft 1 tile wide around x = 18.
const NEST_MAP := {"width_tiles": 24, "height_tiles": 6,
	"ant_start": [6.0, 1.8], "entrance": [18.0, 0.0], "granary": [12.0, 3.8], "nursery": [10.0, 3.8], "queen": [9.0, 3.8],
	"chambers": [{"centre_x": 12, "floor_y": 4.0, "width": 20, "height": 2.4}],
	"tunnels": [{"width": 1.0, "points": [[18.0, -2.0], [18.0, 2.0]]}]}

var world: World
var nest: NestSim
var surface: SurfaceSim
# The player's.
var ant: Ant


func before_each():
	world = World.from_dict(NEST_MAP, TUNING)
	nest = world.nest
	surface = world.surface
	ant = world.find_ant(world.possessed_id)


# Digs a shaft 1 tile wide from the chamber to the top around this x, as somebody might.
func _dig_shaft(x: float) -> void:
	for y in [1.6, 1.0, 0.4, 0.0]:
		nest.terrain.hollow_out(Vector2(x, y), 0.5)
	world.tick(TickInput.away())


func _run(seconds: float, input := TickInput.away()) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input)


# --- Opening one ----------------------------------------------------------------

func test_at_first_there_is_the_one_that_the_map_names():
	assert_eq(nest.entrances.size(), 1)
	assert_eq(nest.entrances[0].x, 18.0)
	assert_eq(nest.entrances[0].place, Vector2(30, 20), "in the middle of the surface")
	assert_almost_eq(nest.entrances[0].radius, 0.5, 0.1, "as wide as the shaft is at the top")
	assert_same(surface.entrances, nest.entrances, "the same ones for both scenes")


func test_a_shaft_dug_up_comes_out_as_far_off_on_the_surface():
	for x: float in [6.0, 21.0]:
		before_each()
		_dig_shaft(x)
		assert_eq(nest.entrances.size(), 2, "at x = %.0f" % x)
		var opened := nest.entrances[1]
		assert_almost_eq(opened.x, x, 0.1)
		assert_almost_eq(opened.place, Vector2(30.0 + x - 18.0, 20.0), Vector2(0.1, 1e-4))
		assert_eq(nest.entrances[0].place, Vector2(30, 20), "the first stays where it is")
		_run(1.0)
		assert_eq(nest.entrances.size(), 2, "and it is opened once")


func test_a_tunnel_that_ends_below_the_top_opens_nothing():
	nest.terrain.hollow_out(Vector2(6, 1.6), 0.5)
	nest.terrain.hollow_out(Vector2(6, 1.0), 0.5)
	_run(0.2)
	assert_eq(nest.entrances.size(), 1)


func test_an_opening_dug_wider_is_still_the_same_entrance():
	_dig_shaft(6.0)
	var before := nest.entrances[1].radius
	nest.terrain.hollow_out(Vector2(6.8, 0.2), 0.5)
	_run(0.2)
	assert_eq(nest.entrances.size(), 2)
	assert_gt(nest.entrances[1].radius, before + 0.2, "but a larger hole")


func test_one_that_is_filled_up_in_its_middle_goes_on_beside_it():
	for x: float in [5.0, 5.8, 6.6, 7.4]:
		_dig_shaft(x)
	assert_eq(nest.entrances.size(), 2)
	var hole := nest.entrances[1]
	var was := hole.x
	nest.terrain.fill_in(Vector2(was, 0.1), 0.5)
	assert_true(Surface.rims_at(nest.terrain, was).is_empty(), "there is ground where its middle was")
	_run(0.5)
	assert_eq(nest.entrances.size(), 2)
	assert_false(hole.is_fallen_in)
	assert_ne(hole.x, was)
	assert_eq(Surface.rims_at(nest.terrain, hole.x).size(), 2)
	world.movement().place(ant, nest.terrain, Vector2(hole.x, 1.8))
	assert_lt(hole.way.distance_from(ant.square, ant.segment_index), INF, "and there is a way out")


# A chamber of its own in the ground, 2 tiles high, that is not joined to the other.
func _bunker(x: float) -> void:
	nest.terrain.fill_cells(nest.terrain.open_cells_in(Vector2(x, 2.8), 3.0, func(off: Vector2) -> bool: return absf(off.x) < 2.0))
	nest.terrain.hollow_out(Vector2(x, 2.6), 0.9)


func test_one_that_is_dug_up_from_a_place_without_a_way_to_the_nest_is_gone_as_soon_as_everybody_is_out():
	_bunker(5.0)
	for other: Ant in nest.ants.duplicate():
		world.movement().place(other, nest.terrain, Vector2(12.0, 3.8))
	world.movement().place(ant, nest.terrain, Vector2(5.0, 3.0))
	_dig_shaft(5.0)
	assert_eq(nest.entrances.size(), 2)
	var hole := nest.entrances[1]
	assert_true(hole.is_fallen_in, "nobody goes in there any more")
	assert_true(hole.is_falling_in, "but yours is still inside")
	assert_lt(nest.distance_to(hole, ant), INF, "and can get out")
	world.go_out(ant)
	ant.position = hole.place + Vector2(4.0, 0.0)
	_run(3.0, TickInput.new())
	assert_false(hole.is_falling_in)
	assert_eq(nest.distance_to(hole, nest.ants[0]), INF)


func test_but_not_if_something_is_kept_there():
	_bunker(5.0)
	var store := NestSim.Store.new(Vector2(5.0, 3.0))
	store.food = 20.0
	nest.stores.append(store)
	_dig_shaft(5.0)
	assert_eq(nest.entrances.size(), 2)
	assert_false(nest.entrances[1].is_fallen_in)


func test_one_that_is_filled_up_altogether_is_gone():
	_dig_shaft(6.0)
	var hole := nest.entrances[1]
	for other in nest.ants:
		world.movement().place(other, nest.terrain, Vector2(6.0, 1.8))
		other.entrance_id = hole.id
	nest.terrain.fill_cells(nest.terrain.open_cells_in(Vector2(6.0, 0.5), 1.2, func(off: Vector2) -> bool: return off.y < 0.6))
	_run(3.0, TickInput.new(Vector2.UP))
	assert_true(hole.is_fallen_in)
	assert_not_null(hole.way, "nobody has to know that there is none")
	assert_eq(hole.way.distance_from(ant.square, ant.segment_index), INF)
	_dig_shaft(6.0)
	_run(4.0)
	assert_lt(nest.entrances[1].way.distance_from(ant.square, ant.segment_index), INF, "until somebody digs there again")


func test_the_player_digs_up_and_walks_out_there():
	# The player's ant hangs from the chamber's roof at x = 6, under 1.6 tiles of ground.
	for i in range(200):
		if ant.is_through:
			break
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_true(ant.is_through)
	for i in range(100):
		if ant.scene_id == SceneSim.SceneId.SURFACE:
			break
		world.tick(TickInput.new(Vector2.UP))
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_eq(ant.entrance_id, 1)
	assert_almost_eq(ant.position, Vector2(18, 20), Vector2(0.8, 0.8), "12 tiles left of the first, as in the nest")


# --- Going by one -----------------------------------------------------------------

func test_ants_go_home_by_the_entrance_they_came_out_of():
	_dig_shaft(6.0)
	for entrance: Entrance in nest.entrances:
		var other := nest.entrances[1 - entrance.id]
		var forager := nest.ants[1 + entrance.id]
		forager.state = Ant.State.FORAGING
		forager.entrance_id = entrance.id
		for i in range(400):
			if forager.scene_id == SceneSim.SceneId.SURFACE:
				break
			world.tick(TickInput.away())
		assert_almost_eq(forager.position.distance_to(entrance.place), entrance.radius, 0.15, "out by entrance %d" % entrance.id)
		# It turns for home right beside the other one.
		forager.position = other.place + Vector2(0, 3)
		forager.bearing = 0.0
		forager.state = Ant.State.RETURNING
		for i in range(400):
			if forager.scene_id == SceneSim.SceneId.NEST:
				break
			world.tick(TickInput.away())
		assert_eq(forager.scene_id, SceneSim.SceneId.NEST)
		assert_almost_eq(forager.position.x, entrance.x, 0.8, "and home by entrance %d" % entrance.id)


func test_one_that_has_brought_food_goes_out_again_where_it_came_in():
	_dig_shaft(6.0)
	var carrier := nest.ants[1]
	nest.ants.erase(carrier)
	surface.add_ant(carrier)
	carrier.entrance_id = 1
	carrier.position = nest.entrances[1].place + Vector2(0, 2)
	carrier.carried = Ant.Carried.FOOD
	carrier.state = Ant.State.RETURNING
	_run(20.0)
	assert_eq(carrier.carried, Ant.Carried.NOTHING)
	assert_eq(carrier.state, Ant.State.FORAGING)
	assert_eq(carrier.entrance_id, 1, "although the other one is nearer to the granary")


func test_followers_go_out_by_the_entrance_that_the_trail_runs_through():
	_dig_shaft(6.0)
	var rng := Rng.new(3)
	var foraging := Foraging.from_dict(TUNING["foraging"], TUNING["pheromone"])
	for case: Array in [[0.0, 0.0, 0.0, 0.0], [0.0, 5.0, 0.95, 1.0], [5.0, 0.0, 0.0, 0.05], [2.0, 2.0, 0.4, 0.6], [1.0, 2.0, 0.65, 0.9]]:
		before_each()
		_dig_shaft(6.0)
		nest.forage_scent.lay(Vector2(nest.entrances[0].x, Foraging.TRAIL_DEPTH), case[0])
		nest.forage_scent.lay(Vector2(nest.entrances[1].x, Foraging.TRAIL_DEPTH), case[1])
		# At x = 14 the first is nearer.
		var idler := nest.ants[1]
		world._movement.place(idler, nest.terrain, Vector2(14, 3.8))
		var by_the_new := 0
		for i in range(1000):
			foraging._leave_by_trail(idler, nest, rng)
			by_the_new += idler.entrance_id
		assert_between(by_the_new / 1000.0, case[2], case[3], "trails of %s and %s" % [case[0], case[1]])


func test_scouts_go_out_by_the_nearest():
	_dig_shaft(6.0)
	for case: Array in [[4.0, 1], [8.0, 1], [16.0, 0], [21.0, 0]]:
		var scout := nest.ants[1]
		world._movement.place(scout, nest.terrain, Vector2(case[0], 3.8))
		assert_eq(nest.nearest_entrance(scout).id, case[1], "from x = %.0f" % case[0])


func test_an_entrance_that_an_ant_cannot_get_to_is_not_chosen():
	# A pit in the top of the ground, 0.6 tiles above the chamber's roof.
	nest.terrain.hollow_out(Vector2(6, 0.2), 0.5)
	_run(0.1)
	assert_eq(nest.entrances.size(), 2, "it is an opening")
	var idler := nest.ants[1]
	assert_eq(nest.distance_to(nest.entrances[1], idler), INF)
	nest.forage_scent.lay(Vector2(6, 0.5), 50.0)
	var foraging := Foraging.from_dict(TUNING["foraging"], TUNING["pheromone"])
	for i in range(50):
		foraging._leave_by_trail(idler, nest, Rng.new(i))
		assert_eq(idler.entrance_id, 0)


func test_the_player_goes_on_as_the_worker_nearest_to_where_it_went_out():
	_dig_shaft(6.0)
	nest.ants.erase(ant)
	ant.entrance_id = 1
	surface.add_ant(ant)
	ant.position = Vector2(18, 24)
	var places := {1: 20.0, 2: 16.0, 3: 7.0}
	for ant_id: int in places:
		world._movement.place(world.find_ant(ant_id), nest.terrain, Vector2(places[ant_id], 3.8))
	ant.reserve = 0.0
	world.colony.food = 0.0
	world.tick(TickInput.new())
	assert_eq(world.possessed_id, 3, "the one at x = 7, under the entrance at x = 6")
