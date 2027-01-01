extends GutTest
# Brood tests (DESIGN.md §8.2, §15.4): where larvae lie, who fetches one that lies about and
# puts it to bed, and what becomes of one that is carried.

# Round numbers: 20 ticks to a second, 2 tiles crawled in one, half of that when carrying.
# Nobody scouts, nobody goes hungry and the queen lays nothing unless a test says so.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 1.2, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5},
	"terrain": {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.5,
		"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0, "stroke_dig_time": 0.4},
	"colony": {"starting_ants": 5, "starting_larvae": 3, "starting_food": 1e5, "egg_interval": 1e6,
		"intake_time": 100.0, "intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 1000.0, "larva_starve_time": 2000.0, "food_upkeep_per_ant": 0.1,
		"ant_starve_time_min": 20.0, "ant_starve_time_max": 40.0, "soldier_ratio_default": 0.2, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0, "food_per_crumb": 10, "crumbs_per_dead_ant": 0, "remains_last": 240.0, "egg_share": 0.0, "pupa_share": 0.0, "fed_lasts": 0.0, "life_min": 0.0, "life_max": 0.0},
	"surface": {"width_tiles": 40, "height_tiles": 40, "food_source_count": 1, "food_per_source": 3,
		"food_respawn_interval": 1e6, "food_distance_min": 10.0,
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
	"foraging": {"idle_walk": 1.0, "idle_rest": 1.0, "idle_speed_mult": 0.5, "scout_chance": 0.0, "join_scent": 1e6,
		"discouraged_time": 0.0, "stride": 1.0, "sniff_angle_deg": 45.0, "trail_turn_deg": 25.0, "scent_floor": 0.2,
		"trail_loyalty": 2.0, "bend_share": 0.5, "homeward_pull": 0.1, "crosswind_pull": 0.0,
		"wander_noise": 0.6, "search_time": 20.0, "food_reach": 1.0,
		"granary_reach": 1.0, "take_reach": 1.0, "go_on_reach": 3.0},
	"pheromone": {"diffusion_rate": 0.0, "forage_half_life": 1e9, "forage_half_life_in_nest": 1e9, "trail_full": 1e9, "alarm_half_life": 20.0, "alarm_diffusion_rate": 2.0, "worm_half_life": 15.0, "worm_diffusion_rate": 0.0, "alarm_lay_time": 5.0, "alarm_threshold": 0.3, "uproar_from": 0.01, "player_alarm_strength": 40.0, "ant_alarm_strength": 8.0, "death_alarm_burst": 10.0, "entrance_transfer_rate": 0.1, "ai_trail_strength": 1.0, "player_trail_strength": 5.0,
		"gradient_sample_radius": 2.0},
}
# 26 x 12 tiles. The nursery is the lower chamber, with its floor at y = 9 from x = 10 to
# x = 24 and its middle at x = 16; the queen sits at x = 21. The granary is the upper one, and
# a shaft at x = 12 leads up through it.
const NEST_MAP := {"width_tiles": 26, "height_tiles": 12,
	"ant_start": [5.0, 3.8], "entrance": [12.0, 0.0], "granary": [6.0, 3.8], "nursery": [16.0, 8.8], "queen": [21.0, 8.8],
	"chambers": [{"centre_x": 7, "floor_y": 4.0, "width": 10, "height": 1.6}, {"centre_x": 17, "floor_y": 9.0, "width": 14, "height": 1.6}],
	"tunnels": [{"width": 1.1, "points": [[12.0, -2.0], [12.0, 3.4], [12.0, 8.4]]}]}
const FLOOR_Y := 9.0

var world: World
var ant: Ant


func before_each():
	_build()


func _build(changes := {}) -> void:
	var tuning := TUNING.duplicate(true)
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	world = World.from_dict(NEST_MAP, tuning)
	ant = world.find_ant(world.possessed_id)


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


# The same until `is_done` says so, for 60 seconds at most. Returns whether it did.
func _wait_until(is_done: Callable) -> bool:
	for i in range(1200):
		if is_done.call():
			return true
		world.tick(TickInput.new())
	return false


# Touches the button for taking up and putting down.
func _touch() -> void:
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	world.tick(TickInput.new())


func _put(at: Vector2) -> void:
	world._movement.place(ant, world.nest.terrain, at)


# --- Beds -----------------------------------------------------------------------------

func test_the_first_brood_lies_in_beds_beside_the_middle_of_the_nursery():
	var larvae := world.colony.larvae
	assert_eq(larvae.map(func(larva: Colony.Larva) -> int: return larva.bed), [0, 1, 2])
	for i in range(3):
		assert_almost_eq(larvae[i].place.y, FLOOR_Y, 0.02, "on the floor")
		assert_almost_eq(larvae[i].place.x, 16.0 + [-0.8, 0.8, -1.6][i], 1e-4, "left and right by turns")


func test_the_first_brood_grows_up_one_after_the_other():
	var ages := world.colony.larvae.map(func(larva: Colony.Larva) -> float: return larva.growth)
	assert_eq(ages, [750.0, 500.0, 250.0])


func test_a_free_bed_near_the_middle_is_taken_first():
	var larvae := world.colony.larvae
	larvae[0].bed = -1
	world.brood().put_to_bed(larvae[2], world.colony, world.nest)
	assert_eq(larvae[2].bed, 0)


func test_when_the_floor_is_full_larvae_lie_on_top_of_each_other():
	# The floor goes from the shaft to the end of the chamber, but for the queen's own place.
	var in_a_row := 0
	while Brood.bed_place(world.nest, in_a_row).y > FLOOR_Y - 0.1:
		in_a_row += 1
	assert_between(in_a_row, 8, 12)
	assert_almost_eq(Brood.bed_place(world.nest, in_a_row), Brood.bed_place(world.nest, 0) - Vector2(0, 0.35), Vector2(1e-4, 1e-4))
	assert_eq(Brood.room_in(world.nest), in_a_row * Brood.ROWS)


# --- Workers ---------------------------------------------------------------------------

func test_a_worker_takes_the_larva_that_the_queen_has_laid_to_bed():
	_build({"colony": {"egg_interval": 1.0, "food_per_larva": 1.0}})
	world.colony.intake = 100.0
	assert_true(_wait_until(func() -> bool: return world.colony.larvae.size() == 4))
	world.colony.intake = 0.0
	var laid := world.colony.larvae[3]
	assert_almost_eq(laid.place, Vector2(21.95, FLOOR_Y), Vector2(1e-3, 0.02), "behind her")
	var events := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_LAID)
	assert_eq(events.size(), 1)
	assert_eq(events[0].subject_id, laid.id)
	assert_eq(laid.bed, -1)
	assert_true(_wait_until(func() -> bool: return laid.is_carried), "somebody comes for it")
	assert_ne(laid.carrier_id, ant.id, "not the player's ant")
	assert_eq(world.find_ant(laid.carrier_id).carried, Ant.Carried.LARVA)
	assert_true(_wait_until(func() -> bool: return laid.bed == 3))
	assert_almost_eq(laid.place, Brood.bed_place(world.nest, 3), Vector2(1e-4, 1e-4))
	for other in world.living_ants():
		assert_ne(other.state, Ant.State.CARRYING_BROOD, "and it is idle again")


