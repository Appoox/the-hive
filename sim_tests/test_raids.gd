extends GutTest
# Worm tests (DESIGN.md §9, §15.4): when it comes, how it finds the nest, what it eats and in
# which order, and when it leaves. How ants defend themselves is in test_defence.gd.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

# The numbers these tests go by, so that finding better ones for the game changes nothing here.
const WORM := {"first_arrival": 1e9, "spawn_interval": 240.0, "spawn_interval_min": 120.0, "spawn_interval_decay": 0.95,
	"health_first": 60.0, "health_growth": 1.2, "health_most": 200.0, "damage_per_second": 15.0, "retreat_health_pct": 0.2,
	"move_speed": 2.5, "nest_speed_mult": 1.0, "meal": 3.0, "crumbs_per_bite": 5.0, "crumbs_fill": 0.5, "ant_fill": 0.25, "bite_time": 1.5,
	"bite_reach": 0.8, "snap_rest": 5.0, "patience": 15.0, "starve_time": 0.0, "comes_back_after": 0.0, "hungry_vigour": 1.0, "smell_reach": 0.0, "scent_strength": 0.0, "digs_from": 99, "searches_for": 30.0, "digs_chance": 0.0, "dig_speed": 0.6, "through_time": 20.0, "crumbs_most": 0}
const COMBAT := {"soldier_health": 40.0, "soldier_damage_per_second": 8.0, "soldier_attack_range": 1.0, "soldier_holds": 1.0, "soldier_heal_time": 90.0, "worm_sight": 3.0, "dares_from": 0.0, "roused_time": 4.0, "worm_felt": 5.0, "messenger_speed": 1.3, "messenger_rest": 45.0}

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


# A colony in which nobody gets in the worm's way: one worker, in the end of the top chamber.
func _build_defenceless() -> void:
	tuning["colony"]["starting_ants"] = 1
	tuning["colony"].erase("starting_soldiers")
	_build()
	world._movement.place(world.nest.ants[0], world.nest.terrain, Vector2(37.0, 5.3))


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


func _send() -> Worm:
	var input := TickInput.new()
	input.send_worm = true
	world.tick(input)
	return world.raids().worm


func _tick_until(is_done: Callable, seconds := 120.0) -> bool:
	for i in range(roundi(seconds * 20)):
		if is_done.call():
			return true
		world.tick(TickInput.new())
	return false


# Puts the worm right beside an entrance, so that it goes in soon.
func _bring_close(worm: Worm, entrance := 0) -> void:
	worm.head.position = world.surface.entrances[entrance].place + Vector2(2.0, 0.0)
	worm.entrance_id = entrance


# --- Coming ---------------------------------------------------------------------------

func test_the_first_few_are_weak_and_after_that_they_come_in_all_sizes():
	tuning["worm"].merge({"health_first": 100.0, "health_growth": 1.4, "health_most": 1500.0, "first_few": 3, "weakest": 0.6}, true)
	_build()
	var raids := world.raids()
	for visit in range(12):
		raids.visits = visit
		var lowest := INF
		var highest := 0.0
		for i in range(200):
			var strength := raids._strength_of_next(world._rng)
			lowest = minf(lowest, strength)
			highest = maxf(highest, strength)
		if visit < 3:
			assert_between(lowest, 60.0, 64.0)
			assert_between(highest, 96.0, 100.0)
		else:
			var most := minf(100.0 * pow(1.4, visit), 1500.0)
			assert_between(lowest, 100.0, 100.0 + (most - 100.0) * 0.06)
			assert_between(highest, 100.0 + (most - 100.0) * 0.94, most)


func test_without_a_weakest_each_is_stronger_than_the_last():
	var raids := world.raids()
	var last := 0.0
	for visit in range(5):
		raids.visits = visit
		var strength := raids._strength_of_next(world._rng)
		assert_almost_eq(strength, 60.0 * pow(1.2, visit), 0.01)
		assert_gt(strength, last)
		last = strength


