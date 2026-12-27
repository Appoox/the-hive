extends GutTest
# Cutting plants (sim/cutting.gd, DESIGN.md §10.11): half-moons out of leaves by an arc of the thumb, gnawing at stems until they fall, what
# comes down with them, sap, growing again, and workers that go on.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var cutting: Cutting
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
	for section: String in ["paving", "trees", "resin"]:
		tuning.erase(section)
	tuning["cutting"].merge({"arc_speed": 200.0, "half_moon": 0.4, "stem_strokes": 30.0, "leaves_back_in": 60.0, "wilts_in": 240.0, "root_costs": 0.42,
		"root_recovers": 0.12, "helpers": 0, "helper_strokes": 1.5, "sap": 3.0}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	cutting = world.cutting()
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


# A grown plant with the player's ant up on this limb of it, so far along.
func _up_on(species: Plant.Species, part: Limbs.Part, number: int, at: float, year := 1.2) -> Plant:
	world.daytime.days = floori(year)
	world.daytime.hour = fposmod(year, 1.0)
	world.seasons().year = year
	var plant := surface.plants.add(species, surface.entrances[0].place + Vector2(12.0, 8.0))
	plant.grown = 1.0
	plant.leaves = 1.0
	_put(plant, Limbs.id_of(part, number), at)
	return plant


func _put(plant: Plant, limb: int, at: float) -> void:
	ant.plant_id = plant.id
	ant.limb = limb
	ant.limb_at = at
	ant.limb_side = 1
	ant.fall_speed = 0.0
	ant.position = plant.place
	world.tick(TickInput.new())


# The thumb goes round, so many degrees at this speed, and then nothing for a while.
func _arc(degrees: float, speed := 180.0, rests := 1.0) -> void:
	for i in range(ceili(degrees / absf(speed) * 20.0)):
		var input := TickInput.new()
		input.arc = deg_to_rad(speed / 20.0)
		world.tick(input)
	for i in range(roundi(rests * 20.0)):
		world.tick(TickInput.new())


# Strokes until something gives way, and then until it lies there.
func _fell(plant: Plant, limb: int) -> int:
	var strokes := 0
	while not plant.cut.has(limb) and strokes < 200:
		_strokes(1)
		strokes += 1
		if cutting.is_falling(plant, limb):
			break
	for i in range(60):
		world.tick(TickInput.new())
	return strokes


func _strokes(count: int) -> void:
	for i in range(count):
		var input := TickInput.new()
		input.dig = true
		input.strokes = 1
		world.tick(input)


func _limbs(plant: Plant) -> Limbs:
	return world.climbing().limbs_of(plant, world)


# --- Leaves ---------------------------------------------------------------------------------------------------

func test_an_arc_cuts_a_half_moon_out_of_a_leaf():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_arc(60.0, 180.0, 0.0)
	assert_true(ant.is_slicing)
	assert_almost_eq(ant.limb_at, 0.5, 0.01, "it stays where it is")
	_arc(90.0)
	assert_false(ant.is_slicing)
	assert_eq(ant.carried, Ant.Carried.SNIPPET, "it has it in its jaws")
	assert_true(ant.snippet.is_half_moon)
	assert_eq(plant.bites[Limbs.id_of(Limbs.Part.LEAF, 3)].size(), 1)
	assert_eq(ant.plant_id, plant.id, "and still stands there")
	assert_almost_eq(plant.root, 1.0, 0.02, "that costs the plant hardly anything")


func test_the_ant_goes_after_a_fast_thumb_at_its_own_pace():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_arc(180.0, 900.0, 0.0)
	assert_true(ant.is_slicing)
	assert_true(plant.bites.is_empty(), "the thumb is round already, the ant is not")
	for i in range(20):
		world.tick(TickInput.new())
	assert_eq(plant.bites.size(), 1)


func test_it_turns_the_same_way_round_as_the_thumb():
	var ways := []
	_up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	for speed: float in [180.0, -180.0]:
		_arc(20.0, speed, 0.0)
		var before := Climbing.seen(ant.perch_ahead)
		_arc(30.0, speed, 0.0)
		ways.append(signf(before.cross(Climbing.seen(ant.perch_ahead))))
	assert_eq(ways, [1.0, -1.0], "and if the thumb turns back it begins anew")


func test_who_leaves_off_has_cut_nothing():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_arc(100.0, 180.0, 0.2)
	assert_true(ant.is_slicing, "the thumb may stop for a moment")
	for i in range(10):
		world.tick(TickInput.new())
	assert_false(ant.is_slicing)
	assert_true(plant.bites.is_empty())


func test_there_are_half_moons_along_both_edges_until_there_is_no_room():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	var id := Limbs.id_of(Limbs.Part.LEAF, 3)
	var count := 0
	while plant.bites.has(id) or count == 0:
		ant.carried = Ant.Carried.NOTHING
		_put(plant, id, 0.5)
		_arc(150.0)
		count += 1
		if count == 2:
			assert_eq(plant.bites[id].size(), 2)
			assert_ne(plant.bites[id][0].y, plant.bites[id][1].y, "the first two are opposite each other")
		if count > 12:
			break
	assert_between(count, 4, 8, "then the rest comes off right across")
	assert_false(ant.snippet.is_half_moon)
	assert_almost_eq(plant.cut[id], 0.5, 0.01)
	assert_gt(ant.snippet.moons.size(), 2)


func test_a_blade_of_grass_is_cut_right_across():
	var plant := _up_on(Plant.Species.GRASS, Limbs.Part.LEAF, 4, 0.5)
	_arc(150.0)
	assert_eq(ant.carried, Ant.Carried.SNIPPET)
	assert_false(ant.snippet.is_half_moon)
	assert_almost_eq(ant.snippet.from, 0.5, 0.01)
	var blade := _limbs(plant).find(Limbs.id_of(Limbs.Part.LEAF, 4))
	assert_almost_eq(blade.left, 0.5, 0.01)
	assert_eq(ant.plant_id, plant.id, "the ant is on what is left")


func test_the_piece_can_be_let_fall_and_taken_up_again():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 5, 0.5)
	_arc(150.0)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_SNIPPET)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.snippets.size(), 1)
	assert_lt(surface.snippets[0].place.distance_to(plant.place), 2.5)
	ant.plant_id = -1
	ant.position = surface.snippets[0].place
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.TAKE_SNIPPET)
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.SNIPPET)
	assert_true(surface.snippets.is_empty())


