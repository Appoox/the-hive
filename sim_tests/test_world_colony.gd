extends GutTest
# World tests with a colony left to itself (DESIGN.md §3.3, §8, §13): how it starts, workers
# crawling out and home with food, ants born and starved, the ways rebuilt once
# after digging, and the same seed giving the same colony.

const SHIPPED_MAP_PATH := "res://data/maps/handmade_colony.json"
const SHIPPED_TUNING_PATH := "res://data/tuning.json"

# Round numbers: 20 ticks to a second, 2 tiles crawled in one, half of that when
# carrying. An ant eats 0.1 food a second. Nobody is born unless a test says so. The
# ground is small, with the entrance in its middle at (10, 10) and food 4 tiles or
# more from it. Workers are eager: they go out to scout after every rest, and a rest
# is a second.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 1.0, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5},
	"terrain": {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.3,
		"dig_bite_overlap": 0.0, "dig_aim_limit_deg": 45.0, "stroke_dig_time": 0.4},
	"colony": {"starting_ants": 5, "starting_larvae": 0, "starting_food": 100, "egg_interval": 1000.0,
		"intake_time": 100.0, "intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 10.0, "larva_starve_time": 20.0, "food_upkeep_per_ant": 0.1,
		"ant_starve_time_min": 20.0, "ant_starve_time_max": 40.0, "soldier_ratio_default": 0.2, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0, "food_per_crumb": 10, "crumbs_per_dead_ant": 0, "remains_last": 240.0, "egg_share": 0.0, "pupa_share": 0.0, "fed_lasts": 0.0, "life_min": 0.0, "life_max": 0.0},
	"surface": {"width_tiles": 20, "height_tiles": 20, "food_source_count": 4, "food_per_source": 3,
		"food_respawn_interval": 10.0, "food_distance_min": 4.0,
		"food_smell_reach": 0.01, "food_smell_near": 3.0, "food_smell_widening": 0.0, "wind_turn_interval": 1e9, "wind_turn_deg": 0.0,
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
	"foraging": {"idle_walk": 1.0, "idle_rest": 1.0, "idle_speed_mult": 0.5, "scout_chance": 1.0, "join_scent": 10.0,
		"discouraged_time": 0.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
		"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0,
		"wander_noise": 0.6, "search_time": 20.0, "food_reach": 1.0,
		"granary_reach": 1.0, "take_reach": 1.0, "go_on_reach": 3.0},
	"pheromone": {"diffusion_rate": 0.02, "forage_half_life": 60.0, "forage_half_life_in_nest": 60.0, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 1.0, "player_trail_strength": 5.0,
		"gradient_sample_radius": 2.0},
}
# 16 x 6 tiles: one chamber with a flat floor at y = 4 from x = 2 to x = 14. The
# brood is near its left end, the granary in the middle, and the way out up a shaft
# in its right end.
const NEST_MAP := {"width_tiles": 16, "height_tiles": 6,
	"ant_start": [8.0, 3.8], "entrance": [12.5, 0.0], "granary": [8.0, 3.8], "nursery": [4.0, 3.8], "queen": [3.0, 3.8],
	"chambers": [{"centre_x": 8, "floor_y": 4.0, "width": 12, "height": 3}],
	"tunnels": [{"width": 1.0, "points": [[12.5, -2.0], [12.5, 2.0]]}]}


func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


# A copy of TUNING with other values, given as {"section": {"key": value}}.
func _tuned(changes: Dictionary) -> Dictionary:
	var tuning := TUNING.duplicate(true)
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	return tuning


func _world(changes := {}) -> World:
	return World.from_dict(NEST_MAP, _tuned(changes))


# Runs the world for `seconds` and returns every event of it.
func _run(world: World, seconds: float) -> Array[SimEvent]:
	for i in range(roundi(seconds * world.tick_hz)):
		world.tick(TickInput.away())
	return world.drain_events()


