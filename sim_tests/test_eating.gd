extends GutTest
# How ants eat (DESIGN.md §8.6): at the heap, from mouth to mouth and outside; how the queen is
# fed, lays for it and can starve (§8.3); and the player's ant, which gets faint.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var colony: Colony


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60, "soldiers_help_below": 0.0}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning.erase("waste")  # And no seed sprouts.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 500.0
	tuning["colony"]["starting_larvae"] = 0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	colony = world.colony


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.away())


func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		world.tick(TickInput.away())
	return INF


# Everybody but these is gone.
func _only(count: int) -> Array[Ant]:
	while nest.ants.size() > count:
		nest.ants.pop_back()
	return nest.ants


func _make_hungry(ant: Ant, hunger: float) -> void:
	ant.reserve = ant.full_reserve * (1.0 - hunger)


# --- At the heap -------------------------------------------------------------------------------

func test_a_hungry_ant_walks_to_the_heap_and_eats_a_crumb():
	var ant := _only(1)[0]
	world.movement().place(ant, nest.terrain, Vector2(33.0, 5.3))
	_make_hungry(ant, 0.5)
	assert_lt(_until(func() -> bool: return ant.state == Ant.State.EATING, 1.0), INF)
	var took := _until(func() -> bool: return ant.meal_left > 0.0, 30.0)
	assert_between(took, 1.0, 15.0, "it has to go there")
	assert_eq(colony.food, 490.0, "a whole crumb")
	assert_almost_eq(ant.hunger(), 0.0, 0.01)
	var need := ant.full_reserve * 0.5 * colony.upkeep()
	assert_almost_eq(ant.crop, 10.0 - need, 0.2, "and the rest is in its crop")
	assert_lt(ant.position.distance_to(nest.floor_below(nest.granary)), nest.heap_edge(nest.stores[0]) + 1.0)
	var at := ant.position
	_tick(1.0)
	assert_eq(ant.position, at, "it stands there while it eats")


# A worm that got on very slowly kept a whole colony in alarm for over two minutes, and five of them starved beside a full store.
func test_while_there_is_alarm_only_those_eat_who_would_starve():
	var three := _only(3)
	var soldier := world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER)
	assert_eq(soldier.size(), 0)
	three[2].caste = Ant.Caste.SOLDIER
	var hunger: Array[float] = [0.5, 0.8, 0.8]
	for i in range(3):
		_make_hungry(three[i], hunger[i])
		three[i].is_steered = false
	world.possessed_id = -1
	for i in range(400):
		for ant in three:
			ant.roused_left = 4.0
		three[2].state = Ant.State.ATTACKING if three[2].state != Ant.State.EATING and three[2].meal_left <= 0.0 else three[2].state
		world.tick(TickInput.away())
	assert_gt(three[0].hunger(), 0.5, "she can wait")
	assert_lt(three[1].hunger(), 0.7)
	assert_lt(three[2].hunger(), 0.7, "a soldier too")


func test_nobody_eats_from_afar():
	var ants := _only(4)
	for ant in ants:
		world.movement().place(ant, nest.terrain, Vector2(33.0, 5.3))
		_make_hungry(ant, 0.3)
		ant.rest_left = 1e6
	_tick(5.0)
	assert_eq(colony.food, 500.0)
	for ant in ants:
		assert_gt(ant.hunger(), 0.3)


func test_with_an_empty_heap_they_starve_after_their_own_time():
	colony.food = 0.0
	nest.share_out(0.0)
	var ants := _only(2)
	_make_hungry(ants[0], 0.98)
	ants[1].reserve = 1e5
	ants[1].full_reserve = 1e5
	assert_lt(_until(func() -> bool: return nest.ants.size() + world.surface.ants.size() == 1, 30.0), INF)


func test_a_colony_keeps_itself_fed_for_a_long_time():
	colony.lose_queen()  # So that nobody is born.
	_tick(900.0)
	assert_eq(world.living_ants().size(), 8)
	for ant in world.living_ants():
		assert_lt(ant.hunger(), 0.75, "ant %d" % ant.id)
	var eaten := 500.0 - colony.food
	var crops := 0.0
	for ant in world.living_ants():
		crops += ant.crop - ant.hunger() * ant.full_reserve * colony.upkeep()
	assert_almost_eq(eaten, 8 * 900.0 * colony.upkeep() + crops, 0.1, "nothing is lost and nothing comes from nowhere")


