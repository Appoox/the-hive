extends GutTest
# The queen when the player steers her (sim/queen.gd, DESIGN.md §7.2): going on as her and back, where she goes, laying eggs where the brood is to lie, and what
# becomes of her when the player leaves her.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var her: Queen


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 0, "starting_food": 3000}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["day"]["night_share"] = 0.0
	tuning["queen"].merge({"led_pace": 0.5, "moves_speed": 0.8}, true)
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	her = nest.queen


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.new())


func _go_on() -> void:
	var input := TickInput.new()
	input.go_on = true
	world.tick(input)
	world.tick(TickInput.new())


func _press() -> void:
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	world.tick(TickInput.new())


# On the floor of the chamber that is furthest from the brood.
func _lead_down() -> Vector2:
	var there := nest.nursery
	for chamber in nest.layout.chambers:
		if nest.floor_below(chamber.middle()).distance_to(nest.nursery) > there.distance_to(nest.nursery):
			there = nest.floor_below(chamber.middle())
	world.movement().place(her.walker, nest.terrain, there)
	her._follow_walker()
	return there


func test_the_button_leads_to_her_from_anywhere_in_the_nest_and_back():
	var ant := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	var other := world.other_to_go_on_as()
	assert_eq(other.caste, Ant.Caste.WINGED, "there is no soldier about")
	assert_eq(other.position, her.place)
	assert_null(her.walker, "only to ask changes nothing")
	var count := world.living_ants().size()
	_go_on()
	assert_true(her.is_led())
	assert_eq(world.possessed_id, her.ant_id)
	assert_eq(world.find_ant(world.possessed_id), her.walker)
	assert_false(ant.is_steered)
	assert_eq(world.living_ants().size(), count, "she is none of them")
	assert_false(her.is_founder)
	assert_ne(world.other_to_go_on_as().caste, Ant.Caste.WINGED)
	_go_on()
	assert_false(her.is_led())
	assert_eq(world.find_ant(world.possessed_id).caste, Ant.Caste.WORKER)


func test_the_way_back_leads_to_the_ant_that_you_were():
	var ant := world.find_ant(world.possessed_id)
	world.movement().place(ant, nest.terrain, nest.floor_below(nest.granary) - Vector2(0.0, 0.2))
	_go_on()
	for i in range(100):
		world.tick(TickInput.new())
	# Somebody else is right beside the queen, and nothing in her jaws.
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	world.movement().place(other, nest.terrain, her.place)
	other.carried = Ant.Carried.NOTHING
	assert_same(world.other_to_go_on_as(), ant)
	world.go_out(ant)
	assert_same(world.other_to_go_on_as(), ant, "wherever she is")
	_go_on()
	assert_eq(world.possessed_id, ant.id)
	_go_on()
	world._die(ant)
	assert_not_null(world.other_to_go_on_as())
	assert_ne(world.other_to_go_on_as(), ant)


func test_after_a_soldier_it_is_the_worker_nearest_to_that_one():
	var ant := world.find_ant(world.possessed_id)
	var soldier := world._add_colony_ant(Ant.Caste.SOLDIER, nest.granary)
	var others := nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)
	for one: Ant in others:
		world.movement().place(one, nest.terrain, her.place)
		one.carried = Ant.Carried.NOTHING
	for one: Ant in [ant, soldier]:
		world.movement().place(one, nest.terrain, nest.floor_below(nest.granary) - Vector2(0.0, 0.2))
	world.go_on_as(soldier)
	world.go_on_as(nest.queen.as_ant())
	world.tick(TickInput.new())
	assert_true(her.is_led())
	ant.carried = Ant.Carried.NOTHING
	assert_same(world.other_to_go_on_as(), ant, "she is where the soldier is, and all others are beside the queen")


func test_outside_there_is_no_way_to_her_but_on_foot():
	var ant := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	world.go_out(ant)
	assert_true(world.other_to_go_on_as() == null or world.other_to_go_on_as().caste != Ant.Caste.WINGED)


func test_she_goes_where_the_thumb_goes_but_slower_than_an_ant():
	_go_on()
	var at := her.place
	_tick(1.0, TickInput.new(Vector2.RIGHT))
	var gone := her.place.distance_to(at)
	assert_between(gone, 1.2, 3.2)
	assert_eq(her.side, 1.0)
	assert_eq(her.doing, Queen.Doing.MOVING)
	_tick(1.0)
	assert_almost_eq(her.place.distance_to(at), gone, 0.2, "and stands where it leaves her")


