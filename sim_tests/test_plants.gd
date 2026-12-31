extends GutTest
# Plants on the surface (sim/plants.gd, DESIGN.md §10.8): they grow from seeds that lie there, take each other's light, drop their seeds in
# autumn, and die or lose their leaves in winter.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const SEED := Crumb.Kind.SUNFLOWER_SEED
const SUNFLOWER := Plant.Species.SUNFLOWER
const HAZEL := Plant.Species.HAZEL

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var plants: Plants


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["plants"].merge({"wild": 0, "wild_flowers": 0, "close_by": 0, "young_ones": 0.0, "draws_insects": 0.0, "violet_fills": 0.5, "roots_in": 10.0, "grows_in": 100.0, "widest": 4.0, "carries": 12.0, "seeds_differ": 0.0, "rich_ground": 2.0,
		"enriches": 0.1, "survives_winter": 1.0, "dies_below": 0.35, "withers_in": 20.0, "loses": 0.0}, true)
	tuning.erase("aphids")  # They cost plants some of their seeds.
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	plants = surface.plants
	for source in surface.sources:
		source.crumbs = 0
	surface._food_respawn_interval = 1e9
	plants_on_poor_ground()
	# Open ground, without the stones and twigs that happen to lie there.
	surface.obstacles.clear()
	surface._note_all_tiles()
	if surface.litter != null:
		surface.litter.lying.clear()


func plants_on_poor_ground() -> void:
	if plants != null:
		plants.soil.richness.fill(0.0)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.away())


# Goes on in this season: 0 is spring.
func _in(season: int, hour := 0.3) -> void:
	world.daytime.days = season
	world.daytime.hour = hour
	world.tick(TickInput.away())


func _place(x: float, y := 0.0) -> Vector2:
	return surface.entrances[0].place + Vector2(x, y)


# --- Taking root ---------------------------------------------------------------------------------------

func test_a_seed_that_lies_outside_for_a_while_takes_root():
	surface.drop_crumb(_place(20.0, 6.0), SEED)
	_tick(8.0)
	assert_eq(plants.all.size(), 0)
	_tick(4.0)
	assert_eq(plants.all.size(), 1)
	assert_eq(plants.all[0].species, SUNFLOWER)
	assert_eq(plants.all[0].place, _place(20.0, 6.0))
	assert_eq(surface.loose_crumbs.size(), 0, "the seed is gone")


func test_nuts_and_berries_do_too_but_bread_and_mushrooms_do_not():
	for i in range(6):
		surface.drop_crumb(_place(12.0 + i * 5.0, 8.0), i as Crumb.Kind)
	_tick(15.0)
	assert_eq(plants.all.map(func(plant: Plant) -> int: return plant.species),
		[Plant.Species.BLUEBERRY, HAZEL, SUNFLOWER, Plant.Species.GRASS])
	assert_eq(surface.loose_crumbs.size(), 2)


func test_in_autumn_and_winter_nothing_takes_root_and_in_spring_it_does():
	_in(2)
	surface.drop_crumb(_place(20.0, 6.0), SEED)
	_tick(30.0)
	assert_eq(plants.all.size(), 0)
	_in(4)
	_tick(3.0)
	assert_eq(plants.all.size(), 1)


func test_nothing_grows_on_a_stone_at_an_entrance_or_out_of_another_stem():
	assert_false(plants.is_ground(_place(1.0), surface))
	assert_true(plants.is_ground(_place(6.0), surface))
	var stone := Obstacle.new(Obstacle.Kind.STONE, _place(20.0, 9.0), _place(21.0, 9.0), 1.0)
	surface.obstacles.append(stone)
	surface._note_all_tiles()
	assert_false(plants.is_ground(stone.from, surface))
	assert_false(plants.is_ground(Vector2(0.5, 30.0), surface))
	plants.add(SUNFLOWER, _place(6.0)).grown = 1.0
	assert_false(plants.is_ground(_place(6.4), surface))
	assert_true(plants.is_ground(_place(7.5), surface))