func _of_type(events: Array[SimEvent], type: SimEvent.Type) -> Array[SimEvent]:
	return events.filter(func(event: SimEvent) -> bool: return event.type == type)


# Events as plain values, so that two lists of them can be compared.
func _as_data(events: Array[SimEvent]) -> Array:
	return events.map(func(event: SimEvent) -> Array:
		return [event.type, event.scene_id, event.position, event.subject_id])


# --- The start ----------------------------------------------------------------

func test_the_shipped_map_and_tuning_build_a_colony():
	var tuning := _load_json(SHIPPED_TUNING_PATH)
	var world := World.from_dict(_load_json(SHIPPED_MAP_PATH), tuning)
	assert_not_null(world)
	if world == null:
		return
	assert_eq(world.living_ants().size(), int(tuning["colony"]["starting_ants"]))
	assert_eq(world.colony.larvae.size(), int(tuning["colony"]["starting_larvae"]))
	assert_eq(world.colony.food, float(tuning["colony"]["starting_food"]))


func test_the_colony_starts_split_exactly_between_the_castes():
	var world := _world()
	var workers := 0
	for ant in world.living_ants():
		assert_eq(ant.state, Ant.State.IDLE)
		if ant.caste == Ant.Caste.WORKER:
			workers += 1
			assert_almost_eq(ant.position, Vector2(8.0, 4.0), Vector2(1e-3, 1e-3), "workers in the granary")
		else:
			assert_almost_eq(ant.position, Vector2(4.0, 4.0), Vector2(1e-3, 1e-3), "soldiers in the nursery")
	assert_eq(workers, 4, "of 5, at one soldier in five")


# --- Foraging -----------------------------------------------------------------

func test_a_worker_goes_out_and_brings_a_crumb_home():
	var world := _world({"colony": {"starting_ants": 1}})
	var ant := world.living_ants()[0]
	ant.state = Ant.State.FORAGING
	var nest := world.nest
	var out := nest.entrances[0].way.distance_from(ant.square, ant.segment_index) / 2.0
	_run(world, out - 0.5)
	assert_eq(nest.ants.size(), 1, "still on its way")
	_run(world, 1.0)
	assert_eq(nest.ants.size(), 0, "out of the entrance")
	assert_eq(world.surface.ants, [ant] as Array[Ant])
	assert_almost_eq(ant.position.distance_to(Vector2(10, 10)), 1.0, 1.1, "beside it")
	var events: Array[SimEvent] = []
	var seconds := 0.0
	while nest.ants.is_empty() and seconds < 100.0:
		events.append_array(_run(world, 0.05))
		seconds += 0.05
	assert_eq(world.surface.ants.size(), 0, "back within %.1f seconds" % seconds)
	assert_eq(ant.state, Ant.State.RETURNING)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(world.surface.crumbs_left(), 11, "of 4 sources of 3")
	assert_almost_eq(ant.position, Vector2(12.5, 0.1), Vector2(0.9, 0.3), "back in where it went out")
	var home := nest.way_in.distance_from(ant.square, ant.segment_index) / 1.0
	events.append_array(_run(world, home - 1.0))
	assert_eq(_of_type(events, SimEvent.Type.FOOD_DEPOSITED).size(), 0, "carrying, it crawls at half speed")
	var food := world.colony.food
	events = _run(world, 2.0)
	var deposits := _of_type(events, SimEvent.Type.FOOD_DEPOSITED)
	assert_eq(deposits.size(), 1)
	assert_almost_eq(deposits[0].position, Vector2(8.0, 4.0), Vector2(0.4, 1e-3), "in the granary")
	assert_eq(deposits[0].subject_id, ant.id)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(ant.state, Ant.State.FORAGING, "and off again")
	assert_almost_eq(world.colony.food, food + 10.0 - 0.1 * 2.0, 0.02)


