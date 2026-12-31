extends GutTest
# Leaves and sticks that lie about outside, the paths that ants clear through them, and twigs that rot
# (sim/litter.gd, DESIGN.md §10.7).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var litter: Litter


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning.erase("trees")  # Leaves come from nowhere then, as many here as there (test_trees).
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 1, "starting_food": 600}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["litter"].merge({"leaves_fall_in": 60.0, "leaves_rot_in": 60.0, "leaves_pace": 0.6, "sticks": 0, "sticks_pace": 0.5, "busy": 2.0, "traffic_lasts": 100.0,
		"tidies": 1.0, "twigs_last": 100.0}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	litter = surface.litter


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


func _in(season: int, hour := 0.3) -> void:
	world.daytime.days = season
	world.daytime.hour = hour


func _mean() -> float:
	var sum := 0.0
	for much in litter.leaves:
		sum += much
	return sum / litter.leaves.size()


# The button is held for one tick.
func _press() -> TickInput:
	var input := TickInput.new()
	input.act = true
	return input


# A worker outside, on its way home to the entrance from here.
func _walker(from: Vector2) -> Ant:
	var ant := world.nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and one.id != world.possessed_id and one.carried == Ant.Carried.NOTHING)[0] as Ant
	ant.entrance_id = 0
	world.go_out(ant)
	ant.state = Ant.State.RETURNING
	ant.position = from
	ant.bearing = (surface.entrances[0].place - from).angle()
	return ant


func test_leaves_fall_in_autumn_and_have_rotted_by_summer():
	_in(0)
	_tick(5.0)
	assert_eq(_mean(), 0.0, "in the first spring there are none")
	_in(2)
	_tick(30.0)
	assert_between(_mean(), 0.2, 0.6)
	_tick(50.0)
	assert_gt(_mean(), 0.7)
	_in(4)
	_tick(70.0)
	assert_eq(_mean(), 0.0)


func test_everybody_is_slower_in_them():
	var place := surface.entrances[0].place + Vector2(8.0, 8.0)
	assert_eq(surface.pace_at(place), 1.0)
	_in(2)
	_tick(90.0)
	assert_almost_eq(surface.pace_at(place), 0.6, 0.01)


func test_a_stick_slows_whoever_walks_over_it():
	litter.lying.append(Litter.Stick.new(Vector2(70.0, 50.0), 0.0, 1.2))
	assert_eq(surface.pace_at(Vector2(70.4, 50.1)), 0.5)
	assert_eq(surface.pace_at(Vector2(70.4, 50.5)), 1.0)
	assert_eq(surface.pace_at(Vector2(71.0, 50.0)), 1.0)


func test_workers_clear_the_paths_that_they_use():
	_in(2)
	_tick(90.0)
	litter.leaves.fill(1.0)
	litter.leaves_fall_in = 1e9
	var home := surface.entrances[0].place
	var from := home + Vector2(14.0, 0.5)
	var beside := home + Vector2(7.0, 9.0)
	var ant := _walker(from)
	for trip in range(40):
		_in(2)
		for i in range(400):
			world.tick(TickInput.away())
			ant.state = Ant.State.RETURNING if ant.state == Ant.State.FORAGING else ant.state
			if ant.scene_id == SceneSim.SceneId.NEST:
				world.nest.ants.erase(ant)
				surface.add_ant(ant)
				ant.state = Ant.State.RETURNING
				ant.position = from
				break
	var on_path := 0.0
	var pace := 0.0
	for x in range(3, 12):
		on_path += litter.leaves[litter._tile(home + Vector2(x, 0.3))] / 9.0
		pace += surface.pace_at(home + Vector2(x, 0.3)) / 9.0
	# By chance it is between 0.07 and 0.5, depending on which way it goes round what (six games in 0.13.1).
	assert_lt(on_path, 0.6, "there are hardly any on it")
	assert_gt(litter.leaves[litter._tile(beside)], 0.8, "and beside it as many as before")
	assert_gt(pace, surface.pace_at(beside) + 0.05, "so one gets on faster there")