func test_a_larva_that_lies_about_in_the_nest_is_fetched():
	var larva := world.colony.larvae[1]
	larva.bed = -1
	larva.place = Vector2(3.0, 4.0)  # In the upper chamber.
	assert_true(_wait_until(func() -> bool: return larva.bed == 1), "from the upper chamber to its bed")
	assert_almost_eq(larva.place, Brood.bed_place(world.nest, 1), Vector2(1e-4, 1e-4))


func test_only_one_ant_goes_for_a_larva_and_it_is_the_nearest_idle_worker():
	var larva := world.colony.larvae[1]
	larva.bed = -1
	larva.place = Vector2(3.0, 4.0)
	_wait(1.0)
	var carriers := world.living_ants().filter(func(other: Ant) -> bool: return other.state == Ant.State.CARRYING_BROOD)
	assert_eq(carriers.size(), 1)
	assert_eq(carriers[0].caste, Ant.Caste.WORKER)


func test_a_worker_outside_that_comes_past_a_larva_brings_it_home():
	var larva := world.colony.larvae[0]
	larva.bed = -1
	larva.scene_id = SceneSim.SceneId.SURFACE
	larva.place = Vector2(23, 20)
	var other := world.nest.ants[1]
	world.go_out(other)
	other.state = Ant.State.FORAGING
	other.position = Vector2(23.5, 20.5)
	other.stride_left = 0.0
	assert_true(_wait_until(func() -> bool: return larva.is_carried))
	assert_eq(larva.carrier_id, other.id)
	_wait(0.5)
	assert_almost_eq(larva.place, other.position, Vector2(1e-4, 1e-4), "it goes along")
	assert_true(_wait_until(func() -> bool: return larva.bed >= 0), "home and to bed")
	assert_eq(larva.scene_id, SceneSim.SceneId.NEST)


