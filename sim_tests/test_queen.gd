extends GutTest
# Tests of the queen (DESIGN.md §7.2, §15.4): where she goes in her chamber, and what for.

# Round numbers, the same as in test_brood.gd: 20 ticks to a second, 2 tiles crawled in one.
# She strolls half a tile a second and hurries a whole one, and she only sets off when a test
# says so.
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
	"queen": {"stroll_speed": 0.5, "hurry_speed": 1.0, "rest_time": 1e6, "sees_worm_from": 5.0, "sees_crumb_from": 4.0, "moves_speed": 0.0, "led_pace": 0.5, "fills_out_in": 300.0},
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
# 26 x 12 tiles. Her chamber is the lower one, with its floor at y = 9 from x = 10 to x = 24.
# Her own place is at x = 21, and a shaft at x = 12 leads up to the granary.
const NEST_MAP := {"width_tiles": 26, "height_tiles": 12,
	"ant_start": [5.0, 3.8], "entrance": [12.0, 0.0], "granary": [6.0, 3.8], "nursery": [16.0, 8.8], "queen": [21.0, 8.8],
	"chambers": [{"centre_x": 7, "floor_y": 4.0, "width": 10, "height": 1.6}, {"centre_x": 17, "floor_y": 9.0, "width": 14, "height": 1.6}],
	"tunnels": [{"width": 1.1, "points": [[12.0, -2.0], [12.0, 3.4], [12.0, 8.4]]}]}
const FLOOR_Y := 9.0

var world: World
var queen: Queen
var ant: Ant


func before_each():
	_build()


func _build(changes := {}) -> void:
	var tuning := TUNING.duplicate(true)
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	world = World.from_dict(NEST_MAP, tuning)
	queen = world.nest.queen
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


# Puts an ant on the ground nearest this place.
func _put(which: Ant, at: Vector2) -> void:
	world._movement.place(which, world.nest.terrain, at)


# Puts every ant but the player's far away from her, and lets none of them move.
func _clear_her_chamber() -> void:
	for other in world.nest.ants:
		_put(other, Vector2(4.0, 3.8))
		other.rest_left = 1e6


# Sends a worm and puts it into the nest here.
func _bring_worm(at: Vector2) -> Worm:
	var input := TickInput.new()
	input.send_worm = true
	world.tick(input)
	var worm := world.raids().worm
	worm.entrance_id = 0
	world._raids._go_in(world, world.nest.entrances[0])
	_put(worm.head, at)
	worm.path.clear()
	worm.path_scenes.clear()
	worm.drag_body()
	return worm


# --- Going about ----------------------------------------------------------------------------

func test_she_begins_at_her_own_place_and_knows_how_far_her_floor_goes():
	assert_almost_eq(queen.place, Vector2(21.0, FLOOR_Y), Vector2(1e-3, 0.06))
	# Half her length from the walls. The chamber is lower at its ends.
	assert_between(queen.left, 10.95, 11.8)
	assert_between(queen.right, 22.2, 23.05)


func test_she_strolls_about_and_never_leaves_her_floor():
	_build({"queen": {"rest_time": 3.0}})
	var least := INF
	var most := -INF
	for i in range(6000):
		world.tick(TickInput.new())
		assert_true(queen.place.x >= queen.left and queen.place.x <= queen.right and is_equal_approx(queen.place.y, queen.home.y))
		if queen.place.x < queen.left or queen.place.x > queen.right:
			return
		least = minf(least, queen.place.x)
		most = maxf(most, queen.place.x)
	assert_gt(most - least, 5.0, "in five minutes she gets about")


func test_she_goes_no_faster_than_she_should_and_only_once_she_faces_that_way():
	queen.doing = Queen.Doing.STROLLING
	queen._goal = 22.0
	assert_eq(queen.facing, -1.0)
	var from := queen.place.x
	_wait(1.0)
	assert_eq(queen.place.x, from, "she is still turning round")
	assert_between(queen.facing, 0.3, 0.9)
	_wait(0.25)
	assert_eq(queen.facing, 1.0)
	from = queen.place.x
	_wait(1.0)
	assert_almost_eq(queen.place.x, from + 0.5, 0.03)


func test_she_does_not_turn_round_for_a_step():
	queen.doing = Queen.Doing.STROLLING
	queen._goal = 21.4
	_wait(3.0)
	assert_eq(queen.facing, -1.0)
	assert_eq(queen.doing, Queen.Doing.STANDING)


func test_without_strolling_she_stays_at_her_place():
	_build({"queen": {"stroll_speed": 0.0, "rest_time": 1.0}})
	_wait(60.0)
	assert_almost_eq(queen.place.x, 21.0, 1e-3)


