extends GutTest
# Several nests of one colony on the same land (DESIGN.md §8.12): how one is founded, who lives where, and what goes to and fro between them.

const Founder := preload("res://sim_tests/founder.gd")
const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var first: World
var second: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("rivals")
	tuning.erase("garden")
	tuning.erase("thieves")
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["day"]["night_share"] = 0.0
	tuning["weather"]["interval"] = 1e9
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 2, "starting_larvae": 6, "starting_food": 400}, true)
	tuning["kin"]["founding_time"] = 1.0
	# These tests reckon with numbers of their own, so that those of the game can be changed.
	tuning["nests"].merge({"looks_every": 1.0, "ants_per_mover": 5.0, "least_workers": 2.0, "differs_by": 2.0}, true)
	_build()


func _build() -> void:
	first = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	kin = Kin.of(first, tuning)
	second = null


# With a second nest that a young queen has founded whom nobody steered.
func _with_two() -> void:
	first.flown = 1
	_tick(1.5)
	assert_eq(kin.nests.size(), 1)
	second = kin.nests[0]


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input if input != null else TickInput.away())


func _until(is_so: Callable, seconds: float, input: TickInput = null) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		kin.tick(input if input != null else TickInput.away())
	return INF


# Nobody goes over by themselves.
func _nobody_moves() -> void:
	kin.commuting.is_on = false


func _yours() -> Ant:
	return kin.home().find_ant(kin.home().possessed_id)


# The player's ant outside, at this place, by the thumb.
func _outside(place: Vector2) -> Ant:
	kin.tick(TickInput.new())
	var ant := _yours()
	if ant.scene_id == SceneSim.SceneId.NEST:
		ant.entrance_id = 0
		kin.home().go_out(ant)
	ant.position = place
	return ant


# By the thumb down this hole.
func _walk_into(hole: Entrance) -> void:
	var ant := _outside(hole.place + Vector2(-2.0, 0.0))
	_until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 4.0, TickInput.new(Vector2.RIGHT))


# --- A second nest --------------------------------------------------------------------------------

func test_it_lies_on_the_same_land_and_is_the_same_colony():
	var at := first.surface.entrances[0].place
	_with_two()
	var there := second.surface.entrances[0].place
	assert_gte(there.distance_to(at), Founding.FROM_OWN)
	assert_same(second.surface.land, first.surface.land)
	assert_true(second.surface.entrances[0] in first.surface.land.holes)
	assert_same(second.surface.forage_scent, first.surface.forage_scent, "there is one trail for all of them")
	assert_same(second.surface.alarm_scent, first.surface.alarm_scent)
	assert_not_same(second.nest.forage_scent, first.nest.forage_scent)
	assert_false(second.is_rival())
	assert_true(second.is_kin)
	assert_eq(second.living_ants().size(), int(tuning["settlers_start"]["colony"]["starting_ants"]))
	assert_false(second.colony.is_queen_dead)
	assert_almost_eq(second.daytime.hour, first.daytime.hour, 2e-4, "but for a step, because where nobody looks two are done at once")
	assert_eq(kin.home(), first, "the player stays where it was")
	for ant in second.living_ants():
		assert_between(ant.id, World.FIRST_OF_KIN, World.FIRST_OF_KIN * 2 - 1, "nobody has the same id twice")
	assert_ne(second.nest.queen.ant_id, first.nest.queen.ant_id)


func test_outside_nothing_happens_twice():
	_with_two()
	first.surface.forage_scent.lay(Vector2(20.0, 20.0), 100.0)
	var alone := World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	alone.surface.forage_scent.lay(Vector2(20.0, 20.0), 100.0)
	for i in range(400):
		alone.tick(TickInput.away())
	_tick(20.0)
	assert_almost_eq(first.surface.forage_scent.at(Vector2(20.0, 20.0)), alone.surface.forage_scent.at(Vector2(20.0, 20.0)), 0.5, "scent fades once in a tick")


