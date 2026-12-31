extends GutTest
# The flight of a young queen (sim/swarming.gd, DESIGN.md §8.7): when she comes out, the males on the hill, how she flies by the thumb, and the bird.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var world: World
var queen: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 5000}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["day"]["night_share"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["flight"].merge({"after_rain": 60.0, "waits_for": 30.0, "males": 5, "mates_in": 3.0, "flies_at": 10.0, "flight_turns": 2.5, "flies_for": 20.0,
		"bird_every": 0.0, "bird_speed": 14.0, "bird_turns": 2.5, "bird_stoops": 20.0, "bird_catches": 0.8}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	kin = Kin.of(world, tuning)
	queen = world._add_colony_ant(Ant.Caste.WINGED, world.nest.granary)
	queen.age = 100.0


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.new())


# Until this is so, for so many seconds at most. Returns how long it took.
func _until(is_so: Callable, seconds: float, input: TickInput = null) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		kin.tick(input if input != null else TickInput.new())
	return INF


func _press(what: String) -> void:
	var input := TickInput.new()
	input.set(what, true)
	kin.tick(input)
	kin.tick(TickInput.new())


# The player is the young queen, has mated, and is in the air, far from everything.
func _in_the_air() -> void:
	world.swarming().since_rain = 0.0
	assert_lt(_until(func() -> bool: return world.swarming().offered(world) != null, 40.0), INF)
	_press("fly")
	assert_eq(world.possessed_id, queen.id)
	queen.mated = 1.0
	queen.position = world.surface.size / 2.0
	_press("act")
	assert_gt(queen.altitude, 0.0)


func _events(of: SimEvent.Type) -> int:
	return world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == of).size()


# --- On the hill --------------------------------------------------------------------------------

func test_she_comes_out_when_a_rain_has_just_stopped():
	_tick(30.0)
	assert_eq(queen.scene_id, SceneSim.SceneId.NEST, "it has not rained")
	world.swarming().since_rain = 70.0
	_tick(10.0)
	assert_eq(queen.scene_id, SceneSim.SceneId.NEST, "or that is too long ago")
	var rain := TickInput.new()
	rain.send_rain = true
	kin.tick(rain)
	assert_lt(_until(func() -> bool: return world.weather().rain > 0.0, 60.0), INF)
	_tick(5.0)
	assert_eq(queen.scene_id, SceneSim.SceneId.NEST, "nor while it does")
	assert_lt(_until(func() -> bool: return world.weather().rain == 0.0, 200.0), INF)
	assert_lt(_until(func() -> bool: return queen.scene_id == SceneSim.SceneId.SURFACE, 40.0), INF)


func test_without_weather_any_quiet_day_will_do():
	tuning.erase("weather")
	_build()
	assert_lt(_until(func() -> bool: return queen.scene_id == SceneSim.SceneId.SURFACE, 40.0), INF)


func test_males_gather_on_the_hill_and_she_mates():
	world.swarming().since_rain = 0.0
	assert_lt(_until(func() -> bool: return queen.scene_id == SceneSim.SceneId.SURFACE, 40.0), INF)
	assert_eq(world.surface.strangers.size(), 5)
	assert_lt(_until(func() -> bool: return queen.mated >= 1.0, 25.0), INF)
	assert_eq(_events(SimEvent.Type.QUEEN_MATED), 1)
	for male in world.surface.strangers:
		assert_eq(male.caste, Ant.Caste.MALE)
		assert_lt(male.id, -1)
		assert_null(world.find_ant(male.id), "they are none of the colony's")
	# They fly off when she has.
	assert_lt(_until(func() -> bool: return world.flown == 1, 60.0), INF)
	assert_lt(_until(func() -> bool: return world.surface.strangers.is_empty(), 20.0), INF)


func test_she_waits_for_the_player_and_then_flies_by_herself():
	world.swarming().since_rain = 0.0
	assert_null(world.swarming().offered(world), "she is still in the nest")
	assert_lt(_until(func() -> bool: return world.swarming().offered(world) != null, 40.0), INF)
	assert_eq(world.swarming().offered(world), queen)
	_tick(25.0)
	assert_eq(world.flown, 0)
	assert_lt(queen.position.distance_to(world.surface.entrances[0].place), 5.0)
	assert_lt(_until(func() -> bool: return world.flown == 1, 20.0), INF)
	assert_null(world.swarming().offered(world))


func test_the_player_goes_on_as_her_from_anywhere():
	world.swarming().since_rain = 0.0
	assert_lt(_until(func() -> bool: return world.swarming().offered(world) != null, 40.0), INF)
	var before := world.find_ant(world.possessed_id)
	assert_eq(before.scene_id, SceneSim.SceneId.NEST)
	_press("fly")
	assert_eq(world.possessed_id, queen.id)
	assert_false(before.is_steered)
	assert_null(world.swarming().offered(world))
	assert_eq(world.deed(), Handling.Deed.NONE, "she has not mated yet")
	assert_lt(_until(func() -> bool: return queen.mated >= 1.0, 25.0), INF)
	assert_eq(world.deed(), Handling.Deed.TAKE_OFF)
	_tick(60.0)
	assert_eq(world.flown, 0, "she does not fly off with the player")


# --- In the air ---------------------------------------------------------------------------------

func test_she_flies_by_the_thumb():
	_in_the_air()
	var from := queen.position
	_tick(2.0, TickInput.new(Vector2.RIGHT))
	assert_almost_eq(queen.altitude, Swarming.HIGH, 0.01)
	assert_gt(queen.position.x - from.x, 14.0)
	assert_eq(world.deed(), Handling.Deed.LAND)
	# She turns in a curve, and glides on without a thumb.
	kin.tick(TickInput.new(Vector2.LEFT))
	assert_gt(cos(queen.bearing), 0.9)
	assert_lt(_until(func() -> bool: return cos(queen.bearing) < -0.95, 3.0, TickInput.new(Vector2.LEFT)), 2.0)
	_tick(2.0)
	assert_almost_eq(queen.air_speed, 10.0 * Swarming.GLIDES, 0.01)


