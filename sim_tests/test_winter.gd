extends GutTest
# Winter: frost that gets into the nest, ants that go stiff in the snow and can be carried home, and food that lies
# buried (sim/frost.gd, sim/wintering.gd, sim/snow.gd, DESIGN.md §10.6).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const NOON := 0.35
const MIDNIGHT := 0.85

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["frost"].merge({"creeps_down": 1.5, "draught_takes": 4.0, "draught_loses": 0.01, "ant_warms": 0.0, "thaws_in": 20.0, "gone_in": 30.0, "larva_dies_in": 60.0,
		"stiff_speed": 0.2, "closes_after": 1e9, "closes_in": 10.0}, true)
	tuning["snow"].merge({"lasts_out": 60.0, "sun_helps": 1.5, "dark_share": 0.5, "dies_after": 100.0, "wakes_in": 6.0, "burden_speed": 0.75, "covers_in": 40.0,
		"smells_from": 2.0, "strokes": 3}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


# From here on it is winter, at this time of day, and snow lies everywhere.
func _winter(hour := NOON) -> void:
	world.daytime.days = 3
	world.daytime.hour = hour
	world.seasons().snow = 1.0


func _close(entrance: Entrance) -> Closing.Plug:
	for y: float in [3.2, 3.9, 4.6, 5.3, 6.0]:
		var plug := world.closing().plug_in_shaft(entrance, y, world)
		if plug != null:
			world.closing().close(plug, world)
			return plug
	return null


func _press() -> TickInput:
	var input := TickInput.new()
	input.act = true
	return input


# The player's ant, out in the snow so far from the entrance.
func _out(off: Vector2) -> Ant:
	var ant := world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = surface.entrances[0].place + off
	return ant


# --- In the nest --------------------------------------------------------------------------------

func test_frost_creeps_down_from_the_top_and_deep_chambers_stay_warm():
	assert_not_null(_close(nest.entrances[0]))
	_winter()
	_tick(150.0)
	var frost := world.frost()
	assert_true(frost.is_frozen(Vector2(3.5, 0.5)), "the ground at the top is hard")
	assert_eq(frost.at(Vector2(3.5, 8.5)), 0.0)
	assert_eq(frost.at(nest.nursery), 0.0)


# Until v0.11 four of the ten minutes of spring were over before the last chamber was warm: "hive still frozen though winter has passed".
func test_in_spring_the_frost_is_gone_soon_however_deep_it_was():
	_winter()
	world.frost().front = 15.0
	world.frost().deepest = 15.0
	_tick(60.0)
	assert_true(world.frost().is_frozen(nest.nursery))
	world.daytime.days = 4
	world.daytime.hour = 0.0
	_tick(1.0)
	assert_eq(world.seasons().current(), Seasons.Season.SPRING)
	var after := 1.0
	while after < 300.0 and nest.ants.any(func(ant: Ant) -> bool: return world.frost().is_frozen(ant.position)):
		_tick(1.0)
		after += 1.0
	assert_lt(after, 60.0, "nobody sits in the frost any more after %d seconds" % after)
	_tick(60.0)
	for index in range(world.frost().felt.size()):
		if world.frost().felt[index] >= Frost.FROZEN:
			fail_test("It is still frozen in tile %d" % index)
			return
	assert_eq(world.frost().front, 0.0)


func test_cold_air_comes_in_fast_by_an_open_shaft():
	_winter()
	_tick(20.0)
	assert_false(world.frost().is_frozen(nest.nursery), "but it takes a while")
	_tick(180.0)
	assert_true(world.frost().is_frozen(nest.nursery))
	# When it is closed the nest is warm again after a while.
	_close(nest.entrances[0])
	_tick(60.0)
	assert_false(world.frost().is_frozen(nest.nursery))


func test_larvae_die_of_the_frost_and_ants_only_get_stiff():
	_winter()
	assert_gt(world.colony.larvae.size(), 0)
	for larva in world.colony.larvae:
		larva.growth = 1.0
	_tick(200.0)
	var ants := world.living_ants().size()
	for ant in nest.ants:
		assert_gt(ant.chill, 0.5)
	_tick(120.0)
	assert_eq(world.colony.larvae.size(), 0)
	assert_eq(world.living_ants().size(), ants)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_FROZE))


