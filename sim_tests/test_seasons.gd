extends GutTest
# The year (sim/seasons.gd, DESIGN.md §10.6): each season lasts a day and has a character of its own, and in
# winter the colony lives on what it has stored.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const DAY := 600.0

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 1, "starting_food": 600}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["day"].merge({"length": DAY, "begins_at": 0.1}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


# Goes on in this season, at this hour of its day.
func _in(season: int, hour := 0.4) -> void:
	world.daytime.days = season
	world.daytime.hour = hour
	world.tick(TickInput.away())


func test_a_season_lasts_a_day_and_changes_at_sunrise():
	assert_eq(world.seasons().current(), Seasons.Season.SPRING)
	_tick(DAY * 0.9 - 1.0)
	assert_eq(world.seasons().current(), Seasons.Season.SPRING)
	_tick(2.0)
	assert_eq(world.seasons().current(), Seasons.Season.SUMMER)
	assert_eq(world.daytime.days, 1)
	_in(3)
	assert_eq(world.seasons().current(), Seasons.Season.WINTER)
	_in(4)
	assert_eq(world.seasons().current(), Seasons.Season.SPRING, "and then all over again")


func test_the_button_goes_on_to_the_next_one():
	var hour := world.daytime.hour
	var next := TickInput.away()
	next.send_season = true
	for season in [1, 2, 3, 0]:
		world.tick(next)
		assert_eq(world.seasons().current(), season)
	assert_almost_eq(world.daytime.hour, hour, 0.01, "at the same time of its day")
	assert_eq(world.daytime.days, 0)


func test_all_four_together_are_always_one():
	for i in range(80):
		world.seasons().year = i * 0.05
		var sum := 0.0
		for season in range(4):
			sum += world.seasons().share(season)
		assert_almost_eq(sum, 1.0, 1e-4)


func test_each_season_has_a_character_of_its_own():
	_in(0)
	var spring := [world.seasons().rain(), world.seasons().insects(), world.seasons().growth()]
	_in(1)
	assert_lt(world.seasons().rain(), spring[0], "summer is dry")
	assert_gt(world.seasons().insects(), spring[1], "and full of insects")
	_in(2)
	assert_gt(world.seasons().growth(), 1.5, "autumn has more to gather")
	assert_gt(spring[2], 1.5, "and in spring everything sprouts")
	_in(3)
	assert_eq(world.seasons().growth(), 0.0)
	assert_eq(world.seasons().insects(), 0.0)


func test_in_autumn_there_is_more_that_keeps():
	var keeps := []
	for season in [1, 2]:
		_in(season)
		var kept := 0
		var rng := Rng.new(5)
		for i in range(600):
			kept += 0 if Crumb.is_fresh(Crumb.pick(i / 600.0, rng, surface.pulls)) else 1
		keeps.append(kept)
	assert_gt(float(keeps[1]), keeps[0] * 1.15)


# --- Winter --------------------------------------------------------------------------------------

func test_nobody_goes_out_and_whoever_is_out_comes_home():
	tuning["foraging"]["scout_chance"] = 1.0
	_build()
	_tick(60.0)
	assert_gt(surface.ants.size(), 0)
	_in(3, 0.1)
	for ant in surface.ants:
		if ant.state == Ant.State.FORAGING:
			assert_lt(ant.search_left, INF)
	_tick(90.0)
	assert_eq(surface.ants.size(), 0)
	# Not even when they are hungry.
	world.colony.food = 0.0
	for store in nest.stores:
		store.food = 0.0
	for ant in world.living_ants():
		ant.reserve = ant.full_reserve * 0.3
	for i in range(20 * 60):
		world.tick(TickInput.away())
		assert_eq(surface.ants.size(), 0)
		if not surface.ants.is_empty():
			break


func test_what_lies_outside_is_gone_and_comes_back_in_spring():
	assert_gt(surface.crumbs_left(), 20)
	for source in surface.sources.slice(0, 2):
		source.kind = Crumb.Kind.BERRY
	for source in surface.sources.slice(2):
		source.kind = Crumb.Kind.NUT
	_in(3, 0.1)
	_tick(260.0)
	# Berries are gone for good, and nuts lie under the snow (Snow).
	for source in surface.sources:
		assert_true(source.crumbs == 0 if source.kind == Crumb.Kind.BERRY else source.is_buried or source.crumbs == 0)
	assert_eq(surface.insects.size(), 0)
	assert_eq(world.seasons().snow, 1.0)
	_in(4, 0.2)
	_tick(300.0)
	assert_eq(world.seasons().snow, 0.0)
	assert_gt(surface.crumbs_left(), 0)
	assert_gt(surface.insects.size(), 0)


func test_ants_get_less_hungry_at_home_and_the_queen_does_not_lay():
	for season in [1, 3]:
		_in(season)
		_tick(8.0)  # She finishes an egg that she has begun.
		world.colony.food = 1e6
		nest.stores[0].food = 1e6
		world.colony.meat = 1e5
		for ant in world.living_ants():
			ant.reserve = ant.full_reserve
			ant.crop = 0.0
		var had := world.living_ants()[0].reserve
		world.drain_events()
		world.tick(TickInput.away())
		var lost := had - world.living_ants()[0].reserve
		assert_almost_eq(lost, world.tick_seconds * (0.7 if season == 3 else 1.0), 1e-4)
		world.colony.next_larva = 0.0
		_tick(60.0)
		var laid := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_LAID).size()
		if season == 3:
			assert_eq(laid, 0)


