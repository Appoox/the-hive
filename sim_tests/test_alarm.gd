extends GutTest
# Alarm tests (DESIGN.md §5, §15.4): who lays it and how much, how it gets through an
# entrance, and what the colony makes of it. What ants do about it is in test_defence.gd.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1e5
	# Alarm neither fades nor spreads, so that what has been laid can be counted.
	tuning["pheromone"]["alarm_half_life"] = 1e9
	tuning["pheromone"]["alarm_diffusion_rate"] = 0.0
	tuning["pheromone"]["entrance_transfer_rate"] = 0.0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	ant = world.find_ant(world.possessed_id)


func _tick(seconds: float, input := TickInput.new()) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input)


func _tap() -> void:
	var input := TickInput.new()
	input.alarm = true
	world.tick(input)


func test_one_tap_lays_alarm_for_five_seconds_and_less_and_less_of_it():
	_tap()
	var laid: Array[float] = [world.nest.alarm_scent.total()]
	assert_almost_eq(laid[0], 40.0 * 0.05, 1e-3, "as much as player_alarm_strength a second at first")
	for i in range(5):
		_tick(1.0)
		laid.append(world.nest.alarm_scent.total())
	for i in range(1, 5):
		assert_lt(laid[i + 1] - laid[i], laid[i] - laid[i - 1] + 1e-3)
	assert_almost_eq(laid[5], 40.0 * 5.0 / 2.0, 1.5)
	_tick(2.0)
	assert_almost_eq(world.nest.alarm_scent.total(), laid[5], 0.2, "and then no more")


func test_it_is_strongest_where_the_ant_was_when_it_began():
	world._movement.place(ant, world.nest.terrain, Vector2(36.5, 5.3))
	var from := ant.position
	var input := TickInput.new(Vector2(-1, 0))
	input.alarm = true
	world.tick(input)
	_tick(2.0, TickInput.new(Vector2(-1, 0)))
	assert_lt(ant.position.x, from.x - 5.0)
	var strongest := world.nest.alarm_scent.strongest()
	assert_lt(Vector2(strongest.x, strongest.y).distance_to(from), 1.5)


func test_any_other_ant_lays_a_fifth_as_much():
	var other := world.nest.ants[1]
	for third in world.nest.ants.slice(2):
		world._die(third)  # Nobody is there to pass it on.
	world.alarm().raise(other, world)
	_tick(5.5)
	assert_almost_eq(world.nest.alarm_scent.total(), 40.0 * 5.0 / 2.0 / 5.0, 0.5)


func test_alarm_goes_through_an_entrance_both_ways():
	tuning["pheromone"]["entrance_transfer_rate"] = 0.15
	_build()
	var entrance := world.nest.entrances[0]
	world.nest.alarm_scent.lay(Vector2(entrance.x, 0.5), 10.0)
	_tick(1.0)
	var inside := world.nest.alarm_scent.total()
	var outside := world.surface.alarm_scent.total()
	assert_gt(outside, 2.0, "the hole glows")
	assert_almost_eq(inside + outside, 10.0, 0.01, "none is lost on the way")
	_build()
	world.surface.alarm_scent.lay(entrance.place, 10.0)
	_tick(1.0)
	assert_gt(world.nest.alarm_scent.total(), 1.5, "and the nest hears of what happens outside")


func test_an_ant_that_is_killed_leaves_alarm_behind():
	var other := world.nest.ants[2]
	world.kill(other)
	assert_almost_eq(world.nest.alarm_scent.total(), 10.0, 1e-3)
	assert_null(world.find_ant(other.id))


func test_the_nest_knows_where_the_alarm_was_raised():
	assert_false(world.nest.is_alarmed)
	world._movement.place(ant, world.nest.terrain, Vector2(35.5, 5.3))
	_tap()
	_tick(0.6)
	assert_true(world.nest.is_alarmed)
	assert_almost_eq(world.nest.alarm_place, Vector2(35.5, 5.2), Vector2(0.3, 0.3))
	assert_not_null(world.nest.way_to_alarm)
	assert_null(world.nest.alarm_entrance)


func test_alarm_that_comes_from_outside_is_known_to():
	tuning["pheromone"]["entrance_transfer_rate"] = 0.15
	_build()
	world.surface.alarm_scent.lay(world.surface.entrances[0].place, 40.0)
	_tick(1.0)
	assert_eq(world.nest.alarm_entrance, world.nest.entrances[0])


