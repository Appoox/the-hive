extends GutTest
# How a young queen founds a nest by the player's thumb (sim/founding.gd, DESIGN.md §8.7): breaking the ground, her chamber and the earth out of it, the first
# brood, and the colony that begins in the very nest that she has dug.

const Founder := preload("res://sim_tests/founder.gd")
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var land: World
var queen: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_alone.gd).
	tuning.erase("rivals")
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["day"]["night_share"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["flight"].merge({"bird_every": 0.0, "flies_at": 11.0}, true)
	tuning["founding"].merge({"breaks_in": 2.0, "rich_softer": 0.0, "loads_to_close": 3, "queen_body": 24, "eggs_ripen_in": 0.5, "first_eggs_take": 10.0,
		"first_meals": 3, "meal_keeps": 10.0, "goes_without": 15.0, "first_pupae_take": 10.0, "manures": 0.0, "keeps_her_for": 0.0}, true)
	_build()


func _build() -> void:
	kin = Kin.begin_alone(tuning)
	land = kin.worlds[0]
	queen = land.find_ant(land.possessed_id)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.new())


func _until(is_so: Callable, seconds: float, input: TickInput = null) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		kin.tick(input if input != null else TickInput.new())
	return INF


# On the ground, where there is room for a nest.
func _landed() -> void:
	queen.position = _room_near(land.surface.size / 2.0)
	queen.altitude = 0.0


func _room_near(place: Vector2) -> Vector2:
	for i in range(200):
		var there := place + Vector2.from_angle(i * 2.4) * i * 0.12
		if Founding.has_room_for_nest(there, land.surface):
			return there
	return place


func _hold(seconds: float) -> void:
	var input := TickInput.new()
	input.act = true
	_tick(seconds, input)
	kin.tick(TickInput.new())


# --- On the ground ----------------------------------------------------------------------------------

func test_she_throws_off_her_wings_and_breaks_the_ground_open():
	_landed()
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
	assert_eq(land.nest.queen.walker, queen, "from here on she is the queen of this nest")
	assert_eq(land.find_ant(land.possessed_id), queen)
	assert_almost_eq(land.surface.entrances[0].place.distance_to(at), 0.0, 0.01, "that is where the entrance is")
	assert_gt(land.surface.earth.height_at(at + Vector2(1.2, 0.0)) + land.surface.earth.height_at(at - Vector2(1.2, 0.0)) \
		+ land.surface.earth.height_at(at + Vector2(0.0, 1.2)) + land.surface.earth.height_at(at - Vector2(0.0, 1.2)), 0.0, "with a little earth around it")
	# And she can come out again as long as it is open.
	assert_lt(_until(func() -> bool: return queen.scene_id == land.surface.id, 5.0, TickInput.new(Vector2.UP)), INF)
	assert_null(land.nest.queen.walker)
	assert_eq(land.find_ant(land.possessed_id), queen)


func test_wet_ground_gives_way_sooner():
	_landed()
	land.founding.shed_wings(queen, land)
	land.weather().wet = 1.0
	assert_lt(land.weather().softens, 0.9)
	_hold(1.6)
	assert_eq(queen.scene_id, land.nest.id)


func test_rich_ground_is_softer():
	tuning["founding"]["rich_softer"] = 0.5
	_build()
	_landed()
	var soil := land.surface.plants.soil
	soil.richness.fill(0.0)
	assert_almost_eq(land.founding.takes_to_break(queen.position, land), 2.0, 1e-4)
	soil.richness.fill(1.0)
	assert_almost_eq(land.founding.takes_to_break(queen.position, land), 1.0, 1e-4)


func test_if_she_runs_off_she_begins_anew_somewhere_else():
	_landed()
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
	var surface := land.surface
	var stone := surface.obstacles[0]
	assert_false(Founding.has_room_for_nest(stone.from, surface))
	assert_false(Founding.has_room_for_nest(Vector2(3.0, 30.0), surface), "too close to the edge")
	queen.position = stone.from
	assert_eq(land.deed(), Handling.Deed.NONE)


func test_nobody_comes_out_of_nowhere_to_kill_her():
	_landed()
	land.founding.shed_wings(queen, land)
	_tick(60.0)
	assert_eq(land.surface.strangers.size(), 0)
	assert_eq(land.founding.health, 1.0)


