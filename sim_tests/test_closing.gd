extends GutTest
# Tests for closing a tunnel (DESIGN.md §4.6, §15.4): where the player's ant can do it, what
# that does to the ways through the nest, and workers that open it again.

var tuning: Dictionary
var world: World
var ant: Ant

# The shipped nest: a shaft with three chambers. The top one is to its right with its floor at
# y = 5.4, then the granary to its left, at 9.6, and the nursery to its right, at 14.
const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# A place on the shaft's wall between the granary and the nursery, and one between the top
# chamber and the granary.
const LOWER_SHAFT := Vector2(30.0, 10.6)
const UPPER_SHAFT := Vector2(29.0, 7.4)


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1e5
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	ant = world.find_ant(world.possessed_id)


# Puts the player's ant here, facing up the shaft, or down it.
func _put(at: Vector2, faces_up: bool) -> void:
	world._movement.place(ant, world.nest.terrain, at)
	var along := Vector2(-ant.normal.y, ant.normal.x)
	ant.facing_sign = 1 if (along.y < 0.0) == faces_up else -1
	ant.heading = 0.0 if ant.facing_sign > 0 else PI


func _hold(seconds: float, way := Vector2.ZERO) -> void:
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new(way)
		input.act = true
		world.tick(input)


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


# Whether an ant can get from here to the brood.
func _has_way_to_brood(from: Vector2) -> bool:
	var place := Surface.nearest(world.nest.terrain, from)
	return world.nest.way_to_brood.distance_from(place["square"], place["index"]) < INF


func test_in_a_tunnel_the_button_closes_it_and_in_a_chamber_it_does_not():
	_put(LOWER_SHAFT, true)
	assert_eq(world.deed(), Handling.Deed.CLOSE_TUNNEL)
	_put(Vector2(35.0, 5.3), true)
	assert_eq(world.deed(), Handling.Deed.NONE, "in the middle of the top chamber")
	_put(Vector2(37.2, 5.3), true)
	for facing: int in [1, -1]:
		ant.facing_sign = facing
		assert_eq(world.deed(), Handling.Deed.NONE, "nor at its low end, which leads nowhere")


func test_not_close_to_the_top_so_that_an_entrance_never_closes():
	_put(Vector2(28.4, 2.4), true)
	assert_ne(world.deed(), Handling.Deed.NONE, "the plug would be below the ant")
	_put(Vector2(28.4, 2.4), false)
	assert_eq(world.deed(), Handling.Deed.NONE, "and here above it")


func test_the_earth_comes_down_behind_the_ant_after_a_second():
	_put(LOWER_SHAFT, true)
	var open := world.nest.terrain.open_area()
	_hold(0.9)
	assert_eq(world.nest.plugs.size(), 0)
	assert_almost_eq(world.closing_share(), 0.9, 0.06)
	world.drain_events()
	_hold(0.2)
	assert_eq(world.nest.plugs.size(), 1)
	assert_eq(world.closing_share(), 0.0)
	var plug := world.nest.plugs[0]
	assert_gt(plug.middle.y, LOWER_SHAFT.y + 0.8, "below it, because it faced up")
	assert_lt(world.nest.terrain.open_area(), open - 1.0)
	var events := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.TILE_COLLAPSED)
	assert_eq(events.size(), 1)
	assert_eq(events[0].position, plug.middle)
	assert_gt(ant.position.distance_to(plug.middle), 0.85, "and not on top of it")


func test_letting_go_too_soon_closes_nothing():
	_put(LOWER_SHAFT, true)
	for i in range(5):
		_hold(0.8)
		_wait(0.05)
	assert_eq(world.nest.plugs.size(), 0)


func test_an_ant_that_runs_on_meanwhile_closes_the_tunnel_behind_it():
	_put(Vector2(31.3, 11.0), true)
	assert_eq(world.deed(), Handling.Deed.CLOSE_TUNNEL)
	var from := world.closing().plug_behind(ant, world).middle
	_hold(1.1, Vector2(0, -0.35))
	assert_eq(world.nest.plugs.size(), 1)
	assert_lt(world.nest.plugs[0].middle.y, from.y - 1.0, "where it had got to by then")
	assert_gt(world.nest.plugs[0].middle.y, ant.position.y + 0.7)