func test_sprouts_that_have_been_thrown_out_grow_on_the_heap():
	world.waste().heap = _place(8.0, 4.0)
	world.waste().add(Waste.Of.SPROUT, surface, _place(8.0, 4.0), Crumb.Kind.NUT)
	world.waste().add(Waste.Of.HUSK, surface, _place(8.4, 4.0), Crumb.Kind.NUT)
	_tick(14.0)
	assert_eq(plants.all.size(), 1)
	assert_eq(plants.all[0].species, HAZEL)
	assert_eq(surface.waste.size(), 1, "the husk is still there")


func test_workers_leave_a_seed_alone_that_you_have_put_down():
	var worker: Ant = world.nest.ants[2]
	worker.entrance_id = 0
	world.go_out(worker)
	worker.state = Ant.State.FORAGING
	surface.drop_crumb(_place(8.0, 3.0), SEED, true)
	assert_eq(surface.crumb_for_worker(_place(8.0, 3.0), 1.0), -1)
	assert_eq(surface.loose_crumb_near(_place(8.0, 3.0), 1.0), 0, "but you can take it up again")
	for i in range(240):
		worker.position = _place(8.2, 3.0)
		world.tick(TickInput.away())
	assert_eq(plants.all.size(), 1, "so it takes root")
	# One that somebody else has lost they take.
	surface.drop_crumb(_place(12.0, 3.0), SEED)
	assert_eq(surface.crumb_for_worker(_place(12.0, 3.0), 1.0), 0)


# --- Growing, and light ---------------------------------------------------------------------------------

func test_it_grows_in_spring_and_summer_and_not_in_autumn():
	var plant := plants.add(HAZEL, _place(20.0, 6.0))
	_tick(50.0)
	assert_almost_eq(plant.grown, Plant.SEEDLING + 0.5, 0.03, "a hundred seconds are enough for all of it")
	_in(2)
	var before := plant.grown
	_tick(20.0)
	assert_eq(plant.grown, before)


func test_two_that_stand_close_take_half_of_what_they_share():
	var alone := plants.add(SUNFLOWER, _place(20.0, 20.0))
	var one := plants.add(SUNFLOWER, _place(20.0, 6.0))
	var other := plants.add(SUNFLOWER, _place(21.0, 6.0))
	for plant in plants.all:
		plant.grown = 1.0
	assert_eq(plants.light_of(alone), 1.0)
	assert_between(plants.light_of(one), 0.5, 0.75, "three quarters of the way across, and about half of that each")
	assert_between(plants.light_of(other), 0.5, 0.75)
	assert_eq(plants.light_of(one) > plants.light_of(other), plants.reach(one) > plants.reach(other), "no two are alike, and the larger gets more")
	other.grown = 0.3
	assert_gt(plants.light_of(one), 0.9, "a large one hardly notices a small one")
	assert_lt(plants.light_of(other), 0.2, "but the small one hardly gets any light")
	one.leaves = 0.0
	assert_eq(plants.light_of(other), 1.0, "a bare bush takes nobody's")


func test_close_together_they_stay_small():
	var lone := plants.add(SUNFLOWER, _place(20.0, 20.0))
	for i in range(4):
		plants.add(SUNFLOWER, _place(20.0 + (i % 2) * 1.6, 6.0 + floori(i / 2.0) * 1.6))
	plants.dies_below = 0.0
	_tick(160.0)
	assert_eq(lone.grown, 1.0)
	for i in range(1, 5):
		assert_between(plants.all[i].grown, 0.3, 0.85)


func test_a_thick_patch_thins_out_by_itself():
	for i in range(12):
		plants.add(SUNFLOWER, _place(20.0 + (i % 4) * 0.8, 6.0 + floori(i / 4.0) * 0.8)).grown = 0.1 + i * 0.005
	_tick(200.0)
	assert_between(plants.all.size(), 1, 6)
	for plant in plants.all:
		assert_gt(plant.grown, 0.4, "whoever is left has room")