func test_the_first_worm_comes_after_first_arrival_at_the_edge_of_the_map():
	tuning["worm"]["first_arrival"] = 3.0
	_build()
	_tick(2.9)
	assert_null(world.raids().worm)
	_tick(0.2)
	var worm := world.raids().worm
	assert_not_null(worm)
	var size := world.surface.size
	var to_edge := minf(minf(worm.head.position.x, size.x - worm.head.position.x), minf(worm.head.position.y, size.y - worm.head.position.y))
	# Where a tree stands it comes out from under its bark.
	assert_true(to_edge < 1.0 or world.surface.trunks.any(func(trunk: Trunk) -> bool: return trunk.distance_to(worm.head.position) < 1.0))
	var events := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.WORM_SPAWNED)
	assert_eq(events.size(), 1)


func test_each_one_is_bigger_than_the_last_up_to_a_limit():
	var strengths: Array[float] = []
	var lengths: Array[float] = []
	for i in range(9):
		var worm := _send()
		strengths.append(worm.health)
		lengths.append(worm.length)
		world.raids().worm = null
	for i in range(9):
		assert_almost_eq(strengths[i], minf(60.0 * pow(1.2, i), 200.0), 1e-3)
	assert_eq(strengths[7], 200.0)
	assert_lt(lengths[0], lengths[7])
	assert_eq(lengths[7], 8.0)


func test_there_is_never_more_than_one():
	var worm := _send()
	assert_eq(_send(), worm)


func test_the_next_one_comes_sooner_than_the_last_did_but_not_too_soon():
	var waits: Array[float] = []
	for i in range(20):
		_send()
		world.raids()._forget(world)
		waits.append(world.raids().next_in)
	assert_almost_eq(waits[0], 240.0 * 0.95, 1e-6)
	assert_lt(waits[5], waits[4])
	assert_eq(waits[19], 120.0)


func test_without_a_trail_it_goes_straight_to_the_nearest_entrance():
	_build_defenceless()
	var worm := _send()
	var from := worm.head.position
	var goal := world.surface.entrances[0].place
	_tick(from.distance_to(goal) / 2.5 * 0.5)
	assert_almost_eq(worm.head.position.distance_to(from) + worm.head.position.distance_to(goal), from.distance_to(goal), 0.3)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST, 30.0))


func test_it_follows_a_trail_to_the_entrance_that_the_trail_leads_to():
	# A second entrance 20 tiles to the right of the first, and a trail that comes from above
	# and ends there. The worm comes from the left, over the first one's side of it.
	for i in range(30):
		world.nest.terrain.hollow_out(Vector2(50.0, -0.4 + 0.1 * i), 0.65)
	_tick(0.3)
	var entrances := world.surface.entrances
	assert_eq(entrances.size(), 2)
	assert_almost_eq(entrances[1].place.x - entrances[0].place.x, 20.2, 0.6)
	var counts := [0, 0]
	for run in range(20):
		var worm := _send()
		worm.head.position = Vector2(entrances[0].place.x + 9.0, 14.0)
		worm.entrance_id = -1
		worm.head.stride_left = 0.0
		# The trail bends over to the second entrance from where the worm meets it.
		for i in range(130):
			world.surface.forage_scent.lay(Vector2(entrances[0].place.x + 9.0, 14.0).lerp(entrances[1].place, i / 129.0), 1.0)
		_tick(0.1)
		counts[worm.entrance_id] += 1
		world.raids().worm = null
	assert_gt(counts[1], 16, "out of 20, though the first one is about as near")


# --- Eating ---------------------------------------------------------------------------

func test_it_eats_larvae_first_until_it_has_had_its_fill_and_leaves():
	_build_defenceless()
	var worm := _send()
	_bring_close(worm)
	var food := world.colony.food
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.LEAVING, 60.0))
	assert_eq(world.colony.larvae.size(), 0, "all three")
	assert_almost_eq(world.colony.food, food, 10.0, "and nothing from the store")
	assert_eq(worm.eaten, 3.0)
	assert_true(_tick_until(func() -> bool: return world.raids().worm == null, 90.0), "off the map again")
	var events := world.drain_events()
	assert_eq(events.filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_DIED).size(), 3)
	assert_eq(events.filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.WORM_LEFT).size(), 1)
	assert_gt(world.raids().next_in, 200.0)


