extends GutTest
# The garden (DESIGN.md §8.10, §15.12): fungus that grows on chewed leaves, who eats of it, the mould that spreads in it, and what the player does there. Decided on 31 December 2026.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var garden: Garden
var plot: Garden.Plot
var ant: Ant


# A quiet colony. Nobody goes out, digs or finds anything, and no mould comes by itself.
func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_larvae": 0, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"] = {}
	tuning["weather"]["rain_every"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["garden"].merge({"starting_tufts": 5, "starting_pulp": 0.0, "tuft_holds": 2.0, "keeps": 0.4, "bits_per_leaf": 2.0, "bit_grows_in": 50.0, "pulp_most": 1.5, "chew_time": 10.0, "chew_rubs": 12.0,
		"tenders": 2, "care_lasts": 60.0, "mould_every": 1e9, "mould_grows_in": 40.0, "mould_spreads_in": 5.0, "mould_eats_in": 40.0, "weed_time": 6.0, "weed_strokes": 4.0}, true)
	_build()


func _build(whats_in: Choice = null) -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning, whats_in)
	nest = world.nest
	garden = world.garden()
	plot = nest.plots[0] if not nest.plots.is_empty() else null
	ant = world.find_ant(world.possessed_id)


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


# Nobody is left but the player's ant, which stands at this place.
func _alone(at := Vector2.INF) -> void:
	for one: Ant in nest.ants.duplicate():
		if one != ant:
			nest.ants.erase(one)
	if at != Vector2.INF:
		world.movement().place(ant, nest.terrain, at - Vector2(0.0, 0.15))
	world.tick(TickInput.new())


func _press() -> void:
	var input := TickInput.new()
	world.tick(input)
	input = TickInput.new()
	input.act = true
	world.tick(input)
	world.tick(TickInput.new())


func _half_moon(size := 0.4) -> Cutting.Snippet:
	var piece := Cutting.Snippet.new()
	piece.is_half_moon = true
	piece.moon = Vector3(0.5, 1.0, size)
	piece.length = 1.0
	return piece


func _fungus() -> float:
	return plot.total()


# --- Where it is, and how it grows -------------------------------------------------------------------

func test_a_colony_begins_with_a_small_one_in_a_chamber():
	assert_eq(nest.plots.size(), 1)
	assert_eq(plot.tufts.size(), 5)
	for tuft in plot.tufts:
		assert_true(nest.terrain.is_solid(nest.terrain.cell_at(tuft.place + Vector2(0.0, 0.1))), "on the floor")
		assert_false(nest.terrain.is_solid(nest.terrain.cell_at(tuft.place - Vector2(0.0, 0.3))))
		assert_true(absf(tuft.place.x - nest.nursery.x) >= Garden.FROM_BROOD or absf(tuft.place.y - nest.nursery.y) > 1.0, "not where the brood lies")
	assert_between(garden.to_spare, 2, 6)


func test_a_new_nest_has_a_chamber_for_it_beside_the_brood():
	for is_small: bool in [false, true]:
		for world_seed in range(1, 7):
			var map := NestPlan.draw_up(world_seed, is_small, tuning["nest_plan"], true)
			var without := NestPlan.draw_up(world_seed, is_small, tuning["nest_plan"])
			assert_eq(map["chambers"].size(), without["chambers"].size() + 1)
			assert_eq(map["nursery"], without["nursery"], "everything else is where it would be without one")
			assert_almost_eq(float(map["garden"][1]), float(map["nursery"][1]) + NestPlan.GARDEN_LOWER, 0.01)
			assert_between(absf(float(map["garden"][0]) - float(map["nursery"][0])), 3.5, 11.0)
			tuning["sim"]["default_seed"] = world_seed
			var other := World.from_dict(map, tuning)
			var there := other.nest.plots[0]
			assert_gte(there.room.y - there.room.x, 12, "seed %d: room for more than a dozen tufts" % world_seed)
			assert_lt(other.nest.way_to_place(there.place, other.movement()).distance_from(other.living_ants()[0].square, other.living_ants()[0].segment_index), INF, "one can get there")


