extends GutTest
# Young queens with wings, and what becomes of them (DESIGN.md §8.7). And a family from before v0.14, whose second nest lies on other land beyond the edge. What several nests on the same land have to do with each other is in test_nests.gd.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var world: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 5000.0
	tuning["nestwork"]["room_per_ant"] = 0.5
	tuning["day"]["night_share"] = 0.0
	tuning["kin"].merge({"queens_from": 5, "queens": 2}, true)
	tuning["kin"]["founding_time"] = 5.0
	tuning["flight"].merge({"after_rain": 1e9, "waits_for": 2.0, "mates_in": 1.0}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	world.swarming().since_rain = 0.0  # They come out after a rain.
	kin = Kin.of(world, tuning)


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.away())


func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		kin.tick(TickInput.away())
	return INF


func _winged() -> Array:
	return world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WINGED)


# As in a family that was kept before v0.14, when a young queen had founded a nest beyond the edge.
func _with_two() -> void:
	var theirs := Kin.with_starts(tuning)
	theirs["sim"]["default_seed"] = world.world_seed + Kin.NEXT_SEED
	theirs.erase("thieves")
	kin.worlds.append(World.from_dict(NestPlan.draw_up(world.world_seed + Kin.NEXT_SEED, true, theirs["nest_plan"]), theirs, world.choice))
	assert_true(kin.retune(tuning))
	kin.worlds[1].daytime.hour = world.daytime.hour
	_tick(1.0)
	assert_eq(kin.worlds.size(), 2)


# The player's ant outside, at the edge beyond which the other nest lies.
func _to_the_edge(of: World, way: int) -> Ant:
	var ant := of.find_ant(of.possessed_id)
	kin.tick(TickInput.new())
	if ant.scene_id == SceneSim.SceneId.NEST:
		ant.entrance_id = 0
		of.go_out(ant)
	ant.position = Vector2(of.surface.size.x - 1.0 if way > 0 else 1.0, 20.0)
	return ant


func _walk(way: int) -> TickInput:
	return TickInput.new(Vector2(way, 0.0))


# --- Queens ---------------------------------------------------------------------------------------

func test_a_strong_colony_raises_young_queens_and_they_fly_off():
	world.nest.queen.eggs = 4
	_tick(20.0)
	var royal := world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.is_royal)
	assert_eq(royal.size(), 2, "as many as there are to be")
	for larva: Colony.Larva in royal:
		larva.growth = 299.0
	assert_lt(_until(func() -> bool: return _winged().size() == 2, 10.0), INF)
	assert_lt(_until(func() -> bool: return world.surface.ants.any(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WINGED and ant.flight > 0.0), 60.0), INF, "she takes off")
	assert_lt(_until(func() -> bool: return world.flown == 2, 60.0), INF)
	assert_eq(_winged().size(), 0)


func test_a_small_colony_raises_none():
	tuning["kin"]["queens_from"] = 30
	_build()
	world.nest.queen.eggs = 4
	_tick(20.0)
	assert_false(world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_royal))


func test_they_do_not_fly_at_night_or_while_there_is_alarm():
	tuning["day"]["night_share"] = 0.3
	tuning["day"]["length"] = 1e6
	_build()
	var queen := world._add_colony_ant(Ant.Caste.WINGED, Vector2(33.0, 13.8))
	queen.age = 100.0
	world.daytime.hour = 0.85
	_tick(20.0)
	assert_eq(queen.scene_id, SceneSim.SceneId.NEST)
	assert_eq(world.flown, 0)
	world.daytime.hour = 0.4
	assert_lt(_until(func() -> bool: return world.flown == 1, 60.0), INF)


func test_a_royal_larva_eats_three_times_as_much():
	var larva := world.colony.larvae[1]
	larva.growth = 100.0
	larva.fed_for = 0.0
	var plain := Colony.Larva.new(900)
	plain.growth = 100.0
	var eaten := 10.0 - world.colony.feed_crumb([plain])
	assert_gt(eaten, 0.5)
	larva.is_royal = true
	assert_almost_eq(10.0 - world.colony.feed_crumb([larva]), eaten * 3.0, 0.01)


# --- The second nest ---------------------------------------------------------------------------------