func test_there_is_no_limit_to_how_many_there_can_be():
	for i in range(140):
		plants.add(Plant.Species.GRASS, Vector2(5.0 + (i % 20) * 5.5, 5.0 + floori(i / 20.0) * 10.0))
	_tick(30.0)
	assert_eq(plants.all.size(), 140)


# --- Seeds, and the year -------------------------------------------------------------------------------

func _full_grown(species: Plant.Species, at := Vector2(20.0, 6.0)) -> Plant:
	var plant := plants.add(species, _place(at.x, at.y))
	plant.grown = 1.0
	return plant


func test_its_seeds_are_ripe_in_summer_and_fall_in_autumn():
	var plant := _full_grown(SUNFLOWER)
	_in(1, 0.2)
	_tick(3.0)
	assert_eq(plant.seeds, 0)
	_in(1, 0.7)
	_tick(3.0)
	assert_eq(plant.seeds, 12)
	assert_eq(surface.loose_crumbs.size(), 0)
	_in(2, 0.2)
	_tick(200.0)
	assert_between(plant.seeds, 6, 8, "about 40 seconds each")
	assert_eq(surface.loose_crumbs.size() + plant.seeds, 12)
	for place in surface.loose_crumbs:
		assert_lt(place.distance_to(plant.place), 2.05, "under its leaves")
	_tick(330.0)
	assert_eq(plant.seeds, 0)


func test_a_small_one_carries_fewer_and_a_tiny_one_none():
	var small := _full_grown(SUNFLOWER)
	small.grown = 0.5
	var tiny := _full_grown(SUNFLOWER, Vector2(30.0, 6.0))
	tiny.grown = 0.2
	_in(1, 0.8)
	_tick(3.0)
	assert_eq(small.seeds, 6)
	assert_eq(tiny.seeds, 0)


func test_on_rich_ground_it_carries_more():
	for i in range(30):
		plants.enrich(_place(20.0, 6.0))
	assert_almost_eq(plants.soil.at(_place(20.2, 6.2)), 1.0, 1e-4)
	assert_between(plants.soil.at(_place(22.5, 6.2)), 0.5, 1.0)
	assert_eq(plants.soil.at(_place(28.0, 7.0)), 0.0)
	var rich := _full_grown(SUNFLOWER, Vector2(20.2, 6.2))
	var poor := _full_grown(SUNFLOWER, Vector2(28.0, 7.0))
	_in(1, 0.8)
	_tick(3.0)
	assert_eq(rich.seeds, 24)
	assert_eq(poor.seeds, 12)


func test_how_many_there_are_is_up_to_chance():
	plants.seeds_differ = 0.5
	for i in range(12):
		_full_grown(SUNFLOWER, Vector2(-40.0 + i * 7.0, 20.0))
	_in(1, 0.8)
	_tick(3.0)
	var counts := plants.all.map(func(plant: Plant) -> int: return plant.seeds)
	assert_gte(counts.min(), 6)
	assert_lte(counts.max(), 18)
	assert_gt(counts.max() - counts.min(), 4)


func test_some_ground_is_richer_than_other_and_always_the_same():
	var soil := Soil.of(surface.size, 5)
	var values := Array(soil.richness)
	assert_lt(values.min(), 0.05)
	assert_gt(values.max(), 0.6)
	assert_lte(values.max(), Soil.RICHEST)
	assert_eq(Soil.of(surface.size, 5).richness, soil.richness)
	assert_ne(Soil.of(surface.size, 6).richness, soil.richness)


func test_waste_makes_the_ground_richer():
	var ant: Ant = world.nest.ants[1]
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = _place(9.0, 6.0)
	ant.carried = Ant.Carried.WASTE
	ant.piece = Waste.Piece.new(Waste.Of.HUSK, ant.position)
	world.waste().put_down(ant, world)
	assert_almost_eq(plants.soil.at(world.waste().heap), 0.1, 0.02)


func test_only_some_of_what_lay_under_the_snow_comes_up():
	plants.survives_winter = 0.25
	for i in range(8):
		_full_grown(SUNFLOWER, Vector2(-40.0 + i * 10.0, 20.0))
	_in(2)
	_tick(3.0)
	_in(3)
	_tick(90.0)
	_in(4)
	_tick(20.0)
	assert_between(plants.all.size() + surface.loose_crumbs.size(), 12, 38)