func test_the_button_lands_her_and_she_can_take_off_again():
	_in_the_air()
	_tick(3.0)
	_press("act")
	assert_eq(world.deed(), Handling.Deed.NONE, "on her way down")
	assert_lt(_until(func() -> bool: return queen.altitude <= 0.0, 3.0), INF)
	assert_eq(_events(SimEvent.Type.QUEEN_LANDED), 1)
	var at := queen.position
	_tick(1.0, TickInput.new(Vector2.DOWN))
	assert_between(queen.position.distance_to(at), 2.0, 6.0, "she walks")
	assert_eq(world.deed(), Handling.Deed.TAKE_OFF)
	_press("act")
	assert_gt(queen.altitude, 0.0)


func test_when_her_strength_is_gone_she_has_to_land():
	_in_the_air()
	_tick(18.0)
	assert_gt(queen.altitude, 1.0)
	assert_almost_eq(queen.wing_strength, 0.1, 0.02)
	_tick(5.0)
	assert_eq(queen.altitude, 0.0)
	assert_eq(world.deed(), Handling.Deed.NONE, "too tired")


func test_she_stays_over_the_land():
	_in_the_air()
	_tick(12.0, TickInput.new(Vector2(-world.kin_side, -1.0).normalized()))
	assert_true(Rect2(Vector2.ZERO, world.surface.size).grow(0.01).has_point(queen.position))


func test_if_the_player_leaves_her_up_there_she_comes_down():
	_in_the_air()
	_tick(3.0)
	world.go_on_as(world.nest.ants[1])
	_tick(3.0)
	assert_eq(queen.altitude, 0.0)
	assert_eq(world.swarming().offered(world), queen, "and can be flown again")


# --- The bird -----------------------------------------------------------------------------------

func test_a_bird_catches_whoever_does_not_get_out_of_its_way():
	tuning["flight"]["bird_every"] = 1.0
	_build()
	_in_the_air()
	assert_lt(_until(func() -> bool: return not queen in world.surface.ants, 19.0), INF)
	var told := world.drain_events().map(func(event: SimEvent) -> int: return event.type)
	assert_true(SimEvent.Type.BIRD_CAME in told)
	assert_true(SimEvent.Type.QUEEN_CAUGHT in told)
	assert_eq(world.queens_lost, 1)
	assert_eq(world.surface.remains.size(), 0, "nothing is left of her")
	assert_ne(world.possessed_id, queen.id)
	assert_not_null(world.find_ant(world.possessed_id), "the player goes on as another ant")


# In how many of twenty passes the bird would have got her. She always begins in the middle of the land.
func _caught_of_twenty(turns_aside: bool) -> int:
	tuning["flight"].merge({"bird_every": 1.0, "bird_catches": 0.0, "flies_for": 1e6}, true)
	_build()
	_in_the_air()
	var caught := 0
	for i in range(20):
		queen.position = world.surface.size / 2.0
		queen.bearing = i * 0.7
		queen.wanted_bearing = queen.bearing
		world.swarming().bird_in = 0.0
		var side := 0.0
		var closest := INF
		for k in range(20 * 6):
			var bird := world.swarming().bird
			var way := Vector2.from_angle(queen.bearing)
			if turns_aside and bird != null and bird.is_stooping:
				# Straight across its way, to one side.
				var across := Vector2.from_angle(bird.bearing).orthogonal()
				if side == 0.0:
					side = 1.0 if across.dot(way) >= 0.0 else -1.0
				way = across * side
			kin.tick(TickInput.new(way))
			if world.swarming().bird != null:
				closest = minf(closest, world.swarming().bird.position.distance_to(queen.position))
		world.swarming().bird = null
		caught += 1 if closest <= 0.8 else 0
	return caught


func test_whoever_turns_aside_when_it_stoops_gets_away_and_nobody_else():
	assert_lt(_caught_of_twenty(true), 4)
	assert_gt(_caught_of_twenty(false), 10)


func test_on_the_ground_she_is_safe_from_it():
	tuning["flight"]["bird_every"] = 1.0
	_build()
	_in_the_air()
	assert_lt(_until(func() -> bool: return world.swarming().bird != null, 5.0), INF)
	queen.altitude = 0.0
	_tick(8.0)
	assert_true(queen in world.surface.ants)
	assert_null(world.swarming().bird, "it has flown on")


# --- All the rest -------------------------------------------------------------------------------

func test_the_same_seed_flies_alike_and_a_flight_is_kept():
	var sums := []
	for run in range(2):
		tuning["flight"].merge({"bird_every": 2.0, "bird_catches": 0.0}, true)
		_build()
		_in_the_air()
		_tick(6.0, TickInput.new(Vector2.UP))
		sums.append([queen.position, queen.altitude, queen.wing_strength, world.swarming().bird.position, world.rng_state()])
	assert_eq(sums[0], sums[1])
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_not_null(again)
	var other := again.world().find_ant(queen.id)
	assert_eq(other.altitude, queen.altitude)
	assert_eq(other.position, queen.position)
	again.world().take_up_again()
	for i in range(40):
		again.tick(TickInput.new(Vector2.UP))
		kin.tick(TickInput.new(Vector2.UP))
	assert_eq(other.position, queen.position)


func test_it_refuses_bad_numbers():
	assert_null(Swarming.from_dict({"after_rain": 1.0}))
	assert_push_error("Swarming")
	assert_not_null(Swarming.from_dict({}), "without the section they fly by themselves")