func test_she_stops_for_an_ant_in_front_of_her_and_then_goes_on():
	_clear_her_chamber()
	queen.doing = Queen.Doing.STROLLING
	queen._goal = 15.0
	_put(ant, Vector2(18.0, 8.9))
	assert_true(_wait_until(func() -> bool: return queen.doing == Queen.Doing.MEETING))
	assert_almost_eq(queen.mouth().x, 18.0, 0.7)
	var at := queen.place.x
	_wait(1.5)
	assert_eq(queen.place.x, at)
	assert_true(_wait_until(func() -> bool: return queen.place.x < 15.1), "she does not stop for it again")


# --- Laying ---------------------------------------------------------------------------------

func test_she_lays_wherever_she_is_and_stands_still_for_it():
	_build({"colony": {"egg_interval": 1.0, "food_per_larva": 1.0}})
	queen.doing = Queen.Doing.STROLLING
	queen._goal = 14.0
	_wait(4.0)
	world.colony.intake = 100.0
	assert_true(_wait_until(func() -> bool: return world.colony.larvae.size() == 4))
	world.colony.intake = 0.0
	var laid := world.colony.larvae[3]
	var at := queen.place.x
	assert_between(at, 14.5, 20.0)
	assert_eq(queen.doing, Queen.Doing.LAYING)
	assert_eq(queen.larva_id, laid.id)
	assert_almost_eq(laid.place, Vector2(at + 0.95, FLOOR_Y), Vector2(1e-3, 0.06), "behind her")
	_wait(2.0)
	assert_eq(queen.place.x, at)
	assert_true(_wait_until(func() -> bool: return laid.bed == 3), "and somebody puts it to bed")


func test_she_does_not_lay_while_she_runs_or_turns():
	assert_true(queen.can_lay())
	queen.side = 1.0
	assert_false(queen.can_lay())
	queen.side = -1.0
	queen.doing = Queen.Doing.FLEEING
	assert_false(queen.can_lay())


# --- The player's crumb ---------------------------------------------------------------------

func test_she_comes_to_the_players_crumb_eats_it_and_lays():
	_clear_her_chamber()
	_put(ant, Vector2(18.0, 8.9))
	_wait(1.0)
	assert_eq(queen.place.x, 21.0, "without one she does not")
	ant.carried = Ant.Carried.FOOD
	assert_true(_wait_until(func() -> bool: return absf(queen.mouth().x - 18.0) <= 0.8))
	assert_eq(queen.doing, Queen.Doing.COMING)
	var at := queen.place.x
	_wait(5.0)
	assert_eq(queen.place.x, at, "there she waits")
	assert_eq(world.deed(), Handling.Deed.FEED_QUEEN)
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	_wait(0.5)
	assert_eq(queen.doing, Queen.Doing.EATING)
	assert_eq(world.colony.larvae.size(), 3)
	_wait(1.5)
	assert_eq(queen.doing, Queen.Doing.LAYING)
	assert_eq(world.colony.larvae.size(), 4)


func test_she_turns_to_an_ant_behind_her():
	_clear_her_chamber()
	_put(ant, Vector2(22.6, 8.9))
	ant.carried = Ant.Carried.FOOD
	assert_true(_wait_until(func() -> bool: return queen.facing == 1.0 and absf(queen.mouth().x - ant.position.x) <= 0.8))


func test_she_does_not_come_to_a_crumb_that_is_too_far_away_or_in_another_chamber():
	_clear_her_chamber()
	ant.carried = Ant.Carried.FOOD
	_put(ant, Vector2(14.0, 8.9))
	_wait(3.0)
	assert_eq(queen.place.x, 21.0)
	_put(ant, Vector2(6.0, 3.8))
	_wait(3.0)
	assert_eq(queen.place.x, 21.0)


func test_she_leaves_an_ant_at_the_store_alone():
	_clear_her_chamber()
	world.nest.stores[0].place = Vector2(18.0, 8.8)
	_put(ant, Vector2(18.0, 8.9))
	ant.carried = Ant.Carried.FOOD
	_wait(3.0)
	assert_eq(queen.place.x, 21.0)
	assert_eq(world.deed(), Handling.Deed.STORE_FOOD)
	# If both are in reach the button is for the nearer one.
	queen.place.x = 18.9
	assert_eq(world.deed(), Handling.Deed.STORE_FOOD)
	world.nest.stores[0].place = Vector2(18.9, 8.8)
	assert_eq(world.deed(), Handling.Deed.FEED_QUEEN)


func test_she_does_not_come_to_the_crumb_of_another_ant():
	_clear_her_chamber()
	var other := world.nest.ants[1]
	_put(other, Vector2(18.0, 8.9))
	other.carried = Ant.Carried.FOOD
	_wait(1.0)
	assert_eq(queen.doing, Queen.Doing.STANDING)