func test_it_grows_only_on_leaves():
	_alone()
	var before := _fungus()
	_wait(30.0)
	assert_almost_eq(_fungus(), before, 1e-4)
	plot.tufts[2].pulp = 1.0
	var tuft := plot.tufts[2]
	var had := tuft.fungus
	_wait(20.0)
	assert_gt(tuft.fungus, had + 0.2)
	assert_almost_eq(1.0 - tuft.pulp, (tuft.fungus - had) / 2.0, 0.01, "one piece of leaf becomes two of fungus")
	_wait(120.0)
	assert_almost_eq(tuft.fungus, 2.0, 0.01, "and a tuft holds no more than that")


func test_it_spreads_along_the_floor_as_more_leaves_come():
	_alone()
	var was := plot.tufts.size()
	for i in range(8):
		var leaf := garden.lay_leaf(_half_moon(), plot, nest)
		assert_almost_eq(leaf.place.y, leaf.tuft.place.y, 0.01)
		assert_true(garden.chew(leaf, plot, 1.0))
	assert_gt(plot.tufts.size(), was)
	for i in range(1, plot.tufts.size()):
		assert_eq(plot.tufts[i].at, plot.tufts[i - 1].at + 1, "without gaps")
	_wait(100.0)
	assert_true(plot.tufts.all(func(tuft: Garden.Tuft) -> bool: return tuft.fungus > 0.3), "all of it has some fungus on it by now")


func test_there_is_an_end_to_it():
	_alone()
	var wanted := garden.leaves_wanted(nest)
	assert_gt(wanted, 5)
	for i in range(wanted):
		garden.chew(garden.lay_leaf(_half_moon(), plot, nest), plot, 1.0)
	assert_lte(garden.leaves_wanted(nest), 2)
	assert_lte(plot.tufts.size(), plot.room.y - plot.room.x + 1)


func test_a_larger_piece_gives_more():
	assert_almost_eq(Garden.worth(_half_moon(0.4)), 1.0, 1e-5)
	assert_almost_eq(Garden.worth(_half_moon(0.05)), 0.5, 1e-5)
	var whole := Cutting.Snippet.new()
	whole.length = 1.4
	assert_almost_eq(Garden.worth(whole), 1.75, 1e-5)


func test_if_the_floor_is_dug_away_it_comes_down():
	_alone()
	var tuft := plot.tufts[2]
	var was := tuft.place.y
	nest.terrain.hollow_out(tuft.place + Vector2(0.0, 0.3), 0.7)
	_wait(0.2)
	assert_gt(tuft.place.y, was + 0.3)
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(tuft.place + Vector2(0.0, 0.1))))


# --- Who works there --------------------------------------------------------------------------------------

# A hole as wide as a worm's, straight down through the floor below this tuft.
func _dig_through(tuft: Garden.Tuft) -> void:
	var from := tuft.place
	for i in range(12):
		nest.terrain.hollow_out(from + Vector2(0.0, i * 0.3), 0.55)
	nest.spoil.clear()
	_wait(1.0)


# In a nest as the game draws them up, where a garden has a chamber of its own.
func _build_own(tufts: int) -> void:
	tuning["garden"]["starting_tufts"] = tufts
	world = World.from_dict(NestPlan.draw_up(4, false, tuning["nest_plan"], true), tuning)
	nest = world.nest
	garden = world.garden()
	plot = nest.plots[0]
	ant = world.find_ant(world.possessed_id)
	for tuft in plot.tufts:
		tuft.fungus = 0.8  # So there is room for what comes back.


