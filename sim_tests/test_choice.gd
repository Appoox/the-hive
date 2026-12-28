extends GutTest
# What the player has chosen to be in a game (sim/choice.gd, DESIGN.md §15.9): that each thing is really missing without its sign, that the rest is
# still there, and that it stays so when the numbers change, when the colony is kept, and in a daughter's nest.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))


func _without(these: Array) -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning, Choice.without(these))


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * world.tick_hz)):
		world.tick(TickInput.away())


# Whether this can be found in the world, whatever has been chosen.
func _is_there(of: Choice.Of) -> bool:
	match of:
		Choice.Of.WORM:
			world.raids().send(world, world._rng)
			return world.raids().worm != null
		Choice.Of.THIEVES:
			return not world.thieves()._tuning.is_empty()
		Choice.Of.RAIN:
			world.weather().begin(world, world._rng)
			return world.weather().left > 0.0
		Choice.Of.NIGHT:
			world.daytime.hour = 0.85
			return world.daytime.darkness() > 0.5
		Choice.Of.SEASONS:
			return world.seasons().is_on or world.frost().is_on or world.snow().is_on
		Choice.Of.PLANTS:
			return world.surface.plants != null
		Choice.Of.TREES:
			return not world.surface.trunks.is_empty() or world.resin().is_on
		Choice.Of.APHIDS:
			return world.aphids().is_on
		Choice.Of.LEAVES:
			return world.surface.litter != null and not world.surface.litter.lying.is_empty()
		Choice.Of.OLD_AGE:
			return world.living_ants().any(func(ant: Ant) -> bool: return ant.life > 0.0)
		Choice.Of.RIVALS:
			return Rivals.widened(world.choice.applied_to(tuning)).has("rivals")
		Choice.Of.HUNGRY_QUEEN:
			world.nest.queen.reserve = 0.01
			_wait(1.0)
			return world.colony.is_queen_dead
	# Of a second nest.
	return Kin.of(world, tuning).worlds[0].queens_wanted > 0


func test_without_a_choice_all_of_it_is_there():
	for of: int in Choice.Of.values():
		_without([])
		assert_true(_is_there(of as Choice.Of), Choice.Of.keys()[of])


func test_each_can_be_left_out_by_itself():
	for of: int in Choice.Of.values():
		for other: int in Choice.Of.values():
			_without([of])
			var is_gone := of == other or (of == Choice.Of.PLANTS and other == Choice.Of.APHIDS)
			assert_eq(_is_there(other as Choice.Of), not is_gone, "%s without %s" % [Choice.Of.keys()[other], Choice.Of.keys()[of]])


func test_the_numbers_that_were_passed_in_stay_as_they_are():
	var before := tuning.duplicate(true)
	var own := Choice.without(Choice.Of.values()).applied_to(tuning)
	assert_eq_deep(tuning, before)
	assert_false(own.has("plants"))
	assert_eq(own["day"]["night_share"], 0.0)
	assert_same(Choice.new().applied_to(tuning), tuning, "with everything in it there is nothing to change")


func test_new_numbers_bring_nothing_back():
	_without(Choice.Of.values())
	tuning["movement"]["crawl_speed"] = 3.3
	assert_true(world.retune(tuning))
	assert_eq(world.movement().crawl_speed, 3.3)
	for of: int in Choice.Of.values():
		assert_false(_is_there(of as Choice.Of), Choice.Of.keys()[of])


func test_a_colony_that_is_kept_keeps_its_choice():
	_without([Choice.Of.WORM, Choice.Of.SEASONS, Choice.Of.OLD_AGE])
	var kin := WorldState.give_back_kin(WorldState.keep(Kin.of(world, tuning)))
	assert_true(kin.retune(tuning))
	world = kin.world()
	assert_eq(world.choice.left_out, [Choice.Of.WORM, Choice.Of.SEASONS, Choice.Of.OLD_AGE] as Array[int])
	assert_false(_is_there(Choice.Of.WORM))
	assert_false(_is_there(Choice.Of.SEASONS))
	assert_false(_is_there(Choice.Of.OLD_AGE))
	assert_true(_is_there(Choice.Of.THIEVES))


func test_a_daughter_has_the_same():
	_without([Choice.Of.WORM, Choice.Of.PLANTS])
	var kin := Kin.of(world, tuning)
	kin._found()
	assert_eq(kin.worlds.size(), 2)
	world = kin.worlds[1]
	assert_false(_is_there(Choice.Of.WORM))
	assert_false(_is_there(Choice.Of.PLANTS))
	assert_true(_is_there(Choice.Of.TREES))


func test_a_year_goes_by_without_a_single_night():
	_without([Choice.Of.NIGHT])
	var length := world.daytime.length
	world.daytime.hour = 0.999
	_wait(1.0)
	assert_eq(world.daytime.days, 1)
	assert_gt(world.seasons().year, 0.99, "so it is summer soon")
	for i in range(20):
		world.daytime.hour = i / 20.0
		assert_eq(world.daytime.darkness(), 0.0)
	assert_eq(world.daytime.length, length)


func test_a_queen_who_cannot_starve_still_eats_and_lays():
	tuning["foods"]["starting_meat"] = 0
	_without([Choice.Of.HUNGRY_QUEEN, Choice.Of.WORM])
	for ant: Ant in world.nest.ants.duplicate():
		world.go_out(ant)  # Nobody is there to feed her.
	var queen := world.nest.queen
	queen.reserve = 1.0
	_wait(5.0)
	assert_false(world.colony.is_queen_dead)
	assert_gt(queen.hunger(), 0.99)
	assert_true(world.nest.is_queen_hungry, "so workers still feed her")
	queen.take_crumb()
	_wait(5.0)
	assert_lt(queen.hunger(), 0.9)


func test_a_colony_lives_on_with_none_of_it():
	_without(Choice.Of.values())
	for i in range(6):
		_wait(60.0)
	assert_false(world.colony.is_dead)
	assert_gte(world.living_ants().size(), int(tuning["colony"]["starting_ants"]) - 1)
