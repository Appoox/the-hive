extends GutTest
# Another colony on the same land (DESIGN.md §15.10).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9


func _begin(whats_in: Choice = null) -> void:
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning, whats_in)
	yours = kin.worlds[0]
	theirs = kin.rivals.world if kin.rivals != null else null


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(TickInput.away())


func test_there_is_another_colony_far_out_on_the_same_land():
	_begin()
	assert_not_null(theirs)
	assert_same(theirs.surface.land, yours.surface.land, "one land")
	assert_same(theirs.surface.lying, yours.surface.lying, "and what lies on it is anybody's")
	assert_ne(theirs.nest, yours.nest)
	assert_almost_eq(theirs.surface.entrances[0].place.distance_to(yours.surface.entrances[0].place), 78.0, 10.0)
	assert_eq(theirs.living_ants().size(), yours.living_ants().size(), "they begin as you do")
	for ant in theirs.living_ants():
		assert_gt(ant.id, World.FIRST_OF_GUESTS - 1, "and no two ants have the same id")


func test_the_land_is_half_as_large_again_with_as_much_on_every_piece():
	_begin(Choice.without([Choice.Of.RIVALS]))
	var before := yours.surface
	_begin()
	var after := yours.surface
	assert_eq(after.size, before.size * Vector2(1.5, 1.0))
	assert_almost_eq(after.sources.size() / float(before.sources.size()), 1.5, 0.01)
	assert_almost_eq(after.obstacles.size() / float(before.obstacles.size()), 1.5, 0.4, "but some made room for their hill")
	assert_almost_eq(yours.weather().puddles / float(tuning["weather"]["puddles"]), 1.5, 0.01, "and as many places for puddles")


func test_your_nest_is_as_far_from_the_edge_where_a_daughters_land_would_be():
	for world_seed in [4, 5]:
		tuning["sim"]["default_seed"] = world_seed
		_begin()
		var at := yours.surface.entrances[0].place.x
		var from_edge := yours.surface.size.x - at if kin.side > 0 else at
		assert_almost_eq(from_edge, 60.0, 0.5, "seed %d" % world_seed)
		assert_gt(absf(theirs.surface.entrances[0].place.x - (yours.surface.size.x if kin.side > 0 else 0.0)), 100.0, "and they are on the other side")


func test_whoever_leaves_them_out_has_the_land_as_it_was():
	_begin(Choice.without([Choice.Of.RIVALS]))
	assert_null(kin.rivals)
	assert_eq(yours.surface.size, Vector2(120.0, 80.0))
	assert_eq(yours.surface.others.size(), 0)
	var alone := Kin.of(World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning, Choice.without([Choice.Of.RIVALS])), tuning)
	for i in range(200):
		kin.tick(TickInput.away())
		alone.tick(TickInput.away())
	assert_true(WorldState.keep(kin) == WorldState.keep(alone), "to the last bit")


func test_how_strong_they_are_is_up_to_chance():
	var seen := {}
	for world_seed in range(1, 9):
		tuning["sim"]["default_seed"] = world_seed
		_begin()
		assert_between(kin.rivals.luck, 0.0, 1.0)
		assert_almost_eq(theirs.colony.yields, lerpf(0.6, 1.7, kin.rivals.luck), 1e-4)
		seen[snappedf(kin.rivals.luck, 0.01)] = true
	assert_gt(seen.size(), 5)
	assert_eq(yours.colony.yields, 1.0, "yours is as strong as you make it")


func test_what_they_bring_home_is_worth_more_or_less_to_them():
	_begin()
	theirs.colony.yields = 1.5
	var before := theirs.colony.food
	theirs.colony.store_crumb()
	assert_almost_eq(theirs.colony.food - before, theirs.colony.food_per_crumb() * 1.5, 1e-4)


func test_they_have_no_worm_of_their_own_and_no_thieves():
	_begin()
	_tick(2.0)
	assert_false(theirs.raids().comes)
	assert_true(theirs.thieves().thieves.is_empty())
	assert_eq(theirs.surface.trunks.size(), yours.surface.trunks.size(), "but the same trees")


func test_the_same_seed_gives_the_same_two_colonies():
	_begin()
	_tick(20.0)
	var first := WorldState.keep(kin)
	_begin()
	_tick(20.0)
	assert_eq(WorldState.keep(kin), first)


