extends GutTest
# Tests of the worm's scent (DESIGN.md §9, §15.4): the wind carries it, it stays where the worm
# has been, whoever comes across it raises the alarm, and it keeps soldiers off.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

# The numbers these tests go by, so that finding better ones for the game changes nothing here.
const WORM := {"first_arrival": 1e9, "spawn_interval": 240.0, "spawn_interval_min": 120.0, "spawn_interval_decay": 0.95,
	"health_first": 60.0, "first_few": 0, "weakest": 1.0, "health_per_ant": 0.0, "health_most": 200.0, "damage_per_second": 15.0, "retreat_health_pct": 0.2,
	"move_speed": 2.0, "nest_speed_mult": 1.0, "meal": 3.0, "crumbs_per_bite": 5.0, "crumbs_fill": 0.5, "ant_fill": 0.25, "bite_time": 1.5,
	"bite_reach": 0.8, "snap_rest": 5.0, "patience": 15.0, "starve_time": 0.0, "comes_back_after": 0.0, "hungry_vigour": 1.0, "smell_reach": 14.0, "scent_strength": 8.0, "digs_from": 99, "searches_for": 30.0, "digs_chance": 0.0, "dig_speed": 0.6, "through_time": 20.0, "crumbs_most": 0}
const COMBAT := {"soldier_health": 40.0, "soldier_damage_per_second": 8.0, "soldier_attack_range": 1.0, "soldier_holds": 1.0,
	"soldier_heal_time": 90.0, "worm_sight": 3.0, "dares_from": 3.0, "roused_time": 4.0, "worm_felt": 5.0, "messenger_speed": 1.3, "messenger_rest": 45.0, "messenger_felt_from": 3.5}
const EAST := 0.0

var tuning: Dictionary
var world: World
var surface: SurfaceSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"] = WORM.duplicate()
	tuning["combat"] = COMBAT.duplicate()
	tuning["pheromone"]["worm_half_life"] = 20.0
	tuning["pheromone"]["worm_diffusion_rate"] = 1.0
	tuning["pheromone"]["alarm_threshold"] = 0.3
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1000.0
	tuning["surface"]["stone_count"] = 0
	tuning["surface"]["twig_count"] = 0
	tuning["surface"]["food_source_count"] = 1
	tuning["surface"]["food_smell_widening"] = 0.2
	_build()


# The wind blows to the right in all of them.
func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	surface.wind = EAST
	surface._wind_goal = EAST
	surface._wind_left = 1e9
	surface.sources[0].position = Vector2(4.0, 4.0)


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


func _tick_until(is_done: Callable, seconds := 60.0) -> bool:
	for i in range(roundi(seconds * 20)):
		if is_done.call():
			return true
		world.tick(TickInput.new())
	return false


# Sends a worm that comes out of the ground here, on the surface. All of it is there at once.
func _send_to(at: Vector2) -> Worm:
	var input := TickInput.new()
	input.send_worm = true
	world.tick(input)
	var worm := world.raids().worm
	worm.head.position = at
	worm.path.clear()
	worm.path_scenes.clear()
	worm.drag_body()
	surface.worm_scent._values.fill(0.0)
	return worm


# A worker that looks for food here, on the surface, and nothing makes it turn.
func _forager_at(at: Vector2) -> Ant:
	var ant := world.nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.WORKER and a.id != world.possessed_id)[0] as Ant
	world.go_out(ant)
	ant.state = Ant.State.FORAGING
	ant.search_left = 1e6
	ant.position = at
	return ant


# --- On the wind ----------------------------------------------------------------------------

func test_the_wind_carries_it_as_far_as_it_should_and_not_the_other_way():
	_send_to(Vector2(60.0, 60.0))
	_tick(0.05)
	var raids := world.raids()
	assert_true(raids.is_smelled_from(Vector2(70.0, 60.0), surface))
	assert_false(raids.is_smelled_from(Vector2(75.0, 60.0), surface), "too far")
	assert_false(raids.is_smelled_from(Vector2(70.0, 66.0), surface), "beside the strip")
	assert_false(raids.is_smelled_from(Vector2(56.0, 60.0), surface), "upwind")


