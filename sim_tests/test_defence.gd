extends GutTest
# Defence tests (DESIGN.md §7.2, §15.4): soldiers go to the alarm and fight, workers never do.
# They run from the worm, and carry the larvae out by an entrance that it is not using, or to
# another chamber, and back again afterwards.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

# The numbers these tests go by, so that finding better ones for the game changes nothing here.
const WORM := {"first_arrival": 1e9, "spawn_interval": 240.0, "spawn_interval_min": 120.0, "spawn_interval_decay": 0.95,
	"health_first": 60.0, "first_few": 0, "weakest": 1.0, "health_per_ant": 0.0, "health_most": 200.0, "damage_per_second": 15.0, "retreat_health_pct": 0.2,
	"move_speed": 2.5, "nest_speed_mult": 1.0, "meal": 3.0, "crumbs_per_bite": 5.0, "crumbs_fill": 0.5, "ant_fill": 0.25, "bite_time": 1.5,
	"bite_reach": 0.8, "snap_rest": 5.0, "patience": 15.0, "starve_time": 0.0, "comes_back_after": 0.0, "hungry_vigour": 1.0, "smell_reach": 0.0, "scent_strength": 0.0, "digs_from": 99, "searches_for": 30.0, "digs_chance": 0.0, "dig_speed": 0.6, "through_time": 20.0, "crumbs_most": 0}
const COMBAT := {"soldier_health": 40.0, "soldier_damage_per_second": 8.0, "soldier_attack_range": 1.0, "soldier_holds": 1.0, "soldier_heal_time": 90.0, "worm_sight": 3.0, "dares_from": 0.0, "roused_time": 4.0, "worm_felt": 5.0, "messenger_speed": 1.3, "messenger_rest": 45.0, "messenger_felt_from": 3.5}

var tuning: Dictionary
var world: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"] = WORM.duplicate()
	tuning["combat"] = COMBAT.duplicate()
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1000.0
	tuning["surface"]["stone_count"] = 0
	tuning["surface"]["twig_count"] = 0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


func _tick_until(is_done: Callable, seconds := 60.0) -> bool:
	for i in range(roundi(seconds * 20)):
		if is_done.call():
			return true
		world.tick(TickInput.away())
	return false


func _send_close() -> Worm:
	var input := TickInput.away()
	input.send_worm = true
	world.tick(input)
	var worm := world.raids().worm
	worm.head.position = world.surface.entrances[0].place + Vector2(2.0, 0.0)
	worm.entrance_id = 0
	return worm


func _of(caste: Ant.Caste) -> Array:
	return world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == caste)


# The player's ant raises the alarm here, and stays.
func _raise_at(place: Vector2) -> void:
	var ant := world.find_ant(world.possessed_id)
	world._movement.place(ant, world.nest.terrain, place)
	ant.is_steered = true
	world.alarm().raise(ant, world)
	for i in range(2):
		world.alarm().lay(world, 1.0)  # Enough of it for an uproar.
	ant.is_steered = false


# A second entrance, dug from the end of the top chamber.
func _dig_second_entrance() -> void:
	for i in range(40):
		world.nest.terrain.hollow_out(Vector2(37.0, 4.6).lerp(Vector2(44.0, -0.5), i / 39.0), 0.65)
	_tick(1.0)
	assert_eq(world.nest.entrances.size(), 2)


# --- Soldiers -------------------------------------------------------------------------

func test_soldiers_go_to_where_the_alarm_was_raised():
	var from := Vector2(30.6, 4.0)
	# Whoever sees a worm goes on raising the alarm. One that only did so once would not always be
	# heard by all of them.
	var there := {}
	for i in range(20 * 40):
		if i % 40 == 0 and i < 400:
			_raise_at(from)
		world.tick(TickInput.away())
		for ant: Ant in _of(Ant.Caste.SOLDIER):
			if ant.position.distance_to(from) < 2.0:
				there[ant.id] = true
	assert_eq(there.size(), 2, "from the nursery all the way up")


func test_when_the_alarm_comes_from_outside_they_wait_inside_the_entrance():
	var entrance := world.surface.entrances[0]
	for i in range(6):
		world.surface.alarm_scent.lay(entrance.place + Vector2(i, 0), 30.0 + 10.0 * i)
	# Somebody comes home with it, as far as the nursery.
	world.nest.alarm_scent.lay(Vector2(31.0, 13.5), 60.0)
	var guards := func() -> Array: return _of(Ant.Caste.SOLDIER).filter(func(ant: Ant) -> bool:
		return ant.scene_id == 0 and ant.position.y < 3.0)
	assert_true(_tick_until(func() -> bool: return guards.call().size() == 2), "both of them")
	for i in range(20 * 5):
		world.tick(TickInput.away())
		for ant: Ant in _of(Ant.Caste.SOLDIER):
			assert_eq(ant.scene_id, 0, "none goes out to meet it alone")
	assert_true(_tick_until(func() -> bool: return _of(Ant.Caste.SOLDIER).all(func(ant: Ant) -> bool:
		return ant.state == Ant.State.IDLE), 240.0), "and when all is quiet they go about their business")


