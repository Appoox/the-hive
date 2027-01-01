extends GutTest
# Loose dirt (DESIGN.md §4.3): it blocks the way for everybody but the player's ant, workers
# carry it out from the outside in, the player can carry it too, and a wide tunnel is closed
# with what lies close by.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# In the hand-made nest: on the floor of the top chamber, and where a tunnel down from there goes.
const TOP_FLOOR := Vector2(34.0, 5.3)
const TUNNEL := Vector2(34.0, 5.9)

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1e4
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)


# Digs a tunnel down from the top chamber, as an ant would: with loose dirt in it.
func _dig_down(bites: int) -> void:
	for i in range(bites):
		var centre := TUNNEL + Vector2(0.0, i * 0.8)
		nest._dug(ant, centre, nest.terrain.apply_bite(centre, 0.65, 1e6), [] as Array[SimEvent])


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.new())


# How far it is from one place to another for anybody but the player's ant.
func _way(from: Vector2, to: Vector2) -> float:
	var here := Surface.nearest(nest.terrain, from)
	return nest.way_to(to, world.movement()).distance_from(here["square"], here["index"])


func test_nobody_gets_into_a_fresh_tunnel_but_out_of_it():
	var room := world.room()
	_dig_down(3)
	_tick(0.5)
	var end := TUNNEL + Vector2(0.0, 2.1)
	assert_eq(_way(TOP_FLOOR + Vector2(-2.0, 0.0), end), INF, "in there is no way")
	assert_lt(_way(end, nest.granary), INF, "but out of it there is")
	assert_eq(world.room(), room, "and it is no room for anybody")


func test_workers_clear_it_from_the_outside_in():
	tuning["nestwork"]["haul_chance"] = 1.0
	_build()
	var room := world.room()
	_dig_down(3)
	var end := TUNNEL + Vector2(0.0, 2.1)
	var left_at := 0.0
	for i in range(20 * 240):
		world.tick(TickInput.away())
		if nest.spoil.is_empty():
			break
		if left_at == 0.0 and nest.dirt_area() < 1.5:
			var cells := 0
			for pile in nest.spoil:
				for cell in pile.cells:
					left_at += nest.terrain.cell_centre(cell).y
					cells += 1
			left_at /= cells
	assert_eq(nest.spoil.size(), 0, "all of it is out")
	assert_gt(left_at, TUNNEL.y + 0.95, "what lay furthest in was last")
	assert_lt(_way(TOP_FLOOR + Vector2(-2.0, 0.0), end), INF)
	assert_gt(world.room(), room)


func test_the_players_ant_wades_through_it_slowly():
	_dig_down(3)
	_tick(0.2)
	world._movement.place(ant, nest.terrain, TUNNEL + Vector2(-0.6, 0.6))
	_tick(0.05)
	assert_true(ant.is_in_dirt)
	var from := ant.position
	_tick(0.2, TickInput.new(Vector2.DOWN))
	assert_almost_eq(ant.position.distance_to(from), float(tuning["movement"]["crawl_speed"]) * 0.35 * 0.2, 0.12)


func test_the_player_can_carry_it_away_and_put_it_in_somebodys_way():
	_dig_down(2)
	_tick(0.2)
	world._movement.place(ant, nest.terrain, TOP_FLOOR + Vector2(-0.3, 0.0))
	assert_eq(world.deed(), Handling.Deed.TAKE_DIRT)
	var dirt := nest.dirt_area()
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	_tick(0.1)
	assert_eq(ant.carried, Ant.Carried.SPOIL)
	# As much as it can carry, if there is so much within its reach.
	var taken := dirt - nest.dirt_area()
	assert_almost_eq(taken, ant.load_cells / 64.0, 0.001)
	assert_between(taken, 1.2, float(tuning["nestwork"]["player_load"]) + 0.02)
	# In the shaft between the store and the brood two loads close the way.
	for i in range(2):
		ant.carried = Ant.Carried.SPOIL
		ant.load_cells = world.hauling().cells_per_load(nest.terrain, true)
		world._movement.place(ant, nest.terrain, Vector2(30.1, 11.0 + i * 0.3))
		assert_eq(world.deed(), Handling.Deed.PUT_DOWN_DIRT)
		world.tick(press)
		_tick(0.1)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(_way(nest.granary, nest.nursery), INF, "nobody gets down to the brood")


