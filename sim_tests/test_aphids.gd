extends GutTest
# Aphids on plants (sim/aphids.gd, DESIGN.md §10.13): how they come and get more, what ants get from them, who eats them, what they cost the plant,
# and their eggs in winter.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var aphids: Aphids
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning["climbing"]["fetchers"] = 0
	tuning["foods"]["starting_meat"] = 40
	tuning["aphids"].merge({"wild": 0, "doubles_in": 120.0, "drop_in": 90.0, "guards": 2, "eaten": 0.0, "bears": 20, "overrun_in": 60.0, "costs_seeds": 0.42, "hunters_every": 0.0}, true)
	for section: String in ["paving", "trees", "resin", "nectar", "harvest"]:
		tuning.erase(section)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	aphids = world.aphids()
	surface.obstacles.clear()
	surface._note_all_tiles()
	surface.litter.lying.clear()
	surface.plants.all.clear()
	surface.plants._noted = -1
	for source in surface.sources:
		source.crumbs = 0
	surface.insects.clear()
	surface.drops.clear()
	ant = world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	_set_year(1.2)


func _set_year(year: float) -> void:
	world.daytime.days = floori(year)
	world.daytime.hour = fposmod(year, 1.0)
	world.seasons().year = year


func _plant(species: Plant.Species, off := Vector2(12.0, 8.0)) -> Plant:
	var plant := surface.plants.add(species, surface.entrances[0].place + off)
	plant.grown = 1.0
	plant.leaves = 1.0
	return plant


func _herd(plant: Plant, count: float) -> Aphids.Herd:
	aphids._join(plant, count, false, world)
	return Aphids.herd_on(plant.id, surface)


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * world.tick_hz)):
		world.tick(TickInput.new())


# The player's ant is up on this plant, right at the herd.
func _go_up(plant: Plant, herd: Aphids.Herd) -> void:
	ant.position = plant.place + Vector2(0.4, 0.0)
	world.climbing().get_on(ant, plant, world)
	ant.limb = herd.limb
	ant.limb_at = herd.at
	_wait(0.1)


func _press() -> void:
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


# A worker of the colony who looks for food beside this plant.
func _worker_at(plant: Plant) -> Ant:
	var one: Ant = world.nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER)[0]
	one.entrance_id = 0
	world.go_out(one)
	one.position = plant.place + Vector2(1.2, 0.0)
	one.state = Ant.State.FORAGING
	one.search_left = 1e6
	one.reserve = one.full_reserve
	one.crop = 0.0
	aphids._until_send = 0.0
	return one


func test_some_come_by_themselves_when_it_gets_warm_far_from_the_nest():
	aphids.wild = 2.0
	for i in range(4):
		_plant(Plant.Species.HAZEL, Vector2.from_angle(i * 1.5) * (6.0 if i == 0 else 15.0))
	_set_year(0.2)
	_wait(3.0)
	assert_eq(surface.herds.size(), 0, "not yet")
	_set_year(0.5)
	_wait(2.0)
	assert_eq(surface.herds.size(), 1)
	aphids._until_come = 0.0
	_wait(2.0)
	aphids._until_come = 0.0
	_wait(2.0)
	assert_eq(surface.herds.size(), 2, "and no more than there are to be")
	for herd in surface.herds:
		assert_gt(surface.plants.find(herd.plant_id).place.distance_to(surface.entrances[0].place), 12.0)


func test_there_are_twice_as_many_after_a_while_but_never_too_many():
	var herd := _herd(_plant(Plant.Species.SUNFLOWER), 3.0)
	_wait(120.0)
	assert_between(herd.count, 5.2, 6.0, "a little fewer than twice as many, because it gets fuller")
	aphids.overrun_in = 1e6
	aphids.doubles_in = 5.0
	_wait(120.0)
	assert_between(herd.count, 24.0, 30.0)


func test_each_sits_on_its_limb():
	for species: Plant.Species in [Plant.Species.SUNFLOWER, Plant.Species.HAZEL, Plant.Species.WHEAT, Plant.Species.DAISY]:
		var plant := _plant(species, Vector2(12.0, 8.0) + Vector2(species * 3.0, 0.0))
		var herd := _herd(plant, 20.0)
		var limb := world.climbing().limbs_of(plant, world).find(herd.limb)
		assert_not_null(limb)
		var places: Array[Vector3] = []
		for i in range(20):
			var seat := Aphids.seat(i, herd, limb, plant.grown)
			var off := INF
			for k in range(101):
				off = minf(off, seat[0].distance_to(limb.point_at(k / 100.0) * plant.grown))
			assert_lt(off, limb.half_width * plant.grown + 0.05 if not limb.is_flat() else 0.2, "%s %s" % [species, i])
			for other in places:
				assert_gt(other.distance_to(seat[0]), 0.02, "no two in the same place")
			places.append(seat[0])
			assert_almost_eq(seat[1].length(), 1.0, 0.001)