func test_but_workers_of_the_rivals_attack_her_if_she_comes_across_them():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["flight"]["bird_every"] = 0.0
	_build()
	_landed()
	land.founding.shed_wings(queen, land)
	_tick(5.0)
	assert_eq(land.founding.health, 1.0, "far away from them nobody does her any harm")
	var theirs := kin.rivals.world
	queen.position = theirs.surface.entrances[0].place + Vector2(3.0, 0.0)
	for i in range(3):
		var one: Ant = theirs.nest.ants[0]
		theirs.go_out(one)
		one.position = queen.position + Vector2(1.5, i - 1.0)
	assert_lt(_until(func() -> bool: return land.founding.health < 0.8, 10.0), INF)
	assert_lt(_until(func() -> bool: return kin.is_lost(), 40.0), INF, "and if she does not get away they kill her")


func test_without_wings_she_does_not_fly():
	_landed()
	land.founding.shed_wings(queen, land)
	queen.position = Vector2(1.0, 30.0)
	_tick(1.5, TickInput.new(Vector2(-1.0, 0.0)))
	assert_eq(kin.worlds.size(), 1)
	assert_eq(land.deed(), Handling.Deed.NONE, "and there is no room for a nest at the edge")


# --- Her earth ------------------------------------------------------------------------------------------

# In a hole that is open at the top, with a chamber below it that somebody has dug clean.
func _in_chamber() -> void:
	_landed()
	land.founding.shed_wings(queen, land)
	land.break_ground(queen)
	var x := land.nest.entrances[0].x
	for i in range(8):
		land.nest.terrain.hollow_out(Vector2(x, 2.0 + 0.3 * i), 0.62)
	for i in range(12):
		land.nest.terrain.hollow_out(Vector2(x - 2.0 + 0.4 * i, 4.6), 0.7)
	land.nest.let_pieces_fall(1.0)
	land.nest.spoil.clear()
	land.nest.build_ways(land.movement())
	_place(Vector2(x, 5.2))


func _place(at: Vector2) -> void:
	land.movement().place(queen, land.nest.terrain, at)
	land.nest.queen._follow_walker()


# Right below the shaft, with so much earth in her jaws.
func _bring(cells: int) -> void:
	_place(Vector2(land.nest.entrances[0].x - 0.9, 4.0))
	queen.carried = Ant.Carried.SPOIL
	queen.load_cells = cells


func _shut_in(eggs: int) -> void:
	_in_chamber()
	for i in range(3):
		_bring(100)
		land.founding.fill_shaft(queen, land)
	_place(Vector2(land.nest.entrances[0].x, 5.2))
	_tick(0.5)
	assert_true(land.founding.is_shut_in(queen, land))
	for i in range(eggs):
		_place(Vector2(land.nest.entrances[0].x + 0.9 * (i % 4 - 1), 5.2))
		_tick(0.5)
		assert_lt(_until(func() -> bool: return land.deed() == Handling.Deed.LAY_EGG, 4.0), INF)
		_hold(0.05)
	assert_eq(land.colony.larvae.size(), eggs)


func test_what_she_digs_lies_there_and_she_can_carry_it_out():
	_landed()
	land.founding.shed_wings(queen, land)
	land.break_ground(queen)
	assert_eq(land.nest.spoil.size(), 0)
	var input := TickInput.new(Vector2.ZERO, true, Vector2.DOWN)
	input.strokes = TickInput.STEADILY
	_place(Vector2(land.nest.entrances[0].x, 2.4))
	_tick(6.0, input)
	var dug: int = land.nest.spoil.reduce(func(sum: int, pile: Hauling.Pile) -> int: return sum + pile.cells.size(), 0)
	assert_gt(dug, 60)
	assert_eq(land.deed(), Handling.Deed.TAKE_DIRT)
	_hold(0.05)
	assert_eq(queen.carried, Ant.Carried.SPOIL)
	assert_lt(_until(func() -> bool: return queen.scene_id == land.surface.id, 8.0, TickInput.new(Vector2.UP)), INF)
	assert_eq(land.deed(), Handling.Deed.PUT_DOWN_DIRT)
	var before := land.surface.earth.amount()
	_hold(0.05)
	assert_eq(queen.carried, Ant.Carried.NOTHING)
	assert_gt(land.surface.earth.amount(), before)


