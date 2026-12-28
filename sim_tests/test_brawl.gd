extends GutTest
# Ants of two colonies that meet outside (DESIGN.md §15.10).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# Between both nests, with nothing in the way.
const MIDDLE := Vector2(90.0, 40.0)

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var brawl: Brawl


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["surface"].merge({"stone_count": 0, "twig_count": 0}, true)
	tuning.erase("plants")
	tuning.erase("litter")
	tuning.erase("weather")
	_begin()


func _begin() -> void:
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	brawl = kin.rivals.brawl
	# Nobody else comes out.
	for world: World in [yours, theirs]:
		for ant in world.nest.ants:
			ant.rest_left = 1e6


func _outside(world: World, place: Vector2, caste := Ant.Caste.WORKER) -> Ant:
	var ant := world._add_colony_ant(caste, world.nest.granary)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place
	ant.reserve = 1e6
	ant.state = Ant.State.FORAGING
	return ant


# The player's ant, outside and in hand.
func _steered(place: Vector2) -> Ant:
	kin.tick(TickInput.new())
	var ant := yours.find_ant(yours.possessed_id)
	ant.entrance_id = 0
	yours.go_out(ant)
	ant.position = place
	ant.reserve = 1e6
	return ant


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.away())


func test_two_that_meet_attack_each_other():
	var a := _outside(yours, MIDDLE)
	var b := _outside(theirs, MIDDLE + Vector2(1.2, 0.0))
	_tick(1.5)
	assert_eq(a.state, Ant.State.BRAWLING)
	assert_eq(b.state, Ant.State.BRAWLING)
	assert_lt(a.health, yours.raids().soldier_health)
	assert_lt(b.health, yours.raids().soldier_health)


func test_from_further_off_nobody_can_tell():
	var a := _outside(yours, MIDDLE)
	var b := _outside(theirs, MIDDLE + Vector2(brawl.smelled_from + 3.0, 0.0))
	a.state = Ant.State.RETURNING
	b.state = Ant.State.RETURNING
	brawl.update(yours, theirs, 0.05)
	assert_ne(a.state, Ant.State.BRAWLING)
	assert_ne(b.state, Ant.State.BRAWLING)


func test_whoever_attacks_calls_those_who_are_close():
	var a := _outside(yours, MIDDLE)
	var near := _outside(yours, MIDDLE + Vector2(-4.0, 0.0))
	var far := _outside(yours, MIDDLE + Vector2(-brawl.calls_from - 6.0, 0.0))
	_outside(theirs, MIDDLE + Vector2(1.0, 0.0))
	brawl.update(yours, theirs, 0.05)
	assert_eq(a.state, Ant.State.BRAWLING)
	assert_eq(near.state, Ant.State.BRAWLING)
	assert_ne(far.state, Ant.State.BRAWLING)


func test_whoever_is_alone_against_many_runs():
	var a := _outside(yours, MIDDLE)
	for i in range(4):
		_outside(theirs, MIDDLE + Vector2(1.4, -0.9 + i * 0.6))
	brawl.update(yours, theirs, 0.05)
	assert_eq(a.state, Ant.State.BRAWLING)
	assert_gt(a.runs_for, 0.0)
	assert_false(brawl.dares(a, yours, theirs))


func test_one_is_bolder_at_home():
	kin.tick(TickInput.away())
	var at_home := _outside(yours, yours.surface.entrances[0].place + Vector2(3.0, 0.0))
	_outside(theirs, at_home.position + Vector2(1.0, 0.0))
	_outside(theirs, at_home.position + Vector2(1.0, 0.8))
	assert_true(brawl.dares(at_home, yours, theirs), "against two")
	var out_there := _outside(yours, theirs.surface.entrances[0].place + Vector2(3.0, 20.0))
	_outside(theirs, out_there.position + Vector2(1.0, 0.0))
	assert_true(brawl.dares(out_there, yours, theirs), "and out there against one")
	_outside(theirs, out_there.position + Vector2(1.0, 0.8))
	assert_false(brawl.dares(out_there, yours, theirs), "but not against two")


func test_a_soldier_counts_for_more_and_bites_harder():
	var a := _outside(yours, MIDDLE, Ant.Caste.SOLDIER)
	var b := _outside(theirs, MIDDLE + Vector2(0.7, 0.0))
	brawl._bite(a, b, 1.0)
	var by_soldier := yours.raids().soldier_health - b.health
	b.health = yours.raids().soldier_health
	brawl._bite(_outside(yours, MIDDLE), b, 1.0)
	assert_gt(by_soldier, (yours.raids().soldier_health - b.health) * 1.4)
	assert_eq(brawl._strength_near(MIDDLE, [a] as Array[Ant]), brawl.soldier_counts)


func test_with_its_jaws_full_it_runs():
	var a := _outside(yours, MIDDLE)
	a.carried = Ant.Carried.FOOD
	a.state = Ant.State.RETURNING
	_outside(theirs, MIDDLE + Vector2(1.0, 0.0))
	brawl.update(yours, theirs, 0.05)
	assert_gt(a.runs_for, 0.0)
	assert_eq(a.carried, Ant.Carried.FOOD, "and keeps what it has")


func test_a_brawl_ends_with_somebody_dead_who_lies_there():
	for i in range(3):
		_outside(yours, MIDDLE + Vector2(-0.6, i * 0.5))
	var b := _outside(theirs, MIDDLE)
	b.health = 4.0
	brawl.runs_below = 0.0
	brawl.brawls_from = 0.0
	_tick(4.0)
	assert_false(b in theirs.surface.ants)
	assert_eq(brawl.lost[1], 1)
	assert_eq(brawl.lost[0], 0)
	assert_eq(yours.surface.remains.size() + theirs.surface.waste.size(), 1)