func test_you_tap_them_until_your_crop_is_full():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 8.0)
	herd.ready = 6.0
	_go_up(plant, herd)
	assert_eq(world.deed(), Handling.Deed.DRINK)
	_press()
	assert_almost_eq(ant.crop, world.foods().full_crop(world.colony) / 4.0, 0.01)
	assert_true(ant.has_drunk)
	for i in range(3):
		_press()
	assert_almost_eq(ant.crop, world.foods().full_crop(world.colony), 0.01)
	assert_almost_eq(herd.ready, 2.0, 0.2)
	assert_eq(world.deed(), Handling.Deed.TAKE_APHID, "now it can take one along")


func test_you_carry_one_to_another_plant():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var near := _plant(Plant.Species.RASPBERRY, Vector2(3.0, 5.0))
	var herd := _herd(plant, 8.0)
	_go_up(plant, herd)
	assert_eq(world.deed(), Handling.Deed.TAKE_APHID)
	_press()
	assert_eq(ant.carried, Ant.Carried.APHID)
	assert_almost_eq(herd.count, 7.0, 0.1)
	world.climbing()._leave(ant)
	ant.position = near.place + Vector2(0.4, 0.0)
	world.climbing().get_on(ant, near, world)
	ant.limb_at = 0.5
	_wait(0.1)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_APHID)
	_press()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	var its := Aphids.herd_on(near.id, surface)
	assert_not_null(its)
	assert_almost_eq(its.count, 1.0, 0.01)
	assert_eq(its.limb, ant.limb, "where the ant is")


func test_on_the_ground_it_crawls_to_the_nearest_plant():
	var plant := _plant(Plant.Species.SUNFLOWER)
	ant.position = plant.place + Vector2(3.0, 0.0)
	ant.carried = Ant.Carried.APHID
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_APHID)
	_press()
	assert_eq(surface.strays.size(), 1)
	_wait(10.0)
	assert_eq(surface.strays.size(), 0)
	assert_almost_eq(Aphids.herd_on(plant.id, surface).count, 1.0, 0.1)


func test_one_that_you_bring_home_is_food_for_the_larvae():
	ant.carried = Ant.Carried.APHID
	world.come_in(ant)
	assert_eq(ant.carried, Ant.Carried.MEAT)
	assert_true(ant.is_load_aphid)


func test_a_worker_drinks_there_and_stays_to_guard_them():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 8.0)
	herd.ready = 8.0
	var one := _worker_at(plant)
	_wait(30.0)
	assert_eq(one.plant_id, plant.id)
	assert_eq(one.errand, Climbing.Errand.HERD)
	assert_gt(one.crop, world.foods().full_crop(world.colony) * 0.9)
	assert_eq(one.shift, Aphids.Shift.GUARDS)
	var limb := world.climbing().limbs_of(plant, world).find(herd.limb)
	assert_eq(one.limb, limb.id, "right beside them")
	assert_lt(absf(one.limb_at - herd.at) * limb.length(), 1.2)
	_wait(Aphids.GUARDS_FOR + 25.0)
	assert_true(one.plant_id < 0 or one.shift == Aphids.Shift.LEAVES, "and after a while she goes home with it")


func test_when_there_are_guards_the_next_goes_home_with_what_she_drank():
	aphids.guards = 1.0
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 12.0)
	herd.ready = 12.0
	var one := _worker_at(plant)
	_wait(20.0)
	var two := _worker_at(plant)
	_wait(45.0)
	assert_eq(one.shift, Aphids.Shift.GUARDS)
	assert_true(two.has_drunk or two.has_brought or two.scene_id == SceneSim.SceneId.NEST)
	assert_lt(two.plant_id, 0)


func test_where_nobody_is_a_ladybird_eats_them():
	aphids.doubles_in = 1e6
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 10.0)
	var hunter := aphids.send_hunter(herd, plant, false, world)
	_wait(30.0)
	assert_almost_eq(herd.count, 7.0, 0.01, "one every eight seconds")
	assert_false(hunter.is_off)
	_wait(25.0)
	assert_eq(surface.hunters.size(), 0, "and then it flies on")