func test_a_forager_that_gets_into_it_raises_the_alarm_and_goes_home():
	_send_to(Vector2(60.0, 60.0))
	var ant := _forager_at(Vector2(70.0, 60.0))
	_tick(0.1)
	assert_gt(ant.alarm_left, 0.0)
	assert_eq(ant.state, Ant.State.RETURNING)


func test_upwind_nobody_notices_until_the_worm_is_close():
	var worm := _send_to(Vector2(60.0, 60.0))
	var ant := _forager_at(Vector2(55.0, 60.0))
	_tick(0.1)
	assert_eq(ant.alarm_left, 0.0)
	ant.position = worm.mouth() - Vector2(2.5, 0.0)
	_tick(0.05)
	assert_gt(ant.alarm_left, 0.0, "it sees it now")


func test_a_dead_worm_does_not_smell_on_the_wind():
	var worm := _send_to(Vector2(60.0, 60.0))
	worm.health = 0.0
	_tick(0.1)
	assert_eq(worm.state, Worm.State.DEAD)
	assert_false(world.raids().is_smelled_from(Vector2(66.0, 60.0), surface))


# --- On the ground --------------------------------------------------------------------------

func test_it_lies_where_the_worm_has_been_and_fades_in_about_a_minute():
	var worm := _send_to(Vector2(60.0, 75.0))
	_tick(5.0)
	var at := worm.mouth()
	_tick(4.0)
	assert_gt(worm.mouth().distance_to(at), 6.0, "it has gone on")
	assert_gt(surface.worm_scent.at(at), 1.0)
	assert_eq(surface.worm_scent.at(at + Vector2(6.0, 0.0)), 0.0, "and only there")
	world.raids().worm = null
	world.raids().next_in = 1e9
	_tick(40.0)
	assert_gt(surface.worm_scent.at(at), 0.3)
	_tick(30.0)
	assert_lt(surface.worm_scent.at(at), 0.3, "nobody minds it any more")


func test_an_ant_that_crosses_it_raises_the_alarm_once_and_goes_on():
	world.raids().visits = 1
	for i in range(20):
		surface.worm_scent.lay(Vector2(70.0, 50.0 + i * 0.5), 4.0)
	var ant := _forager_at(Vector2(70.0, 55.0))
	_tick(0.05)
	assert_gt(ant.alarm_left, 4.0)
	assert_eq(ant.state, Ant.State.FORAGING)
	for i in range(130):
		ant.position = Vector2(70.0, 55.0)
		_tick(0.05)
	assert_eq(ant.alarm_left, 0.0, "it does not do so again")
	# The next worm is another matter.
	world.raids().visits = 2
	ant.position = Vector2(70.0, 55.0)
	_tick(0.05)
	assert_gt(ant.alarm_left, 0.0)


func test_in_the_nest_it_gets_a_few_tiles_through_the_tunnels():
	var nest := world.nest
	for ant in nest.ants:
		world._movement.place(ant, nest.terrain, Vector2(37.0, 13.8))
		ant.rest_left = 1e6
		ant.smelled_worm = world.raids().scent_number(nest.id)
	for i in range(200):
		nest.worm_scent.lay(Vector2(30.0, 13.0), 0.4)
		_tick(0.05)
	assert_gt(nest.worm_scent.at(Vector2(34.0, 13.5)), 0.3, "four tiles on, in the same chamber")
	assert_lt(nest.worm_scent.at(Vector2(34.0, 5.0)), 0.05, "but not two floors up")
	# Whoever smells it there raises the alarm without having seen anything.
	var ant := nest.ants[1]
	ant.smelled_worm = -1
	world._movement.place(ant, nest.terrain, Vector2(34.0, 13.8))
	_tick(0.05)
	assert_gt(ant.alarm_left, 0.0)


