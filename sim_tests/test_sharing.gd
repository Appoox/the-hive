extends GutTest
# Sweet food that is brought home and given to the others from mouth to mouth (sim/sharing.gd, DESIGN.md §8.8): who comes for it, when, and
# giving a sip by the button.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var sharing: Sharing
var yours: Ant
var others: Array[Ant]
var fill: float


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 7, "starting_soldiers": 1, "starting_food": 900, "starting_larvae": 0}, true)
	tuning["foods"].merge({"drink_crumbs": 2.0, "sips": 4, "comes_from": 6.0, "guests": 3}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	for section: String in ["paving", "resin", "waste"]:
		tuning.erase(section)
	_build()


# Everybody stands on the floor of the chamber with the first store, and nobody has anything to do or is hungry.
func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	sharing = world.sharing()
	yours = world.find_ant(world.possessed_id)
	others = nest.ants.filter(func(ant: Ant) -> bool: return ant != yours)
	fill = 2.0 * world.colony.food_per_crumb()
	nest.queen.place += Vector2(60.0, 0.0)
	var middle := nest.stores[0].place
	world.movement().place(yours, nest.terrain, middle + Vector2(-1.0, 0.3))
	for i in range(others.size()):
		world.movement().place(others[i], nest.terrain, middle + Vector2(0.6 + 0.35 * i, 0.3))
		others[i].state = Ant.State.IDLE
		others[i].rest_left = 60.0
		others[i].crop = 0.0
		others[i].reserve = others[i].full_reserve


func _full(ant: Ant) -> void:
	ant.crop = fill
	ant.has_drunk = true


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.new())


func _with_some() -> int:
	return others.filter(func(ant: Ant) -> bool: return ant.crop > 0.0).size()


# --- They come --------------------------------------------------------------------------------------------------

func test_others_come_to_yours_when_it_stands_still_until_its_crop_is_empty():
	_full(yours)
	_tick(0.5)
	assert_gt(others.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.COMING_TO_DRINK).size(), 0)
	_tick(9.0)
	assert_lt(yours.crop, fill * 0.13)
	assert_eq(_with_some(), 4, "four sips for four ants")
	var all := yours.crop
	for ant in others:
		all += ant.crop + (ant.reserve - ant.full_reserve) * world.colony.upkeep()
	assert_almost_eq(all, fill, fill * 0.15, "nothing got lost")
	assert_eq(others.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.COMING_TO_DRINK).size(), 0, "and that is it")


func test_nobody_comes_while_it_runs():
	_full(yours)
	var input := TickInput.new()
	input.move = Vector2.LEFT
	for i in range(40):
		input.move = Vector2.LEFT if i % 20 < 10 else Vector2.RIGHT
		world.tick(input)
	assert_eq(_with_some(), 0)
	assert_almost_eq(yours.crop, fill, 0.01)


func test_they_come_to_any_other_ant_too_and_that_waits_for_them():
	_full(others[0])
	others[0].state = Ant.State.IDLE
	var where := others[0].position
	_tick(6.0)
	assert_lt(others[0].crop, fill * 0.5)
	assert_lt(others[0].position.distance_to(where), 1.5)


func test_whoever_has_some_already_does_not_come():
	for ant in others:
		ant.crop = fill * 0.25
	_full(yours)
	_tick(4.0)
	assert_almost_eq(yours.crop, fill, 0.01)


# Once in twenty long games: the ground below somebody who had come home with a drink was dug away in the same moment in which another one looked for the way to her.
func test_nobody_sets_out_to_one_whose_ground_has_just_been_dug_away():
	var host := others[0]
	_full(host)
	assert_true(sharing._finds_way(others[1], host, nest.terrain))
	var was := host.segment_index
	host.segment_index = 40
	assert_false(sharing._finds_way(others[1], host, nest.terrain))
	host.segment_index = -1
	assert_false(sharing._finds_way(others[1], host, nest.terrain), "nor to one that is falling")
	host.segment_index = was
	assert_true(sharing._finds_way(others[1], host, nest.terrain))


func test_nobody_comes_from_far_away_or_while_there_is_alarm():
	for ant in others:
		world.movement().place(ant, nest.terrain, Vector2(nest.layout.shaft_x(2.0), 2.0))
	_full(yours)
	_tick(3.0)
	assert_eq(_with_some(), 0, "from far away")
	_build()
	_full(yours)
	for ant in others:
		ant.roused_left = 30.0
	_tick(0.5)
	assert_eq(others.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.COMING_TO_DRINK).size(), 0, "in an alarm")


# --- By the button ------------------------------------------------------------------------------------------------

func _press() -> void:
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	world.tick(TickInput.new())


func test_a_press_gives_a_sip_to_the_ant_beside_it():
	for ant in others:
		ant.rest_left = 60.0
		ant.refuses_for = 60.0  # They do not come by themselves.
	world.movement().place(others[0], nest.terrain, yours.position + Vector2(0.7, 0.0))
	_full(yours)
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.GIVE_SIP)
	_press()
	assert_almost_eq(yours.crop, fill * 0.75, fill * 0.02)
	assert_almost_eq(others[0].crop, fill * 0.25, fill * 0.02)


func test_the_queen_gets_a_sip_first_and_is_less_hungry():
	for ant in others:
		ant.refuses_for = 60.0
	nest.queen.place = nest.floor_below(yours.position + Vector2(2.2, -0.2))
	nest.queen.facing = -1.0
	nest.queen.side = -1.0
	nest.queen.reserve = nest.queen.lasts * 0.3
	_full(yours)
	world.tick(TickInput.new())
	assert_eq(sharing.taker_for(yours, world), Sharing.Taker.QUEEN)
	_press()
	assert_almost_eq(nest.queen.reserve, nest.queen.lasts * 0.8, nest.queen.lasts * 0.02, "a sip is worth half a crumb")
	assert_almost_eq(yours.crop, fill * 0.75, fill * 0.02)
	assert_eq(nest.queen.eggs, 0, "she lays only for meat")


func test_a_hungry_queen_comes_for_it():
	for ant in others:
		ant.refuses_for = 60.0
	nest.queen.place = nest.queen.home
	nest.queen.reserve = nest.queen.lasts * 0.5
	_tick(0.1)
	world.movement().place(yours, nest.terrain, nest.queen.home + Vector2(-3.4, -0.1))
	_full(yours)
	_tick(6.0)
	assert_eq(sharing.taker_for(yours, world), Sharing.Taker.QUEEN)
	assert_lt(nest.queen.mouth().distance_to(yours.position), 1.2)


func test_without_anything_in_its_crop_there_is_nothing_to_give():
	world.movement().place(others[0], nest.terrain, yours.position + Vector2(0.7, 0.0))
	world.tick(TickInput.new())
	assert_ne(world.deed(), Handling.Deed.GIVE_SIP)


# --- The number ----------------------------------------------------------------------------------------------------

func test_what_all_have_in_their_crops_is_counted_in_crumbs():
	assert_eq(world.crumbs_in_crops(), 0)
	_full(yours)
	others[0].crop = fill * 0.5
	assert_eq(world.crumbs_in_crops(), 3)


func test_it_is_kept():
	_full(yours)
	_tick(0.5)
	var again := WorldState.give_back(WorldState.keep(world))
	for i in range(100):
		world.tick(TickInput.new())
		again.tick(TickInput.new())
	assert_eq(again.find_ant(again.possessed_id).crop, yours.crop)
	assert_eq(again.crumbs_in_crops(), world.crumbs_in_crops())
