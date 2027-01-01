extends GutTest
# How the rivals come to you (DESIGN.md §9.2): their scout, their raids, and one who fills your hole.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var raiding: Raiding
var hole: Entrance


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["nestwork"]["dig_chance"] = 0.0
	for section in ["waste", "paving", "roof", "resin", "aphids", "litter"]:
		tuning.erase(section)  # Nobody has anything to do outside.
	tuning["raiding"]["fills_chance"] = 0.0
	# These tests reckon with numbers of their own, so that those of the game can be changed.
	tuning["raiding"].merge({"from_day": 0, "raids_from": 1.3, "counts_as": 4.5, "soldier_seen_as": 2.0, "raid_share": 0.45, "if_nothing_lacks": 1.4, "at_moment": 0.75, "for_revenge": 0.75, "food_low": 3.0, "brood_low": 0.25}, true)
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	raiding = kin.rivals.raiding
	hole = yours.surface.entrances[0]
	for world: World in [yours, theirs]:
		world.surface.entrances[0].roof.clear()
		world.surface.entrances[0].lid = 0.0
		world.colony.food = 400.0
	_tick(0.1)
	raiding._scouts_at = INF


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(TickInput.away())


func _until(done: Callable, most: float) -> float:
	var took := 0.0
	while took < most and not done.call():
		_tick(0.25)
		took += 0.25
	return took


# They are so many, all of them with nothing to do and not hungry, and so are you.
func _make(world: World, workers: int, soldiers: int) -> void:
	for scene in world.scenes:
		scene.ants = [] as Array[Ant]
	for i in range(workers + soldiers):
		var one := world._add_colony_ant(Ant.Caste.WORKER if i < workers else Ant.Caste.SOLDIER, world.nest.granary + Vector2(-2.0 + (i % 8) * 0.5, 0.0))
		one.age = one.life * 0.2
		one.rest_left = 30.0
	world.possessed_id = world.nest.ants[0].id if world == yours and workers > 0 else world.possessed_id
	kin.rivals.introduce([yours])


# Nobody goes out, and nobody of yours sees the scout by chance.
func _keep_in(world: World) -> void:
	for ant in world.nest.ants:
		ant.rest_left = 1e6


# So many of yours stand on the hill, far enough apart from the scout that nobody smells her.
func _on_the_hill(count: int, caste := Ant.Caste.WORKER) -> void:
	kin.rivals.brawl.smelled_from = 0.05
	for i in range(count):
		var one := yours._add_colony_ant(caste, yours.nest.granary)
		one.age = one.life * 0.2
		yours.go_out(one)
		one.position = hole.place + Vector2.from_angle(i * 2.4) * 4.0
		one.state = Ant.State.ERRAND  # Whoever has that state stays where it is.


func _send_scout() -> Ant:
	raiding._send_out(theirs, Raiding.Stage.SCOUT_GOES)
	return Leading.find(raiding.scout_id, theirs)


func test_once_a_day_a_scout_sets_out():
	_make(theirs, 9, 3)
	raiding._scouts_at = 0.2
	yours.daytime.hour = 0.19
	theirs.daytime.hour = 0.19
	_tick(1.0)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)
	yours.daytime.hour = 0.2
	_tick(0.2)
	assert_eq(raiding.stage, Raiding.Stage.SCOUT_GOES)
	assert_eq(Leading.find(raiding.scout_id, theirs).state, Ant.State.ERRAND)


func test_not_on_the_first_day_nor_in_winter_nor_from_a_small_colony():
	_make(theirs, 9, 3)
	raiding._scouts_at = 0.0
	yours.daytime.hour = 0.2
	raiding.from_day = 1.0
	_tick(0.2)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)
	raiding.from_day = 0.0
	_make(theirs, 6, 1)
	_tick(0.2)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)


func test_she_walks_about_on_your_hill_counts_and_goes_home():
	_make(theirs, 7, 2)
	_make(yours, 8, 2)
	_keep_in(yours)
	_keep_in(theirs)
	_on_the_hill(3)
	var scout := _send_scout()
	_until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_COUNTS, 60.0)
	assert_eq(raiding.stage, Raiding.Stage.SCOUT_COUNTS)
	_tick(10.0)
	assert_lt(scout.position.distance_to(hole.place), 8.0)
	_until(func() -> bool: return raiding.stage == Raiding.Stage.NOTHING, 90.0)
	assert_eq(raiding.scouts_home, 1)
	assert_eq(scout.scene_id, SceneSim.SceneId.NEST)
	assert_almost_eq(raiding.reckoned, 13.5, 0.1, "three that she has met, and as many as belong to those at home")
	assert_eq(raiding.stage, Raiding.Stage.NOTHING, "they are not many more than that, so nothing comes of it")


