extends GutTest
# A queen who follows the brood into another chamber (sim/queen.gd, DESIGN.md §7.2).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# On the floor of the top chamber of the hand-made nest. The queen lives in the third.
const TOP := Vector2(34.0, 5.0)

var tuning: Dictionary
var world: World
var nest: NestSim
var queen: Queen


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 900, "starting_larvae": 0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["queen"]["moves_speed"] = 0.8
	tuning.erase("roof")
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	queen = nest.queen
	for ant in nest.ants:
		ant.reserve = ant.full_reserve


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


# So many larvae in the top chamber, which is the nursery now, and so many where the queen lives.
func _brood(above: int, below: int) -> void:
	var under := nest.nursery
	nest.is_nursery_yours = true
	world.brood()._move_nursery(nest.floor_below(TOP) - Vector2(0.0, 0.4), world)
	for i in range(above + below):
		var larva := Colony.Larva.new(900 + i)
		larva.growth = 60.0
		larva.fed_for = 1e6
		larva.grows_for = 0.0
		world.colony.larvae.append(larva)
		if i < above:
			world.brood().put_to_bed(larva, world.colony, nest)
		else:
			larva.place = nest.floor_below(under + Vector2(0.3 * i, 0.0))
			larva.yours_for = 1e6  # Nobody carries it up.


func test_she_goes_to_where_most_of_the_brood_lies():
	_brood(5, 1)
	var before := queen.place
	_tick(6.0)
	assert_eq(queen.doing, Queen.Doing.MOVING)
	assert_ne(queen.place, before)
	assert_gt(queen.retinue.size(), 0, "with some workers around her")
	var leaned := 0.0
	var longest := 0.0
	var last := queen.place
	var after := 6.0
	while queen.walker != null and after < 120.0:
		_tick(0.05)
		after += 0.05
		leaned = maxf(leaned, absf(wrapf(queen.leans, -PI, PI)))
		longest = maxf(longest, queen.place.distance_to(last))
		last = queen.place
	assert_null(queen.walker, "she is there after %.0f seconds" % after)
	assert_gt(leaned, 1.0, "she has climbed the shaft")
	assert_lt(longest, 0.4, "without a jump")
	assert_almost_eq(queen.place.y, nest.floor_below(TOP).y, 0.1)
	assert_almost_eq(queen.home.y, queen.place.y, 0.01, "and that is her chamber now")
	assert_between(queen.home.x, queen.left, queen.right)
	assert_eq(queen.leans, 0.0)
	assert_true(nest.ants.all(func(ant: Ant) -> bool: return ant.state != Ant.State.ESCORTING), "the others have something else to do again")
	_tick(30.0)
	assert_almost_eq(queen.place.y, nest.floor_below(TOP).y, 0.1, "and there she stays")


func test_not_while_most_of_it_is_still_with_her():
	_brood(2, 4)
	_tick(10.0)
	assert_null(queen.walker)
	assert_almost_eq(queen.place.y, 14.0, 0.2)


func test_nor_while_there_is_alarm_or_when_she_never_does():
	_brood(5, 0)
	nest.is_alarmed = true
	assert_false(queen._wants_to_move(world))
	nest.is_alarmed = false
	assert_true(queen._wants_to_move(world))
	tuning["queen"]["moves_speed"] = 0.0
	_build()
	_brood(5, 0)
	_tick(10.0)
	assert_null(queen.walker)


func test_she_lays_where_she_has_moved_to():
	_brood(5, 0)
	_tick(90.0)
	assert_null(queen.walker)
	assert_almost_eq(Brood.birth_place(nest).y, nest.floor_below(TOP).y, 0.2)
	assert_true(queen._is_with_her(nest.floor_below(nest.nursery)))


func test_kept_on_her_way_she_goes_on():
	_brood(5, 0)
	_tick(8.0)
	assert_not_null(queen.walker)
	var kept := WorldState.give_back(WorldState.keep(world))
	kept.retune(tuning)
	for i in range(20 * 90):
		kept.tick(TickInput.away())
	assert_null(kept.nest.queen.walker)
	assert_almost_eq(kept.nest.queen.place.y, kept.nest.floor_below(TOP).y, 0.1)


func test_if_the_way_is_closed_she_stays_where_there_is_a_floor():
	_brood(5, 0)
	_tick(7.0)
	assert_not_null(queen.walker)
	var plug: Closing.Plug = null
	for y: float in [6.6, 7.2, 7.8]:
		plug = world.closing().plug_in_shaft(nest.entrances[0], y, world)
		if plug != null:
			world.closing().close(plug, world)
			break
	assert_not_null(plug)
	_tick(120.0)
	assert_true(queen.walker == null or queen.walker.is_on_surface(), "she is somewhere")
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(queen.place + Vector2(0.0, 0.1))) or queen.walker != null)
