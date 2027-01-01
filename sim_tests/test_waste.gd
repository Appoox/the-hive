extends GutTest
# What a colony has no use for any more: husks, bad food, sprouts and the dead, and the heap that it is carried to
# (sim/waste.gd, DESIGN.md §8.9).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim
var waste: Waste


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["waste"].merge({"tidiers": 2, "heap_from": 7.0, "sprouts_in": 0.0, "sprout_keeps": 60.0, "rots_in": 1000.0, "meat_is_short": 5}, true)
	tuning.erase("roof")  # Nobody is out for anything else.
	tuning["nestwork"]["dig_chance"] = 0.0  # Not even with earth.
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface
	waste = world.waste()


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


func _press() -> TickInput:
	var input := TickInput.new()
	input.act = true
	return input


func _husk() -> Waste.Piece:
	return waste.add(Waste.Of.HUSK, nest, nest.floor_below(nest.granary + Vector2(2.5, 0.0)), Crumb.Kind.NUT)


func test_a_husk_is_left_of_a_seed_that_is_eaten_at_the_store():
	var ant := nest.ants[2]
	world._movement.place(ant, nest.terrain, nest.floor_below(nest.granary))
	world.eating()._begin_meal(ant, world.colony, Crumb.Kind.SUNFLOWER_SEED)
	_tick(world.eating().meal_time + 0.2)
	assert_eq(nest.waste.size(), 1)
	assert_eq(nest.waste[0].of, Waste.Of.HUSK)
	assert_eq(nest.waste[0].kind, Crumb.Kind.SUNFLOWER_SEED)
	# Of a berry nothing is left.
	world.eating()._begin_meal(ant, world.colony, Crumb.Kind.BERRY)
	_tick(world.eating().meal_time + 0.2)
	assert_eq(nest.waste.filter(func(piece: Waste.Piece) -> bool: return piece.kind == Crumb.Kind.BERRY).size(), 0)


func test_workers_carry_it_out_to_a_heap_near_the_entrance():
	var pieces: Array[Waste.Piece] = []
	for i in range(4):
		pieces.append(_husk())
	_tick(120.0)
	for piece in pieces:
		assert_true(piece in surface.waste)
		assert_lt(piece.place.distance_to(waste.heap), 1.2)
	assert_almost_eq(waste.heap.distance_to(surface.entrances[0].place), 7.0, 0.01)
	nest.waste.clear()
	waste.tidiers = 0.0
	_tick(30.0)
	assert_eq(surface.ants.size(), 0, "and they come home again")


func test_nobody_waits_for_a_piece_that_there_is_no_way_to():
	# It lies in a hollow of its own, and all others lie where one gets at them.
	var apart := Vector2(6.0, 24.0)
	nest.terrain.hollow_out(apart, 0.8)
	var lost := waste.add(Waste.Of.HUSK, nest, nest.floor_below(apart), Crumb.Kind.NUT)
	var others: Array[Waste.Piece] = [_husk(), _husk(), _husk()]
	waste.tidiers = 1.0
	_tick(100.0)
	assert_true(lost in nest.waste)
	for piece in others:
		assert_false(piece in nest.waste, "those are out")


func test_where_the_player_drops_a_husk_there_is_the_heap():
	var ant := world.find_ant(world.possessed_id)
	var piece := _husk()
	world._movement.place(ant, nest.terrain, piece.place - Vector2(0.3, 0.0))
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.TAKE_WASTE)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(ant.carried, Ant.Carried.WASTE)
	assert_eq(ant.piece, piece)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = surface.entrances[0].place + Vector2(-13.0, 6.0)
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_WASTE)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_lt(waste.heap.distance_to(ant.position), 1.0)
	var there := waste.heap
	for i in range(3):
		_husk()
	_tick(150.0)
	assert_gte(surface.waste.size(), 4)
	for other in surface.waste:
		assert_lt(other.place.distance_to(there), 1.2)