func test_whoever_goes_after_her_again_and_again_drives_her_off():
	_make(theirs, 14, 4)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	var scout := _send_scout()
	_until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_COUNTS, 60.0)
	var guard := yours.nest.ants[-1]
	yours.go_out(guard)
	raiding.counts_for = 1e6
	for i in range(200):
		if scout.state == Ant.State.ERRAND:
			guard.position = scout.position + Vector2(0.8, 0.0)
			guard.state = Ant.State.RETURNING
		_tick(0.5)
		if raiding.stage == Raiding.Stage.NOTHING:
			break
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)
	assert_eq(raiding.scouts_lost, 1)
	_tick(100.0)
	assert_eq(raiding.raids, 0, "peace for that day")


func test_one_that_has_only_been_chased_comes_back_and_goes_on():
	_make(theirs, 7, 2)
	_make(yours, 6, 0)
	_keep_in(yours)
	_keep_in(theirs)
	raiding.scared_after = 2
	var scout := _send_scout()
	_until(func() -> bool: return raiding.stage == Raiding.Stage.SCOUT_COUNTS, 60.0)
	scout.state = Ant.State.BRAWLING
	scout.runs_for = 1.0
	_tick(0.1)
	assert_eq(raiding.stage, Raiding.Stage.SCOUT_COUNTS)
	_until(func() -> bool: return scout.state == Ant.State.ERRAND, 10.0)
	assert_eq(scout.state, Ant.State.ERRAND)
	assert_eq(raiding.scouts_lost, 0)
	scout.state = Ant.State.BRAWLING
	scout.runs_for = 1.0
	_until(func() -> bool: return raiding.stage == Raiding.Stage.NOTHING, 10.0)
	assert_eq(raiding.scouts_lost, 1, "the second time she has had enough")


func test_if_she_gets_home_and_they_are_many_more_they_come_about_two_minutes_later():
	_make(theirs, 14, 6)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	_send_scout()
	_until(func() -> bool: return raiding.stage == Raiding.Stage.GATHERS, 120.0)
	assert_eq(raiding.stage, Raiding.Stage.GATHERS)
	var took := _until(func() -> bool: return raiding.stage == Raiding.Stage.RAIDS, 200.0)
	gut.p("they were there after %.0f s, %d of them" % [took, raiding._set_out + 1])
	assert_between(took, 85.0, 150.0)
	assert_eq(raiding.raids, 1)
	assert_between(raiding._set_out, 6, 9, "nearly half of them")


func test_ten_of_yours_on_the_hill_keep_them_at_home():
	_make(theirs, 14, 6)
	_make(yours, 8, 2)
	_keep_in(yours)
	_keep_in(theirs)
	_on_the_hill(10)
	_send_scout()
	_until(func() -> bool: return raiding.scouts_home > 0, 120.0)
	assert_gt(raiding.reckoned, 40.0)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)


func test_a_soldier_on_the_hill_counts_for_more_than_a_worker():
	_make(theirs, 14, 6)
	_make(yours, 8, 2)
	_keep_in(yours)
	_keep_in(theirs)
	_on_the_hill(3, Ant.Caste.SOLDIER)
	_send_scout()
	_until(func() -> bool: return raiding.scouts_home > 0, 120.0)
	assert_almost_eq(raiding.reckoned, 27.0, 0.1)


func test_an_empty_hill_draws_them_however_many_you_are():
	_make(theirs, 9, 4)
	_make(yours, 20, 8)
	_keep_in(yours)
	_keep_in(theirs)
	_send_scout()
	_until(func() -> bool: return raiding.scouts_home > 0, 120.0)
	assert_eq(raiding.reckoned, 0.0)
	assert_eq(raiding.stage, Raiding.Stage.GATHERS)


func test_what_they_lack_decides_what_they_come_for():
	_make(theirs, 9, 3)
	theirs.colony.food = theirs.colony.food_per_crumb() * 100.0
	for i in range(6):
		theirs.colony.add_larva()
	assert_eq(raiding.want_of(theirs), Raiding.Want.NOTHING)
	theirs.colony.food = theirs.colony.food_per_crumb() * 5.0
	assert_eq(raiding.want_of(theirs), Raiding.Want.FOOD)
	theirs.colony.food = theirs.colony.food_per_crumb() * 100.0
	theirs.colony.larvae.clear()
	assert_eq(raiding.want_of(theirs), Raiding.Want.BROOD)
	raiding.grudge = 3.0
	assert_eq(raiding.want_of(theirs), Raiding.Want.REVENGE)


