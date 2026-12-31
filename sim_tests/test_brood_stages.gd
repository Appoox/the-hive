extends GutTest
# Eggs, larvae that nurses feed, and pupae (DESIGN.md §8.2), and ants that die of age (§7.7).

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
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1000.0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	colony = world.colony


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


# The one larva there is, so far grown, in its bed.
func _only(growth: float) -> Colony.Larva:
	while colony.larvae.size() > 1:
		colony.larvae.pop_back()
	var larva := colony.larvae[0]
	larva.growth = growth
	larva.fed_for = 0.0
	return larva


func test_an_egg_becomes_a_larva_and_a_pupa_and_then_an_ant():
	var larva := _only(0.0)
	assert_eq(colony.stage_of(larva), Colony.Stage.EGG)
	larva.growth = 300.0 * 0.26
	assert_eq(colony.stage_of(larva), Colony.Stage.LARVA)
	assert_almost_eq(colony.size_share(larva), Colony.EGG_GROWS, 0.05)
	larva.growth = 300.0 * 0.66
	assert_eq(colony.stage_of(larva), Colony.Stage.PUPA)
	assert_eq(colony.size_share(larva), 1.0)
	var ants := world.living_ants().size()
	_tick(300.0 * 0.34 + 1.0)
	assert_eq(world.living_ants().size(), ants + 1)


func test_eggs_and_pupae_need_no_food_and_larvae_do():
	for ant: Ant in world.living_ants():
		ant.caste = Ant.Caste.SOLDIER  # Nobody nurses.
	var larva := _only(10.0)
	_tick(20.0)
	assert_almost_eq(larva.growth, 30.0, 0.1)
	larva.growth = 100.0
	_tick(20.0)
	assert_almost_eq(larva.growth, 100.0, 0.1, "nobody feeds it")
	assert_almost_eq(larva.hunger, 20.0, 0.2)
	larva.growth = 200.0
	_tick(20.0)
	assert_almost_eq(larva.growth, 220.0, 0.1)
	assert_almost_eq(larva.hunger, 0.0, 0.2, "it gets over that")


func test_a_nurse_brings_a_crumb_and_keeps_what_is_left_for_others():
	var larva := _only(100.0)
	var food := colony.food
	var fed := -1.0
	var nurse: Ant = null
	for i in range(20 * 60):
		world.tick(TickInput.away())
		for event in world.drain_events():
			if event.type == SimEvent.Type.LARVA_FED:
				# She stands right there.
				nurse = SpatialIndex.nearest_of(nest.ants, event.position, 1.0, func(ant: Ant) -> bool: return ant.crop > 0.0)
		if nurse != null:
			fed = i / 20.0
			break
	assert_between(fed, 1.0, 40.0)
	assert_almost_eq(larva.fed_for, 45.0, 0.1)
	# It eats 5 in the 120 seconds that it is a larva, and the nurse what she has used up herself.
	assert_eq(food - colony.food, 10.0)
	assert_almost_eq(nurse.crop, 10.0 - 45.0 * 5.0 / 120.0 - fed * 0.02, 0.1)
	_tick(60.0)
	assert_lt(larva.hunger, 5.0, "and it is fed again")


func test_a_whole_brood_is_kept_fed():
	while colony.larvae.size() < 7:
		var larva := Colony.Larva.new(500 + colony.larvae.size())
		colony.larvae.append(larva)
		world.brood().put_to_bed(larva, colony, nest)
	for i in range(7):
		colony.larvae[i].growth = 76.0 + i
		colony.larvae[i].fed_for = 0.0
	var brood := colony.larvae.duplicate()
	_tick(115.0)
	for larva: Colony.Larva in brood:
		assert_gt(larva.growth, 76.0 + 85.0, "at least three quarters of the time")


func test_the_player_can_feed_them_too():
	var larva := _only(100.0)
	var ant := world.find_ant(world.possessed_id)
	world.movement().place(ant, nest.terrain, larva.place)
	ant.carried = Ant.Carried.FOOD
	ant.is_steered = true
	assert_eq(world.deed(), Handling.Deed.FEED_LARVAE)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_almost_eq(larva.fed_for, 45.0, 0.2)
	world.tick(TickInput.new())
	ant.carried = Ant.Carried.FOOD
	assert_ne(world.deed(), Handling.Deed.FEED_LARVAE, "it has had enough")


func test_nobody_nurses_while_there_is_alarm():
	_only(100.0)
	for i in range(20 * 10):
		world.alarm().raise(nest.ants[2], world)
		world.tick(TickInput.away())
		assert_false(nest.ants.any(func(ant: Ant) -> bool: return ant.state == Ant.State.NURSING and i > 40))


func test_one_that_starves_in_the_jaws_of_an_ant_is_not_carried_on():
	var larva := _only(100.0)
	var ant := nest.ants[2]
	world.brood().take(ant, larva)
	larva.hunger = 599.99
	_tick(0.1)
	assert_true(world.colony.larvae.is_empty())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_null(ant.larva)


# --- Old age ----------------------------------------------------------------------------------------

func test_an_ant_whose_larva_starves_in_its_jaws_goes_on_with_its_life():
	var larva := _only(100.0)
	var ant := nest.ants[2]
	world.brood().take(ant, larva)
	ant.state = Ant.State.CARRYING_BROOD
	larva.hunger = 1e6
	world.tick(TickInput.away())
	assert_true(colony.larvae.is_empty())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	_tick(1.0)
	assert_ne(ant.state, Ant.State.CARRYING_BROOD)


func test_ants_die_of_age_and_yours_does_not_while_you_steer_it():
	tuning["colony"]["life_min"] = 20.0
	tuning["colony"]["life_max"] = 30.0
	_build()
	for ant: Ant in world.living_ants():
		assert_between(ant.age_share(), World.FIRST_AGES.x, World.FIRST_AGES.y, "the first ones are no newborn any more")
		ant.age = 0.0
	for i in range(20 * 19):
		world.tick(TickInput.new())
	assert_eq(world.living_ants().size(), 8)
	for i in range(20 * 13):
		world.tick(TickInput.new())
	assert_eq(world.living_ants().filter(func(ant: Ant) -> bool: return ant.age > 30.0).size(), 1)
	assert_not_null(world.find_ant(world.possessed_id))
	assert_gt(nest.remains.size() + world.surface.remains.size(), 0)