func test_whoever_the_player_leaves_lets_go_of_the_piece():
	_up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 5, 0.5)
	_arc(150.0)
	assert_eq(ant.carried, Ant.Carried.SNIPPET)
	for i in range(30):
		world.tick(TickInput.away())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.snippets.size(), 1)


func test_a_leaf_comes_again():
	var plant := _up_on(Plant.Species.GRASS, Limbs.Part.LEAF, 4, 0.4)
	_arc(150.0)
	assert_lt(_limbs(plant).find(Limbs.id_of(Limbs.Part.LEAF, 4)).left, 0.45)
	ant.plant_id = -1
	ant.position += Vector2(10.0, 0.0)
	for i in range(110 * 20):
		world.tick(TickInput.away())
	assert_true(plant.cut.is_empty())


func test_half_moons_fill_up_and_a_leaf_without_anything_left_grows_anew():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	var id := Limbs.id_of(Limbs.Part.LEAF, 3)
	_arc(150.0)
	var size: float = plant.bites[id][0].z
	var other := Limbs.id_of(Limbs.Part.LEAF, 4)
	plant.cut[other] = 0.0
	plant.regrows[other] = 60.0
	plant.cuts += 1
	ant.plant_id = -1
	ant.position += Vector2(10.0, 0.0)
	for i in range(75 * 20):
		world.tick(TickInput.away())
	assert_lt(plant.bites[id][0].z, size)
	assert_gt(plant.bites[id][0].z, 0.0)
	var young := _limbs(plant).find(other)
	assert_true(young.is_new)
	assert_between(young.left, 0.2, 0.6)
	for i in range(40 * 20):
		world.tick(TickInput.away())
	assert_true(plant.bites.is_empty())
	assert_true(plant.cut.is_empty())
	assert_true(plant.regrows.is_empty())


# --- Stems --------------------------------------------------------------------------------------------------------

