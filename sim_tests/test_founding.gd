extends GutTest
# How a young queen founds a nest by the player's thumb (sim/founding.gd, sim/kin.gd, DESIGN.md §8.7): the land that nobody has seen yet, the strangers, the
# chamber, the first brood, and what comes after that.

const Founder := preload("res://sim_tests/founder.gd")
const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var mother: World
var queen: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_alone.gd).
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 5000}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["day"]["night_share"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["flight"].merge({"bird_every": 0.0, "flies_at": 11.0}, true)
	tuning["founding"].merge({"hunters": 0, "hunters_after": 1.0, "stranger_pace": 0.6, "hunters_bite": 0.12, "breaks_in": 2.0, "rich_softer": 0.0, "queen_body": 24, "first_eggs_take": 10.0,
		"first_meals": 3, "meal_keeps": 10.0, "goes_without": 15.0, "first_pupae_take": 10.0, "settled_width": 10.5, "settled_food": 12.0, "settled_meat": 14.0,
		"settled_brood": 4, "settled_garden": 0.0, "settled_tufts": 0}, true)
	_build()


func _build() -> void:
	mother = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	kin = Kin.of(mother, tuning)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.new())


func _until(is_so: Callable, seconds: float, input: TickInput = null) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		kin.tick(input if input != null else TickInput.new())
	return INF


# Over the edge in the air.
func _over() -> void:
	Founder.at_edge(kin)
	assert_lt(_until(func() -> bool: return kin.here == 1, 5.0, TickInput.new(Vector2(kin.side_from(0), 0.0))), INF)
	queen = kin.world().find_ant(kin.world().possessed_id)


# On the ground there, where there is room for a nest.
func _landed() -> void:
	_over()
	queen.position = _room_near(kin.world().surface.size / 2.0)
	queen.altitude = 0.0


func _room_near(place: Vector2) -> Vector2:
	for i in range(200):
		var there := place + Vector2.from_angle(i * 2.4) * i * 0.12
		if Founding.has_room_for_nest(there, kin.world().surface):
			return there
	return place


func _hold(seconds: float) -> void:
	var input := TickInput.new()
	input.act = true
	_tick(seconds, input)
	kin.tick(TickInput.new())


# --- The other land ---------------------------------------------------------------------------------

func test_beyond_the_edge_there_is_land_that_nobody_lives_on():
	assert_eq(kin.worlds.size(), 1)
	_over()
	assert_eq(kin.worlds.size(), 2)
	var land := kin.world()
	assert_not_null(land.founding)
	assert_eq(land.living_ants(), [queen] as Array[Ant])
	assert_gt(queen.altitude, 0.0, "she flies on")
	assert_eq(land.nest.open_area() < 2.0, true, "nobody has dug there")
	assert_false(Rect2(Vector2.ZERO, land.surface.size).has_point(land.surface.entrances[0].place))
	assert_eq(land.surface.earth.amount(), 0.0)
	assert_gt(land.surface.sources.size(), 0, "but there is food")
	# The first colony lives on meanwhile.
	var ticks := mother.tick_count
	_tick(1.0)
	assert_eq(mother.tick_count, ticks + 20)
	assert_not_null(mother.find_ant(0))


func test_only_a_young_queen_who_has_mated_finds_it():
	var ant := mother.find_ant(mother.possessed_id)
	kin.tick(TickInput.new())
	mother.go_out(ant)
	ant.position = Vector2(mother.surface.size.x - 1.0 if kin.side_from(0) > 0 else 1.0, 30.0)
	_tick(2.0, TickInput.new(Vector2(kin.side_from(0), 0.0)))
	assert_eq(kin.worlds.size(), 1)
	queen = Founder.at_edge(kin)
	queen.mated = 0.5
	_tick(3.0, TickInput.new(Vector2(kin.side_from(0), 0.0)))
	assert_eq(kin.worlds.size(), 1)