func test_there_is_only_as_much_room_as_there_is():
	for i in range(12):
		kin._found()
	assert_between(kin.nests.size(), 1, Kin.MOST_NESTS - 1)
	var holes: Array[Vector2] = []
	for one in kin.all_here():
		holes.append(one.surface.entrances[0].place)
	for i in range(holes.size()):
		for k in range(i):
			assert_gte(holes[i].distance_to(holes[k]), Founding.FROM_OWN)
	gut.p("%d nests on land of %s tiles" % [holes.size(), first.surface.size])


# --- Who lives where --------------------------------------------------------------------------------

func test_whoever_you_steer_into_the_other_nest_lives_there():
	_with_two()
	_nobody_moves()
	var before := first.living_ants().size()
	var there := second.living_ants().size()
	_walk_into(second.surface.entrances[0])
	assert_same(kin.home(), second)
	assert_same(kin.world(), second)
	var ant := _yours()
	assert_true(ant in second.nest.ants)
	assert_true(ant.is_steered)
	assert_eq(first.living_ants().size(), before - 1)
	assert_eq(second.living_ants().size(), there + 1)
	assert_eq(first.possessed_id, -1)
	_walk_into(first.surface.entrances[0])
	assert_same(kin.home(), first, "and back again")
	assert_eq(first.living_ants().size(), before)


func test_what_you_have_in_your_jaws_comes_with_you():
	_with_two()
	_nobody_moves()
	var larva := first.colony.larvae[0]
	var ant := _outside(first.surface.entrances[0].place + Vector2(3.0, 0.0))
	first.brood().take(ant, larva)
	larva.scene_id = SceneSim.SceneId.SURFACE
	var here := first.colony.larvae.size()
	var there := second.colony.larvae.size()
	_walk_into(second.surface.entrances[0])
	assert_eq(first.colony.larvae.size(), here - 1)
	assert_eq(second.colony.larvae.size(), there + 1)
	assert_true(larva in second.colony.larvae)
	assert_same(_yours().larva, larva)
	assert_eq(larva.scene_id, SceneSim.SceneId.NEST)


func test_those_who_walk_behind_you_come_too():
	_with_two()
	_nobody_moves()
	var ant := _outside(second.surface.entrances[0].place + Vector2(-5.0, 0.0))
	var two: Array[Ant] = []
	for one: Ant in first.nest.ants.duplicate():
		if two.size() < 2 and one.caste == Ant.Caste.WORKER:
			one.state = Ant.State.IDLE
			one.carried = Ant.Carried.NOTHING
			first.leading().take_along(one, ant)
			first.go_out(one)
			one.position = ant.position + Vector2(-1.0 - two.size(), 0.3)
			two.append(one)
	assert_eq(first.leading().row.size(), 2)
	_until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 6.0, TickInput.new(Vector2.RIGHT))
	assert_same(kin.home(), second)
	assert_lt(_until(func() -> bool: return two.all(func(one: Ant) -> bool: return one in second.nest.ants), 10.0, TickInput.new()), INF)
	assert_true(first.leading().row.is_empty())


func test_the_button_leads_to_the_queen_of_the_nest_you_are_in():
	_with_two()
	_nobody_moves()
	_walk_into(second.surface.entrances[0])
	var input := TickInput.new()
	input.go_on = true
	for i in range(4):
		kin.tick(input)
		_tick(0.1, TickInput.new())
		if _yours() == second.nest.queen.walker:
			break
	assert_not_null(second.nest.queen.walker)
	assert_same(_yours(), second.nest.queen.walker)
	assert_null(first.nest.queen.walker)


# --- To and fro ---------------------------------------------------------------------------------------

