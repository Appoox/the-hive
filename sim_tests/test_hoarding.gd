extends GutTest
# Which store everybody brings food to (sim/hoarding.gd, DESIGN.md §8.1): the largest heap, one near the top rather than one far down, or the one that the player has
# chosen with three crumbs. And the other heaps are carried over.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# On the floor of the top chamber of the hand-made nest. Its granary is in the second, and the brood in the third.
const TOP := Vector2(34.0, 5.0)

var tuning: Dictionary
var world: World
var nest: NestSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 300, "starting_larvae": 0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["hoarding"].merge({"tips_from": 3, "likes_top": 15.0, "movers": 3}, true)
	tuning.erase("roof")
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	for ant in nest.ants:
		ant.reserve = ant.full_reserve


func _tick(seconds: float, input := TickInput.away()) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(input)


# The player's ant puts so many crumbs down there, one after the other.
func _lay(count: int, at: Vector2) -> void:
	var ant := world.find_ant(world.possessed_id)
	for i in range(count):
		world.movement().place(ant, nest.terrain, nest.floor_below(at))
		ant.carried = Ant.Carried.FOOD
		var press := TickInput.new()
		press.act = true
		world.tick(press)
		world.tick(TickInput.new())
		assert_eq(ant.carried, Ant.Carried.NOTHING)


func _crumbs(store: NestSim.Store) -> int:
	return world.colony.crumbs_in(store.food)


func test_with_one_store_everything_is_as_before():
	_tick(2.0)
	assert_null(nest.main_store)
	assert_eq(nest.stores.size(), 1)


func test_a_store_in_another_chamber_does_not_matter_however_close_it_is():
	var ant := world.find_ant(world.possessed_id)
	ant.carried = Ant.Carried.FOOD
	world.movement().place(ant, nest.terrain, nest.floor_below(Vector2(31.0, 5.0)))
	nest.stores[0].place = nest.floor_below(Vector2(28.6, 9.0)) - Vector2(0.0, 0.4)
	assert_gt(nest.stores[0].place.y, 8.5, "it is in the chamber below")
	assert_lt(nest.stores[0].place.distance_to(ant.position), Handling.STORES_APART)
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.FOUND_STORE)
	nest.stores[0].place = nest.floor_below(Vector2(34.5, 5.0)) - Vector2(0.0, 0.4)
	assert_ne(world.handling().deed_for(ant, world), Handling.Deed.FOUND_STORE, "but one in the same chamber does")


func test_two_crumbs_are_not_enough():
	_lay(2, TOP)
	assert_eq(nest.stores.size(), 2)
	assert_eq(world.hoarding().still_to_come(nest.stores[1], nest), 1)
	_tick(3.0)
	assert_eq(nest.main_store, nest.stores[0], "everything still goes to the large heap")


func test_nobody_carries_them_away_while_you_fetch_the_next():
	for ant in nest.ants:
		ant.full_reserve = 1e5  # Nobody eats of them.
		ant.reserve = 1e5
	_lay(2, TOP)
	_tick(Hoarding.LEFT_ALONE_FOR - 20.0)
	assert_eq(_crumbs(nest.stores[1]), 2)
	assert_eq(world.hoarding().still_to_come(nest.stores[1], nest), 1)
	_tick(90.0)
	assert_eq(_crumbs(nest.stores[1]), 0, "but not for ever")
	assert_eq(world.hoarding().still_to_come(nest.stores[1], nest), 3)


func test_at_the_rim_of_an_entrance_there_is_no_room_for_a_store():
	var ant := world.find_ant(world.possessed_id)
	var entrance := nest.entrances[0]
	for side: float in [-1.0, 1.0]:
		for i in range(12):
			world.movement().place(ant, nest.terrain, Vector2(entrance.x + side * i * 0.2, 0.05))
			ant.carried = Ant.Carried.FOOD
			assert_ne(world.handling().deed_for(ant, world), Handling.Deed.FOUND_STORE)
	# And whoever asks how far the ground goes there gets an answer.
	assert_lt(nest.floor_beside(Vector2(entrance.x - 6.0, 0.01)), NestSim.LONGEST_FLOOR + 0.1)