func test_three_loads_close_the_shaft():
	_in_chamber()
	assert_eq(land.deed(), Handling.Deed.NONE, "holding the button does not")
	for i in range(3):
		assert_false(land.founding.is_shut_in(queen, land))
		_bring(100)
		assert_eq(land.deed(), Handling.Deed.CLOSE_TUNNEL)
		assert_almost_eq(land.closing_share(), i / 3.0, 1e-4)
		_hold(0.05)
		assert_eq(queen.carried, Ant.Carried.NOTHING)
	_tick(0.5)
	assert_true(land.founding.is_shut_in(queen, land))
	assert_eq(land.nest.plugs.size(), 1)
	assert_eq(land.nest.spoil.map(func(pile: Hauling.Pile) -> Array: return [pile.place, pile.cells.size(), pile.is_yours]), [], "all of it is in there")
	# Whatever else she digs out goes onto that.
	_bring(60)
	assert_eq(land.deed(), Handling.Deed.CLOSE_TUNNEL)
	_hold(0.05)
	assert_eq(queen.carried, Ant.Carried.NOTHING)
	assert_eq(land.nest.spoil.size(), 0)


func test_a_few_crumbs_of_earth_are_no_load():
	_in_chamber()
	for i in range(4):
		_bring(10)
		_hold(0.05)
	assert_eq(land.founding.loads, 0)
	assert_eq(land.nest.plugs.size(), 0)
	# But they add up.
	for i in range(20):
		_bring(10)
		_hold(0.05)
	assert_eq(land.nest.plugs.size(), 1)


func test_she_does_not_take_out_again_what_she_has_put_into_the_shaft():
	_in_chamber()
	_bring(100)
	_hold(0.05)
	assert_eq(land.nest.spoil.size(), 1)
	assert_ne(land.deed(), Handling.Deed.TAKE_DIRT)
	assert_almost_eq(land.founding.goal_for_dirt(land).distance_to(land.founding.loads_at), 0.0, 1e-4, "that is where the next belongs")


# A shaft that goes on below the chamber, which lies deep down and to one side of it, as in the nest of somebody who digs without a plan.
func _in_deep_nest() -> Vector2:
	_landed()
	land.founding.shed_wings(queen, land)
	land.break_ground(queen)
	var x: float = land.nest.entrances[0].x
	for i in range(28):
		land.nest.terrain.hollow_out(Vector2(x + 0.06 * i, 2.0 + 0.3 * i), 0.62)
	for i in range(13):
		land.nest.terrain.hollow_out(Vector2(x + 1.4 + 0.4 * i, 7.6), 0.8)
	land.nest.let_pieces_fall(1.0)
	land.nest.spoil.clear()
	land.nest.build_ways(land.movement())
	var floor_there := land.nest.floor_below(Vector2(x + 4.0, 7.6))
	_place(floor_there)
	return floor_there


func test_the_shaft_is_closed_right_above_the_chamber_however_deep_that_is():
	var floor_there := _in_deep_nest()
	var goal := land.founding.goal_for_dirt(land)
	assert_ne(goal, Vector2.INF)
	assert_lt(goal.y, floor_there.y - 1.4, "above the chamber")
	assert_gt(goal.y, floor_there.y - 3.0, "but not far above it")
	assert_true(land.founding.shows_goal(queen, land))
	# From the end of the chamber that is nearest to the shaft.
	for i in range(3):
		assert_false(land.founding.is_shut_in(queen, land))
		_place(land.nest.floor_below(Vector2(land.nest.entrances[0].x + 2.6, 7.6)))
		queen.carried = Ant.Carried.SPOIL
		queen.load_cells = 100
		assert_eq(land.deed(), Handling.Deed.CLOSE_TUNNEL)
		_hold(0.05)
	_tick(0.5)
	assert_eq(land.nest.plugs.size(), 1)
	_place(floor_there)
	assert_true(land.founding.is_shut_in(queen, land))
	assert_false(land.founding.shows_goal(queen, land))
	assert_lt(_until(func() -> bool: return land.deed() == Handling.Deed.LAY_EGG, 4.0), INF)