# --- From mouth to mouth ---------------------------------------------------------------------------

func test_a_full_ant_feeds_a_hungry_one_that_it_meets():
	var ants := _only(2)
	for i in range(2):
		world.movement().place(ants[i], nest.terrain, Vector2(33.0 + i * 0.9, 5.3))
		ants[i].rest_left = 100.0
	_make_hungry(ants[0], 0.4)
	ants[1].crop = 8.0
	_tick(0.2)
	assert_almost_eq(ants[0].hunger(), 0.0, 0.01)
	assert_almost_eq(ants[1].crop, 8.0 - ants[0].full_reserve * 0.4 * colony.upkeep(), 0.1)
	assert_eq(ants[0].shares_with, ants[1].id)
	assert_true(ants[1].is_giving)
	assert_false(ants[0].is_giving)
	assert_eq(ants[0].along().x, 1.0, "head to head")
	assert_eq(ants[1].along().x, -1.0)
	assert_gt(ants[0].share_left, 1.0)


func test_not_through_the_floor_and_not_with_something_in_the_jaws():
	var ants := _only(2)
	world.movement().place(ants[0], nest.terrain, Vector2(33.0, 5.3))
	world.movement().place(ants[1], nest.terrain, Vector2(33.0, 3.9))  # On the ceiling above it.
	for ant in ants:
		ant.rest_left = 100.0
	_make_hungry(ants[0], 0.4)
	ants[1].crop = 8.0
	_tick(0.5)
	assert_eq(ants[1].crop, 8.0)
	world.movement().place(ants[1], nest.terrain, Vector2(33.9, 5.3))
	ants[1].carried = Ant.Carried.SPOIL
	ants[1].is_steered = true
	_tick(0.05, TickInput.new())
	assert_eq(ants[1].crop, 8.0)


func test_when_there_is_nothing_left_those_who_have_more_share_it():
	colony.food = 0.0
	nest.share_out(0.0)
	var ants := _only(2)
	for i in range(2):
		world.movement().place(ants[i], nest.terrain, Vector2(33.0 + i * 0.9, 5.3))
		ants[i].rest_left = 100.0
	_make_hungry(ants[0], 0.8)
	var before := ants[0].reserve + ants[1].reserve
	_tick(0.2)
	assert_almost_eq(ants[0].reserve, ants[1].reserve, 1.0, "both can go on for equally long")
	assert_almost_eq(ants[0].reserve + ants[1].reserve, before, 1.0)


# --- Larvae ---------------------------------------------------------------------------------------

func test_a_nurse_feeds_larvae_from_her_crop_as_long_as_there_is_enough_in_it():
	var ant := _only(1)[0]
	world.movement().place(ant, nest.terrain, nest.nursery)
	for i in range(3):
		var larva := colony.add_larva()
		larva.growth = 100.0
		larva.fed_for = 0.0
		world.brood().put_to_bed(larva, colony, nest)
	ant.crop = 9.0
	assert_lt(_until(func() -> bool: return colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.fed_for > 0.0), 30.0), INF)
	assert_eq(colony.food, 500.0, "she has fetched nothing")
	assert_true(ant.is_giving and ant.share_left > 0.0)
	var given := 0.0
	for larva in colony.larvae:
		given += larva.fed_for / 45.0 * colony.meal_of(larva)
	assert_almost_eq(ant.crop, 9.0 - given - ant.hunger() * ant.full_reserve * colony.upkeep(), 0.7, "and the rest is still there")


func test_nothing_gets_lost_when_there_are_larvae():
	_tick(600.0)
	# What was there, and what was brought in, is in the stores, in ants or in larvae, or has been used up.
	var laid := 0
	var fed := 0
	for event in world.drain_events():
		laid += 1 if event.type == SimEvent.Type.LARVA_LAID else 0
		fed += 1 if event.type == SimEvent.Type.QUEEN_FED else 0
	var used := 0.0
	for ant in world.living_ants():
		used += (600.0 if ant.age > 600.0 else 0.0) * colony.upkeep() + ant.crop - ant.hunger() * ant.full_reserve * colony.upkeep()
	assert_almost_eq(500.0 - colony.food, used + fed * 10.0 + _eaten_by_larvae(), 6.0)
	assert_gt(laid, 1)