func test_if_nobody_knows_where_it_comes_from_it_is_where_its_scent_is_strongest():
	# As in a nest beside one where there is alarm: some of it has come down the shaft, and outside it has faded already.
	assert_eq(world.nest.alarm_place, Vector2.ZERO)
	var there := Vector2(29.5, 4.5)
	world.nest.alarm_scent.lay(there, 20.0)
	_tick(0.5)
	assert_true(world.nest.is_alarmed)
	assert_lt(world.nest.alarm_place.distance_to(there), 1.5)
	assert_not_null(world.nest.way_to_alarm)


# --- Passing it on --------------------------------------------------------------------

func test_a_second_alarm_elsewhere_does_not_call_soldiers_away():
	var yours := world.find_ant(world.possessed_id)
	var first := Vector2(29.0, 1.0)
	world._movement.place(yours, world.nest.terrain, first)
	_tap()
	assert_lt(world.nest.alarm_place.distance_to(first), 1.0)
	_tick(3.0)
	world._movement.place(yours, world.nest.terrain, Vector2(33.0, 13.9))
	_tap()
	assert_lt(world.nest.alarm_place.distance_to(first), 1.0, "nobody has seen a worm down there")
	_tick(9.0)
	_tap()
	assert_gt(world.nest.alarm_place.y, 12.0, "but by now that may be another one")


func test_the_player_makes_an_uproar_alone_and_a_single_worker_does_not():
	var worker: Ant = world.living_ants().filter(func(one: Ant) -> bool: return one.id != world.possessed_id and one.caste == Ant.Caste.WORKER)[0]
	world.alarm().raise(worker, world)
	for i in range(20 * 6):
		_tick(0.05)
		assert_false(world.alarm().is_uproar())
	_tick(60.0)
	_tap()
	assert_false(world.alarm().is_uproar(), "it takes a moment")
	_tick(2.5)
	assert_true(world.alarm().is_uproar())


func test_ants_that_smell_alarm_pass_it_on_and_so_it_gets_through_the_whole_nest():
	for file_tuning: Dictionary in [JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))]:
		file_tuning["worm"]["first_arrival"] = 1e9
		file_tuning.erase("garden")
		file_tuning["foraging"]["scout_chance"] = 0.0
		file_tuning["colony"]["starting_ants"] = 12
		tuning = file_tuning
	_build()
	world._movement.place(ant, world.nest.terrain, Vector2(29.0, 5.0))
	_tap()
	var reached := -1.0
	for i in range(20 * 60):
		world.tick(TickInput.new())
		if world.nest.alarm_scent.at(Vector2(32.6, 13.7)) >= world.alarm().threshold:
			reached = i / 20.0
			break
	assert_between(reached, 0.0, 15.0, "from the top of the shaft down to the nursery")


func test_alarm_dies_down_however_many_ants_there_are():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["colony"]["starting_ants"] = 80
	tuning["colony"].erase("starting_soldiers")
	tuning["colony"]["starting_food"] = 1e5
	_build()
	_tap()
	_tick(20.0)
	assert_true(world.nest.is_alarmed)
	var quiet_after := -1.0
	for i in range(20 * 240):
		world.tick(TickInput.new())
		if not world.nest.is_alarmed:
			quiet_after = 20.0 + i / 20.0
			break
	assert_between(quiet_after, 20.0, 180.0)


# --- Soldiers -------------------------------------------------------------------------

func test_the_more_alarm_there_has_been_the_more_soldiers_are_raised():
	var colony := world.colony
	assert_almost_eq(colony.soldier_share(), 0.2, 1e-6, "while all is quiet")
	colony.hear_alarm(200.0)
	assert_almost_eq(colony.soldier_share(), 0.35, 1e-6, "half way at alert_alarm")
	colony.hear_alarm(1e6)
	assert_almost_eq(colony.soldier_share(), 0.5, 1e-3, "and never more than soldier_ratio_most")


func test_a_colony_forgets_alarm():
	world.colony.hear_alarm(200.0)
	_tick(60.0)
	assert_almost_eq(world.colony.alert, 200.0 * exp(-60.0 / 600.0), 0.5)


func test_a_false_alarm_counts_too():
	world.colony.soldiers_per_worker_most = 0.0  # However many there are already (test_soldiers.gd).
	_tap()
	_tick(5.0)
	assert_gt(world.colony.soldier_share(), 0.28)