func test_ladybirds_come_by_themselves_and_only_by_day():
	aphids.hunters_every = 10.0
	var plant := _plant(Plant.Species.SUNFLOWER)
	_set_year(1.95)
	var herd := _herd(plant, 10.0)
	_wait(20.0)
	assert_eq(surface.hunters.size(), 0, "it is night")
	_set_year(1.3)
	herd.count = 10.0
	_wait(20.0)
	assert_eq(surface.hunters.size(), 1)


func test_any_ant_that_gets_to_a_ladybird_chases_it_off():
	aphids.doubles_in = 1e6
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 10.0)
	_go_up(plant, herd)
	var hunter := aphids.send_hunter(herd, plant, false, world)
	_wait(5.0)
	assert_true(hunter.is_off or surface.hunters.is_empty(), "you too, just by being there")
	assert_gt(herd.count, 9.5)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LADYBIRD_FLED))


func test_a_guard_runs_at_it():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 10.0)
	var one := _worker_at(plant)
	_wait(25.0)
	assert_eq(one.shift, Aphids.Shift.GUARDS)
	aphids.send_hunter(herd, plant, false, world)
	_wait(6.0)
	assert_eq(surface.hunters.filter(func(hunter: Aphids.Hunter) -> bool: return not hunter.is_off).size(), 0)
	aphids.send_hunter(herd, plant, true, world)
	_wait(20.0)
	assert_eq(surface.hunters.filter(func(hunter: Aphids.Hunter) -> bool: return not hunter.is_off).size(), 0, "and throws a larva off")
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.HUNTER_THROWN))


func test_you_throw_a_larva_off_with_the_button():
	aphids.doubles_in = 1e6
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 10.0)
	var hunter := aphids.send_hunter(herd, plant, true, world)
	_wait(20.0)
	assert_lt(herd.count, 9.5, "it has climbed up there and eats")
	_go_up(plant, herd)
	ant.limb_at = hunter.at
	_wait(0.1)
	assert_false(hunter.is_off, "a larva does not go by itself")
	assert_eq(world.deed(), Handling.Deed.THROW_OFF)
	_press()
	assert_true(hunter.is_off)
	_wait(2.0)
	assert_eq(hunter.place.z, 0.0, "it lies on the ground")
	_wait(8.0)
	assert_eq(surface.hunters.size(), 0)


func test_they_cost_the_plant_some_of_its_seeds():
	var plant := _plant(Plant.Species.SUNFLOWER)
	assert_eq(aphids.seeds_left(plant, surface), 1.0)
	var herd := _herd(plant, 6.0)
	assert_almost_eq(aphids.seeds_left(plant, surface), 0.79, 0.001)
	herd.count = 18.0
	assert_almost_eq(aphids.seeds_left(plant, surface), 0.58, 0.001)


func test_too_many_of_them_kill_it_and_fewer_do_not():
	aphids.doubles_in = 1e6
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 19.0)
	_wait(90.0)
	assert_eq(plant.sucked, 0.0)
	herd.count = 24.0
	_wait(30.0)
	assert_between(plant.sucked, 0.35, 0.6)
	assert_gt(plant.limpness(), 0.2, "one sees it")
	herd.count = 10.0
	_wait(60.0)
	assert_lt(plant.sucked, 0.35, "it gets over that")
	herd.count = 28.0
	_wait(80.0)
	assert_true(plant.is_dying or surface.plants.find(plant.id) == null)


func test_when_it_is_nearly_full_some_fly_to_another_plant():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var other := _plant(Plant.Species.HAZEL, Vector2(18.0, 8.0))
	_herd(plant, 18.0)
	_wait(Aphids.FLY_EVERY + 2.0)
	assert_not_null(Aphids.herd_on(other.id, surface))


func test_workers_take_one_home_to_eat_if_the_larvae_lack_meat():
	aphids.eaten = 1.0
	var plant := _plant(Plant.Species.SUNFLOWER, Vector2(5.0, 4.0))
	var herd := _herd(plant, 12.0)
	world.colony.meat = 0.0
	for larder in world.nest.larders:
		larder.food = 0.0
	var one := _worker_at(plant)
	var has_one := false
	for i in range(60 * 20):
		world.tick(TickInput.new())
		if one.carried == Ant.Carried.MEAT and one.is_load_aphid:
			has_one = true
			break
	assert_true(has_one)
	assert_lt(herd.count, 12.6)
	for i in range(90 * 20):
		world.tick(TickInput.new())
		if one.carried == Ant.Carried.NOTHING:
			break
	assert_eq(one.scene_id, SceneSim.SceneId.NEST, "and lays it down there or gives it to a larva")