func test_whoever_is_cut_off_clears_the_way_however_hungry_it_is():
	tuning["nestwork"]["haul_chance"] = 0.0
	_build()
	# The way from the top chamber down to the store is full of dirt.
	nest.put_dirt(Vector2(30.1, 8.0), 180)
	_tick(0.5)
	var others := nest.ants.filter(func(other: Ant) -> bool: return other != ant and other.caste == Ant.Caste.WORKER)
	for other: Ant in others:
		world._movement.place(other, nest.terrain, Vector2(33.0, 5.3))
		other.reserve = other.full_reserve * 0.35
	others[0].carried = Ant.Carried.FOOD
	others[0].state = Ant.State.RETURNING
	assert_true(nest.is_cut_off(others[0]))
	_tick(90.0)
	assert_false(nest.is_cut_off(others[0]), "they have got through")
	assert_lt(others[0].hunger(), 0.6, "and to the food")


# As it was in a colony that starved beside a full store: somebody had dug at the foot of the shaft, and there was more dirt in it than all who were shut in could take into their jaws.
func test_dirt_between_the_store_and_the_brood_is_cleared_in_winter_too():
	world.seasons().skipped = 3
	_tick(0.2, TickInput.away())
	assert_true(nest.is_winter)
	nest.put_dirt(Vector2(30.6, 11.0), 170)
	for one in nest.ants:
		world.movement().place(one, nest.terrain, nest.granary)
		one.state = Ant.State.IDLE
		one.rest_left = 1.0
	_tick(0.5, TickInput.away())
	assert_eq(_way(nest.granary, nest.nursery), INF, "nobody gets down to the brood")
	var took := 0.0
	while took < 120.0 and _way(nest.granary, nest.nursery) == INF:
		_tick(1.0, TickInput.away())
		took += 1.0
		assert_true(world.surface.ants.is_empty(), "nobody goes out with it")
	assert_lt(took, 120.0)
	gut.p("free after %.0f s" % took)


func test_whoever_is_shut_in_with_more_than_all_can_carry_gets_out():
	tuning["colony"]["starting_food"] = 400
	_build()
	nest.put_dirt(Vector2(30.1, 11.5), 420)
	_tick(0.5)
	var others := nest.ants.filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.WORKER)
	for other: Ant in others:
		world._movement.place(other, nest.terrain, nest.nursery)
	_tick(0.2)
	assert_true(others.all(func(other: Ant) -> bool: return nest.distance_to(nest.entrances[0], other) == INF), "nobody gets out")
	assert_gt(nest.dirt_area() * 64.0, others.size() * world.hauling().cells_per_load(nest.terrain) + 100.0, "and that is more than they can carry")
	_tick(100.0)
	assert_false(others.any(func(other: Ant) -> bool: return other.scene_id == nest.id and other.is_on_surface() and nest.distance_to(nest.entrances[0], other) == INF), "they have got through")
	assert_false(others.any(func(other: Ant) -> bool: return other.scene_id == nest.id and other.is_on_surface() and other.carried == Ant.Carried.SPOIL and nest.distance_to(nest.entrance_of(other), other) == INF), "nobody stands there with full jaws")


