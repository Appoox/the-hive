extends GutTest
# Ants that eat themselves fat in autumn and live on that in winter (sim/fat.gd), a brood that pauses, and whether the colony can rest until spring
# (sim/rest.gd, DESIGN.md §10.6).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const AUTUMN := 2.05
const WINTER := 3.15

var tuning: Dictionary
var world: World
var nest: NestSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 10, "starting_soldiers": 2, "starting_food": 600, "starting_larvae": 0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["day"]["length"] = 600.0
	tuning["seasons"].merge({"days": 1.0, "winter_growth": 0.0, "winter_ages": 0.3, "winter_hunger": 0.7}, true)
	tuning["fat"].merge({"fat_crumbs": 1.0, "stay_in_store": 0.2}, true)
	tuning.erase("roof")
	_build(AUTUMN)


# A colony that begins at this time of the year.
func _build(year: float) -> void:
	tuning["seasons"]["begins_in"] = year
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	for ant in nest.ants:
		ant.reserve = ant.full_reserve


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


func _larva(id: int, growth: float) -> Colony.Larva:
	var larva := Colony.Larva.new(id)
	larva.growth = growth
	larva.fed_for = 40.0
	larva.grows_for = 40.0
	world.colony.larvae.append(larva)
	world.brood().put_to_bed(larva, world.colony, nest)
	return larva


func _round_ones() -> int:
	return nest.ants.filter(func(ant: Ant) -> bool: return world.fat().share(ant, world.colony) >= 0.9).size()


# --- Fat -------------------------------------------------------------------------------------------

func test_in_autumn_they_get_round_one_after_the_other():
	assert_eq(_round_ones(), 0)
	_tick(60.0)
	var first := _round_ones()
	assert_between(first, 1, 7, "not all at once")
	_tick(420.0)
	assert_gt(_round_ones(), first)
	assert_eq(_round_ones(), nest.ants.size(), "and in the end all of them")
	assert_almost_eq(world.fat().share_of(nest.ants, world.colony), 1.0, 0.05)


func test_at_other_times_they_only_eat_when_they_are_hungry():
	_build(1.1)
	_tick(120.0)
	assert_eq(world.fat().share_of(nest.ants, world.colony), 0.0)
	assert_eq(world.fat().room(nest.ants[0], world.colony), 0.0)


func test_something_stays_in_the_stores_for_the_hungry():
	world.colony.food = 60.0
	nest.stores[0].food = 60.0
	tuning["fat"]["stay_in_store"] = 0.4
	world.retune(tuning)
	world.colony.is_queen_dead = true  # Nobody else eats of it.
	for ant in nest.ants:
		ant.full_reserve = 1e6
		ant.reserve = 1e6
	_tick(480.0)
	# Ten ants leave four crumbs, or a little less if two go at the same time.
	assert_between(world.colony.crumbs_stored(), 2, 4)
	assert_eq(_round_ones() + world.colony.crumbs_stored(), 6)


func test_in_winter_they_live_on_it():
	_build(WINTER)
	var fat: Ant = nest.ants[1]
	var thin: Ant = nest.ants[2]
	fat.fat = 10.0
	fat.full_reserve = 300.0
	fat.reserve = 300.0
	thin.full_reserve = 300.0
	thin.reserve = 300.0
	_tick(100.0)
	assert_eq(fat.reserve, 300.0, "nothing of what it needs otherwise is gone")
	assert_almost_eq(fat.fat, 10.0 - 100.0 * 0.7 * world.colony.upkeep(), 0.1)
	assert_almost_eq(thin.reserve, 230.0, 1.0)


func test_one_crumb_lasts_a_whole_winter():
	assert_gt(world.colony.food_per_crumb() * float(tuning["fat"]["fat_crumbs"]), 600.0 * 0.7 * world.colony.upkeep())


# An ant with something sweet in its crop gives it to one that is not round yet, although that is not hungry.
func test_they_pass_it_on_to_those_that_are_thin():
	world.colony.food = 0.0
	nest.stores[0].food = 0.0
	var giver: Ant = nest.ants[1]
	var taker: Ant = nest.ants[2]
	giver.fat = 10.0
	giver.crop = 15.0
	taker.id = 0  # Its turn comes first.
	world.movement().place(giver, nest.terrain, nest.floor_below(Vector2(33.0, 5.0)))
	world.movement().place(taker, nest.terrain, nest.floor_below(Vector2(33.8, 5.0)))
	world.fat().update(world)
	world.eating()._pass_on(giver, taker, world)
	assert_almost_eq(taker.fat, 10.0, 0.1)
	assert_almost_eq(giver.crop, 5.0, 0.2)


