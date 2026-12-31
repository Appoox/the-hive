extends GutTest
# Ants up on plants (sim/climbing.gd, sim/limbs.gd, DESIGN.md §10.10): up the stem, out onto the leaves, on top and below, and for ripe seeds.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var climbing: Climbing
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	for section: String in ["paving", "litter", "trees", "resin", "nectar", "aphids"]:
		tuning.erase(section)
	tuning["climbing"].merge({"pace": 0.5, "goes_round_in": 0.2, "fruit_reach": 0.75, "fetchers": 2, "sees_seeds_from": 3.0, "lets_fall": 0.0}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	climbing = world.climbing()
	surface.obstacles.clear()
	surface._note_all_tiles()
	surface.plants.all.clear()
	surface.plants._noted = -1
	for source in surface.sources:
		source.crumbs = 0
	surface.insects.clear()
	surface.drops.clear()
	ant = world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)


# A grown plant, and the player's ant right in front of it, south of it.
func _before(species: Plant.Species, year := 1.2, from := Vector2(0.0, 1.2)) -> Plant:
	world.daytime.days = floori(year)
	world.daytime.hour = fposmod(year, 1.0)
	world.seasons().year = year
	var plant := surface.plants.add(species, surface.entrances[0].place + Vector2(12.0, 8.0))
	plant.grown = 1.0
	ant.position = plant.place + from
	ant.bearing = (-from).angle()
	ant.wanted_bearing = ant.bearing
	return plant


func _pull(way: Vector2, seconds: float) -> void:
	var input := TickInput.new()
	input.move = way
	for i in range(roundi(seconds * 20)):
		world.tick(input)


func _rest() -> void:
	world.tick(TickInput.new())


func _part() -> int:
	return floori(ant.limb / 1000.0)


# --- Limbs ---------------------------------------------------------------------------------------------------

func test_every_limb_leads_down_to_the_ground():
	for species in range(12):
		for year: float in [0.6, 1.2, 1.9]:
			var plant := Plant.new(species * 7 + 3, species, Vector2.ZERO)
			plant.grown = 1.0
			plant.full = 12
			plant.seeds = 12
			var limbs := Limbs.of(plant, year, 2.0)
			assert_gt(limbs.all.size(), 3, str(species))
			for limb in limbs.all:
				assert_true(limb.points[0].z < 0.4 or limb.parent != -1, "%d %.1f: %d hangs in the air" % [species, year, limb.id])
				if limb.parent == -1:
					continue
				var parent := limbs.find(limb.parent)
				assert_not_null(parent)
				assert_lt(parent.point_at(limb.at).distance_to(limb.point_at(limb.joins_at)), 0.15, "%d %.1f: %d grows out of its parent" % [species, year, limb.id])


func test_they_are_always_the_same_and_a_seed_that_is_picked_is_gone():
	var plant := Plant.new(5, Plant.Species.HAZEL, Vector2.ZERO)
	plant.grown = 1.0
	plant.full = 6
	plant.seeds = 6
	assert_eq(Limbs.of(plant, 1.9, 2.0).fruits, Limbs.of(plant, 1.9, 2.0).fruits)
	Climbing.take_off(plant, 2)
	assert_eq(plant.seeds, 5)
	assert_eq(Array(plant.hanging()), [0, 1, 3, 4, 5])
	plant.seeds -= 1
	assert_eq(Array(plant.hanging()), [0, 1, 3, 4], "those that fall are the last")


func test_every_seed_hangs_where_somebody_can_get_at_it():
	for species in range(12):
		var plant := Plant.new(species * 5 + 2, species, Vector2.ZERO)
		if plant.crumb() < 0:
			continue
		plant.grown = 1.0
		plant.full = 14
		plant.seeds = 14
		plant.has_carried = true
		var limbs := Limbs.of(plant, 1.9, surface.plants.widest / 2.0)
		if limbs.fruits.is_empty():
			assert_true(limbs.of_part(Limbs.Part.EAR).any(func(ear: Limbs.Limb) -> bool: return not ear.is_empty), "species %d has ears" % species)
			continue
		assert_eq(limbs.fruits.size(), 14)
		for fruit in limbs.fruits:
			var nearest := INF
			for limb in limbs.all:
				for i in range(11):
					nearest = minf(nearest, limb.point_at(i / 10.0).distance_to(fruit))
			assert_lt(nearest, climbing.fruit_reach, "species %d" % species)


# --- Up and down ------------------------------------------------------------------------------------------------

