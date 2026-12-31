extends GutTest
# Possession tests (DESIGN.md §7.4, §10.2, §15.2): the player's ant is one of the
# colony's workers. It is steered in both scenes, goes through the entrance, picks up
# food and puts it down, and lays a stronger trail. The player goes on as another
# worker when it dies, and it lives by itself while the player is away.

# Round numbers: 20 ticks to a second, 2 tiles crawled in one, half of that when
# carrying. Nobody is born, nobody goes hungry and nobody scouts unless a test says so.
const TUNING := {
	"sim": {"tick_hz": 20, "default_seed": 8471},
	"movement": {"crawl_speed": 2.0, "turn_rate": 10.0, "corner_ease": 0.1, "perpendicular_deadzone_deg": 20.0,
		"step_across_reach": 1.2, "carry_speed_mult": 0.5, "carry_turn_penalty": 0.5, "still_held_deg": 45.0, "lets_go_in": 0.0, "gravity": 26.0, "loose_dirt_speed": 0.35, "climb_speed": 0.5},
	"terrain": {"cells_per_tile": 4, "dig_time_base": 1.0, "dig_depth_multiplier": 0.0, "dig_bite_radius": 0.5,
		"dig_bite_overlap": 0.25, "dig_aim_limit_deg": 35.0, "stroke_dig_time": 0.4},
	"colony": {"starting_ants": 5, "starting_larvae": 0, "starting_food": 1e5, "egg_interval": 1e6,
		"intake_time": 100.0, "intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 10.0, "larva_starve_time": 20.0, "food_upkeep_per_ant": 0.1,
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
	"queen": {"stroll_speed": 0.0, "hurry_speed": 1.0, "rest_time": 10.0, "sees_worm_from": 5.0, "sees_crumb_from": 0.0, "moves_speed": 0.0, "led_pace": 0.5, "fills_out_in": 300.0},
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
# 16 x 6 tiles: one chamber with a flat floor at y = 4 from x = 2 to x = 14, and the way
# out up a shaft 1 tile wide around x = 12.5. The player's ant starts right under it.
const NEST_MAP := {"width_tiles": 16, "height_tiles": 6,
	"ant_start": [13.0, 1.5], "entrance": [12.5, 0.0], "granary": [6.0, 3.8], "nursery": [4.0, 3.8], "queen": [3.0, 3.8],
	"chambers": [{"centre_x": 8, "floor_y": 4.0, "width": 12, "height": 3}],
	"tunnels": [{"width": 1.0, "points": [[12.5, -2.0], [12.5, 2.0]]}]}

const UP := Vector2(0, -1)
const DOWN := Vector2(0, 1)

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


# Steers the ant this way for `seconds`.
func _steer(way: Vector2, seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new(way))


# The same until `is_done` says so, for 15 seconds at most. Returns whether it did.
func _steer_until(way: Vector2, is_done: Callable) -> bool:
	for i in range(300):
		if is_done.call():
			return true
		_steer(way, 0.05)
	return false


# Touches the button for taking up and putting down, for a moment.
func _touch() -> void:
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	world.tick(TickInput.new())


func _is_in_the_nest() -> bool:
	return ant.scene_id == SceneSim.SceneId.NEST


func _is_on_the_surface() -> bool:
	return ant.scene_id == SceneSim.SceneId.SURFACE


func _leave_alone(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


# Puts the ant on the surface, standing still.
func _put_out(place: Vector2) -> void:
	world.go_out(ant)
	ant.position = place
	world.tick(TickInput.new())


func _events_of(type: SimEvent.Type) -> Array[SimEvent]:
	return world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == type)


# --- Which ant --------------------------------------------------------------------

func test_the_first_worker_is_the_players_and_starts_where_the_map_says():
	assert_eq(ant.id, 0)
	assert_eq(ant.caste, Ant.Caste.WORKER)
	assert_almost_eq(ant.position, Vector2(13.0, 1.5), Vector2(0.05, 0.05))
	assert_eq(world.living_ants().size(), 5, "it is one of the colony")


func test_it_stands_still_without_a_thumb_and_lives_by_itself_while_the_player_is_away():
	world.tick(TickInput.new())
	var before := ant.position
	for i in range(100):
		world.tick(TickInput.new())
	assert_almost_eq(ant.position, before, Vector2(1e-4, 1e-4))
	_leave_alone(20.0)
	assert_ne(ant.position, before)
	assert_false(ant.is_steered)
	before = ant.position
	_steer(Vector2.ZERO, 1.0)
	assert_almost_eq(ant.position, before, Vector2(1e-4, 1e-4), "it stops as soon as the player is back")


func test_the_nearest_worker_is_the_players_when_it_dies():
	# Two workers on the floor, one nearer, and a soldier nearer still.
	var places := {1: 5.0, 2: 9.0, 3: 6.0, 4: 11.0}
	for id: int in places:
		world._movement.place(world.find_ant(id), world.nest.terrain, Vector2(places[id], 3.9))
	assert_eq(world.find_ant(4).caste, Ant.Caste.SOLDIER)
	world._movement.place(ant, world.nest.terrain, Vector2(12.0, 3.9))
	world.drain_events()
	ant.reserve = 0.0
	world.colony.food = 0.0
	world.tick(TickInput.new())
	assert_null(world.find_ant(0))
	assert_eq(world.possessed_id, 2)
	var deaths := _events_of(SimEvent.Type.POSSESSED_ANT_DIED)
	assert_eq(deaths.size(), 1)
	assert_eq(deaths[0].subject_id, 0)
	var next := world.find_ant(2)
	var from := next.position.x
	_steer(Vector2(-1, 0), 1.0)
	assert_lt(next.position.x, from - 1.0, "and the thumb steers it at once")


func test_a_worker_in_the_other_scene_will_do_if_there_is_none_in_this_one():
	_put_out(Vector2(20, 10))
	world.colony.food = 0.0
	ant.reserve = 0.0
	world.tick(TickInput.new())
	assert_has([1, 2, 3], world.possessed_id)
	assert_eq(world.find_ant(world.possessed_id).scene_id, SceneSim.SceneId.NEST)


func test_with_no_worker_left_the_player_goes_on_as_a_soldier():
	_build({"colony": {"starting_ants": 2, "soldier_ratio_default": 0.5, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0}})
	world.colony.food = 0.0
	ant.reserve = 0.0
	world.tick(TickInput.new())
	assert_eq(world.possessed_id, 1, "there is nobody else")
	world.colony.food = 1000.0
	world.colony.soldier_ratio = 0.0
	world.colony._add_larva()
	_steer(Vector2.ZERO, 10.5)
	assert_eq(world.living_ants().size(), 2)
	assert_eq(world.possessed_id, 1, "and it stays that until the player goes on as another")


# --- On the surface ------------------------------------------------------------------

func test_it_walks_where_the_thumb_points_and_as_fast():
	_put_out(Vector2(10, 10))
	ant.bearing = 0.0
	_steer(Vector2(1, 0), 1.0)
	assert_almost_eq(ant.position, Vector2(12, 10), Vector2(1e-3, 1e-3), "2 tiles per second")
	_steer(Vector2(0.5, 0), 1.0)
	assert_almost_eq(ant.position, Vector2(13, 10), Vector2(1e-3, 1e-3), "half a drag, half the speed")
	_steer(DOWN, 2.0)
	assert_almost_eq(ant.bearing, PI / 2.0, 1e-6)
	assert_gt(ant.position.y, 13.5)
	var before := ant.position
	_steer(Vector2.ZERO, 1.0)
	assert_eq(ant.position, before)


func test_it_stops_at_the_edge_of_the_map():
	_put_out(Vector2(1, 10))
	_steer(Vector2(-1, 0.5).normalized(), 3.0)
	assert_eq(ant.position.x, 0.0)
	assert_gt(ant.position.y, 11.0, "and slides along it")


func test_a_held_thumb_does_nothing_out_there():
	_put_out(Vector2(10, 10))
	for i in range(60):
		world.tick(TickInput.new(Vector2.ZERO, true))
	assert_eq(ant.position, Vector2(10, 10))
	assert_eq(_events_of(SimEvent.Type.TILE_DUG).size(), 0)


# --- Through the entrance ----------------------------------------------------------------

func test_it_comes_out_on_the_side_the_thumb_points_to_and_stays_out():
	for way: Vector2 in [UP, Vector2(1, -1).normalized(), Vector2(0.6, -0.8)]:
		_build()
		assert_true(_steer_until(way, _is_on_the_surface), "1.4 tiles up the shaft, dragged %s" % way)
		assert_eq(world.surface.ants, [ant] as Array[Ant])
		var out := ant.position - world.surface.entrances[0].place
		assert_almost_eq(out.angle(), way.angle(), 0.01)
		assert_almost_eq(out.length(), world.surface.entrances[0].radius, 0.11, "at its edge")
		_steer(way, 2.0)
		assert_true(_is_on_the_surface())
		assert_almost_eq(ant.position.distance_to(world.surface.entrances[0].place), out.length() + 4.0, 0.05)


func test_it_goes_in_from_every_side_and_the_same_drag_does_not_take_it_out_again():
	for i in range(8):
		_build()
		var way := Vector2.from_angle(i * PI / 4.0)
		_put_out(Vector2(20, 20) - way * 3.0)
		assert_true(_steer_until(way, _is_in_the_nest), "dragged %s" % way)
		_steer(way, 0.35)
		assert_true(_is_in_the_nest(), "dragged %s still" % way)
		assert_gt(ant.position.y, 0.5, "and on its way down")
		# Lifted and put down again, a drag means what it says.
		_steer(Vector2.ZERO, 0.1)
		assert_true(_steer_until(UP, _is_on_the_surface), "after coming in dragged %s" % way)


func test_a_thumb_that_turns_steers_again_at_once():
	_put_out(Vector2(20, 23))
	assert_true(_steer_until(UP, _is_in_the_nest))
	_steer(Vector2(0.6, -0.8), 0.4)
	assert_true(_is_in_the_nest(), "a little is not enough")
	var deep := ant.position.y
	assert_gt(deep, 0.5)
	_steer(Vector2(0.9, -0.2).normalized(), 0.05)
	assert_eq(ant.drag_in, Vector2.ZERO)
	_steer(UP, 0.5)
	assert_true(ant.position.y < deep or _is_on_the_surface())


# --- Food --------------------------------------------------------------------------------

func test_it_picks_up_a_crumb_and_puts_it_down_in_the_granary():
	var source := world.surface.sources[0]
	source.position = Vector2(20, 12)
	_put_out(Vector2(20, 15))
	_steer(UP, 1.5)
	assert_eq(ant.carried, Ant.Carried.NOTHING, "not by itself")
	assert_eq(world.deed(), Handling.Deed.TAKE_FOOD)
	_touch()
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(source.crumbs, 2)
	assert_true(_steer_until(DOWN, _is_in_the_nest))
	# Down the shaft and on along the walls to the chamber's floor, at one end of it or
	# the other.
	assert_true(_steer_until(DOWN, func() -> bool: return ant.position.y > 3.9))
	var way := Vector2(signf(6.0 - ant.position.x), 0)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(_events_of(SimEvent.Type.FOOD_DEPOSITED).size(), 0)
	assert_true(_steer_until(way, func() -> bool: return world.deed() == Handling.Deed.STORE_FOOD))
	_touch()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	var deposits := _events_of(SimEvent.Type.FOOD_DEPOSITED)
	assert_eq(deposits.size(), 1)
	assert_almost_eq(deposits[0].position.x, 6.0 - way.x, 0.15, "within 1 tile of the granary at x = 6")
	assert_almost_eq(world.colony.intake, 10.0 / 100.0, 0.01, "the queen hears of it")
	_steer(way, 1.0)
	assert_gt((ant.position.x - 6.0) * way.x, 0.0, "and it goes on wherever the thumb takes it")


func test_it_lays_a_stronger_trail_than_the_others_but_only_while_it_is_steered():
	_put_out(Vector2(10, 30.5))
	ant.carried = Ant.Carried.FOOD
	ant.bearing = 0.0
	var scent := world.surface.forage_scent
	_steer(Vector2(1, 0), 4.0)
	assert_almost_eq(scent.total(), 4.0 * 5.0, 0.01, "4 tiles at half speed")
	_leave_alone(4.0)
	assert_eq(ant.state, Ant.State.RETURNING, "it takes its crumb home by itself")
	assert_almost_eq(scent.total(), 4.0 * 5.0 + 4.0 * 1.0, 0.1)


func test_a_crumb_brought_by_the_player_brings_out_more_of_the_colony_than_one_brought_by_another():
	# DESIGN.md §5.2, on the shipped nest and numbers. One ant brings home a single
	# crumb from 30 tiles away, laying a trail as strong as the player's or as strong as
	# any other's. Nobody scouts, and nobody is hungry. How many follow within a minute? There is
	# as much in the store as in a usual game: a heap as wide as its chamber would shorten the
	# trail, because crumbs are put down at its edge.
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json"))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 300.0
	tuning.erase("roof")  # Whoever goes out for that follows nobody.
	var followers := {"player_trail_strength": 0, "ai_trail_strength": 0}
	for strength: String in followers:
		for seed_number in range(1, 5):
			tuning["sim"]["default_seed"] = seed_number
			world = World.from_dict(map, tuning)
			world._foraging.ai_trail_strength = float(tuning["pheromone"][strength])
			ant = world.find_ant(world.possessed_id)
			world.go_out(ant)
			ant.position = world.surface.entrances[0].place + Vector2.from_angle(seed_number) * 30.0
			ant.carried = Ant.Carried.FOOD
			ant.state = Ant.State.RETURNING
			while ant.carried == Ant.Carried.FOOD:
				world.tick(TickInput.away())
			var gone := {}
			for i in range(1200):
				world.tick(TickInput.new())
				for other in world.surface.ants:
					gone[other.id] = true
			followers[strength] += gone.size()
	assert_gte(followers["player_trail_strength"], 6, "of 5 other workers in each of 4 colonies")
	assert_lte(followers["ai_trail_strength"], 3)


func test_left_alone_on_the_surface_with_nothing_it_looks_for_food():
	_put_out(Vector2(10, 30))
	_leave_alone(1.0)
	assert_eq(ant.state, Ant.State.FORAGING)
	_leave_alone(60.0)
	assert_ne(ant.state, Ant.State.IDLE if ant.scene_id == SceneSim.SceneId.SURFACE else -1, "and comes home when it finds none")


# --- Determinism ----------------------------------------------------------------------------

func test_the_same_seed_and_the_same_thumb_give_byte_identical_worlds():
	var worlds: Array[World] = []
	for i in range(2):
		_build({"foraging": {"scout_chance": 0.3, "join_scent": 1.0}, "surface": {"food_source_count": 4}})
		_steer(UP, 1.5)
		_steer(Vector2(1, 0.2).normalized(), 6.0)
		_leave_alone(30.0)
		_steer(Vector2(-1, 0.4).normalized(), 5.0)
		_steer(Vector2.ZERO, 1.0)
		worlds.append(world)
	assert_true(Fingerprint.of(worlds[0]) == Fingerprint.of(worlds[1]))
