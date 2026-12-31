extends GutTest
# Workers of yours that keep an eye on the rivals (DESIGN.md §9.2): when they go, where they walk, and what they notice.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var kin: Kin
var yours: World
var theirs: World
var raiding: Raiding
var patrol: Patrol
var hole: Entrance
var their_hole: Entrance


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["nestwork"]["dig_chance"] = 0.0
	for section in ["waste", "paving", "roof", "resin", "aphids", "litter"]:
		tuning.erase(section)  # Nobody has anything to do outside.
	# These tests reckon with numbers of their own, so that those of the game can be changed.
	tuning["raiding"].merge({"from_day": 0, "fills_chance": 0.0, "seen_from": 3.0, "gathers_for": 60.0}, true)
	tuning["patrol"] = {"ants": 2, "workers_each": 4.0, "soldiers_each": 3.0, "apart": 20.0, "lookout": 14.0, "sees_from": 13.0}
	_begin()


# In this game the nest of the others has two holes, one 7 tiles behind the other. Most tests are simpler with a single one.
func _begin(with_one_hole := true) -> void:
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	raiding = kin.rivals.raiding
	patrol = kin.rivals.patrol
	hole = yours.surface.entrances[0]
	their_hole = theirs.surface.entrances[0]
	for world: World in [yours, theirs]:
		world.surface.entrances[0].roof.clear()
		world.surface.entrances[0].lid = 0.0
		world.colony.food = 400.0
		world.daytime.hour = 0.2
	if with_one_hole:
		theirs.nest.cave_in(theirs.nest.entrances[1])
	raiding._day = 0
	raiding._scouts_at = INF
	raiding._fills_at = INF
	raiding._moment_day = 1000
	_make(yours, 8, 2)
	_make(theirs, 9, 3)


func _tick(seconds: float, input := TickInput.away()) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(input)


func _until(done: Callable, most: float) -> float:
	var took := 0.0
	while took < most and not done.call():
		_tick(0.25)
		took += 0.25
	return took


# They are so many, all of them with nothing to do and not hungry, and nobody goes out.
func _make(world: World, workers: int, soldiers: int) -> void:
	for scene in world.scenes:
		scene.ants = [] as Array[Ant]
	for i in range(workers + soldiers):
		var one := world._add_colony_ant(Ant.Caste.WORKER if i < workers else Ant.Caste.SOLDIER, world.nest.granary + Vector2(-2.0 + (i % 8) * 0.5, 0.0))
		one.age = one.life * (0.2 + 0.01 * i)
		one.rest_left = 1e6
	world.possessed_id = world.nest.ants[0].id if world == yours else world.possessed_id
	kin.rivals.introduce([yours])


func _on_patrol() -> Array[Ant]:
	var all: Array[Ant] = []
	for one in patrol.rounds:
		all.append(yours.find_ant(one.ant_id))
	return all


# The first of them, as soon as she is outside.
func _first_out() -> Ant:
	_until(func() -> bool: return patrol.rounds.size() > 0 and _on_patrol()[0].scene_id == SceneSim.SceneId.SURFACE, 30.0)
	return _on_patrol()[0]


# Outside there is nothing to eat anywhere.
func _clear_food() -> void:
	var surface := yours.surface
	surface.sources.clear()
	surface.drops.clear()
	surface.insects.clear()
	surface.herds.clear()
	surface.remains.clear()
	surface.loose_crumbs.clear()
	surface.loose_kinds.clear()
	surface.loose_ages.clear()
	surface.loose_yours.clear()


func test_two_go_one_well_behind_the_other():
	_tick(0.2)
	assert_eq(patrol.rounds.size(), 1)
	_tick(15.0)
	assert_eq(patrol.rounds.size(), 1, "the next one waits")
	_tick(6.0)
	assert_eq(patrol.rounds.size(), 2)
	_tick(18.0)
	assert_lte(patrol.rounds.size(), 2)
	for ant in _on_patrol():
		assert_eq(ant.caste, Ant.Caste.WORKER)
		assert_ne(ant.id, yours.possessed_id)