func test_the_players_ant_freezes_outside():
	var ant := world.find_ant(world.possessed_id)
	_in(3)
	world.seasons().snow = 1.0
	world.tick(TickInput.new())  # From now on it is the player's, and that one lasts longer.
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = surface.entrances[0].place + Vector2(6.0, 6.0)
	ant.reserve = ant.full_reserve * 0.9
	ant.crop = 0.0
	for source in surface.sources + surface.drops:
		source.crumbs = 0
	surface.insects.clear()
	var had := ant.reserve
	for i in range(20):
		world.tick(TickInput.new(Vector2.RIGHT))
	assert_almost_eq(had - ant.reserve, float(tuning["seasons"]["cold_drains"]), 0.2)
	assert_almost_eq(surface.pace, float(tuning["seasons"]["winter_speed"]), 1e-3)


func test_no_worm_comes_in_winter():
	world.raids().next_in = 100.0
	world.raids().visits = 2
	_in(3, 0.3)
	_tick(60.0)
	assert_almost_eq(world.raids().next_in, 100.0, 0.1)


func test_snow_does_not_flood_the_nest_but_melting_snow_does():
	surface.earth.heights.fill(0.0)
	_in(3, 0.3)
	var input := TickInput.away()
	input.send_rain = true
	world.tick(input)
	_tick(20.0)
	assert_gt(world.weather().rain, 0.9)
	assert_true(world.weather().snows)
	assert_eq(world.weather().wet, 0.0)
	assert_true(nest.terrain.water == null or nest.terrain.water.count == 0)
	world.weather().left = 0.1
	world.seasons().snow = 1.0
	_in(4, 0.15)
	_tick(20.0)
	assert_gt(world.weather().wet, 0.3)
	assert_gt(nest.terrain.water.count, 20)


# --- Kept, off, and over two nests ----------------------------------------------------------------

func test_it_is_kept_and_older_colonies_get_it():
	_in(2)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.seasons().current(), Seasons.Season.AUTUMN)
	assert_eq(again.daytime.days, 2)
	again._seasons = null
	assert_true(again.retune(tuning))
	assert_true(again.seasons().is_on)


func test_without_the_section_it_is_always_the_same():
	tuning.erase("seasons")
	_build()
	for season in range(4):
		_in(season)
		assert_eq(world.seasons().rain(), 1.0)
		assert_eq(world.seasons().growth(), 1.0)
		assert_eq(world.seasons().hunger(true), 1.0)
		assert_false(world.seasons().is_winter())
		assert_eq(surface.pace, 1.0)