# --- The worm -------------------------------------------------------------------------------

func test_she_gets_away_from_the_worm_as_far_as_her_floor_goes():
	_build({"worm": {"move_speed": 0.01}})
	queen.place.x = 14.0
	_bring_worm(Vector2(12.0, 8.9))
	_wait(0.1)
	assert_eq(queen.doing, Queen.Doing.FLEEING)
	assert_eq(queen.side, 1.0)
	_wait(1.2 + 8.6 + 0.5)
	assert_almost_eq(queen.place.x, queen.right, 0.05)


func test_she_stays_on_her_side_of_a_worm_that_is_in_her_chamber():
	_build({"worm": {"move_speed": 0.01}})
	queen.place.x = 14.0
	_bring_worm(Vector2(16.5, 8.9))
	_wait(5.0)
	assert_almost_eq(queen.place.x, queen.left, 0.05)


func test_alarm_sends_her_to_the_end_that_is_further_from_it():
	queen.place.x = 15.0
	ant.position = Vector2(12.0, 6.0)
	world.nest.alarm_place = Vector2(12.0, 6.0)
	world.nest.alarm_scent.lay(Vector2(15.0, 8.5), 50.0)
	_wait(4.0)
	assert_eq(queen.doing, Queen.Doing.FLEEING)
	assert_gt(queen.place.x, 16.5)


func test_when_it_is_over_she_stands_still_for_a_while():
	_build({"worm": {"move_speed": 0.01}})
	queen.place.x = 14.0
	_bring_worm(Vector2(12.0, 8.9))
	_wait(3.0)
	world.raids().worm.state = Worm.State.DEAD
	world.nest.alarm_scent.lay(Vector2.ZERO, 0.0)
	assert_true(_wait_until(func() -> bool: return queen.doing == Queen.Doing.STANDING))


func test_a_worm_that_wants_her_goes_after_her_and_holds_her_while_it_bites():
	_build({"colony": {"starting_ants": 1, "starting_food": 0.0, "food_upkeep_per_ant": 1e-6}, "worm": {"move_speed": 1.5}})
	world.colony.larvae.clear()
	_put(ant, Vector2(3.0, 3.8))
	queen.place.x = 16.0
	var worm := _bring_worm(Vector2(12.0, 8.9))
	assert_true(_wait_until(func() -> bool: return worm.state == Worm.State.EATING))
	assert_eq(worm.prey, Worm.Prey.QUEEN)
	assert_gt(queen.place.x, 17.0, "she has run")
	assert_lte(queen.distance_to(worm.mouth()), 0.8 + 1e-6)
	_wait(0.1)
	var at := queen.place.x
	assert_eq(queen.doing, Queen.Doing.BITTEN)
	_wait(0.5)
	assert_eq(queen.place.x, at)
	assert_true(_wait_until(func() -> bool: return world.colony.is_queen_dead))


# --- Her floor ------------------------------------------------------------------------------

# Digs a hole through her floor, as wide as a tunnel.
func _dig_hole(x: float) -> void:
	var terrain := world.nest.terrain
	for y: float in [9.2, 9.9, 10.6]:
		for cell in terrain.soil_within(Vector2(x, y), 0.55):
			terrain._open(cell)


func test_a_hole_in_the_floor_is_where_it_ends():
	_dig_hole(17.0)
	_wait(0.1)
	assert_between(queen.left, 18.3, 18.8, "half her length from its edge")
	assert_almost_eq(queen.place.x, 21.0, 1e-3)


func test_when_the_ground_under_her_is_dug_away_she_goes_to_what_is_left_of_it():
	_dig_hole(20.9)
	_wait(20.0)
	assert_true(queen.place.x <= 19.6 or queen.place.x >= 22.2, "she stands at %.2f" % queen.place.x)
	assert_almost_eq(queen.place.y, queen.home.y, 1e-6)
	assert_true(queen.place.x >= queen.left and queen.place.x <= queen.right)


# --- Bad numbers ----------------------------------------------------------------------------

func test_it_refuses_a_queen_without_numbers_or_with_bad_ones():
	var tuning := TUNING.duplicate(true)
	tuning.erase("queen")
	assert_null(World.from_dict(NEST_MAP, tuning))
	assert_push_error("missing")
	tuning = TUNING.duplicate(true)
	tuning["queen"]["hurry_speed"] = 0.0
	assert_null(World.from_dict(NEST_MAP, tuning))
	assert_push_error("hurry_speed")
	assert_false(world.retune(tuning))
	assert_push_error("hurry_speed")
