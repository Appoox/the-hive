extends GutTest
# The trees at the edge of the surface (sim/trunk.gd, DESIGN.md §10.9): roots that ants climb over, bark that nobody gets up, and what falls
# from them.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
const TREES := {"sticks_out": 6.5, "crown": 26.0, "falls_near": 0.8, "shade": 0.4, "leaves_far": 0.6}

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var oak: Trunk
var pine: Trunk


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["trees"] = TREES.duplicate()
	tuning["worm"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	_build(1)


func _build(seed_number: int) -> void:
	tuning["sim"]["default_seed"] = seed_number
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	oak = surface.trunks[0] if not surface.trunks.is_empty() else null
	pine = surface.trunks[1] if surface.trunks.size() > 1 else null


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


# The highest place on a root of this tree, some way out from its bark.
func _on_a_root(trunk: Trunk) -> Vector2:
	var point := trunk.roots[0][trunk.roots[0].size() >> 1]
	return Vector2(point.x, point.y)


# --- Where they stand -------------------------------------------------------------------------------------

func test_an_oak_and_a_pine_stand_at_opposite_edges():
	var sides := {}
	for seed_number in range(1, 9):
		_build(seed_number)
		assert_eq([oak.kind, pine.kind], [Trunk.Kind.OAK, Trunk.Kind.PINE])
		assert_eq(oak.inward, -pine.inward)
		sides[oak.inward] = true
		for trunk: Trunk in [oak, pine]:
			assert_almost_eq(absf((trunk.middle + trunk.inward * trunk.radius).y - trunk.edge), 6.5, 1e-3, "so far its bark comes onto the map")
			assert_gt(trunk.roots.size(), 4)
	assert_eq(sides.size(), 2, "the oak is not always on the same side")


func test_the_same_ground_has_the_same_trees():
	var before := [oak.middle, oak.roots.duplicate(true), pine.middle, pine.roots.duplicate(true)]
	_build(1)
	assert_eq([oak.middle, oak.roots, pine.middle, pine.roots], before)


func test_no_root_reaches_the_line_on_which_entrances_open():
	for seed_number in range(1, 9):
		_build(seed_number)
		for trunk in surface.trunks:
			for root in trunk.roots:
				for point in root:
					assert_gt(absf(point.y - surface.size.y / 2.0), Trunk.FROM_OPENINGS - 1.01)


func test_whatever_lay_there_makes_room():
	for seed_number in range(1, 7):
		_build(seed_number)
		for obstacle in surface.obstacles:
			for place: Vector2 in [obstacle.from, obstacle.to, (obstacle.from + obstacle.to) / 2.0]:
				assert_false(surface.has_root_at(place))
		for source: SurfaceSim.FoodSource in surface.sources + surface.drops:
			assert_true(surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(source.position, 0.5)))
		for insect in surface.insects:
			assert_true(surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(insect.position, 0.5)))
		for plant in surface.plants.all:
			assert_false(surface.has_root_at(plant.place))


# --- Ants and roots -----------------------------------------------------------------------------------------

func test_a_root_is_highest_along_its_middle():
	var root := oak.roots[0]
	for i in range(3, root.size() - 1):
		var here := Vector2(root[i].x, root[i].y)
		var along := (Vector2(root[i + 1].x, root[i + 1].y) - here).normalized()
		if absf(oak.distance_to(here)) < Trunk.SKIRT + 1.0:
			continue
		assert_gt(oak.height_at(here), Trunk.HIGH[Trunk.Kind.OAK] * root[i].z * 0.35, "at step %d" % i)
		assert_gte(oak.height_at(here) + 0.06, oak.height_at(here + along.orthogonal() * root[i].z * 0.8))


func test_the_ground_is_level_away_from_them():
	assert_eq(surface.height_at(surface.entrances[0].place + Vector2(9.0, 0.0)), surface.earth.height_at(surface.entrances[0].place + Vector2(9.0, 0.0)))
	assert_eq(oak.height_at(pine.middle + pine.inward * pine.radius), 0.0)


func test_an_ant_climbs_over_a_root_and_is_slower_on_the_way_up():
	var place := _on_a_root(oak)
	var ant := world.nest.ants[2]
	var way := Vector2.RIGHT
	var before := place - way * 4.0
	assert_gt(surface.height_at(place), 0.3)
	var up := false
	var down := false
	for i in range(80):
		var here := before + way * i * 0.1
		up = up or surface.rise(here, way) > 0.1
		down = down or surface.rise(here, way) < -0.1
	assert_true(up and down)
	assert_false(surface.is_level_near(place))
	assert_lt(world.movement().climbing_speed(0.5), 1.0)
	assert_not_null(ant)


func test_nobody_gets_up_the_bark():
	for trunk: Trunk in [oak, pine]:
		var place := trunk.middle + trunk.inward * (trunk.radius + 1.0)
		var bearing := (-trunk.inward).angle() + 0.2
		var from := place
		for i in range(200):
			place = surface.beside_trunks(place + Vector2.from_angle(bearing) * 0.12, bearing)
			assert_gte(trunk.distance_to(place), Trunk.HALF_ANT - 0.02)
		assert_gt(place.distance_to(from), 3.0, "it goes along the bark instead")


func test_the_players_ant_is_stopped_by_it():
	var ant := world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = oak.middle + oak.inward * (oak.radius + 1.0)
	var input := TickInput.new()
	input.move = -oak.inward
	for i in range(100):
		world.tick(input)
	assert_gte(oak.distance_to(ant.position), Trunk.HALF_ANT - 0.02)


