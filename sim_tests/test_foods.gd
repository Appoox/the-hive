extends GutTest
# The three kinds of food (DESIGN.md §8.8): sweet drops that ants drink and pass on from mouth to
# mouth, seeds, and dead insects that several of them drag home, as meat for the larvae and the queen.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const FAR := Vector2(14.0, 9.0)

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 200}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["foods"].merge({"drop_count": 0, "insect_count": 0, "starting_meat": 0}, true)
	tuning["surface"].merge({"stone_count": 0, "twig_count": 0, "food_source_count": 1, "food_per_source": 0, "food_per_source_far": 0,
		"food_respawn_interval": 1e9}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface
	ant = world.find_ant(world.possessed_id)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.new())


func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		world.tick(TickInput.new())
	return INF


func _press() -> void:
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


# So many workers out on the surface, looking for food, at this place.
func _send_out(count: int, place: Vector2) -> Array[Ant]:
	var sent: Array[Ant] = []
	for other in nest.ants.duplicate():
		if sent.size() < count and other != ant and other.caste == Ant.Caste.WORKER:
			other.entrance_id = 0
			other.state = Ant.State.FORAGING
			world.go_out(other)
			other.position = place + Vector2.from_angle(sent.size() * 1.3) * 0.1
			other.search_left = 1e6
			sent.append(other)
	return sent


func _put_out(place: Vector2) -> void:
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place


func _insect(place: Vector2, pieces: int, share := 0.2) -> Insect:
	var insect := Insect.new(99, Insect.Kind.BEETLE, place, pieces, share)
	surface.insects.append(insect)
	return insect


func _drop(place: Vector2) -> SurfaceSim.FoodSource:
	var drop := SurfaceSim.FoodSource.new()
	drop.position = place
	drop.crumbs = 14
	surface.drops.append(drop)
	return drop


func _home() -> Vector2:
	return surface.entrances[0].place


# How many pieces have been laid down in the larder. The larvae have eaten some of them since.
func _stored() -> int:
	return world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.MEAT_STORED).size()


# No larva wants anything, and there is no queen who does, so that all the meat goes to the larder.
func _feed_all() -> void:
	world.colony.is_queen_dead = true
	for larva in world.colony.larvae:
		larva.fed_for = 1e6
		larva.grows_for = 1e6


func _give_meat(pieces: int) -> void:
	world.foods()._store_meat(world, world.foods().larder_of(nest), pieces)


# --- What there is -----------------------------------------------------------------------------

func test_a_colony_begins_with_drops_insects_and_some_meat():
	tuning["foods"].merge({"drop_count": 2, "insect_count": 3, "starting_meat": 5}, true)
	_build()
	assert_eq(surface.drops.size(), 2)
	assert_eq(surface.insects.size(), 3)
	for insect in surface.insects:
		assert_gte(insect.position.distance_to(_home()), 15.0)
		assert_between(insect.pieces, int(tuning["foods"]["insect_pieces"]), int(tuning["foods"]["insect_pieces_far"]))
	assert_eq(world.colony.pieces_stored(), 5)
	assert_eq(nest.larders.size(), 1)
	assert_lt(absf(nest.larders[0].place.y - nest.floor_below(nest.nursery).y), 1.0, "beside the brood")


func test_without_the_section_there_are_only_crumbs():
	tuning.erase("foods")
	_build()
	_tick(1.0)
	assert_eq(surface.drops.size() + surface.insects.size(), 0)
	assert_eq(world.colony.meat, 0.0)


func test_what_is_used_up_turns_up_somewhere_else():
	tuning["foods"].merge({"drop_count": 1, "drop_interval": 5.0, "insect_count": 1, "insect_interval": 5.0}, true)
	_build()
	var was := surface.drops[0].position
	surface.drops[0].crumbs = 0
	surface.insects[0].pieces = 0
	_tick(1.0)
	assert_eq(surface.insects.size(), 0)
	_tick(6.0)
	assert_eq(surface.insects.size(), 1)
	assert_gt(surface.drops[0].crumbs, 0)
	assert_ne(surface.drops[0].position, was)


# --- Something sweet ----------------------------------------------------------------------------