func test_when_the_ant_that_carries_a_larva_dies_it_stays_where_it_was():
	var larva := world.colony.larvae[0]
	var other := world.nest.ants[2]
	world.brood().take(other, larva)
	other.state = Ant.State.CARRYING_BROOD
	_wait(0.2)
	var place := other.position
	world._die(other)
	assert_false(larva.is_carried)
	assert_eq(larva.carrier_id, -1)
	assert_almost_eq(larva.place, place, Vector2(0.1, 0.1))
	assert_true(_wait_until(func() -> bool: return larva.bed >= 0), "until another fetches it")


# --- What becomes of them ---------------------------------------------------------------

func test_a_larva_that_is_carried_or_lies_outside_does_not_grow():
	var larvae := world.colony.larvae
	world.brood().take(ant, larvae[0])
	larvae[1].bed = -1
	larvae[1].scene_id = SceneSim.SceneId.SURFACE
	larvae[1].place = Vector2(5, 5)
	var before := larvae.map(func(larva: Colony.Larva) -> float: return larva.growth)
	_wait(10.0)
	assert_eq(larvae[0].growth, before[0])
	assert_eq(larvae[1].growth, before[1])
	assert_almost_eq(larvae[2].growth, before[2] + 10.0, 1e-6)
	assert_almost_eq(larvae[0].hunger, 10.0, 1e-6)


func test_a_larva_turns_into_an_ant_where_it_lies_but_not_in_anybodys_jaws():
	var larva := world.colony.larvae[0]
	world.brood().take(ant, larva)
	larva.growth = 1000.0
	_wait(1.0)
	assert_eq(world.living_ants().size(), 5)
	_put(Vector2(8.0, 3.8))
	_touch()
	assert_eq(world.living_ants().size(), 6, "as soon as it has been put down")
	assert_almost_eq(world.living_ants()[5].position, Vector2(8.0, 4.0), Vector2(0.1, 0.1))


# --- The player's button ----------------------------------------------------------------

func test_the_player_takes_up_a_larva_and_puts_it_to_bed():
	var larva := world.colony.larvae[1]
	_put(Vector2(17.4, 8.8))
	assert_eq(world.deed(), Handling.Deed.TAKE_LARVA)
	_touch()
	assert_eq(ant.carried, Ant.Carried.LARVA)
	assert_eq(ant.larva, larva, "the nearest")
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_LARVA)
	_put(Vector2(14.0, 8.8))
	_touch()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(larva.bed, 1, "in the nursery it goes to bed")
	assert_almost_eq(larva.place, Brood.bed_place(world.nest, 1), Vector2(1e-4, 1e-4))


func test_the_player_can_put_a_larva_down_anywhere():
	var larva := world.colony.larvae[1]
	_put(Vector2(16.8, 8.8))
	_touch()
	_put(Vector2(8.0, 3.8))
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	assert_almost_eq(larva.place, Vector2(8.0, 3.75), Vector2(0.01, 0.01), "it lies just there")
	assert_eq(larva.bed, -1)


func test_a_held_button_does_one_thing_only():
	_put(Vector2(16.8, 8.8))
	var input := TickInput.new()
	input.act = true
	for i in range(40):
		world.tick(input)
	assert_eq(ant.carried, Ant.Carried.LARVA, "it is not put down again")