# --- Everything goes slowly ------------------------------------------------------------------------------

func test_the_brood_neither_grows_nor_eats_in_winter():
	_build(WINTER)
	var larva := _larva(900, 120.0)
	var pupa := _larva(901, 250.0)
	var old: Ant = nest.ants[3]
	old.age = 0.0
	_tick(100.0)
	assert_almost_eq(larva.growth, 120.0, 0.01)
	assert_almost_eq(larva.fed_for, 40.0, 0.01)
	assert_almost_eq(pupa.growth, 250.0, 0.01)
	assert_almost_eq(old.age, 30.0, 0.5, "and ants grow old more slowly")
	_build(0.3)
	larva = _larva(900, 120.0)
	_tick(10.0)
	assert_almost_eq(larva.growth, 130.0, 0.1)


# --- Rest ------------------------------------------------------------------------------------------------

# Nobody lets any cold in: the shaft is closed below the first chamber's ceiling, and all is warm.
func _close_shafts() -> void:
	for entrance in nest.entrances:
		var plug: Closing.Plug = world.wintering()._place_in(entrance, world)
		assert_not_null(plug)
		world.closing().close(plug, world)


func test_only_in_winter():
	assert_eq(world.rest().look(world), Rest.Matter.NOT_WINTER)
	_build(3.99)
	_tick(0.5)
	assert_eq(world.rest().look(world), Rest.Matter.NOT_WINTER, "it is over in a moment")


func test_what_is_the_matter_one_after_the_other():
	_build(WINTER)
	_tick(2.0)
	assert_eq(world.rest().look(world), Rest.Matter.OPEN_SHAFT)
	assert_almost_eq(world.rest().place.x, nest.entrances[0].x, 0.01)
	_close_shafts()
	_tick(3.0)
	assert_eq(world.rest().look(world), Rest.Matter.NONE)
	var larva := _larva(900, 120.0)
	world.frost().is_any = true
	for index in range(world.frost().felt.size()):
		world.frost().felt[index] = 0.6
	assert_eq(world.rest().look(world), Rest.Matter.COLD_BROOD)
	assert_eq(world.rest().place, larva.place)
	world.frost().felt.fill(0.0)
	assert_eq(world.rest().look(world), Rest.Matter.NONE)
	var ant: Ant = nest.ants[4]
	ant.reserve = ant.full_reserve * 0.1
	nest.crumbs_to_spare = 0
	nest.has_meat = false
	assert_eq(world.rest().look(world), Rest.Matter.HUNGER)
	assert_eq(world.rest().place, ant.position)
	nest.crumbs_to_spare = 20
	assert_eq(world.rest().look(world), Rest.Matter.NONE, "it can go and eat")
	nest.is_alarmed = true
	assert_eq(world.rest().look(world), Rest.Matter.DANGER)
	nest.is_alarmed = false
	nest.ants.erase(ant)
	ant.scene_id = SceneSim.SceneId.SURFACE
	world.surface.ants.append(ant)
	assert_eq(world.rest().look(world), Rest.Matter.OUTSIDE)
	assert_eq(world.rest().scene_id, SceneSim.SceneId.SURFACE)


func test_a_roof_is_as_good_as_earth_in_the_shaft():
	_build(WINTER)
	_tick(2.0)
	assert_eq(world.rest().look(world), Rest.Matter.OPEN_SHAFT)
	nest.entrances[0].draught = 0.2
	assert_eq(world.rest().look(world), Rest.Matter.NONE)


func test_it_is_kept_and_without_the_section_nobody_gets_round():
	_tick(200.0)
	assert_gt(_round_ones(), 0)
	var kept := WorldState.give_back(WorldState.keep(world))
	assert_eq(kept.fat().share_of(kept.nest.ants, kept.colony), world.fat().share_of(nest.ants, world.colony))
	assert_eq(kept.eating().fat, kept.fat())
	assert_false(Fat.is_tuning_valid({"fat_crumbs": 0.0, "stay_in_store": 0.0}))
	assert_push_error("fat_crumbs")
	tuning.erase("fat")
	_build(AUTUMN)
	_tick(200.0)
	assert_eq(_round_ones(), 0)
