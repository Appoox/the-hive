extends GutTest
# Hauling tests (DESIGN.md §4.3): digging leaves spoil, idle workers carry it out load by
# load through the nearest entrance, and it heaps up there.

# Round numbers: 20 ticks to a second, 2 tiles crawled in one, half of that when
# carrying. A load is a quarter of a square tile, 16 cells, and takes a second to gather.
# Whoever has rested takes spoil up. Nobody is born, goes hungry or looks for food.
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
	"nestwork": {"spoil_load": 0.25, "spoil_haul_time": 1.0, "haul_chance": 1.0, "heap_spread": 0.1, "heap_share": 0.0,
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
# x = 2 to x = 22, and the way out up a shaft 1 tile wide around x = 18. About 47 square
# tiles are open.
const NEST_MAP := {"width_tiles": 24, "height_tiles": 6,
	"ant_start": [6.0, 3.8], "entrance": [18.0, 0.0], "granary": [12.0, 3.8], "nursery": [10.0, 3.8], "queen": [9.0, 3.8],
	"chambers": [{"centre_x": 12, "floor_y": 4.0, "width": 20, "height": 2.4}],
	"tunnels": [{"width": 1.0, "points": [[18.0, -2.0], [18.0, 2.0]]}]}

var world: World
var nest: NestSim
# The first entrance, and how much lay there at the start.
var entrance: Entrance
var heap_before: float


func before_each():
	_build()


func _build(changes := {}) -> void:
	var tuning := TUNING.duplicate(true)
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	world = World.from_dict(NEST_MAP, tuning)
	nest = world.nest
	entrance = nest.entrances[0]
	heap_before = entrance.heap


# Digs a bite into the floor at this x, as the player's ant would.
func _dig(x: float) -> void:
	var events: Array[SimEvent] = []
	var centre := Vector2(x, 4.2)
	nest._dug(nest.ants[0], centre, nest.terrain.apply_bite(centre, 0.5, 1000.0), events)


# Lets the colony live for so long, or until `is_done`. Returns the seconds that took.
func _run(seconds: float, is_done := func() -> bool: return false) -> float:
	for i in range(roundi(seconds * 20)):
		if is_done.call():
			return i / 20.0
		world.tick(TickInput.away())
	return seconds


func _spoil_cells() -> int:
	return nest.terrain.materials_snapshot().count(Terrain.TileMaterial.SPOIL_PILE)


# --- What digging leaves -----------------------------------------------------------

func test_a_nest_starts_with_a_heap_of_what_was_dug_for_it():
	assert_almost_eq(entrance.heap, nest.terrain.open_area() / Hauling.HANDFUL, 1e-4)
	assert_between(entrance.heap, 215.0, 250.0, "47 square tiles or so")
	assert_almost_eq(entrance.heap_reach, entrance.radius + 0.1 * pow(entrance.heap, 1.0 / 3.0), 1e-4)
	assert_eq(nest.spoil.size(), 0, "and none of it inside")


func test_the_players_digging_leaves_a_pile_for_every_bite():
	var ant := world.find_ant(world.possessed_id)
	var bites := 0
	for i in range(60):
		world.tick(TickInput.new(Vector2.ZERO, true))
	for event in world.drain_events():
		bites += 1 if event.type == SimEvent.Type.TILE_DUG else 0
	assert_gt(bites, 1)
	assert_eq(ant.carried, Ant.Carried.NOTHING, "the player hauls only by hand")
	var cells := 0
	for pile in nest.spoil:
		cells += pile.cells.size()
	# Some of it may have been fetched already.
	assert_eq(cells, _spoil_cells())
	assert_gt(cells, 30)


# --- Carrying it out ---------------------------------------------------------------

func test_idle_workers_carry_all_of_it_out():
	for x in [8.0, 9.0, 10.0]:
		_dig(x)
	var loads := world._hauling.loads_in(nest)
	assert_between(loads, 7, 12)
	var cells := _spoil_cells()
	assert_gt(cells, 100)
	var took := _run(200.0, func() -> bool: return nest.spoil.is_empty() and nest.ants.all(func(ant: Ant) -> bool: return ant.state == Ant.State.IDLE) \
		and world.surface.ants.is_empty())
	assert_lt(took, 150.0, "%d loads" % loads)
	var carried_out := cells / 64.0 / Hauling.HANDFUL
	assert_almost_eq(entrance.heap, heap_before + carried_out, 1e-4)
	assert_eq(_spoil_cells(), 0, "the ground is clean")
	assert_eq(nest.spoil.size(), 0)
	_run(20.0)
	assert_almost_eq(entrance.heap, heap_before + carried_out, 1e-4, "and then they stop")
	assert_eq(world.surface.ants.size(), 0)
	for ant in nest.ants:
		assert_eq(ant.state, Ant.State.IDLE)
		assert_eq(ant.carried, Ant.Carried.NOTHING)


func test_every_load_taken_and_dropped_is_reported():
	_dig(9.0)
	var loads := world._hauling.loads_in(nest)
	world.drain_events()
	_run(120.0, func() -> bool: return nest.spoil.is_empty() and nest.ants.all(func(ant: Ant) -> bool: return ant.carried == Ant.Carried.NOTHING) and world.surface.ants.is_empty())
	var taken := 0
	var dropped := 0
	for event in world.drain_events():
		if event.type == SimEvent.Type.SPOIL_TAKEN:
			taken += 1
			assert_eq(event.scene_id, SceneSim.SceneId.NEST)
			assert_lt(event.position.distance_to(Vector2(9.0, 4.2)), 0.8, "where it was dug")
		elif event.type == SimEvent.Type.SPOIL_DROPPED:
			dropped += 1
			assert_eq(event.scene_id, SceneSim.SceneId.SURFACE)
			assert_between(event.position.distance_to(entrance.place), entrance.radius + 0.5,
				maxf(entrance.heap_reach, entrance.radius + 1.0) + 0.2, "on the heap, and clear of the hole")
	assert_eq(taken, loads)
	assert_eq(dropped, loads)


func test_the_way_leads_to_the_nearest_dirt():
	_dig(14.0)
	_dig(6.0)
	world.tick(TickInput.away())
	assert_not_null(nest.way_to_spoil)
	for x: float in [7.5, 12.5]:
		var here := Surface.nearest(nest.terrain, Vector2(x, 4.0))
		assert_lt(nest.way_to_spoil.distance_from(here["square"], here["index"]), 2.0)


func test_no_more_ants_fetch_than_there_are_loads():
	_dig(9.0)
	nest.spoil[0].cells = nest.spoil[0].cells.slice(0, 10)  # less than one load
	for i in range(400):
		world.tick(TickInput.away())
		var fetching := 0
		for ant in nest.ants:
			if ant.state == Ant.State.HAULING_SPOIL and ant.carried == Ant.Carried.NOTHING and not nest.spoil.is_empty():
				fetching += 1
		assert_lte(fetching, 1)


func test_a_load_goes_out_by_the_nearest_entrance():
	for y in [1.6, 1.0, 0.4, 0.0]:
		nest.terrain.hollow_out(Vector2(5.0, y), 0.5)
	world.tick(TickInput.away())
	assert_eq(nest.entrances.size(), 2)
	# Dirt that lies right under the new one.
	nest.put_dirt(Vector2(5.0, 2.4), 40)
	var ant := nest.ants[0]
	world._movement.place(ant, nest.terrain, Vector2(4.5, 1.9))
	ant.work_left = 0.0
	assert_false(world._hauling.gather(ant, nest, 0.05).is_empty())
	assert_eq(ant.carried, Ant.Carried.SPOIL)
	assert_eq(ant.entrance_id, nest.entrances[1].id)


func test_hungry_ants_leave_it_lying():
	_dig(9.0)
	world.colony.food = 0.0
	_run(10.0)
	for ant in nest.ants:
		assert_ne(ant.state, Ant.State.HAULING_SPOIL)
	assert_eq(entrance.heap, heap_before)


func test_soldiers_do_not_work():
	_build({"colony": {"soldier_ratio_default": 1.0, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0}})
	_dig(9.0)
	_run(20.0)
	assert_eq(nest.spoil.size(), 1)


func test_a_hauler_that_the_player_goes_on_as_keeps_its_load():
	_dig(9.0)
	var hauler: Ant = null
	for i in range(1000):
		world.tick(TickInput.away())
		for ant in nest.ants:
			if ant.carried == Ant.Carried.SPOIL:
				hauler = ant
		if hauler != null:
			break
	assert_not_null(hauler)
	world.possessed_id = hauler.id
	world.tick(TickInput.new())
	assert_eq(hauler.carried, Ant.Carried.SPOIL)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_DIRT)
	world.tick(TickInput.away())
	assert_eq(hauler.state, Ant.State.HAULING_SPOIL, "left alone it carries it out")


# --- Tuning ------------------------------------------------------------------------

func test_missing_and_impossible_values_are_rejected():
	var tuning: Dictionary = TUNING["nestwork"].duplicate()
	tuning.erase("spoil_load")
	assert_null(Hauling.from_dict(tuning, TUNING["terrain"]))
	assert_push_error("missing \"spoil_load\"")
	assert_null(Hauling.from_dict(TUNING["nestwork"].merged({"spoil_load": 0.0}, true), TUNING["terrain"]))
	assert_push_error("spoil_load must be above 0")
	assert_null(Hauling.from_dict(TUNING["nestwork"].merged({"haul_chance": 2.0}, true), TUNING["terrain"]))
	assert_push_error("haul_chance must be at most 1")