func test_grass_and_sunflowers_die_in_winter_and_bushes_come_back():
	var sunflower := _full_grown(SUNFLOWER)
	var hazel := _full_grown(HAZEL, Vector2(30.0, 6.0))
	_in(3)
	_tick(60.0)
	assert_eq(sunflower.withered, 1.0)
	assert_true(sunflower in plants.all, "it stands there dry")
	assert_eq(hazel.leaves, 0.0)
	assert_eq(hazel.withered, 0.0)
	_in(4)
	_tick(60.0)
	assert_false(sunflower in plants.all)
	assert_true(hazel in plants.all)
	assert_eq(hazel.leaves, 1.0)
	assert_eq(hazel.winters, 1)


func test_it_carries_again_every_year():
	var hazel := _full_grown(HAZEL)
	for year in range(2):
		_in(year * 4 + 2)
		_tick(3.0)
		assert_eq(hazel.full, 11, "a hazel has a tenth fewer than others")
		assert_between(hazel.seeds, 10, 11)
		_in(year * 4 + 3)
		_tick(3.0)
		assert_eq(hazel.seeds, 0, "the last fall when winter comes")
		_in(year * 4 + 4)
		_tick(3.0)


func test_what_nobody_has_fetched_lies_under_the_snow_and_grows_in_spring():
	_full_grown(SUNFLOWER)
	_in(2)
	_tick(3.0)
	_in(3)
	_tick(90.0)
	assert_eq(surface.loose_crumbs.size(), 0)
	var buried := surface.sources.filter(func(source: SurfaceSim.FoodSource) -> bool: return source.is_plants)
	assert_eq(buried.size(), 1)
	assert_eq(buried[0].crumbs, 12)
	assert_true(buried[0].is_buried)
	buried[0].crumbs = 4  # Somebody has dug out the others.
	_in(4)
	_tick(14.0)
	assert_false(plants.all.any(func(plant: Plant) -> bool: return plant.grown > 0.5), "last year's is gone")
	assert_between(plants.all.size(), 3, 4, "and its seeds have come up")
	assert_eq(plants.all.size() + surface.loose_crumbs.size(), 4, "one may lie too close to another")
	assert_false(surface.sources.any(func(source: SurfaceSim.FoodSource) -> bool: return source.is_plants))


func test_berries_do_not_keep():
	_full_grown(Plant.Species.BLUEBERRY)
	_in(3)
	_tick(90.0)
	assert_eq(surface.loose_crumbs.size(), 0)
	assert_false(surface.sources.any(func(source: SurfaceSim.FoodSource) -> bool: return source.is_plants))


func test_without_seasons_it_carries_whenever_it_is_grown():
	tuning.erase("seasons")
	_build()
	var plant := _full_grown(HAZEL)
	_tick(200.0)
	assert_lt(plant.seeds, plant.full - 2)
	assert_eq(plant.leaves, 1.0)


# --- Many kinds -----------------------------------------------------------------------------------------

func test_everything_is_known_about_every_species():
	var many := Plant.Species.size()
	for table: Array in [Plant.CARRIES, Plant.SEEDS, Plant.WIDTHS, Plant.HEIGHTS, Plant.STEMS, Plant.LIVES_ON, Plant.HAS_RUNNERS, Plant.BLOOMS, Plant.RIPENS]:
		assert_eq(table.size(), many)
	for species in range(many):
		var plant := Plant.new(0, species, Vector2.ZERO)
		if not plant.is_flower():
			assert_eq(Plant.from_crumb(plant.crumb()), species, "it grows from what it carries")
			assert_gt(Plant.SEEDS[species], 0.0)
	assert_eq(Plant.from_crumb(Crumb.Kind.BREAD), -1)
	assert_eq(Plant.from_crumb(Crumb.Kind.MUSHROOM), -1)
	assert_eq(Crumb.FRESH.size(), Crumb.Kind.size())


