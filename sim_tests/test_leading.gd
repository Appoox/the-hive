extends GutTest
# Ants that walk behind the player's (DESIGN.md §9.2), at home, outside, and in the nest of the rivals.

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
	ant.reserve = 1e6
	ant.entrance_id = 0


func _tick(seconds: float, way := Vector2.ZERO, holds := false) -> void:
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new(way)
		input.act = holds
		kin.tick(input)


# Nobody of yours is about but the player's ant and these, side by side on the floor of the store.
func _beside_you(castes: Array) -> Array[Ant]:
	for one: Ant in yours.nest.ants.duplicate():
		if one != ant:
			yours.nest.ants.erase(one)
	yours.surface.ants = yours.surface.ants.filter(func(one: Ant) -> bool: return one == ant)
	yours.colony.food = 0.0
	yours.nest.share_out(0.0)
	var there := yours.nest.floor_below(yours.nest.granary) + Vector2(0.0, -0.2)
	yours.movement().place(ant, yours.nest.terrain, there)
	var some: Array[Ant] = []
	for i in range(castes.size()):
		var one := yours._add_colony_ant(castes[i], there + Vector2(0.8 + i * 0.7, 0.0))
		one.rest_left = 1e6
		one.reserve = 1e6
		one.age = one.life * 0.3
		some.append(one)
	return some


func _nobody_at_theirs() -> void:
	for one: Ant in theirs.nest.ants.duplicate():
		theirs.nest.ants.erase(one)
	theirs.surface.ants.clear()
	theirs.nest.queen.stroll_speed = 0.0
	theirs.surface.entrances[0].roof.clear()
	theirs.surface.entrances[0].lid = 0.0


# All of them walk behind the player's.
func _take(some: Array[Ant]) -> void:
	for one in some:
		yours.leading().take_along(one, ant)


func test_the_button_takes_an_idle_ant_along():
	var some := _beside_you([Ant.Caste.WORKER])
	assert_eq(yours.deed(), Handling.Deed.TAKE_ALONG)
	_tick(0.1, Vector2.ZERO, true)
	assert_eq(some[0].state, Ant.State.FOLLOWING)
	assert_true(yours.leading().has(some[0]))
	assert_eq(yours.leading().leader_id, ant.id)


# In v0.11.5 one could not close a tunnel as long as somebody with nothing to do stood beside the player's ant.
func test_in_a_tunnel_the_button_closes_that_and_a_tap_takes_them_along():
	var nest := yours.nest
	var other := _beside_you([Ant.Caste.WORKER])[0]
	# In the shaft between the store and the nursery.
	yours.movement().place(ant, nest.terrain, Vector2(30.0, 10.6))
	yours.movement().place(other, nest.terrain, ant.position + Vector2(0.1, 0.5))
	if yours.closing().plug_behind(ant, yours) == null:
		ant.facing_sign = -ant.facing_sign
	assert_eq(yours.leading().who_could_come(ant, yours), other)
	assert_eq(yours.deed(), Handling.Deed.CLOSE_TUNNEL)
	_tick(0.1, Vector2.ZERO, true)
	assert_eq(other.state, Ant.State.IDLE, "not yet: it may be meant to close it")
	_tick(0.05)
	assert_eq(other.state, Ant.State.FOLLOWING)
	assert_true(nest.plugs.is_empty())
	yours.leading().disband(yours)
	other.state = Ant.State.IDLE
	_tick(1.2, Vector2.ZERO, true)
	assert_eq(nest.plugs.size(), 1)
	assert_false(yours.leading().has(other))


func test_while_the_button_is_held_everyone_that_it_comes_past_comes_along():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.SOLDIER, Ant.Caste.WORKER])
	_tick(0.8, Vector2.RIGHT, true)
	assert_eq(yours.leading().row.size(), 3)
	for one in some:
		assert_true(yours.leading().has(one))