func test_a_nest_with_too_few_workers_gets_some():
	_with_two()
	first.colony.larvae.clear()
	second.colony.larvae.clear()
	first.colony.food = 0.0
	first.nest.share_out(0.0)
	for i in range(10):
		first._add_colony_ant(Ant.Caste.WORKER, first.nest.granary)
	for ant: Ant in second.nest.ants.duplicate():
		if second.living_ants().size() > 2:
			second.nest.ants.erase(ant)
	var took := _until(func() -> bool: return kin.commuting.moved[Commuting.Cargo.NOTHING] >= 1, 200.0)
	assert_lt(took, INF, "after %.0f s" % took)
	assert_gte(second.living_ants().size(), 3)


func test_brood_goes_to_where_there_is_room_for_it():
	_with_two()
	second.colony.larvae.clear()
	second.colony.is_queen_dead = true
	for i in range(6):
		var larva := first.colony.add_larva()
		larva.place = first.nest.floor_below(first.nest.nursery)
		larva.bed = i
	var took := _until(func() -> bool: return kin.commuting.moved[Commuting.Cargo.LARVA] >= 1, 200.0)
	assert_lt(took, INF, "after %.0f s" % took)
	assert_gte(second.colony.larvae.size(), 1)
	for larva in second.colony.larvae:
		assert_false(larva in first.colony.larvae)


func test_food_goes_to_where_it_is_missing():
	_with_two()
	first.colony.larvae.clear()
	second.colony.larvae.clear()
	second.colony.food = 0.0
	second.nest.share_out(0.0)
	var took := _until(func() -> bool: return kin.commuting.moved[Commuting.Cargo.CRUMB] >= 2, 300.0)
	assert_lt(took, INF, "after %.0f s" % took)


func test_nobody_goes_over_while_there_is_alarm_or_in_winter():
	_nobody_moves()
	_with_two()
	for i in range(15):
		first._add_colony_ant(Ant.Caste.WORKER, first.nest.granary)
	second.nest.is_alarmed = true
	kin.commuting._look(kin.living())
	assert_eq(Commuting._under_way(first), 0)
	second.nest.is_alarmed = false
	second.nest.is_winter = true
	kin.commuting._look(kin.living())
	assert_eq(Commuting._under_way(first), 0)
	second.nest.is_winter = false
	kin.commuting._look(kin.living())
	assert_eq(Commuting._under_way(first), 1)


func test_with_a_single_nest_nobody_goes_anywhere():
	for i in range(15):
		first._add_colony_ant(Ant.Caste.WORKER, first.nest.granary)
	_tick(5.0)
	assert_eq(Commuting._under_way(first), 0)


# --- On foot -------------------------------------------------------------------------------------------

# A place far enough from every hole.
func _free_place() -> Vector2:
	var surface := first.surface
	for y in range(10, int(surface.size.y) - 10, 3):
		for x in range(10, int(surface.size.x) - 10, 3):
			if Founding.has_room_for_nest(Vector2(x, y), surface):
				return Vector2(x, y)
	return Vector2.INF


func test_far_from_home_a_worker_can_break_the_ground_open():
	kin.tick(TickInput.new())
	var ant := _outside(first.surface.entrances[0].place + Vector2(5.0, 0.0))
	assert_ne(first.deed(), Handling.Deed.BREAK_GROUND, "not beside the nest that there is")
	ant.position = _free_place()
	assert_eq(first.deed(), Handling.Deed.BREAK_GROUND)
	ant.carried = Ant.Carried.FOOD
	assert_ne(first.deed(), Handling.Deed.BREAK_GROUND, "not with something in its jaws")
	ant.carried = Ant.Carried.NOTHING
	assert_lt(_until(func() -> bool: return kin.nests.size() == 1, 12.0, _held()), INF)
	second = kin.nests[0]
	assert_same(kin.home(), second)
	assert_same(_yours(), ant)
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST)
	assert_true(second.is_unsettled)
	assert_true(second.colony.is_queen_dead)
	assert_false(second in kin.living())


