extends GutTest
# A game that begins with a young queen in the air (DESIGN.md §15.12): she chooses where to settle, brings a bit of the fungus along, and raises her first workers alone.

const TUNING_PATH := "res://data/tuning.json"
const Founder := preload("res://sim_tests/founder.gd")

var tuning: Dictionary
var kin: Kin
var land: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["sim"]["default_seed"] = 5
	tuning["worm"]["first_arrival"] = 1e9
	tuning["flight"]["bird_every"] = 1e9
	tuning["founding"].merge({"hunters": 0, "first_eggs_take": 6.0, "first_meals": 2, "meal_keeps": 8.0, "goes_without": 15.0, "first_pupae_take": 6.0}, true)


func _begin(ants := Choice.Ants.LEAF_CUTTERS) -> void:
	kin = Kin.begin_alone(tuning, Choice.with(ants))
	land = kin.worlds[0]


func _found() -> void:
	var founder := Founder.new(kin)
	founder.eggs = 3
	founder.lands_at = Vector2(45.0, 40.0)
	founder.run(200.0)


func test_she_comes_flying_over_the_edge_that_is_far_from_the_rivals():
	_begin()
	var queen := land.find_ant(land.possessed_id)
	assert_eq(queen.caste, Ant.Caste.WINGED)
	assert_eq(queen.altitude, Swarming.HIGH)
	assert_eq(queen.mated, 1.0)
	assert_eq(kin.worlds.size(), 1)
	assert_not_null(land.founding)
	var theirs := kin.rivals.world.surface.entrances[0].place
	assert_gt(queen.position.distance_to(theirs), 90.0)
	var before := queen.position
	for i in range(40):
		kin.tick(TickInput.new())
	assert_gt(queen.position.distance_to(before), 8.0, "she flies on by herself")
	assert_eq(land.living_ants(), [queen] as Array[Ant])


func test_she_does_not_fly_over_to_other_land():
	_begin()
	var queen := land.find_ant(land.possessed_id)
	for side: float in [1.0, -1.0]:
		for i in range(20 * 25):
			var input := TickInput.new()
			input.move = Vector2(side, 0.0)
			kin.tick(input)
			queen.wing_strength = 1.0
	assert_eq(kin.worlds.size(), 1)
	assert_between(queen.position.x, 0.0, land.surface.size.x)


func test_beside_the_rivals_there_is_no_place_for_a_nest():
	_begin()
	var theirs := kin.rivals.world.surface.entrances[0].place
	assert_false(Founding.has_room_for_nest(theirs + Vector2(8.0, 0.0), land.surface))


func test_leaf_cutters_plant_the_fungus_first_and_then_lay():
	_begin()
	var founder := Founder.new(kin)
	founder.eggs = 3
	founder.lands_at = Vector2(45.0, 40.0)
	founder.run(200.0)
	assert_null(land.founding, "it is a nest like any other now")
	var did := founder.did.map(func(line: String) -> String: return line.get_slice(" ", 0))
	assert_true("plants" in did)
	assert_lt(did.find("plants"), did.find("lays"))
	assert_true(land.nest.lives_on_fungus)
	assert_gt(land.nest.plots[0].tufts.size(), 5)
	assert_gt(land.nest.plots[0].room.y - land.nest.plots[0].room.x, land.nest.plots[0].tufts.size(), "and there is room for more")
	assert_eq(land.colony.food, 0.0)
	assert_eq(land.colony.meat, 0.0)
	var castes := land.living_ants().map(func(ant: Ant) -> Ant.Caste: return ant.caste)
	assert_true(Ant.Caste.GARDENER in castes)
	assert_true(Ant.Caste.WORKER in castes)
	assert_eq(land.find_ant(land.possessed_id).caste, Ant.Caste.WORKER)


func test_harvesters_have_no_garden_and_the_others_both():
	_begin(Choice.Ants.HARVESTERS)
	assert_false(land.founding.has_bit)
	_found()
	assert_null(land.founding)
	assert_true(land.nest.plots.is_empty())
	assert_gt(land.colony.food, 0.0)
	_begin(Choice.Ants.BOTH)
	_found()
	assert_null(land.founding)
	assert_eq(land.nest.plots.size(), 1)
	assert_gt(land.colony.food, 0.0)
	assert_gt(land.colony.meat, 0.0)
	assert_eq(land.nest.larders.size(), 1)
	assert_gt(absf(land.nest.larders[0].place.x - land.nest.plots[0].place.x), 1.5)
	assert_gt(Brood.room_in(land.nest), 5)


func test_the_colony_goes_on_from_there():
	_begin()
	_found()
	for i in range(20 * 60):
		kin.tick(TickInput.away())
	assert_gt(land.living_ants().size(), 1)
	assert_false(land.colony.is_queen_dead)
	assert_eq(kin.worlds.size(), 1)
	assert_eq(land.queens_from_day, 0.0)


func test_if_she_dies_there_is_nobody_left():
	_begin()
	var queen := land.find_ant(land.possessed_id)
	land.lose_young_queen(queen)
	for i in range(5):
		kin.tick(TickInput.new())
	assert_eq(land.queens_lost, 1)
	assert_not_null(land.founding)
	assert_null(land.find_ant(land.possessed_id))


func test_it_is_kept_in_the_middle_of_it():
	_begin()
	for i in range(100):
		kin.tick(TickInput.new())
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_true(again.retune(tuning))
	var queen := again.worlds[0].find_ant(again.worlds[0].possessed_id)
	assert_eq(queen.caste, Ant.Caste.WINGED)
	assert_true(again.worlds[0].founding.has_bit)
	assert_true(again.worlds[0].nest.plots.is_empty())
	assert_eq(again.worlds[0].choice.ants, Choice.Ants.LEAF_CUTTERS)