func test_whoever_has_something_to_do_does_not_come():
	var some := _beside_you([Ant.Caste.WORKER])
	some[0].state = Ant.State.NURSING
	assert_ne(yours.deed(), Handling.Deed.TAKE_ALONG)
	some[0].state = Ant.State.IDLE
	some[0].reserve = 10.0
	assert_ne(yours.deed(), Handling.Deed.TAKE_ALONG, "nor who is hungry")


func test_they_walk_behind_it_in_a_row():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.WORKER, Ant.Caste.WORKER])
	_take(some)
	_tick(1.0, Vector2.LEFT)
	_tick(1.5)
	var before := ant
	for one in yours.leading().row:
		assert_between(one.position.distance_to(before.position), 0.6, 1.8, "each behind the one that goes before it")
		before = one
	assert_gt(before.position.distance_to(ant.position), 2.0)


func test_they_come_out_behind_it_and_go_on_behind_it():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.SOLDIER])
	_take(some)
	yours.go_out(ant)
	ant.position = yours.surface.entrances[0].place + Vector2(0.0, 6.0)
	_tick(12.0)
	for one in some:
		assert_eq(one.scene_id, SceneSim.SceneId.SURFACE)
		assert_lt(one.position.distance_to(ant.position), 3.0)
	_tick(4.0, Vector2.DOWN)
	_tick(2.0)
	for one in some:
		assert_lt(one.position.distance_to(ant.position), 3.0)
	assert_gt(some[0].position.distance_to(some[1].position), 0.5, "one behind the other")


func test_they_come_home_with_it():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.WORKER])
	_take(some)
	yours.go_out(ant)
	ant.position = yours.surface.entrances[0].place + Vector2(0.0, 6.0)
	_tick(12.0)
	yours.come_in(ant)
	_tick(6.0, Vector2.DOWN)
	for one in some:
		assert_eq(one.scene_id, SceneSim.SceneId.NEST)
		assert_true(yours.leading().has(one), "and still walk behind it")


func test_holding_the_button_where_there_is_nothing_else_to_do_sends_them_home():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.WORKER])
	_take(some)
	yours.go_out(ant)
	ant.position = yours.surface.entrances[0].place + Vector2(0.0, 9.0)
	_tick(12.0)
	yours.surface.litter = null
	assert_eq(yours.deed(), Handling.Deed.SEND_HOME)
	_tick(0.2, Vector2.ZERO, true)
	assert_eq(yours.leading().row.size(), 2, "not at a tap")
	_tick(2.0, Vector2.ZERO, true)
	assert_eq(yours.leading().row.size(), 0)
	assert_eq(some[0].state, Ant.State.RETURNING)
	_tick(8.0)
	assert_eq(some[0].scene_id, SceneSim.SceneId.NEST)


func _before_their_hole() -> void:
	yours.go_out(ant)
	var hole := theirs.surface.entrances[0]
	ant.position = hole.place + Vector2(-hole.radius - 1.5, 0.0)
	ant.bearing = 0.0
	for one in yours.leading().row.duplicate():
		if one.scene_id == SceneSim.SceneId.NEST:
			yours.go_out(one)
			one.position = ant.position + Vector2(-1.5, 0.3)


func test_they_go_into_their_nest_behind_it():
	_nobody_at_theirs()
	theirs.colony.larvae.clear()
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.SOLDIER])
	_take(some)
	_before_their_hole()
	_tick(1.2, Vector2.RIGHT)
	assert_true(ant.is_abroad)
	_tick(2.5, Vector2.DOWN)
	for one in some:
		assert_true(one.is_abroad)
		assert_true(one in theirs.nest.visitors)
	assert_lt(some[0].position.distance_to(ant.position), 6.0)