func test_a_stick_is_dragged_off_a_path():
	var home := surface.entrances[0].place
	var stick := Litter.Stick.new(home + Vector2(5.0, 0.0), PI / 2.0, 1.0)
	litter.lying.append(stick)
	litter.traffic.fill(50.0)
	var ant := _walker(home + Vector2(8.0, 0.0))
	var had_it := false
	for i in range(400):
		world.tick(TickInput.away())
		had_it = had_it or ant.carried == Ant.Carried.STICK
		if had_it and ant.carried != Ant.Carried.STICK:
			break
	assert_true(had_it)
	assert_eq(litter.lying.size(), 1)
	assert_gt(absf(litter.lying[0].place.y - home.y), 1.2, "it lies beside the path now")
	assert_eq(ant.state, Ant.State.RETURNING, "and the ant goes on home")


func test_the_player_takes_leaves_and_sticks_with_the_button():
	var yours := world.find_ant(world.possessed_id)
	yours.entrance_id = 0
	world.go_out(yours)
	yours.position = surface.entrances[0].place + Vector2(8.0, 8.0)
	assert_eq(world.deed(), Handling.Deed.NONE)
	litter.leaves.fill(1.0)
	assert_eq(world.deed(), Handling.Deed.TAKE_LITTER)
	var tile := litter._tile(yours.position)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(yours.carried, Ant.Carried.LEAF)
	assert_lt(litter.leaves[tile], 0.6)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_LITTER)
	# It keeps the leaf while it walks, and drops it when the player says so.
	for i in range(40):
		world.tick(TickInput.new(Vector2.RIGHT))
	assert_eq(yours.carried, Ant.Carried.LEAF)
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(yours.carried, Ant.Carried.NOTHING)
	# A stick comes first.
	litter.lying.append(Litter.Stick.new(yours.position, 0.0, 1.1))
	world.tick(_press())
	world.tick(TickInput.new())
	assert_eq(yours.carried, Ant.Carried.STICK)
	assert_eq(litter.lying.size(), 0)
	# Whoever the player leaves behind with one lets go of it.
	world.foraging().take_over(yours)
	world.possessed_id = -1
	for i in range(3):
		world.tick(TickInput.away())
	assert_eq(yours.carried, Ant.Carried.NOTHING)
	assert_eq(litter.lying.size(), 1)


func test_nobody_takes_one_into_the_nest():
	var ant := _walker(surface.entrances[0].place + Vector2(4.0, 0.0))
	ant.carried = Ant.Carried.STICK
	ant.stick_length = 1.0
	ant.drags_to = surface.entrances[0].place
	ant.drags_for = 5.0
	world.come_in(ant)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(litter.lying.size(), 1)


func test_twigs_rot_and_new_ones_fall_in_autumn():
	tuning["litter"]["twigs_last"] = 0.4
	_build()
	var twigs := func() -> int: return surface.obstacles.filter(func(obstacle: Obstacle) -> bool: return obstacle.kind == Obstacle.Kind.TWIG).size()
	var stones := surface.obstacles.size() - int(twigs.call())
	var had: int = twigs.call()
	assert_gt(had, 2)
	_tick(200.0)
	assert_lt(twigs.call(), had)
	assert_gt(surface.obstacle_changes, 0)
	assert_eq(surface.obstacles.size() - int(twigs.call()), stones, "stones do not")
	# What is noted for every tile fits what lies there.
	for obstacle in surface.obstacles:
		assert_true(surface.obstacle_near((obstacle.from + obstacle.to) / 2.0) != null)
	tuning["litter"]["twigs_last"] = 100.0
	assert_true(world.retune(tuning))
	var left: int = twigs.call()
	for obstacle in surface.obstacles:
		obstacle.left = 1e6
	_in(2)
	_tick(200.0)
	assert_gt(twigs.call(), left)


func test_it_is_kept_and_older_colonies_get_some():
	tuning["litter"]["sticks"] = 10
	_build()
	assert_gt(litter.lying.size(), 5)
	_in(2)
	_tick(20.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.litter.leaves, litter.leaves)
	assert_eq(again.surface.litter.lying.size(), litter.lying.size())
	again.surface.litter = null
	assert_true(again.retune(tuning))
	assert_gt(again.surface.litter.lying.size(), 5)


func test_without_the_section_there_is_none():
	tuning.erase("litter")
	_build()
	assert_null(litter)
	_in(2)
	_tick(2.0)
	assert_eq(surface.pace_at(Vector2(70.0, 50.0)), 1.0)