func test_the_player_feeds_the_queen_and_she_lays_at_once():
	ant.carried = Ant.Carried.FOOD
	_put(Vector2(20.5, 8.8))
	assert_eq(world.deed(), Handling.Deed.FEED_QUEEN)
	var food := world.colony.food
	_touch()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_almost_eq(world.colony.food, food, 1.0, "the crumb was for her and not for the store")
	assert_eq(world.colony.larvae.size(), 3, "first she eats it")
	_wait(1.5)
	assert_eq(world.colony.larvae.size(), 4)
	var types := world.drain_events().map(func(event: SimEvent) -> int: return event.type)
	assert_lt(types.find(SimEvent.Type.QUEEN_FED), types.find(SimEvent.Type.LARVA_LAID))
	assert_gte(types.find(SimEvent.Type.QUEEN_FED), 0)


func test_a_queen_who_has_been_fed_waits_for_room():
	ant.carried = Ant.Carried.FOOD
	_put(Vector2(20.5, 8.8))
	world._digging.room_per_ant = 100.0
	_touch()
	_wait(3.0)
	assert_eq(world.colony.larvae.size(), 3)
	world._digging.room_per_ant = 0.01
	_wait(0.1)
	assert_eq(world.colony.larvae.size(), 4)


func test_the_player_takes_a_crumb_out_of_the_store():
	_put(Vector2(6.5, 3.8))
	assert_eq(world.deed(), Handling.Deed.TAKE_FOOD)
	var food := world.colony.food
	_touch()
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_almost_eq(world.colony.food, food - 10.0, 1.0)
	assert_eq(world.deed(), Handling.Deed.STORE_FOOD, "or puts it back")


func test_a_crumb_that_is_put_down_on_the_way_is_brought_to_the_store_by_another():
	ant.carried = Ant.Carried.FOOD
	_put(Vector2(9.5, 3.8))
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_FOOD)
	_touch()
	assert_eq(world.nest.loose_crumbs.size(), 1)
	assert_eq(world.deed(), Handling.Deed.TAKE_FOOD, "it can be taken up again")
	_put(Vector2(22.0, 8.8))
	world.drain_events()
	assert_true(_wait_until(func() -> bool: return world.nest.loose_crumbs.is_empty()))
	assert_true(_wait_until(func() -> bool:
		return world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.FOOD_DEPOSITED)))


func test_where_there_is_nothing_to_do_the_button_does_nothing():
	_put(Vector2(2.5, 3.8))
	assert_eq(world.deed(), Handling.Deed.NONE)
	_touch()
	assert_eq(ant.carried, Ant.Carried.NOTHING)


# --- The same run twice -------------------------------------------------------------------

func test_a_hole_in_the_floor_of_the_nursery_does_not_take_the_brood_down():
	# As the worm does it: it breaks right through the middle of the floor.
	var nest := world.nest
	for i in range(6):
		nest.terrain.hollow_out(Vector2(16.0, 9.2 + 0.4 * i), 0.5)
	assert_gt(nest.floor_below(Vector2(16.0, 8.8)).y, 10.5)
	assert_true(_wait_until(func() -> bool: return world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0 and nest.nursery.x != 16.0)))
	assert_almost_eq(nest.floor_below(nest.nursery).y, FLOOR_Y, 0.3, "it is beside the hole now")
	assert_between(absf(nest.nursery.x - 16.0), 0.5, 2.0)
	for larva in world.colony.larvae:
		assert_gt(larva.bed, -1)
		assert_almost_eq(larva.place.y, FLOOR_Y, 0.3)


func test_nobody_lies_on_a_ramp_that_leads_up_from_the_end_of_the_floor():
	_build()
	var nest := world.nest
	# From the left end of the nursery up to the left.
	for i in range(60):
		nest.terrain.hollow_out(Vector2(10.6 - i * 0.1, FLOOR_Y - 0.75 - i * 0.07), 0.75)
	assert_lt(nest.floor_ends(Vector2(nest.nursery.x, FLOOR_Y)).x, 8.0, "one could take that for the floor")
	for bed in range(Brood.room_in(nest) * 2):
		var place := Brood.bed_place(nest, bed)
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, 0.15))), "bed %d at %s" % [bed, place])
	# Nor is anything stored there.
	var on_floor := Vector2(nest.nursery.x, FLOOR_Y)
	assert_lt(absf(nest.lies_at(on_floor, 5.0).y - FLOOR_Y), 0.8, "at the foot of it")
	assert_almost_eq(nest.lies_at(on_floor, 5.0).x, 9.5, 1.0)
	assert_almost_eq(nest.lies_at(on_floor, 20.0), Vector2(20.0, FLOOR_Y), Vector2(0.01, 0.01), "and elsewhere just where it should")
	assert_gt(nest.floor_ends(on_floor, NestSim.RAMP).x, 8.0)


