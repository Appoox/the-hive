extends GutTest
# The three kinds of ants (DESIGN.md §15.12): harvesters, leaf-cutters who live on their garden alone, with tiny ones who look after it, and some who do both.

const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"] = {}
	tuning["weather"]["rain_every"] = 1e9
	tuning["garden"]["mould_every"] = 1e9
	_build(Choice.Ants.LEAF_CUTTERS)


func _build(ants: Choice.Ants, is_small := false) -> void:
	var whats_in := Choice.with(ants)
	tuning["sim"]["default_seed"] = 3
	world = World.from_dict(NestPlan.draw_up(3, is_small, tuning["nest_plan"], whats_in.has_garden()), tuning, whats_in)
	nest = world.nest


func _of(caste: Ant.Caste) -> Array[Ant]:
	return world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == caste)


func _wait(seconds: float, watch := Callable()) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())
		if watch.is_valid():
			watch.call()


# --- What is different -------------------------------------------------------------------------------

func test_the_numbers_of_each_kind():
	var both := Choice.new().applied_to(tuning)
	assert_eq(both, tuning)
	var harvesters := Choice.with(Choice.Ants.HARVESTERS).applied_to(tuning)
	assert_false(harvesters.has("garden") or harvesters.has("harvest"))
	var cutters := Choice.with(Choice.Ants.LEAF_CUTTERS).applied_to(tuning)
	assert_eq(float(cutters["colony"]["gardener_ratio"]), float(tuning["leafcutters_start"]["colony"]["gardener_ratio"]))
	assert_eq(float(tuning["colony"]["gardener_ratio"]), 0.0, "what was passed in stays as it is")
	assert_eq(Choice.with(Choice.Ants.LEAF_CUTTERS).applied_to(cutters), cutters, "and once is enough")
	var bare := Choice.without([Choice.Of.PLANTS])
	assert_false(bare.has_garden(), "without plants there is nothing to grow it on")
	bare.ants = Choice.Ants.LEAF_CUTTERS
	assert_true(bare.has(Choice.Of.PLANTS), "so leaf-cutters always have some")


func test_they_begin_with_a_large_garden_three_sizes_and_no_seeds():
	assert_true(nest.lives_on_fungus)
	assert_eq(world.colony.food, 0.0)
	assert_eq(world.colony.meat, 0.0)
	assert_gt(nest.plots[0].tufts.size(), 7)
	assert_almost_eq(nest.granary.x, nest.plots[0].place.x, 0.01, "whoever comes home goes to the garden")
	# As many as the others have, or the first worm would find nobody to stop it, and the tiny ones on top.
	assert_eq(_of(Ant.Caste.SOLDIER).size(), int(tuning["colony"]["starting_soldiers"]))
	assert_eq(_of(Ant.Caste.WORKER).size(), int(tuning["colony"]["starting_ants"]) - int(tuning["colony"]["starting_soldiers"]))
	assert_eq(_of(Ant.Caste.GARDENER).size(), 4, "two in five of all who work")
	assert_true(_of(Ant.Caste.GARDENER).all(func(ant: Ant) -> bool: return ant.build < 0.7))


func test_the_others_have_no_tiny_ones():
	for ants: Choice.Ants in [Choice.Ants.BOTH, Choice.Ants.HARVESTERS]:
		_build(ants)
		assert_false(nest.lives_on_fungus)
		assert_eq(_of(Ant.Caste.GARDENER).size(), 0)
		for i in range(40):
			assert_ne(world.colony.next_caste(Rng.new(i)), Ant.Caste.GARDENER)


func test_there_are_always_about_as_many_tiny_ones_as_there_should_be():
	var rng := Rng.new(3)
	var ants: Array[Ant] = []
	for i in range(100):
		world.colony.count_castes(ants)
		ants.append(world.colony.new_ant(i, world.colony.next_caste(rng), rng))
	world.colony.count_castes(ants)
	var share := world.colony.gardeners / float(world.colony.gardeners + world.colony.workers)
	assert_between(share, 0.36, 0.42)
	assert_eq(ants[0].caste, Ant.Caste.WORKER, "and the first one can go out")


# --- What they live on ----------------------------------------------------------------------------------

func test_everybody_at_home_lives_on_the_garden():
	for one: Ant in world.living_ants():
		one.reserve = one.full_reserve * 0.4
	var eaten := {}
	_wait(60.0, func() -> void:
		for one in nest.ants:
			if one.meal_left > 0.0:
				eaten[one.meal_kind] = true)
	assert_eq(eaten.keys(), [Ant.FUNGUS_MEAL])