func _held() -> TickInput:
	var input := TickInput.new()
	input.act = true
	return input


func test_a_tap_is_not_enough():
	var ant := _outside(_free_place())
	for i in range(10):
		kin.tick(_held())
		kin.tick(TickInput.new())
	assert_eq(kin.nests.size(), 0)
	assert_eq(ant.closing_time, 0.0)


# A hole that has been dug on foot, with the player's ant in it.
func _on_foot() -> void:
	_outside(_free_place())
	assert_lt(_until(func() -> bool: return kin.nests.size() == 1, 12.0, _held()), INF)
	second = kin.nests[0]


# So many of the brood of the first nest lie in the second one.
func _lay_brood(count: int) -> void:
	for i in range(count):
		var larva := first.colony.larvae[0]
		first.colony.larvae.erase(larva)
		second.colony.adopt(larva)
		larva.is_carried = false
		larva.carrier_id = -1
		larva.scene_id = SceneSim.SceneId.NEST
		larva.place = second.nest.floor_below(Vector2(second.nest.entrances[0].x, 1.0)) - Vector2(0.0, 0.2)


func test_with_three_larvae_the_others_move_in():
	_on_foot()
	_lay_brood(2)
	_tick(1.0, TickInput.new())
	assert_true(second.is_unsettled)
	_lay_brood(1)
	_tick(0.2, TickInput.new())
	assert_false(second.is_unsettled)
	assert_true(second in kin.living())
	var took := _until(func() -> bool: return second.living_ants().size() >= 3, 300.0, TickInput.new())
	assert_lt(took, INF, "after %.0f s" % took)
	assert_true(second.colony.is_queen_dead, "it has no queen")
	assert_false(second.colony.is_dead)


func test_with_one_it_takes_a_while():
	_on_foot()
	_lay_brood(1)
	_tick(Kin.MOVES_IN_AFTER - 5.0, TickInput.new())
	assert_true(second.is_unsettled)
	_tick(10.0, TickInput.new())
	assert_false(second.is_unsettled)


func test_a_hole_that_nobody_wants_falls_in():
	_on_foot()
	_walk_into(first.surface.entrances[0])
	assert_same(kin.home(), first)
	assert_eq(kin.nests.size(), 1)
	_tick(Kin.FALLS_IN_AFTER + 2.0)
	assert_eq(kin.nests.size(), 0)
	assert_false(second.nest.entrances[0] in first.surface.land.holes)


func test_if_your_ant_dies_there_alone_you_go_on_at_home():
	_on_foot()
	var ant := _yours()
	second._die(ant)
	_tick(0.2, TickInput.new())
	assert_same(kin.home(), first)
	assert_not_null(_yours())
	_tick(Kin.FALLS_IN_AFTER + 1.0, TickInput.new())
	assert_eq(kin.nests.size(), 0)


func test_whoever_is_left_there_goes_home():
	_on_foot()
	var ant := _yours()
	var other := first.nest.ants[0]
	first.go_on_as(other)
	kin.lives_with = null
	second.possessed_id = -1
	ant.is_steered = false
	second._foraging.take_over(ant)
	var took := _until(func() -> bool: return ant in first.living_ants(), 200.0)
	assert_lt(took, INF, "after %.0f s" % took)
	_tick(2.0)
	assert_eq(kin.nests.size(), 0, "and the hole falls in")


# --- By a young queen -------------------------------------------------------------------------------------

# One that has mated, by the thumb, on this place.
func _queen_at(place: Vector2) -> Ant:
	kin.tick(TickInput.new())
	var old := _yours()
	first._foraging.take_over(old)
	var queen := first._add_colony_ant(Ant.Caste.WINGED, first.nest.granary)
	queen.mated = 1.0
	queen.entrance_id = 0
	first.go_out(queen)
	queen.position = place
	first.possessed_id = queen.id
	kin.tick(TickInput.new())
	first.swarming().bird_in = 1e9
	return queen