# --- Hunger ---------------------------------------------------------------------------

func _hungry_tuning() -> void:
	tuning["worm"].merge({"starve_time": 100.0, "comes_back_after": 20.0, "hungry_vigour": 0.5, "crumbs_most": 90}, true)


func test_one_that_finds_nothing_comes_back_hungrier():
	_hungry_tuning()
	_build_defenceless()
	world.colony.larvae.clear()
	world.colony.food = 0.0
	world.nest.share_out(0.0)
	world.colony.lose_queen()
	var worm := _send()
	var strength := worm.health
	var number := world.raids().scent_number(SceneSim.SceneId.NEST)
	_bring_close(worm)
	worm.bite_rest = 1e9  # It cannot snap at ants either.
	assert_true(_tick_until(func() -> bool: return world.raids().worm == null, 90.0), "it has gone")
	assert_eq(world.raids().hungry, worm)
	assert_almost_eq(world.raids().next_in, 20.0, 0.2)
	var hunger := worm.without_food
	assert_gt(hunger, 15.0)
	assert_true(_tick_until(func() -> bool: return world.raids().worm != null, 25.0), "and there it is again")
	assert_eq(world.raids().worm, worm, "the same one")
	assert_null(world.raids().hungry)
	assert_eq(worm.state, Worm.State.COMING)
	assert_almost_eq(worm.without_food, minf(hunger, 82.0), 1.0)
	assert_eq(worm.health, strength)
	assert_ne(world.raids().scent_number(SceneSim.SceneId.NEST), number, "ants raise the alarm about it again")


func test_one_that_has_eaten_does_not_come_back():
	_hungry_tuning()
	_build_defenceless()
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.eaten >= 1.0, 60.0))
	assert_lt(worm.without_food, 1.0)
	assert_true(_tick_until(func() -> bool: return world.raids().worm == null, 150.0))
	assert_null(world.raids().hungry)
	assert_gt(world.raids().next_in, 200.0)


func test_without_food_it_gets_weaker_and_dies_in_the_end():
	_hungry_tuning()
	_build_defenceless()
	var worm := _send()
	worm.without_food = 30.0
	assert_eq(worm.weakness(), 0.0, "at first it does not show")
	var fresh := world.raids()._speed()
	worm.without_food = 99.0
	assert_almost_eq(world.raids()._speed(), fresh * 0.5, fresh * 0.02)
	var full := world.raids().crumbs_of(Worm.new(9, worm.full_health, 0.1))
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.DEAD, 2.0))
	assert_eq(world.surface.remains.size(), 1, "and is food")
	assert_between(world.surface.remains[0].crumbs, 1, full - 1, "though less than one that has eaten")
	var events := world.drain_events()
	assert_eq(events.filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.WORM_DIED).size(), 1)
	assert_null(world.raids().hungry)


func test_in_the_ground_it_does_not_starve_but_dies_on_the_way():
	_hungry_tuning()
	_build_defenceless()
	var worm := _send()
	worm.state = Worm.State.SINKING
	worm.without_food = 150.0
	worm.head.position = Vector2(0.6, 30.0)
	assert_true(_tick_until(func() -> bool: return world.raids().worm == null, 30.0))
	assert_eq(world.raids().hungry, worm)
	assert_true(_tick_until(func() -> bool: return world.raids().worm != null, 25.0))
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.DEAD, Raids.LAST_STEPS + 1.0))
	assert_eq(worm.head.scene_id, SceneSim.SceneId.SURFACE)