func test_a_load_goes_out_by_another_hole_if_the_first_is_closed():
	# A second shaft, from the far end of the top chamber.
	for i in range(40):
		nest.terrain.hollow_out(Vector2(37.0, 4.6).lerp(Vector2(44.0, -0.5), i / 39.0), 0.65)
	_tick(0.5)
	assert_eq(nest.entrances.size(), 2)
	nest.spoil.clear()
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	world._movement.place(other, nest.terrain, TOP_FLOOR)
	other.state = Ant.State.HAULING_SPOIL
	other.carried = Ant.Carried.SPOIL
	other.load_cells = 30
	other.entrance_id = 0
	# From wall to wall.
	for i in range(5):
		nest.put_dirt(Vector2(nest.entrances[0].x, 1.6 + i * 0.4), 160)
	_tick(0.5)
	assert_eq(nest.distance_to(nest.entrances[0], other), INF, "it is closed")
	_tick(1.0)
	assert_eq(other.entrance_id, 1, "it goes to the other")
	for i in range(40):
		_tick(1.0)
		if other.scene_id == SceneSim.SceneId.SURFACE:
			break
	assert_eq(other.scene_id, SceneSim.SceneId.SURFACE, "and out there")


func test_dirt_across_from_where_one_stands_can_be_got_at():
	# It lies along one wall of the shaft. An ant on the other wall can step over into it.
	var wall := Surface.nearest(nest.terrain, Vector2(29.0, 7.0))
	var across := Surface.nearest(nest.terrain, Vector2(30.4, 7.0))
	nest.put_dirt((wall["point"] as Vector2) + Vector2(0.15, 0.0), 24)
	_tick(0.5)
	assert_true(OutlineGraph.is_loose(nest.terrain, wall["square"], wall["index"]))
	assert_false(OutlineGraph.is_loose(nest.terrain, across["square"], across["index"]))
	assert_lt(nest.way_to_spoil.distance_from(across["square"], across["index"]), 0.3)


# As it was in a game with a player who did anything at all: the way to the last bits of dirt ended on the wall across from them, a hair's breadth too far away. Two workers reached for them for ever.
func test_nobody_reaches_for_ever_for_what_is_out_of_reach():
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	var wall := Surface.nearest(nest.terrain, Vector2(29.0, 7.0))
	world._movement.place(other, nest.terrain, wall["point"])
	var nose := NestSim.nose_of(other)
	# So far along the shaft that it is a little out of reach.
	nest.put_dirt(nose + Vector2(0.4, 1.75), 5)
	other.state = Ant.State.HAULING_SPOIL
	other.work_left = 0.0
	assert_eq(nest.take_dirt(nose, 10, Hauling.GRASP, false).size(), 0)
	assert_false(world.hauling().gather(other, nest, 0.05).is_empty(), "she reaches further")
	assert_eq(other.carried, Ant.Carried.SPOIL)
	# And what is really too far away she leaves alone in the end.
	other.carried = Ant.Carried.NOTHING
	nest.put_dirt(nose + Vector2(0.4, 3.4), 5)
	for i in range(Hauling.TRIES):
		assert_eq(other.state, Ant.State.HAULING_SPOIL)
		other.work_left = 0.0
		assert_true(world.hauling().gather(other, nest, 0.05).is_empty())
	assert_eq(other.state, Ant.State.IDLE)


func test_what_lies_among_the_brood_is_carried_away_first():
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	nest.put_dirt(TOP_FLOOR - Vector2(0.0, 0.2), 60)
	nest.put_dirt(nest.nursery + Vector2(3.0, 0.0), 12)
	nest.build_ways(world.movement())
	world._movement.place(other, nest.terrain, TOP_FLOOR + Vector2(-3.0, 0.0))
	other.state = Ant.State.HAULING_SPOIL
	other.work_left = world.hauling().spoil_haul_time
	for i in range(1200):
		if other.carried == Ant.Carried.SPOIL:
			break
		world.tick(TickInput.new())
	assert_eq(other.carried, Ant.Carried.SPOIL)
	assert_true(Brood.is_in_nursery(other.position, nest), "although there was some right beside her")
	# With none there any more the other counts as before, and it is no further away than it was.
	nest.take_dirt(nest.nursery + Vector2(3.0, 0.0), 1000, 4.0)
	nest.build_ways(world.movement())
	var here := Surface.nearest(nest.terrain, TOP_FLOOR + Vector2(-3.0, 0.0))
	assert_lt(nest.way_to_spoil.distance_from(here["square"], here["index"]), 4.0)