func test_walking_up_to_a_stem_leads_up_the_plant():
	var plant := _before(Plant.Species.SUNFLOWER)
	_pull(Vector2.UP, 1.0)
	assert_eq(ant.plant_id, plant.id)
	assert_eq(_part(), Limbs.Part.STEM)
	assert_gt(ant.perch.z, 0.2)
	var before := ant.perch.z
	_pull(Vector2.UP, 0.6)
	assert_gt(ant.perch.z, before + 0.4)
	assert_almost_eq(ant.position.distance_to(plant.place), 0.15, 0.1, "seen from above it stays where the stem is")


func test_walking_past_does_not():
	_before(Plant.Species.SUNFLOWER, 1.2, Vector2(0.45, 1.2))
	_pull(Vector2.UP, 1.5)
	assert_eq(ant.plant_id, -1)


func test_one_that_has_only_just_come_up_carries_nobody():
	var plant := _before(Plant.Species.SUNFLOWER)
	plant.grown = 0.2
	_pull(Vector2.UP, 1.0)
	assert_eq(ant.plant_id, -1)


func test_down_the_stem_and_off_again():
	_before(Plant.Species.SUNFLOWER)
	_pull(Vector2.UP, 1.4)
	_rest()
	_pull(Vector2.DOWN, 2.0)
	assert_eq(ant.plant_id, -1)
	assert_gt(ant.position.y, surface.plants.all[0].place.y + 0.5, "to the side that the thumb points to")


func test_from_behind_the_drag_that_led_there_leads_up_until_it_turns():
	_before(Plant.Species.SUNFLOWER, 1.2, Vector2(0.0, -1.2))
	_pull(Vector2.DOWN, 1.6)
	assert_ne(ant.plant_id, -1)
	assert_gt(ant.perch.z, 0.4)
	_rest()
	_pull(Vector2.DOWN, 2.0)
	assert_eq(ant.plant_id, -1)


func test_every_plant_can_be_climbed():
	for species in range(12):
		_build()
		var plant := _before(species)
		_pull(Vector2.UP, 1.5)
		assert_eq(ant.plant_id, plant.id, "species %d" % species)
		_pull(Vector2.UP, 2.5)
		assert_gt(ant.perch.z, 0.15, "species %d" % species)


# --- Leaves ------------------------------------------------------------------------------------------------------

# Climbs until a leaf of the sunflower that points well to one side is right there. Returns it, or null.
func _beside_leaf(plant: Plant) -> Limbs.Limb:
	var limbs := climbing.limbs_of(plant, world)
	var found: Limbs.Limb = null
	for leaf in limbs.of_part(Limbs.Part.LEAF):
		if absf(leaf.way_at(0.5).x) > 0.8 and leaf.at > 0.2 and (found == null or leaf.at < found.at):
			found = leaf
	assert_not_null(found)
	_pull(Vector2.UP, 0.8)
	ant.limb = Limbs.id_of(Limbs.Part.STEM, 0)
	ant.limb_at = found.at
	ant.keeps_to_it = 0.0
	_rest()
	return found


func test_a_drag_to_the_side_leads_out_onto_a_leaf_and_back():
	var plant := _before(Plant.Species.SUNFLOWER)
	var leaf := _beside_leaf(plant)
	var side := signf(leaf.way_at(0.5).x)
	_pull(Vector2(side, 0.0), 0.7)
	assert_eq(_part(), Limbs.Part.LEAF)
	assert_eq(ant.limb_side, 1, "on top of it")
	assert_gt(ant.perch_up.z, 0.5)
	assert_gt(ant.perch.x * side, 0.5)
	_pull(Vector2(-side, 0.0), 1.2)
	assert_eq(_part(), Limbs.Part.STEM, "where the leaf ends it steps over to the stem")


func test_pushed_against_a_leaf_it_goes_round_to_the_other_side():
	var plant := _before(Plant.Species.SUNFLOWER)
	var leaf := _beside_leaf(plant)
	_pull(Vector2(signf(leaf.way_at(0.5).x), 0.0), 0.8)
	assert_eq(_part(), Limbs.Part.LEAF)
	ant.limb_at = 0.6
	_rest()
	var before := ant.limb_at
	_pull(Vector2.DOWN, 0.3)
	assert_eq(ant.limb_side, -1, "now it hangs below")
	assert_lt(ant.perch_up.z, -0.5)
	assert_almost_eq(ant.limb_at, before, 0.12)
	_rest()
	_pull(Vector2.UP, 0.3)
	assert_eq(ant.limb_side, 1, "and up again")