func test_afterwards_they_go_on_with_their_work_and_get_well():
	var a := _outside(yours, MIDDLE)
	a.health = 10.0
	a.state = Ant.State.BRAWLING
	a.foe_id = 123
	_tick(0.5)
	assert_ne(a.state, Ant.State.BRAWLING)
	var before := a.health
	_tick(2.0)
	assert_gt(a.health, before)


func test_whoever_is_held_can_hardly_walk():
	var ant := _steered(MIDDLE)
	kin.tick(TickInput.new(Vector2.RIGHT))
	var free := ant.position.x
	_tick(1.0, TickInput.new(Vector2.RIGHT))
	free = ant.position.x - free
	var b := _outside(theirs, ant.position + Vector2(0.4, 0.0), Ant.Caste.SOLDIER)
	b.state = Ant.State.BRAWLING
	b.foe_id = ant.id
	_tick(0.1, TickInput.new())
	assert_true(ant.was_held)
	assert_eq(ant.held_share, brawl.held_speed)
	var from := ant.position.x
	_tick(1.0, TickInput.new(Vector2.RIGHT))
	assert_almost_eq(ant.position.x - from, free * brawl.held_speed, free * 0.05)
	assert_almost_eq(b.position.distance_to(ant.position), Brawl.BITES_FROM, 0.3, "and the other one comes along")


func test_tugs_get_it_loose_and_the_other_stands_there():
	var ant := _steered(MIDDLE)
	var b := _outside(theirs, ant.position + Vector2(0.5, 0.0))
	b.state = Ant.State.BRAWLING
	b.foe_id = ant.id
	_tick(0.1, TickInput.new())
	assert_true(ant.was_held)
	var tugs := TickInput.new()
	tugs.tugs = 1
	for i in range(int(brawl.tugs_to_free)):
		kin.tick(tugs)
	kin.tick(TickInput.new())
	assert_gt(b.dazed_left, 0.0)
	assert_false(ant.was_held)
	assert_eq(ant.held_share, 1.0)


func test_one_tug_too_few_does_not():
	var ant := _steered(MIDDLE)
	var b := _outside(theirs, ant.position + Vector2(0.5, 0.0))
	b.state = Ant.State.BRAWLING
	b.foe_id = ant.id
	_tick(0.1, TickInput.new())
	brawl.tug(ant, brawl.tugs_to_free - 1.0, theirs.surface.ants)
	assert_eq(b.dazed_left, 0.0)
	assert_almost_eq(b.loosened, 1.0 - 1.0 / brawl.tugs_to_free, 1e-4)


func test_the_button_bites_and_only_with_empty_jaws():
	var ant := _steered(MIDDLE)
	var b := _outside(theirs, ant.position + Vector2(0.8, 0.0))
	b.dazed_left = 100.0
	b.state = Ant.State.BRAWLING
	assert_eq(yours.deed(), Handling.Deed.BITE)
	var press := TickInput.new()
	press.act = true
	_tick(1.0, press)
	assert_lt(b.health, yours.raids().soldier_health - 1.0)
	assert_true(ant.is_biting)
	kin.tick(TickInput.new())
	assert_false(ant.is_biting)
	ant.carried = Ant.Carried.FOOD
	assert_ne(yours.deed(), Handling.Deed.BITE)


func test_the_player_goes_on_as_another_if_they_kill_its_ant():
	var ant := _steered(MIDDLE)
	ant.health = 0.5
	var b := _outside(theirs, ant.position + Vector2(0.5, 0.0))
	b.state = Ant.State.BRAWLING
	b.foe_id = ant.id
	_tick(1.0, TickInput.new())
	assert_ne(yours.possessed_id, ant.id)
	assert_not_null(yours.find_ant(yours.possessed_id))


func test_an_ant_that_runs_and_is_held_gets_loose_after_a_while():
	var a := _outside(yours, MIDDLE)
	var b := _outside(theirs, MIDDLE + Vector2(0.5, 0.0))
	b.is_biting = true
	b.foe_id = a.id
	a.was_held = true
	a.state = Ant.State.BRAWLING
	a.foe_id = b.id
	a.runs_for = 3.0
	for i in range(int(brawl.tugs_to_free * Brawl.TUGS_EVERY * 20.0) + 1):
		brawl._run(a, b, yours, theirs.surface.ants, 0.05)
	assert_gt(b.dazed_left, 0.0)


func test_nobody_gets_at_one_that_is_up_on_a_plant_or_in_the_air():
	var a := _outside(yours, MIDDLE)
	a.plant_id = 3
	assert_false(Brawl.can_be_bitten(a))
	a.plant_id = -1
	a.altitude = 1.0
	assert_false(Brawl.can_be_bitten(a))
	a.altitude = 0.0
	assert_true(Brawl.can_be_bitten(a))


func test_workers_turn_round_near_the_hill_of_the_others():
	kin.tick(TickInput.away())
	var there := theirs.surface.entrances[0].place
	var home := yours.surface.entrances[0].place
	var a := _outside(yours, there + (home - there).normalized() * 8.0)
	a.state = Ant.State.FORAGING
	a.wanted_bearing = (there - home).angle()
	brawl._keep_off(a, yours)
	assert_lt(Vector2.from_angle(a.wanted_bearing).dot(there - home), 0.0)


func test_who_is_first_changes_from_tick_to_tick():
	# Two that are just alike hurt each other just as much.
	var a := _outside(yours, MIDDLE)
	var b := _outside(theirs, MIDDLE + Vector2(0.6, 0.0))
	brawl.runs_below = 0.0
	brawl.brawls_from = 0.0
	_tick(4.0)
	assert_almost_eq(a.health, b.health, 6.0)