func test_one_of_them_founds_a_nest_a_while_later():
	world.flown = 1
	_tick(1.0)
	assert_eq(world.queens_wanted, 0, "nobody else flies meanwhile")
	_tick(3.0)
	assert_eq(kin.nests.size(), 0)
	_tick(2.0)
	assert_eq(kin.worlds.size(), 1, "not on other land")
	assert_eq(kin.nests.size(), 1)
	var other := kin.nests[0]
	assert_eq(other.living_ants().size(), int(tuning["settlers_start"]["colony"]["starting_ants"]))
	assert_false(other.colony.is_queen_dead)
	assert_ne(other.world_seed, world.world_seed)
	assert_eq(kin.here, 0)
	assert_eq(world.queens_wanted, 2, "there may be more")
	assert_gt(world.queens_from_day, world.daytime.days + world.daytime.hour, "but only in another year")


func test_the_other_land_lives_on_while_nobody_looks():
	_with_two()
	var ticks := kin.worlds[1].tick_count
	_tick(1.0)
	assert_eq(kin.worlds[1].tick_count, ticks + 20)


func test_both_have_the_same_sky_and_the_same_season():
	_with_two()
	for here in [0, 1]:
		kin.here = here
		var input := TickInput.new()
		input.send_season = true
		input.send_rain = true
		kin.tick(input)
		kin.tick(TickInput.new())
		assert_almost_eq(kin.worlds[0].seasons().year, kin.worlds[1].seasons().year, 0.01)
		assert_eq(kin.worlds[0].seasons().skipped, here + 1)
		assert_gt(kin.worlds[0].weather().left, 0.0)
		assert_almost_eq(kin.worlds[0].weather().left, kin.worlds[1].weather().left, 0.1)


func test_the_player_walks_over_the_edge_and_back():
	_with_two()
	var way := kin.side
	var ant := _to_the_edge(world, way)
	ant.carried = Ant.Carried.FOOD
	_tick(1.0, _walk(-way))
	assert_eq(kin.here, 0, "away from the edge nothing happens")
	_to_the_edge(world, way)
	_tick(1.0, _walk(way))
	assert_eq(kin.here, 1)
	var other := kin.worlds[1]
	assert_eq(other.possessed_id, ant.id)
	assert_true(ant in other.surface.ants)
	assert_false(ant in world.surface.ants)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_lt(absf(ant.position.x - (0.0 if way > 0 else other.surface.size.x)), 6.0, "at the edge that faces the first")
	_to_the_edge(other, -way)
	_tick(1.0, _walk(-way))
	assert_eq(kin.here, 0)
	assert_eq(world.find_ant(world.possessed_id), ant)


func test_a_larva_goes_along():
	_with_two()
	var ant := _to_the_edge(world, kin.side)
	var larva := world.colony.larvae[0]
	world.brood().take(ant, larva)
	var here := world.colony.larvae.size()
	var there := kin.worlds[1].colony.larvae.size()
	_tick(1.0, _walk(kin.side))
	assert_eq(kin.here, 1)
	assert_eq(world.colony.larvae.size(), here - 1)
	assert_eq(kin.worlds[1].colony.larvae.size(), there + 1)
	assert_eq(ant.larva, larva)
	_tick(1.0, TickInput.new())
	assert_true(larva.is_carried)


func test_when_one_colony_dies_the_player_goes_on_in_the_other():
	_with_two()
	for ant: Ant in world.living_ants():
		world._die(ant)
	_tick(0.1, TickInput.new())
	assert_true(world.colony.is_dead)
	assert_eq(kin.here, 1)
	assert_not_null(kin.world().find_ant(kin.world().possessed_id))
	assert_false(kin.world().colony.is_dead)


func test_with_only_one_there_is_an_edge_and_no_more():
	var ant := _to_the_edge(world, kin.side)
	_tick(1.0, _walk(kin.side))
	assert_eq(kin.here, 0)
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)


# --- Keeping them ---------------------------------------------------------------------------------------

func test_both_are_kept():
	_with_two()
	_to_the_edge(world, kin.side)
	_tick(1.0, _walk(kin.side))
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.worlds.size(), 2)
	assert_eq(again.here, 1)
	assert_eq(again.side, kin.side)
	assert_eq(again.worlds[0].living_ants().size(), world.living_ants().size())
	for i in range(100):
		again.tick(TickInput.away())
	assert_true(again.retune(tuning))
	assert_null(WorldState.give_back_kin(WorldState.keep(world)), "a World is no Kin")


func test_the_same_seed_gives_the_same_family():
	var families := []
	for i in range(2):
		_build()
		_with_two()
		_tick(30.0)
		families.append([Fingerprint.of(kin.worlds[0]), Fingerprint.of(kin.worlds[1])])
	assert_true(families[0] == families[1])


func test_it_refuses_bad_numbers():
	tuning["kin"]["queens"] = 1.5
	assert_null(Kin.of(world, tuning))
	assert_push_error("queens")
