extends GutTest
# Clay from deep ground, and walls that ants coat with it (sim/clay.gd, DESIGN.md §4.9).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# In plain soil far from everything, and in the clay.
const HIGH := Vector2(50.0, 9.0)
const DEEP := Vector2(12.0, 28.0)

var tuning: Dictionary
var world: World
var nest: NestSim
var clay: Clay


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("walling")  # Building walls has tests of its own (test_walling.gd).
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning.erase("paving")
	tuning["clay"].merge({"share_of_ground": 0.34, "pressed": 0.5, "covers": 2.0, "press_speed": 6.0, "holds_water": 0.7, "worm_takes": 15.0, "next_takes": 0.5}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	clay = world.clay()


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.away())


# Digs here and leaves the dirt there.
func _dig(place: Vector2, radius := 0.9) -> Array[Vector2i]:
	var cells := nest.terrain.apply_bite(place, radius, 1e9)
	nest.spoil.append(Hauling.Pile.new(place, cells))
	return cells


func _mine() -> Ant:
	return world.find_ant(world.possessed_id)


# --- Where it lies -----------------------------------------------------------------------------------------

func test_it_lies_in_the_lowest_third_and_goes_up_and_down():
	var ground := nest.terrain.height_tiles()
	var from: Array[float] = []
	for x in range(nest.terrain.width):
		from.append(nest.terrain.clay_from[x] / float(nest.terrain.cells_per_tile))
	assert_almost_eq(from.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / from.size(), ground * 0.66, 0.6)
	assert_gt(from.max() - from.min(), 1.0)
	assert_lt(from.max() - from.min(), 3.0)


func test_whoever_digs_there_gets_clay():
	assert_eq(nest.terrain.count_clay(_dig(HIGH)), 0)
	var deep := _dig(DEEP)
	assert_eq(nest.terrain.count_clay(deep), deep.size())
	assert_true(nest.is_clay_near(DEEP, 1.0))
	assert_false(nest.is_clay_near(HIGH, 1.0))
	var taken := nest.take_dirt(DEEP, 10, 3.0)
	assert_eq(taken.size(), 10)
	assert_eq(nest.clay_taken, 10)
	assert_eq(nest.terrain.count_clay(taken), 0, "it is gone from there")


func test_clay_stays_clay_wherever_it_is_put_down():
	_dig(HIGH)
	nest.take_dirt(HIGH, 1000, 3.0)
	nest.put_dirt(HIGH, 20, 12)
	nest.take_dirt(HIGH, 1000, 3.0)
	assert_eq(nest.clay_taken, 12)


# --- Workers -------------------------------------------------------------------------------------------------

func test_a_worker_presses_some_of_it_into_walls_on_its_way_out():
	var ant: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered)[0]
	ant.state = Ant.State.HAULING_SPOIL
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 32
	ant.load_clay = 32
	ant.clay_to_press = Clay.NOT_DECIDED
	ant.entrance_id = 0
	world.movement().place(ant, nest.terrain, nest.nursery)
	var most := 0
	for i in range(60 * 20):
		world.tick(TickInput.away())
		most = maxi(most, _coated())
		if ant.scene_id == SceneSim.SceneId.SURFACE:
			break
	assert_eq(ant.scene_id, SceneSim.SceneId.SURFACE)
	assert_between(most, 24, 32, "half of it, and each bit covers two")
	assert_eq(ant.load_cells, 16)
	assert_eq(ant.load_clay, 16)
	_tick(20.0)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_gt(Array(world.surface.earth.clay).max(), 0.4, "the rest lies on the hill, and one sees that it is clay")


func test_nobody_presses_plain_dirt():
	var ant: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered)[0]
	ant.state = Ant.State.HAULING_SPOIL
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 32
	ant.load_clay = 0
	ant.clay_to_press = Clay.NOT_DECIDED
	_tick(10.0)
	assert_eq(_coated(), 0)


# --- Yours ----------------------------------------------------------------------------------------------------

func test_yours_presses_it_for_as_long_as_the_button_is_held():
	var ant := _mine()
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 100
	ant.load_clay = 100
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.PRESS_CLAY)
	var held := TickInput.new()
	held.act = true
	_tick(0.2, held)
	var after := _coated()
	assert_between(after, 4, 12, "a tap does a little")
	_tick(1.0, TickInput.new())
	assert_eq(_coated(), after, "and no more when the finger has lifted")
	held.move = Vector2.RIGHT
	_tick(2.0, held)
	assert_gt(_coated(), after + 25, "and along the way while it runs")
	assert_almost_eq(float(100 - ant.load_cells), _coated() / 2.0, 1.5)


func test_where_all_is_coated_the_button_puts_it_down():
	var ant := _mine()
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 40
	ant.load_clay = 40
	nest.terrain.coat(nest.terrain.bare_wall_near(NestSim.nose_of(ant), 2.0, 1000))
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.PUT_DOWN_DIRT)
	ant.load_clay = 0
	nest.terrain.uncoat(Rect2(Vector2.ZERO, nest.terrain.size_in_tiles()))
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.PUT_DOWN_DIRT, "nor plain dirt")


func test_the_last_of_it_is_used_up():
	var ant := _mine()
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = 3
	ant.load_clay = 3
	var held := TickInput.new()
	held.act = true
	held.move = Vector2.RIGHT
	_tick(1.5, held)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_almost_eq(_coated(), 6, 2)


# --- What it is good for ---------------------------------------------------------------------------------------