func test_strokes_get_through_a_stem_and_the_plant_falls():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1, 1.8)
	plant.full = 10
	plant.seeds = 10
	plant.has_carried = true
	world.tick(TickInput.new())
	var before := _limbs(plant).all.size()
	_strokes(15)
	assert_almost_eq(plant.notches[0].y, 0.5, 0.05)
	assert_eq(_limbs(plant).all.size(), before, "it still stands")
	var leans: float = plant.tipped[0].w
	assert_gt(leans, 0.0, "but leans over")
	_strokes(10)
	assert_gt(plant.tipped[0].w, leans)
	assert_eq(_fell(plant, 0), 5)
	assert_true(plant.notches.is_empty())
	assert_true(plant.tipped.is_empty())
	assert_almost_eq(plant.cut[0], 0.1 + Cutting.JAWS_AHEAD / plant.height(), 0.01, "where its jaws were")
	assert_lt(_limbs(plant).all.size(), 4, "a stub is left")
	assert_eq(plant.seeds, 0)
	assert_eq(surface.loose_crumbs.size(), 10, "its seeds lie there")
	assert_gt(surface.snippets.size(), 5, "and its leaves")
	assert_eq(surface.obstacles.size(), 1, "and its stem, to climb over")
	assert_true(plant.is_dying, "it had only that one")
	assert_eq(ant.plant_id, plant.id, "the ant holds on to the stub")
	assert_almost_eq(ant.perch.z, 0.1 * plant.height(), 0.02, "where it was")
	var far := 0.0
	for crumb in surface.loose_crumbs:
		far = maxf(far, crumb.distance_to(plant.place))
	assert_gt(far, plant.height() * 0.6, "as far away as it was high")


func test_thin_things_take_fewer_strokes_and_wood_more():
	var limb := Limbs.Limb.new()
	limb.half_width = 0.15
	var sunflower := Plant.new(1, Plant.Species.SUNFLOWER, Vector2.ZERO)
	sunflower.grown = 1.0
	assert_almost_eq(cutting.strokes_for(limb, sunflower), 30.0, 0.1)
	var hazel := Plant.new(1, Plant.Species.HAZEL, Vector2.ZERO)
	hazel.grown = 1.0
	assert_gt(cutting.strokes_for(limb, hazel), 40.0)
	limb.half_width = 0.02
	assert_almost_eq(cutting.strokes_for(limb, sunflower), 3.0, 0.01)


func test_nobody_gnaws_through_a_leaf():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_strokes(20)
	assert_true(plant.notches.is_empty())


func test_sweet_sap_runs_out_of_it_until_it_is_drunk():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	_fell(plant, 0)
	var drops := surface.drops.filter(func(drop: SurfaceSim.FoodSource) -> bool: return drop.is_sap)
	assert_eq(drops.size(), 1)
	assert_eq(drops[0].crumbs, 3)
	drops[0].crumbs = 0
	for i in range(30):
		world.tick(TickInput.new())
	assert_eq(surface.drops.filter(func(drop: SurfaceSim.FoodSource) -> bool: return drop.is_sap).size(), 0)


func test_whoever_is_further_up_comes_down_with_it():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	var other: Ant = world.nest.ants[0]
	other.entrance_id = 0
	world.go_out(other)
	other.state = Ant.State.CLIMBING
	other.climbs_for = plant.id
	other.plant_id = plant.id
	other.limb = Limbs.id_of(Limbs.Part.LEAF, 5)
	other.limb_at = 0.5
	other.perch = Vector3(0.5, 0.0, 2.5)
	other.work_left = 60.0
	other.seed_wanted = -1
	plant.notches[0] = Vector4(0.1, 0.97, 1.0, 0.0)
	_strokes(1)
	assert_true(other.fall_speed > 0.0 or other.plant_id == -1)


func test_it_takes_a_moment_to_fall_and_comes_down_on_the_side_of_the_notch():
	for side: int in [1, -1]:
		_build()
		var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
		ant.limb_side = side
		plant.notches[0] = Vector4(0.1, 0.97, side, 0.0)
		_strokes(1)
		assert_true(cutting.is_falling(plant, 0))
		var ticks := 0
		var last := 0.0
		while cutting.is_falling(plant, 0) and ticks < 100:
			assert_gt(plant.tipped[0].w, last)
			last = plant.tipped[0].w
			world.tick(TickInput.new())
			ticks += 1
		assert_between(ticks / 20.0, 0.4, 1.4)
		var stem := surface.obstacles[0]
		assert_eq(signf(stem.to.x - plant.place.x), float(side))


func test_what_leans_over_takes_everybody_on_it_along():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 6, 0.5)
	var before := ant.perch
	plant.notches[0] = Vector4(0.1, 0.9, 1.0, 0.0)
	cutting._bend(plant, _limbs(plant).find(0), plant.notches[0])
	world.tick(TickInput.new())
	assert_gt(ant.perch.x, before.x + 0.3)
	assert_lt(ant.perch.z, before.z + 0.6)
	var stem := _limbs(plant).find(0)
	assert_eq(stem.points.size(), 3, "it has a kink")
	assert_almost_eq(stem.length(), Limbs.straight(plant, world).find(0).length(), 0.05)