func test_she_digs_nothing_and_never_leaves_the_nest():
	_go_on()
	var entrance := nest.entrances[0]
	world.movement().place(her.walker, nest.terrain, Vector2(entrance.x + entrance.radius, 0.8))
	her._follow_walker()
	_tick(4.0, TickInput.new(Vector2.UP))
	assert_eq(her.walker.scene_id, nest.id)
	assert_eq(world.surface.ants.size(), 0)
	var changes := nest.terrain.cells_opened
	var input := TickInput.new(Vector2.ZERO, true, Vector2.DOWN)
	input.strokes = TickInput.STEADILY
	_tick(4.0, input)
	assert_eq(nest.terrain.cells_opened, changes)


func test_she_lays_only_when_the_button_is_touched():
	_go_on()
	her.eggs = 3
	world.colony.larvae.clear()
	_tick(20.0)
	assert_eq(world.colony.larvae.size(), 0)
	assert_eq(world.deed(), Handling.Deed.LAY_EGG)
	_press()
	assert_eq(world.colony.larvae.size(), 1)
	assert_eq(her.eggs, 2)
	assert_eq(her.doing, Queen.Doing.LAYING)
	assert_lt(world.colony.larvae[0].place.distance_to(her.tail()), 0.5)
	assert_false(world.colony.larvae[0].is_first, "that one the workers feed")
	her.eggs = 0
	_tick(3.0)
	assert_eq(world.deed(), Handling.Deed.NONE, "without an egg in her there is nothing to lay")


func test_three_eggs_in_another_chamber_bring_the_whole_brood_there():
	tuning["hoarding"]["tips_from"] = 3
	assert_gt(world.colony.larvae.size(), 0)
	_go_on()
	var there := _lead_down()
	her.eggs = 3
	var before := nest.nursery
	assert_gt(there.distance_to(before), 4.0)
	for i in range(3):
		_tick(3.0, TickInput.new(Vector2.RIGHT * (0.4 if i > 0 else 0.0)))
		assert_eq(world.deed(), Handling.Deed.LAY_EGG)
		_press()
		if i < 2:
			assert_eq(nest.nursery, before)
			assert_gt(world.colony.larvae[-1].yours_for, 0.0, "the workers leave it there")
	assert_almost_eq(nest.nursery.y, there.y, 1.0, "from now on this is where the brood lies")


func test_nurses_bring_her_food_wherever_she_is():
	_go_on()
	her.eggs = 0
	her.reserve = her.lasts * 0.2
	world.colony.meat = 20.0 * world.colony.food_per_crumb()
	world.foods().larder_of(nest).food = world.colony.meat
	for i in range(20 * 90):
		world.tick(TickInput.new())
		if her.eggs > 0:
			break
	assert_gt(her.eggs, 0, "she has eaten a piece of meat, and has eggs for that")
	assert_gt(her.reserve, her.lasts * 0.8)


func test_where_she_has_room_she_stays_when_the_player_leaves_her():
	_go_on()
	var there := _lead_down()
	her.moves_speed = 0.0
	_go_on()
	_tick(2.0)
	assert_null(her.walker)
	assert_almost_eq(her.place.distance_to(there), 0.0, 1.0)
	assert_almost_eq(her.home.y, there.y, 0.2, "this is her chamber now")


func test_left_in_a_shaft_she_goes_on_to_the_brood():
	_go_on()
	world.movement().place(her.walker, nest.terrain, Vector2(nest.entrances[0].x + nest.entrances[0].radius, 2.0))
	her._follow_walker()
	_go_on()
	_tick(1.0)
	assert_not_null(her.walker, "she cannot live there")
	_tick(60.0)
	assert_null(her.walker)
	assert_almost_eq(her.place.y, nest.floor_below(nest.nursery).y, 0.4)


func test_if_she_dies_the_player_goes_on_as_a_worker():
	_go_on()
	world.lose_queen()
	assert_true(world.colony.is_queen_dead)
	assert_null(her.walker)
	assert_eq(world.find_ant(world.possessed_id).caste, Ant.Caste.WORKER)
	_tick(1.0)
	assert_true(world.other_to_go_on_as() == null or world.other_to_go_on_as().caste != Ant.Caste.WINGED)


func test_it_goes_on_after_the_player_has_been_away_and_after_the_game_was_kept():
	_go_on()
	_lead_down()
	_tick(5.0, TickInput.away())
	assert_false(her.is_led())
	_tick(0.1)
	assert_true(her.is_led())
	assert_eq(world.possessed_id, her.ant_id)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.find_ant(again.possessed_id), again.nest.queen.walker)
	for i in range(40):
		again.tick(TickInput.new(Vector2.LEFT))
		world.tick(TickInput.new(Vector2.LEFT))
	assert_eq(again.nest.queen.place, her.place)
