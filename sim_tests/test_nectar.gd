extends GutTest
# Drops of nectar on plants (sim/nectar.gd, DESIGN.md §10.12): which plants have them and when, that one can drink them, and that workers do.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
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
	tuning["nectar"] = {"back_in": 30.0}
	for section: String in ["paving", "trees", "resin", "aphids"]:
		tuning.erase(section)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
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


func _plant(species: Plant.Species) -> Plant:
	var plant := surface.plants.add(species, surface.entrances[0].place + Vector2(12.0, 8.0))
	plant.grown = 1.0
	plant.leaves = 1.0
	return plant


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20.0)):
		world.tick(TickInput.new())


# Puts the player's ant right at this drop.
func _at_drop(plant: Plant, number: int) -> void:
	var place := world.climbing().limbs_of(plant, world).nectaries[number]
	ant.plant_id = plant.id
	ant.limb = int(place.x)
	ant.limb_at = place.y
	ant.limb_side = int(place.z)
	ant.fall_speed = 0.0
	ant.position = plant.place
	world.tick(TickInput.new())


func test_some_plants_have_drops_in_spring_and_summer():
	for species: Plant.Species in Plant.Species.values():
		var plant := _plant(species)
		plant.place += Vector2(species * 4.0 - 20.0, 10.0)
	_wait(32.0)
	var having := surface.plants.all.filter(func(plant: Plant) -> bool: return world.nectar().has_some(plant)).map(func(plant: Plant) -> int: return plant.species)
	assert_eq(having, [Plant.Species.SUNFLOWER, Plant.Species.BLUEBERRY, Plant.Species.STRAWBERRY])
	_set_year(2.5)
	_wait(5.0)
	assert_false(surface.plants.all.any(func(plant: Plant) -> bool: return world.nectar().has_some(plant)), "and none in autumn")


func test_a_seedling_has_none():
	var plant := _plant(Plant.Species.SUNFLOWER)
	plant.grown = 0.1
	_wait(40.0)
	assert_false(world.nectar().has_some(plant))


func test_you_drink_one_and_it_comes_again():
	var plant := _plant(Plant.Species.SUNFLOWER)
	_wait(32.0)
	_at_drop(plant, 0)
	ant.crop = 0.0
	assert_eq(world.deed(), Handling.Deed.DRINK)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_gt(ant.crop, 0.0)
	assert_true(ant.has_drunk)
	assert_lt(plant.nectar[0], 0.1)
	assert_eq(plant.nectar[1], 1.0, "only that one")
	assert_ne(world.deed(), Handling.Deed.DRINK, "and that is enough")
	_wait(32.0)
	assert_eq(plant.nectar[0], 1.0)


func test_the_drops_are_where_an_ant_gets_at_them():
	for species: Plant.Species in [Plant.Species.SUNFLOWER, Plant.Species.BLUEBERRY, Plant.Species.STRAWBERRY]:
		surface.plants.all.clear()
		ant.plant_id = -1
		var plant := _plant(species)
		_wait(32.0)
		var limbs := world.climbing().limbs_of(plant, world)
		assert_eq(limbs.nectaries.size(), Nectar.PLACES[species])
		for i in range(limbs.nectaries.size()):
			_at_drop(plant, i)
			assert_eq(world.nectar().near(ant, world), i)


func test_a_worker_climbs_for_it_and_brings_it_home():
	tuning["climbing"]["fetchers"] = 1
	_build()
	ant.position = surface.entrances[0].place + Vector2(-20.0, 0.0)
	var plant := _plant(Plant.Species.SUNFLOWER)
	_wait(32.0)
	var one: Ant = world.nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER)[0]
	assert_false(world.climbing().is_ripe(plant, world), "there are no seeds yet")
	one.crop = 0.0
	one.state = Ant.State.FORAGING
	one.is_scouting = true
	one.entrance_id = 0
	one.search_left = 300.0
	world.go_out(one)
	one.position = plant.place + Vector2(2.0, 0.5)
	var was_up := false
	var drank_at := 0.0
	for i in range(60 * 20):
		world.tick(TickInput.away())
		was_up = was_up or one.plant_id == plant.id
		if one.has_drunk and drank_at == 0.0:
			drank_at = one.perch.z
		if one.scene_id == SceneSim.SceneId.NEST:
			break
	assert_true(was_up)
	assert_gt(drank_at, 0.5, "up there")
	assert_eq(one.scene_id, SceneSim.SceneId.NEST, "and it is home")
	assert_true(plant.nectar.count(1.0) < 5)


func test_a_leaf_that_is_gone_has_no_drop():
	var plant := _plant(Plant.Species.BLUEBERRY)
	_wait(32.0)
	var place := world.climbing().limbs_of(plant, world).nectaries[1]
	_at_drop(plant, 1)
	plant.cut[int(place.x)] = 0.0
	plant.cuts += 1
	assert_lt(world.climbing().limbs_of(plant, world).nectaries[1].x, 0.0)
	assert_ne(world.nectar().near(ant, world), 1)


func test_without_the_section_there_is_none():
	tuning.erase("nectar")
	_build()
	var plant := _plant(Plant.Species.SUNFLOWER)
	_wait(40.0)
	assert_false(world.nectar().has_some(plant))


func test_it_is_kept():
	var plant := _plant(Plant.Species.SUNFLOWER)
	_wait(20.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.plants.find(plant.id).nectar, plant.nectar)
	for i in range(100):
		world.tick(TickInput.new())
		again.tick(TickInput.new())
	assert_eq(again.surface.plants.find(plant.id).nectar, plant.nectar)