# Until v0.13 whoever had been sent home with a load by a worm, by strangers or by the rain kept it in her jaws for good. She could not eat with that, and starved.
func test_whoever_comes_home_with_her_load_goes_out_again_with_it():
	var other: Ant = nest.ants.filter(func(one: Ant) -> bool: return one != ant and one.caste == Ant.Caste.WORKER)[0]
	other.state = Ant.State.IDLE
	other.carried = Ant.Carried.SPOIL
	other.load_cells = 5
	other.roused_left = 1.0
	world.tick(TickInput.new())
	assert_eq(other.state, Ant.State.IDLE, "not while there is alarm")
	var handfuls := nest.entrances[0].heap
	for i in range(1600):
		if other.carried == Ant.Carried.NOTHING:
			break
		world.tick(TickInput.new())
	assert_eq(other.carried, Ant.Carried.NOTHING)
	assert_gt(nest.entrances[0].heap, handfuls, "it lies outside now")
	# In winter it goes into the wall.
	other.state = Ant.State.IDLE
	if other.scene_id != nest.id:
		world.come_in(other)
	other.state = Ant.State.IDLE
	other.carried = Ant.Carried.SPOIL
	nest.is_winter = true
	world.foraging().idle(other, nest, world.movement(), world.hauling(), world._digging, 0.05, world._rng)
	assert_eq(other.carried, Ant.Carried.NOTHING)
	assert_eq(other.scene_id, nest.id)


func test_the_worm_does_not_get_through_either():
	nest.put_dirt(Vector2(30.7, 11.0), 140)
	_tick(0.5)
	var send := TickInput.away()
	send.send_worm = true
	world.tick(send)
	var worm := world.raids().worm
	worm.head.position = world.surface.entrances[0].place + Vector2(2.0, 0.0)
	for i in range(20 * 60):
		world.tick(TickInput.away())
		if worm.state == Worm.State.LEAVING:
			break
		assert_true(worm.head.scene_id == SceneSim.SceneId.SURFACE or worm.mouth().y < 11.5)


# --- Wide tunnels -------------------------------------------------------------------------------

# A nest with a shaft that is 2.4 tiles wide, and the player's ant on its left wall, facing up.
func _build_wide() -> void:
	var map := {"width_tiles": 34, "height_tiles": 26, "ant_start": [20.0, 21.6], "entrance": [13.0, 0.0], "granary": [17.0, 21.6], "nursery": [21.0, 21.6],
		"queen": [24.5, 21.6], "chambers": [{"centre_x": 19.5, "floor_y": 22.0, "width": 14.0, "height": 1.6}],
		"tunnels": [{"width": 2.4, "points": [[13.0, -2.0], [13.0, 1.0], [13.0, 12.0], [13.0, 21.0]]}]}
	world = World.from_dict(map, tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)
	world._movement.place(ant, nest.terrain, Vector2(11.9, 9.0))
	ant.facing_sign = 1 if Vector2(-ant.normal.y, ant.normal.x).y < 0.0 else -1
	ant.heading = 0.0 if ant.facing_sign > 0 else PI


# How long the button has to be held until the tunnel is closed, in seconds, or -1.
func _closes_after() -> float:
	var press := TickInput.new()
	press.act = true
	for i in range(20 * 8):
		world.tick(press)
		if not nest.plugs.is_empty():
			return (i + 1) / 20.0
	return -1.0


func test_a_wide_tunnel_takes_longer_to_close():
	_build_wide()
	var plug := world.closing().plug_behind(ant, world)
	assert_not_null(plug)
	if plug == null:
		return
	assert_almost_eq(plug.width, 2.4, 0.1)
	assert_between(world.closing().time_for(plug, world), 2.0, 3.5)
	assert_between(_closes_after(), 2.0, 3.5)
	assert_eq(_way(Vector2(11.9, 5.0), nest.granary), INF, "right across")


