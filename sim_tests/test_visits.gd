extends GutTest
# In the nest of the other colony (DESIGN.md §9.2).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["nestwork"]["dig_chance"] = 0.0
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	kin.tick(TickInput.new())
	ant = yours.find_ant(yours.possessed_id)
	ant.entrance_id = 0
	yours.go_out(ant)
	ant.reserve = 1e6


func _tick(seconds: float, way := Vector2.ZERO, holds := false) -> void:
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new(way)
		input.act = holds
		kin.tick(input)


# At the edge of their hole, and in.
func _go_in() -> void:
	var entrance := theirs.surface.entrances[0]
	entrance.roof.clear()
	entrance.lid = 0.0
	ant.position = entrance.place + Vector2(-entrance.radius - 0.3, 0.0)
	ant.bearing = 0.0
	_tick(0.8, Vector2.RIGHT)


# Nobody of theirs is about but these.
func _only(some: Array[Ant] = []) -> void:
	for one: Ant in theirs.nest.ants.duplicate():
		if not one in some:
			theirs.nest.ants.erase(one)


func _one_of_theirs(place: Vector2, caste := Ant.Caste.WORKER) -> Ant:
	var one := theirs._add_colony_ant(caste, place)
	one.rest_left = 1e6
	one.reserve = 1e6
	return one


func _put(place: Vector2) -> void:
	theirs.movement().place(ant, theirs.nest.terrain, place)


func test_one_walks_into_their_hole_and_is_there():
	_only()
	_go_in()
	assert_true(ant.is_abroad)
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST)
	assert_true(ant in theirs.nest.visitors)
	assert_false(ant in theirs.nest.ants, "but it does not live there")
	assert_false(ant in yours.surface.ants)
	assert_true(kin.is_abroad())
	assert_same(kin.world(), theirs, "their World steers it now")
	assert_same(kin.home(), yours)
	assert_true(ant in yours.living_ants(), "and its colony counts it still")
	assert_false(ant in theirs.living_ants())


func test_it_crawls_there_as_at_home_and_comes_out_again():
	_only()
	_go_in()
	var before := ant.position
	_tick(1.0, Vector2.DOWN)
	assert_gt(ant.position.y, before.y + 1.0)
	for i in range(80):
		if not ant.is_abroad:
			break
		_tick(0.05, Vector2.UP)
	assert_false(ant.is_abroad)
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_true(ant in yours.surface.ants)
	assert_true(theirs.nest.visitors.is_empty())
	assert_lt(ant.position.distance_to(theirs.surface.entrances[0].place), 2.0, "beside their hole")
	assert_same(kin.world(), yours)
	assert_eq(yours.possessed_id, ant.id)


func test_a_larva_that_it_brings_out_is_yours():
	_only()
	_go_in()
	var larva: Colony.Larva = theirs.colony.larvae.filter(func(one: Colony.Larva) -> bool: return one.scene_id == 0 and not one.is_carried)[0]
	var theirs_before := theirs.colony.larvae.size()
	var yours_before := yours.colony.larvae.size()
	_put(larva.place)
	assert_eq(theirs.deed(), Handling.Deed.TAKE_LARVA)
	_tick(0.1, Vector2.ZERO, true)
	_tick(0.1)
	assert_eq(ant.carried, Ant.Carried.LARVA)
	assert_eq(theirs.colony.larvae.size(), theirs_before, "as long as it is in there it is theirs")
	theirs.movement().place(ant, theirs.nest.terrain, theirs.nest.rim_toward(theirs.nest.entrances[0], -1.0) + Vector2(0.0, 0.6))
	_tick(3.0, Vector2.UP)
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_eq(theirs.colony.larvae.size(), theirs_before - 1)
	assert_eq(yours.colony.larvae.size(), yours_before + 1)
	assert_true(ant.larva in yours.colony.larvae)
	assert_eq(ant.larva.carrier_id, ant.id)


func test_they_notice_it_only_from_close_by():
	_go_in()
	var floor_y := theirs.nest.floor_below(theirs.nest.granary).y
	_only()
	var far := _one_of_theirs(Vector2(theirs.nest.granary.x + 3.5, floor_y - 0.2))
	_put(Vector2(theirs.nest.granary.x, floor_y - 0.2))
	_tick(0.5)
	assert_ne(far.state, Ant.State.BRAWLING)
	theirs.movement().place(far, theirs.nest.terrain, Vector2(theirs.nest.granary.x + 1.2, floor_y - 0.2))
	_tick(0.5)
	assert_eq(far.state, Ant.State.BRAWLING)


func test_not_through_the_ground():
	_go_in()
	_only()
	var there := theirs.nest.floor_below(theirs.nest.granary)
	_put(there + Vector2(0.0, -0.2))
	var other := _one_of_theirs(there + Vector2(1.0, -0.2))
	assert_true(Brawl.is_in_sight(ant, other, theirs.nest.terrain))
	theirs.nest.terrain.fill_in(there + Vector2(0.5, -0.4), 0.45)
	assert_false(Brawl.is_in_sight(ant, other, theirs.nest.terrain))


func test_whoever_notices_it_runs_after_it_and_takes_hold():
	_go_in()
	_only()
	var there := theirs.nest.floor_below(theirs.nest.granary)
	_put(there + Vector2(0.0, -0.2))
	var other := _one_of_theirs(there + Vector2(1.5, -0.2))
	_tick(1.5)
	assert_true(other.is_biting)
	assert_true(ant.was_held)
	assert_lt(ant.health, theirs.raids().soldier_health)
	var from := ant.position
	_tick(0.5, Vector2.LEFT)
	assert_true(ant.was_held, "it comes along")
	assert_lt(ant.position.distance_to(other.position), 1.3)
	assert_lt(ant.position.distance_to(from), 1.6)