func test_no_two_are_alike():
	var tall := {}
	for i in range(12):
		var plant := plants.add(SUNFLOWER, _place(-30.0 + i * 6.0, 20.0))
		plant.grown = 1.0
		assert_between(plant.stature(), Plant.STATURE.x, Plant.STATURE.y)
		tall[snappedf(plant.height(), 0.01)] = true
	assert_gt(tall.size(), 9)
	assert_eq(plants.all[3].height(), plants.all[3].height(), "but each stays as it is")


func test_flowers_carry_nothing_and_sow_themselves_with_the_wind():
	var daisy := _full_grown(Plant.Species.DAISY)
	plants.young_ones = 1.0
	_in(2)
	_tick(20.0)
	assert_eq(daisy.seeds, 0)
	assert_eq(surface.loose_crumbs.size(), 0)
	_in(4)
	_tick(3.0)
	assert_eq(plants.all.size(), 2, "it is still there, and so is one more")
	assert_eq(plants.all[1].species, Plant.Species.DAISY)
	assert_between(plants.all[1].place.distance_to(daisy.place), Plants.FLIES.x, Plants.FLIES.y)


func test_a_poppy_dies_in_winter_and_its_seeds_come_up():
	_full_grown(Plant.Species.POPPY)
	plants.young_ones = 1.0
	_in(3)
	_tick(60.0)
	_in(4)
	_tick(3.0)
	assert_between(plants.all.size(), Plants.ANNUALS_NEED - 1, Plants.ANNUALS_NEED, "one may have come down where nothing grows")
	for poppy in plants.all:
		assert_lt(poppy.grown, 0.3)
	assert_true(surface.litter.lying.is_empty(), "its thin stalk is no stick")


func test_berry_bushes_have_runners():
	var raspberry := _full_grown(Plant.Species.RASPBERRY)
	plants.young_ones = 1.0
	_in(3)
	_tick(2.0)
	_in(4)
	_tick(3.0)
	assert_eq(plants.all.size(), 2)
	assert_eq(plants.all[1].species, Plant.Species.RASPBERRY)
	assert_lte(plants.all[1].place.distance_to(raspberry.place), plants.reach(raspberry) * Plants.RUNS.y + 0.01)


func test_a_flower_lives_for_three_winters():
	var clover := _full_grown(Plant.Species.CLOVER)
	for year in range(Plants.FLOWERS_LAST):
		assert_true(clover in plants.all)
		_in(year * 4 + 3)
		_tick(2.0)
		_in(year * 4 + 4)
		_tick(2.0)
	_tick(Plants.WITHERS + 3.0)
	assert_false(clover in plants.all)


func test_insects_come_to_flowers():
	plants.draws_insects = 1.0
	assert_eq(plants.insects_come(1.2), 1.0)
	assert_eq(plants.beside_flower(1.2, surface, world._rng), Vector2.INF)
	for i in range(8):
		_full_grown(Plant.Species.POPPY, Vector2(-30.0 + i * 8.0, 20.0))
	assert_eq(plants.insects_come(1.2), 1.5, "with eight in bloom half of what they can do")
	assert_eq(plants.insects_come(3.2), 1.0, "in winter none is")
	var beside := 0
	for i in range(200):
		var place := plants.beside_flower(1.2, surface, world._rng)
		if place != Vector2.INF:
			beside += 1
			assert_true(plants.all.any(func(plant: Plant) -> bool: return plant.place.distance_to(place) <= Plants.BESIDE_FLOWER.y))
	assert_between(beside, 70, 130)