func test_a_young_queen_founds_one_on_her_own_land():
	var place := _free_place()
	var queen := _queen_at(place)
	assert_eq(first.deed(), Handling.Deed.SHED_WINGS)
	kin.tick(_held())
	_tick(0.1, TickInput.new())
	assert_eq(kin.nests.size(), 1)
	second = kin.nests[0]
	assert_same(kin.home(), second)
	assert_same(_yours(), queen)
	assert_true(queen.is_wingless)
	assert_not_null(second.founding)
	assert_null(first.founding, "at home everything goes on")
	assert_true(second.surface.is_wild)


func test_beside_a_nest_she_flies_on():
	var queen := _queen_at(first.surface.entrances[0].place + Vector2(8.0, 0.0))
	assert_eq(first.deed(), Handling.Deed.TAKE_OFF)
	assert_eq(kin.nests.size(), 0)
	assert_false(queen.is_wingless)


func test_her_first_worker_makes_it_a_nest_like_any_other():
	_queen_at(_free_place())
	kin.tick(_held())
	kin.tick(TickInput.new())
	second = kin.nests[0]
	var founder := Founder.new(kin)
	founder.eggs = 3
	for i in range(20 * 300):
		founder.go_on()
		if second.founding == null:
			break
	assert_null(second.founding)
	assert_true(second in kin.living())
	assert_false(second.colony.is_queen_dead)
	assert_eq(second.living_ants().size(), 1)
	assert_same(_yours(), second.nest.queen.walker, "you are still her")


func test_if_she_dies_the_player_goes_on_at_home():
	var queen := _queen_at(_free_place())
	kin.tick(_held())
	_tick(0.5, TickInput.new())
	assert_eq(kin.nests.size(), 1)
	second = kin.nests[0]
	second._die(queen)
	_tick(0.2, TickInput.new())
	assert_eq(kin.nests.size(), 0)
	assert_same(kin.home(), first)
	assert_not_null(_yours())


# --- Together --------------------------------------------------------------------------------------------

func test_an_insect_is_dragged_by_ants_of_both():
	_with_two()
	_nobody_moves()
	first.surface.insects.clear()
	var at := first.surface.entrances[0].place + Vector2(10.0, 0.0)
	var insect := Insect.new(9999, Insect.Kind.BEETLE, at, 6, 0.5)
	first.surface.insects.append(insect)
	var crew: Array[Ant] = []
	for world: World in [second, first]:
		var ant := world._add_colony_ant(Ant.Caste.WORKER, world.nest.granary)
		ant.entrance_id = 0
		world.go_out(ant)
		ant.position = at + Vector2(0.5, 0.5)
		assert_true(world.foods().take_hold(ant, insect, world.surface))
		crew.append(ant)
	assert_ne(crew[0].hold, crew[1].hold, "each has a place of its own")
	kin.tick(TickInput.away())
	assert_eq(insect.holders, 2)
	assert_eq(insect.nest, 0)
	var before := insect.position
	_tick(1.0)
	assert_lt(insect.position.x, before.x, "to the nest whose ants had it first")


func test_the_worm_goes_to_one_of_them_and_ants_of_the_others_run_from_it_outside():
	_with_two()
	_nobody_moves()
	var goal := second.surface.entrances[0].place
	first.raids().next_in = 0.0
	first.raids().asks_where = true
	kin._chance = Rng.new(1)
	second.take_worm(first.raids(), goal + Vector2(24.0, 0.0))
	kin._worm_is_with = second
	assert_true(second.raids().is_about())
	assert_true(first.raids().is_elsewhere)
	_tick(4.0)
	assert_same(first.worm_is_with, second)
	var worm := second.raids().worm
	assert_eq(worm.head.scene_id, SceneSim.SceneId.SURFACE)
	var ant := first._add_colony_ant(Ant.Caste.WORKER, first.nest.granary)
	ant.entrance_id = 0
	first.go_out(ant)
	ant.position = worm.mouth() + Vector2(2.5, 0.0)
	kin.tick(TickInput.away())
	assert_eq(ant.state, Ant.State.FLEEING)
	var soldier := first._add_colony_ant(Ant.Caste.SOLDIER, first.nest.granary)
	soldier.entrance_id = 0
	first.go_out(soldier)
	soldier.position = worm.nearest_part(worm.mouth() + Vector2(1.0, 0.4), SceneSim.SceneId.SURFACE) + Vector2(0.4, 0.3)
	soldier.is_daring = true
	var health := worm.health
	_tick(0.4)
	assert_lt(worm.health, health, "and a soldier bites it")