func test_when_the_stem_is_cut_a_few_find_another_plant():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var other := _plant(Plant.Species.HAZEL, Vector2(15.0, 8.0))
	_herd(plant, 10.0)
	plant.cut[0] = 0.02
	plant.cuts += 1
	_wait(20.0)
	assert_null(Aphids.herd_on(plant.id, surface))
	assert_not_null(Aphids.herd_on(other.id, surface))


func test_in_autumn_they_lay_eggs_and_workers_bring_them_into_the_nest():
	var plant := _plant(Plant.Species.HAZEL, Vector2(5.0, 4.0))
	var herd := _herd(plant, 8.0)
	_set_year(2.41)
	_wait(2.0)
	assert_eq(herd.eggs, 12)
	var one := _worker_at(plant)
	for i in range(120 * 20):
		world.tick(TickInput.new())
		if not world.nest.egg_heaps.is_empty() and world.nest.egg_heaps[0].eggs > 0:
			break
	assert_eq(world.nest.egg_heaps.size(), 1)
	assert_eq(world.nest.egg_heaps[0].eggs, Aphids.EGGS_AT_ONCE)
	assert_true(Brood.is_in_nursery(world.nest.egg_heaps[0].place, world.nest) or world.nest.egg_heaps[0].place.distance_to(world.nest.nursery) < 5.0, "beside the larvae")
	assert_eq(one.carried, Ant.Carried.NOTHING)


func test_somebody_licks_the_eggs_and_without_that_they_get_mouldy():
	var heap := Aphids._heap_for(world.nest)
	heap.eggs = 10
	heap.licked_ago = 44.0
	_set_year(2.6)
	_wait(40.0)
	assert_lt(heap.licked_ago, 40.0)
	assert_eq(heap.eggs, 10)
	for one in world.nest.ants:
		one.state = Ant.State.DIGGING if one.caste == Ant.Caste.WORKER else one.state
		one.is_steered = one.caste == Ant.Caste.WORKER  # Nobody has any time.
	world.colony.larvae.clear()  # Nor does anybody come out of a pupa who would.
	heap.licked_ago = Aphids.MOULD_AFTER
	_wait(61.0)
	assert_between(heap.eggs, 6, 7)


func test_in_spring_they_hatch_and_workers_carry_them_to_the_nearest_plant():
	var plant := _plant(Plant.Species.HAZEL, Vector2(5.0, 4.0))
	var heap := Aphids._heap_for(world.nest)
	heap.eggs = 3
	_set_year(0.2)
	_wait(150.0)
	assert_eq(world.nest.egg_heaps.size(), 0, "nothing is left of the heap")
	var herd := Aphids.herd_on(plant.id, surface)
	assert_not_null(herd)
	assert_gt(herd.count if herd != null else 0.0, 2.9)


func test_of_those_left_outside_few_come_through_the_winter():
	var plant := _plant(Plant.Species.HAZEL)
	var herd := _herd(plant, 20.0)
	_set_year(2.41)
	_wait(1.5)
	assert_eq(herd.eggs, 30)
	_set_year(3.5)
	_wait(2.0)
	assert_eq(herd.count, 0.0)
	assert_eq(herd.eggs, 30)
	_set_year(0.13)
	_wait(2.0)
	assert_eq(herd.eggs, 0)
	assert_between(herd.count, 2.9, 4.1)


func test_a_colony_that_is_kept_keeps_its_aphids():
	var plant := _plant(Plant.Species.SUNFLOWER)
	var herd := _herd(plant, 9.0)
	aphids.send_hunter(herd, plant, true, world)
	Aphids._heap_for(world.nest).eggs = 5
	_set_year(2.5)
	_wait(1.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_not_null(again)
	assert_true(again.retune(tuning))
	assert_almost_eq(again.surface.herds[0].count, world.surface.herds[0].count, 0.001)
	assert_eq(again.surface.hunters.size(), 1)
	assert_eq(again.nest.egg_heaps[0].eggs, 5)
	for i in range(200):
		again.tick(TickInput.new())
		world.tick(TickInput.new())
	assert_almost_eq(again.surface.herds[0].count if not again.surface.herds.is_empty() else 0.0, world.surface.herds[0].count if not world.surface.herds.is_empty() else 0.0, 0.001)


func test_without_its_section_there_are_none():
	tuning.erase("aphids")
	_build()
	assert_false(aphids.is_on)
	_plant(Plant.Species.HAZEL, Vector2(16.0, 0.0))
	_wait(5.0)
	assert_eq(surface.herds.size(), 0)