func test_from_the_third_on_the_others_bring_theirs():
	_lay(3, TOP)
	_tick(1.5)
	var yours := nest.stores[1]
	assert_eq(nest.main_store, yours)
	assert_eq(world.hoarding().still_to_come(yours, nest), 0)
	var old := _crumbs(nest.stores[0])
	var all := world.colony.crumbs_stored()
	_tick(90.0)
	assert_lt(_crumbs(nest.stores[0]), old - 4, "the old place empties")
	assert_gt(_crumbs(yours), 6, "and the new one fills")
	# What somebody has in its jaws just now is in neither.
	var on_the_way := nest.ants.filter(func(ant: Ant) -> bool: return ant.carried == Ant.Carried.FOOD).size()
	assert_between(world.colony.crumbs_stored() + on_the_way, all - 8, all, "nothing is lost but what they eat")


func test_whoever_comes_home_with_food_goes_to_the_one_that_was_chosen():
	_lay(3, TOP)
	_tick(1.5)
	var ant: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one.id != world.possessed_id)[0]
	# Right beside the old heap, and it does not put it down there.
	world.movement().place(ant, nest.terrain, nest.floor_below(nest.stores[0].place + Vector2(1.0, 0.0)))
	ant.carried = Ant.Carried.FOOD
	ant.state = Ant.State.RETURNING
	var before := _crumbs(nest.stores[1])
	for i in range(20 * 40):
		world.tick(TickInput.away())
		if ant.carried == Ant.Carried.NOTHING:
			break
	assert_lt(ant.position.distance_to(nest.stores[1].place), 2.5)
	assert_gt(_crumbs(nest.stores[1]), before)


func test_a_heap_near_the_top_counts_for_more():
	world.colony.food = 400.0
	nest.stores.append(NestSim.Store.new(TOP))
	nest.stores[0].food = 200.0
	nest.stores[1].food = 200.0
	_tick(1.2)
	assert_eq(nest.main_store, nest.stores[1])
	# But a much larger one wins all the same.
	nest.stores[0].food = 900.0
	world.colony.food = 1100.0
	_tick(1.2)
	assert_eq(nest.main_store, nest.stores[0])


func test_while_it_is_under_water_they_go_to_another():
	_lay(3, TOP)
	_tick(1.2)
	assert_eq(nest.main_store, nest.stores[1])
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	var cell := nest.terrain.cell_at(nest.floor_below(TOP) - Vector2(0.0, 0.05))
	for x in range(-24, 24):
		for y in range(4):
			if not nest.terrain.is_solid(cell + Vector2i(x, -y)):
				nest.terrain.water.put(nest.terrain, cell + Vector2i(x, -y))
	world.hoarding()._choose(world)
	assert_eq(nest.main_store, nest.stores[0])
	nest.terrain.water.cells.fill(0)
	nest.terrain.water.count = 0
	world.hoarding()._choose(world)
	assert_eq(nest.main_store, nest.stores[1], "what the player has chosen holds")


func test_if_the_only_store_is_under_water_they_begin_another_that_is_dry():
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	var cell := nest.terrain.cell_at(nest.floor_below(nest.granary) - Vector2(0.0, 0.05))
	for y in range(4):
		for x in range(-2, 3):
			nest.terrain.water.put(nest.terrain, cell + Vector2i(x, -y))
	world.hoarding()._choose(world)
	assert_eq(nest.stores.size(), 2)
	assert_eq(nest.main_store, nest.stores[1])
	assert_almost_eq(nest.floor_below(nest.stores[1].place).y, 5.4, 0.2, "in the top chamber")


# --- The brood, by the same rule --------------------------------------------------------------------

# So many larvae in their beds.
func _brood(count: int) -> void:
	for i in range(count):
		var larva := Colony.Larva.new(900 + i)
		larva.growth = 60.0
		larva.fed_for = 1e6
		larva.grows_for = 0.0
		world.colony.larvae.append(larva)
		world.brood().put_to_bed(larva, world.colony, nest)


# The player's ant brings one from its bed and lays it down there. Returns what the button said that this is.
func _bring(at: Vector2) -> Handling.Deed:
	var ant := world.find_ant(world.possessed_id)
	var larva: Colony.Larva = world.colony.larvae.filter(func(one: Colony.Larva) -> bool: return one.bed >= 0 and one.place.distance_to(at) > 3.0)[0]
	world.brood().take(ant, larva)
	world.movement().place(ant, nest.terrain, nest.floor_below(at))
	world.tick(TickInput.new())
	var deed := world.deed()
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())
	assert_null(ant.larva)
	return deed