func _eaten_by_larvae() -> float:
	var eaten := 0.0
	for larva in colony.larvae:
		if colony.stage_of(larva) == Colony.Stage.LARVA:
			eaten += (larva.growth - 75.0 + larva.fed_for) * colony.meal_of(larva) / 45.0
		elif colony.stage_of(larva) == Colony.Stage.PUPA:
			eaten += 5.0
	for ant in world.living_ants():
		if ant.age < 600.0:
			eaten += 5.0 + ant.age * colony.upkeep()
	return eaten


# --- Outside ------------------------------------------------------------------------------------------

func test_a_forager_eats_where_it_finds_food_and_then_carries_a_crumb_home():
	var ant := _only(1)[0]
	ant.state = Ant.State.FORAGING
	ant.entrance_id = 0
	world.go_out(ant)
	var source := world.surface.sources[0]
	source.crumbs = 20
	ant.position = source.position
	_make_hungry(ant, 0.4)
	_tick(0.1)
	assert_eq(source.crumbs, 19)
	assert_almost_eq(ant.hunger(), 0.0, 0.01)
	assert_eq(ant.carried, Ant.Carried.NOTHING, "one thing at a time")
	_tick(2.5)
	assert_eq(source.crumbs, 18)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_gt(ant.crop, 1.0, "with something for others in its crop as well")


# --- The player's ant ------------------------------------------------------------------------------------

func test_yours_eats_by_itself_at_the_heap_and_others_feed_it():
	var ant := world.find_ant(world.possessed_id)
	_only(1)
	world.tick(TickInput.new())
	world.movement().place(ant, nest.terrain, nest.granary)
	_make_hungry(ant, 0.5)
	_tick(0.1, TickInput.new())
	assert_almost_eq(ant.hunger(), 0.0, 0.01)
	assert_eq(colony.food, 490.0)
	assert_eq(ant.busy_left, 0.0, "it does not have to stop for that")
	var other := world._add_colony_ant(Ant.Caste.SOLDIER, Vector2(33.9, 5.3))
	other.rest_left = 100.0
	other.crop = 9.0
	world.movement().place(ant, nest.terrain, Vector2(33.0, 5.3))
	ant.crop = 0.0
	_make_hungry(ant, 0.5)
	_tick(0.2, TickInput.new())
	assert_lt(ant.hunger(), 0.1)


func test_far_out_it_gets_faint_after_five_minutes_and_dies_in_the_end():
	var ant := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	assert_almost_eq(ant.full_reserve, 500.0, 0.1, "it can go for longer than most")
	assert_almost_eq(ant.hunger(), 0.0, 0.01)
	ant.entrance_id = 0
	world.go_out(ant)
	for source in world.surface.sources:
		source.position = Vector2(4.0, 4.0)
	ant.position = Vector2(100.0, 60.0)
	_tick(290.0, TickInput.new())
	assert_eq(ant.vigour, 1.0)
	_tick(110.0, TickInput.new())
	assert_almost_eq(world.eating().faintness(ant), 0.5, 0.01)
	assert_almost_eq(ant.vigour, 0.75, 0.01)
	var from := ant.position
	ant.bearing = PI
	_tick(1.0, TickInput.new(Vector2.LEFT))
	# It has to get going first.
	assert_between(from.distance_to(ant.position), world.movement().crawl_speed * 0.65, world.movement().crawl_speed * 0.75)
	_tick(110.0, TickInput.new())
	assert_ne(world.possessed_id, ant.id, "and that was that")


# --- The queen -------------------------------------------------------------------------------------------

func test_a_nurse_brings_the_queen_a_crumb_and_she_lays_two_eggs_for_it():
	colony.next_larva = 2.0
	colony.intake = 1.0
	var laid := 0
	var fed := 0
	for i in range(20 * 60):
		colony.intake = 0.0  # One crumb, and no more.
		world.tick(TickInput.away())
		for event in world.drain_events():
			laid += 1 if event.type == SimEvent.Type.LARVA_LAID else 0
			fed += 1 if event.type == SimEvent.Type.QUEEN_FED else 0
	assert_eq(fed, 1)
	assert_eq(laid, 2)
	assert_almost_eq(nest.queen.hunger(), 0.0, 0.1)


