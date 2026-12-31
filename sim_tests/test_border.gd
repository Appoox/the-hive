extends GutTest
# Whose ground it is outside, and a border that moves (DESIGN.md §9.2).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var border: Border
var here: Vector2
var there: Vector2


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	border = kin.rivals.border
	kin.tick(TickInput.away())
	here = yours.surface.entrances[0].place
	there = theirs.surface.entrances[0].place


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(TickInput.away())


func _outside(world: World, place: Vector2, caste := Ant.Caste.WORKER) -> Ant:
	var ant := world._add_colony_ant(caste, world.nest.granary)
	ant.age = ant.life * 0.2
	world.go_out(ant)
	ant.position = place
	return ant


func test_at_first_ground_belongs_to_whoever_lives_nearer():
	assert_almost_eq(border.at(here), 1.0, 0.1)
	assert_almost_eq(border.at(there), -1.0, 0.1)
	assert_almost_eq(border.at(here.lerp(there, 0.5)), 0.0, 0.12)
	assert_gt(border.at(here.lerp(there, 0.3)), 0.3)


func test_whoever_gives_way_loses_ground():
	var middle := here.lerp(there, 0.5)
	var before := border.at(middle)
	border.win(middle, true)
	assert_gt(border.at(middle), before + 0.3, "one of theirs has run")
	assert_almost_eq(border.at(middle + Vector2(0.0, 25.0)), Border._by_distance(middle + Vector2(0.0, 25.0), Border._holes_of(yours), Border._holes_of(theirs)), 0.1, "but not far away from there")
	border.win(middle, false)
	border.win(middle, false)
	assert_lt(border.at(middle), before - 0.2)


func test_a_fight_outside_moves_the_border():
	var middle := here.lerp(there, 0.5)
	var one := _outside(theirs, middle)
	one.state = Ant.State.FORAGING
	var before := border.at(middle)
	for i in range(3):
		var soldier := _outside(yours, middle + Vector2(0.8, i * 0.4 - 0.4), Ant.Caste.SOLDIER)
		kin.rivals.brawl._attack(soldier, one)
	_tick(4.0)
	assert_gt(border.at(middle), before + 0.1, "she has run, or has fallen")


func test_it_goes_back_slowly():
	var middle := here.lerp(there, 0.5)
	border.win(middle, true)
	border.win(middle, true)
	var then := border.at(middle)
	border.footprints = 0.0
	_tick(60.0)
	assert_between(border.at(middle), then * 0.75, then * 0.95)


func test_ground_that_many_of_yours_walk_on_becomes_yours():
	border.goes_back_in = 1e6
	var place := here.lerp(there, 0.62)
	var before := border.at(place)
	border.footprints = 0.05
	for i in range(3):
		var ant := _outside(yours, place)
		ant.state = Ant.State.ERRAND
	_tick(4.0)
	assert_gt(border.at(place), before + 0.2)


func test_a_worker_turns_round_where_it_smells_of_the_others():
	var ant := _outside(yours, here.lerp(there, 0.66))
	ant.state = Ant.State.FORAGING
	ant.is_scouting = true
	var toward := (there - here).angle()
	ant.wanted_bearing = toward
	var way := border.turns_to(ant, true, false, here)
	assert_lt(way, INF)
	assert_gt(absf(angle_difference(way, toward)), PI * 0.6, "back to where it is less theirs")
	ant.wanted_bearing = toward + PI
	assert_eq(border.turns_to(ant, true, false, here), INF, "nothing keeps it from going home")
	assert_eq(border.turns_to(ant, false, false, there), INF, "nor one of theirs from being there")


func test_on_a_trail_it_dares_to_go_further():
	var ant := _outside(yours, here.lerp(there, 0.66))
	ant.wanted_bearing = (there - here).angle()
	assert_lt(border.turns_to(ant, true, false, here), INF)
	assert_eq(border.turns_to(ant, true, true, here), INF)
	ant.position = here.lerp(there, 0.9)
	assert_lt(border.turns_to(ant, true, true, here), INF)


func test_on_its_own_ground_an_ant_is_bolder():
	var place := here.lerp(there, 0.5)
	kin.rivals.brawl.brawls_from = 1.0
	var ant := _outside(yours, place)
	_outside(theirs, place + Vector2(1.0, 0.0))
	border.win(place, true)
	assert_true(kin.rivals.brawl.dares(ant, yours, theirs))
	border.win(place, false)
	border.win(place, false)
	assert_false(kin.rivals.brawl.dares(ant, yours, theirs))


func test_when_they_are_gone_all_of_it_is_yours():
	for scene in theirs.scenes:
		scene.ants.clear()
	_tick(0.1)
	border.goes_back_in = 0.5
	_tick(2.0)
	assert_almost_eq(border.at(there), 1.0, 0.05)


func test_it_is_kept():
	border.win(here.lerp(there, 0.5), true)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.rivals.border.ground, border.ground)
	assert_same(again.rivals.brawl.border, again.rivals.border)