# --- Shying away from it --------------------------------------------------------------------

# Puts a worm that does not move into the lowest chamber, and one soldier beside it.
func _worm_and_soldier() -> Ant:
	tuning["worm"]["move_speed"] = 1e-3
	tuning["worm"]["scent_strength"] = 0.0
	tuning["pheromone"]["ant_alarm_strength"] = 0.0
	tuning["colony"]["starting_ants"] = 6
	tuning["colony"].erase("starting_soldiers")
	_build()
	var worm := _send_to(surface.entrances[0].place)
	world.raids()._go_in(world, world.nest.entrances[0])
	world._movement.place(worm.head, world.nest.terrain, Vector2(33.0, 13.9))
	worm.path.clear()
	worm.path_scenes.clear()
	worm.drag_body()
	var soldier: Ant
	for ant in world.nest.ants:
		world._movement.place(ant, world.nest.terrain, Vector2(37.0, 5.3))
		if ant.caste == Ant.Caste.SOLDIER:
			soldier = ant
	world._movement.place(soldier, world.nest.terrain, Vector2(35.5, 13.9))
	return soldier


func test_a_soldier_does_not_dare_to_bite_while_there_is_little_alarm():
	var soldier := _worm_and_soldier()
	var worm := world.raids().worm
	_tick(5.0)
	assert_eq(soldier.state, Ant.State.ATTACKING)
	assert_eq(worm.health, 60.0)
	assert_between(worm.distance_to(soldier.position, world.nest.id), 1.3, 2.6, "it stays close, but out of the way")


func test_it_bites_as_soon_as_there_is_a_lot():
	var soldier := _worm_and_soldier()
	_tick(3.0)
	world.nest.alarm_scent.lay(Vector2(34.5, 13.5), 200.0)
	assert_true(_tick_until(func() -> bool: return soldier.is_biting, 5.0))
	world.nest.alarm_scent._values.fill(0.0)
	_tick(1.0)
	assert_true(soldier.is_biting, "and goes on once it has begun")


func test_it_gives_way_to_a_worm_that_comes_closer():
	var soldier := _worm_and_soldier()
	world._movement.place(soldier, world.nest.terrain, Vector2(34.0, 13.9))
	_tick(2.0)
	assert_gt(world.raids().worm.distance_to(soldier.position, world.nest.id), 1.3)
	assert_false(soldier.is_biting)


func test_when_all_is_over_it_has_to_take_heart_again():
	var soldier := _worm_and_soldier()
	_tick(1.0)
	soldier.is_daring = true
	world.raids().worm.state = Worm.State.DEAD
	assert_true(_tick_until(func() -> bool: return soldier.state == Ant.State.IDLE, 20.0))
	assert_false(soldier.is_daring)


# --- Everything together --------------------------------------------------------------------

func test_the_same_seed_with_a_worm_that_smells_gives_byte_identical_worlds():
	var worlds: Array[World] = []
	for i in range(2):
		_build()
		_send_to(Vector2(62.0, 45.0))
		_tick(60.0)
		worlds.append(world)
	assert_gt(worlds[0].nest.worm_scent.total(), 0.0, "it has got into the nest")
	assert_true(Fingerprint.of(worlds[0]) == Fingerprint.of(worlds[1]))


func test_it_refuses_bad_numbers():
	for change: Array in [["pheromone", "worm_half_life", 0.0], ["pheromone", "worm_diffusion_rate", 100.0], ["worm", "smell_reach", -1.0], ["combat", "dares_from", -1.0]]:
		var bad := tuning.duplicate(true)
		bad[change[0]][change[1]] = change[2]
		assert_false(world.retune(bad), change[1])
		assert_push_error(change[1])