func test_where_a_hole_goes_through_it_there_are_two():
	_build_own(11)
	var there := _fungus()
	var in_middle := plot.tufts[floori(plot.tufts.size() / 2.0)]
	var numbers := plot.tufts.map(func(tuft: Garden.Tuft) -> int: return tuft.number)
	assert_gte(plot.tufts.size(), 9)
	_dig_through(in_middle)
	assert_eq(nest.plots.size(), 2)
	var all := 0.0
	for one in nest.plots:
		all += one.total()
		assert_gte(one.tufts.size(), 3)
		assert_true(one.is_tended)
		assert_eq(one.at(0).place, one.place, "each begins at one of its tufts")
		for i in range(1, one.tufts.size()):
			assert_eq(one.tufts[i].at, one.tufts[i - 1].at + 1)
			assert_lt(absf(one.tufts[i].place.y - one.tufts[i - 1].place.y), 0.5, "all on one floor")
		for tuft in one.tufts:
			assert_true(tuft.number in numbers, "and each looks as before")
	assert_almost_eq(all, there, 0.02, "what has fallen has been brought back")


func test_what_falls_down_at_its_end_comes_back_to_the_rest():
	_build_own(9)
	var there := _fungus()
	var last := plot.tufts[-1]
	garden.lay_leaf(_half_moon(), plot, nest)
	plot.leaves[0].tuft = last
	plot.leaves[0].place = last.place
	_dig_through(last)
	assert_eq(nest.plots.size(), 1)
	assert_between(plot.tufts.size(), 6, 8)
	assert_almost_eq(_fungus(), there, 0.02)
	assert_true(plot.leaves[0].tuft in plot.tufts, "with the leaf that lay there")
	assert_almost_eq(plot.leaves[0].place.y, plot.place.y, 0.5)
	# And whoever sees to it gets at that.
	_wait(60.0)
	assert_eq(plot.leaves.size(), 0, "it has been chewed")


# As it was in a colony of leaf-cutters that starved: a worm had come down through the garden, single tufts lay in its hole, and all gardeners stood where they had been.
func test_nobody_waits_for_a_tuft_that_is_gone():
	_build_own(9)
	var middle := plot.tufts[4]
	middle.mould = 0.5
	_wait(3.0)
	var at_it := nest.ants.filter(func(one: Ant) -> bool: return one.state == Ant.State.GARDENING and one.tuft == middle)
	assert_gt(at_it.size(), 0)
	_dig_through(middle)
	assert_false(nest.ants.any(func(one: Ant) -> bool: return one.state == Ant.State.GARDENING and one.tuft == middle))


func test_a_worker_brings_a_leaf_and_others_chew_it():
	var bearer: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one != ant)[0]
	bearer.carried = Ant.Carried.SNIPPET
	bearer.snippet = _half_moon()
	bearer.state = Ant.State.RETURNING
	var before := _fungus()
	var laid := false
	for i in range(20 * 60):
		world.tick(TickInput.new())
		laid = laid or not plot.leaves.is_empty()
		if laid and plot.leaves.is_empty():
			break
	assert_true(laid)
	assert_eq(bearer.carried, Ant.Carried.NOTHING)
	assert_true(plot.leaves.is_empty(), "it is chewed")
	assert_almost_eq(plot.tufts.reduce(func(sum: float, tuft: Garden.Tuft) -> float: return sum + tuft.pulp, 0.0) + (_fungus() - before) / 2.0, 1.0, 0.05)


func test_no_more_than_so_many_are_at_it():
	for i in range(8):
		garden.lay_leaf(_half_moon(), plot, nest)
	var most := 0
	for i in range(20 * 30):
		world.tick(TickInput.new())
		most = maxi(most, nest.ants.filter(func(one: Ant) -> bool: return one.state == Ant.State.GARDENING).size())
	assert_eq(most, 2)
	assert_lt(plot.leaves.size(), 8)