func test_three_larvae_make_any_chamber_with_room_the_nursery():
	_brood(7)
	var ant := world.find_ant(world.possessed_id)
	assert_eq(_bring(TOP), Handling.Deed.PUT_DOWN_LARVA)
	assert_eq(_bring(TOP + Vector2(0.6, 0.0)), Handling.Deed.PUT_DOWN_LARVA)
	assert_eq(world.brood().laid_here(ant, world), 2)
	# Nobody carries them back meanwhile.
	_tick(20.0, TickInput.new())
	assert_eq(world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.place.y < 6.0 and not larva.is_carried).size(), 2)
	assert_eq(_bring(TOP + Vector2(1.2, 0.0)), Handling.Deed.FOUND_NURSERY)
	assert_almost_eq(nest.nursery.y, 5.4, 1.0)
	_tick(200.0)
	for larva in world.colony.larvae:
		assert_lt(larva.place.y, 6.0, "they have brought all the others")
	assert_almost_eq(nest.nursery.y, 5.4, 1.0, "and nobody moves them down again")


func test_if_the_third_does_not_come_the_others_are_carried_back():
	_brood(4)
	_bring(TOP)
	_bring(TOP + Vector2(0.6, 0.0))
	_tick(Brood.LEFT_ALONE_FOR + 80.0)
	for larva in world.colony.larvae:
		assert_gt(larva.place.y, 12.0)


func test_when_dirt_blocks_the_way_to_it_they_clear_that_and_begin_no_other():
	tuning["nestwork"]["haul_chance"] = 0.0
	_build()
	nest.put_dirt(Vector2(30.1, 8.0), 180)
	_tick(0.5)
	assert_eq(nest.stores.size(), 1)
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one.id != world.possessed_id)[0]
	world.movement().place(other, nest.terrain, TOP)
	assert_true(nest.is_cut_off(other))
	_tick(60.0)
	assert_eq(nest.stores.size(), 1)
	assert_false(nest.is_cut_off(other), "they have got through")


func test_a_crumb_that_only_changes_its_place_leaves_no_trail():
	_lay(3, TOP)
	nest.forage_scent = PheromoneField.from_dict(Vector2i(nest.terrain.width_tiles(), nest.terrain.height_tiles()), nest.terrain.open_tiles, tuning["pheromone"], PheromoneField.Kind.FORAGE_IN_NEST)
	_tick(30.0)
	assert_gt(_crumbs(nest.stores[1]), 3)
	assert_almost_eq(nest.forage_scent.total(), 0.0, 0.01)


# --- The same with meat -----------------------------------------------------------------------------

# The player's ant puts so many pieces of meat down there, one after the other. Returns what the button offered for each, and how many lay there already.
func _lay_meat(count: int, at: Vector2) -> Array[Array]:
	var ant := world.find_ant(world.possessed_id)
	var offered: Array[Array] = []
	for i in range(count):
		world.movement().place(ant, nest.terrain, nest.floor_below(at))
		ant.carried = Ant.Carried.MEAT
		var press := TickInput.new()
		press.act = true
		offered.append([world.handling().deed_for(ant, world), world.handling().laid_here(world.handling().deed_for(ant, world), ant, world)])
		world.tick(press)
		world.tick(TickInput.new())
		assert_eq(ant.carried, Ant.Carried.NOTHING)
	return offered


# As much meat beside the brood, for a start.
func _meat_by_brood(pieces: int) -> NestSim.Store:
	var larder := world.foods().larder_of(nest)
	world.colony.meat += pieces * world.colony.food_per_crumb() - larder.food
	larder.food = pieces * world.colony.food_per_crumb()
	return larder