func test_an_ant_drinks_her_fill_and_gives_it_to_the_others_at_home():
	tuning["colony"]["starting_food"] = 0
	_build()
	var drop := _drop(_home() + FAR)
	var other := _send_out(1, drop.position)[0]
	_tick(0.2)
	assert_eq(drop.crumbs, 13)
	assert_eq(other.crop, 20.0)
	assert_gt(other.drinks_left, 0.0)
	for hungry in nest.ants:
		hungry.reserve = hungry.full_reserve * 0.6
	assert_lt(_until(func() -> bool: return other.scene_id == SceneSim.SceneId.NEST and not other.has_drunk, 60.0), INF, "she takes it home")
	assert_eq(other.discouraged_left, 0.0)
	assert_gt(surface.forage_scent.at(_home() + FAR * 0.5), 0.0, "and lays a trail")
	assert_lt(_until(func() -> bool: return other.crop < 10.0, 200.0), INF, "there she gives it away")
	assert_true(nest.ants.any(func(hungry: Ant) -> bool: return hungry != other and hungry.reserve > hungry.full_reserve * 0.8), "and the others have it")
	assert_eq(world.colony.food, 0.0, "none of it goes to the stores")


func test_one_that_is_full_is_not_drawn_by_a_drop():
	var drop := _drop(_home() + FAR)
	var thirsty := surface.smelliest_near(drop.position + Vector2(1.0, 0.0), ant)
	_tick(0.1)
	assert_eq(thirsty, Vector2.INF, "before the first tick nobody has said what they want")
	assert_eq(surface.smelliest_near(drop.position + Vector2(1.0, 0.0), ant), drop.position)
	ant.crop = 20.0
	assert_eq(surface.smelliest_near(drop.position + Vector2(1.0, 0.0), ant), Vector2.INF)


# --- Insects -----------------------------------------------------------------------------------

func test_one_ant_alone_bites_off_a_piece_and_calls_for_help():
	var insect := _insect(_home() + FAR, 24)
	var other := _send_out(1, insect.position)[0]
	_tick(1.0)
	assert_eq(other.state, Ant.State.PULLING)
	assert_eq(insect.holders, 1)
	assert_eq(insect.position, _home() + FAR, "it does not budge")
	assert_lt(_until(func() -> bool: return other.carried == Ant.Carried.MEAT, 30.0), INF)
	assert_eq(insect.pieces, 23)
	assert_eq(other.state, Ant.State.RETURNING)
	assert_lt(_until(func() -> bool: return world.colony.pieces_stored() == 1, 60.0), INF, "it ends up in the larder")
	assert_eq(other.carried, Ant.Carried.NOTHING)
	assert_gt(surface.forage_scent.at(_home() + FAR * 0.5), 0.0)


func test_several_drag_it_home_and_the_more_the_faster():
	var took: Array[float] = []
	for count: int in [3, 5]:
		_build()
		var insect := _insect(_home() + FAR, 24)
		_send_out(count, insect.position)
		_tick(3.0)
		assert_eq(insect.holders, count)
		assert_lt(insect.position.distance_to(_home()), FAR.length() - 0.5)
		took.append(_until(func() -> bool: return insect.position.distance_to(_home()) < 4.0, 60.0))
	assert_lt(took[1], took[0] * 0.8)


func test_a_large_one_smells_all_round_its_edge():
	var insect := _insect(_home() + FAR, 40, 1.0)
	surface.wind = 0.0
	var beside := insect.position + Vector2(0.0, -insect.width() / 2.0 - surface.food_smell_near * 0.8)
	assert_gt(beside.distance_to(insect.position), surface.food_smell_near)
	assert_eq(surface.smelliest_near(beside), insect.position, "though its middle is far off")
	assert_eq(surface.smelliest_near(beside + Vector2(0.0, -1.0)), Vector2.INF)


func test_they_stand_around_it_and_look_at_it():
	var insect := _insect(_home() + FAR, 24)
	var others := _send_out(4, insect.position)
	_tick(1.0)
	var places := {}
	for other in others:
		places[other.hold] = true
		assert_almost_eq(insect.distance_to(other.position), Insect.ANT_STANDS_OUT, 0.2)
		assert_almost_eq(angle_difference(other.bearing, (insect.position - other.position).angle()), 0.0, 0.01)
	assert_eq(places.size(), 4, "each in a place of its own")