func test_bad_food_lies_there_until_it_is_carried_out():
	tuning["foods"]["fresh_lasts"] = 20.0
	_build()
	nest.stores[0].tidy(world.colony.crumbs_in(nest.stores[0].food))
	nest.stores[0].kinds[0] = Crumb.Kind.BERRY
	var crumbs := world.colony.crumbs_stored()
	_tick(24.0)
	assert_eq(nest.waste.filter(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.BAD_FOOD).size() + surface.waste.size() + nest.ants.filter(func(ant: Ant) -> bool: return ant.piece != null and ant.carried == Ant.Carried.WASTE).size(), 1)
	assert_lt(world.colony.crumbs_stored(), crumbs)
	_tick(60.0)
	assert_eq(surface.waste[0].of, Waste.Of.BAD_FOOD)


func test_seeds_sprout_in_spring_and_larvae_get_them_first():
	tuning["waste"]["sprouts_in"] = 60.0
	tuning["foods"]["starting_meat"] = 0
	_build()
	world.colony.meat = 0.0
	for larder in nest.larders:
		larder.food = 0.0
	for larva in world.colony.larvae:
		larva.growth = 0.4 * world.colony._larva_maturation_time
	_tick(20.0)
	assert_true(nest.has_sprout)
	assert_true(nest.waste.any(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.SPROUT))
	_tick(40.0)
	assert_true(world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.grows_for > 0.0), "they grow on it as on meat")
	# What nobody has fetched goes to the heap.
	waste.sprouts_in = 0.0
	nest.waste = nest.waste.slice(0, 3)
	_tick(200.0)
	assert_false(nest.waste.any(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.SPROUT))
	assert_true(surface.waste.any(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.SPROUT))


func test_nothing_sprouts_at_other_times_of_the_year():
	tuning["waste"]["sprouts_in"] = 10.0
	_build()
	world.daytime.days = 1
	world.daytime.hour = 0.3
	_tick(30.0)
	assert_false(nest.waste.any(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.SPROUT))


func test_the_dead_are_carried_out_unless_meat_is_short():
	world.colony.meat = 20.0 * world.colony.food_per_crumb()
	world._die(nest.ants[3])
	assert_eq(nest.remains.size(), 0)
	assert_eq(nest.waste.size(), 1)
	assert_eq(nest.waste[0].of, Waste.Of.DEAD_ANT)
	_tick(90.0)
	assert_eq(surface.waste.filter(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.DEAD_ANT).size(), 1)
	world.colony.meat = 2.0 * world.colony.food_per_crumb()
	world._die(nest.ants[3])
	assert_eq(nest.remains.size(), 1, "now it is food")


func test_nobody_goes_out_with_it_in_winter_or_during_alarm():
	_husk()
	world.daytime.days = 3
	world.daytime.hour = 0.3
	world.seasons().snow = 1.0
	_tick(20.0)
	assert_eq(nest.waste.size(), 1)
	assert_eq(surface.waste.size(), 0)


func test_it_rots_outside():
	waste.add(Waste.Of.HUSK, surface, surface.entrances[0].place + Vector2(5.0, 5.0))
	surface.waste[0].age = 995.0
	_tick(10.0)
	assert_eq(surface.waste.size(), 0)


func test_whoever_dies_with_a_piece_drops_it():
	var ant := nest.ants[3]
	waste.take(ant, _husk(), nest)
	world._die(ant, true)
	assert_eq(nest.waste.size(), 1)
	assert_eq(nest.waste[0].carrier_id, -1)


func test_it_is_kept_and_without_the_section_there_is_none():
	for i in range(3):
		_husk()
	_tick(12.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.waste.size(), nest.waste.size())
	for i in range(200):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.nest.waste.size(), nest.waste.size())
	assert_eq(again.surface.waste.size(), surface.waste.size())
	assert_eq(again.waste().heap, waste.heap)
	tuning.erase("waste")
	_build()
	world._die(nest.ants[3])
	assert_eq(nest.waste.size(), 0)
	assert_eq(nest.remains.size(), 1)