func test_a_worker_takes_a_larva_and_brings_it_home():
	_nobody_at_theirs()
	var some := _beside_you([Ant.Caste.WORKER])
	_take(some)
	_before_their_hole()
	_tick(1.2, Vector2.RIGHT)
	_tick(1.0)
	assert_true(some[0].is_abroad)
	var larva: Colony.Larva = theirs.colony.larvae.filter(func(one: Colony.Larva) -> bool: return one.scene_id == 0)[0]
	for place in [ant, some[0]]:
		theirs.movement().place(place, theirs.nest.terrain, theirs.nest.floor_below(larva.place) + Vector2(-1.5, -0.2))
	var before := yours.colony.larvae.size()
	_tick(3.0)
	assert_eq(some[0].carried, Ant.Carried.LARVA)
	for i in range(60):
		if not some[0].is_abroad:
			break
		_tick(0.5)
	assert_false(some[0].is_abroad, "out by itself")
	assert_eq(yours.colony.larvae.size(), before + 1)
	assert_eq(some[0].state, Ant.State.CARRYING_BROOD)
	assert_false(yours.leading().has(some[0]), "and it goes home with it")
	assert_true(ant.is_abroad, "while yours is still in there")


func test_a_soldier_bites_their_queen():
	_nobody_at_theirs()
	theirs.colony.larvae.clear()
	kin.rivals.brawl.queen_lasts = 12.0
	var some := _beside_you([Ant.Caste.SOLDIER])
	_take(some)
	_before_their_hole()
	_tick(1.2, Vector2.RIGHT)
	_tick(1.0)
	for one in [ant, some[0]]:
		theirs.movement().place(one, theirs.nest.terrain, theirs.nest.floor_below(theirs.nest.queen.place) + Vector2(-2.5, -0.2))
	_tick(6.0)
	assert_true(theirs.colony.is_queen_dead)


func test_if_yours_dies_in_there_you_go_on_as_one_of_them():
	_nobody_at_theirs()
	theirs.colony.larvae.clear()
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.WORKER])
	_take(some)
	_before_their_hole()
	_tick(1.2, Vector2.RIGHT)
	_tick(2.0, Vector2.DOWN)
	ant.health = 0.0
	_tick(0.1)
	assert_true(yours.possessed_id in [some[0].id, some[1].id])
	assert_eq(theirs.possessed_id, yours.possessed_id)
	assert_true(kin.is_abroad())
	assert_eq(yours.leading().row.size(), 1)
	var now := theirs.find_ant(yours.possessed_id)
	var from := now.position
	_tick(0.6, Vector2.UP)
	assert_gt(now.position.distance_to(from), 0.5, "and your thumb steers it")


func test_if_you_go_on_as_another_one_of_them_that_one_goes_in_front():
	var some := _beside_you([Ant.Caste.SOLDIER, Ant.Caste.WORKER])
	_take(some)
	_tick(1.0)
	yours.go_on_as(some[0])
	assert_eq(yours.leading().leader_id, some[0].id)
	assert_true(yours.leading().has(ant), "and the one that you were walks behind it")
	assert_true(yours.leading().has(some[1]))
	assert_false(yours.leading().has(some[0]))


func test_when_all_are_home_again_they_go_back_to_their_own_business():
	_nobody_at_theirs()
	theirs.colony.larvae.clear()
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.SOLDIER])
	_take(some)
	_before_their_hole()
	_tick(1.2, Vector2.RIGHT)
	_tick(2.0)
	theirs.movement().place(ant, theirs.nest.terrain, theirs.nest.rim_toward(theirs.nest.entrances[0], -1.0) + Vector2(0.0, 0.5))
	_tick(1.5, Vector2.UP)
	assert_false(ant.is_abroad)
	_tick(4.0)
	for one in some:
		assert_false(one.is_abroad, "they come out behind it")
	yours.come_in(ant)
	_tick(0.1)
	assert_eq(yours.leading().row.size(), 0)
	assert_eq(some[0].state, Ant.State.RETURNING)


func test_a_row_is_kept():
	var some := _beside_you([Ant.Caste.WORKER, Ant.Caste.WORKER])
	_take(some)
	_tick(1.0, Vector2.LEFT)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.worlds[0].leading().row.size(), 2)
	for i in range(40):
		for one: Kin in [kin, again]:
			one.tick(TickInput.new(Vector2.LEFT))
	assert_eq(again.worlds[0].leading().row[0].position, yours.leading().row[0].position)