func test_they_leave_seeds_and_insects_alone():
	var surface := world.surface
	for source in surface.sources:
		source.position = surface.entrances[0].place + Vector2(6.0, 0.0)
	assert_gt(surface.sources.size(), 0)
	var crumbs: int = surface.sources.reduce(func(sum: int, source: SurfaceSim.FoodSource) -> int: return sum + source.crumbs, 0)
	var insects: int = surface.insects.reduce(func(sum: int, insect: Insect) -> int: return sum + insect.pieces, 0)
	var ant := _of(Ant.Caste.WORKER)[1]
	ant.state = Ant.State.FORAGING
	ant.entrance_id = nest.entrances[0].id
	world.go_out(ant)
	ant.position = surface.sources[0].position
	world.tick(TickInput.away())
	assert_ne(ant.carried, Ant.Carried.FOOD)
	assert_ne(surface.smelliest_near(ant.position, ant), surface.sources[0].position)
	_wait(120.0)
	assert_gte(surface.sources.reduce(func(sum: int, source: SurfaceSim.FoodSource) -> int: return sum + source.crumbs, 0), crumbs)
	assert_gte(surface.insects.reduce(func(sum: int, insect: Insect) -> int: return sum + insect.pieces, 0), insects)
	assert_eq(world.colony.food, 0.0)


func test_the_dead_are_no_food_for_them():
	assert_false(world.waste().is_meat_short(world.colony))
	var ant := _of(Ant.Caste.SOLDIER)[0]
	ant.reserve = 0.0
	_wait(0.2)
	assert_true(nest.remains.is_empty())
	assert_eq(nest.waste.filter(func(piece: Waste.Piece) -> bool: return piece.of == Waste.Of.DEAD_ANT).size(), 1)


func test_with_only_the_tiny_ones_the_garden_is_looked_after():
	for one: Ant in nest.ants.duplicate():
		if one.caste != Ant.Caste.GARDENER:
			nest.ants.erase(one)
	var plot := nest.plots[0]
	plot.tufts[1].mould = 0.3
	var piece := Cutting.Snippet.new()
	piece.is_half_moon = true
	piece.moon = Vector3(0.5, 1.0, 0.4)
	world.garden().lay_leaf(piece, plot, nest)
	_wait(60.0)
	assert_true(plot.tufts.all(func(tuft: Garden.Tuft) -> bool: return tuft.is_healthy()))
	assert_true(plot.leaves.is_empty())
	assert_eq(world.surface.ants.size(), 0, "but none of them goes out")


# As it was in a colony that a queen had founded alone: its only gardener chewed leaves all the time, and beside a garden with plenty in it no larva grew up.
# The garden's floor lies a step lower than the brood's. A nurse who came from there stood right in front of the queen, a hair's breadth too far below her mouth, and gave up after 45 seconds: seven times in twenty minutes in this
# very nest.
func test_a_nurse_reaches_up_the_step_to_the_queen():
	var queen := nest.queen
	var nurse := _of(Ant.Caste.GARDENER)[0]
	nest.ants = [world.find_ant(world.possessed_id), nurse] as Array[Ant]
	world.tick(TickInput.away())
	var is_left := nest.plots[0].place.x < queen.place.x
	assert_gt(nest.plots[0].place.y - queen.place.y, 0.3, "there is a step")
	queen.place.x = queen.left if is_left else queen.right
	queen.side = 1.0 if is_left else -1.0
	queen.facing = queen.side
	var from := nest.floor_below(Vector2(queen.place.x + (-2.6 if is_left else 2.6), queen.place.y - 0.3))
	assert_almost_eq(from.y, nest.plots[0].place.y, 0.1)
	world.movement().place(nurse, nest.terrain, from)
	nurse.state = Ant.State.NURSING
	nurse.serves_queen = true
	nurse.work_left = Nursing.PATIENCE
	nurse.carried = Ant.Carried.FUNGUS
	nest.queen_nurse_id = nurse.id
	var took := INF
	for i in range(400):
		world.tick(TickInput.away())
		if nurse.carried == Ant.Carried.NOTHING:
			took = i / 20.0
			break
	assert_lt(took, 8.0)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.QUEEN_FED))