func test_two_soldiers_drive_off_the_first_worm_if_they_are_there_together():
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	for soldier: Ant in _of(Ant.Caste.SOLDIER):
		world._movement.place(soldier, world.nest.terrain, worm.mouth() + Vector2(0, 1.0))
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.LEAVING or worm.state == Worm.State.DEAD, 10.0))
	assert_eq(world.colony.larvae.size(), 3)
	assert_gte(_of(Ant.Caste.SOLDIER).size(), 1)


func test_a_worm_as_strong_as_they_come_kills_them_both():
	tuning["worm"]["health_first"] = 200.0
	_build()
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	for soldier: Ant in _of(Ant.Caste.SOLDIER):
		world._movement.place(soldier, world.nest.terrain, worm.mouth() + Vector2(0, 1.0))
	assert_true(_tick_until(func() -> bool: return _of(Ant.Caste.SOLDIER).is_empty(), 10.0))
	# 40 health at 15 a second is 2.7 seconds, and each of them does 8 a second meanwhile.
	assert_almost_eq(worm.health, 200.0 - 8.0 * (2.67 * 2 + 2.67), 6.0)


func test_a_soldier_that_sees_the_worm_goes_for_it_at_once():
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	var soldier: Ant = _of(Ant.Caste.SOLDIER)[0]
	world._movement.place(soldier, world.nest.terrain, worm.mouth() + Vector2(0, 2.4))
	assert_true(_tick_until(func() -> bool: return soldier.is_biting, 2.0))


# How far the worm gets in three seconds down the shaft, with so many soldiers at it that hold
# a quarter of it each.
func _gets_past(soldiers: int) -> float:
	tuning["combat"]["soldier_holds"] = 25.0
	tuning["combat"]["soldier_damage_per_second"] = 0.0
	tuning["worm"]["health_first"] = 100.0
	tuning["worm"]["damage_per_second"] = 0.0
	tuning["colony"]["starting_ants"] = 20
	tuning["colony"].erase("starting_soldiers")
	_build()
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	var all := _of(Ant.Caste.SOLDIER)
	assert_eq(all.size(), 4)
	for i in range(all.size()):
		if i < soldiers:
			world._movement.place(all[i], world.nest.terrain, worm.mouth() + Vector2(0, 0.5))
		else:
			world._die(all[i])
	_tick(0.5)
	assert_eq(worm.biters, soldiers)
	var from := worm.head.position.y
	_tick(3.0)
	return worm.head.position.y - from


func test_enough_soldiers_hold_it_fast_and_fewer_only_slow_it_down():
	var free := _gets_past(0)
	var slowed := _gets_past(2)
	assert_gt(free, 3.0)
	assert_between(slowed, free * 0.25, free * 0.75)
	assert_lt(_gets_past(4), 0.05)


func test_a_wounded_soldier_gets_over_it():
	var soldier: Ant = _of(Ant.Caste.SOLDIER)[0]
	soldier.health = 10.0
	_tick(45.0)
	assert_almost_eq(soldier.health, 30.0, 0.5, "half of it in half of 90 seconds")


# --- Workers --------------------------------------------------------------------------

func test_a_worker_never_bites():
	var worm := _send_close()
	for i in range(20 * 40):
		world.tick(TickInput.away())
		for ant: Ant in _of(Ant.Caste.WORKER):
			assert_false(ant.is_biting)
			assert_ne(ant.state, Ant.State.ATTACKING)
	assert_true(worm != null)


func test_a_worker_that_sees_the_worm_runs_and_raises_the_alarm():
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	var ant: Ant = _of(Ant.Caste.WORKER)[1]
	world._movement.place(ant, world.nest.terrain, worm.mouth() + Vector2(0, 2.2))
	var before := ant.position.distance_to(worm.mouth())
	_tick(0.05)
	assert_eq(ant.state, Ant.State.FLEEING)
	assert_gt(ant.alarm_left, 4.8)
	_tick(0.8)
	assert_gt(ant.position.distance_to(worm.mouth()), before)
	assert_gt(world.nest.alarm_scent.total(), 1.0)