func test_a_worker_that_finds_nothing_comes_home_and_stays_for_a_while():
	var world := _world({"colony": {"starting_ants": 1}, "surface": {"food_per_source": 0, "food_per_source_far": 0},
		"foraging": {"search_time": 5.0, "discouraged_time": 30.0}})
	var ant := world.living_ants()[0]
	var trips := 0
	var was_out := false
	for i in range(2000):
		world.tick(TickInput.away())
		assert_eq(ant.carried, Ant.Carried.NOTHING)
		var is_out := not world.surface.ants.is_empty()
		if is_out and not was_out:
			trips += 1
		was_out = is_out
	assert_between(trips, 2, 4, "in 100 seconds")
	assert_eq(_of_type(world.drain_events(), SimEvent.Type.FOOD_DEPOSITED).size(), 0)


func test_an_ant_comes_in_over_the_rim_on_its_own_side():
	var world := _world({"colony": {"starting_ants": 1}})
	var ant := world.living_ants()[0]
	ant.state = Ant.State.FORAGING
	while world.surface.ants.is_empty():
		world.tick(TickInput.away())
	for side: float in [-1.0, 1.0]:
		if world.surface.ants.is_empty():
			world.nest.ants.erase(ant)
			world.surface.add_ant(ant)
		ant.state = Ant.State.RETURNING
		ant.position = Vector2(10.0 + side * 2.0, 10.0)
		for i in range(40):
			if world.nest.ants.is_empty():
				world.tick(TickInput.away())
		assert_eq(world.nest.ants, [ant] as Array[Ant])
		assert_gt((ant.position.x - 12.5) * side, 0.2, "coming from x = %.0f" % (10.0 + side * 2.0))


func test_soldiers_stay_in_the_nest():
	var world := _world({"colony": {"starting_ants": 4, "soldier_ratio_default": 1.0, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0}})
	for i in range(1200):
		world.tick(TickInput.away())
		assert_eq(world.nest.ants.size(), 4)
	assert_ne(world.nest.ants[0].position, world.nest.ants[1].position, "but not all in one place")


func test_a_trail_leads_from_the_food_through_the_entrance_to_the_granary():
	var world := _world({"colony": {"starting_ants": 1}})
	while world.colony.food < 105.0:  # 100 at the start, and a crumb is 10
		world.tick(TickInput.away())
	var nest := world.nest
	for place: Vector2 in [Vector2(12.5, 1.5), Vector2(10.0, 3.7), Vector2(8.3, 3.7)]:
		assert_gt(nest.forage_scent.at(place), 0.1, "at %s in the nest" % place)
	assert_lt(nest.forage_scent.at(Vector2(4.5, 3.7)), 0.01, "and not beyond the granary")
	assert_gt(world.surface.forage_scent.total(), 3.0, "food lies 4 tiles away or more")


# --- Births and deaths --------------------------------------------------------

func test_a_larva_grows_up_into_an_ant_in_the_nursery():
	var world := _world({"colony": {"starting_larvae": 1}})
	var events := _run(world, 5.1)  # Half of its 10 seconds were over at the start.
	var grown := _of_type(events, SimEvent.Type.LARVA_MATURED)
	var born := _of_type(events, SimEvent.Type.ANT_BORN)
	assert_eq(grown.size(), 1)
	assert_eq(born.size(), 1)
	assert_almost_eq(born[0].position, Brood.bed_place(world.nest, 0), Vector2(1e-3, 0.06), "where it lay, in the first bed")
	assert_eq(world.living_ants().size(), 6)
	assert_eq(born[0].subject_id, 5, "the sixth ant's id")
	assert_not_null(world.find_ant(5))