func test_she_can_fly_back_and_over_again():
	_over()
	var back := TickInput.new(Vector2(kin.side_from(1), 0.0))
	assert_lt(_until(func() -> bool: return kin.here == 0, 6.0, back), INF)
	assert_eq(kin.worlds.size(), 2)
	assert_not_null(mother.find_ant(mother.possessed_id))
	assert_lt(_until(func() -> bool: return kin.here == 1, 6.0, TickInput.new(Vector2(kin.side_from(0), 0.0))), INF)
	assert_eq(kin.worlds.size(), 2, "it is the same land")
	assert_eq(kin.world().founding.queen_id, kin.world().possessed_id)


# --- On the ground ----------------------------------------------------------------------------------

func test_she_throws_off_her_wings_and_breaks_the_ground_open():
	_landed()
	var land := kin.world()
	var at := queen.position
	assert_eq(land.deed(), Handling.Deed.SHED_WINGS)
	_hold(0.1)
	assert_true(queen.is_wingless)
	assert_almost_eq(Vector2(land.founding.wings_at.x, land.founding.wings_at.y).distance_to(at), 0.0, 0.01)
	assert_eq(land.deed(), Handling.Deed.BREAK_GROUND)
	_hold(1.0)
	assert_eq(queen.scene_id, land.surface.id)
	assert_between(land.closing_share(), 0.4, 0.6)
	_hold(1.2)
	assert_eq(queen.scene_id, land.nest.id)
	assert_almost_eq(land.surface.entrances[0].place.distance_to(at), 0.0, 0.01, "that is where the entrance is")
	assert_gt(land.surface.earth.height_at(at + Vector2(1.2, 0.0)) + land.surface.earth.height_at(at - Vector2(1.2, 0.0)) \
		+ land.surface.earth.height_at(at + Vector2(0.0, 1.2)) + land.surface.earth.height_at(at - Vector2(0.0, 1.2)), 0.0, "with a little earth around it")
	# And she can come out again as long as it is open.
	assert_lt(_until(func() -> bool: return queen.scene_id == land.surface.id, 5.0, TickInput.new(Vector2.UP)), INF)


func test_wet_ground_gives_way_sooner():
	_landed()
	kin.world().founding.shed_wings(queen, kin.world())
	mother.weather().wet = 1.0  # It is the same sky.
	assert_lt(kin.world().weather().softens, 0.9)
	_hold(1.6)
	assert_eq(queen.scene_id, kin.world().nest.id)


func test_rich_ground_is_softer():
	tuning["founding"]["rich_softer"] = 0.5
	_build()
	_landed()
	var land := kin.world()
	var soil := land.surface.plants.soil
	soil.richness.fill(0.0)
	assert_almost_eq(land.founding.takes_to_break(queen.position, land), 2.0, 1e-4)
	soil.richness.fill(1.0)
	assert_almost_eq(land.founding.takes_to_break(queen.position, land), 1.0, 1e-4)


func test_if_she_runs_off_she_begins_anew_somewhere_else():
	_landed()
	var land := kin.world()
	land.founding.shed_wings(queen, land)
	_hold(1.0)
	var at := queen.position
	assert_almost_eq(land.closing_share(), 0.5, 0.06)
	queen.position = _room_near(at + Vector2(4.0, 0.0))
	assert_eq(land.closing_share(), 0.0)
	queen.position = at
	assert_almost_eq(land.closing_share(), 0.5, 0.06, "it waits for her")
	queen.position = _room_near(at + Vector2(4.0, 0.0))
	_hold(0.5)
	assert_almost_eq(land.closing_share(), 0.25, 0.06)


func test_there_has_to_be_room_for_a_nest():
	_landed()
	var surface := kin.world().surface
	var stone := surface.obstacles[0]
	assert_false(Founding.has_room_for_nest(stone.from, surface))
	assert_false(Founding.has_room_for_nest(Vector2(3.0, 30.0), surface), "too close to the edge")
	queen.position = stone.from
	assert_eq(kin.world().deed(), Handling.Deed.NONE)


