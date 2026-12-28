extends GutTest
# A young queen that the player raises, with whole pieces of meat for one larva (sim/rearing.gd, DESIGN.md §8.7).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 10, "starting_soldiers": 1, "starting_food": 900, "starting_larvae": 0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["rearing"].merge({"pieces": 5, "piece_lasts": 60.0, "larger_by": 0.05}, true)
	tuning.erase("roof")
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	world.queens_wanted = 1  # Kin says so while there is no second nest.
	nest = world.nest
	ant = world.find_ant(world.possessed_id)
	for one in nest.ants:
		one.reserve = one.full_reserve


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.new())


# One that is still a larva, in its bed.
func _larva(id: int, growth := 90.0) -> Colony.Larva:
	var larva := Colony.Larva.new(id)
	larva.growth = growth
	larva.fed_for = 30.0
	larva.grows_for = 30.0
	world.colony.larvae.append(larva)
	world.brood().put_to_bed(larva, world.colony, nest)
	return larva


# The player's ant stands beside it with a piece of meat and presses the button. Returns what that was for.
func _bring_meat(to: Colony.Larva) -> Handling.Deed:
	world.movement().place(ant, nest.terrain, nest.floor_below(to.place))
	ant.carried = Ant.Carried.MEAT
	world.tick(TickInput.new())
	var deed := world.deed()
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	return deed


func test_five_pieces_make_a_queen():
	var larva := _larva(900)
	for i in range(4):
		assert_eq(_bring_meat(larva), Handling.Deed.RAISE_QUEEN)
		assert_eq(larva.pieces, i + 1)
		assert_almost_eq(world.rearing().share_of(larva), (i + 1) / 5.0, 0.001)
		assert_false(larva.is_royal)
	assert_eq(_bring_meat(larva), Handling.Deed.RAISE_QUEEN)
	assert_true(larva.is_royal)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_ROYAL and event.subject_id == 900))
	larva.growth = 299.9
	_tick(0.5)
	assert_eq(world.living_ants().filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WINGED).size(), 1)


func test_as_long_as_the_next_comes_soon_it_does_not_pupate():
	var larva := _larva(900, 190.0)
	assert_eq(world.colony.stage_of(larva), Colony.Stage.LARVA)
	_bring_meat(larva)
	_tick(50.0)
	assert_eq(world.colony.stage_of(larva), Colony.Stage.LARVA, "it waits for the next")
	_bring_meat(larva)
	_tick(50.0)
	assert_eq(world.colony.stage_of(larva), Colony.Stage.LARVA)
	_tick(15.0)
	assert_eq(world.colony.stage_of(larva), Colony.Stage.PUPA, "but not for ever")


func test_too_little_makes_a_larger_ant():
	var larva := _larva(900)
	for i in range(3):
		_bring_meat(larva)
	larva.growth = 299.9
	larva.digests = 0.0
	_tick(0.5)
	var born: Ant = world.living_ants()[-1]
	assert_ne(born.caste, Ant.Caste.WINGED)
	assert_almost_eq(born.build, 1.15, 0.001)
	assert_gt(born.life, float(tuning["colony"]["life_min"]) * 1.1)
	# And one that has had nothing of the kind is as large as all the others.
	var plain := _larva(901, 299.9)
	assert_eq(plain.pieces, 0)
	_tick(0.5)
	assert_eq(world.living_ants()[-1].build, 1.0)


func test_the_one_that_has_had_some_gets_the_next():
	var first := _larva(900)
	var second := _larva(901)
	second.place = first.place + Vector2(0.6, 0.0)  # They lie close, as when the nursery is full.
	second.bed = -1
	second.yours_for = 1e6
	_bring_meat(second)
	assert_eq(second.pieces, 1)
	_bring_meat(first)
	assert_eq(first.pieces, 0)
	assert_eq(second.pieces, 2, "although the ant stood at the other one")


func test_only_a_larva_and_only_while_there_is_use_for_a_queen():
	var egg := _larva(900, 10.0)
	world.movement().place(ant, nest.terrain, nest.floor_below(egg.place))
	ant.carried = Ant.Carried.MEAT
	assert_null(world.rearing().larva_for(ant, world))
	egg.growth = 90.0
	assert_eq(world.rearing().larva_for(ant, world), egg)
	world.queens_wanted = 0
	assert_null(world.rearing().larva_for(ant, world), "there is a second nest already")
	assert_ne(world.deed(), Handling.Deed.RAISE_QUEEN)
	world.queens_wanted = 1
	_larva(901).is_royal = true
	assert_null(world.rearing().larva_for(ant, world), "there is one already")


func test_workers_never_do_it_by_themselves():
	world.nest.queen.eggs = 6
	assert_eq(int(tuning["kin"]["queens_from"]), 0)
	assert_false(world._is_queen_due(world.living_ants()))
	world.queens_from = 5
	assert_true(world._is_queen_due(world.living_ants()), "unless the number says so")


func test_it_is_kept_and_without_the_section_nobody_can():
	var larva := _larva(900)
	_bring_meat(larva)
	var kept := WorldState.give_back(WorldState.keep(world))
	assert_eq(kept.colony.larvae[0].pieces, 1)
	assert_gt(kept.colony.larvae[0].digests, 50.0)
	assert_false(Rearing.is_tuning_valid({"pieces": 2.5, "piece_lasts": 1.0, "larger_by": 0.0}))
	assert_push_error("pieces")
	tuning.erase("rearing")
	_build()
	var other := _larva(900)
	_bring_meat(other)
	assert_eq(other.pieces, 0)