func test_a_hungry_one_is_kept_with_the_colony():
	_hungry_tuning()
	_build_defenceless()
	var worm := _send()
	worm.without_food = 40.0
	world.raids().hungry = worm
	world.raids().worm = null
	var again := WorldState.give_back(WorldState.keep(world))
	assert_almost_eq(again.raids().hungry.without_food, 40.0, 1e-3)
	assert_null(again.raids().worm)


func test_it_is_slower_in_the_nest_than_outside():
	tuning["worm"]["nest_speed_mult"] = 0.4
	_build_defenceless()
	var worm := _send()
	_bring_close(worm)
	worm.head.position = world.surface.entrances[0].place + Vector2(8.0, 0.0)
	worm.head.bearing = PI  # Straight to the entrance, so that it has no curve to go.
	worm.head.wanted_bearing = PI
	var from := worm.head.position
	_tick(1.0)
	assert_almost_eq(worm.head.position.distance_to(from), 2.5, 0.2)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST and worm.mouth().y > 1.0))
	var gone := 0.0
	for i in range(20):
		from = worm.head.position
		_tick(0.05)
		gone += worm.head.position.distance_to(from)
	assert_almost_eq(gone, 1.0, 0.1)


# A worm in a nest with two workers. The player's is out of the way, and the other has just
# taken the only larva in its jaws, at the end of the nursery. Returns that one.
func _send_after_a_carrier() -> Ant:
	tuning["colony"]["starting_ants"] = 2
	tuning["colony"].erase("starting_soldiers")
	tuning["colony"]["soldier_ratio_default"] = 0.0
	tuning["colony"]["starting_larvae"] = 1
	_build()
	world._movement.place(world.find_ant(world.possessed_id), world.nest.terrain, Vector2(37.0, 5.3))
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	for ant in world.nest.ants:
		if ant.id != world.possessed_id:
			world.brood().let_go(ant)
			world._movement.place(ant, world.nest.terrain, Vector2(37.0, 13.9))
			world.brood().take(ant, world.colony.larvae[0])
			ant.state = Ant.State.CARRYING_BROOD
			return ant
	return null


# Until the worm eats. The ant with the larva is cornered: it cannot get away over the ceiling.
func _until_it_eats(carrier: Ant) -> bool:
	return _tick_until(func() -> bool:
		if carrier.carried == Ant.Carried.LARVA:
			world._movement.place(carrier, world.nest.terrain, world.nest.floor_below(world.nest.nursery))
		return world.raids().worm.state == Worm.State.EATING)


func test_it_follows_a_larva_that_is_carried_and_takes_it_out_of_the_jaws():
	var carrier := _send_after_a_carrier()
	var worm := world.raids().worm
	_tick(0.1)
	assert_eq(worm.prey, Worm.Prey.CARRIED)
	assert_true(_until_it_eats(carrier))
	assert_eq(worm.prey, Worm.Prey.LARVA)
	assert_ne(carrier.carried, Ant.Carried.LARVA)
	assert_eq(world.colony.larvae.size(), 1, "it is still in its mouth")
	_tick(1.6)
	assert_eq(world.colony.larvae.size(), 0)
	assert_eq(worm.eaten, 1.0)


func test_it_drops_the_larva_in_its_mouth_when_it_is_driven_off():
	var carrier := _send_after_a_carrier()
	var worm := world.raids().worm
	assert_true(_until_it_eats(carrier))
	worm.state = Worm.State.LEAVING
	_tick(0.05)
	var larva := world.colony.larvae[0]
	assert_eq(worm.eaten, 0.0)
	assert_lt(larva.place.distance_to(worm.mouth()), 1.0)
	_tick(1.6)
	assert_eq(world.colony.larvae.size(), 1, "and it lives")


func test_without_brood_it_goes_for_the_store():
	_build_defenceless()
	world.colony.larvae.clear()
	var worm := _send()
	_bring_close(worm)
	var food := world.colony.food
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.LEAVING, 60.0))
	assert_almost_eq(world.colony.food, food - 6 * 5 * 10.0, 10.0, "six bites of five crumbs")
	assert_false(world.colony.is_dead)