func test_three_pieces_of_meat_choose_another_place_for_that():
	var old := _meat_by_brood(12)
	var said := _lay_meat(2, TOP)
	assert_eq(said, [[Handling.Deed.FOUND_LARDER, 0], [Handling.Deed.STORE_MEAT, 1]] as Array[Array])
	var yours := nest.larders[1]
	_tick(3.0)
	assert_eq(world.foods().larder_of(nest), old, "two are not enough")
	assert_eq(_crumbs(yours), 2, "and nobody takes them away meanwhile")
	assert_eq(_lay_meat(1, TOP), [[Handling.Deed.STORE_MEAT, 2]] as Array[Array])
	assert_eq(world.foods().larder_of(nest), yours)
	assert_eq(nest.nursery.distance_to(yours.place) > Handling.STORES_APART, true, "far from the brood")
	var all := world.colony.pieces_stored()
	_tick(120.0)
	assert_lt(_crumbs(old) if old in nest.larders else 0, 4, "the others carry over what lies there")
	assert_gt(_crumbs(yours), 8)
	var on_the_way := nest.ants.filter(func(ant: Ant) -> bool: return ant.carried == Ant.Carried.MEAT).size()
	assert_between(world.colony.pieces_stored() + on_the_way, all - 3, all, "nothing is lost but what somebody has eaten")


func test_whoever_brings_meat_home_takes_it_there_and_nurses_fetch_it_there():
	_meat_by_brood(0)
	_lay_meat(3, TOP)
	var yours := nest.larders.back() as NestSim.Store
	var ant: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one.id != world.possessed_id)[0]
	world.movement().place(ant, nest.terrain, nest.floor_below(nest.nursery))
	ant.carried = Ant.Carried.MEAT
	ant.state = Ant.State.BRINGING_MEAT
	_tick(25.0)
	assert_eq(_crumbs(yours), 4)
	assert_eq(world.foods().larder_with_meat(nest), yours)


func test_while_it_is_under_water_meat_lies_beside_the_brood():
	_meat_by_brood(2)
	_lay_meat(3, TOP)
	_tick(1.5)
	var yours := nest.chosen_larder
	assert_eq(nest.main_larder, yours)
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	nest.terrain.water.cells.fill(Water.FULL)
	nest.terrain.water.count = nest.terrain.water.cells.size()
	world.hoarding()._choose_larder(world)
	assert_null(nest.main_larder)
	assert_almost_eq(world.foods().larder_of(nest).place.y, nest.floor_below(nest.nursery).y, 1.0)
	nest.terrain.water = null
	world.hoarding()._choose_larder(world)
	assert_eq(world.foods().larder_of(nest), yours, "and there again when it is dry")


func test_what_is_left_in_a_larder_that_is_given_up_is_not_lost():
	var by_brood := _meat_by_brood(0)
	by_brood.food = world.colony.food_per_crumb() * 0.6
	world.colony.meat = by_brood.food
	_lay_meat(3, TOP)
	_tick(3.0)
	assert_false(by_brood in nest.larders, "there is no whole piece in it any more")
	var lying := 0.0
	for larder in nest.larders:
		lying += larder.food
	assert_almost_eq(lying, world.colony.meat, 0.01)


func test_with_three_pieces_beside_the_brood_it_goes_along_with_that_again():
	var by_brood := _meat_by_brood(4)
	_lay_meat(3, TOP)
	assert_not_null(nest.chosen_larder)
	_lay_meat(3, by_brood.place)
	assert_null(nest.chosen_larder)
	assert_eq(world.foods().larder_of(nest), world.foods().larder_by_brood(nest))


func test_the_chosen_larder_is_kept():
	_lay_meat(3, TOP)
	_tick(1.5)
	var kept := WorldState.give_back(WorldState.keep(world))
	assert_not_null(kept.nest.chosen_larder)
	assert_true(kept.nest.chosen_larder in kept.nest.larders)
	assert_eq(kept.nest.main_larder, kept.nest.chosen_larder)


func test_it_is_kept_and_without_the_section_each_goes_to_the_nearest():
	_lay(3, TOP)
	_tick(2.0)
	var kept := WorldState.give_back(WorldState.keep(world))
	assert_eq(kept.nest.main_store, kept.nest.stores[1])
	assert_eq(kept.nest.chosen_store, kept.nest.stores[1])
	assert_false(Hoarding.is_tuning_valid({"movers": 1.0}))
	assert_push_error("missing")
	tuning.erase("hoarding")
	_build()
	_lay(3, TOP)
	_tick(2.0)
	assert_null(nest.main_store)