# Ants eat the small sweet piece on it, and throw away the rest.
func test_ants_plant_violets():
	var ant := world.nest.ants[2]
	world._movement.place(ant, world.nest.terrain, world.nest.floor_below(world.nest.granary))
	world.eating()._begin_meal(ant, world.colony, Crumb.Kind.VIOLET_SEED)
	assert_almost_eq(world.eating().worth(Crumb.Kind.VIOLET_SEED, world.colony), world.colony.food_per_crumb() * 0.5, 1e-6)
	_tick(world.eating().meal_time + 0.2)
	assert_eq(world.nest.waste.size(), 1)
	assert_eq(world.nest.waste[0].of, Waste.Of.SEED)
	assert_eq(world.nest.waste[0].kind, Crumb.Kind.VIOLET_SEED)
	# Somebody has carried it out.
	world.nest.waste.clear()
	world.waste().add(Waste.Of.SEED, surface, _place(9.0, 5.0), Crumb.Kind.VIOLET_SEED)
	_tick(13.0)
	assert_eq(plants.all.map(func(plant: Plant) -> int: return plant.species), [Plant.Species.VIOLET])
	assert_eq(surface.waste.size(), 0)


func test_whoever_walks_straight_at_a_stem_goes_round_it():
	var hazel := _full_grown(HAZEL)
	var place := hazel.place + Vector2(-2.0, 0.0)
	for i in range(60):
		place = plants.beside_stems(place + Vector2(0.1, 0.0), 0.0)
		assert_gte(place.distance_to(hazel.place), hazel.stem() + Plants.HALF_ANT - 1e-4)
	assert_gt(place.x, hazel.place.x + 1.5, "and loses hardly any time")


func test_nobody_has_to_walk_around_small_ones():
	var strawberry := _full_grown(Plant.Species.STRAWBERRY)
	assert_eq(strawberry.stem(), 0.0)
	assert_eq(plants.beside_stems(strawberry.place), strawberry.place)


# --- Ants -----------------------------------------------------------------------------------------------

func test_ants_smell_what_has_fallen_and_bring_it_home():
	var plant := _full_grown(SUNFLOWER, Vector2(9.0, 4.0))
	for i in range(5):
		surface.drop_crumb(plant.place + Vector2.from_angle(i * 1.3) * 1.2, SEED)
	plants.roots_in = 1e9
	surface.wind = 0.0
	surface._wind_goal = 0.0
	surface._wind_left = 1e9
	assert_ne(surface.smelliest_near(plant.place + Vector2(5.0, 0.0)), Vector2.INF, "the wind carries it off")
	for i in range(4):
		var ant: Ant = world.nest.ants[1]
		ant.entrance_id = 0
		world.go_out(ant)
		ant.state = Ant.State.FORAGING
		ant.position = plant.place + Vector2(6.0, i * 0.3 - 0.5)
		ant.bearing = PI
		ant.wanted_bearing = PI
		ant.search_left = 60.0
	var brought := 0
	for i in range(20 * 60):
		world.tick(TickInput.away())
		brought += world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.FOOD_DEPOSITED).size()
	assert_lt(surface.loose_crumbs.size(), 3)
	assert_gt(brought, 1)


func test_some_ants_lose_a_seed_on_the_way_home():
	plants.loses = 1.0
	var ant: Ant = world.nest.ants[1]
	ant.entrance_id = 0
	world.go_out(ant)
	ant.state = Ant.State.FORAGING
	ant.position = _place(30.0, 5.0)
	surface.drop_crumb(_place(30.0, 5.0), SEED)
	world.tick(TickInput.away())
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_lt(ant.loses_after, 30.0)
	for i in range(20 * 40):
		world.tick(TickInput.away())
		if ant.carried == Ant.Carried.NOTHING:
			break
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE, "it has not got home yet")
	assert_eq(surface.loose_crumbs.size(), 1)
	assert_between(surface.loose_crumbs[0].x, _place(3.0).x, _place(28.0).x)


func test_nobody_walks_through_a_stem():
	var plant := _full_grown(SUNFLOWER, Vector2(10.0, 0.0))
	var ant: Ant = world.nest.ants[1]
	ant.entrance_id = 0
	world.go_out(ant)
	ant.state = Ant.State.RETURNING
	ant.position = _place(14.0, 0.02)
	ant.bearing = PI
	var closest := INF
	for i in range(20 * 14):
		world.tick(TickInput.away())
		if ant.scene_id == SceneSim.SceneId.NEST:
			break
		closest = minf(closest, ant.position.distance_to(plant.place))
	assert_gte(closest, plant.stem() + Plants.HALF_ANT - 0.01)
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST, "but it gets past it")
	plant.grown = 0.2
	assert_eq(plants.beside_stems(plant.place), plant.place, "a small one bends")