func test_the_oldest_one_with_nothing_to_do_goes():
	var oldest: Ant = yours.nest.ants[4]
	oldest.age = oldest.life * 0.5
	_tick(0.2)
	assert_eq(patrol.rounds[0].ant_id, oldest.id)


func test_nobody_goes_before_their_scouts_come_nor_from_a_small_colony():
	raiding.from_day = 1.0
	_tick(1.0)
	assert_true(patrol.rounds.is_empty())
	raiding.from_day = 0.0
	_make(yours, 3, 2)
	_tick(1.0)
	assert_true(patrol.rounds.is_empty())
	_make(yours, 4, 1)
	_tick(1.0)
	assert_eq(patrol.rounds.size(), 1)
	_tick(21.0)
	assert_eq(patrol.rounds.size(), 1, "and a second one only goes with twice as many")


# Soldiers bring no food home. So a poor colony gets warned too.
func test_a_soldier_goes_if_no_worker_can_be_spared():
	_make(yours, 3, 6)
	_tick(0.2)
	assert_eq(patrol.rounds.size(), 1)
	assert_eq(yours.find_ant(patrol.rounds[0].ant_id).caste, Ant.Caste.SOLDIER)
	_make(yours, 8, 6)
	patrol.rounds.clear()
	patrol._until_next = 0.0
	yours.colony.food = 0.0
	yours.nest.share_out(0.0)
	_tick(0.2)
	assert_eq(yours.find_ant(patrol.rounds[0].ant_id).caste, Ant.Caste.SOLDIER, "nor while the stores are empty")
	var ant := _first_out()
	_until(func() -> bool: return patrol.rounds.is_empty() or patrol.rounds[0].next > patrol.rounds[0].looks_at[-1] + 1, 60.0)
	assert_eq(ant.state, Ant.State.ERRAND, "and she looks for no food on her way home")


func test_nor_while_the_stores_are_empty():
	yours.colony.food = 0.0
	yours.nest.share_out(0.0)
	_tick(1.0)
	assert_true(patrol.rounds.is_empty())
	yours.colony.food = 200.0
	yours.nest.share_out(200.0)
	_tick(1.0)
	assert_eq(patrol.rounds.size(), 1)


func test_nobody_goes_at_night_and_whoever_is_out_comes_home():
	var ant := _first_out()
	_tick(6.0)
	yours.daytime.hour = 0.8
	_tick(0.2)
	assert_true(patrol.rounds.is_empty())
	assert_eq(ant.state, Ant.State.RETURNING)
	_tick(20.0)
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST)
	assert_true(patrol.rounds.is_empty())


func test_nor_in_the_rain():
	_first_out()
	var send := TickInput.away()
	send.send_rain = true
	kin.tick(send)
	_until(func() -> bool: return yours.weather().rain > 0.0, 60.0)
	_tick(0.2)
	assert_gt(yours.weather().rain, 0.0)
	assert_true(patrol.rounds.is_empty())


func test_but_while_there_is_alarm_at_home():
	for i in range(60):
		yours.alarm().raise(yours.nest.ants[-1], yours)
		kin.tick(TickInput.away())
	assert_true(yours.nest.is_alarmed)
	assert_gt(patrol.set_out, 0)