func test_whoever_fights_does_not_hang_in_the_air_when_the_floor_is_dug_away():
	_go_in()
	_only()
	var place := theirs.nest.floor_below(theirs.nest.granary) - Vector2(0.0, 0.1)
	var one := _one_of_theirs(place)
	theirs.movement().place(ant, theirs.nest.terrain, place + Vector2(0.9, 0.0))
	_tick(1.0)
	assert_eq(one.state, Ant.State.BRAWLING)
	one.dazed_left = 5.0
	ant.dazed_left = 5.0
	theirs.nest.terrain.hollow_out(theirs.nest.floor_below(theirs.nest.granary) + Vector2(0.4, 0.5), 1.4)
	_tick(0.1)
	for who: Ant in [one, ant]:
		assert_lt(float(Surface.nearest(theirs.nest.terrain, who.position)["distance"]), 0.02, "%d at %s" % [who.id, who.position])


func test_strokes_get_it_loose_there_too():
	_go_in()
	_only()
	var there := theirs.nest.floor_below(theirs.nest.granary)
	_put(there + Vector2(0.0, -0.2))
	var other := _one_of_theirs(there + Vector2(0.9, -0.2))
	_tick(1.0)
	assert_true(ant.was_held)
	for i in range(8):
		var input := TickInput.new()
		input.tugs = 1
		kin.tick(input)
	assert_gt(other.dazed_left, 0.0)
	assert_false(ant.was_held)


func test_the_button_bites_whoever_lives_there():
	_go_in()
	_only()
	var there := theirs.nest.floor_below(theirs.nest.granary)
	_put(there + Vector2(0.0, -0.2))
	var other := _one_of_theirs(there + Vector2(0.9, -0.2))
	other.dazed_left = 100.0
	other.state = Ant.State.BRAWLING
	assert_eq(theirs.deed(), Handling.Deed.BITE)
	_tick(1.0, Vector2.ZERO, true)
	assert_lt(other.health, theirs.raids().soldier_health - 1.0)


func test_a_queen_that_is_bitten_for_long_dies():
	_go_in()
	_only()
	theirs.nest.queen.stroll_speed = 0.0
	_put(theirs.nest.queen.place + Vector2(0.9, -0.2))
	assert_eq(theirs.deed(), Handling.Deed.BITE)
	kin.rivals.brawl.queen_lasts = 5.0
	_tick(3.0, Vector2.ZERO, true)
	assert_true(theirs.colony.is_queen_dead)


func test_one_that_dies_in_there_lies_there_and_the_player_goes_on_at_home():
	_go_in()
	_only()
	ant.health = 0.0
	_tick(0.1)
	assert_true(theirs.nest.visitors.is_empty())
	assert_eq(theirs.nest.remains.size(), 1)
	assert_false(kin.is_abroad())
	assert_ne(yours.possessed_id, ant.id)
	assert_not_null(yours.find_ant(yours.possessed_id))
	assert_eq(kin.rivals.brawl.lost[0], 1)


func test_it_gets_hungry_there_as_anywhere():
	_go_in()
	_only()
	ant.reserve = 0.05
	_tick(1.0)
	assert_false(ant in theirs.nest.visitors)
	assert_false(ant in yours.living_ants())


func test_food_can_be_taken_from_their_store():
	_go_in()
	_only()
	var store := theirs.nest.stores[0]
	theirs.colony.food = 200.0
	theirs.nest.share_out(200.0)
	var before := theirs.colony.food
	_put(theirs.nest.floor_below(store.place) + Vector2(0.0, -0.2))
	assert_eq(theirs.deed(), Handling.Deed.TAKE_FOOD)
	_tick(0.1, Vector2.ZERO, true)
	_tick(0.1)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_lt(theirs.colony.food, before)
	assert_eq(theirs.deed(), Handling.Deed.PUT_DOWN_FOOD, "and nobody helps them with their store")


func test_a_visit_is_kept():
	_go_in()
	_only()
	_tick(0.5, Vector2.DOWN)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_true(again.is_abroad())
	var there := again.rivals.world.find_ant(ant.id)
	assert_eq(there.position, ant.position)
	assert_true(there in again.worlds[0].living_ants())
	for i in range(10):
		again.tick(TickInput.new(Vector2.DOWN))
	assert_gt(there.position.y, ant.position.y)


func test_the_alarm_button_does_not_rouse_the_others():
	_go_in()
	_only()
	var input := TickInput.new()
	input.alarm = true
	kin.tick(input)
	assert_eq(ant.alarm_left, 0.0)


func test_what_goes_for_those_who_live_there_goes_for_a_visitor_too():
	_go_in()
	_only()
	assert_true(theirs.nest.is_anybody_in_shaft(theirs.nest.entrances[0]), "the shaft does not fall in on it")
	ant.chill = 1.0
	_tick(0.1)
	assert_eq(ant.chill, 0.0, "it gets warm in there")
	ant.busy_left = 0.5
	_tick(1.0)
	assert_eq(ant.busy_left, 0.0, "and is done with what it was doing")


func test_a_queen_gets_over_her_wounds():
	theirs.nest.queen.health = 0.4
	for i in range(20 * 30):
		kin.tick(TickInput.away())
	assert_almost_eq(theirs.nest.queen.health, 0.4 + 30.0 / kin.rivals.brawl.heals_in, 0.02)