func test_it_goes_round_a_stone():
	var insect := _insect(_home() + Vector2(14.0, 0.0), 20)
	var stone := Obstacle.new(Obstacle.Kind.STONE, _home() + Vector2(8.0, 0.4), _home() + Vector2(8.0, 0.4), 2.0)
	surface.obstacles.append(stone)
	surface._note_tiles(surface.obstacles.size() - 1)
	_send_out(5, insect.position)
	var closest := INF
	for i in range(20 * 60):
		world.tick(TickInput.new())
		closest = minf(closest, stone.distance_to(insect.position))
		if insect.position.distance_to(_home()) < 4.0:
			break
	assert_lt(insect.position.distance_to(_home()), 4.0)
	assert_gt(closest, insect.width() / 2.0 - 0.1)


func test_one_that_is_too_wide_is_cut_up_at_the_entrance():
	var insect := _insect(_home() + Vector2(6.0, 0.0), 12, 1.0)
	assert_gt(insect.width() / 2.0, surface.entrances[0].radius)
	_feed_all()
	_send_out(5, insect.position)
	assert_lt(_until(func() -> bool: return insect.is_home, 30.0), INF)
	world.drain_events()
	assert_lt(_until(func() -> bool: return insect.pieces == 0, 120.0), INF)
	_tick(40.0)
	assert_eq(_stored(), 12, "every piece of it")
	assert_eq(world.chronicle.crumbs_brought, 12)
	assert_eq(surface.insects.size(), 0)


func test_through_a_wide_entrance_it_goes_in_whole():
	var insect := _insect(_home() + Vector2(6.0, 0.0), 12, 0.0)
	assert_lt(insect.width() / 2.0, surface.entrances[0].radius)
	_feed_all()
	_send_out(5, insect.position)
	assert_lt(_until(func() -> bool: return surface.insects.is_empty(), 40.0), INF)
	assert_eq(nest.remains.size(), 1)
	assert_eq(nest.remains[0].crumbs, 12)
	assert_lt(_until(func() -> bool: return nest.remains.is_empty(), 120.0), INF, "there they take it apart")
	_tick(30.0)
	assert_eq(_stored(), 12)
	assert_eq(world.chronicle.crumbs_brought, 12, "and it is remembered with the food they brought home")


func test_what_is_dropped_in_tumbles_down_to_a_floor():
	var insect := _insect(_home() + Vector2(2.0, 0.0), 12, 0.0)
	_send_out(4, insect.position)
	_until(func() -> bool: return not nest.remains.is_empty(), 20.0)
	var body := nest.remains[0]
	assert_lt(body.position.y, 1.0)
	_until(func() -> bool: return body.falls == 0.0, 6.0)
	assert_gt(body.position.y, 3.0)
	assert_eq(body.parts[0], body.position, "and there they find it")
	var there := body.position
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(there)))
	for side: float in [-0.25, 0.0, 0.25]:
		assert_true(nest.terrain.is_solid(nest.terrain.cell_at(there + Vector2(side, 0.3))), "a floor, and no slope")
	nest.terrain.hollow_out(there + Vector2(0.0, 0.8), 1.2)
	_tick(1.0)
	assert_gt(body.position.y, there.y + 0.8, "when that is dug away it falls again")


func test_with_enough_meat_they_leave_insects_alone():
	_give_meat(int(tuning["foods"]["enough_meat"]))
	var insect := _insect(_home() + FAR, 24)
	var others := _send_out(3, insect.position)
	_tick(2.0)
	assert_eq(insect.holders, 0)
	assert_eq(others[0].state, Ant.State.FORAGING)


func test_alarm_calls_them_away():
	var insect := _insect(_home() + Vector2(5.0, 0.0), 24)
	var others := _send_out(3, insect.position)
	_tick(1.0)
	assert_eq(insect.holders, 3)
	others[0].state = Ant.State.FLEEING
	world._foods.update(world, 0.05, world._rng)
	assert_eq(others[0].insect_id, -1)
	assert_eq(insect.holders, 2)


# --- Who eats what ----------------------------------------------------------------------------

func test_larvae_grow_on_meat_and_only_live_on_seeds():
	var larva := world.colony.larvae[0]
	larva.growth = 100.0
	world.colony.feed_brood([larva] as Array[Colony.Larva], 50.0)
	larva.grows_for = 0.0
	world.colony._feed_larvae(5.0)
	assert_eq(larva.growth, 100.0)
	assert_eq(larva.hunger, 0.0)
	world.colony.feed_meat([larva] as Array[Colony.Larva], 50.0)
	world.colony._feed_larvae(5.0)
	assert_eq(larva.growth, 105.0)