func test_a_forager_outside_runs_too_and_then_goes_home():
	var ant: Ant = _of(Ant.Caste.WORKER)[1]
	world.go_out(ant)
	ant.state = Ant.State.FORAGING
	ant.position = Vector2(80, 40)
	ant.search_left = 100.0
	var input := TickInput.away()
	input.send_worm = true
	world.tick(input)
	world.raids().worm.head.position = Vector2(82.5, 40)
	world.raids().worm.drag_body()
	_tick(0.1)
	assert_eq(ant.state, Ant.State.FLEEING)
	assert_true(_tick_until(func() -> bool: return ant.state == Ant.State.RETURNING, 20.0))
	assert_not_null(world.find_ant(ant.id))


func test_whoever_runs_from_it_drops_her_load():
	var ant: Ant = _of(Ant.Caste.WORKER)[1]
	world.go_out(ant)
	ant.state = Ant.State.HAULING_SPOIL
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 5
	ant.position = Vector2(80, 40)
	ant.drop_distance = 1e6
	var worm := _send_close()
	worm.head.position = Vector2(82.5, 40)
	worm.drag_body()
	_tick(0.1)
	assert_eq(ant.state, Ant.State.FLEEING)
	assert_eq(ant.carried, Ant.Carried.NOTHING)


func test_nobody_goes_out_while_there_is_alarm():
	world.nest.forage_scent.lay(Vector2(26, 9.4), 1e4)
	for i in range(20 * 10):
		if i % 20 == 0:
			world.nest.alarm_scent.lay(Vector2(27, 9.0), 60.0)
		world.tick(TickInput.away())
	assert_eq(_of(Ant.Caste.WORKER).filter(func(ant: Ant) -> bool: return ant.scene_id == 1).size(), 0)


# --- The brood ------------------------------------------------------------------------

# Alarm at the way in, as strong as the player's, that has got to the brood too.
func _raise_alarm() -> void:
	_raise_at(Vector2(29.0, 2.0))
	world.nest.alarm_scent.lay(Vector2(30.5, 12.8), 30.0)


func test_with_a_second_entrance_the_larvae_are_carried_out_by_it_and_back():
	_dig_second_entrance()
	_send_close()
	_raise_alarm()
	var most_out := 0
	for i in range(20 * 50):
		world.tick(TickInput.away())
		most_out = maxi(most_out, world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.scene_id == 1).size())
		for larva in world.colony.larvae:
			if larva.scene_id == 1:
				assert_gt(world.find_ant(larva.carrier_id).position.distance_to(world.surface.entrances[1].place), 0.3)
				assert_eq(world.find_ant(larva.carrier_id).entrance_id, 1, "not by the worm's")
	assert_gte(most_out, 2)
	assert_true(_tick_until(func() -> bool: return world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0), 200.0),
		"back in their beds when all is quiet")


func test_with_one_entrance_they_are_carried_to_another_chamber():
	_raise_alarm()
	assert_true(_tick_until(func() -> bool: return world.colony.larvae.any(func(larva: Colony.Larva) -> bool:
		return larva.is_carried and larva.place.distance_to(Vector2(36.5, 5.2)) < 1.5)), "the end of the top chamber")
	assert_true(_tick_until(func() -> bool: return world.colony.larvae.all(func(larva: Colony.Larva) -> bool: return larva.bed >= 0), 200.0))


func test_nobody_carries_a_larva_past_the_worm():
	# It is in the shaft already, between the nursery and everything else.
	var worm := _send_close()
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	for soldier: Ant in _of(Ant.Caste.SOLDIER):
		world._die(soldier)
	world._movement.place(worm.head, world.nest.terrain, Vector2(30.4, 11.0))
	worm.path.clear()
	worm.path_scenes.clear()
	worm.drag_body()
	worm.swallowing = 3.0
	_raise_alarm()
	_tick(2.5)
	for larva in world.colony.larvae:
		assert_gt(larva.place.y, 12.0, "it stays in the nursery")


# --- The same run twice -----------------------------------------------------------------

func test_the_same_seed_with_a_worm_in_it_gives_byte_identical_worlds():
	tuning["worm"]["first_arrival"] = 10.0
	tuning["foraging"]["scout_chance"] = 0.05
	var ends: Array[PackedByteArray] = []
	var has_fought := false
	for run in range(2):
		_build()
		for tick in range(20 * 60):
			var input := TickInput.new(Vector2.from_angle(tick * 0.011) if tick % 300 < 200 else Vector2.ZERO)
			input.alarm = tick % 400 == 390
			input.act = tick % 150 < 30
			world.tick(input)
			has_fought = has_fought or (world.raids().worm != null and world.raids().worm.health < world.raids().worm.full_health)
		ends.append(Fingerprint.of(world))
	assert_true(has_fought, "or this proves little")
	assert_eq(ends[0], ends[1])