func test_whoever_has_all_it_needs_is_careful_and_whoever_was_robbed_is_not():
	_make(theirs, 10, 3)
	raiding.want = Raiding.Want.BROOD
	assert_true(raiding.dares(theirs, 10.0))
	assert_false(raiding.dares(theirs, 11.0))
	raiding.want = Raiding.Want.NOTHING
	assert_false(raiding.dares(theirs, 10.0))
	raiding.want = Raiding.Want.REVENGE
	assert_true(raiding.dares(theirs, 13.0))
	raiding.want = Raiding.Want.BROOD
	raiding.weak_for = 10.0
	assert_true(raiding.dares(theirs, 13.0), "and if you are weak they dare more")


func test_they_remember_what_you_have_taken_and_forget_it():
	kin.rivals.visits.taken[0] = 3
	_tick(0.1)
	assert_almost_eq(raiding.grudge, 3.0, 0.01)
	_tick(30.0)
	assert_almost_eq(raiding.grudge, 2.8, 0.02)


func test_when_the_worm_is_in_your_nest_a_scout_sets_out_at_once():
	_make(theirs, 9, 3)
	_make(yours, 6, 2)
	_tick(0.1)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)
	yours.raids().send(yours, Rng.new(3), Vector2(30.0, 0.6))
	yours.raids()._go_in(yours, yours.nest.entrances[0])
	_tick(0.1)
	assert_gt(raiding.weak_for, 0.0)
	assert_eq(raiding.stage, Raiding.Stage.SCOUT_GOES)


func test_or_when_you_have_lost_many_or_many_of_yours_are_with_them():
	_make(yours, 10, 2)
	_tick(0.1)
	assert_eq(raiding.weak_for, 0.0)
	for i in range(5):
		yours.nest.ants.pop_back()
	_tick(0.1)
	assert_gt(raiding.weak_for, 0.0)


func test_they_gather_on_their_hill_where_one_can_see_them():
	_make(theirs, 14, 6)
	_make(yours, 3, 0)
	_keep_in(yours)
	_keep_in(theirs)
	raiding._send_out(theirs, Raiding.Stage.GATHERS)
	_tick(50.0)
	assert_eq(raiding.stage, Raiding.Stage.GATHERS)
	var there := theirs.surface.entrances[0].place
	var around := theirs.surface.ants.filter(func(ant: Ant) -> bool: return ant.position.distance_to(there) < 9.0).size()
	assert_gt(around, 6)


func test_before_your_hole_they_wait_for_each_other():
	_make(yours, 3, 0)
	_keep_in(yours)
	var scout := _raid_with(6, 3)
	for one: Ant in theirs.leading().row + [scout]:
		one.position += Vector2(-25.0, 0.0)
	theirs.leading().row[-1].position += Vector2(-14.0, 0.0)
	_until(func() -> bool: return scout.wants_in, 30.0)
	assert_true(scout.wants_in)
	assert_almost_eq(scout.position.distance_to(hole.place), 8.0, 1.5)
	for one in theirs.leading().row:
		assert_lt(one.position.distance_to(scout.position), 6.0, "nobody goes in alone")


func test_an_ant_that_sees_her_comes_and_fetches_you():
	_make(theirs, 9, 3)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	var ant := yours.nest.ants[0]
	yours.possessed_id = ant.id
	yours.go_out(ant)
	ant.position = hole.place + Vector2(0.0, 25.0)
	_on_the_hill(2)
	var witness := yours.surface.ants[-1]
	witness.state = Ant.State.FORAGING
	witness.wanted_bearing = 0.0
	var scout := _send_scout()
	theirs.go_out(scout)
	scout.position = witness.position + Vector2(2.0, 0.0)
	var called := false
	for i in range(400):
		kin.tick(TickInput.new())
		if yours.messenger().has_met:
			called = true
			break
	assert_true(yours.messenger().is_about_strangers())
	assert_true(called)
	assert_lt(yours.find_ant(yours.messenger().ant_id).position.distance_to(ant.position), 1.5)


func test_and_is_not_kept_from_that_by_the_scout_beside_it():
	kin.rivals.brawl.brawls_from = 1e9  # It would run from her.
	_make(yours, 1, 0)
	var ant := yours.nest.ants[0]
	yours.possessed_id = ant.id
	yours.go_out(ant)
	ant.position = hole.place + Vector2(0.0, 25.0)
	var witness := yours._add_colony_ant(Ant.Caste.WORKER, yours.nest.granary)
	yours.go_out(witness)
	witness.position = hole.place + Vector2(4.0, 1.0)
	var stranger := theirs._add_colony_ant(Ant.Caste.WORKER, theirs.nest.granary)
	theirs.go_out(stranger)
	stranger.position = witness.position + Vector2(0.8, 0.0)
	stranger.state = Ant.State.ERRAND
	kin.tick(TickInput.new())
	yours.messenger().tell(witness, stranger.position, yours)
	for i in range(400):
		kin.tick(TickInput.new())
	assert_true(yours.messenger().has_met)