func test_pulled_down_for_longer_it_lets_go_and_falls():
	var plant := _before(Plant.Species.SUNFLOWER)
	var leaf := _beside_leaf(plant)
	_pull(Vector2(signf(leaf.way_at(0.5).x), 0.0), 0.8)
	ant.limb_at = 0.6
	_rest()
	var above := ant.position
	_pull(Vector2.DOWN, 0.3)
	assert_eq(ant.limb_side, -1, "first it goes round")
	_pull(Vector2.DOWN, 0.3)
	assert_gt(ant.fall_speed, 0.0, "then it lets go")
	_pull(Vector2.DOWN, 0.6)
	assert_eq(ant.plant_id, -1)
	assert_almost_eq(ant.position.x, above.x, 0.5, "and lands right below")


func test_wherever_it_is_pulling_down_gets_it_to_the_ground():
	for species in range(12):
		_build()
		var plant := _before(species)
		plant.leaves = 1.0
		_pull(Vector2.UP, 0.8)
		var all := climbing.limbs_of(plant, world).all
		for i in range(0, all.size(), 3):
			for side: int in [1, -1]:
				ant.plant_id = plant.id
				ant.limb = all[i].id
				ant.limb_at = 0.7
				ant.limb_side = side
				ant.drag_on = Vector2.ZERO
				var ticks := 0
				while ant.plant_id != -1 and ticks < 120:
					_pull(Vector2.DOWN, 0.05)
					ticks += 1
				assert_eq(ant.plant_id, -1, "species %d, limb %d, side %d" % [species, all[i].id, side])


func test_up_onto_the_blossom_from_below():
	var plant := _before(Plant.Species.SUNFLOWER, 1.3)
	_pull(Vector2.UP, 0.8)
	ant.limb_at = 0.97
	_pull(Vector2.UP, 0.4)
	_rest()
	_pull(Vector2.RIGHT, 0.5)
	assert_eq(_part(), Limbs.Part.HEAD)
	assert_eq(ant.limb_side, -1, "its stalk is below")
	ant.limb_at = 0.9
	_rest()
	_pull(Vector2.UP, 0.4)
	assert_eq(ant.limb_side, 1)
	assert_gt(ant.perch.z, plant.height() * 0.9)


func test_when_its_leaf_comes_down_so_does_the_ant():
	var plant := _before(Plant.Species.HAZEL)
	_pull(Vector2.UP, 1.0)
	var leaf := climbing.limbs_of(plant, world).of_part(Limbs.Part.LEAF)[4]
	ant.limb = leaf.id
	ant.limb_at = 0.5
	_rest()
	assert_eq(ant.plant_id, plant.id)
	plant.leaves = 0.0
	_rest()
	assert_gt(ant.fall_speed, 0.0)
	var highest := ant.perch.z
	_pull(Vector2.UP, 0.1)
	assert_lt(ant.perch.z, highest, "whatever the thumb does")
	_pull(Vector2.ZERO, 1.0)
	assert_eq(ant.plant_id, -1)
	assert_eq(ant.fall_speed, 0.0)
	assert_lt(ant.position.distance_to(plant.place), 4.0)


# --- Seeds -------------------------------------------------------------------------------------------------------

func _ripe(species: Plant.Species) -> Plant:
	var plant := _before(species, 1.8)
	plant.full = 10
	plant.seeds = 10
	plant.has_carried = true
	return plant


func test_yours_picks_a_seed_and_lets_it_fall_or_carries_it_down():
	var plant := _ripe(Plant.Species.HAZEL)
	_pull(Vector2.UP, 0.4)
	assert_ne(ant.plant_id, -1)
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.NONE, "too low")
	var limbs := climbing.limbs_of(plant, world)
	var leaf: Limbs.Limb = null
	for one in limbs.all:
		if one.point_at(1.0).distance_to(limbs.fruits[3]) < 0.6:
			leaf = one
	assert_not_null(leaf)
	ant.limb = leaf.id
	ant.limb_at = 1.0
	_rest()
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.TAKE_FOOD)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(ant.load_kind, Crumb.Kind.NUT)
	assert_eq(plant.seeds, 9)
	_rest()
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.PUT_DOWN_FOOD)
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.loose_crumbs.size(), 1, "it lies below")
	var fell := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.SEED_FELL)
	assert_eq(fell.size(), 1)
	assert_eq(fell[0].position, surface.loose_crumbs[0])
	assert_almost_eq(fell[0].subject_id / 100.0, ant.perch.z, 0.02, "from as high up as the ant is")


# A worker outside that looks for food.
func _worker(place: Vector2) -> Ant:
	var one: Ant = world.nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER)[0]
	one.state = Ant.State.FORAGING
	one.is_scouting = true
	one.entrance_id = 0
	world.go_out(one)
	one.position = place
	one.search_left = 300.0
	return one