func test_strangers_hunt_her_and_kill_her():
	tuning["founding"]["hunters"] = 4
	_build()
	_landed()
	var land := kin.world()
	_tick(0.8)
	assert_eq(land.surface.strangers.size(), 0)
	_tick(1.0)
	assert_eq(land.surface.strangers.size(), 4)
	assert_eq(land.founding.health, 1.0)
	assert_lt(_until(func() -> bool: return land.founding.health < 0.8, 12.0), INF)
	assert_lt(_until(func() -> bool: return kin.here == 0, 12.0), INF)
	assert_eq(kin.worlds.size(), 1, "that land is forgotten")
	var ant := mother.find_ant(mother.possessed_id)
	assert_not_null(ant)
	assert_eq(ant.caste, Ant.Caste.WORKER, "and the player is at home again")


func test_she_can_run_away_from_them_and_below_the_ground_they_lose_her():
	tuning["founding"]["hunters"] = 3
	_build()
	_landed()
	var land := kin.world()
	_tick(2.0)
	# Away from all of them, in a curve that stays on the land.
	for i in range(20 * 10):
		var way := Vector2.ZERO
		for one in land.surface.strangers:
			way += (queen.position - one.position).normalized() / maxf(queen.position.distance_to(one.position), 0.5)
		way += (land.surface.size / 2.0 - queen.position) * 0.004
		kin.tick(TickInput.new(way.normalized()))
	assert_gt(land.founding.health, 0.5)
	queen.position = _room_near(queen.position)
	land.founding.shed_wings(queen, land)
	land.founding.broken_at = queen.position
	land.founding.broken = 0.99
	_hold(0.2)
	assert_eq(queen.scene_id, land.nest.id)
	var health := land.founding.health
	assert_lt(_until(func() -> bool: return land.surface.strangers.is_empty(), 60.0), INF)
	assert_eq(land.founding.health, health)


func test_if_she_dies_there_is_another_one_only_in_the_next_year():
	tuning["kin"]["queens_from"] = 5
	_build()
	_landed()
	assert_true(kin.world().founding != null)
	assert_eq(mother.queens_wanted, 0, "while she is on her way")
	kin.world().lose_young_queen(queen)
	kin.tick(TickInput.new())
	assert_eq(kin.worlds.size(), 1)
	assert_eq(mother.queens_wanted, 1)
	assert_false(mother._is_queen_due(mother.living_ants()))
	assert_gt(mother.queens_from_day, 2.5)
	mother.daytime.days = 4
	assert_true(mother._is_queen_due(mother.living_ants()))


# --- Below the ground ---------------------------------------------------------------------------------

# As long as it takes in the game, so that one can feed as many as there.
func _in_real_time() -> void:
	tuning["founding"].merge({"first_eggs_take": 18.0, "meal_keeps": 18.0, "goes_without": 26.0, "first_pupae_take": 22.0}, true)
	_build()


func test_she_raises_her_first_workers_and_the_player_goes_on_as_one():
	_in_real_time()
	Founder.at_edge(kin)
	var founder := Founder.new(kin)
	founder.eggs = 6
	founder.run(300.0)
	assert_eq(kin.here, 1)
	var land := kin.world()
	assert_null(land.founding, "it is a nest like any other now: %s" % [founder.did])
	var ants := land.living_ants()
	assert_eq(ants.size(), 6)
	for ant in ants:
		assert_eq(ant.caste, Ant.Caste.WORKER)
		assert_gt(ant.build, 0.95, "she has fed all of them in time")
	assert_not_null(land.find_ant(land.possessed_id))
	assert_false(land.colony.is_queen_dead)
	assert_false(land.nest.queen.is_starved())
	assert_eq(land.nest.layout.chambers.size(), 1)
	var ends := land.nest.floor_ends(land.nest.floor_below(land.nest.nursery))
	assert_gt(ends.y - ends.x, 9.0)
	assert_eq(land.colony.larvae.size(), 4)
	assert_eq(land.colony.crumbs_stored(), 12)
	assert_eq(land.colony.pieces_stored(), 14)
	assert_eq(land.foods().larder_with_meat(land.nest).food, land.colony.meat, "where they find it")
	assert_lt(land.nest.distance_to(land.nest.entrances[0], ants[0]), INF, "the shaft is open")
	assert_true(land.raids().comes)
	# And it lives on by itself.
	_tick(240.0, TickInput.away())
	assert_gt(land.living_ants().size(), 6)
	assert_false(land.colony.is_queen_dead)
	assert_eq(mother.queens_wanted, 0, "one daughter is enough")