func test_with_loose_dirt_close_by_it_does_not_and_uses_that_up():
	_build_wide()
	nest.put_dirt(Vector2(13.0, 13.0), 250)
	var dirt := nest.dirt_area()
	var plug := world.closing().plug_behind(ant, world)
	assert_almost_eq(world.closing().time_for(plug, world), 1.0, 0.01)
	world.closing().close(plug, world)
	assert_lt(nest.dirt_area(), dirt - 1.0)


func test_nobody_walls_up_a_chamber():
	world._movement.place(ant, nest.terrain, TOP_FLOOR)
	assert_null(world.closing().plug_behind(ant, world))


# --- Outside -------------------------------------------------------------------------------------

func _put_outside(place: Vector2) -> void:
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place
	ant.bearing = 0.0
	ant.wanted_bearing = 0.0


func _drop_a_load() -> void:
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = world.hauling().cells_per_load(nest.terrain, true)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


func test_there_is_a_crater_around_the_entrance_from_the_start():
	var surface := world.surface
	var entrance := surface.entrances[0]
	assert_eq(surface.height_at(entrance.place), 0.0)
	for i in range(8):
		var highest := 0.0
		for k in range(12):
			highest = maxf(highest, surface.height_at(entrance.place + Vector2.from_angle(TAU * i / 8.0) * (entrance.radius + k * 0.2)))
		assert_between(highest, 0.2, 1.0, "on every side of it")
	assert_almost_eq(surface.earth.amount(), entrance.heap * Hauling.HANDFUL * world.hauling().heap_share, 1.0, "a little falls back in")


func test_a_load_that_is_dropped_far_out_lies_there_as_a_small_hill():
	var surface := world.surface
	var place := surface.entrances[0].place + Vector2(9.0, 6.0)
	assert_null(surface.obstacle_near(place))
	_put_outside(place)
	var before := surface.earth.amount()
	world.drain_events()
	_drop_a_load()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	var there := surface.jaws_place(ant)
	assert_gt(surface.height_at(there), 0.2)
	assert_almost_eq(surface.earth.amount() - before, float(tuning["nestwork"]["player_load"]) * world.hauling().heap_share, 0.005)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.SPOIL_DROPPED and event.subject_id == ant.id))
	for i in range(9):
		_drop_a_load()
	assert_gt(surface.height_at(there), 0.6, "ten of them are a real one")


func test_it_takes_longer_to_walk_over_it():
	var surface := world.surface
	var place := surface.entrances[0].place + Vector2(9.0, 6.0)
	_put_outside(place)
	for i in range(10):
		_drop_a_load()
	var took: Array[int] = []
	for from: Vector2 in [place, place + Vector2(0.0, 6.0)]:
		ant.position = from + Vector2(-2.0, 0.0)
		ant.bearing = 0.0
		ant.wanted_bearing = 0.0
		var ticks := 0
		while ant.position.x < from.x + 3.0 and ticks < 200:
			world.tick(TickInput.new(Vector2.RIGHT))
			ticks += 1
		took.append(ticks)
	assert_gt(took[0], took[1] + 1, "over the hill, and beside it")


func test_what_is_dropped_on_a_stone_lies_beside_it():
	var surface := world.surface
	var stone: Obstacle = surface.obstacles.filter(func(obstacle: Obstacle) -> bool: return obstacle.kind == Obstacle.Kind.STONE)[0]
	var before := surface.earth.amount()
	surface.pour(stone.from, 0.2)
	assert_eq(surface.earth.height_at(stone.from), 0.0)
	assert_almost_eq(surface.earth.amount(), before + 0.2, 0.005)


func test_the_heaps_are_kept_and_an_older_colony_gets_some():
	_put_outside(world.surface.entrances[0].place + Vector2(9.0, 6.0))
	_drop_a_load()
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.earth.heights, world.surface.earth.heights)
	assert_eq(again.surface.height_at(ant.position), world.surface.height_at(ant.position))
	# One that was kept before earth had a height.
	again.surface.earth = null
	assert_true(again.retune(tuning))
	assert_gt(again.surface.earth.amount(), 3.0)
	again.tick(TickInput.away())
	assert_eq(again.surface.height_at(again.surface.entrances[0].place), 0.0)