func test_hungry_larvae_come_before_the_garden():
	for ant in world.living_ants():
		if ant.id != world.possessed_id and (ant.caste != Ant.Caste.GARDENER or ant != _of(Ant.Caste.GARDENER)[0]):
			world.scenes[ant.scene_id].ants.erase(ant)
	assert_eq(_of(Ant.Caste.GARDENER).size(), 1)
	world.find_ant(world.possessed_id).rest_left = 1e6
	var plot := nest.plots[0]
	for i in range(8):
		var piece := Cutting.Snippet.new()
		piece.length = 1.0
		world.garden().lay_leaf(piece, plot, nest)
	for larva in world.colony.larvae:
		larva.growth = 110.0
		larva.fed_for = 0.0
		larva.grows_for = 0.0
	var fed := {}
	for i in range(20 * 60):
		world.tick(TickInput.new())
		for larva in world.colony.larvae:
			if larva.grows_for > 0.0:
				fed[larva.id] = true
	assert_eq(fed.size(), 3, "within a minute she has fed all of them")
	_wait(120.0)
	assert_lt(plot.leaves.size(), 8, "and chews when they have had enough")


func test_a_colony_that_nobody_helps_grows():
	var cut := [0]
	_wait(360.0, func() -> void:
		for event in world.drain_events():
			cut[0] += 1 if event.type == SimEvent.Type.LEAF_LAID else 0)
	assert_gt(cut[0], 8, "%d leaves" % cut[0])
	assert_gt(world.living_ants().size(), 10)


# --- By the player ------------------------------------------------------------------------------------------

func test_you_can_go_on_as_any_of_the_three_and_as_the_queen():
	var ant := world.find_ant(world.possessed_id)
	assert_eq(ant.caste, Ant.Caste.WORKER)
	var seen: Array[Ant.Caste] = [ant.caste]
	for one: Ant in _of(Ant.Caste.SOLDIER).slice(0, 1) + _of(Ant.Caste.GARDENER).slice(0, 1) + _of(Ant.Caste.WORKER).slice(0, 2):
		world.movement().place(one, nest.terrain, nest.floor_below(nest.granary) - Vector2(0.0, 0.2))
	for i in range(4):
		var next := world.other_to_go_on_as()
		assert_not_null(next)
		world.go_on_as(next)
		if next.caste != Ant.Caste.WINGED:
			world.movement().place(next, nest.terrain, nest.floor_below(nest.granary) - Vector2(0.0, 0.2))
		seen.append(next.caste)
	assert_eq(seen, [Ant.Caste.WORKER, Ant.Caste.SOLDIER, Ant.Caste.GARDENER, Ant.Caste.WINGED, Ant.Caste.WORKER] as Array[Ant.Caste])


func test_a_tiny_one_cuts_no_leaves_and_carries_no_seeds():
	var ant := _of(Ant.Caste.GARDENER)[0]
	world.go_on_as(ant)
	world.go_out(ant)
	ant.position = world.surface.sources[0].position
	world.tick(TickInput.new())
	assert_ne(world.deed(), Handling.Deed.TAKE_FOOD)
	assert_false(world.cutting().can_slice(ant, world))


# --- The rivals ------------------------------------------------------------------------------------------------

func test_the_rivals_are_leaf_cutters_too_by_chance():
	var kinds := {}
	for world_seed in range(1, 9):
		tuning["sim"]["default_seed"] = world_seed
		var kin := Kin.begin(NestPlan.draw_up(world_seed, true, tuning["nest_plan"], true), tuning, Choice.with(Choice.Ants.LEAF_CUTTERS), true)
		var theirs := kin.rivals.world
		var kind := theirs.choice.ants
		kinds[kind] = true
		assert_eq(theirs.nest.lives_on_fungus, kind == Choice.Ants.LEAF_CUTTERS)
		assert_eq(theirs.nest.plots.size(), 1 if kind == Choice.Ants.LEAF_CUTTERS else 0)
		assert_eq(theirs.colony.food > 0.0, kind == Choice.Ants.HARVESTERS, "the black ones have seeds")
		assert_eq(theirs.colony.gardener_ratio > 0.0, kind == Choice.Ants.LEAF_CUTTERS)
		assert_true(kin.retune(tuning))
		assert_eq(theirs.colony.gardener_ratio > 0.0, kind == Choice.Ants.LEAF_CUTTERS, "nor does that change with the numbers")
		if kinds.size() == 2:
			break
	assert_eq(kinds.size(), 2)


func test_in_the_other_games_they_are_as_they_were():
	for ants: Choice.Ants in [Choice.Ants.BOTH, Choice.Ants.HARVESTERS]:
		var whats_in := Choice.with(ants)
		var kin := Kin.begin(NestPlan.draw_up(3, true, tuning["nest_plan"], whats_in.has_garden()), tuning, whats_in, true)
		assert_eq(kin.rivals.world.choice.ants, Choice.Ants.HARVESTERS)
		assert_true(kin.rivals.world.nest.plots.is_empty())
		assert_false(kin.rivals.world.garden().is_on)