func test_ants_starve_wherever_they_are_and_then_the_colony_is_dead():
	# With this seed some of them are outside when they starve, and some are not.
	var world := _world({"sim": {"default_seed": 2}, "colony": {"starting_food": 0, "starting_larvae": 1},
		"surface": {"food_per_source": 0, "food_per_source_far": 0}})
	var events := _run(world, 19.0)
	assert_eq(_of_type(events, SimEvent.Type.ANT_DIED).size(), 0, "each can go 20 seconds at least")
	assert_false(world.colony.is_dead)
	events = _run(world, 22.0)
	var deaths := _of_type(events, SimEvent.Type.ANT_DIED)
	assert_eq(deaths.size(), 5)
	var ids := []
	var scenes := []
	for death in deaths:
		ids.append(death.subject_id)
		scenes.append(death.scene_id)
	ids.sort()
	assert_eq(ids, [0, 1, 2, 3, 4], "each once")
	assert_has(scenes, SceneSim.SceneId.NEST)
	assert_has(scenes, SceneSim.SceneId.SURFACE)
	assert_eq(world.living_ants().size(), 0)
	assert_eq(_of_type(events, SimEvent.Type.LARVA_DIED).size(), 1)
	assert_true(world.colony.is_dead)


func test_a_dead_colony_stays_dead():
	var world := _world({"colony": {"starting_food": 0}, "surface": {"food_per_source": 0}})
	_run(world, 41.0)
	assert_true(world.colony.is_dead)
	# Even with food and a grown larva in the nest: nobody is left to be colony to.
	world.colony.food = 100.0
	world.colony.larvae.append(Colony.Larva.new(9))
	assert_eq(_run(world, 30.0).size(), 0)
	assert_true(world.colony.is_dead)


func test_a_colony_settles_at_what_its_food_can_feed_and_nobody_starves():
	# DESIGN.md §8.3 and §8.4. One source of 3 crumbs grows back every 10 seconds,
	# which is 3 food a second and feeds 30 ants. The 8 there are at the start give the
	# colony a little more than that for a while, and it does not come in evenly: the
	# queen lays when there is more, and no ant is taken back when there is less.
	var changes := {"colony": {"egg_interval": 5.0, "intake_time": 50.0}, "surface": {"food_source_count": 8}}
	var world := _world(changes)
	var events := _run(world, 300.0)
	assert_between(world.living_ants().size(), 29, 38)
	events.append_array(_run(world, 300.0))
	assert_between(world.living_ants().size(), 29, 38, "and there it stays")
	assert_eq(_of_type(events, SimEvent.Type.ANT_DIED).size(), 0)
	assert_eq(_of_type(events, SimEvent.Type.LARVA_DIED).size(), 0)
	# Then no more food grows back.
	changes["surface"]["food_per_source"] = 0
	assert_true(world.retune(_tuned(changes)))
	_run(world, 30.0)
	assert_gt(world.colony.food, 50.0, "there is enough in store for many larvae")
	assert_eq(_of_type(_run(world, 300.0), SimEvent.Type.ANT_BORN).size(), 0, "but the queen has stopped")
	assert_true(world.colony.is_dead)


func test_ten_workers_and_100_food_survive_5000_ticks():
	# DESIGN.md §13, on the shipped nest and tuning but for these three.
	var tuning := _load_json(SHIPPED_TUNING_PATH)
	tuning["colony"].merge({"starting_ants": 10, "starting_food": 100, "soldier_ratio_default": 0.0, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0}, true)
	var world := World.from_dict(_load_json(SHIPPED_MAP_PATH), tuning)
	for i in range(5000):
		world.tick(TickInput.away())
	assert_false(world.colony.is_dead)
	assert_eq(_of_type(world.drain_events(), SimEvent.Type.ANT_DIED).size(), 0, "all of them")


# --- The ways through the nest ------------------------------------------------