func test_an_ant_that_has_run_out_of_the_tunnel_closes_the_end_of_it():
	# Down the lower shaft and into the nursery, all with the button held.
	_put(Vector2(31.3, 11.4), true)
	ant.facing_sign = -ant.facing_sign
	_wait(0.5)
	assert_eq(world.deed(), Handling.Deed.CLOSE_TUNNEL)
	var gap_time := 0.0
	for i in range(21):
		var input := TickInput.new()
		input.act = true
		ant.facing_gap_time = gap_time
		world._movement.follow(ant, world.nest.terrain, world.nest.way_to_brood, 0.05)
		gap_time = ant.facing_gap_time
		world.tick(input)
	assert_gt(ant.position.y, 13.0, "it is in the nursery")
	assert_eq(world.nest.plugs.size(), 1)
	assert_between(world.nest.plugs[0].middle.y, 10.5, 13.0, "and the shaft above it is closed")


# Until v0.11.7 it offered to close a tunnel around a bend too, where the earth would have come down on the ant, and then nothing happened however long one held it.
func test_wherever_the_button_offers_it_the_earth_comes_down_clear_of_the_ant():
	var terrain := world.nest.terrain
	# A tunnel with sharp bends, off the lower end of the shaft.
	var corners: Array[Vector2] = [Vector2(35.0, 13.4), Vector2(43.0, 13.4), Vector2(43.0, 10.0), Vector2(46.0, 9.4), Vector2(43.6, 7.4), Vector2(46.0, 5.0)]
	for i in range(corners.size() - 1):
		for k in range(ceili(corners[i].distance_to(corners[i + 1]) / 0.3) + 1):
			terrain.hollow_out(corners[i].move_toward(corners[i + 1], k * 0.3), 0.5)
	_wait(2.0)
	var offered := 0
	for i in range(corners.size() - 1):
		for k in range(ceili(corners[i].distance_to(corners[i + 1]) / 0.2) + 1):
			for side: float in [-0.45, 0.45]:
				for faces_up: bool in [true, false]:
					var way := corners[i].direction_to(corners[i + 1])
					_put(corners[i].move_toward(corners[i + 1], k * 0.2) + way.orthogonal() * side, faces_up)
					var plug := world.closing().plug_behind(ant, world)
					if plug != null:
						offered += 1
						assert_gte(plug.middle.distance_to(ant.position), world.closing().plug_radius, "at %s" % ant.position)
	assert_gt(offered, 60)


func test_nothing_gets_past():
	assert_true(_has_way_to_brood(Vector2(26, 9.5)))
	_put(LOWER_SHAFT, true)
	_hold(1.1)
	for i in range(10):
		_wait(0.05)
		if not _has_way_to_brood(Vector2(26, 9.5)):
			break
	assert_false(_has_way_to_brood(Vector2(26, 9.5)), "from the granary")
	assert_true(_has_way_to_brood(Vector2(35, 13.9)), "but in the nursery itself there is")


func test_a_worker_opens_it_again():
	_put(LOWER_SHAFT, true)
	var open := world.nest.terrain.open_area()
	_hold(1.1)
	var diggers := {}
	for i in range(20 * 60):
		world.tick(TickInput.new())
		for other in world.nest.ants:
			if other.state == Ant.State.DIGGING:
				diggers[other.id] = true
		if world.nest.plugs.is_empty():
			break
	assert_eq(world.nest.plugs.size(), 0, "within a minute")
	assert_false(ant.id in diggers, "somebody else does it")
	_wait(1.0)
	assert_true(_has_way_to_brood(Vector2(26, 9.5)))
	assert_gt(world.nest.terrain.open_area(), open - 0.1)


