extends GutTest
# What the crumbs are of (sim/crumb.gd, DESIGN.md §8.8): each place outside has one kind of food, it keeps
# its kind until somebody eats it, and what is fresh fills more but goes bad in the store.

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
	tuning["colony"].merge({"starting_ants": 6, "starting_soldiers": 1, "starting_food": 100}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["foods"].merge({"drop_count": 0, "insect_count": 0, "starting_meat": 0, "fresh_lasts": 30.0, "fresh_fills": 1.5}, true)
	tuning["surface"].merge({"stone_count": 0, "twig_count": 0, "food_respawn_interval": 1e9}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface
	ant = world.find_ant(world.possessed_id)


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.new())


func _press() -> void:
	var on := TickInput.new()
	on.act = true
	world.tick(on)
	world.tick(TickInput.new())


# A place with just this food, and the player's ant beside it.
func _go_to(kind: Crumb.Kind) -> SurfaceSim.FoodSource:
	for i in range(1, surface.sources.size()):
		surface.sources[i].crumbs = 0
	var source := surface.sources[0]
	source.position = surface.entrances[0].place + FAR
	source.kind = kind
	source.crumbs = 5
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = source.position
	return source


func _go_home() -> void:
	world.come_in(ant)
	ant.is_steered = true
	world.movement().place(ant, nest.terrain, nest.floor_below(nest.granary) + Vector2(0.0, -0.1))


# Nobody at home wants anything, so that what lies in the store stays there.
func _feed_all() -> void:
	for one in world.living_ants():
		one.reserve = one.full_reserve
		one.crop = 0.0
	for larva in world.colony.larvae:
		larva.fed_for = 1e6
		larva.grows_for = 1e6
	nest.queen.reserve = 1e6


func test_small_seeds_lie_near_the_nest_and_nuts_and_bread_far_out():
	var rng := Rng.new(3)
	var near := PackedInt32Array()
	var far := PackedInt32Array()
	near.resize(Crumb.Kind.size())
	far.resize(Crumb.Kind.size())
	for i in range(2000):
		near[Crumb.pick(0.0, rng)] += 1
		far[Crumb.pick(1.0, rng)] += 1
	assert_gt(near[Crumb.Kind.GRASS_SEED], far[Crumb.Kind.GRASS_SEED] * 3)
	assert_gt(near[Crumb.Kind.BERRY], far[Crumb.Kind.BERRY] * 3)
	assert_gt(far[Crumb.Kind.NUT], near[Crumb.Kind.NUT] * 3)
	assert_gt(far[Crumb.Kind.BREAD], near[Crumb.Kind.BREAD] * 3)
	for kind in range(Crumb.Kind.size()):
		if kind < Crumb.FOUND_AT.size():
			assert_gt(near[kind], 0, "but any of them may be anywhere")
			assert_gt(far[kind], 0)
		else:
			assert_eq(near[kind] + far[kind], 0, "the others only come from plants")


func test_a_colony_begins_with_food_of_several_kinds_outside():
	var kinds := {}
	for source in surface.sources:
		kinds[source.kind] = true
	assert_gt(kinds.size(), 1)


func test_a_crumb_keeps_its_kind_all_the_way_to_the_heap():
	_go_to(Crumb.Kind.MUSHROOM)
	assert_eq(world.handling().kind_here(ant, world), Crumb.Kind.MUSHROOM, "the button can say so before")
	_press()
	assert_eq(ant.load_kind, Crumb.Kind.MUSHROOM)
	_go_home()
	_press()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(nest.stores[0].kinds[-1], Crumb.Kind.MUSHROOM)
	assert_eq(nest.stores[0].kinds.size(), world.colony.crumbs_stored())


func test_one_that_is_dropped_keeps_it_too():
	_go_to(Crumb.Kind.NUT)
	_press()
	ant.position += Vector2(6.0, 0.0)
	_press()
	assert_eq(surface.loose_crumbs.size(), 1)
	assert_eq(surface.loose_kinds[0], Crumb.Kind.NUT)
	_press()
	assert_eq(ant.load_kind, Crumb.Kind.NUT)
	assert_eq(surface.loose_kinds.size(), 0)


func test_the_others_bring_home_what_grows_there():
	_go_to(Crumb.Kind.BERRY)
	ant.position += Vector2(0.0, 30.0)
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER)[0]
	other.state = Ant.State.FORAGING
	other.entrance_id = 0
	world.go_out(other)
	other.position = surface.sources[0].position
	_tick(0.1)
	assert_eq(other.load_kind, Crumb.Kind.BERRY)
	for i in range(20 * 60):
		world.tick(TickInput.new())
		if other.carried == Ant.Carried.NOTHING:
			break
	assert_true(Crumb.Kind.BERRY in Array(nest.stores[0].kinds))