func test_there_is_nothing_to_close_before_there_is_a_chamber():
	_landed()
	land.founding.shed_wings(queen, land)
	land.break_ground(queen)
	_tick(0.5)
	assert_eq(land.founding.goal_for_dirt(land), Vector2.INF)


func test_she_feeds_her_brood_also_if_the_shaft_is_open_again():
	_shut_in(1)
	_tick(11.0)
	assert_eq(land.deed(), Handling.Deed.FEED_LARVAE)
	var was: Vector2 = land.nest.plugs[0].middle
	land.nest.plugs.clear()
	for i in range(5):
		land.nest.terrain.hollow_out(was + Vector2(0.0, i * 0.4 - 0.8), 0.62)
	land.nest.build_ways(land.movement())
	assert_false(land.founding.is_shut_in(queen, land))
	assert_eq(land.deed(), Handling.Deed.FEED_LARVAE)
	_hold(0.05)
	assert_ne(land.deed(), Handling.Deed.LAY_EGG, "but she lays no more")


func test_what_she_has_put_down_she_can_take_up_again():
	_in_chamber()
	_place(Vector2(land.nest.entrances[0].x + 2.4, 5.2))
	queen.carried = Ant.Carried.SPOIL
	queen.load_cells = 100
	assert_eq(land.deed(), Handling.Deed.PUT_DOWN_DIRT, "too far from the shaft")
	_hold(0.05)
	assert_eq(queen.carried, Ant.Carried.NOTHING)
	for wait in range(3):
		_tick(0.4)
		assert_eq(land.deed(), Handling.Deed.TAKE_DIRT)
	_hold(0.05)
	assert_eq(queen.carried, Ant.Carried.SPOIL)
	assert_gt(queen.load_cells, 80)


func test_loose_dirt_closes_the_shaft_as_well_if_there_is_as_much_as_three_loads():
	_in_chamber()
	var x: float = land.nest.entrances[0].x
	for cells: int in [100, 200]:
		land.nest.put_dirt(Vector2(x, 2.0), 100)
		_tick(0.5)
		assert_false(land.founding.is_shut_in(queen, land), "%d cells are not enough" % cells)
	land.nest.put_dirt(Vector2(x, 2.0), 150)
	_tick(0.5)
	assert_true(land.founding.is_shut_in(queen, land))
	assert_eq(land.nest.plugs.size(), 0)
	_place(Vector2(x + 2.0, 5.2))
	assert_lt(_until(func() -> bool: return land.deed() == Handling.Deed.LAY_EGG, 4.0), INF, "so she can lay")
	_hold(0.05)
	assert_eq(land.colony.larvae.size(), 1)


func test_she_lays_no_egg_into_loose_dirt():
	_shut_in(0)
	_place(Vector2(land.nest.entrances[0].x, 5.2))
	land.nest.put_dirt(queen.position - Vector2(0.0, 0.3), 250)
	assert_eq(land.deed(), Handling.Deed.TAKE_DIRT)


# --- Her first brood ------------------------------------------------------------------------------------

# As long as it takes in the game, so that one can feed as many as there.
func _in_real_time() -> void:
	tuning["founding"].merge({"queen_body": 40, "eggs_ripen_in": 7.0, "first_eggs_take": 18.0, "meal_keeps": 18.0, "goes_without": 26.0, "first_pupae_take": 22.0}, true)
	_build()