func test_a_worker_climbs_for_a_ripe_seed_by_itself():
	for species: Plant.Species in [Plant.Species.SUNFLOWER, Plant.Species.WHEAT, Plant.Species.RASPBERRY, Plant.Species.STRAWBERRY]:
		_build()
		var plant := _ripe(species)
		ant.position = plant.place + Vector2(-20.0, 0.0)
		var one := _worker(plant.place + Vector2(2.5, 0.5))
		var highest := 0.0
		for i in range(60 * 20):
			world.tick(TickInput.away())
			highest = maxf(highest, one.perch.z if one.plant_id >= 0 else 0.0)
			if one.state == Ant.State.RETURNING:
				break
		assert_eq(one.carried, Ant.Carried.FOOD, "species %d" % species)
		assert_eq(one.load_kind, plant.crumb())
		assert_eq(one.plant_id, -1, "it is down again")
		assert_eq(plant.seeds, 9)
		assert_gt(highest, plant.height() * 0.2)


func test_some_let_a_few_fall_for_those_below():
	tuning["climbing"]["lets_fall"] = 1.0
	_build()
	var plant := _ripe(Plant.Species.SUNFLOWER)
	ant.position = plant.place + Vector2(-20.0, 0.0)
	var one := _worker(plant.place + Vector2(2.5, 0.5))
	for i in range(60 * 20):
		world.tick(TickInput.away())
		if one.state == Ant.State.RETURNING:
			break
	assert_eq(one.carried, Ant.Carried.FOOD)
	assert_lt(plant.seeds, 9)


func test_nobody_climbs_for_what_is_not_ripe():
	var plant := _before(Plant.Species.SUNFLOWER, 1.2)
	plant.full = 10
	plant.seeds = 10
	ant.position = plant.place + Vector2(-20.0, 0.0)
	var one := _worker(plant.place + Vector2(1.5, 0.5))
	for i in range(100):
		world.tick(TickInput.away())
	assert_ne(one.state, Ant.State.CLIMBING)


func test_a_worker_lets_go_when_there_is_something_more_urgent():
	var plant := _ripe(Plant.Species.SUNFLOWER)
	ant.position = plant.place + Vector2(-20.0, 0.0)
	var one := _worker(plant.place + Vector2(2.0, 0.5))
	for i in range(30 * 20):
		world.tick(TickInput.away())
		if one.plant_id >= 0 and one.perch.z > 1.5:
			break
	assert_gt(one.perch.z, 1.5)
	one.state = Ant.State.IDLE
	for i in range(20):
		world.tick(TickInput.away())
	assert_eq(one.plant_id, -1)
	assert_lt(one.position.distance_to(plant.place), 6.0)


# --- Everything else ------------------------------------------------------------------------------------------------

func test_whoever_is_let_go_of_up_there_climbs_down_and_goes_on():
	for burden: Ant.Carried in [Ant.Carried.NOTHING, Ant.Carried.FOOD, Ant.Carried.PEBBLE]:
		_build()
		_before(Plant.Species.SUNFLOWER)
		_pull(Vector2.UP, 2.0)
		assert_ne(ant.plant_id, -1)
		ant.carried = burden
		for i in range(20 * 20):
			world.tick(TickInput.away())
			if ant.plant_id == -1:
				break
		assert_eq(ant.plant_id, -1)
		var goes_on := {Ant.Carried.NOTHING: Ant.State.FORAGING, Ant.Carried.FOOD: Ant.State.RETURNING, Ant.Carried.PEBBLE: Ant.State.PAVING}
		assert_eq(ant.state, goes_on[burden], "with %d" % burden)


func test_the_worm_does_not_get_at_anybody_up_there():
	var plant := _before(Plant.Species.SUNFLOWER)
	_pull(Vector2.UP, 1.2)
	world.raids().send(world, world._rng)
	var worm := world.raids().worm
	worm.state = Worm.State.HUNTING
	worm.head.scene_id = SceneSim.SceneId.SURFACE
	worm.head.position = plant.place + Vector2(0.6, 0.0)
	worm.bite_rest = 0.0
	world.raids()._snap(world)
	assert_true(ant in surface.ants)


func test_without_the_section_nobody_climbs():
	tuning.erase("climbing")
	_build()
	_before(Plant.Species.SUNFLOWER)
	_pull(Vector2.UP, 1.5)
	assert_eq(ant.plant_id, -1)


func test_it_is_kept():
	_before(Plant.Species.SUNFLOWER)
	_pull(Vector2.UP, 1.5)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.find_ant(again.possessed_id).plant_id, ant.plant_id)
	var input := TickInput.new()
	input.move = Vector2.UP
	for i in range(40):
		world.tick(input)
		again.tick(input)
	assert_eq(again.find_ant(again.possessed_id).perch, ant.perch)
