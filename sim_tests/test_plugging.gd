extends GutTest
# Filling the hole of the other colony with earth (DESIGN.md §9.2).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var ant: Ant
var hole: Entrance


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	kin.tick(TickInput.new())
	ant = yours.find_ant(yours.possessed_id)
	yours.go_out(ant)
	ant.reserve = 1e6
	hole = theirs.surface.entrances[0]
	hole.roof.clear()
	hole.lid = 0.0
	ant.position = hole.place + Vector2(-hole.radius - 0.5, 0.0)
	ant.bearing = 0.0


func _tick(seconds: float, holds := false) -> void:
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new()
		input.act = holds
		kin.tick(input)


# Nobody of theirs comes out and disturbs it.
func _nobody_about() -> void:
	for one: Ant in theirs.surface.ants.duplicate():
		theirs.surface.ants.erase(one)
	for one in theirs.nest.ants:
		one.rest_left = 1e6
		one.state = Ant.State.IDLE


func test_the_button_offers_it_at_their_hole_and_not_at_your_own():
	assert_eq(yours.deed(), Handling.Deed.FILL_HOLE)
	ant.position = hole.place + Vector2(-hole.radius - 3.0, 0.0)
	assert_ne(yours.deed(), Handling.Deed.FILL_HOLE, "too far away")
	var own := yours.surface.entrances[0]
	ant.position = own.place + Vector2(-own.radius - 0.5, 0.0)
	assert_ne(yours.deed(), Handling.Deed.FILL_HOLE)


func test_whoever_holds_the_button_for_long_enough_closes_it():
	_nobody_about()
	var open := theirs.nest.terrain.open_area()
	_tick(4.0, true)
	assert_almost_eq(hole.filled, 0.5, 0.03)
	assert_almost_eq(yours.closing_share(), hole.filled, 1e-6, "and the button says how far one has got")
	assert_true(theirs.nest.plugs.is_empty())
	_tick(5.0, true)
	assert_eq(hole.filled, 1.0)
	assert_eq(theirs.nest.plugs.size(), 2)
	assert_lt(theirs.nest.terrain.open_area(), open - 1.5, "there is earth in the shaft")
	assert_ne(yours.deed(), Handling.Deed.FILL_HOLE, "and there is nothing left to do")


func test_a_load_of_earth_fills_it_too():
	_nobody_about()
	for i in range(2):
		ant.carried = Ant.Carried.SPOIL
		ant.load_cells = yours.hauling().cells_per_load(yours.nest.terrain, true)
		assert_eq(yours.deed(), Handling.Deed.FILL_HOLE)
		_tick(0.1, true)
		_tick(0.1)
		assert_eq(ant.carried, Ant.Carried.NOTHING)
		assert_almost_eq(hole.filled, [0.54, 1.0][i], 0.02)
	_tick(0.2)
	assert_false(theirs.nest.plugs.is_empty(), "two loads of yours are enough")


func test_what_does_not_close_it_is_gone_after_a_while():
	_nobody_about()
	_tick(4.0, true)
	_tick(10.0)
	assert_almost_eq(hole.filled, 0.25, 0.03)
	_tick(12.0)
	assert_eq(hole.filled, 0.0)


func test_they_dig_it_open_again():
	theirs.surface.ants.clear()
	_tick(9.0, true)
	assert_eq(hole.filled, 1.0)
	ant.position = yours.surface.entrances[0].place + Vector2(3.0, 0.0)
	assert_eq(theirs.surface.ants.size(), 0)
	var took := 0
	while hole.filled > 0.0 and took < 300:
		_tick(1.0)
		took += 1
	gut.p("open again after %d s" % took)
	assert_between(took, 30, 90, "that costs them about a minute")
	assert_true(theirs.nest.plugs.is_empty())
	assert_true(hole.stoppers.is_empty())


func test_nobody_gets_earth_on_the_head():
	_nobody_about()
	var one: Ant = theirs.nest.ants[0]
	theirs.movement().place(one, theirs.nest.terrain, theirs.nest.rim_toward(theirs.nest.entrances[0], -1.0) + Vector2(0.0, 2.0))
	_tick(9.0, true)
	assert_eq(hole.filled, 1.0)
	assert_true(theirs.nest.plugs.is_empty(), "it waits until the shaft is empty")
	theirs.movement().place(one, theirs.nest.terrain, theirs.nest.floor_below(theirs.nest.granary))
	_tick(0.2)
	assert_eq(theirs.nest.plugs.size(), 2)


func test_a_soldier_does_not():
	ant.caste = Ant.Caste.SOLDIER
	assert_ne(yours.deed(), Handling.Deed.FILL_HOLE)


func test_it_is_kept():
	_nobody_about()
	_tick(9.0, true)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	var same := again.rivals.world.nest.entrances[0]
	assert_eq(same.filled, 1.0)
	assert_eq(same.stoppers.size(), 2)
	assert_same(same.stoppers[0], again.rivals.world.nest.plugs[0])