# Around your hill first, then over the border, and to where she sees the other hill, but no closer.
func test_her_round():
	theirs.nest.ants.clear()
	theirs._add_colony_ant(Ant.Caste.SOLDIER, theirs.nest.nursery).rest_left = 1e6
	patrol.ants = 1.0
	_clear_food()
	var ant := _first_out()
	var closest := INF
	var turned := 0.0
	var before := (ant.position - hole.place).angle()
	var crossed := false
	var took := 0.0
	while ant.state == Ant.State.ERRAND and took < 90.0:
		_tick(0.25)
		took += 0.25
		closest = minf(closest, ant.position.distance_to(their_hole.place))
		crossed = crossed or kin.rivals.border.at(ant.position) < 0.0
		if not crossed and ant.position.distance_to(hole.place) < Patrol.HILL + 1.5:
			var now := (ant.position - hole.place).angle()
			turned += absf(angle_difference(before, now))
			before = now
	assert_gt(turned, TAU * 0.7, "once around your hill")
	assert_true(crossed, "over the border")
	assert_almost_eq(closest, 14.0, 1.5)
	assert_between(took, 25.0, 60.0)
	assert_lt(ant.position.distance_to(hole.place), 8.0, "and home again")
	_tick(6.0)
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST)


# With nothing but a watch to keep, two workers fewer at the food would cost too much.
func test_on_her_way_home_she_takes_food_along_that_she_comes_across():
	patrol.ants = 1.0
	_clear_food()
	var ant := _first_out()
	var one := patrol.rounds[0]
	var out := SurfaceSim.FoodSource.new()
	out.position = one.stops[5]
	out.crumbs = 10
	yours.surface.sources.append(out)
	_until(func() -> bool: return one.next > one.looks_at[-1], 60.0)
	assert_eq(ant.state, Ant.State.ERRAND, "what lies on the way there she leaves alone")
	assert_eq(out.crumbs, 10)
	var back := SurfaceSim.FoodSource.new()
	back.position = one.stops[-2].lerp(hole.place, 0.4)
	back.crumbs = 10
	yours.surface.sources.append(back)
	_until(func() -> bool: return ant.carried == Ant.Carried.FOOD, 40.0)
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(back.crumbs, 9)
	assert_eq(ant.state, Ant.State.RETURNING)
	_tick(2.0)
	assert_gt(yours.surface.forage_scent.at(ant.position), 0.0, "and others can follow her trail")


func test_every_second_one_goes_the_other_way_round():
	var first := _first_out()
	var one := patrol.rounds[0]
	_until(func() -> bool: return patrol.rounds.size() > 1 and patrol.rounds[1].stops.size() > 0, 40.0)
	var other := patrol.rounds[1]
	var way := hole.place.direction_to(their_hole.place)
	assert_ne(first.id, other.ant_id)
	assert_lt(way.cross(one.stops[5] - hole.place) * way.cross(other.stops[5] - hole.place), 0.0)


# One hole may lie behind the other. They may gather at either.
func test_she_looks_at_every_hole_of_theirs():
	_begin(false)
	assert_eq(theirs.surface.entrances.size(), 2)
	_first_out()
	var one := patrol.rounds[0]
	assert_eq(one.looks_at.size(), 2)
	for there in theirs.surface.entrances:
		var closest := INF
		for i in one.looks_at:
			closest = minf(closest, one.stops[i].distance_to(there.place))
			assert_gt(one.stops[i].distance_to(there.place), 12.9, "and keeps away from both")
		assert_almost_eq(closest, 14.0, 1.1)


func test_she_keeps_clear_of_strangers():
	var ant := _first_out()
	_until(func() -> bool: return patrol.rounds[0].next == 6, 40.0)
	var other: Ant = theirs.nest.ants[2]
	theirs.go_out(other)
	other.state = Ant.State.ERRAND  # Whoever has that state stays where it is.
	other.position = ant.position + ant.position.direction_to(patrol.rounds[0].stops[6]) * 7.0
	var closest := INF
	for i in range(80):
		_tick(0.1)
		closest = minf(closest, ant.position.distance_to(other.position))
	assert_gt(closest, kin.rivals.brawl.smelled_from + 0.5)
	assert_eq(ant.state, Ant.State.ERRAND, "and goes on")


