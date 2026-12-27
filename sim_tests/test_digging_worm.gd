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
	tuning["worm"]["weakest"] = 1.0  # As strong as it can be, so that one knows how strong that is.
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

# A big one, right beside the nest on the surface, on its way there.
func _send_close() -> Worm:
	var worm := _send()
	worm.entrance_id = 0
	worm.head.position = world.surface.entrances[0].place + Vector2(-7.0, 3.0)
	worm.path.clear()
	worm.path_scenes.clear()
	worm.drag_body()
	return worm


func _no_heaps() -> void:
	world.surface.earth.heights.fill(0.0)
	world.surface.earth._is_any.fill(0)


func test_a_big_one_looks_for_loose_earth_above_the_nest_and_digs_in_there():
	var worm := _send_close()
	assert_eq(worm.head.scene_id, SceneSim.SceneId.SURFACE)
	assert_lt(_until(func() -> bool: return worm.state == Worm.State.SEARCHING, 10.0), INF)
	var searched := _until(func() -> bool: return worm.state == Worm.State.DIGGING, 40.0)
	assert_between(searched, Raids.SEARCHES_LEAST - 1.0, 32.0)
	assert_eq(worm.head.scene_id, SceneSim.SceneId.NEST)
	assert_true(worm.is_in_ground())
	var hole := world.raids().worm.head.position.x
	world.tick(TickInput.away())
	assert_eq(nest.entrances.size(), 2, "its hole is a way in from now on")
	assert_almost_eq(nest.entrances[1].x, hole, 1.0)
	assert_true(nest.entrances[1].is_worms)
	assert_gt(world.weather().open_share(nest.entrances[1], world.surface.earth), 0.42, "there is no wall around it any more")
	var took := _until(func() -> bool: return worm.state != Worm.State.DIGGING, 90.0)
	assert_between(took, 8.0, 60.0, "14 tiles at 0.6 in a second")
	assert_lt(worm.mouth().distance_to(nest.nursery), 9.0, "straight to the brood")
	assert_lt(_until(func() -> bool: return worm.eaten >= 1.0, 60.0), INF, "it eats")


func test_without_loose_earth_it_goes_in_by_the_entrance():
	_no_heaps()
	var worm := _send_close()
	assert_lt(_until(func() -> bool: return worm.state == Worm.State.HUNTING, 60.0), INF)
	assert_eq(nest.entrances.size(), 1)
	assert_gte(worm.searched, 30.0)


func test_after_rain_the_earth_is_loose_everywhere():
	_no_heaps()
	var worm := _send_close()
	var place := world.surface.entrances[0].place + Vector2(8.0, 0.0)
	assert_false(world.raids().is_loose(place, world))
	world.weather().wet = 1.0
	assert_true(world.raids().is_loose(place, world))
	assert_eq(worm.state, Worm.State.COMING)


func test_grass_holds_the_earth():
	_send_close()
	var place := world.surface.entrances[0].place + Vector2(3.0, 0.0)
	world.surface.pour(place, 0.3)
	assert_true(world.raids().is_loose(place, world))
	world.surface.earth.grow(1.0)
	assert_false(world.raids().is_loose(place, world))


func test_a_big_one_that_gets_away_digs_out_and_leaves_another_hole():
	tuning["worm"]["digs_chance"] = 0.0
	_build()
	var worm := _send_close()
	assert_true(worm.can_dig)
	assert_false(worm.digs_in)
	world.raids()._go_in(world, nest.entrances[0])
	world.movement().place(worm.head, nest.terrain, nest.floor_below(nest.nursery))
	worm.drag_body()
	worm.state = Worm.State.LEAVING
	world.tick(TickInput.away())
	assert_true(worm.is_digging_out)
	assert_false(worm.is_in_ground(), "its tail is still among them")
	var took := _until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.SURFACE, 60.0)
	assert_between(took, 8.0, 30.0, "about 14 tiles")
	world.tick(TickInput.away())
	assert_eq(nest.entrances.size(), 2)
	assert_true(nest.entrances[1].is_worms)
	for i in range(100):
		world.tick(TickInput.away())
	var bed := Surface.nearest(nest.terrain, nest.floor_below(nest.nursery))
	assert_lt(nest.entrances[1].way.distance_from(bed["square"], bed["index"]), INF, "straight down to the brood")
	assert_lt(_until(func() -> bool: return world.raids().worm == null, 120.0), INF, "it goes away")