# Leaf-cutters have no use for seeds, and nobody takes anything out of your garden (§15.12: only mould can do harm there). So they never come for food.
func test_leaf_cutters_among_the_rivals_do_not_come_for_food():
	var kin: Kin = null
	for world_seed in range(1, 20):
		tuning["sim"]["default_seed"] = world_seed
		kin = Kin.begin(NestPlan.draw_up(world_seed, true, tuning["nest_plan"], true), tuning, Choice.with(Choice.Ants.LEAF_CUTTERS), true)
		if kin.rivals.world.choice.ants == Choice.Ants.LEAF_CUTTERS:
			break
	var theirs := kin.rivals.world
	assert_eq(theirs.colony.crumbs_stored(), 0)
	assert_ne(kin.rivals.raiding.want_of(theirs), Raiding.Want.FOOD)
	assert_false(Raiding._has_use_for_food(kin.worlds[0], theirs))
	# A raid of theirs, and your garden has as much in it afterwards as before, but for what your own ants eat and what grows.
	var yours := kin.worlds[0]
	var taken := 0
	kin.rivals.raiding.hurry(theirs, true)
	for i in range(20 * 150):
		kin.tick(TickInput.away())
		for ant in theirs.living_ants():
			if ant.is_abroad and ant.carried in [Ant.Carried.FUNGUS, Ant.Carried.FOOD, Ant.Carried.MEAT]:
				taken += 1
	assert_eq(taken, 0)
	assert_eq(yours.nest.plots.size() > 0, true)


# "Leaf-cutters have a garden in their nest, and you can carry pieces of it home."
func test_you_carry_a_piece_home_out_of_their_garden():
	var kin: Kin = null
	for world_seed in range(1, 20):
		tuning["sim"]["default_seed"] = world_seed
		kin = Kin.begin(NestPlan.draw_up(world_seed, true, tuning["nest_plan"], true), tuning, Choice.with(Choice.Ants.LEAF_CUTTERS), true)
		if kin.rivals.world.choice.ants == Choice.Ants.LEAF_CUTTERS:
			break
	var yours := kin.worlds[0]
	var theirs := kin.rivals.world
	var you := yours.find_ant(yours.possessed_id)
	yours.go_out(you)
	you.position = theirs.surface.entrances[0].place
	you.goes_into = 0
	kin.rivals.visits._let_in(you, yours, theirs)
	var plot := theirs.nest.plots[0]
	theirs.movement().place(you, theirs.nest.terrain, plot.place - Vector2(0.0, 0.15))
	for one: Ant in theirs.nest.ants.duplicate():
		theirs.nest.ants.erase(one)  # Or the button would be for biting.
	kin.tick(TickInput.new())
	assert_eq(kin.world(), theirs)
	assert_eq(theirs.deed(), Handling.Deed.TAKE_FUNGUS)
	var there := plot.total()
	var press := TickInput.new()
	press.act = true
	kin.tick(press)
	assert_eq(you.carried, Ant.Carried.FUNGUS)
	assert_almost_eq(plot.total(), there - 1.0, 0.05)
	theirs.leaving.append(you)
	kin.tick(TickInput.new())
	assert_eq(you.scene_id, SceneSim.SceneId.SURFACE)
	assert_eq(you.carried, Ant.Carried.FUNGUS, "outside you still have it")
	yours.come_in(you)
	var own := yours.nest.plots[0]
	for tuft in own.tufts:
		tuft.fungus = 0.8
	there = own.total()
	yours.movement().place(you, yours.nest.terrain, own.place - Vector2(0.0, 0.15))
	kin.tick(TickInput.new())
	assert_eq(yours.deed(), Handling.Deed.PUT_DOWN_FUNGUS)
	kin.tick(press)
	assert_eq(you.carried, Ant.Carried.NOTHING)
	assert_gt(own.total(), there + 0.95, "and it grows on in yours")


# --- Who is left ------------------------------------------------------------------------------------------------

func test_when_only_gardeners_are_left_you_go_on_as_one():
	var you := world.find_ant(world.possessed_id)
	for ant in world.living_ants():
		if ant != you and ant.caste != Ant.Caste.GARDENER:
			world.scenes[ant.scene_id].ants.erase(ant)
	assert_gt(_of(Ant.Caste.GARDENER).size(), 0)
	world._die(you)
	assert_eq(world.find_ant(world.possessed_id).caste, Ant.Caste.GARDENER)