func test_workers_leave_the_last_bites_to_you_and_then_the_wind_comes():
	tuning["cutting"]["helpers"] = 1
	tuning["cutting"]["helper_strokes"] = 8.0
	tuning["cutting"]["stands_for"] = 20.0
	_build()
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	_strokes(9)
	ant.plant_id = -1
	ant.position = plant.place + Vector2(-20.0, 0.0)
	_worker_near(plant)
	for i in range(20 * 20):
		world.tick(TickInput.away())
	assert_almost_eq(plant.notches[0].y, Cutting.NEARLY, 0.01, "it leans over and waits")
	assert_true(plant.cut.is_empty())
	for i in range(25 * 20):
		world.tick(TickInput.away())
	assert_true(plant.cut.has(0), "and then it falls by itself")


func test_a_stem_that_falls_on_the_worm_hurts_it_and_holds_it_down():
	for beside: float in [0.0, 6.0]:
		_build()
		var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
		world.raids().send(world, world._rng)
		var worm := world.raids().worm
		var health := worm.health
		worm.head.position = plant.place + Vector2(2.0, 1.5 + beside)
		worm.path = PackedVector2Array([plant.place + Vector2(2.0, 5.5 + beside), plant.place + Vector2(2.0, 1.5 + beside)])
		worm.path_scenes = PackedByteArray([1, 1])
		worm.path[1].y = plant.place.y - 1.5 + beside
		worm.head.position = worm.path[1]
		worm.state = Worm.State.SEARCHING
		plant.notches[0] = Vector4(0.1, 0.99, 1.0, 0.0)
		plant.tipped[0] = Vector4(0.1, 1.0, 0.0, 1.5)
		world.raids().worm.pinned_for = 0.0
		_strokes(1)
		for i in range(12):
			world.tick(TickInput.new())
		if beside > 0.0:
			assert_eq(worm.health, health, "it lies beside it")
			continue
		assert_almost_eq(worm.health, health - 30.0 * plant.stature(), 8.0)
		assert_gt(worm.pinned_for, 5.0)
		assert_eq(worm.pinned_by, surface.obstacles[0])
		var there := worm.head.position
		for i in range(60):
			world.tick(TickInput.new())
		assert_eq(worm.head.position, there, "it cannot get away")
		for i in range(20 * 8):
			world.tick(TickInput.new())
		assert_eq(worm.pinned_for <= 0.0 and worm.pinned_by == null, true)
		assert_ne(worm.head.position, there, "but not for ever")


func test_a_slight_notch_closes_again_and_a_deep_one_does_not():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	_strokes(2)
	assert_eq(Cutting.notch_to_go_on_with(plant), -1, "that may have been an accident")
	for i in range(100):
		world.tick(TickInput.new())
	assert_true(plant.notches.is_empty())
	_strokes(9)
	assert_eq(Cutting.notch_to_go_on_with(plant), 0)
	for i in range(200):
		world.tick(TickInput.new())
	assert_almost_eq(plant.notches[0].y, 0.3, 0.01)


func test_the_thumb_strokes_into_the_stem_and_not_into_a_leaf_or_a_stub():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	assert_almost_eq(cutting.way_to_gnaw(ant, world).angle_to(Vector2.LEFT), 0.0, 0.05)
	assert_false(cutting.can_slice(ant, world))
	_put(plant, Limbs.id_of(Limbs.Part.LEAF, 3), 0.5)
	assert_eq(cutting.way_to_gnaw(ant, world), Vector2.ZERO)
	assert_true(cutting.can_slice(ant, world))
	_put(plant, 0, 0.1)
	_fell(plant, 0)
	assert_eq(ant.plant_id, plant.id)
	assert_eq(cutting.way_to_gnaw(ant, world), Vector2.ZERO)


# --- The root -------------------------------------------------------------------------------------------------------

func test_a_bush_grows_again_in_spring_but_the_third_time_it_dies():
	var plant := surface.plants.add(Plant.Species.HAZEL, surface.entrances[0].place + Vector2(12.0, 8.0))
	plant.leaves = 1.0
	world.seasons().year = 1.2
	for time in range(3):
		plant.grown = 1.0
		assert_false(plant.is_dying, "before the %d. time" % (time + 1))
		var limbs := _limbs(plant)
		for limb in limbs.all.filter(func(one: Limbs.Limb) -> bool: return one.parent == -1):
			plant.notches[limb.id] = Vector4(0.05, 1.0, 1.0, 0.0)
			cutting._bend(plant, limb, plant.notches[limb.id])
			cutting._break_off(plant, limb, world)
		for i in range(50):
			cutting.update(world, 0.05)
		if time < 2:
			assert_false(plant.is_dying)
			cutting.wake(plant)
			assert_lt(plant.grown, 0.5, "it begins anew")
			assert_true(plant.cut.is_empty())
	assert_true(plant.is_dying)