# --- What falls ---------------------------------------------------------------------------------------------

func test_nuts_from_nowhere_are_acorns_under_the_oak():
	var acorns := 0
	var others := 0
	for i in range(200):
		var source := SurfaceSim.FoodSource.new()
		surface.pulls = PackedFloat32Array([1.0, 1.0, 4.0, 1.0, 4.0, 1.0])
		surface._grow(source, world._rng)
		assert_ne(source.kind, Crumb.Kind.NUT)
		if source.kind == Crumb.Kind.ACORN:
			acorns += 1
			assert_lte(oak.distance_to(source.position), surface.crown + 0.01)
			assert_gt(source.crumbs, 0)
		elif source.kind == Crumb.Kind.MUSHROOM and minf(oak.distance_to(source.position), pine.distance_to(source.position)) > surface.crown:
			others += 1
	assert_gt(acorns, 20)
	assert_lt(others, 25, "mushrooms mostly stand under a tree")


func test_an_acorn_leaves_no_husk_and_does_not_sprout():
	assert_eq(Crumb.WHOLE.size(), Crumb.Kind.size())
	assert_eq(Crumb.FRESH.size(), Crumb.Kind.size())
	var ant := world.nest.ants[2]
	world._movement.place(ant, world.nest.terrain, world.nest.floor_below(world.nest.granary))
	world.eating()._begin_meal(ant, world.colony, Crumb.Kind.ACORN)
	_tick(world.eating().meal_time + 0.2)
	assert_eq(world.nest.waste.size(), 0)
	assert_eq(Plant.from_crumb(Crumb.Kind.ACORN), -1)


func test_new_twigs_mostly_lie_under_a_tree():
	var near := 0
	var all := 0
	for i in range(40):
		surface.obstacles = surface.obstacles.filter(func(obstacle: Obstacle) -> bool: return obstacle.kind == Obstacle.Kind.STONE)
		surface._note_all_tiles()
		surface.let_twig_fall(world._rng)
		for obstacle in surface.obstacles:
			if obstacle.kind == Obstacle.Kind.TWIG:
				all += 1
				var middle := (obstacle.from + obstacle.to) / 2.0
				near += 1 if minf(oak.distance_to(middle), pine.distance_to(middle)) <= surface.crown else 0
	assert_gt(all, 30)
	assert_gt(near * 2, all)


func test_leaves_lie_thickest_under_the_oak():
	surface.litter._look_at_trees(surface)
	var width := int(surface.size.x)
	var thick := func(place: Vector2) -> float: return surface.litter._thickness[floori(place.y) * width + floori(place.x)]
	var under_oak: float = thick.call(oak.middle + oak.inward * (oak.radius + 4.0))
	var under_pine: float = thick.call(pine.middle + pine.inward * (pine.radius + 4.0))
	var at_home: float = thick.call(surface.entrances[0].place)
	assert_gt(under_oak, at_home)
	assert_gt(at_home, under_pine)
	assert_eq(thick.call(oak.middle + oak.inward * (oak.radius - 2.0)), 0.0, "none on the bark")


func test_it_is_darker_under_them():
	assert_eq(surface.light_at(surface.entrances[0].place), 1.0)
	assert_almost_eq(surface.light_at(oak.middle + oak.inward * (oak.radius + 1.0)), 0.6, 0.01)


func test_nothing_takes_root_on_a_root():
	assert_false(surface.plants.is_ground(_on_a_root(oak), surface))


# --- Worms --------------------------------------------------------------------------------------------------

func test_a_worm_neither_begins_inside_a_tree_nor_gets_stuck_at_one():
	for i in range(60):
		world.raids().send(world, world._rng)
		var head := world.raids().worm.head
		assert_gte(minf(oak.distance_to(head.position), pine.distance_to(head.position)), Trunk.HALF_ANT - 0.02)
		world.raids().worm = null
	var beside := oak.middle + oak.inward * (oak.radius + 2.0)
	var edge := Raids._nearest_edge(beside, surface)
	assert_true(oak.distance_to(edge) > 0.0 and pine.distance_to(edge) > 0.0, "it does not leave through the bark")


# --- Older colonies ----------------------------------------------------------------------------------------

func test_a_colony_from_before_gets_them():
	tuning.erase("trees")
	_build(3)
	assert_eq(surface.trunks.size(), 0)
	_tick(2.0)
	tuning["trees"] = TREES.duplicate()
	assert_true(world.retune(tuning))
	assert_eq(surface.trunks.size(), 2)
	_tick(60.0)
	for plant in surface.plants.all:
		assert_true(plant.is_dying or not surface.has_root_at(plant.place))


func test_they_are_kept():
	_tick(1.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.surface.trunks.size(), 2)
	assert_eq(again.surface.trunks[0].roots, oak.roots)
	assert_eq(again.surface.trunks[0].height_at(_on_a_root(oak)), oak.height_at(_on_a_root(oak)))
	for i in range(100):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.surface.ants.map(func(ant: Ant) -> Vector2: return ant.position), surface.ants.map(func(ant: Ant) -> Vector2: return ant.position))


func test_it_refuses_bad_numbers():
	tuning["trees"]["crown"] = 0.0
	assert_false(world.retune(tuning))
	assert_push_error("crown")