func test_soldiers_can_hang_on_to_one_that_digs_out():
	tuning["worm"]["digs_chance"] = 0.0
	_build()
	var worm := _send_close()
	world.raids()._go_in(world, nest.entrances[0])
	world.movement().place(worm.head, nest.terrain, nest.floor_below(nest.nursery))
	worm.drag_body()
	worm.state = Worm.State.LEAVING
	world.tick(TickInput.away())
	var ant := nest.ants[2]
	ant.position = worm.mouth()
	assert_true(world.raids().is_in_bite(ant))


func test_small_ones_come_and_go_by_the_entrances():
	tuning["worm"]["digs_from"] = 3
	_build()
	for number in range(3):
		var worm := _send()
		assert_eq(worm.can_dig, number == 2)
		worm.eaten = 3.0  # Or it would come back.
		world.raids()._forget(world)


func test_ants_feel_it_before_it_is_there_and_nobody_in_the_nest_sees_it():
	var worm := _send_close()
	_until(func() -> bool: return worm.state == Worm.State.DIGGING, 50.0)
	nest.alarm_scent._values.fill(0.0)
	assert_true(worm.is_in_ground())
	for ant in nest.ants:
		assert_false(world.raids().is_seen_from(ant.position, nest.id))
	worm.head.position = nest.ants[3].position + Vector2(0.0, -4.0)
	assert_true(world.raids().is_felt_from(nest.ants[3].position))


# --- What becomes of its holes ---------------------------------------------------------------------

func _dig_a_hole(x: float) -> Entrance:
	for y in range(0, 30):
		nest.terrain.clear_spoil(nest.terrain.apply_bite(Vector2(lerpf(x, 31.0, y / 30.0), y * 0.4), 0.7, INF))
	world.raids().hole_at = x
	for i in range(30):
		world.tick(TickInput.away())
	return nest.entrances[1]


func _let_it_rain(seconds: float) -> void:
	world.weather().rain = 1.0
	world.weather().left = seconds
	for i in range(roundi(seconds * 20)):
		world.weather().rain = 1.0
		world.tick(TickInput.away())


func test_a_hole_that_nobody_uses_falls_in_after_some_rains():
	var hole := _dig_a_hole(42.0)
	assert_true(hole.is_worms)
	hole.passages = 0
	world.weather().falls_in = 2.0
	world.weather().rain_lasts = 20.0
	_let_it_rain(30.0)
	assert_false(hole.is_fallen_in)
	assert_gt(hole.fallen, 0.4)
	hole.passages = 0
	# Not while somebody is in there.
	var ant := nest.ants[1]
	hole.fallen = 1.0
	world._movement.place(ant, nest.terrain, Vector2(hole.x, 1.6))
	world.weather()._until_shape = 0.0
	world.weather()._shape(world, 0.05)
	assert_false(hole.is_fallen_in)
	world._movement.place(ant, nest.terrain, nest.floor_below(nest.nursery))
	hole.passages = 0
	_let_it_rain(4.0)
	assert_true(hole.is_fallen_in)
	for i in range(100):
		world.tick(TickInput.away())
	var bed := Surface.nearest(nest.terrain, nest.floor_below(nest.nursery))
	assert_eq(hole.way.distance_from(bed["square"], bed["index"]), INF, "nobody gets through any more")
	assert_eq(world.surface.nearest_entrance(hole.place), nest.entrances[0])
	assert_eq(nest.entrances.size(), 2)
	# Whoever digs it open again has an entrance there.
	for y in range(0, 12):
		nest.terrain.clear_spoil(nest.terrain.apply_bite(Vector2(lerpf(42.0, 31.0, y / 30.0), y * 0.4), 0.8, INF))
	for i in range(100):
		world.tick(TickInput.away())
	assert_false(hole.is_fallen_in)
	assert_eq(nest.entrances.size(), 2)


func test_one_that_ants_use_or_that_has_a_wall_stays():
	var hole := _dig_a_hole(42.0)
	world.weather().falls_in = 2.0
	hole.passages = Weather.IN_USE
	_let_it_rain(8.0)
	assert_eq(hole.fallen, 0.0, "ants that go through keep it clear")
	# But if nobody needs it any more after that, it falls in after all.
	world.weather().rain = 0.0
	world.weather().left = 0.0
	world.weather().next_in = 1e9
	for i in range(60):
		world.tick(TickInput.away())
	assert_lt(hole.passages, Weather.IN_USE)
	hole.passages = 0
	_let_it_rain(8.0)
	assert_gt(hole.fallen, 0.0)
	assert_true(hole.is_worms)
	for i in range(60):
		world.surface.pour(hole.place + Vector2.from_angle(i * 2.4) * 1.6, 0.12)
	_let_it_rain(4.0)
	assert_false(hole.is_worms)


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