func _shut_in(eggs: int) -> void:
	_landed()
	var land := kin.world()
	land.founding.shed_wings(queen, land)
	land.break_ground(queen)
	# A chamber below the hole, and the shaft closed above it.
	var x := land.nest.entrances[0].x
	for i in range(8):
		land.nest.terrain.hollow_out(Vector2(x, 2.0 + 0.3 * i), 0.62)
	for i in range(12):
		land.nest.terrain.hollow_out(Vector2(x - 2.0 + 0.4 * i, 4.6), 0.7)
	land.nest.build_ways(land.movement())
	land.movement().place(queen, land.nest.terrain, Vector2(x, 5.2))
	assert_eq(land.deed(), Handling.Deed.CLOSE_TUNNEL)
	_hold(land.closing().close_time + 0.2)
	_tick(0.5)
	assert_true(land.founding.is_shut_in(queen, land))
	for i in range(eggs):
		assert_eq(land.deed(), Handling.Deed.LAY_EGG)
		_hold(0.05)
	assert_eq(land.colony.larvae.size(), eggs)


func test_every_egg_and_every_meal_costs_her_something():
	_shut_in(3)
	var land := kin.world()
	assert_eq(land.founding.body_left, 21.0)
	for larva in land.colony.larvae:
		assert_eq(land.colony.stage_of(larva), Colony.Stage.EGG)
	_tick(10.5)
	assert_eq(land.colony.stage_of(land.colony.larvae[0]), Colony.Stage.LARVA)
	queen.position = land.colony.larvae[0].place
	assert_eq(land.deed(), Handling.Deed.FEED_LARVAE)
	_hold(0.05)
	assert_eq(land.founding.body_left, 20.0)
	assert_eq(land.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_FED).size(), 1)


func test_one_sees_when_there_are_too_many():
	_shut_in(6)
	var land := kin.world()
	assert_false(land.founding.is_short(land), "24 are enough for six eggs with three meals each")
	_hold(0.05)
	assert_eq(land.colony.larvae.size(), 7)
	assert_true(land.founding.is_short(land))


func test_a_larva_that_gets_nothing_dies_and_is_a_meal_for_the_others():
	_shut_in(2)
	var land := kin.world()
	_tick(20.0)
	assert_eq(land.colony.larvae.size(), 2)
	var had := land.founding.body_left
	_tick(8.0)
	assert_eq(land.colony.larvae.size(), 0)
	assert_eq(land.founding.body_left, had + 2.0)


func test_whoever_has_gone_hungry_stays_small():
	var how := Founding.from_dict(tuning["founding"])
	assert_eq(how.build_after(0.0), 1.0)
	assert_almost_eq(how.build_after(1e3), Founding.SMALLEST, 1e-6)


func test_with_nothing_left_and_no_brood_she_dies():
	_shut_in(0)
	kin.world().founding.body_left = 0.0
	_tick(Founding.LIVES_ON_FOR - 1.0)
	assert_eq(kin.here, 1)
	_tick(2.0)
	assert_eq(kin.here, 0)
	assert_eq(kin.worlds.size(), 1)


func test_too_many_eggs_are_worse_than_enough():
	var raised := []
	for eggs in [6, 9]:
		_in_real_time()
		Founder.at_edge(kin)
		var founder := Founder.new(kin)
		founder.eggs = eggs
		founder.run(300.0)
		raised.append(kin.world().living_ants().size() if kin.here == 1 else 0)
	assert_eq(raised[0], 6)
	assert_between(raised[1], 1, 5)