func test_the_colony_begins_in_the_very_nest_that_she_has_dug():
	_in_real_time()
	var founder := Founder.new(kin)
	founder.eggs = 6
	var ground := PackedByteArray()
	var places := []
	while land.founding != null and founder.did.size() < 60 and founder.queen() != null:
		ground = land.nest.terrain.materials_snapshot()
		places = land.colony.larvae.map(func(larva: Colony.Larva) -> Vector2: return larva.place)
		founder.go_on()
	assert_null(land.founding, "it is a nest like any other now: %s" % [founder.did])
	assert_eq(land.nest.terrain.materials_snapshot(), ground, "nothing in the ground has changed")
	assert_eq(land.living_ants().size(), 1, "there is one worker")
	assert_eq(land.living_ants()[0].caste, Ant.Caste.WORKER)
	assert_eq(land.colony.larvae.size(), places.size() - 1)
	for larva in land.colony.larvae:
		assert_true(places.any(func(place: Vector2) -> bool: return place.distance_to(larva.place) < 0.05), "and the rest of the brood lies where it lay")
	assert_eq(land.colony.food, 0.0, "nothing has come out of nowhere")
	assert_eq(land.colony.meat, 0.0)
	assert_eq(land.possessed_id, queen.id, "the player is still the queen")
	assert_eq(land.find_ant(land.possessed_id), queen)
	assert_eq(land.nest.queen.walker, queen)
	assert_true(land.nest.queen.is_founder)
	assert_false(land.colony.is_queen_dead)
	assert_eq(land.nest.layout.chambers.size(), 1)
	assert_true(land.raids().comes)


func _colony(eggs := 6) -> void:
	_in_real_time()
	var founder := Founder.new(kin)
	founder.eggs = eggs
	while land.founding != null and founder.queen() != null:
		founder.go_on()


func test_the_player_goes_on_as_the_first_worker_and_she_raises_the_others_alone():
	_colony()
	assert_not_null(land.first_brood)
	var first := land.other_to_go_on_as()
	assert_eq(first, land.living_ants()[0])
	var input := TickInput.new()
	input.go_on = true
	kin.tick(input)
	assert_eq(land.possessed_id, first.id)
	assert_false(land.nest.queen.is_led())
	assert_false(land.nest.queen.is_founder)
	_tick(200.0, TickInput.away())
	assert_null(land.first_brood, "she has given everything that she had")
	assert_between(land.living_ants().size(), 7, 12, "about ten")
	for ant in land.living_ants():
		assert_gt(ant.build, 0.9, "she has fed all of them in time")
	assert_lt(land.nest.distance_to(land.nest.entrances[0], land.nest.ants[0]) if not land.nest.ants.is_empty() else 0.0, INF, "they have opened the shaft themselves")
	assert_false(land.colony.is_queen_dead)
	assert_gt(land.nest.queen.filled_out, 0.5, "and she has filled out")


func test_every_egg_and_every_meal_costs_her_something():
	_shut_in(3)
	assert_eq(land.founding.body_left, 21.0)
	for larva in land.colony.larvae:
		assert_true(larva.is_first)
	assert_lt(_until(func() -> bool: return land.colony.stage_of(land.colony.larvae[0]) == Colony.Stage.LARVA, 10.5), INF)
	land.drain_events()
	_place(land.colony.larvae[0].place - Vector2(0.0, 0.1))
	assert_eq(land.deed(), Handling.Deed.FEED_LARVAE)
	_hold(0.05)
	assert_eq(land.founding.body_left, 20.0)
	assert_eq(land.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_FED).size(), 1)


func test_eggs_ripen_one_after_the_other():
	tuning["founding"]["eggs_ripen_in"] = 5.0
	_build()
	_shut_in(1)
	assert_false(land.founding.can_lay(queen, land))
	assert_ne(land.deed(), Handling.Deed.LAY_EGG)
	assert_between(_until(func() -> bool: return land.deed() == Handling.Deed.LAY_EGG, 8.0), 4.0, 5.1)


func test_she_stands_still_while_she_lays():
	_shut_in(0)
	_tick(0.6)
	var input := TickInput.new(Vector2.RIGHT)
	input.act = true
	kin.tick(input)
	assert_eq(land.nest.queen.doing, Queen.Doing.LAYING)
	assert_eq(land.nest.queen.larva_id, land.colony.larvae[0].id)
	assert_lt(land.colony.larvae[0].place.distance_to(land.nest.queen.tail()), 0.4, "behind her")
	var at := queen.position
	_tick(1.0, TickInput.new(Vector2.RIGHT))
	assert_almost_eq(queen.position.distance_to(at), 0.0, 1e-3)
	_tick(2.5, TickInput.new(Vector2.RIGHT))
	assert_gt(queen.position.distance_to(at), 1.0)