# --- When the player has closed the way there --------------------------------------------------

# Closes the shaft of the hand-made nest between the store and the brood.
func _close_below_the_store() -> void:
	world.closing().close(Closing.Plug.new(Vector2(30.7, 11.0), Vector2.DOWN, float(tuning["nestwork"]["plug_radius"])), world)


# The longest time that the worm's head stays where it is while it hunts, in these seconds.
func _stands_still_for(worm: Worm, seconds: float) -> float:
	var longest := 0.0
	var still := 0.0
	var from := worm.head.position
	for i in range(roundi(seconds * 20)):
		_tick(0.05)
		if worm.state != Worm.State.HUNTING or worm.head.position.distance_to(from) > 0.2:
			from = worm.head.position
			still = 0.0
		still += 0.05
		longest = maxf(longest, still)
	return longest


func test_when_the_way_to_the_larvae_is_closed_it_digs_through_and_that_takes_a_while():
	_build_defenceless()
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.prey == Worm.Prey.LARVA))
	var larvae := world.colony.larvae.size()
	_close_below_the_store()
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.DIGGING, 30.0))
	assert_false(_tick_until(func() -> bool: return worm.state != Worm.State.DIGGING, 15.0), "it is held up")
	assert_eq(world.colony.larvae.size(), larvae, "and the larvae are safe so long")
	assert_true(_tick_until(func() -> bool: return world.colony.larvae.size() < larvae, 30.0))


func test_and_when_the_way_to_the_queen_is_closed():
	_build_defenceless()
	world.colony.larvae.clear()
	world.colony.food = 0.0
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.prey == Worm.Prey.QUEEN))
	_close_below_the_store()
	world.colony.food = 500.0
	assert_true(_tick_until(func() -> bool: return worm.prey == Worm.Prey.STORE, 5.0))


func test_and_when_all_the_larvae_are_carried_on_the_other_side():
	var carrier := _send_after_a_carrier()
	var worm := world.raids().worm
	_tick(0.1)
	assert_eq(worm.prey, Worm.Prey.CARRIED)
	world.colony.food = 500.0
	_close_below_the_store()
	assert_true(_tick_until(func() -> bool: return worm.prey == Worm.Prey.STORE, 5.0))
	assert_eq(carrier.carried, Ant.Carried.LARVA)


func test_with_nothing_to_eat_it_searches_for_a_while_and_leaves():
	_build_defenceless()
	world.colony.food = 0.0
	world.colony.larvae.clear()
	world.colony.lose_queen()
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	_close_below_the_store()
	assert_lt(_stands_still_for(worm, 12.0), 1.0)
	assert_eq(worm.prey, Worm.Prey.NONE)
	assert_true(_tick_until(func() -> bool: return worm.state == Worm.State.LEAVING, 10.0))
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.SURFACE, 30.0))


func test_shut_in_it_does_not_stand_still_either():
	_build_defenceless()
	world.colony.food = 0.0
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST and worm.mouth().y > 8.0))
	_close_below_the_store()
	world.closing().close(Closing.Plug.new(Vector2(28.9, 2.9), Vector2.DOWN, float(tuning["nestwork"]["plug_radius"])), world)
	assert_lt(_stands_still_for(worm, 40.0), 1.5)
	assert_eq(worm.head.scene_id, SceneSim.SceneId.NEST)


func test_with_nothing_else_to_eat_it_kills_the_queen_and_the_colony_lives_on_without_her():
	_build_defenceless()
	world.colony.larvae.clear()
	world.colony.food = 0.0
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return world.colony.is_queen_dead, 60.0))
	assert_false(world.colony.is_dead)
	assert_eq(world.chronicle.queen_died_at, roundi(world.chronicle.seconds), "it is written down")
	assert_eq(world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.QUEEN_DIED).size(), 1)