func test_stiff_ants_are_slow():
	var ant := nest.ants[2]
	var quick := world._movement.full_speed(ant)
	ant.chill = 1.0
	world._movement.stiff_share = 0.2
	assert_almost_eq(world._movement.full_speed(ant), quick * 0.2, 0.001)


func test_a_larva_that_is_saved_in_time_gets_over_it():
	_winter()
	_tick(1.0)
	var frost := world.frost()
	var larva := world.colony.larvae[0]
	larva.frozen_for = 50.0
	_close(nest.entrances[0])
	_tick(60.0)
	assert_eq(larva.frozen_for, 0.0)
	assert_true(larva in world.colony.larvae)
	assert_false(frost.is_frozen(larva.place))


func test_many_ants_keep_each_other_warm():
	tuning["frost"]["ant_warms"] = 0.05
	_build()
	_winter()
	_tick(240.0)
	var warm := world.frost().at(nest.nursery)
	tuning["frost"]["ant_warms"] = 0.0
	_build()
	_winter()
	_tick(240.0)
	assert_lt(warm, world.frost().at(nest.nursery) - 0.15)


func test_in_winter_they_sit_around_the_brood():
	_winter()
	_close(nest.entrances[0])
	_tick(60.0)
	var near := 0
	var idle := 0
	for ant in nest.ants:
		if ant.state == Ant.State.IDLE and ant.is_on_surface():
			idle += 1
			near += 1 if nest.way_to_brood.distance_from(ant.square, ant.segment_index) <= Foraging.HUDDLE + 1.0 else 0
	assert_gt(idle, 5)
	assert_gte(near, idle - 2, "%d of %d" % [near, idle])


func test_the_brood_is_carried_to_where_it_is_warm():
	# Only the lowest chamber is cold: the others are warm.
	_close(nest.entrances[0])
	_winter()
	_tick(2.0)
	var frost := world.frost()
	var was_at := nest.nursery
	for i in range(1400):
		for y in range(floori(was_at.y) - 3, floori(was_at.y) + 3):
			for x in range(nest.terrain.width_tiles()):
				frost.cold[y * nest.terrain.width_tiles() + x] = 1.0
		frost.is_any = true
		world.tick(TickInput.away())
	assert_gt(nest.nursery.distance_to(was_at), 3.0)
	assert_gt(world.colony.larvae.size(), 0)
	for larva in world.colony.larvae:
		assert_true(larva.is_carried or not frost.is_too_cold(larva.place), str(larva.place))


# --- Closing the shafts ---------------------------------------------------------------------------

func test_workers_close_a_shaft_late_and_open_it_in_spring():
	tuning["frost"]["closes_after"] = 20.0
	_build()
	_winter()
	_tick(20.0)
	assert_eq(nest.plugs.size(), 0, "not before it is frozen inside")
	var after := 20.0
	while nest.plugs.is_empty() and after < 200.0:
		_tick(2.0)
		after += 2.0
	assert_eq(nest.plugs.size(), 1)
	assert_between(after, 40.0, 150.0, "after %d seconds" % after)
	_tick(100.0)
	assert_eq(nest.plugs.size(), 1, "and it stays closed")
	assert_false(world.frost().is_frozen(nest.nursery))
	world.daytime.days = 4
	world.daytime.hour = 0.2
	_tick(200.0)
	assert_eq(nest.plugs.size(), 0)


func test_nobody_closes_the_way_between_the_brood_and_the_store():
	# The store is in the top chamber and the brood in the lowest.
	var closing := world.closing()
	var entrance := nest.entrances[0]
	assert_lt(nest.granary.y, nest.nursery.y - 4.0)
	var above := 0
	var between := 0
	var y := 3.2
	while y < nest.nursery.y:
		var plug := closing.plug_in_shaft(entrance, y, world)
		if plug != null and plug.middle.y < nest.granary.y - 2.0:
			above += 1
			assert_true(closing.leaves_them_together(plug, nest), "above both of them, at %.1f" % y)
		elif plug != null and plug.middle.y > nest.granary.y + 1.0 and plug.middle.y < nest.nursery.y - 2.0:
			between += 1
			assert_false(closing.leaves_them_together(plug, nest), "between them, at %.1f" % y)
		y += 0.4
	assert_gt(above, 0)
	assert_gt(between, 0)
	nest.stores[0].food = 0.0
	y = nest.granary.y + 1.0
	while y < nest.nursery.y - 2.0:
		var plug := closing.plug_in_shaft(entrance, y, world)
		if plug != null and plug.middle.y > nest.granary.y + 1.0:
			assert_true(closing.leaves_them_together(plug, nest), "an empty one is no loss")
		y += 0.4