func test_one_sees_when_there_are_too_many():
	_shut_in(6)
	assert_false(land.founding.is_short(land), "24 are enough for six eggs with three meals each")
	assert_lt(_until(func() -> bool: return land.deed() == Handling.Deed.LAY_EGG, 4.0), INF)
	_hold(0.05)
	assert_eq(land.colony.larvae.size(), 7)
	assert_true(land.founding.is_short(land))


func test_a_larva_that_gets_nothing_dies_and_is_a_meal_for_the_others():
	_shut_in(2)
	_tick(14.0)
	assert_eq(land.colony.larvae.size(), 2)
	var had := land.founding.body_left
	_tick(14.0)
	assert_eq(land.colony.larvae.size(), 0)
	assert_eq(land.founding.body_left, had + 2.0)


func test_whoever_has_gone_hungry_stays_small():
	var how := Founding.from_dict(tuning["founding"])
	assert_eq(how.build_after(0.0), 1.0)
	assert_almost_eq(how.build_after(1e3), Founding.SMALLEST, 1e-6)


func test_with_nothing_left_and_no_brood_she_dies():
	_shut_in(0)
	land.founding.body_left = 0.0
	_tick(Founding.LIVES_ON_FOR - 1.0)
	assert_false(kin.is_lost())
	_tick(2.0)
	assert_true(kin.is_lost())


# --- What she lives on herself -----------------------------------------------------------------------

func _gets_hungry(keeps_her_for: float, queen_body: int) -> void:
	tuning["founding"].merge({"keeps_her_for": keeps_her_for, "queen_body": queen_body}, true)
	_build()


func test_time_alone_uses_her_up_from_when_she_has_landed():
	_gets_hungry(2.0, 24)
	_tick(4.0, TickInput.new(Vector2.RIGHT))
	assert_gt(queen.altitude, 0.0)
	assert_eq(land.founding.body_left, 24.0, "in the air it is her wings that tire")
	_landed()
	_tick(4.0)
	assert_almost_eq(land.founding.body_left, 22.0, 0.05)
	_in_chamber()
	_tick(4.0)
	assert_almost_eq(land.founding.body_left, 20.0, 0.05, "and below the ground as well")


func test_whoever_does_nothing_starves_in_the_end_and_the_next_one_comes():
	_gets_hungry(1.0, 6)
	_landed()
	var she := queen
	assert_between(_until(func() -> bool: return land.find_ant(she.id) == null, 60.0), 25.0, 35.0)
	assert_true(kin.is_lost() or kin.worlds[0].founding != null)


func test_one_sees_that_it_will_not_do_for_herself_too():
	_shut_in(1)
	land.founding.body_left = 4.0
	assert_false(land.founding.is_short(land), "the egg needs three")
	land.founding.keeps_her_for = 10.0
	assert_true(land.founding.is_short(land), "and it takes fifty seconds, in which she needs five herself")
	land.founding.body_left = 9.0
	assert_false(land.founding.is_short(land))
	# Without any brood it has to do for one worker at least, with some time to spare: an egg, three meals, and the fifty seconds.
	land.colony.larvae.clear()
	land.founding.body_left = 14.0
	assert_false(land.founding.is_short(land))
	land.founding.body_left = 13.0
	assert_true(land.founding.is_short(land))


func test_once_she_has_a_worker_time_alone_costs_her_nothing_more():
	_in_real_time()
	tuning["founding"]["keeps_her_for"] = 20.0
	_build()
	var founder := Founder.new(kin)
	founder.eggs = 3
	while land.founding != null and founder.queen() != null:
		founder.go_on()
	assert_not_null(land.first_brood)
	assert_lt(land.first_brood.body_left, 40.0 - 3.0 - 5.0)
	var fed := 0
	var had: float = land.first_brood.body_left
	land.drain_events()
	for i in range(20 * 10):
		kin.tick(TickInput.new())
		fed += land.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_FED).size()
	assert_almost_eq(land.first_brood.body_left + fed, had, 0.01)


func test_eggs_fall_when_the_floor_below_them_is_dug_away():
	_shut_in(3)
	var egg := land.colony.larvae[0]
	var before := egg.place
	land.nest.terrain.hollow_out(before + Vector2(0.0, 0.5), 0.6)
	_tick(0.2)
	assert_gt(egg.place.y, before.y + 0.6)
	assert_almost_eq(egg.place.y, land.nest.floor_below(before - Vector2(0.0, 0.3)).y, 0.05)