func test_and_into_the_nest_as_well():
	_make(theirs, 9, 3)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	var ant := yours.nest.ants[0]
	yours.possessed_id = ant.id
	kin.tick(TickInput.new())
	_on_the_hill(1)
	var witness := yours.surface.ants[-1]
	yours.messenger().tell(witness, witness.position, yours)
	assert_eq(witness.state, Ant.State.CALLING)
	for i in range(700):
		kin.tick(TickInput.new())
		if yours.messenger().has_met:
			break
	assert_true(yours.messenger().has_met)
	assert_eq(witness.scene_id, SceneSim.SceneId.NEST)


# Right before your hole, with so many behind her.
func _raid_with(workers: int, soldiers: int) -> Ant:
	_make(theirs, workers + 4, soldiers + 1)
	_keep_in(theirs)
	raiding._send_out(theirs, Raiding.Stage.GATHERS)
	var scout := Leading.find(raiding.scout_id, theirs)
	var left := {Ant.Caste.WORKER: workers, Ant.Caste.SOLDIER: soldiers}
	for one: Ant in theirs.nest.ants.duplicate():
		if one != scout and left.get(one.caste, 0) > 0:
			left[one.caste] -= 1
			theirs.leading().take_along(one, scout)
	for one: Ant in theirs.leading().row + [scout]:
		theirs.go_out(one)
		one.position = hole.place + Vector2(-4.0 - 0.6 * theirs.leading().row.find(one), 0.2)
	raiding._set_out = workers + soldiers
	raiding.want = Raiding.Want.BROOD
	raiding._enter(Raiding.Stage.MARCHES)
	return scout


func test_in_your_nest_they_take_larvae_and_food():
	_make(yours, 2, 0)
	_keep_in(yours)
	for one in yours.nest.ants:
		one.dazed_left = 1e6
	yours.nest.queen.stroll_speed = 0.0
	var larvae := yours.colony.larvae.size()
	var food := yours.colony.food
	var theirs_before := theirs.colony.larvae.size()
	_raid_with(8, 0)
	raiding._moment_day = yours.daytime.days  # No other scout sets out right afterwards because you are weak.
	_until(func() -> bool: return raiding.stage == Raiding.Stage.NOTHING and yours.nest.visitors.is_empty(), 180.0)
	gut.p("larvae %d -> %d, theirs %d -> %d, food %.0f -> %.0f" % [larvae, yours.colony.larvae.size(), theirs_before, theirs.colony.larvae.size(), food, yours.colony.food])
	assert_eq(raiding.raids, 1)
	assert_lt(yours.colony.larvae.size(), larvae)
	assert_gt(theirs.colony.larvae.size(), theirs_before)
	assert_lt(yours.colony.food, food - 20.0)
	assert_true(yours.nest.visitors.is_empty(), "and all of them go home again")


func test_the_player_never_becomes_one_of_them():
	var you := yours.possessed_id
	_raid_with(5, 1)
	# The very one that counted as steered with them until v0.14: their first worker.
	var first: Ant = theirs.leading().row.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER)[0]
	theirs.possessed_id = first.id
	var was_in := false
	for i in range(20 * 90):
		kin.tick(TickInput.new())
		was_in = was_in or first in yours.nest.visitors
		if yours.find_ant(you) != null:
			assert_eq(yours.possessed_id, you)
		if yours.possessed_id < 0 or yours.possessed_id >= World.FIRST_OF_GUESTS:
			fail_test("you are %d after %.1f s" % [yours.possessed_id, i / 20.0])
			return
		if was_in and not first in yours.nest.visitors:
			break
	assert_true(was_in, "she has been in there")
	assert_lt(theirs.possessed_id, 0)


func test_and_whoever_was_one_or_nobody_is_somebody_again():
	_make(yours, 4, 0)
	for who: int in [-1, 12345, theirs.nest.ants[0].id]:
		yours.nest.visitors.clear()
		if who >= World.FIRST_OF_GUESTS:
			yours.nest.visitors.append(theirs.nest.ants.pop_front())
		yours.possessed_id = who
		kin.tick(TickInput.new())
		assert_true(yours.nest.ants.any(func(one: Ant) -> bool: return one.id == yours.possessed_id), "it was %d and is %d" % [who, yours.possessed_id])


