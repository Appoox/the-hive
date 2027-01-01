extends GutTest
# Tests of the chronicle and of how a colony ends (DESIGN.md §8.5, §15.5).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["colony"]["starting_food"] = 1000.0
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.away())


func test_it_counts_the_ants_once_in_ten_seconds():
	_tick(35.0)
	assert_eq(world.chronicle.ants, PackedInt32Array([8, 8, 8, 8]))
	assert_almost_eq(world.chronicle.seconds, 35.0, 0.01)
	assert_eq(world.chronicle.most_ants, 8)


func test_it_hears_of_larvae_crumbs_and_worms():
	world.report(SimEvent.Type.FOOD_DEPOSITED, SceneSim.SceneId.NEST, Vector2.ZERO)
	_tick(0.05)
	assert_eq(world.chronicle.crumbs_brought, 1, "also what happens between two ticks, as with another colony on the same land")
	_tick(0.05)
	assert_eq(world.chronicle.crumbs_brought, 1, "but only once")
	world.report(SimEvent.Type.LARVA_MATURED, SceneSim.SceneId.NEST, Vector2.ZERO)
	world.drain_events()
	assert_eq(world.chronicle.larvae_raised, 1, "even if somebody has taken note of it already")
	world.chronicle.crumbs_brought = 0
	world.chronicle.larvae_raised = 0
	world.store_crumb(world.nest.ants[0])
	var chronicle := world.chronicle
	for type: SimEvent.Type in [SimEvent.Type.FOOD_DEPOSITED, SimEvent.Type.LARVA_MATURED, SimEvent.Type.WORM_SPAWNED, SimEvent.Type.WORM_LEFT,
			SimEvent.Type.WORM_SPAWNED, SimEvent.Type.WORM_DIED]:
		chronicle.hear(SimEvent.new(type, SceneSim.SceneId.NEST, Vector2.ZERO))
	assert_eq(chronicle.crumbs_brought, 1)
	assert_eq(chronicle.larvae_raised, 1)
	assert_eq(chronicle.worms_ended, PackedInt32Array([Chronicle.Visit.LEFT, Chronicle.Visit.KILLED]))
	assert_eq(chronicle.worms_killed(), 1)


func test_the_end_of_a_visit_that_began_before_it_listened_counts_as_well():
	var chronicle := Chronicle.new()
	chronicle.seconds = 50.0
	chronicle.hear(SimEvent.new(SimEvent.Type.WORM_DIED, SceneSim.SceneId.NEST, Vector2.ZERO, 1))
	assert_eq(chronicle.worms_killed(), 1)
	assert_eq(chronicle.worms_at.size(), chronicle.worms_ended.size())
	chronicle.hear(SimEvent.new(SimEvent.Type.WORM_SPAWNED, SceneSim.SceneId.SURFACE, Vector2.ZERO, 2))
	chronicle.hear(SimEvent.new(SimEvent.Type.WORM_LEFT, SceneSim.SceneId.SURFACE, Vector2.ZERO, 2))
	assert_eq(chronicle.worms_ended, PackedInt32Array([Chronicle.Visit.KILLED, Chronicle.Visit.LEFT]))


func test_the_nest_can_be_shown_as_it_was_and_grown_again():
	var terrain := world.nest.terrain
	var ant := world.find_ant(world.possessed_id)
	world._movement.place(ant, terrain, Vector2(35.0, 5.3))
	for i in range(20 * 12):
		world.tick(TickInput.new(Vector2.ZERO, true))
	var chronicle := world.chronicle
	assert_gt(chronicle.bites_at.size(), 1)
	assert_eq(chronicle.bites_until[-1], chronicle.cells.size())
	assert_eq(chronicle.bites_by(0.0), 0)
	assert_eq(chronicle.bites_by(1e6), chronicle.bites_at.size())
	var past := terrain.as_it_was(chronicle.first_ground)
	assert_ne(past.materials_snapshot(), terrain.materials_snapshot())
	past.show_open(chronicle.cells)
	for y in range(terrain.height):
		for x in range(terrain.width):
			if past.is_solid(Vector2i(x, y)) != terrain.is_solid(Vector2i(x, y)):
				fail_test("cell %d, %d differs" % [x, y])
				return
	pass_test("the same ground is open")


func test_without_its_queen_a_colony_lives_on_but_nobody_lays():
	world.colony.lose_queen()
	world.colony.intake = 100.0
	var larvae := world.colony.larvae.size()
	_tick(60.0)
	assert_false(world.colony.is_dead)
	assert_lte(world.colony.larvae.size(), larvae)
	assert_eq(world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_LAID).size(), 0)
	assert_gt(world.living_ants().size(), 0)


func test_the_larvae_that_are_there_still_grow_up():
	tuning["colony"]["larva_maturation_time"] = 20.0
	_build()
	world.colony.lose_queen()
	_tick(30.0)
	assert_eq(world.living_ants().size(), 11)


func test_it_is_over_when_the_last_ant_is_gone():
	world.colony.lose_queen()
	_tick(1.0)
	for ant in world.living_ants():
		world._die(ant)
	world.tick(TickInput.new())
	assert_true(world.colony.is_dead)
	assert_eq(world.chronicle.ants[-1], 0)
	var seconds := world.chronicle.seconds
	_tick(5.0)
	assert_eq(world.chronicle.seconds, seconds, "after that there is nothing to tell")