func test_whoever_is_eaten_outside_is_gone_from_its_own_nest():
	_with_two()
	_nobody_moves()
	var ant := first._add_colony_ant(Ant.Caste.WORKER, first.nest.granary)
	ant.entrance_id = 0
	first.go_out(ant)
	ant.health = 0.0
	ant.was_eaten = true
	_tick(0.1)
	assert_false(ant in first.living_ants())


func test_news_reach_you_in_the_other_nest():
	_with_two()
	_nobody_moves()
	_walk_into(second.surface.entrances[0])
	var ant := first.nest.ants[0]
	for i in range(40):
		first.alarm().raise(ant, first)
		kin.tick(TickInput.new())
	assert_true(first.nest.is_alarmed)
	assert_eq(first.messenger().told, Messenger.News.NOTHING, "it takes as long as an ant takes for the way")
	var took := 0.0
	while took < 60.0 and first.messenger().told != Messenger.News.ALARM:
		first.alarm().raise(ant, first)
		_tick(0.25, TickInput.new())
		took += 0.25
	assert_eq(first.messenger().told, Messenger.News.ALARM, "after %.0f s" % took)
	assert_gt(took, 3.0)
	var way := first.messenger().points_to(first)
	assert_almost_eq(way.x, second.nest.entrances[0].x, 0.01, "out of this nest first")
	assert_same(kin.who_told(), first)


func test_and_the_other_way_round_even_when_somebody_has_been_born_there():
	_with_two()
	_nobody_moves()
	second._add_colony_ant(Ant.Caste.WORKER, second.nest.granary)
	_outside(first.surface.entrances[0].place + Vector2(3.0, 0.0))
	kin.tick(TickInput.new())
	assert_eq(second.possessed_id, -1, "nobody there is yours")
	assert_same(second.yours(), _yours())
	var ant := second.nest.ants[0]
	var took := 0.0
	while took < 60.0 and second.messenger().told != Messenger.News.ALARM:
		second.alarm().raise(ant, second)
		_tick(0.25, TickInput.new())
		took += 0.25
	assert_eq(second.messenger().told, Messenger.News.ALARM, "after %.0f s" % took)
	assert_eq(second.messenger().points_to(second), second.surface.nearest_entrance(_yours().position).place, "to its hole")


func test_what_happens_to_somebody_elses_ant_is_no_news():
	_with_two()
	_nobody_moves()
	kin.tick(TickInput.new())
	var ant := second.nest.ants[0]
	second.go_out(ant)
	first.drain_events()
	second.kill(ant)
	kin.tick(TickInput.new())
	var told := first.drain_events().map(func(event: SimEvent) -> int: return event.type)
	assert_true(SimEvent.Type.ANT_DIED in told, "one sees it on the shared ground")
	assert_false(SimEvent.Type.POSSESSED_ANT_DIED in told)


# --- The end, and keeping them ---------------------------------------------------------------------------

func test_when_the_first_nest_dies_the_player_goes_on_in_another():
	_with_two()
	for ant: Ant in first.living_ants():
		first._die(ant)
	_tick(0.2, TickInput.new())
	assert_true(first.colony.is_dead)
	assert_same(kin.home(), second)
	assert_not_null(_yours())
	var hour := first.daytime.hour
	_tick(5.0)
	assert_gt(first.daytime.hour, hour, "the land goes on living")


