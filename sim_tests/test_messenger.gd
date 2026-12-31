extends GutTest
# What the ant that fetches you has to tell, and what you know from then on until it is over (DESIGN.md §7.6). That it runs home ahead of you is tested in test_digging_worm.gd, and how it comes to know of the rivals in test_raiding.gd and test_patrol.gd.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var kin: Kin
var yours: World
var theirs: World
var raiding: Raiding
var messenger: Messenger
var hole: Entrance
var ant: Ant


func before_each():
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["weather"]["first_rain"] = 1e9
	tuning["nestwork"]["dig_chance"] = 0.0
	for section in ["waste", "paving", "roof", "resin", "aphids", "litter", "patrol"]:
		tuning.erase(section)  # Nobody has anything to do outside.
	tuning["raiding"].merge({"from_day": 1000, "seen_from": 0.01}, true)
	tuning["combat"].merge({"messenger_speed": 1.3, "messenger_rest": 30.0, "messenger_felt_from": 3.5}, true)
	kin = Kin.begin(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	yours = kin.worlds[0]
	theirs = kin.rivals.world
	raiding = kin.rivals.raiding
	messenger = yours.messenger()
	hole = yours.surface.entrances[0]
	for world: World in [yours, theirs]:
		world.surface.entrances[0].roof.clear()
		world.surface.entrances[0].lid = 0.0
		for one in world.nest.ants:
			one.rest_left = 1e6
			one.reserve = 1e6
	ant = yours.find_ant(yours.possessed_id)
	kin.tick(TickInput.new())


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		kin.tick(TickInput.new())


# Yours stands so far from its hole.
func _go_out(way: Vector2) -> void:
	yours.go_out(ant)
	ant.position = hole.place + way


# Another one of yours outside, that stays where it is.
func _put(there: Vector2) -> Ant:
	var one := yours._add_colony_ant(Ant.Caste.WORKER, yours.nest.granary)
	one.reserve = 1e6
	yours.go_out(one)
	one.position = there
	one.state = Ant.State.ERRAND
	return one


# One of the rivals is there, sent for this.
func _send(stage: Raiding.Stage, there: Vector2) -> Ant:
	raiding._send_out(theirs, stage)
	var scout := Leading.find(raiding.scout_id, theirs)
	theirs.go_out(scout)
	scout.position = there
	return scout


func test_you_feel_it_drumming_before_it_has_quite_got_there():
	_go_out(Vector2(0.0, 24.0))
	var one := _put(hole.place + Vector2(3.0, 0.0))
	assert_true(messenger.tell(one, hole.place, yours))
	yours.drain_events()
	var called_from := INF
	for i in range(400):
		kin.tick(TickInput.new())
		if yours.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.POSSESSED_ANT_CALLED):
			called_from = one.position.distance_to(ant.position)
			break
	assert_almost_eq(called_from, 3.5, 0.5)
	assert_false(messenger.has_met)
	_tick(1.5)
	assert_true(messenger.has_met, "and then it comes right up to you")


func test_you_know_of_their_scout_until_she_goes_home():
	_go_out(Vector2(0.0, 24.0))
	var scout := _send(Raiding.Stage.SCOUT_GOES, hole.place + Vector2(5.0, 0.0))
	messenger.tell(_put(hole.place + Vector2(3.0, 3.0)), scout.position, yours)
	assert_eq(messenger.points_to(yours), Vector2.INF, "nobody has told you yet")
	_tick(6.0)
	assert_eq(messenger.told, Messenger.News.SCOUT)
	assert_almost_eq(messenger.points_to(yours).distance_to(scout.position), 0.0, 0.5)
	raiding._enter(Raiding.Stage.SCOUT_RETURNS)
	_tick(0.1)
	assert_eq(messenger.told, Messenger.News.NOTHING)
	assert_eq(messenger.points_to(yours), Vector2.INF)