func test_both_are_kept_and_go_on_as_they_would_have():
	_begin()
	_tick(10.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_not_null(again)
	assert_not_null(again.rivals)
	assert_same(again.rivals.world.surface.land, again.worlds[0].surface.land, "still one land")
	assert_eq(again.rivals.luck, kin.rivals.luck)
	for entrance in again.rivals.world.nest.entrances:
		assert_not_null(entrance.way, "they know the ways through their nest")
	assert_not_null(again.rivals.world.nest.way_in)
	_tick(20.0)
	for i in range(400):
		again.tick(TickInput.away())
	for which: Array in [[again.rivals.world, theirs], [again.worlds[0], yours]]:
		assert_eq(which[0].living_ants().map(func(ant: Ant) -> Vector2: return ant.position), which[1].living_ants().map(func(ant: Ant) -> Vector2: return ant.position), "and everybody does the same")
	assert_true(again.retune(tuning))
	assert_eq(again.worlds[0].surface.size, Vector2(180.0, 80.0))


func test_new_numbers_reach_them():
	_begin()
	tuning["rivals"]["yields_least"] = 0.2
	tuning["rivals"]["yields_most"] = 0.2
	tuning["rivals"]["worker_bite"] = 9.0
	tuning["movement"]["crawl_speed"] = 3.3
	assert_true(kin.retune(tuning))
	assert_almost_eq(theirs.colony.yields, 0.2, 1e-6)
	assert_eq(kin.rivals.brawl.worker_bite, 9.0)
	assert_eq(theirs.movement().crawl_speed, 3.3)
	assert_eq(yours.surface.size.x, 180.0)


func test_bad_numbers_are_refused():
	tuning["rivals"].erase("tugs_to_free")
	assert_false(Rivals.is_tuning_valid(tuning["rivals"]))
	assert_push_error("Rivals")
	assert_true(Rivals.is_tuning_valid({}), "but without any there are just none")


func test_only_the_players_ant_walks_into_the_hole_of_the_others():
	_begin()
	var ant := _outside(yours, Vector2.ZERO)
	var entrance := theirs.surface.entrances[0]
	entrance.lid = 0.0
	ant.position = entrance.place
	ant.bearing = 0.0
	ant.state = Ant.State.RETURNING
	assert_true(yours.surface.is_going_in_there(ant) or ant.position == entrance.place)
	kin.rivals.visits.update(yours, theirs, 0, kin.rivals.brawl)
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_true(theirs.nest.visitors.is_empty())


func test_each_colony_has_trails_of_its_own():
	_begin()
	var place := Vector2(90.0, 40.0)
	theirs.surface.forage_scent.lay(place, 5.0)
	assert_gt(theirs.surface.forage_scent.at(place), 0.0)
	assert_eq(yours.surface.forage_scent.at(place), 0.0)


func test_earth_that_they_carry_out_lies_on_the_same_ground():
	_begin()
	var place := theirs.surface.entrances[0].place + Vector2(4.0, 0.0)
	var before: float = yours.surface.earth.height_at(place)
	theirs.surface.pour(place, 2.0)
	assert_gt(yours.surface.earth.height_at(place), before)
	theirs.surface.pour(yours.surface.entrances[0].place, 2.0)
	assert_eq(yours.surface.earth.height_at(yours.surface.entrances[0].place), 0.0, "but none stays in anybody's hole")


func test_an_insect_belongs_to_whoever_has_hold_of_it():
	_begin()
	yours.surface.insects.clear()
	var insect := Insect.new(77, Insect.Kind.BEETLE, Vector2(90.0, 40.0), 20, 0.5)
	yours.surface.insects.append(insect)
	var a := _outside(yours, insect.position + Vector2(1.0, 0.0))
	var b := _outside(theirs, insect.position + Vector2(-1.0, 0.0))
	assert_true(yours.foods().take_hold(a, insect, yours.surface))
	yours.foods()._drag(insect, yours, 0.05)
	assert_eq(insect.holders, 1)
	assert_true(Foods.is_others(insect, theirs))
	assert_false(Foods.is_others(insect, yours))
	theirs.foods()._look_around(b, theirs)
	assert_eq(b.insect_id, -1, "the others cannot take it as well")
	theirs.foods()._drag(insect, theirs, 0.05)
	assert_eq(insect.holders, 1, "and do not count who has it")
	a.insect_id = -1
	yours.foods()._drag(insect, yours, 0.05)
	assert_false(Foods.is_others(insect, theirs), "until those have let go")


func _outside(world: World, place: Vector2) -> Ant:
	var ant := world._add_colony_ant(Ant.Caste.WORKER, world.nest.granary)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place
	return ant


# --- One worm for both ------------------------------------------------------------------------------

func _worms() -> int:
	return (1 if yours.raids().is_about() else 0) + (1 if theirs.raids().is_about() else 0)


func test_the_worm_goes_to_the_nest_that_it_smells_more():
	_begin()
	var here := yours.surface.entrances[0].place
	var there := theirs.surface.entrances[0].place
	assert_same(kin.smells_most([yours, theirs], here + Vector2(0.0, 30.0)), yours)
	assert_same(kin.smells_most([yours, theirs], there + Vector2(0.0, 30.0)), theirs)
	var middle := here.lerp(there, 0.5)
	assert_same(kin.smells_most([yours, theirs], here.lerp(there, 0.45)), yours)
	for i in range(30):
		theirs._add_colony_ant(Ant.Caste.WORKER, theirs.nest.granary)
	assert_same(kin.smells_most([yours, theirs], middle), theirs, "more ants smell more")
	for x in range(10):
		yours.surface.forage_scent.lay(here + Vector2(5.0 + x, 0.0), 1000.0)
	assert_same(kin.smells_most([yours, theirs], middle), yours, "and so do more trails")


func test_there_is_only_one_worm_on_the_land():
	_begin()
	var to_them := 0
	for i in range(20):
		yours.raids().next_in = 0.0
		_tick(0.1)
		assert_eq(_worms(), 1)
		if theirs.raids().is_about():
			to_them += 1
			assert_true(yours.raids().is_elsewhere)
			assert_almost_eq(theirs.raids().worm.head.position.distance_to(yours.surface.size / 2.0), 0.0, 105.0, "on the edge of the same land")
			yours.raids().next_in = 0.0
			_tick(0.1)
			assert_eq(_worms(), 1, "and no other one comes meanwhile")
			theirs.raids()._die(theirs)
			theirs.raids().worm = null
		else:
			yours.raids()._die(yours)
			yours.raids().worm = null
		_tick(0.1)
		assert_false(yours.raids().is_elsewhere)
		assert_gt(yours.raids().next_in, 30.0, "then the next one is due after a while")
	assert_between(to_them, 3, 17, "it goes to both")
	assert_eq(yours.raids().visits, 20, "and all of them count")


func test_the_chronicle_knows_of_every_worm():
	_begin()
	for i in range(6):
		yours.raids().next_in = 0.0
		_tick(0.1)
		for world: World in [yours, theirs]:
			if world.raids().is_about():
				world.raids()._die(world)
				world.raids().worm = null
		_tick(0.1)
	assert_eq(yours.chronicle.worms_at.size() + theirs.chronicle.worms_at.size(), 6)
	for world: World in [yours, theirs]:
		assert_gt(world.chronicle.worms_at.size(), 0)
		assert_eq(world.chronicle.worms_ended.count(Chronicle.Visit.KILLED), world.chronicle.worms_at.size())


func test_one_that_was_hungry_there_may_come_to_you():
	_begin()
	yours.raids().next_in = 0.0
	kin.rivals.world.raids().take_over(yours.raids(), theirs, Rng.new(3), Vector2(30.0, 0.6))
	var worm := theirs.raids().worm
	assert_not_null(worm)
	theirs.raids()._forget(theirs)
	assert_same(theirs.raids().hungry, worm)
	_tick(0.1)
	assert_same(yours.raids().hungry, worm)
	assert_null(theirs.raids().hungry)
	assert_almost_eq(yours.raids().next_in, float(tuning["worm"]["comes_back_after"]), 0.2)


func test_it_bites_whoever_of_yours_is_in_their_nest():
	_begin()
	_tick(0.1)
	var ant := yours.find_ant(yours.possessed_id)
	yours.go_out(ant)
	ant.is_steered = true
	ant.goes_into = 0
	kin.rivals.visits._let_in(ant, yours, theirs)
	for one: Ant in theirs.nest.ants.duplicate():
		theirs.nest.ants.erase(one)
	theirs.raids().take_over(yours.raids(), theirs, Rng.new(3), Vector2(30.0, 0.6))
	theirs.raids()._go_in(theirs, theirs.nest.entrances[0])
	theirs.movement().place(ant, theirs.nest.terrain, theirs.raids().worm.mouth())
	theirs.raids()._snap(theirs)
	assert_true(ant.was_eaten)
	_tick(0.1)
	assert_false(ant in yours.living_ants())
	assert_true(theirs.nest.remains.is_empty(), "nothing is left of it")
	assert_eq(kin.rivals.brawl.lost[0], 0, "and that was no fight")


# --- Others who settle there --------------------------------------------------------------------------

func test_when_their_queen_is_dead_others_settle_there_in_the_next_summer():
	tuning["rivals"]["settles_in"] = 3.0
	tuning["seasons"]["begins_in"] = 0
	_begin()
	_tick(0.1)
	var before := theirs
	theirs.colony.lose_queen()
	_tick(5.0)
	assert_same(kin.rivals.world, before, "not in spring")
	for world: World in [yours, theirs]:
		world.daytime.days = int(tuning["seasons"]["days"]) - 1
		world.daytime.hour = 0.998
	for i in range(200):
		if yours.seasons().current() == Seasons.Season.SUMMER:
			break
		_tick(0.5)
	assert_eq(yours.seasons().current(), Seasons.Season.SUMMER)
	assert_same(kin.rivals.world, before, "she has shut herself in first")
	_tick(4.0)
	theirs = kin.rivals.world
	assert_not_same(theirs, before)
	assert_eq(kin.rivals.generation, 2)
	assert_eq(theirs.living_ants().size(), 4, "four workers and no soldier")
	assert_true(theirs.living_ants().all(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER))
	assert_false(theirs.colony.is_queen_dead)
	assert_same(theirs.surface.land, yours.surface.land)
	assert_same(yours.surface.others, theirs.surface.ants)
	assert_ne(theirs.world_seed, before.world_seed, "in a nest of its own")
	assert_almost_eq(theirs.daytime.hour, yours.daytime.hour, 2e-4, "but for a step, because where nobody looks two are done at once")
	for ant in theirs.living_ants():
		assert_null(before.find_ant(ant.id), "with ids that nobody had before")
	_tick(5.0)
	assert_eq(kin.rivals.generation, 2, "and that is all")


func test_without_seasons_they_come_after_a_while():
	tuning["rivals"]["settles_without_seasons"] = 2.0
	_begin(Choice.without([Choice.Of.SEASONS]))
	_tick(0.1)
	theirs.colony.lose_queen()
	_tick(1.0)
	assert_eq(kin.rivals.generation, 1)
	_tick(1.5)
	assert_eq(kin.rivals.generation, 2)


func test_nobody_settles_while_the_player_looks_on():
	tuning["rivals"]["settles_without_seasons"] = 0.5
	_begin(Choice.without([Choice.Of.SEASONS]))
	_tick(0.1)
	var ant := yours.find_ant(yours.possessed_id)
	yours.go_out(ant)
	ant.position = theirs.surface.entrances[0].place + Vector2(8.0, 0.0)
	theirs.colony.lose_queen()
	for i in range(40):
		kin.tick(TickInput.new())
	assert_eq(kin.rivals.generation, 1)
	ant.position = yours.surface.entrances[0].place + Vector2(2.0, 0.0)
	for i in range(5):
		kin.tick(TickInput.new())
	assert_eq(kin.rivals.generation, 2)


func test_whoever_settles_there_is_kept():
	tuning["rivals"]["settles_without_seasons"] = 0.5
	_begin(Choice.without([Choice.Of.SEASONS]))
	_tick(0.1)
	theirs.colony.lose_queen()
	_tick(1.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.rivals.generation, 2)
	assert_true(again.retune(tuning))
	for i in range(100):
		kin.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.rivals.world.living_ants().map(func(ant: Ant) -> Vector2: return ant.position), kin.rivals.world.living_ants().map(func(ant: Ant) -> Vector2: return ant.position))
