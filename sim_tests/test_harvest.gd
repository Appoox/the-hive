extends GutTest
# Workers that cut leaves for the garden (DESIGN.md §8.11, §15.12). "As with food now": now and then somebody begins by herself, and a piece that is brought home sends others to the same plant.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 10, "starting_soldiers": 1, "starting_larvae": 0, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"] = {}
	tuning["weather"]["rain_every"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["surface"].merge({"stone_count": 0, "twig_count": 0}, true)
	for section: String in ["aphids", "nectar", "litter", "trees", "roof", "paving"]:
		tuning.erase(section)
	tuning["foods"].merge({"drop_count": 0, "insect_count": 0}, true)
	tuning["garden"]["mould_every"] = 1e9
	tuning["harvest"].merge({"cutters": 6, "per_plant": 3, "sees_leaves_from": 3.0, "goes_out": 0.0, "begins": 4.0, "cuts_in": 6.0, "sap_share": 0.4, "leaves_be": 0.45}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface
	surface.plants.all.clear()
	surface.plants._noted = -1
	for source in surface.sources:
		source.crumbs = 0  # There is nothing else to eat.
	ant = world.find_ant(world.possessed_id)


# A plant so far from the entrance, to the right.
func _plant(away: float, species := Plant.Species.STRAWBERRY) -> Plant:
	var plant := surface.plants.add(species, surface.entrances[0].place + Vector2(away, 0.0))
	plant.grown = 1.0
	return plant


# A worker outside who looks for food, beside this place.
func _looking(at: Vector2, is_scouting := false) -> Ant:
	var one: Ant = nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER and other != ant and other.state == Ant.State.IDLE)[0]
	one.state = Ant.State.FORAGING
	one.entrance_id = nest.entrances[0].id
	world.go_out(one)
	one.position = at
	one.is_scouting = is_scouting
	one.search_left = 60.0
	return one


func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		world.tick(TickInput.new())
	return INF


func test_she_climbs_cuts_a_half_moon_and_brings_it_to_the_garden():
	var plant := _plant(8.0)
	var one := _looking(plant.place + Vector2(-1.5, 0.0))
	assert_lt(_until(func() -> bool: return one.plant_id == plant.id, 8.0), INF, "up")
	assert_eq(one.errand, Climbing.Errand.LEAF)
	assert_lt(_until(func() -> bool: return one.is_slicing, 15.0), INF)
	assert_lt(_until(func() -> bool: return one.carried == Ant.Carried.SNIPPET, 15.0), INF)
	assert_true(one.snippet.is_half_moon)
	assert_eq(plant.bites.size(), 1)
	assert_almost_eq(one.crop, world.foods().full_crop(world.colony) * 0.4, 0.5, "and she has drunk sap")
	assert_lt(_until(func() -> bool: return one.plant_id < 0 and one.state == Ant.State.RETURNING, 15.0), INF)
	assert_lt(_until(func() -> bool: return one.scene_id == nest.id, 20.0), INF)
	assert_gt(surface.forage_scent.at(surface.entrances[0].place + Vector2(4.0, 0.0)), 0.0, "a trail leads there")
	var plot := nest.plots[0]
	assert_lt(_until(func() -> bool: return not plot.leaves.is_empty(), 40.0), INF)
	assert_eq(one.carried, Ant.Carried.NOTHING)
	assert_true(one.has_brought or one.crop > 0.0 or one.state == Ant.State.FORAGING)


func test_a_narrow_leaf_she_cuts_right_across():
	var plant := _plant(8.0, Plant.Species.DANDELION)
	var one := _looking(plant.place + Vector2(-1.5, 0.0))
	assert_lt(_until(func() -> bool: return one.carried == Ant.Carried.SNIPPET, 40.0), INF)
	assert_false(one.snippet.is_half_moon)
	assert_eq(plant.cut.size(), 1)
	assert_eq(plant.bites.size(), 0)


# As it was once in twelve hours of play: somebody else had cut the same leaf meanwhile, so nothing was left of it to stand on.
func test_where_nothing_is_left_of_the_leaf_she_falls_with_her_piece():
	var plant := _plant(8.0, Plant.Species.DANDELION)
	var one := _looking(plant.place + Vector2(-1.5, 0.0))
	assert_lt(_until(func() -> bool: return one.is_slicing, 40.0), INF)
	one.slice_side = 0
	one.slice_at = 0.06
	plant.cut[one.limb] = 0.5
	plant.cuts += 1
	assert_lt(_until(func() -> bool: return one.carried == Ant.Carried.SNIPPET, 20.0), INF)
	assert_gt(one.fall_speed, 0.0, "down it goes")
	assert_lt(_until(func() -> bool: return one.plant_id < 0, 10.0), INF)
	assert_eq(one.carried, Ant.Carried.SNIPPET)
	assert_lt(_until(func() -> bool: return one.state == Ant.State.RETURNING, 5.0), INF, "and home with it")


func test_others_follow_to_the_same_plant():
	tuning["harvest"]["begins"] = 0.0
	_build()
	var plant := _plant(9.0)
	var nearer := _plant(5.0)
	world.harvest().note(plant)  # Somebody has cut a piece off it.
	var one := _looking(nearer.place + Vector2(0.5, 1.0))
	var others: Array[Ant] = []
	for i in range(3):
		others.append(_looking(plant.place + Vector2.from_angle(i * 2.0) * 2.0))
	var went := {}
	for i in range(20 * 20):
		world.tick(TickInput.new())
		for other: Ant in others + [one]:
			if other.state == Ant.State.CLIMBING:
				went[other.climbs_for] = true
	assert_eq(went.keys(), [plant.id], "nobody begins at another one by herself, if that never happens")


func test_a_piece_that_you_bring_home_sends_others():
	tuning["harvest"]["begins"] = 0.0
	_build()
	var plant := _plant(9.0)
	world.go_out(ant)
	ant.position = plant.place + Vector2(-0.6, 0.0)
	ant.carried = Ant.Carried.SNIPPET
	ant.snippet = Cutting.Snippet.new()
	ant.snippet.is_half_moon = true
	ant.snippet.moon = Vector3(0.5, 1.0, 0.4)
	world.harvest().note(plant)
	for i in range(20 * 60):
		var input := TickInput.new()
		input.move = (surface.entrances[0].place - ant.position).normalized()
		# Below she finds the garden by herself.
		world.tick(input if ant.scene_id == surface.id else TickInput.away())
		if not nest.plots[0].leaves.is_empty():
			break
	assert_eq(nest.plots[0].leaves.size(), 1)
	var cut := 0
	for i in range(20 * 120):
		world.tick(TickInput.new())
		for event in world.drain_events():
			cut += 1 if event.type == SimEvent.Type.LEAF_CUT and event.subject_id != ant.id else 0
	assert_gte(cut, 2, "%d pieces" % cut)
	assert_true(surface.plants.find(plant.id).cuts >= cut)


func test_no_more_than_so_many_on_one_plant():
	var plant := _plant(9.0, Plant.Species.SUNFLOWER)
	for i in range(6):
		_looking(plant.place + Vector2.from_angle(i) * 1.8)
	var most := 0
	for i in range(20 * 12):
		world.tick(TickInput.new())
		most = maxi(most, surface.ants.filter(func(one: Ant) -> bool: return one.state == Ant.State.CLIMBING and one.climbs_for == plant.id).size())
	assert_eq(most, 3)


func test_nobody_goes_when_the_garden_is_full_or_in_winter():
	var plant := _plant(8.0)
	var plot := nest.plots[0]
	for number in range(plot.room.x, plot.room.y + 1):
		world.garden()._tuft_at(plot, number, nest).pulp = 1.5
	assert_eq(world.garden().leaves_wanted(nest), 0)
	var one := _looking(plant.place + Vector2(-1.5, 0.0))
	_until(func() -> bool: return false, 6.0)
	assert_ne(one.state, Ant.State.CLIMBING)


func test_a_weak_plant_is_left_alone():
	var plant := _plant(8.0)
	assert_true(world.harvest().has_leaves(plant))
	plant.root = 0.4
	assert_false(world.harvest().has_leaves(plant))
	plant.root = 1.0
	plant.withered = 0.8
	assert_false(world.harvest().has_leaves(plant))
	plant.withered = 0.0
	plant.grown = 0.1
	assert_false(world.harvest().has_leaves(plant), "nor one that is too small to carry anybody")


func test_they_never_cut_one_to_death():
	tuning["cutting"]["leaves_back_in"] = 5.0
	tuning["garden"].merge({"bits_per_leaf": 0.01, "bit_grows_in": 0.01, "chew_time": 0.1}, true)  # It is never enough.
	_build()
	var plant := _plant(6.0)
	for i in range(4):
		_looking(plant.place + Vector2.from_angle(i) * 1.5)
	for i in range(20 * 420):
		world.tick(TickInput.new())
		for one in surface.ants:
			one.search_left = 60.0
	assert_false(plant.is_dying)
	assert_between(plant.root, 0.38, 0.9)


func test_pieces_that_lie_about_are_brought_home():
	var piece := Cutting.Snippet.new()
	piece.is_half_moon = true
	piece.part = Limbs.Part.LEAF
	piece.moon = Vector3(0.5, 1.0, 0.4)
	var there := surface.entrances[0].place + Vector2(6.0, 0.0)
	world.cutting().let_fall(piece, there, 0.0, world)
	var one := _looking(there + Vector2(-0.5, 0.0))
	assert_lt(_until(func() -> bool: return one.carried == Ant.Carried.SNIPPET, 5.0), INF)
	assert_eq(one.state, Ant.State.RETURNING)
	var wilted := Cutting.Snippet.new()
	wilted.part = Limbs.Part.LEAF
	world.cutting().let_fall(wilted, there + Vector2(0.0, 5.0), 0.0, world)
	wilted.age = 1e4
	var other := _looking(there + Vector2(0.0, 4.6))
	_until(func() -> bool: return false, 3.0)
	assert_eq(other.carried, Ant.Carried.NOTHING)


func test_whoever_you_leave_with_a_leaf_takes_it_home():
	_plant(8.0)
	world.go_out(ant)
	ant.position = surface.entrances[0].place + Vector2(5.0, 0.0)
	ant.carried = Ant.Carried.SNIPPET
	ant.snippet = Cutting.Snippet.new()
	world.tick(TickInput.new())  # You steer it.
	for i in range(40):
		world.tick(TickInput.away())
	assert_eq(ant.carried, Ant.Carried.SNIPPET)
	assert_true(ant.state in [Ant.State.RETURNING, Ant.State.GARDENING])


func test_without_a_garden_the_leaf_crumbles_but_what_she_has_drunk_she_brings_home():
	var one: Ant = nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER and other != ant and other.state == Ant.State.IDLE)[0]
	nest.plots.clear()
	one.state = Ant.State.RETURNING
	one.carried = Ant.Carried.SNIPPET
	one.snippet = Cutting.Snippet.new()
	world.foods().sip(one, world.colony, 0.4)
	world.tick(TickInput.new())
	assert_eq(one.carried, Ant.Carried.NOTHING)
	assert_null(one.snippet)
	assert_false(one.has_drunk)
	assert_true(one.has_brought, "the others can come for it")


func test_idle_ones_go_out_when_the_garden_is_empty():
	tuning["harvest"]["goes_out"] = 0.5
	_build()
	_plant(8.0)
	_until(func() -> bool: return false, 60.0)
	assert_gt(nest.calls_for_leaves, 0.1)
	assert_gt(surface.ants.size() + nest.ants.filter(func(one: Ant) -> bool: return one.carried == Ant.Carried.SNIPPET).size(), 0)


func test_without_the_section_nobody_cuts():
	tuning.erase("harvest")
	_build()
	var plant := _plant(8.0)
	world.harvest().note(plant)
	var one := _looking(plant.place + Vector2(-1.5, 0.0))
	_until(func() -> bool: return false, 5.0)
	assert_ne(one.state, Ant.State.CLIMBING)


func test_it_refuses_bad_numbers():
	tuning["harvest"]["cuts_in"] = 0.0
	assert_false(Harvest.is_tuning_valid(tuning["harvest"]))
	assert_push_error("cuts_in")
