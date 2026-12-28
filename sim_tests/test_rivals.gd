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


func test_they_have_no_worm_and_no_thieves_of_their_own():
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