func test_of_two_in_a_row_they_open_the_one_that_they_can_get_to():
	# The upper one is closed first. Everybody sits below the lower one, and the store is between them.
	var nest := world.nest
	var closing := world.closing()
	var entrance := nest.entrances[0]
	var upper := closing.plug_in_shaft(entrance, 3.2, world)
	closing.close(upper, world)
	var lower: Closing.Plug = null
	var y := upper.middle.y + 2.0
	while lower == null and y < nest.nursery.y:
		lower = closing.plug_in_shaft(entrance, y, world)
		y += 0.4
	assert_not_null(lower)
	closing.close(lower, world)
	for one in nest.ants:
		world.movement().place(one, nest.terrain, nest.floor_below(nest.nursery))
	world.tick(TickInput.away())
	world.tick(TickInput.away())
	world.tick(TickInput.away())
	assert_false(upper.is_in_reach(nest.ants[0]))
	assert_true(lower.is_in_reach(nest.ants[0]))
	for i in range(120 * 20):
		if nest.plugs.is_empty():
			break
		world.tick(TickInput.away())
	assert_eq(nest.plugs.size(), 0, "the lower one first, and then the upper one")


func test_nobody_opens_it_while_there_is_alarm():
	_put(LOWER_SHAFT, true)
	_hold(1.1)
	for i in range(20 * 40):
		if i % 40 == 0:
			world.nest.alarm_scent.lay(Vector2(29.5, 9.0), 20.0)
		world.tick(TickInput.new())
	assert_eq(world.nest.plugs.size(), 1)


func test_an_ant_with_food_waits_until_the_way_is_open_and_then_goes_on():
	var other := world.nest.ants[1]
	world._movement.place(other, world.nest.terrain, Vector2(29.2, 2.0))
	other.state = Ant.State.RETURNING
	other.carried = Ant.Carried.FOOD
	_put(UPPER_SHAFT, false)
	_hold(1.1)
	assert_eq(world.nest.plugs.size(), 1)
	_wait(3.0)
	assert_eq(other.state, Ant.State.IDLE)
	world.drain_events()
	for i in range(20 * 90):
		world.tick(TickInput.new())
		if world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.FOOD_DEPOSITED):
			pass_test("the crumb gets to the store")
			return
	fail_test("the crumb is still on its way after 90 seconds")


func test_the_worm_is_held_up_by_it():
	_put(UPPER_SHAFT, false)
	_hold(1.1)
	world.nest.alarm_scent.lay(Vector2(29.0, 3.0), 200.0)  # Nobody opens it meanwhile.
	for soldier in world.nest.ants.filter(func(a: Ant) -> bool: return a.caste == Ant.Caste.SOLDIER):
		world._die(soldier)
	var input := TickInput.new()
	input.send_worm = true
	world.tick(input)
	world.raids().worm.head.position = world.surface.entrances[0].place + Vector2(3, 0)
	var held_for := 0.0
	for i in range(20 * 90):
		if i % 100 == 0:
			world.nest.alarm_scent.lay(Vector2(29.0, 3.0), 50.0)
		world.tick(TickInput.new())
		var worm := world.raids().worm
		if worm == null:
			break
		if worm.state == Worm.State.DIGGING:
			held_for += 0.05
		if worm.head.scene_id == SceneSim.SceneId.NEST and worm.mouth().y > 9.0:
			break
	assert_almost_eq(held_for, float(tuning["worm"]["through_time"]), 3.0)
	assert_true(world.nest.plugs.is_empty(), "and then the way is open again")


func test_no_plug_where_the_worm_is():
	_put(LOWER_SHAFT, true)
	var input := TickInput.new()
	input.send_worm = true
	world.tick(input)
	var worm := world.raids().worm
	worm.head.scene_id = SceneSim.SceneId.NEST
	world._movement.place(worm.head, world.nest.terrain, Vector2(30.4, 12.8))
	worm.drag_body()
	assert_ne(world.deed(), Handling.Deed.CLOSE_TUNNEL)


func test_a_larva_and_a_crumb_that_lay_there_lie_beside_it_afterwards():
	_put(LOWER_SHAFT, true)
	var middle := world.closing().plug_behind(ant, world).middle
	var larva := world.colony.larvae[0]
	larva.bed = -1
	larva.place = middle
	world.nest.loose_crumbs.append(middle)
	world.closing().close(world.closing().plug_behind(ant, world), world)
	assert_false(world.nest.terrain.is_solid(world.nest.terrain.cell_at(larva.place)))
	assert_false(world.nest.terrain.is_solid(world.nest.terrain.cell_at(world.nest.loose_crumbs[0])))