func test_without_food_coming_in_she_is_only_fed_so_that_she_lives():
	var fed := 0
	for i in range(20 * 700):
		world.tick(TickInput.away())
		for event in world.drain_events():
			fed += 1 if event.type == SimEvent.Type.QUEEN_FED else 0
	assert_between(fed, 2, 3)
	assert_false(colony.is_queen_dead)


func test_when_food_is_short_she_is_fed_first():
	colony.food = 10.0
	nest.share_out(10.0)
	nest.queen.reserve = 300.0
	for ant: Ant in nest.ants:
		_make_hungry(ant, 0.6)
		ant.discouraged_left = 1e6
	var larva := colony.add_larva()
	larva.growth = 100.0
	larva.fed_for = 0.0
	assert_lt(_until(func() -> bool: return nest.queen.hunger() < 0.1, 40.0), INF, "the last crumb is hers")
	assert_eq(larva.fed_for, 0.0)
	colony.food = 0.0
	nest.queen.reserve = 300.0
	nest.queen.eggs = 0
	var ant := nest.ants[1]
	ant.state = Ant.State.RETURNING
	ant.carried = Ant.Carried.FOOD
	assert_lt(_until(func() -> bool: return nest.queen.hunger() < 0.1, 40.0), INF, "and so is one that is brought home")
	assert_eq(colony.food, 0.0)


func test_when_there_is_no_food_they_look_for_some_instead_of_trying_to_nurse():
	colony.food = 0.0
	nest.share_out(0.0)
	for i in range(2):
		var larva := colony.add_larva()
		larva.growth = 100.0
		larva.fed_for = 0.0
		world.brood().put_to_bed(larva, colony, nest)
	for ant in nest.ants:
		_make_hungry(ant, 0.6)
	assert_lt(_until(func() -> bool: return world.surface.ants.size() >= 4, 60.0), INF)


func test_they_find_the_store_that_has_food_in_it():
	# The player has begun a store close to where they are, but it is empty.
	nest.stores.append(NestSim.Store.new(Vector2(33.0, 5.0)))
	nest.build_ways(world.movement())
	var ant := _only(1)[0]
	world.movement().place(ant, nest.terrain, Vector2(32.0, 5.3))
	_make_hungry(ant, 0.5)
	assert_lt(_until(func() -> bool: return ant.meal_left > 0.0, 30.0), INF)
	assert_lt(ant.position.distance_to(nest.granary), 3.0)
	assert_eq(nest.stores[1].food, 0.0)


func test_she_starves_if_nobody_feeds_her():
	for ant: Ant in world.living_ants():
		ant.caste = Ant.Caste.SOLDIER
	nest.queen.reserve = 20.0
	_tick(19.0)
	assert_false(colony.is_queen_dead)
	assert_gt(nest.queen.hunger(), 0.9)
	_tick(2.0)
	assert_true(colony.is_queen_dead)
	assert_eq(world.chronicle.queen_died_at, 20)


func test_your_crumb_is_good_for_two_eggs_as_well():
	var ant := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	world.movement().place(ant, nest.terrain, nest.queen.mouth())
	ant.carried = Ant.Carried.FOOD
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.FEED_QUEEN)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	var laid := 0
	for i in range(20 * 15):
		world.tick(TickInput.new())
		laid += world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_LAID).size()
	assert_eq(laid, 2)


# --- Keeping it --------------------------------------------------------------------------------------------

func test_all_of_it_is_kept():
	nest.ants[1].crop = 4.0
	nest.queen.eggs = 1
	nest.queen.reserve = 123.0
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.ants[1].crop, 4.0)
	assert_eq(again.nest.queen.eggs, 1)
	assert_eq(again.nest.queen.reserve, 123.0)
	assert_true(again.eating().is_on)


func test_without_a_section_they_live_off_the_store_as_before():
	tuning.erase("eating")
	_build()
	nest.ants[1].busy_left = 0.5  # As a nurse stands there for a moment (Nursing).
	_tick(30.0)
	assert_almost_eq(colony.food, 500.0 - 8 * 30.0 * colony.upkeep(), 0.2)
	for ant in world.living_ants():
		assert_almost_eq(ant.hunger(), 0.0, 0.001)
		assert_eq(ant.busy_left, 0.0)