func test_digging_rebuilds_one_way_a_tick_and_each_only_once():
	var world := _world()
	var nest := world.nest
	assert_eq(nest.ways_built, 1)
	_run(world, 1.0)
	assert_eq(nest.ways_built, 1, "nothing dug")
	var opened := 0
	for x in range(3, 13):
		opened += nest.terrain.hollow_out(Vector2(x, 4.3), 0.4)
	assert_gt(opened, 20)
	nest.let_pieces_fall(1.0)  # What hangs free now would open more on the first tick.
	# There is one entrance, the granary, and turns for spoil and for the next bite, of
	# which there are none here.
	var rebuilt: Array[int] = []
	for i in range(8):
		var before := [nest.entrances[0].way, nest.way_in]
		world.tick(TickInput.away())
		rebuilt.append((1 if nest.entrances[0].way != before[0] else 0) + (1 if nest.way_in != before[1] else 0))
	assert_eq(rebuilt.max(), 1, "never two on one tick")
	assert_eq(rebuilt.reduce(func(sum: int, n: int) -> int: return sum + n), 2, "each once, for %d cells in ten places" % opened)
	assert_eq(nest.ways_built, 2)


func test_ants_take_a_way_that_was_just_dug():
	# Two chambers, the entrance in the right one, and soil between them.
	var map := {"width_tiles": 16, "height_tiles": 6, "entrance": [13.0, 0.0], "granary": [3.0, 3.8], "nursery": [3.0, 3.8],
		"ant_start": [3.0, 3.8], "queen": [3.0, 3.8],
		"chambers": [{"centre_x": 4, "floor_y": 4.0, "width": 6, "height": 3},
			{"centre_x": 12, "floor_y": 4.0, "width": 6, "height": 3}],
		"tunnels": [{"width": 1.0, "points": [[13.0, -2.0], [13.0, 2.0]]}]}
	var world := World.from_dict(map, _tuned({"colony": {"starting_ants": 1}}))
	world.living_ants()[0].state = Ant.State.FORAGING
	_run(world, 10.0)
	assert_eq(world.surface.ants.size(), 0, "there is no way out")
	for x in range(6, 11):
		world.nest.terrain.hollow_out(Vector2(x, 3.6), 0.7)
	_run(world, 9.0)
	assert_eq(world.surface.ants.size(), 1, "10 tiles and the shaft at 2 tiles a second")


func test_ways_keep_up_with_somebody_who_digs_all_the_time():
	# Something is dug on every tick, so they are never all up to date. Each still gets its
	# turn.
	var world := _world()
	var nest := world.nest
	var last := {}
	var longest := 0
	for i in range(60):
		nest.terrain.hollow_out(Vector2(3.0 + i * 0.15, 4.3), 0.4)
		world.tick(TickInput.away())
		for way in [nest.entrances[0].way, nest.way_in]:
			var which := 0 if way == nest.entrances[0].way else 1
			if not last.has(which) or last[which][0] != way:
				longest = maxi(longest, i - last[which][1] if last.has(which) else 0)
				last[which] = [way, i]
	assert_lte(longest, 5, "ticks between two of the same")
	assert_gt(last[0][1], 50)
	assert_gt(last[1][1], 50)


# --- New tuning between ticks ---------------------------------------------------

func test_a_living_colony_takes_new_values():
	var world := _world()
	assert_true(world.retune(_tuned({"colony": {"food_upkeep_per_ant": 0.4}})))
	assert_eq(world.nest.ways_built, 1, "nothing about the ways has changed")
	var before := world.colony.food
	_run(world, 1.0)
	assert_almost_eq(before - world.colony.food, 5 * 0.4, 1e-6)
	assert_true(world.retune(_tuned({"movement": {"step_across_reach": 0.5}})))
	assert_eq(world.nest.ways_built, 2, "but how far they step across is part of them")