func test_and_of_a_troop_wherever_it_gets_to():
	_go_out(Vector2(0.0, 24.0))
	var first := _send(Raiding.Stage.GATHERS, theirs.surface.entrances[0].place)
	messenger.tell(_put(hole.place + Vector2(3.0, 3.0)), first.position, yours, Messenger.News.TROOP)
	_tick(6.0)
	assert_eq(messenger.told, Messenger.News.TROOP)
	assert_almost_eq(messenger.points_to(yours).distance_to(first.position), 0.0, 0.5)
	first.position = hole.place + Vector2(20.0, 0.0)
	_tick(0.1)
	assert_almost_eq(messenger.points_to(yours).distance_to(first.position), 0.0, 0.5, "it moves along with them")
	# They are in your nest now, and you get there through your hole.
	messenger.strangers_are(Messenger.News.TROOP, Vector2(30.0, 12.0), SceneSim.SceneId.NEST)
	assert_eq(messenger.points_to(yours), hole.place)
	yours.come_in(ant)
	assert_eq(messenger.points_to(yours), Vector2(30.0, 12.0), "and in there it is the place itself")
	messenger.strangers_are(Messenger.News.TROOP, first.position, SceneSim.SceneId.SURFACE)
	assert_eq(messenger.points_to(yours), Vector2(hole.x, 0.0), "or the way out")


func test_you_know_of_alarm_at_home_until_you_are_there_or_it_is_over():
	_go_out(Vector2(0.0, 20.0))
	var caller := yours.nest.ants[2]
	for i in range(400):
		yours.alarm().raise(caller, yours)
		kin.tick(TickInput.new())
		if messenger.told == Messenger.News.ALARM:
			break
	assert_eq(messenger.told, Messenger.News.ALARM)
	assert_false(messenger.is_about_strangers())
	assert_eq(messenger.points_to(yours), hole.place)
	yours.come_in(ant)
	kin.tick(TickInput.new())
	assert_eq(messenger.told, Messenger.News.NOTHING)


# Until 0.11.5 it fell into the second hole, stayed at home, and nobody else came for a while.
func test_a_second_hole_in_its_way_does_not_keep_it():
	for i in range(40):
		yours.nest.terrain.hollow_out(Vector2(37.0, 4.6).lerp(Vector2(44.0, -0.5), i / 39.0), 0.65)
	_tick(0.2)
	assert_eq(yours.surface.entrances.size(), 2)
	var second := yours.surface.entrances[1]
	_go_out(hole.place.direction_to(second.place) * (hole.place.distance_to(second.place) + 14.0))
	yours.nest.ants.clear()
	var one := yours._add_colony_ant(Ant.Caste.WORKER, Vector2(hole.x, 4.0))
	one.rest_left = 1e6
	var took := 0.0
	var closest := INF
	while took < 15.0 and messenger.told != Messenger.News.ALARM:
		yours.alarm().raise(one, yours)
		kin.tick(TickInput.new())
		took += 0.05
		closest = minf(closest, one.position.distance_to(second.place) if one.scene_id == SceneSim.SceneId.SURFACE else INF)
	assert_lt(closest, second.radius, "it has come right by there")
	assert_eq(messenger.told, Messenger.News.ALARM)


func test_worse_news_take_the_place_of_others():
	_go_out(Vector2(0.0, 24.0))
	var one := _put(hole.place + Vector2(3.0, 0.0))
	var other := _put(hole.place + Vector2(-3.0, 0.0))
	assert_true(messenger.tell(one, hole.place, yours, Messenger.News.SCOUT))
	assert_false(messenger.tell(other, hole.place, yours, Messenger.News.SCOUT), "somebody is on the way with that")
	assert_true(messenger.tell(other, hole.place, yours, Messenger.News.TROOP))
	assert_eq(messenger.ant_id, other.id)
	assert_eq(one.state, Ant.State.RETURNING, "the first has nothing to tell any more")


func test_the_same_news_wait_for_a_while():
	_go_out(Vector2(0.0, 14.0))
	assert_true(messenger.tell(_put(hole.place + Vector2(3.0, 0.0)), hole.place, yours))
	_tick(5.0)
	assert_eq(messenger.told, Messenger.News.NOTHING, "there is nobody there, so it is over at once")
	assert_true(messenger.has_drummed)
	_tick(24.0)
	assert_false(messenger.tell(_put(hole.place + Vector2(3.0, 0.0)), hole.place, yours))
	_tick(4.0)
	assert_true(messenger.tell(_put(hole.place + Vector2(3.0, 0.0)), hole.place, yours))


func test_nobody_tells_you_what_you_can_see_yourself():
	_go_out(Vector2(0.0, 6.0))
	assert_false(messenger.tell(_put(hole.place + Vector2(3.0, 0.0)), hole.place, yours))
	assert_eq(messenger.ant_id, -1)