func test_nor_on_one_that_leads_down():
	_build()
	var nest := world.nest
	for i in range(40):
		nest.terrain.hollow_out(Vector2(10.9 - i * 0.1, FLOOR_Y - 0.6 + i * 0.06), 0.6)
	var on_floor := Vector2(nest.nursery.x, FLOOR_Y)
	assert_lt(nest.floor_ends(on_floor).x, 8.5)
	for bed in range(Brood.room_in(nest) * 2):
		assert_lt(Brood.bed_place(nest, bed).y, FLOOR_Y + NestSim.RAMP + 0.1)
	assert_lt(nest.lies_at(on_floor, 5.0).y, FLOOR_Y + NestSim.RAMP + 0.1)


func test_when_the_nursery_is_filled_up_the_brood_goes_elsewhere():
	_build()
	var nest := world.nest
	var was := nest.nursery
	nest.terrain.fill_cells(nest.terrain.open_cells_in(was, 3.0, func(_off: Vector2) -> bool: return true))
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(was)))
	_wait(1.0)
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(nest.nursery)), "it is at %s now" % nest.nursery)
	for bed in range(4):
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(Brood.bed_place(nest, bed) - Vector2(0.0, 0.15))))


func test_they_are_not_stacked_up_through_the_ceiling():
	_build()
	var nest := world.nest
	# A hole that is no wider than a shaft, with a ceiling.
	nest.terrain.hollow_out(Vector2(3.0, 9.0), 0.6)
	nest.terrain.hollow_out(Vector2(3.0, 9.5), 0.6)
	nest.nursery = Vector2(3.0, 9.3)
	for bed in range(20):
		var place := Brood.bed_place(nest, bed)
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, 0.15))), "bed %d at %s" % [bed, place])


func test_a_queen_with_her_back_to_a_wall_lays_at_the_foot_of_it():
	_build()
	var nest := world.nest
	var her := nest.queen
	for side: float in [-1.0, 1.0]:
		for off: float in [0.1, 0.4, 0.8, 3.0]:
			her.place = Vector2(23.9 - off, FLOOR_Y)
			her.side = side
			her.facing = side
			var place := Brood.birth_place(nest)
			assert_false(nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, 0.15))), "%s from %s" % [place, her.place])
			if off == 3.0:
				assert_almost_eq(place, nest.floor_below(her.tail()), Vector2(1e-4, 1e-4), "and else where it always was")


func test_in_a_heap_of_rubble_they_lie_on_top_and_not_inside():
	_build()
	var nest := world.nest
	# What is left of the floor is a small mound, and the nursery's middle is in a hollow beside its top.
	var middle := Vector2(nest.nursery.x, FLOOR_Y)
	for side: float in [-1.0, 1.0]:
		for i in range(12):
			nest.terrain.hollow_out(middle + Vector2(0.3 + side * (1.4 + i * 0.4), 0.6), 0.6)
	nest.terrain.hollow_out(middle + Vector2(-0.1, 0.1), 0.3)
	nest.nursery = nest.floor_below(middle - Vector2(0.1, 0.2)) - Vector2(0.0, 0.05)
	assert_gt(nest.nursery.y, FLOOR_Y)
	for bed in range(3):
		var place := Brood.bed_place(nest, bed)
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, 0.15))), "bed %d at %s" % [bed, place])