func test_new_values_are_taken_all_together_or_not_at_all():
	for bad in [[{"colony": {"egg_interval": 0.0, "food_upkeep_per_ant": 0.4}}, "egg_interval must be above 0"],
			[{"surface": {"food_source_count": 9}, "colony": {"food_upkeep_per_ant": 0.4}}, "food_source_count cannot change"],
			[{"foraging": {"stride": 0.0}, "colony": {"food_upkeep_per_ant": 0.4}}, "stride must be above 0"],
			[{"pheromone": {"forage_half_life": 0.0, "forage_half_life_in_nest": 0.0, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1}, "colony": {"food_upkeep_per_ant": 0.4}}, "forage_half_life must be above 0"],
			[{"terrain": {"dig_time_base": 0.0}, "colony": {"food_upkeep_per_ant": 0.4}}, "dig_time_base must be above 0"]]:
		var world := _world()
		assert_false(world.retune(_tuned(bad[0])))
		assert_push_error(bad[1])
		var before := world.colony.food
		_run(world, 1.0)
		assert_almost_eq(before - world.colony.food, 5 * 0.1, 1e-6, "still as it was")


# --- Determinism --------------------------------------------------------------

func test_the_same_seed_gives_a_byte_identical_colony_after_10000_ticks():
	# A colony that goes through everything: births, hunger, and ants coming and
	# going, with the tick order and every draw from the RNG in play. With this seed it
	# loses some ants to hunger and gets over it; with some others it dies out.
	var changes := {"sim": {"default_seed": 6}, "colony": {"starting_food": 30, "egg_interval": 10.0, "starting_larvae": 2,
		"larva_maturation_time": 40.0, "larva_starve_time": 10.0}}
	# Left alone it would never go hungry. So its store is lost, and for a while its
	# ants eat more than comes in.
	var hungry := {"sim": changes["sim"], "colony": changes["colony"].merged({"food_upkeep_per_ant": 0.24})}
	var first := _world(changes)
	var second := _world(changes)
	for i in range(10000):
		if i == 4200:
			for world: World in [first, second]:
				world.colony.food = 0.0
				assert_true(world.retune(_tuned(hungry)))
		elif i == 7200:
			for world: World in [first, second]:
				assert_true(world.retune(_tuned(changes)))
		first.tick(TickInput.away())
		second.tick(TickInput.away())
	var events := first.drain_events()
	for type in [SimEvent.Type.ANT_BORN, SimEvent.Type.ANT_DIED, SimEvent.Type.LARVA_DIED, SimEvent.Type.FOOD_DEPOSITED]:
		assert_gt(_of_type(events, type).size(), 0, "%s happened" % SimEvent.Type.keys()[type])
	assert_true(_as_data(events) == _as_data(second.drain_events()))
	assert_false(first.colony.is_dead)
	assert_true(Fingerprint.of(first) == Fingerprint.of(second))


func test_another_seed_gives_another_colony():
	var first := _world()
	var second := _world({"sim": {"default_seed": 8472}})
	for ant_id in range(5):
		assert_ne(first.find_ant(ant_id).full_reserve, second.find_ant(ant_id).full_reserve)
	assert_false(_as_data(_run(first, 60.0)) == _as_data(_run(second, 60.0)), "nor do their ants come and go alike")


# --- Rejections ---------------------------------------------------------------

func test_a_nest_without_a_place_for_the_colony_is_rejected():
	for key in ["ant_start", "entrance", "granary", "nursery", "queen"]:
		var map := NEST_MAP.duplicate()
		map.erase(key)
		assert_null(World.from_dict(map, TUNING), key)
		assert_push_error("needs \"%s\"" % key)


func test_a_nest_that_is_closed_at_its_entrance_is_rejected():
	var map := NEST_MAP.duplicate()
	map["entrance"] = [5.0, 0.0]
	assert_null(World.from_dict(map, TUNING))
	assert_push_error("closed at its entrance")


func test_missing_sections_are_rejected():
	for section in ["colony", "surface", "foraging", "pheromone"]:
		var tuning := TUNING.duplicate(true)
		tuning.erase(section)
		assert_null(World.from_dict(NEST_MAP, tuning), section)
		assert_push_error("tuning is missing")


func test_a_map_with_no_surface_is_rejected():
	var map := NEST_MAP.duplicate()
	map.erase("chambers")
	map.erase("tunnels")
	assert_null(World.from_dict(map, TUNING))
	assert_push_error("closed at its entrance")