func test_larvae_grow_on_it_and_the_queen_lays_for_it():
	tuning["foods"]["starting_meat"] = 0
	_build()
	plot.tufts.map(func(tuft: Garden.Tuft) -> void: tuft.pulp = 1.5)
	var larva := world.colony.add_larva()
	larva.place = Brood.birth_place(nest)
	world.colony.give_growth(larva, 0.35)
	var events: Dictionary[int, bool] = {}
	for i in range(20 * 120):
		world.tick(TickInput.new())
		for event in world.drain_events():
			events[event.type] = true
	assert_true(events.has(SimEvent.Type.FUNGUS_TAKEN))
	assert_true(events.has(SimEvent.Type.LARVA_FED))
	assert_true(events.has(SimEvent.Type.QUEEN_FED))
	assert_gt(world.colony.larvae.size(), 1, "she has laid")
	assert_gt(world.colony.growth_share(larva), 0.5)
	assert_lt(world.colony.meat, 10.0, "there was no meat, but for what is left of a sprout")


func test_nobody_eats_the_last_of_it():
	tuning["foods"]["starting_meat"] = 0
	tuning["colony"].merge({"starting_larvae": 6, "starting_food": 900}, true)
	_build()
	_wait(300.0)
	assert_eq(plot.tufts.size(), 5)
	assert_true(plot.tufts.all(func(tuft: Garden.Tuft) -> bool: return tuft.fungus >= 0.39))


func test_with_nothing_else_left_hungry_ants_eat_of_it():
	tuning["foods"]["starting_meat"] = 0
	tuning["colony"]["starting_food"] = 0
	_build()
	colony_goes_hungry()
	var eaten := 0
	for i in range(20 * 60):
		world.tick(TickInput.new())
		for event in world.drain_events():
			eaten += 1 if event.type == SimEvent.Type.FUNGUS_TAKEN else 0
	assert_gt(eaten, 0)


func colony_goes_hungry() -> void:
	for one in nest.ants:
		one.reserve = one.full_reserve * 0.2


# --- Mould ------------------------------------------------------------------------------------------------------

func test_mould_spreads_and_eats_but_never_the_last_healthy_tuft():
	_alone()
	plot.tufts[0].mould = 0.3
	_wait(400.0)
	var healthy := plot.tufts.filter(func(tuft: Garden.Tuft) -> bool: return tuft.is_healthy() and tuft.fungus > 0.3)
	assert_eq(healthy.size(), 1, "one is left")
	assert_eq(plot.tufts.size(), 1, "and all the others are gone")
	assert_true(plot in nest.plots)


func test_nothing_grows_where_it_is():
	_alone()
	var tuft := plot.tufts[2]
	tuft.pulp = 1.0
	tuft.mould = 0.5
	var before := tuft.fungus
	_wait(10.0)
	assert_lt(tuft.fungus, before)


func test_workers_pull_it_out_and_carry_it_away():
	plot.tufts[0].mould = 0.3
	var had := plot.tufts[0].fungus
	var tuft := plot.tufts[0]
	var is_out := false
	var is_carried := false
	for i in range(20 * 60):
		world.tick(TickInput.new())
		is_out = is_out or tuft.is_healthy()
		is_carried = is_carried or world.living_ants().any(func(one: Ant) -> bool: return one.carried == Ant.Carried.WASTE and one.piece.of == Waste.Of.MOULD)
	assert_true(is_out)
	assert_true(is_carried)
	assert_between(tuft.fungus, had * 0.2, had * 0.75, "the later the more goes with it")


func test_it_comes_by_chance_and_less_where_somebody_licks():
	tuning["garden"]["mould_every"] = 20.0
	tuning["garden"]["mould_spreads_in"] = 1e9
	var begun: Array[int] = []
	for care: float in [0.0, 1.0]:
		_build()
		_alone()
		for i in range(9):
			garden.chew(garden.lay_leaf(_half_moon(), plot, nest), plot, 1.0)
		var count := 0
		for i in range(20 * 300):
			plot.care = care
			world.tick(TickInput.new())
			for tuft in plot.tufts:
				tuft.fungus = maxf(tuft.fungus, 1.0)
				if not tuft.is_healthy():
					tuft.mould = 0.0
					count += 1
		begun.append(count)
	assert_gt(begun[0], 5)
	assert_lt(float(begun[1]), begun[0] * 0.6)