func test_a_second_way_in_does_not_make_them_starve_beside_a_full_store():
	# The cold still comes in by the other shaft when the first is closed, and there is no place left that would not cut off the store.
	tuning["frost"]["closes_after"] = 5.0
	tuning["frost"]["closes_in"] = 2.0
	_build()
	_winter()
	for i in range(8):
		_tick(20.0)
		for ant in nest.ants:
			assert_lt(nest.way_in.distance_from(ant.square, ant.segment_index), INF, "after %d seconds" % (i * 20 + 20))


func test_the_queen_is_fed_in_a_frozen_nest_too():
	# A nurse gives up after a while. But when she is stiff everything takes her as much longer, so she has as much more time: here it is minutes
	# from the store to the queen.
	tuning["frost"]["stiff_speed"] = 0.04
	tuning["frost"]["draught_loses"] = 0.0
	_build()
	_winter()
	_tick(140.0)
	for ant in nest.ants:
		assert_gt(ant.chill, 0.95)
	world.drain_events()
	nest.queen.reserve = nest.queen.lasts * 0.5
	_tick(240.0)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.QUEEN_FED))
	assert_lt(nest.queen.hunger(), 0.4)


func test_a_shaft_that_the_player_has_closed_stays_closed_in_winter():
	_winter()
	_close(nest.entrances[0])
	_tick(200.0)
	assert_eq(nest.plugs.size(), 1)


# --- Out in the snow -------------------------------------------------------------------------------

func test_the_players_ant_goes_stiff_in_the_snow_and_the_player_goes_on_as_another():
	_winter()
	var ant := _out(Vector2(9.0, 3.0))
	for i in range(roundi(80.0 / world.tick_seconds)):
		world.tick(TickInput.new())
	assert_eq(world.possessed_id, ant.id, "in the sun it lasts for a minute and a half")
	assert_gt(ant.chill, 0.3, "but it is getting slow")
	for i in range(roundi(20.0 / world.tick_seconds)):
		world.tick(TickInput.new())
	assert_ne(world.possessed_id, ant.id)
	assert_true(ant in surface.stiff)
	assert_false(ant in world.living_ants())


func test_at_night_that_goes_faster():
	_winter(MIDNIGHT)
	var ant := _out(Vector2(9.0, 3.0))
	for i in range(roundi(35.0 / world.tick_seconds)):
		world.tick(TickInput.new())
	assert_true(ant in surface.stiff)


func test_nobody_gets_cold_at_other_times_of_the_year():
	var ant := _out(Vector2(9.0, 3.0))
	for i in range(roundi(120.0 / world.tick_seconds)):
		world.tick(TickInput.new())
	assert_eq(ant.warmth, 1.0)
	assert_eq(world.possessed_id, ant.id)


func test_a_stiff_ant_can_be_carried_home_and_wakes_up():
	_winter()
	_close(nest.entrances[0])
	var stiff := _out(Vector2(6.0, 0.0))
	world.tick(TickInput.new())
	world.snow().get_stiff(stiff, world)
	var ant := _out(Vector2(6.3, 0.2))
	assert_ne(ant, stiff)
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.TAKE_ANT)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(ant.carried, Ant.Carried.ANT)
	assert_eq(ant.burden, stiff)
	assert_eq(surface.stiff.size(), 0)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_ANT)
	# Into the nest, past the closed shaft.
	world.come_in(ant)
	nest.ants.erase(ant)
	world._enter_nest(ant, nest.granary)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_true(stiff in nest.stiff)
	_tick(8.0)
	assert_eq(nest.stiff.size(), 0)
	assert_true(stiff in nest.ants)
	assert_eq(world.living_ants().size(), 12)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.ANT_WOKE_UP))