func test_hungry_ones_go_for_the_food_first():
	_make(yours, 2, 0)
	_keep_in(yours)
	for one in yours.nest.ants:
		one.dazed_left = 1e6
	yours.nest.queen.stroll_speed = 0.0
	var food := yours.colony.food
	_raid_with(4, 0)
	raiding.want = Raiding.Want.FOOD
	_until(func() -> bool: return yours.colony.food < food - 25.0 or raiding.stage == Raiding.Stage.NOTHING, 60.0)
	assert_lt(yours.colony.food, food - 25.0)
	assert_gt(yours.colony.larvae.size(), 0, "before anybody has touched the brood")


func test_their_soldiers_go_for_your_queen():
	_make(yours, 3, 0)
	_keep_in(yours)
	for one in yours.nest.ants:
		one.dazed_left = 1e6
	yours.nest.queen.stroll_speed = 0.0
	kin.rivals.brawl.queen_lasts = 100.0
	_raid_with(2, 4)
	_until(func() -> bool: return yours.colony.is_queen_dead or raiding.stage == Raiding.Stage.NOTHING, 120.0)
	assert_true(yours.colony.is_queen_dead)
	_tick(0.1)
	assert_gt(yours.chronicle.queen_died_at, 0, "and the chronicle knows")


func test_your_ants_raise_the_alarm_and_defend_the_nest():
	_make(yours, 10, 8)
	yours.nest.queen.stroll_speed = 0.0
	_raid_with(5, 2)
	var alarmed := false
	for i in range(400):
		_tick(0.25)
		alarmed = alarmed or yours.nest.is_alarmed
		if raiding.stage == Raiding.Stage.NOTHING and yours.nest.visitors.is_empty():
			break
	assert_true(alarmed)
	assert_gt(kin.rivals.brawl.lost[1], 0, "some of them fall")
	assert_false(yours.colony.is_queen_dead)


func test_whoever_catches_a_robber_gets_the_larva_back():
	_make(yours, 4, 2)
	_make(theirs, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	var robber := theirs.nest.ants[0]
	theirs.go_out(robber)
	robber.position = hole.place + Vector2(-9.0, 0.0)
	var larva: Colony.Larva = yours.colony.larvae[0]
	yours.colony.larvae.erase(larva)
	theirs.colony.adopt(larva)
	larva.scene_id = SceneSim.SceneId.SURFACE
	theirs.brood().take(robber, larva)
	robber.state = Ant.State.CARRYING_BROOD
	var guard := yours.nest.ants[-1]
	yours.go_out(guard)
	guard.position = robber.position + Vector2(0.7, 0.0)
	kin.rivals.brawl._attack(guard, robber)
	_tick(4.0)
	assert_eq(robber.carried, Ant.Carried.NOTHING)
	assert_true(larva in yours.colony.larvae)
	assert_false(larva in theirs.colony.larvae)
	assert_false(larva.is_carried)


func test_one_of_them_fills_your_hole():
	_make(theirs, 9, 3)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	raiding._send_out(theirs, Raiding.Stage.FILL_GOES)
	var took := _until(func() -> bool: return hole.filled >= 1.0, 90.0)
	assert_lt(took, 60.0)
	_tick(0.3)
	assert_false(yours.nest.plugs.is_empty())
	_tick(1.0)
	assert_eq(raiding.stage, Raiding.Stage.NOTHING)
	assert_eq(raiding.scouts_lost, 0)


func test_it_is_kept():
	_make(theirs, 14, 6)
	_make(yours, 6, 2)
	_keep_in(yours)
	_keep_in(theirs)
	_send_scout()
	_tick(20.0)
	var again := WorldState.give_back_kin(WorldState.keep(kin))
	assert_true(again.retune(tuning))
	for i in range(100):
		kin.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.rivals.raiding.stage, raiding.stage)
	assert_eq(Leading.find(raiding.scout_id, again.rivals.world).position, Leading.find(raiding.scout_id, theirs).position)


func test_if_the_first_falls_another_one_goes_in_front():
	_make(yours, 3, 0)
	_keep_in(yours)
	var scout := _raid_with(5, 2)
	_tick(0.5)
	scout.health = -10.0
	_tick(1.0)
	assert_between(raiding.stage, Raiding.Stage.MARCHES, Raiding.Stage.RAIDS)
	assert_ne(raiding.scout_id, scout.id)
	assert_eq(theirs.leading().leader_id, raiding.scout_id)
	assert_eq(theirs.leading().row.size(), 6)