func test_a_garden_with_only_a_few_tufts_gets_none():
	tuning["garden"].merge({"mould_every": 1.0, "starting_tufts": 3}, true)
	_build()
	_alone()
	_wait(60.0)
	assert_true(plot.tufts.all(func(tuft: Garden.Tuft) -> bool: return tuft.is_healthy()))


# --- By the player -------------------------------------------------------------------------------------------------

func test_you_take_a_piece_and_put_it_back():
	_alone(plot.tufts[2].place)
	assert_eq(world.deed(), Handling.Deed.TAKE_FUNGUS)
	var before := _fungus()
	_press()
	assert_eq(ant.carried, Ant.Carried.FUNGUS)
	assert_almost_eq(_fungus(), before - 1.0, 1e-3)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_FUNGUS)
	_press()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_almost_eq(_fungus(), before, 1e-3)


func test_you_feed_a_larva_and_the_queen_with_it():
	_alone()
	var larva := world.colony.add_larva()
	larva.place = nest.floor_below(nest.nursery)
	world.colony.give_growth(larva, 0.4)
	world.movement().place(ant, nest.terrain, larva.place - Vector2(0.0, 0.15))
	ant.carried = Ant.Carried.FUNGUS
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.FEED_LARVAE)
	_press()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_gt(larva.grows_for, 30.0, "as if it were meat")
	world.movement().place(ant, nest.terrain, nest.queen.mouth() + Vector2(nest.queen.side * 0.4, -0.15))
	ant.carried = Ant.Carried.FUNGUS
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.FEED_QUEEN)
	_press()
	assert_eq(nest.queen.crumbs + nest.queen.eggs, 1)


func test_you_lay_a_leaf_on_it():
	_alone(plot.tufts[2].place)
	ant.carried = Ant.Carried.SNIPPET
	ant.snippet = _half_moon()
	world.tick(TickInput.new())
	assert_eq(world.deed(), Handling.Deed.LAY_LEAF)
	_press()
	assert_eq(plot.leaves.size(), 1)
	assert_eq(ant.carried, Ant.Carried.NOTHING)


func test_rubbing_chews_and_the_ant_stands_still_meanwhile():
	_alone()
	var leaf := garden.lay_leaf(_half_moon(), plot, nest)
	world.movement().place(ant, nest.terrain, leaf.place - Vector2(0.0, 0.15))
	world.tick(TickInput.new())
	assert_true(garden.can_rub(ant, nest))
	var at := ant.position
	for i in range(11):
		var input := TickInput.new()
		input.move = Vector2(1.0 if i % 2 == 0 else -1.0, 0.0)
		input.tugs = 1
		world.tick(input)
	assert_lt(ant.position.distance_to(at), 0.3)
	assert_almost_eq(leaf.chewed, 11.0 / 12.0, 1e-3)
	var last := TickInput.new()
	last.tugs = 1
	world.tick(last)
	assert_true(plot.leaves.is_empty())
	assert_almost_eq(leaf.tuft.pulp, 1.0, 0.02)
	assert_false(garden.can_rub(ant, nest))


func _stroke() -> void:
	var input := TickInput.new()
	input.dig = true
	input.aim = Vector2.DOWN
	input.strokes = 1
	world.tick(input)
	for i in range(4):
		input = TickInput.new()
		input.dig = true
		input.aim = Vector2.DOWN
		input.strokes = 0
		world.tick(input)