func test_a_stiff_ant_dies_in_the_night_or_wakes_up_in_spring():
	_winter(0.6)
	var ant := _out(Vector2(9.0, 3.0))
	world.tick(TickInput.new())
	world.snow().get_stiff(ant, world)
	_tick(60.0)
	assert_true(ant in surface.stiff, "it is still light")
	world.daytime.hour = 0.75
	_tick(150.0)
	assert_false(ant in surface.stiff)
	assert_false(ant in world.living_ants())
	# There is meat enough, so nobody will eat it.
	assert_eq(surface.waste.map(func(piece: Waste.Piece) -> int: return piece.of), [Waste.Of.DEAD_ANT])
	_build()
	_winter()
	ant = _out(Vector2(9.0, 3.0))
	world.tick(TickInput.new())
	world.snow().get_stiff(ant, world)
	_tick(20.0)
	world.daytime.days = 4
	world.daytime.hour = 0.2
	_tick(60.0)
	assert_eq(surface.stiff.size(), 0)
	assert_true(ant in world.living_ants())


# --- What lies under it -----------------------------------------------------------------------------

func _bury_seeds() -> SurfaceSim.FoodSource:
	for source in surface.sources:
		source.crumbs = 0
	var source := surface.sources[0]
	source.position = surface.entrances[0].place + Vector2(8.0, 0.0)
	source.kind = Crumb.Kind.NUT
	source.crumbs = 9
	source.full = 9
	return source


func test_seeds_and_nuts_lie_under_the_snow_and_can_be_dug_out():
	var source := _bury_seeds()
	surface.sources[1].crumbs = 6
	surface.sources[1].kind = Crumb.Kind.BERRY
	_winter()
	_tick(40.0)
	assert_true(source.is_buried)
	assert_eq(source.crumbs, 9, "they keep")
	assert_eq(surface.sources[1].crumbs, 0, "berries rot")
	assert_null(surface.food_near(source.position, 1.0))
	var ant := _out(Vector2(7.2, 0.0))
	world.tick(TickInput.new())
	assert_almost_eq(world.snow().way_to_dig(ant, world).x, 1.0, 0.01)
	assert_eq(world.deed(), Handling.Deed.NONE)
	for i in range(3):
		var stroke := TickInput.new(Vector2.ZERO, true, Vector2.RIGHT)
		stroke.strokes = 1
		world.tick(stroke)
	assert_false(source.is_buried)
	assert_eq(world.deed(), Handling.Deed.TAKE_FOOD)
	assert_eq(world.snow().pits.size(), 1)
	# New snow covers it again.
	world.weather().rain = 1.0
	world.weather().left = 100.0
	world.weather().snows = true
	for i in range(roundi(40.0 / world.tick_seconds)):
		ant.warmth = 1.0
		world.tick(TickInput.new())
	assert_true(source.is_buried)


func test_ants_leave_tracks_that_new_snow_covers():
	_winter()
	var ant := _out(Vector2(6.0, 0.0))
	for i in range(100):
		world.tick(TickInput.new(Vector2.RIGHT))
	var tracks := world.snow().tracks
	assert_gt(tracks.size(), 8)
	assert_lt(Vector2(tracks[-1].x, tracks[-1].y).distance_to(ant.position), 0.5)
	world.weather().rain = 1.0
	world.weather().left = 100.0
	for i in range(roundi(45.0 / world.tick_seconds)):
		ant.warmth = 1.0
		world.tick(TickInput.new())
	assert_lt(world.snow().tracks.size(), 3)


func test_everything_is_kept():
	_winter()
	var ant := _out(Vector2(9.0, 3.0))
	_bury_seeds()
	for i in range(60):
		world.tick(TickInput.new(Vector2.RIGHT))
	world.snow().get_stiff(ant, world)
	var second := _out(Vector2(9.0, 3.0))
	world.tick(TickInput.new())
	world.snow().take(second, ant, surface)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.snow().tracks, world.snow().tracks)
	assert_eq(again.frost().cold, world.frost().cold)
	assert_eq(again.find_ant(second.id).burden.id, ant.id)
	for i in range(100):
		world.tick(TickInput.new(Vector2.LEFT))
		again.tick(TickInput.new(Vector2.LEFT))
	assert_eq(again.find_ant(second.id).position, world.find_ant(second.id).position)


func test_without_the_sections_it_is_as_before():
	tuning.erase("frost")
	tuning.erase("snow")
	_build()
	var source := _bury_seeds()
	_winter()
	var ant := _out(Vector2(9.0, 3.0))
	for i in range(roundi(45.0 / world.tick_seconds)):
		world.tick(TickInput.new())
	assert_eq(world.possessed_id, ant.id)
	assert_eq(ant.warmth, 1.0)
	assert_eq(world.frost().at(nest.nursery), 0.0)
	assert_eq(source.crumbs, 0)
