extends GutTest
# Worms that come through the ground, and through tunnels that have been closed (DESIGN.md §9),
# and what is left of whoever has died (§7.5).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["worm"]["digs_from"] = 1
	tuning["worm"]["digs_chance"] = 1.0
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1e4
	tuning["colony"]["starting_soldiers"] = 0
	_build()


func _build(map: Dictionary = {}) -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)) if map.is_empty() else map, tuning)
	nest = world.nest


# Runs until something is so, or for this many seconds. Returns how long it took, or INF.
func _until(is_so: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 20)):
		if is_so.call():
			return i / 20.0
		world.tick(TickInput.away())
	return INF


func _send() -> Worm:
	var send := TickInput.away()
	send.send_worm = true
	world.tick(send)
	return world.raids().worm


# --- Through the ground ------------------------------------------------------------------------

func test_a_big_one_comes_from_the_side_of_the_map_to_the_larvae():
	var worm := _send()
	assert_eq(worm.head.scene_id, SceneSim.SceneId.NEST)
	assert_true(worm.mouth().x < 2.0 or worm.mouth().x > 58.0, "from one side of 60 tiles")
	assert_true(worm.is_in_ground())
	var took := _until(func() -> bool: return worm.state != Worm.State.DIGGING, 90.0)
	assert_between(took, 25.0, 65.0, "about 28 tiles at 0.6 in a second")
	assert_true(worm.head.is_on_surface())
	assert_lt(worm.mouth().distance_to(nest.nursery), 9.0, "straight to the brood")
	assert_lt(_until(func() -> bool: return worm.eaten >= 1.0, 30.0), INF, "it eats")


func test_its_tunnel_stays_and_it_leaves_by_it():
	var worm := _send()
	var from := worm.hole
	_until(func() -> bool: return worm.state == Worm.State.LEAVING, 200.0)
	var events: Array[SimEvent] = []
	for i in range(20 * 120):
		world.tick(TickInput.away())
		events.append_array(world.drain_events())
		if world.raids().worm == null:
			break
	assert_null(world.raids().worm, "gone")
	var left := events.filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.WORM_LEFT)
	assert_eq(left[0].scene_id, SceneSim.SceneId.NEST)
	assert_lt(left[0].position.distance_to(from), 1.5)
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(from)))
	var there := Surface.nearest(nest.terrain, from)
	assert_lt(nest.way_to_brood.distance_from(there["square"], there["index"]), INF, "ants can go there now")


func test_it_goes_round_rocks():
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	for x: float in [16.0, 45.0]:
		map["rocks"].append({"centre": [x, 13.5], "radius": [1.6, 4.5]})
	for i in range(3):
		_build(map)
		for k in range(i):
			world._rng.next_float()
		var worm := _send()
		assert_lt(_until(func() -> bool: return worm.state != Worm.State.DIGGING, 120.0), INF, "it gets there")


func test_ants_feel_it_before_it_is_there_and_nobody_sees_it():
	var worm := _send()
	var at := _until(func() -> bool: return nest.is_alarmed, 90.0)
	assert_lt(at, INF)
	assert_true(worm.is_in_ground(), "it is still digging")
	assert_lt(worm.mouth().distance_to(nest.alarm_place), 9.0, "and there is alarm where it will come out")
	for ant in nest.ants:
		assert_false(world.raids().is_seen_from(ant.position, nest.id))


func test_the_first_ones_still_come_over_the_ground():
	tuning["worm"]["digs_from"] = 3
	_build()
	for number in range(3):
		var worm := _send()
		assert_eq(worm.is_in_ground(), number == 2)
		worm.eaten = 3.0  # Or it would come back.
		world.raids()._forget(world)


# --- Through what has been closed ---------------------------------------------------------------

func _shut_brood_in() -> void:
	var plug := Closing.Plug.new(Vector2(30.75, 11.2), Vector2(0.1, 1.0).normalized(), world.closing().plug_radius)
	world.closing().close(plug, world)
	nest.build_ways(world.movement())