func test_they_get_a_larva_past_a_shaft_through_the_nursery():
	# As wide as the shafts that ants dig, and it goes down a long way.
	var nest := world.nest
	for i in range(14):
		nest.terrain.hollow_out(Vector2(16.0, 9.2 + 0.3 * i), 0.64)
	assert_true(_wait_until(func() -> bool: return nest.nursery.x != 16.0))
	var other_side := 16.0 - signf(nest.nursery.x - 16.0) * 1.6
	# Whoever walks straight on takes a step into it, turns back to the way round, and does that again and again.
	var here := nest.floor_below(Vector2(other_side, 8.8))
	assert_false(world.brood()._is_floor_between(here, nest.floor_below(nest.nursery), nest))
	assert_true(world.brood()._is_floor_between(here, here + Vector2(signf(other_side - 16.0) * 2.0, 0.0), nest))
	assert_true(world.brood()._is_floor_between(nest.floor_below(nest.nursery), nest.floor_below(nest.nursery + Vector2(signf(16.0 - other_side) * 1.5, 0.0)), nest))
	var larva := world.colony.larvae[0]
	larva.bed = -1
	larva.place = nest.floor_below(Vector2(other_side, 8.8))
	assert_almost_eq(larva.place.y, FLOOR_Y, 0.3)
	assert_true(_wait_until(func() -> bool: return larva.bed >= 0 and not larva.is_carried), "nobody stands there with it for ever")
	assert_gt((larva.place.x - 16.0) * (nest.nursery.x - 16.0), 0.0, "it lies beside the others")


# As it was in one of four long games: for many minutes nobody got to a larva behind loose dirt on the floor of the nursery. Whoever was sent stood in front of it until her patience was at an end, and then the next one did.
func _pour_dirt(x: float, cells: int) -> void:
	world.nest.put_dirt(Vector2(x, 8.8), cells)
	world.nest.build_ways(world.movement())


func test_whoever_comes_upon_loose_dirt_on_the_way_to_a_larva_carries_that_away_first():
	var larva := world.colony.larvae[0]
	larva.bed = -1
	larva.place = world.nest.floor_below(Vector2(23.0, 8.8))
	_pour_dirt(19.5, 40)
	assert_true(_wait_until(func() -> bool: return larva.shut_off_for > 0.0), "she leaves off")
	assert_eq(larva.carrier_id, -1)
	assert_true(world.nest.ants.any(func(other: Ant) -> bool: return other.state == Ant.State.HAULING_SPOIL), "and goes for the dirt")
	var stood := 0
	for i in range(4000):
		if larva.bed >= 0:
			break
		world.tick(TickInput.new())
		for other in world.nest.ants:
			stood = maxi(stood, roundi(other.held_for * 20))
	assert_gt(larva.bed, -1, "until the way is free")
	assert_lt(stood, 35, "nobody stands about for longer than a moment")


func test_nobody_stands_in_front_of_it_with_a_larva_in_her_jaws():
	var other: Ant = world.nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	var larva := world.colony.larvae[0]
	_pour_dirt(19.5, 40)
	world.movement().place(other, world.nest.terrain, Vector2(23.0, FLOOR_Y))
	world.brood().take(other, larva)
	other.state = Ant.State.CARRYING_BROOD
	_wait(8.0)
	assert_ne(other.larva, larva, "she has laid it down")
	assert_false(larva.is_carried)
	assert_gt(larva.shut_off_for, 0.0)


func test_a_larva_just_beyond_the_edge_of_a_hole_has_a_way_of_its_own():
	var nest := world.nest
	for i in range(6):
		nest.terrain.hollow_out(Vector2(20.5, 9.3 + 0.4 * i), 0.7)
	world.brood()._look_at_floor(world)
	var edge := world.brood()._floor.y
	assert_between(edge, 18.5, 20.5)
	var larva := world.colony.larvae[0]
	larva.bed = -1
	larva.place = Vector2(edge + 0.3, FLOOR_Y)
	assert_false(world.brood()._is_floor_between(nest.floor_below(nest.nursery), larva.place, nest))
	var began := world.tick_count
	assert_true(_wait_until(func() -> bool: return larva.bed >= 0))
	assert_lt(world.tick_count - began, 500, "nobody waits for it in the middle of the nursery")


func test_the_same_seed_and_the_same_touches_give_byte_identical_worlds():
	var ends: Array[PackedByteArray] = []
	for run in range(2):
		_build({"colony": {"egg_interval": 5.0, "food_per_larva": 1.0, "larva_maturation_time": 60.0}})
		world.colony.intake = 100.0
		for tick in range(1200):
			var input := TickInput.new(Vector2.from_angle(tick * 0.013) if tick % 200 < 120 else Vector2.ZERO)
			input.act = tick % 90 < 5
			world.tick(input)
		ends.append(Fingerprint.of(world))
	assert_eq(ends[0], ends[1])