func test_eggs_fall_when_the_floor_below_them_is_dug_away():
	_shut_in(3)
	var land := kin.world()
	var egg := land.colony.larvae[0]
	var before := egg.place
	land.nest.terrain.hollow_out(before + Vector2(0.0, 0.5), 0.6)
	_tick(0.2)
	assert_gt(egg.place.y, before.y + 0.6)
	assert_almost_eq(egg.place.y, land.nest.floor_below(before - Vector2(0.0, 0.3)).y, 0.05)


# --- What else she could do ----------------------------------------------------------------------------

func test_without_wings_she_neither_flies_nor_goes_back():
	_landed()
	var land := kin.world()
	land.founding.shed_wings(queen, land)
	queen.position = Vector2(1.0 if kin.side_from(1) < 0 else land.surface.size.x - 1.0, 30.0)
	_tick(1.5, TickInput.new(Vector2(kin.side_from(1), 0.0)))
	assert_eq(kin.here, 1)
	assert_eq(land.deed(), Handling.Deed.NONE, "and there is no room for a nest at the edge")
	assert_eq(land.swarming().deed_for(queen, mother), Handling.Deed.NONE)


func test_out_of_her_hole_again_she_digs_no_second_one_and_others_come():
	tuning["founding"]["hunters"] = 2
	_build()
	_landed()
	var land := kin.world()
	land.founding.shed_wings(queen, land)
	land.founding.broken_at = queen.position
	land.founding.broken = 0.99
	_hold(0.1)
	assert_eq(queen.scene_id, land.nest.id)
	_tick(3.0)
	assert_eq(land.surface.strangers.size(), 0, "nobody has seen her")
	assert_lt(_until(func() -> bool: return queen.scene_id == land.surface.id, 5.0, TickInput.new(Vector2.UP)), INF)
	assert_eq(land.deed(), Handling.Deed.NONE)
	_tick(1.2)
	assert_eq(land.surface.strangers.size(), 2)


func test_if_the_player_only_looks_on_she_stays_where_she_is():
	_landed()
	var land := kin.world()
	land.founding.shed_wings(queen, land)
	_tick(land.swarming().waits_for * 0.0 + 8.0, TickInput.away())
	assert_eq(queen.altitude, 0.0)
	assert_eq(queen.flight, 0.0)
	assert_true(queen in land.surface.ants)
	land.break_ground(queen)
	_tick(30.0, TickInput.away())
	assert_true(queen in land.nest.ants, "and does not walk out again")


func test_she_does_not_go_hungry_while_she_founds():
	_shut_in(1)
	queen.reserve = 1.0
	_tick(3.0)
	assert_eq(queen.reserve, queen.full_reserve)


# --- All the rest -------------------------------------------------------------------------------------

func test_without_the_player_it_goes_as_before():
	mother.flown = 1
	kin.founds_in = 0.05
	_tick(0.2)
	assert_eq(kin.worlds.size(), 2)
	assert_null(kin.worlds[1].founding)
	assert_eq(kin.worlds[1].surface.entrances[0].place, kin.worlds[1].surface.size / 2.0)


func test_it_is_kept_in_the_middle_of_it():
	_shut_in(3)
	_tick(4.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_not_null(again)
	assert_eq(again.here, 1)
	assert_eq(again.world().founding.body_left, kin.world().founding.body_left)
	assert_eq(again.world().surface.entrances[0].place, kin.world().surface.entrances[0].place)
	for i in range(20 * 8):
		again.tick(TickInput.new())
		kin.tick(TickInput.new())
	assert_eq(again.world().colony.larvae.size(), 3)
	assert_eq(again.world().colony.larvae[0].growth, kin.world().colony.larvae[0].growth)


func test_it_refuses_bad_numbers():
	assert_null(Founding.from_dict({"hunters": 1}))
	assert_push_error("Founding")