func test_a_worker_that_gets_too_close_is_eaten_and_fills_it_only_a_little():
	var worm := _send()
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	for soldier in world.nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER):
		world._die(soldier)
	worm.bite_rest = 0.0
	worm.eaten = 0.0
	var victim := world.nest.ants[3]
	world._movement.place(victim, world.nest.terrain, worm.mouth())
	_tick(0.05)
	assert_null(world.find_ant(victim.id))
	assert_eq(worm.eaten, 0.25)


func test_the_players_ant_is_eaten_at_once_and_the_player_goes_on_out_of_its_sight():
	_send()
	var worm := world.raids().worm
	_bring_close(worm)
	assert_true(_tick_until(func() -> bool: return worm.head.scene_id == SceneSim.SceneId.NEST))
	var mine := world.find_ant(world.possessed_id)
	var close_by := world.nest.ants[1]
	worm.bite_rest = 0.0
	world._movement.place(close_by, world.nest.terrain, worm.mouth() + Vector2(0, 1.6))
	world._movement.place(mine, world.nest.terrain, worm.mouth())
	world.tick(TickInput.new())
	assert_null(world.find_ant(mine.id))
	assert_ne(world.possessed_id, close_by.id, "not the nearest, who is likely to be next")
	assert_false(world.raids().is_seen_from(world.find_ant(world.possessed_id).position, world.find_ant(world.possessed_id).scene_id))


# --- Its body --------------------------------------------------------------------------

func test_its_body_follows_wherever_its_head_has_been():
	var worm := Worm.new(0, 60.0, 0.0)
	worm.head.scene_id = SceneSim.SceneId.SURFACE
	for i in range(101):
		worm.head.position = Vector2(i * 0.1, 0.0) if i <= 50 else Vector2(5.0, (i - 50) * 0.1)
		worm.drag_body()
	# 4 tiles long, and the head is 5 tiles past the corner.
	var body := worm.body(SceneSim.SceneId.SURFACE, 9)
	assert_eq(body.size(), 9)
	for i in range(9):
		assert_almost_eq(body[i], Vector3(5.0, 5.0 - i * 0.5, i), Vector3.ONE * 0.02)
	assert_lt(worm.path.size(), 45, "what is behind its tail is forgotten")


func test_it_comes_out_of_the_ground_bit_by_bit_and_goes_back_in_the_same_way():
	var worm := Worm.new(0, 60.0, 0.0)
	worm.head.scene_id = SceneSim.SceneId.SURFACE
	for i in range(11):
		worm.head.position = Vector2(i * 0.1, 0.0)
		worm.drag_body()
	assert_eq(worm.body(SceneSim.SceneId.SURFACE, 9).size(), 3, "one tile of four")
	for i in range(11, 101):
		worm.head.position = Vector2(i * 0.1, 0.0)
		worm.drag_body()
	worm.sunk = 3.0
	var body := worm.body(SceneSim.SceneId.SURFACE, 9)
	assert_eq(body.size(), 3)
	assert_almost_eq(body[0], Vector3(10.0, 0.0, 6.0), Vector3.ONE * 0.02, "its tail is still to come")


func test_part_of_it_can_be_in_the_nest_and_the_rest_still_outside():
	var worm := Worm.new(0, 60.0, 0.0)
	worm.head.scene_id = SceneSim.SceneId.SURFACE
	for i in range(61):
		worm.head.position = Vector2(i * 0.1, 0.0)
		worm.drag_body()
	worm.head.scene_id = SceneSim.SceneId.NEST
	worm.head.display_normal = Vector2.ZERO
	for i in range(16):
		worm.head.position = Vector2(30.0, i * 0.1)
		worm.drag_body()
	var inside := worm.body(SceneSim.SceneId.NEST, 9).size()
	assert_almost_eq(inside, 4, 1)
	assert_almost_eq(inside + worm.body(SceneSim.SceneId.SURFACE, 9).size(), 9, 1)
	assert_lt(worm.distance_to(Vector2(5.5, 0.5), SceneSim.SceneId.SURFACE), 0.6)
	assert_lt(worm.distance_to(Vector2(30.5, 0.5), SceneSim.SceneId.NEST), 0.6)