func test_nothing_ripens_on_a_twig_that_is_gone():
	var plant := surface.plants.add(Plant.Species.HAZEL, surface.entrances[0].place + Vector2(12.0, 8.0))
	plant.grown = 1.0
	plant.leaves = 1.0
	world.seasons().year = 1.2
	for limb in _limbs(plant).all.filter(func(one: Limbs.Limb) -> bool: return one.part == Limbs.Part.TWIG and one.parent == -1):
		if limb.number % 2 == 0:
			plant.cut[limb.id] = 0.1
	plant.cuts += 1
	world.seasons().year = 1.6
	surface.plants._carry(plant, world, Rng.new(3))
	assert_gt(plant.full, 6)
	assert_between(plant.seeds, 1, plant.full - 1)
	assert_eq(plant.seeds, plant.hanging().size())
	var limbs := _limbs(plant)
	for i in plant.hanging():
		assert_true(limbs.is_near(limbs.fruits[i], 0.9), "nut %d hangs on something" % i)


func test_what_lies_about_rots_under_the_snow():
	var piece := Cutting.Snippet.new()
	cutting.let_fall(piece, surface.entrances[0].place, 1.0, world)
	assert_eq(surface.snippets.size(), 1)
	world.seasons().snow = 1.0
	cutting.update(world, 0.05)
	assert_true(surface.snippets.is_empty())


# --- Workers ----------------------------------------------------------------------------------------------------------

func test_a_worker_goes_on_where_you_have_begun():
	tuning["cutting"]["helpers"] = 1
	tuning["cutting"]["helper_strokes"] = 6.0
	_build()
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.STEM, 0, 0.1)
	_strokes(9)
	ant.plant_id = -1
	ant.position = plant.place + Vector2(-20.0, 0.0)
	var one := _worker_near(plant)
	var least := INF
	for i in range(25 * 20):
		world.tick(TickInput.away())
		if one.plant_id == plant.id and plant.notches[0].y > 0.4:
			least = minf(least, absf(one.perch.z + Cutting.JAWS_AHEAD - plant.notches[0].x * plant.height()))
	assert_almost_eq(plant.notches[0].y, Cutting.NEARLY, 0.01)
	assert_lt(least, 0.1, "it has its jaws in the notch")
	assert_eq(one.plant_id, -1)
	assert_ne(one.state, Ant.State.CLIMBING)


# A worker that is looking for food close to this plant.
func _worker_near(plant: Plant) -> Ant:
	var one: Ant = world.nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER)[0]
	one.state = Ant.State.FORAGING
	one.is_scouting = true
	one.entrance_id = 0
	one.search_left = 300.0
	world.go_out(one)
	one.position = plant.place + Vector2(2.5, 0.5)
	return one


# --- Everything else -----------------------------------------------------------------------------------------------------

func test_without_the_section_nobody_cuts():
	tuning.erase("cutting")
	_build()
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_arc(150.0)
	assert_true(plant.bites.is_empty())
	_put(plant, 0, 0.1)
	_strokes(40)
	assert_true(plant.cut.is_empty())


func test_it_is_kept():
	var plant := _up_on(Plant.Species.SUNFLOWER, Limbs.Part.LEAF, 3, 0.5)
	_arc(150.0)
	_put(plant, 0, 0.1)
	_strokes(10)
	var again := WorldState.give_back(WorldState.keep(world))
	var its: Plant = again.surface.plants.find(plant.id)
	assert_eq(its.bites.keys(), plant.bites.keys())
	assert_eq(its.notches[0], plant.notches[0])
	var there: Ant = again.find_ant(again.possessed_id)
	assert_eq(there.snippet.moon, ant.snippet.moon)
	for i in range(30):
		var input := TickInput.new()
		input.dig = true
		input.strokes = 1
		world.tick(input)
		again.tick(input)
		if i == 22:
			again = WorldState.give_back(WorldState.keep(again))  # In the middle of the fall.
			its = again.surface.plants.find(plant.id)
			assert_eq(again.cutting().falls.size(), 1)
	assert_eq(its.cut.get(0, 1.0), plant.cut.get(0, 1.0))
	assert_eq(again.surface.snippets.size(), surface.snippets.size())