func test_a_nurse_fetches_meat_for_them():
	_give_meat(8)
	for larva in world.colony.larvae:
		larva.growth = 100.0
		larva.fed_for = 0.0
		larva.grows_for = 0.0
	var seeds := world.colony.food
	assert_lt(_until(func() -> bool: return world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.grows_for > 0.0), 90.0), INF)
	assert_lt(world.colony.meat, 80.0)
	assert_eq(world.colony.food, seeds)


func test_whoever_brings_meat_gives_it_to_larvae_that_are_waiting():
	for larva in world.colony.larvae:
		larva.growth = 100.0
		larva.fed_for = 40.0
		larva.grows_for = 0.0
	var other := _send_out(1, _home())[0]
	other.carried = Ant.Carried.MEAT
	other.state = Ant.State.RETURNING
	assert_lt(_until(func() -> bool: return world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.grows_for > 0.0), 60.0), INF)
	assert_eq(_stored(), 0, "and not by way of the larder")


func test_the_queen_lays_for_meat_and_a_seed_only_keeps_her_alive():
	nest.queen.take_crumb(false)
	nest.queen.reserve = 10.0
	_tick(6.0)
	assert_eq(nest.queen.eggs, 0)
	assert_gt(nest.queen.reserve, 500.0)
	nest.queen.take_crumb(true)
	_tick(6.0)
	assert_eq(nest.queen.eggs + world.colony.larvae.size() - 3, int(tuning["foods"]["eggs_per_piece"]))


func test_she_does_not_lay_while_the_ants_go_hungry():
	_give_meat(20)
	for other in world.living_ants():
		other.reserve = other.full_reserve * 0.5
	world.colony.food = 0.0
	world.colony.next_larva = 0.0
	world.tick(TickInput.new())
	assert_eq(world.colony.next_larva, 0.0)
	for other in world.living_ants():
		other.reserve = other.full_reserve * 0.95
	world.colony.food = 500.0
	world.tick(TickInput.new())
	assert_gt(world.colony.next_larva, 0.0)


func test_only_in_need_do_ants_eat_meat():
	_give_meat(5)
	var other := nest.ants.filter(func(a: Ant) -> bool: return a != ant and a.caste == Ant.Caste.WORKER)[0] as Ant
	for hungry in nest.ants:
		hungry.reserve = hungry.full_reserve * 0.25
	_tick(1.0)
	assert_eq(world.colony.pieces_stored(), 5, "as long as there are seeds")
	world.colony.food = 0.0
	nest.share_out(0.0)
	assert_lt(_until(func() -> bool: return world.colony.pieces_stored() < 5, 60.0), INF)
	assert_gt(other.reserve, 0.0)


func test_what_has_died_is_meat():
	_feed_all()
	nest.remains.append(Remains.new(Remains.Of.WORM, 1, nest.floor_below(Vector2(33.0, 4.8)), 4, 1e6))
	assert_lt(_until(func() -> bool: return world.colony.pieces_stored() == 4, 240.0), INF)


# --- The player -------------------------------------------------------------------------------

func test_yours_bites_off_a_piece_when_alone_and_takes_hold_when_others_do():
	var insect := _insect(_home() + FAR, 24)
	_put_out(insect.position + Vector2(insect.length() / 2.0 + 0.3, 0.0))
	assert_eq(world.deed(), Handling.Deed.TAKE_MEAT)
	_press()
	assert_eq(ant.carried, Ant.Carried.MEAT)
	assert_eq(insect.pieces, 23)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_MEAT)
	_press()
	assert_eq(surface.loose_meat.size(), 1)
	surface.loose_meat.clear()
	_send_out(1, insect.position)
	_tick(0.2)
	assert_eq(world.deed(), Handling.Deed.TAKE_HOLD)
	_press()
	assert_eq(ant.insect_id, insect.id)
	assert_eq(world.deed(), Handling.Deed.LET_GO)
	_press()
	assert_eq(ant.insect_id, -1)


func test_yours_pulls_where_the_thumb_points():
	var insect := _insect(_home() + FAR, 10)
	_put_out(insect.position + Vector2(insect.length() / 2.0 + 0.3, 0.0))
	_press()  # Light enough for one like yours.
	assert_eq(ant.insect_id, insect.id)
	_tick(2.0)
	assert_eq(insect.position, _home() + FAR, "it only holds on")
	_tick(2.0, TickInput.new(Vector2.DOWN))
	assert_gt(insect.position.y, _home().y + FAR.y + 0.5)
	assert_almost_eq(insect.distance_to(ant.position), Insect.ANT_STANDS_OUT, 0.2, "and goes along")