func test_if_the_queen_dies_the_first_brood_gets_nothing_more_of_her():
	_colony()
	land.lose_queen()
	assert_eq(land.find_ant(land.possessed_id), land.living_ants()[0], "and the player goes on as the first worker")
	kin.tick(TickInput.new())
	assert_eq(land.first_brood.body_left if land.first_brood != null else 0.0, 0.0)


# --- What else she could do ----------------------------------------------------------------------------

func test_out_of_her_hole_again_she_digs_no_second_one():
	_landed()
	land.founding.shed_wings(queen, land)
	land.founding.broken_at = queen.position
	land.founding.broken = 0.99
	_hold(0.1)
	assert_eq(queen.scene_id, land.nest.id)
	assert_lt(_until(func() -> bool: return queen.scene_id == land.surface.id, 5.0, TickInput.new(Vector2.UP)), INF)
	assert_eq(land.deed(), Handling.Deed.NONE)


func test_if_the_player_only_looks_on_she_stays_where_she_is():
	_landed()
	land.founding.shed_wings(queen, land)
	_tick(8.0, TickInput.away())
	assert_eq(queen.altitude, 0.0)
	assert_eq(queen.flight, 0.0)
	assert_true(queen in land.surface.ants)
	land.break_ground(queen)
	_tick(30.0, TickInput.away())
	assert_eq(land.nest.queen.walker, queen, "and does not walk out again")
	var at := queen.position
	_tick(1.0, TickInput.new(Vector2.DOWN))
	assert_true(queen.is_steered, "until the player is back")
	assert_gt(queen.position.distance_to(at), 0.3)


func test_she_does_not_go_hungry_while_she_founds():
	_shut_in(1)
	queen.reserve = 1.0
	_tick(3.0)
	assert_eq(queen.reserve, queen.full_reserve)


func test_it_is_kept_in_the_middle_of_it():
	_shut_in(3)
	_tick(4.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_not_null(again)
	assert_eq(again.world().founding.body_left, land.founding.body_left)
	assert_eq(again.world().surface.entrances[0].place, land.surface.entrances[0].place)
	assert_not_null(again.world().nest.queen.walker)
	assert_eq(again.world().find_ant(again.world().possessed_id), again.world().nest.queen.walker)
	for i in range(20 * 4):
		again.tick(TickInput.new())
		kin.tick(TickInput.new())
	assert_eq(again.world().colony.larvae.size(), 3)
	assert_eq(again.world().colony.larvae[0].growth, land.colony.larvae[0].growth)


func test_loose_dirt_slows_her_down_after_it_has_been_kept_even_where_no_way_leads_to():
	_shut_in(0)
	# She has dug herself into a part of the nest from which there is no way to her first chamber. In that there is some dirt as well: otherwise the way to it would lead here.
	land.nest.put_dirt(Vector2(land.nest.entrances[0].x - 1.5, 5.0), 40)
	var there: Vector2 = Vector2(land.nest.entrances[0].x + 9.0, 5.0)
	land.nest.terrain.hollow_out(there, 1.0)
	land.nest.put_dirt(there + Vector2(0.0, 0.5), 60)
	_place(there + Vector2(0.0, 0.9))
	_tick(0.5)
	var again := WorldState.give_back_kin(WorldState.keep(kin)).world()
	var her := again.nest.queen.walker
	again.movement().step(her, again.nest.terrain, 0.05)
	assert_true(her.is_in_dirt)
	assert_eq(again.nest.way_to_brood.distance_from(her.square, her.segment_index), INF)  # Last, because whoever asks for a way from a place puts that into the net.


func test_the_first_brood_is_kept_too():
	_colony()
	_tick(3.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.world().first_brood.body_left, land.first_brood.body_left)
	for i in range(20 * 10):
		again.tick(TickInput.new())
		kin.tick(TickInput.new())
	assert_eq(again.world().living_ants().size(), land.living_ants().size())
	assert_eq(again.world().nest.queen.place, land.nest.queen.place)


func test_it_refuses_bad_numbers():
	assert_null(Founding.from_dict({"breaks_in": 1}))
	assert_push_error("Founding")