func test_if_only_a_young_queen_is_left_here_you_go_on_in_another_nest_or_as_the_queen():
	_with_two()
	_nobody_moves()
	for ant: Ant in first.living_ants():
		if ant.id != first.possessed_id:
			first._die(ant)
	first._add_colony_ant(Ant.Caste.WINGED, first.nest.granary)
	first._die(_yours())
	_tick(0.2, TickInput.new())
	assert_same(kin.home(), second)
	assert_not_null(_yours())
	# And if there is no other ant at all.
	kin.lives_with = null
	for ant: Ant in second.living_ants():
		second._die(ant)
	first.possessed_id = -1
	_tick(0.2, TickInput.new())
	assert_eq(first.possessed_id, first.nest.queen.ant_id)
	assert_true(first.nest.queen.is_led())


func test_it_is_over_when_nobody_lives_anywhere():
	_with_two()
	for world: World in [first, second]:
		for ant: Ant in world.living_ants():
			world._die(ant)
	_tick(0.3, TickInput.new())
	assert_true(kin.is_over())


func test_a_covered_hole_takes_a_moment_there_too():
	_with_two()
	_nobody_moves()
	var hole := second.surface.entrances[0]
	hole.lid = 1.0
	first.surface.pushes_through = 0.5
	var ant := _outside(hole.place + Vector2(-hole.radius - 0.3, 0.0))
	_until(func() -> bool: return ant.pushes_for > 0.0, 2.0, TickInput.new(Vector2.RIGHT))
	assert_gt(ant.pushes_for, 0.0)
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_lt(_until(func() -> bool: return ant.scene_id == SceneSim.SceneId.NEST, 3.0, TickInput.new(Vector2.RIGHT)), INF)
	assert_same(kin.home(), second)


func test_one_that_dies_out_is_gone():
	_with_two()
	for ant: Ant in second.living_ants():
		second._die(ant)
	_tick(0.2)
	assert_eq(kin.nests.size(), 0)
	assert_false(second.nest.entrances[0] in first.surface.land.holes)


func test_all_of_them_are_kept():
	_with_two()
	_walk_into(second.surface.entrances[0])
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_eq(again.nests.size(), 1)
	assert_same(again.home(), again.nests[0])
	assert_same(again.nests[0].surface.land, again.worlds[0].surface.land)
	assert_same(again.nests[0].surface.forage_scent, again.worlds[0].surface.forage_scent)
	assert_eq(again.nests[0].living_ants().size(), second.living_ants().size())
	assert_not_null(again.home().find_ant(again.home().possessed_id))
	for i in range(100):
		again.tick(TickInput.away())
	assert_true(again.retune(tuning))


func test_the_same_seed_gives_the_same():
	var seen := []
	for i in range(2):
		_build()
		_with_two()
		_tick(60.0)
		seen.append([Fingerprint.of(first), Fingerprint.of(second)])
	assert_true(seen[0] == seen[1])


func test_where_nobody_looks_a_step_stands_for_two():
	_with_two()
	kin.tick(TickInput.new())
	var clock := second.tick_count
	var strides := {}
	for i in range(40):
		kin.tick(TickInput.new())
		strides[second.stride] = true
		assert_eq(first.stride, 1)
	assert_true(strides.has(2))
	assert_between(second.tick_count - clock, 39, 41)
	_outside(second.surface.entrances[0].place + Vector2(5.0, 0.0))
	_tick(0.3, TickInput.new())
	assert_eq(second.stride, 1, "unless the player's ant is close by")


func test_it_refuses_bad_numbers():
	tuning["nests"]["looks_every"] = 0.0
	assert_null(Kin.of(first, tuning))
	assert_push_error("looks_every")
