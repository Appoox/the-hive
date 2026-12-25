extends GutTest
# Tests of the nests that new colonies get (DESIGN.md §4.7, §15.5), and of the air pockets around
# them.

const TUNING_PATH := "res://data/tuning.json"
# So many different ones are looked at.
const SEEDS := 24

var tuning: Dictionary


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9


func _draw_up(world_seed: int, is_small := false) -> Dictionary:
	return NestPlan.draw_up(world_seed, is_small, tuning["nest_plan"])


func _world(world_seed: int, is_small := false) -> World:
	tuning["sim"]["default_seed"] = world_seed
	return World.from_dict(_draw_up(world_seed, is_small), tuning)


# How far it is from here to an entrance, along the ground.
func _way_out(nest: NestSim, from: Vector2, entrance: Entrance) -> float:
	var there := Surface.nearest(nest.terrain, from)
	return entrance.way.distance_from(there["square"], there["index"])


# What is wrong with a nest, or nothing.
func _faults(world: World, map: Dictionary) -> Array[String]:
	var faults: Array[String] = []
	var nest := world.nest
	var brood_floor := float(map["chambers"][-1]["floor_y"])
	var places := [nest.granary, nest.nursery, nest.queen.place, Vector2(map["ant_start"][0], map["ant_start"][1])]
	for chamber in map["chambers"]:
		places.append(Vector2(chamber["centre_x"], chamber["floor_y"] - 0.3))
	for entrance in nest.entrances:
		for place: Vector2 in places:
			if _way_out(nest, nest.floor_below(place), entrance) == INF:
				faults.append("no way out from %s" % place)
	if absf(nest.floor_below(nest.queen.place).y - brood_floor) > 0.1 or nest.queen.right - nest.queen.left < 3.0:
		faults.append("no room for the queen")
	for bed in range(8):
		if absf(Brood.bed_place(nest, bed).y - brood_floor) > 0.8:
			faults.append("bed %d is not in the brood chamber" % bed)
	if nest.layout.chambers.size() != map["chambers"].size():
		faults.append("its plan lacks a chamber")
	for pocket in nest.pockets:
		if _way_out(nest, Vector2(pocket.x, pocket.y), nest.entrances[0]) != INF or pocket.z <= 0.0:
			faults.append("the pocket at %s is not closed" % pocket)
	return faults


func test_a_colony_can_live_in_every_large_one():
	for world_seed in range(1, SEEDS + 1):
		var world := _world(world_seed)
		assert_eq(_faults(world, _draw_up(world_seed)), [] as Array[String], "seed %d" % world_seed)


func test_and_in_every_small_one():
	for world_seed in range(1, SEEDS + 1):
		var world := _world(world_seed, true)
		assert_eq(_faults(world, _draw_up(world_seed, true)), [] as Array[String], "seed %d" % world_seed)
		assert_eq(world.nest.layout.chambers.size(), 1)


func test_the_same_seed_gives_the_same_nest_and_another_one_another():
	assert_eq(JSON.stringify(_draw_up(5)), JSON.stringify(_draw_up(5)))
	var seen := {}
	for world_seed in range(SEEDS):
		seen[JSON.stringify(_draw_up(world_seed)["chambers"])] = true
	assert_eq(seen.size(), SEEDS)


func test_the_chances_decide_which_plans_there_are():
	var plan: Dictionary = tuning["nest_plan"]
	plan.merge({"second_shaft_chance": 0.0, "fork_chance": 0.0, "loop_chance": 0.0, "pockets_most": 0}, true)
	for world_seed in range(1, 6):
		assert_eq(_draw_up(world_seed)["tunnels"].size(), 3)
		assert_eq(_draw_up(world_seed)["pockets"].size(), 0)
		assert_eq(_world(world_seed).nest.entrances.size(), 1)
	plan.merge({"second_shaft_chance": 1.0, "fork_chance": 1.0, "loop_chance": 1.0}, true)
	for world_seed in range(1, 6):
		var aside: Array = _draw_up(world_seed)["tunnels"].filter(func(tunnel: Dictionary) -> bool: return tunnel.get("is_aside", false))
		assert_eq(aside.size(), 3)
		var world := _world(world_seed)
		assert_eq(world.nest.entrances.size(), 2)
		assert_eq(_faults(world, _draw_up(world_seed)), [] as Array[String], "seed %d with everything" % world_seed)


func test_a_tuning_that_lacks_something_is_refused():
	tuning["nest_plan"].erase("loop_chance")
	assert_eq(_draw_up(1), {})
	assert_push_error("loop_chance")


func test_workers_dig_on_by_the_plan():
	tuning["nestwork"]["room_per_ant"] = 12.0
	tuning["nestwork"]["worker_dig_speed"] = 4.0
	tuning["colony"]["starting_food"] = 1000.0
	for world_seed: int in [1, 5, 11]:
		var world := _world(world_seed)
		var open_before := world.nest.open_area()
		for i in range(20 * 90):
			world.tick(TickInput.away())
		assert_gt(world.nest.open_area(), open_before + 2.0, "seed %d" % world_seed)


# --- Air pockets --------------------------------------------------------------------------------

# A nest with a pocket not far below its first chamber.
func _with_pocket() -> World:
	var map := _draw_up(2)
	var chamber: Dictionary = map["chambers"][0]
	map["rocks"] = []
	map["pockets"] = [{"width": 1.0, "points": [[chamber["centre_x"] - 0.8, chamber["floor_y"] + 1.6], [chamber["centre_x"], chamber["floor_y"] + 1.6],
		[chamber["centre_x"] + 0.8, chamber["floor_y"] + 1.6]]}]
	return World.from_dict(map, tuning)


func test_a_pocket_is_no_room_until_somebody_has_dug_into_it():
	var world := _with_pocket()
	var nest := world.nest
	assert_eq(nest.pockets.size(), 1)
	assert_almost_eq(nest.pockets[0].z, 1.0 * 1.6 + PI * 0.25, 0.4)
	assert_almost_eq(nest.open_area(), nest.terrain.open_area() - nest.pockets[0].z, 0.001)
	var room := nest.open_area()
	var pocket := nest.pockets[0]
	# A shaft down to it.
	for i in range(8):
		nest.terrain.hollow_out(Vector2(pocket.x, pocket.y - 1.6 + i * 0.2), 0.5)
	for i in range(40):
		world.tick(TickInput.away())
	assert_eq(nest.pockets.size(), 0)
	assert_gt(nest.open_area(), room + pocket.z)
	assert_lt(_way_out(nest, Vector2(pocket.x, pocket.y), nest.entrances[0]), INF)


func test_a_pocket_is_kept_with_the_colony():
	var world := _with_pocket()
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.pockets, world.nest.pockets)
	assert_eq(again.room(), world.room())