func test_nothing_stays_in_the_air_above_the_ground():
	var entrance := nest.entrances[0]
	var lowest := nest.terrain.materials().slice(nest.terrain.width * (nest.terrain.height - 1))
	var cells := nest.put_dirt(Vector2(entrance.x, -0.06), 12)
	assert_eq(cells.size(), 12)
	assert_true(cells.all(func(cell: Vector2i) -> bool: return cell.y >= 0))
	assert_eq(nest.terrain.materials().slice(nest.terrain.width * (nest.terrain.height - 1)), lowest, "and the lowest row of the map is as it was")


func test_a_high_heap_in_a_narrow_shaft_is_two_of_them():
	# A shaft three cells wide, where the dirt stands four tiles high.
	for i in range(80):
		nest.terrain.hollow_out(Vector2(56.0, 4.0 + i * 0.1), 0.2)
	var place := Vector2(56.0, 11.8)
	var cells := nest.put_dirt(place, 110)
	assert_eq(cells.size(), 110)
	assert_gt(nest.spoil.size(), 1)
	for pile in nest.spoil:
		for cell in pile.cells:
			assert_lt(nest.terrain.cell_centre(cell).distance_to(pile.place), NestSim.PILE_REACH)


func test_a_piece_that_hangs_free_comes_down_as_loose_dirt():
	var chamber := nest.layout.chambers[0].middle()
	var middle := Vector2(chamber.x, nest.floor_below(chamber).y - 2.4)
	for i in range(24):
		nest.terrain.hollow_out(middle + Vector2.from_angle(TAU * i / 24.0) * 0.8, 0.5)
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(middle)))
	var had := nest.spoil.size()
	world.drain_events()
	world.tick(TickInput.away())
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(middle)))
	assert_eq(nest.spoil.size(), had + 1)
	assert_gt(nest.spoil.back().place.y, middle.y + 0.8, "on whatever is below")
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.TILE_DUG and event.position.distance_to(middle) < 0.7), "whoever draws it is told")


func test_whoever_dies_on_the_wall_of_a_shaft_drops_off_and_so_does_a_crumb():
	var entrance := nest.entrances[0]
	var one_there: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.id != world.possessed_id)[0]
	var high := 1.0
	while high < 8.0:
		# Half a tile to the right of the shaft, so that it gets hold of that wall.
		world.movement().place(one_there, nest.terrain, Vector2(entrance.x + 0.5, high))
		if absf(one_there.normal.y) < 0.4 and nest.rests_at(one_there.position + one_there.normal * 0.2).y > one_there.position.y + 1.5:
			break
		high += 0.25
	assert_lt(absf(one_there.normal.y), 0.4, "it hangs on the wall")
	var from := one_there.position
	world._die(one_there)
	for i in range(50):
		world.tick(TickInput.away())
	var place: Vector2 = nest.waste[-1].place if not nest.waste.is_empty() else nest.remains[-1].position
	assert_gt(place.y, from.y + 1.0)
	assert_gt(nest.floor_beside(place), 0.2, "it lies on a floor")
	nest.drop_crumb(from + one_there.normal * 0.3)
	assert_gt(nest.loose_crumbs[-1].y, from.y + 1.0)
	assert_gt(nest.floor_beside(nest.loose_crumbs[-1]), 0.2)


func test_when_the_floor_is_dug_away_what_lay_there_comes_down_too():
	var chamber := nest.layout.chambers[0]
	var place := nest.floor_below(chamber.middle() + Vector2(1.5 * chamber.side, 0.0))
	nest.drop_crumb(place - Vector2(0.0, 0.2))
	nest.drop_meat(place - Vector2(0.0, 0.2))
	nest.terrain.hollow_out(place + Vector2(0.0, 0.9), 1.0)
	for i in range(3):
		world.tick(TickInput.away())
	assert_gt(nest.loose_crumbs[-1].y, place.y + 1.0)
	assert_gt(nest.loose_meat[-1].y, place.y + 1.0)
