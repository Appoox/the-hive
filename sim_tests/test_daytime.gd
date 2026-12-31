extends GutTest
# Day and night (DESIGN.md §10.4).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const DAY := {"length": 100.0, "night_share": 0.3, "begins_at": 0.1, "outings_at_night": 0.25, "sight_at_night": 0.5, "worms_at_night": 2.0}

var tuning: Dictionary


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("weather")
	tuning.erase("seasons")
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["colony"]["starting_food"] = 1000.0
	tuning["day"] = DAY.duplicate()


func _world() -> World:
	return World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)


func test_it_gets_dark_and_light_again():
	var day := Daytime.from_dict(DAY)
	var dark := 0.0
	var before := day.darkness()
	for i in range(2000):
		day.update(0.05)
		assert_lt(absf(day.darkness() - before), 0.02, "never at once")
		before = day.darkness()
		dark += before * 0.05
	assert_almost_eq(dark, 30.0, 0.5, "three tenths of 100 seconds")
	assert_almost_eq(day.hour, 0.1, 1e-6, "a whole day later")
	day.hour = 0.4
	assert_eq(day.darkness(), 0.0)
	assert_false(day.is_night())
	day.hour = 0.85
	assert_almost_eq(day.darkness(), 1.0, 1e-6)
	assert_true(day.is_night())
	assert_almost_eq(day.way_across(), 0.5, 1e-6, "midnight")


func test_without_a_section_it_is_always_day():
	tuning.erase("day")
	var world := _world()
	for i in range(100):
		world.tick(TickInput.away())
	assert_eq(world.daytime.darkness(), 0.0)
	assert_eq(world.daytime.pace_of_worms(), 1.0)
	assert_eq(world.nest.outings, 1.0)


func test_worms_come_rather_at_night_but_not_more_often():
	var day := Daytime.from_dict(DAY)
	var gone := 0.0
	for i in range(2000):
		day.update(0.05)
		gone += day.pace_of_worms() * 0.05
	assert_almost_eq(gone, 100.0, 0.5)
	day.hour = 0.85
	var night := day.pace_of_worms()
	day.hour = 0.4
	assert_almost_eq(night, day.pace_of_worms() * 2.0, 1e-6)


func test_in_the_dark_few_go_out_and_they_see_less_far():
	tuning["day"]["length"] = 1e6  # It stays what time it is.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.2
	var outside := []
	for hour: float in [0.4, 0.85]:
		var world := _world()
		world.daytime.hour = hour
		var out := 0
		for i in range(20 * 120):
			world.tick(TickInput.away())
			out += world.surface.ants.size()
		outside.append(out)
		var send := TickInput.away()
		send.send_worm = true
		world.tick(send)
		world.tick(TickInput.away())
		var worm := world.raids().worm
		assert_eq(world.raids().is_seen_from(worm.mouth() + Vector2(2.0, 0.0), SceneSim.SceneId.SURFACE), hour < 0.5, "from 3 tiles away by day, and 1.5 at night")
	assert_lt(float(outside[1]), outside[0] * 0.7, "%d ticks outside by day, %d at night" % outside)


func test_the_hour_is_kept():
	var world := _world()
	for i in range(700):
		world.tick(TickInput.away())
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.daytime.hour, world.daytime.hour)


func test_it_refuses_bad_numbers():
	for bad: Dictionary in [{"length": 0.0}, {"night_share": 0.9}, {"worms_at_night": 0.0}, {"sight_at_night": -1.0}]:
		assert_null(Daytime.from_dict(DAY.merged(bad, true)))
		assert_push_error(bad.keys()[0])