func test_fresh_food_fills_more():
	var eaten := {}
	for kind: Crumb.Kind in [Crumb.Kind.GRASS_SEED, Crumb.Kind.BREAD]:
		_build()
		var source := _go_to(kind)
		source.crumbs = 0
		_tick(0.05)
		source.crumbs = 5
		ant.crop = 0.0
		ant.reserve = ant.full_reserve * 0.3
		var before := ant.reserve
		_tick(0.05)
		eaten[kind] = (ant.reserve - before) * world.colony.upkeep() + ant.crop
		assert_eq(ant.meal_kind, kind)
	assert_almost_eq(eaten[Crumb.Kind.BREAD], eaten[Crumb.Kind.GRASS_SEED] * 1.5, 0.1)


func test_and_goes_bad_in_the_store_while_seeds_keep():
	var store := nest.stores[0]
	var had := store.kinds.size() if not store.kinds.is_empty() else world.colony.crumbs_stored()
	for kind: Crumb.Kind in [Crumb.Kind.BERRY, Crumb.Kind.NUT]:
		_go_to(kind)
		_press()
		_go_home()
		_press()
	_feed_all()
	assert_true(Crumb.Kind.BERRY in Array(store.kinds))
	world.drain_events()
	_tick(20.0)
	assert_true(Crumb.Kind.BERRY in Array(store.kinds), "for a while it is good")
	_tick(15.0)
	assert_false(Crumb.Kind.BERRY in Array(store.kinds))
	assert_true(Crumb.Kind.NUT in Array(store.kinds))
	var gone := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.CRUMB_SPOILED)
	assert_eq(gone.size(), 1)
	assert_eq(gone[0].subject_id, Crumb.Kind.BERRY)
	assert_eq(world.colony.crumbs_stored(), had + 1)


func test_with_no_time_given_it_keeps():
	tuning["foods"]["fresh_lasts"] = 0.0
	_build()
	nest.stores[0].tidy(world.colony.crumbs_stored())
	world.colony.food += 10.0
	nest.stores[0].food += 10.0
	nest.stores[0].lay(Crumb.Kind.BREAD)
	_feed_all()
	_tick(60.0)
	assert_true(Crumb.Kind.BREAD in Array(nest.stores[0].kinds))


func test_what_is_fresh_is_eaten_first_and_of_that_the_oldest():
	var store := NestSim.Store.new(Vector2.ZERO)
	for kind: Crumb.Kind in [Crumb.Kind.NUT, Crumb.Kind.BERRY, Crumb.Kind.GRASS_SEED, Crumb.Kind.BREAD, Crumb.Kind.NUT]:
		store.lay(kind)
	store.ages[3] = 9.0
	store.ages[1] = 4.0
	assert_eq(store.next(), Crumb.Kind.BREAD)
	assert_eq(store.take(), Crumb.Kind.BREAD)
	assert_eq(store.take(), Crumb.Kind.BERRY)
	assert_eq(store.kinds.size(), 3)
	assert_false(Crumb.is_fresh(store.take()))


func test_a_heap_that_shrinks_in_another_way_stays_in_order():
	var store := nest.stores[0]
	_tick(1.0)
	assert_eq(store.kinds.size(), world.colony.crumbs_stored())
	world.colony.lose_crumbs(3.0, store)
	_tick(1.0)
	assert_eq(store.kinds.size(), world.colony.crumbs_stored())
	assert_eq(store.ages.size(), store.kinds.size())


func test_all_of_it_is_kept():
	_go_to(Crumb.Kind.BREAD)
	_press()
	_tick(1.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.find_ant(ant.id).load_kind, Crumb.Kind.BREAD)
	assert_eq(again.surface.sources[0].kind, Crumb.Kind.BREAD)
	assert_eq(again.nest.stores[0].kinds, nest.stores[0].kinds)
	for i in range(200):
		world.tick(TickInput.new())
		again.tick(TickInput.new())
	assert_eq(again.nest.stores[0].ages, nest.stores[0].ages)


func test_without_the_foods_there_is_only_one_kind():
	tuning.erase("foods")
	_build()
	_tick(2.0)
	for source in surface.sources:
		assert_eq(source.kind, Crumb.Kind.GRASS_SEED)