func test_whatever_the_button_offers_to_yours_alone_does_move():
	_put_out(_home() + FAR)
	for pieces in range(4, 41):
		surface.insects.clear()
		var insect := _insect(_home() + FAR, pieces)
		ant.position = insect.position + Vector2(insect.length() / 2.0 + 0.3, 0.0)
		if world.deed() != Handling.Deed.TAKE_HOLD:
			assert_gt(pieces, 16, "one that lies near the nest is light enough")
			break
		_press()
		var before := insect.position
		_tick(1.0, TickInput.new(Vector2(0.3, 0.0)))  # A thumb that is not far out.
		assert_gt(insect.position.x, before.x + 0.3, "%d pieces" % pieces)
		ant.insect_id = -1
	assert_eq(surface.insects.size(), 1)


func test_a_soldier_of_yours_can_pull_too():
	var insect := _insect(_home() + FAR, 10)
	var soldier := nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER)[0] as Ant
	world.go_on_as(soldier)
	soldier.entrance_id = 0
	world.go_out(soldier)
	soldier.position = insect.position + Vector2(insect.length() / 2.0 + 0.3, 0.0)
	assert_eq(world.deed(), Handling.Deed.TAKE_HOLD)


func test_yours_drinks_at_a_tap():
	var drop := _drop(_home() + FAR)
	_put_out(drop.position)
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.DRINK)
	_press()
	assert_eq(ant.crop, 20.0)
	assert_eq(world.deed(), Handling.Deed.NONE, "that is all it can hold")


func test_after_a_drink_yours_lays_a_trail_only_on_its_way_home():
	_put_out(_home() + FAR)
	ant.has_drunk = true
	var away := (ant.position - _home()).normalized()
	_tick(1.0, TickInput.new(away))
	assert_eq(surface.forage_scent.at(ant.position - away), 0.0)
	_tick(1.0, TickInput.new(-away))
	assert_gt(surface.forage_scent.at(ant.position + away), 0.0)


func test_yours_brings_meat_to_the_larder_the_larvae_and_the_queen():
	var larder := world.foods().larder_of(nest)
	world.movement().place(ant, nest.terrain, larder.place)
	ant.carried = Ant.Carried.MEAT
	assert_eq(world.deed(), Handling.Deed.STORE_MEAT)
	_press()
	assert_eq(world.colony.pieces_stored(), 1)
	assert_eq(world.deed(), Handling.Deed.TAKE_MEAT)
	_press()
	assert_eq(ant.carried, Ant.Carried.MEAT)
	var larva := world.colony.larvae[0]
	larva.growth = 100.0
	larva.fed_for = 0.0
	larva.grows_for = 0.0
	world.movement().place(ant, nest.terrain, larva.place)
	assert_eq(world.deed(), Handling.Deed.FEED_LARVAE)
	_press()
	assert_gt(larva.grows_for, 0.0)


# --- Kept -------------------------------------------------------------------------------------

func test_all_of_it_is_kept():
	tuning["foods"].merge({"drop_count": 2, "insect_count": 2, "starting_meat": 5}, true)
	_build()
	_send_out(2, surface.insects[0].position)
	_tick(2.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.insects[0].position, surface.insects[0].position)
	assert_eq(again.surface.insects[0].pieces, surface.insects[0].pieces)
	assert_eq(again.colony.meat, world.colony.meat)
	assert_eq(again.nest.larders[0].food, nest.larders[0].food)
	for i in range(200):
		world.tick(TickInput.new())
		again.tick(TickInput.new())
	assert_eq(again.surface.insects[0].pieces, surface.insects[0].pieces)
	assert_eq(again.colony.meat, world.colony.meat)


func test_an_older_colony_gets_them_too():
	var with := tuning.duplicate(true)
	with["foods"].merge({"drop_count": 2, "insect_count": 1, "starting_meat": 7}, true)
	tuning.erase("foods")
	_build()
	world._foods = null
	world.take_up_again()
	assert_true(world.retune(with))
	assert_eq(surface.drops.size(), 2)
	assert_eq(surface.insects.size(), 1)
	assert_eq(world.colony.pieces_stored(), 7)
	assert_true(world.retune(with))
	assert_eq(world.colony.pieces_stored(), 7, "but only once")