func test_whoever_is_bitten_runs_and_somebody_else_goes_next():
	patrol.ants = 1.0
	var ant := _first_out()
	_tick(4.0)
	ant.state = Ant.State.BRAWLING
	ant.runs_for = 2.0
	_tick(0.1)
	assert_true(patrol.rounds.is_empty())
	_tick(20.0)
	assert_eq(patrol.rounds.size(), 1)


# --- What they notice --------------------------------------------------------------------------

# Yours is far out, and a thumb steers it.
func _far_out(way := Vector2(0.0, 30.0)) -> Ant:
	var ant := yours.find_ant(yours.possessed_id)
	kin.tick(TickInput.new())
	yours.go_out(ant)
	ant.position = (hole.place + way).clamp(Vector2.ONE * 4.0, yours.surface.size - Vector2.ONE * 4.0)
	ant.reserve = 1e6
	return ant


func test_they_see_their_scout_on_your_hill_from_further_than_others():
	var ant := _first_out()
	_far_out()
	raiding._send_out(theirs, Raiding.Stage.SCOUT_GOES)
	var scout := Leading.find(raiding.scout_id, theirs)
	theirs.go_out(scout)
	scout.position = hole.place + Vector2(6.5, 0.0)
	ant.position = hole.place + Vector2(-3.0, 0.0)
	_tick(0.6, TickInput.new())
	assert_eq(ant.state, Ant.State.CALLING)
	assert_eq(yours.messenger().news, Messenger.News.SCOUT)
	assert_false(patrol.has(ant), "she has something else to do now")


func test_and_tell_you_while_the_others_still_gather():
	var yours_is := _far_out()
	raiding._send_out(theirs, Raiding.Stage.GATHERS)
	var took := 0.0
	while took < 100.0 and yours.messenger().told != Messenger.News.TROOP:
		_tick(0.25, TickInput.new())
		took += 0.25
	assert_eq(yours.messenger().told, Messenger.News.TROOP)
	assert_eq(raiding.stage, Raiding.Stage.GATHERS)
	assert_lt(raiding._for, 50.0)
	assert_lt(yours.find_ant(yours.messenger().ant_id).position.distance_to(yours_is.position), yours.messenger().felt_from + 0.5)


func test_their_scout_does_not_count_them():
	var ant := _first_out()
	raiding.seen_from = 0.01
	patrol.sees_from = 0.01
	raiding._send_out(theirs, Raiding.Stage.SCOUT_GOES)
	var scout := Leading.find(raiding.scout_id, theirs)
	theirs.go_out(scout)
	scout.position = hole.place + Vector2(6.0, 0.0)
	_tick(1.0)
	ant.position = scout.position + Vector2(-3.0, 0.0)
	_tick(0.5)
	assert_eq(raiding._seen, 0.0)
	var other: Ant = yours.nest.ants[-3]
	yours.go_out(other)
	other.state = Ant.State.ERRAND
	other.position = scout.position + Vector2(-3.0, 0.0)
	_tick(0.1)
	assert_gt(raiding._seen, 0.0)


# --- With everything else ----------------------------------------------------------------------

func test_a_colony_that_is_kept_keeps_its_patrol():
	var ant := _first_out()
	_tick(5.0)
	var next := patrol.rounds[0].next
	kin = WorldState.give_back_kin(WorldState.keep(kin))
	patrol = kin.rivals.patrol
	assert_eq(patrol.rounds[0].ant_id, ant.id)
	assert_eq(patrol.rounds[0].next, next)
	assert_eq(patrol.rounds[0].stops.size(), 12)
	var before := kin.worlds[0].find_ant(ant.id).position
	_tick(1.0)
	assert_gt(kin.worlds[0].find_ant(ant.id).position.distance_to(before), 1.0, "and she goes on")


func test_without_its_section_nobody_goes():
	tuning.erase("patrol")
	_begin()
	_tick(3.0)
	assert_true(patrol.rounds.is_empty())


func test_numbers_that_make_no_sense_are_refused():
	tuning["patrol"]["ants"] = 1.5
	assert_null(Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning))
	assert_push_error("whole number")