func test_the_more_plants_there_are_the_less_comes_from_nowhere():
	_tick(2.0)
	assert_eq(surface.fewer[SEED], 1.0)
	for i in range(3):
		_full_grown(SUNFLOWER, Vector2(20.0 + i * 6.0, 6.0))
	_tick(2.0)
	assert_eq(surface.fewer[SEED], 0.5)
	assert_eq(surface.fewer[Crumb.Kind.BREAD], 1.0)


# --- At the beginning, and later --------------------------------------------------------------------------

func test_a_few_wild_ones_stand_far_out():
	tuning["plants"]["wild"] = 6
	_build()
	assert_eq(plants.all.size(), 6)
	for plant in plants.all:
		assert_gte(plant.place.distance_to(surface.entrances[0].place), Plants.WILD_FROM)
		assert_true(plant.grown > 0.6 if plant.lives_on() else plant.grown < 0.3)
	var places := plants.all.map(func(plant: Plant) -> Vector2: return plant.place)
	_build()
	assert_eq(plants.all.map(func(plant: Plant) -> Vector2: return plant.place), places, "always the same on the same ground")
	assert_eq(plants.all.map(func(plant: Plant) -> int: return plant.species), Array(Plants.WILD.slice(0, 6)), "one of each")


func test_flowers_stand_in_patches():
	tuning["plants"]["wild_flowers"] = 25
	_build()
	assert_between(plants.all.size(), 20, 25)
	var kinds := {}
	for plant in plants.all:
		assert_gte(plant.place.distance_to(surface.entrances[0].place), Plants.FLOWERS_FROM - Plants.PATCH_REACH)
		kinds[plant.species] = kinds.get(plant.species, 0) + 1
		assert_true(plants.all.any(func(other: Plant) -> bool:
			return other != plant and other.species == plant.species and other.place.distance_to(plant.place) <= Plants.PATCH_REACH * 2.0), "none stands alone")
	assert_eq(kinds.size(), 5)


func test_an_entrance_that_opens_under_it_kills_it():
	var plant := _full_grown(SUNFLOWER, Vector2(12.0, 0.0))
	var hole := Entrance.new(1, 41.8)
	hole.place = plant.place + Vector2(0.3, 0.0)
	hole.radius = 0.6
	surface.entrances.append(hole)
	plants._live(plant, world, true, world._rng)
	assert_true(plant.is_dying)
	for i in range(41):
		plants._live(plant, world, true, world._rng)
	assert_false(plant in plants.all)
	surface.entrances.erase(hole)


func test_all_of_it_is_kept():
	var plant := _full_grown(HAZEL)
	surface.drop_crumb(_place(8.0, 3.0), SEED, true)
	_in(2)
	_tick(60.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.plants.all.size(), plants.all.size())
	assert_eq(again.surface.plants.all[0].seeds, plant.seeds)
	for i in range(400):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.surface.loose_crumbs, surface.loose_crumbs)
	assert_eq(again.surface.plants.all[0].seeds, plant.seeds)


func test_without_a_section_there_are_none():
	tuning.erase("plants")
	_build()
	assert_null(surface.plants)
	surface.drop_crumb(_place(20.0, 6.0), SEED)
	_tick(20.0)
	assert_eq(surface.loose_crumbs.size(), 1)


func test_a_colony_from_before_there_were_plants_gets_the_wild_ones():
	var with_plants := tuning.duplicate(true)
	with_plants["plants"]["wild"] = 5
	tuning.erase("plants")
	_build()
	assert_true(world.retune(with_plants))
	assert_eq(world.surface.plants.all.size(), 5)
	assert_true(world.retune(tuning))
	assert_null(world.surface.plants)


func test_it_refuses_bad_numbers():
	tuning["plants"]["widest"] = 0.0
	assert_null(Plants.from_dict(tuning["plants"]))
	assert_push_error("widest")