func test_strokes_pull_out_mould_and_do_not_dig():
	_alone(plot.tufts[2].place)
	plot.tufts[2].mould = 0.5
	var ground := nest.terrain.changes()
	var had := plot.tufts[2].fungus
	for i in range(3):
		_stroke()
	assert_false(plot.tufts[2].is_healthy())
	_stroke()
	assert_true(plot.tufts[2].is_healthy(), "four strokes")
	assert_almost_eq(plot.tufts[2].fungus, had * 0.5, 0.12)
	assert_eq(nest.waste.filter(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.MOULD).size(), 1)
	_stroke()
	assert_eq(nest.terrain.changes(), ground, "one stroke too many does not dig a hole in the garden")
	_wait(1.5)
	for i in range(12):
		_stroke()
	assert_gt(nest.terrain.changes(), ground, "but later on one can")


func test_three_pieces_in_another_chamber_are_a_garden():
	_alone()
	var chamber := Vector2.INF
	for one in nest.layout.chambers:
		if absf(one.floor_y - plot.place.y) > 2.0:
			var place := nest.floor_below(one.middle())
			world.movement().place(ant, nest.terrain, place - Vector2(0.0, 0.15))
			world.tick(TickInput.new())
			if garden.laid_here(ant, nest) == 0:
				chamber = place
				break
	assert_ne(chamber, Vector2.INF, "there is another chamber with room for one")
	for i in range(3):
		ant.carried = Ant.Carried.FUNGUS
		world.tick(TickInput.new())
		assert_eq(world.handling().laid_here(world.deed(), ant, world), i)
		assert_eq(world.deed(), Handling.Deed.FOUND_GARDEN if i == 2 else Handling.Deed.PUT_DOWN_FUNGUS)
		_press()
		assert_eq(nest.plots.size(), 2)
		assert_eq(nest.plots[1].is_tended, i == 2)
	assert_almost_eq(nest.plots[1].total(), 3.0, 1e-3)
	var leaf := garden.lay_leaf(_half_moon(), garden.plot_for_leaf(nest, chamber), nest)
	assert_true(leaf in nest.plots[1].leaves, "and the others go on there")


func test_too_few_of_them_wither():
	_alone()
	ant.position = nest.floor_below(nest.layout.chambers[0].middle())
	world.movement().place(ant, nest.terrain, ant.position - Vector2(0.0, 0.15))
	ant.carried = Ant.Carried.FUNGUS
	world.tick(TickInput.new())
	if garden.laid_here(ant, nest) != 0:
		pass_test("the first chamber has no room for one")
		return
	_press()
	assert_eq(nest.plots.size(), 2)
	_wait(Garden.LIVES_FOR + 2.0)
	assert_eq(nest.plots.size(), 1)


# --- Other games -------------------------------------------------------------------------------------------------------

func test_harvesters_have_none():
	_build(Choice.with(Choice.Ants.HARVESTERS))
	assert_true(nest.plots.is_empty())
	assert_false(garden.is_on)
	_wait(5.0)
	assert_eq(garden.to_spare, 0)


func test_a_colony_from_before_gets_a_small_one():
	_build(Choice.with(Choice.Ants.HARVESTERS))
	world.choice.ants = Choice.Ants.BOTH
	assert_true(world.retune(tuning))
	assert_eq(nest.plots.size(), 1)
	assert_eq(nest.plots[0].tufts.size(), 5)


func test_it_is_kept():
	garden.lay_leaf(_half_moon(), plot, nest)
	plot.tufts[1].mould = 0.4
	_wait(3.0)
	var other := WorldState.give_back_kin(WorldState.keep(Kin.of(world, tuning))).worlds[0]
	assert_eq(other.nest.plots.size(), 1)
	assert_eq(other.nest.plots[0].tufts.size(), plot.tufts.size())
	assert_almost_eq(other.nest.plots[0].total(), plot.total(), 1e-5)
	for i in range(200):
		world.tick(TickInput.new())
		other.tick(TickInput.new())
	assert_almost_eq(other.nest.plots[0].total(), plot.total(), 1e-5, "and goes on in the same way")


func test_it_refuses_bad_numbers():
	tuning["garden"]["tuft_holds"] = 0.0
	assert_false(Garden.is_tuning_valid(tuning["garden"]))
	assert_push_error("tuft_holds")