func test_digging_through_a_coated_wall_takes_the_clay_away():
	var ant := _mine()
	var walls := nest.terrain.bare_wall_near(ant.position, 0.6, 1000)
	nest.terrain.coat(walls)
	assert_gt(_coated(), 3)
	var dug := nest.terrain.apply_bite(ant.position, 1.0, 1e9)
	assert_eq(nest.terrain.count_clay(dug), 0)
	assert_eq(_coated(), 0)


func test_water_stays_outside_where_the_top_of_the_shaft_is_coated():
	var entrance := nest.entrances[0]
	assert_eq(clay.keeps_out(nest, entrance), 0.0)
	nest.terrain.coat(nest.terrain._walls_in(Rect2(entrance.x - 4.0, 0.0, 8.0, 4.0)))
	assert_almost_eq(clay.keeps_out(nest, entrance), 0.7, 0.01)
	nest.terrain.uncoat(Rect2(entrance.x - 4.0, 0.0, 8.0, 1.5))
	assert_between(clay.keeps_out(nest, entrance), 0.2, 0.5)


func test_less_water_runs_in():
	var amounts: Array[int] = []
	tuning["weather"]["seeps"] = 0.0
	for is_coated: bool in [false, true]:
		_build()
		world.surface.earth = EarthField.bare(world.surface.size, world.surface.earth.steepness)
		if is_coated:
			nest.terrain.coat(nest.terrain._walls_in(Rect2(nest.entrances[0].x - 4.0, 0.0, 8.0, 4.0)))
		world.weather().begin(world, world._rng)
		_tick(40.0)
		amounts.append(nest.terrain.water.count)
	assert_gt(amounts[0], 60)
	assert_between(amounts[1] / float(amounts[0]), 0.2, 0.4)


func test_a_coated_wall_holds_up_a_worm_that_digs():
	var place := HIGH
	_dig(place, 1.5)
	nest.take_dirt(place, 1000, 4.0)
	var from := place + Vector2(2.4, 0.0)
	assert_eq(clay.holds_worm(nest.terrain, from, PI, 0.6), 0.0)
	nest.terrain.coat(nest.terrain._walls_in(Rect2(place - Vector2.ONE * 3.0, Vector2.ONE * 6.0)))
	assert_eq(clay.holds_worm(nest.terrain, from + Vector2(3.0, 0.0), PI, 0.6), 0.0, "not from afar")
	assert_almost_eq(clay.holds_worm(nest.terrain, from, PI, 0.6), 15.0, 0.01)
	clay.break_wall(nest.terrain, from, PI, 0.6)
	assert_eq(clay.holds_worm(nest.terrain, from, PI, 0.6), 0.0, "until it has broken through")


# Where its way lay along a coated shaft it was held up again and again until v0.13, once for over two minutes, with a whole colony in alarm.
func test_each_further_wall_takes_it_half_as_long():
	var send := TickInput.away()
	send.send_worm = true
	world.tick(send)
	var worm := world.raids().worm
	var from := Vector2(50.0, 3.0)
	nest.terrain.coat(nest.terrain._walls_in(Rect2(0.0, 0.0, nest.terrain.width_tiles(), 20.0)))
	# A shaft that is coated on both sides, right along its way down.
	nest.terrain.hollow_out(from + Vector2(-0.9, 1.0), 0.6)
	for i in range(14):
		nest.terrain.hollow_out(from + Vector2(-0.9, 1.0 + i * 0.7), 0.6)
	nest.terrain.coat(nest.terrain._walls_in(Rect2(from.x - 3.0, 2.0, 6.0, 14.0)))
	worm.state = Worm.State.DIGGING
	worm.head.scene_id = nest.id
	worm.head.position = from
	worm.head.bearing = PI / 2.0
	worm.goal = from + Vector2(0.0, 12.0)
	worm.closed = null
	var stood := 0.0
	for i in range(3000):
		if worm.state != Worm.State.DIGGING or worm.head.position.y > from.y + 9.0:
			break
		var before := worm.head.position
		world.raids()._dig(world, 0.05)
		stood += 0.05 if worm.head.position == before else 0.0
	assert_gt(worm.walls, 2, "it comes upon coated walls again and again")
	assert_between(stood, 5.0, 31.0, "but all of them together hold it up for no more than twice as long as one")


func test_without_the_section_there_is_none():
	tuning.erase("clay")
	_build()
	assert_true(nest.terrain.clay_from.is_empty())
	assert_eq(nest.terrain.count_clay(_dig(DEEP)), 0)
	_tick(1.0)
	tuning["clay"] = {"share_of_ground": 0.34, "pressed": 0.5, "covers": 2.0, "press_speed": 6.0, "holds_water": 0.7, "worm_takes": 15.0, "next_takes": 0.5}
	assert_true(world.retune(tuning))
	assert_eq(nest.terrain.clay_from.size(), nest.terrain.width, "a colony from before gets some")
	var cells := _dig(DEEP + Vector2(4.0, 0.0))
	assert_eq(nest.terrain.count_clay(cells), cells.size())


func test_it_is_kept():
	_dig(DEEP)
	nest.terrain.coat(nest.terrain.bare_wall_near(_mine().position, 1.0, 1000))
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.terrain.clay, nest.terrain.clay)
	assert_eq(again.nest.terrain.clay_from, nest.terrain.clay_from)
	for i in range(100):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.nest.ants.map(func(ant: Ant) -> Vector2: return ant.position), nest.ants.map(func(ant: Ant) -> Vector2: return ant.position))


func _coated() -> int:
	return nest.terrain._walls_in(Rect2(Vector2.ZERO, nest.terrain.size_in_tiles())).filter(func(cell: Vector2i) -> bool: return nest.terrain.clay[nest.terrain._index(cell)] == Terrain.FULL).size()