func _worm_in_shaft() -> Worm:
	tuning["worm"]["digs_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	_build()
	_shut_brood_in()
	var worm := _send()
	worm.entrance_id = 0
	world.raids()._go_in(world, nest.entrances[0])
	return worm


func test_a_closed_tunnel_holds_it_up_for_twenty_seconds():
	var worm := _worm_in_shaft()
	assert_lt(_until(func() -> bool: return worm.state == Worm.State.DIGGING, 30.0), INF, "it goes to where the brood is behind")
	assert_false(worm.is_in_ground())
	assert_almost_eq(_until(func() -> bool: return worm.state != Worm.State.DIGGING, 60.0), 20.0, 4.0)
	assert_true(nest.plugs.is_empty())
	assert_lt(_until(func() -> bool: return worm.eaten >= 1.0, 40.0), INF)


func test_all_of_it_is_kept_while_it_digs():
	var worm := _worm_in_shaft()
	_until(func() -> bool: return worm.state == Worm.State.DIGGING, 30.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.raids().worm.closed, again.nest.plugs[0])
	for i in range(20 * 30):
		again.tick(TickInput.away())
	assert_true(again.nest.plugs.is_empty())


# --- The dead -----------------------------------------------------------------------------------

func test_a_worm_that_has_been_killed_is_carried_home():
	# In one colony of twelve nobody comes across it in time.
	tuning["sim"]["default_seed"] = 5
	tuning["worm"]["digs_chance"] = 0.0
	tuning["foraging"]["scout_chance"] = 0.5
	_build()
	var worm := _send()
	worm.head.position = world.surface.entrances[0].place + Vector2(3.5, 0.0)
	worm.drag_body()
	worm.health = 0.0
	world.tick(TickInput.away())
	assert_eq(worm.state, Worm.State.DEAD)
	assert_eq(world.surface.remains.size(), 1)
	var body := world.surface.remains[0]
	assert_eq(body.full, roundi(30.0 * sqrt(100.0 / 1500.0)))
	world.drain_events()
	_until(func() -> bool: return body.crumbs == 0, 200.0)
	assert_eq(body.crumbs, 0, "all of it")
	world.tick(TickInput.away())
	assert_true(world.surface.remains.is_empty())
	_until(func() -> bool: return world.raids().worm == null, 5.0)
	assert_null(world.raids().worm)
	assert_lt(world.raids().next_in, float(tuning["worm"]["spawn_interval"]), "and the next is on its way already")


func test_whoever_dies_in_the_nest_is_brought_to_the_store():
	var ant: Ant = nest.ants[3]
	world._movement.place(ant, nest.terrain, Vector2(35.0, 13.9))
	world.kill(ant)
	assert_eq(nest.remains.size(), 1)
	assert_almost_eq(nest.remains[0].position.y, 14.0, 0.4, "on the floor")
	var food := world.colony.food
	var stored := false
	for i in range(20 * 60):
		world.tick(TickInput.away())
		stored = stored or world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.FOOD_DEPOSITED)
	assert_true(nest.remains.is_empty())
	assert_true(stored)
	assert_gt(food, 0.0)


func test_nothing_is_left_of_one_that_is_eaten_and_the_rest_withers():
	world.kill(nest.ants[3], true)
	assert_true(nest.remains.is_empty())
	world.kill(nest.ants[3])
	nest.remains[0].left_for = 0.04
	world.tick(TickInput.away())
	assert_true(nest.remains.is_empty())


# --- The ant that fetches you ---------------------------------------------------------------------

func test_an_ant_comes_out_to_fetch_yours_and_runs_home_ahead_of_it():
	var yours := world.find_ant(world.possessed_id)
	var steer := TickInput.new()
	world.tick(steer)
	yours.entrance_id = 0
	world.go_out(yours)
	yours.position = world.surface.entrances[0].place + Vector2(20.0, 5.0)
	var caller := nest.ants[2]
	var called := -1.0
	var gap := 0.0
	for i in range(20 * 40):
		if called < 0.0:
			world.alarm().raise(caller, world)
		steer.move = Vector2.ZERO if called < 0.0 else (world.surface.entrances[0].place - yours.position).normalized()
		world.tick(steer)
		if called < 0.0 and world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.POSSESSED_ANT_CALLED):
			called = i / 20.0
		var messenger := world.find_ant(world.messenger().ant_id)
		if called >= 0.0 and messenger != null and messenger.scene_id == SceneSim.SceneId.SURFACE:
			gap = maxf(gap, messenger.position.distance_to(yours.position))
		if yours.scene_id == SceneSim.SceneId.NEST:
			break
	assert_between(called, 1.0, 20.0, "it has found it")
	assert_between(gap, 1.0, Messenger.TURNS_BACK_FROM + 1.0, "it stays in sight")
	assert_eq(yours.scene_id, SceneSim.SceneId.NEST)


func test_nobody_runs_out_when_all_is_quiet_or_yours_is_close():
	var yours := world.find_ant(world.possessed_id)
	world.tick(TickInput.new())
	yours.entrance_id = 0
	world.go_out(yours)
	yours.position = world.surface.entrances[0].place + Vector2(20.0, 5.0)
	for i in range(100):
		world.tick(TickInput.new())
	assert_eq(world.messenger().ant_id, -1)
	yours.position = world.surface.entrances[0].place + Vector2(5.0, 0.0)
	for i in range(100):
		world.alarm().raise(nest.ants[2], world)
		world.tick(TickInput.new())
	assert_eq(world.messenger().ant_id, -1)
