extends GutTest
# Rain (sim/weather.gd, sim/water.gd, DESIGN.md §10.5): what it does outside, how it runs into the nest, and
# what a wall of earth, a closed tunnel and the ants do about that.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 1, "starting_food": 400}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning.erase("seasons")
	tuning["weather"].merge({"first_rain": 1e9, "rain_every": 600.0, "rain_lasts": 40.0, "clouds_before": 20.0, "scent_in_rain": 5.0,
		"softens": 0.5, "soaks_down": 10.0, "dries_in": 60.0, "runs_in": 0.4, "wall": 0.15, "seeps": 0.0, "in_water": 0.5, "drowns_in": 10.0, "rots": 0.5}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface


func _tick(seconds: float) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(TickInput.away())


func _let_it_rain() -> void:
	var input := TickInput.away()
	input.send_rain = true
	world.tick(input)


func _stop_raining() -> void:
	world.weather().rain = 0.0
	world.weather().left = 0.0
	world.weather().next_in = 1e9


func _take_walls_away() -> void:
	surface.earth.heights.fill(0.0)


func _water() -> int:
	return nest.terrain.water.count if nest.terrain.water != null else 0


# How many of the full cells have open ground without water right below them.
func _hanging() -> int:
	var terrain := nest.terrain
	var hanging := 0
	for i in range(terrain.water.cells.size()):
		var cell := Vector2i(i % terrain.width, floori(float(i) / terrain.width))
		if terrain.water.cells[i] != 0 and not terrain.is_solid(cell + Vector2i.DOWN) and not terrain.is_wet(cell + Vector2i.DOWN):
			hanging += 1
	return hanging


# --- When it rains -------------------------------------------------------------------------------

func test_it_clouds_over_rains_and_stops():
	tuning["weather"]["first_rain"] = 30.0
	_build()
	assert_eq(world.weather().clouds(), 0.0)
	_tick(20.0)
	assert_almost_eq(world.weather().clouds(), 0.5, 0.05, "the clouds come first")
	assert_eq(world.weather().rain, 0.0)
	_tick(15.0)
	assert_gt(world.weather().rain, 0.9)
	assert_gt(world.weather().wet, 0.1)
	_tick(60.0)
	assert_eq(world.weather().rain, 0.0, "it lasts for 40 seconds, or a third more")
	assert_gt(world.weather().next_in, 300.0)
	assert_gt(world.weather().wet, 0.0, "the ground is still wet")
	_tick(80.0)
	assert_eq(world.weather().wet, 0.0)
	var told := world.drain_events().filter(func(event: SimEvent) -> bool: return event.type in [SimEvent.Type.RAIN_BEGAN, SimEvent.Type.RAIN_ENDED])
	assert_eq(told.map(func(event: SimEvent) -> int: return event.type), [SimEvent.Type.RAIN_BEGAN, SimEvent.Type.RAIN_ENDED])


func test_without_the_section_it_never_does():
	tuning.erase("weather")
	_build()
	_let_it_rain()
	_tick(20.0)
	assert_eq(world.weather().rain, 0.0)
	assert_null(nest.terrain.water)


# --- What it does outside ------------------------------------------------------------------------

func test_it_washes_scent_away_outside_and_not_in_the_nest():
	var place := surface.entrances[0].place + Vector2(10.0, 0.0)
	surface.forage_scent.lay(place, 50.0)
	nest.forage_scent.lay(nest.granary, 50.0)
	_tick(5.0)
	var outside := surface.forage_scent.at(place)
	var inside := nest.forage_scent.at(nest.granary)
	_let_it_rain()
	_tick(20.0)
	assert_lt(surface.forage_scent.at(place), outside * 0.2)
	assert_gt(nest.forage_scent.at(nest.granary), inside * 0.5)


func test_fewer_ants_go_out():
	_let_it_rain()
	_tick(10.0)
	assert_almost_eq(world.weather().outings(), float(tuning["weather"]["outings_in_rain"]), 0.01)
	assert_lt(nest.outings, 0.35)


func test_soaked_soil_is_easier_to_dig_at_the_top():
	var top := Vector2i(10, 4)
	var deep := Vector2i(10, 200)
	var dry := nest.terrain.dig_time_at(top)
	var dry_deep := nest.terrain.dig_time_at(deep)
	_let_it_rain()
	_tick(30.0)
	assert_almost_eq(nest.terrain.dig_time_at(top), dry * 0.5, dry * 0.05)
	assert_eq(nest.terrain.dig_time_at(deep), dry_deep, "it does not get that far down")


# --- What runs in --------------------------------------------------------------------------------

func test_a_wall_of_earth_keeps_it_out():
	assert_eq(world.weather().open_share(surface.entrances[0], surface.earth), 0.0, "a colony begins with a hill around its hole")
	_let_it_rain()
	_tick(30.0)
	var with_wall := _water()
	_build()
	_take_walls_away()
	assert_eq(world.weather().open_share(surface.entrances[0], surface.earth), 1.0)
	_let_it_rain()
	_tick(30.0)
	assert_gt(_water(), 300, "without one the nest is flooded")
	assert_lt(float(with_wall), _water() / 10.0)


func test_a_gap_in_the_wall_lets_some_in():
	var entrance := surface.entrances[0]
	for y in range(surface.earth.height):
		for x in range(surface.earth.width):
			var from := Vector2(x + 0.5, y + 0.5) / EarthField.CELLS_PER_TILE - entrance.place
			if absf(from.angle()) < PI / 4.0:
				surface.earth.heights[y * surface.earth.width + x] = 0.0
	assert_between(world.weather().open_share(entrance, surface.earth), 0.15, 0.35)
	# And whoever drops enough earth there closes it.
	for i in range(12):
		surface.pour(entrance.place + Vector2.from_angle((i / 11.0 - 0.5) * PI / 2.0) * (entrance.radius + 1.2), 0.25)
	assert_lt(world.weather().open_share(entrance, surface.earth), 0.03)


func test_workers_close_the_gaps_with_the_earth_that_they_carry_out():
	_take_walls_away()
	var entrance := surface.entrances[0]
	_let_it_rain()
	_tick(6.0)
	assert_eq(world.weather().gaps_at(0).size(), Weather.DIRECTIONS)
	world.weather().left = 0.1
	_tick(6.0)
	assert_eq(world.weather().rain, 0.0)
	# As many loads as a new shaft gives.
	var worker := nest.ants.filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER)[0] as Ant
	var loads := 0
	while world.weather().open_share(entrance, surface.earth) > 0.05 and loads < 200:
		worker.carried = Ant.Carried.SPOIL
		worker.load_cells = world.hauling().cells_per_load(nest.terrain)
		worker.entrance_id = 0
		world.hauling().set_out(worker, surface, Rng.new(loads), world.weather().gaps_at(0))
		assert_lt(worker.drop_distance, entrance.radius + 1.6)
		worker.position = entrance.place + Vector2.from_angle(worker.bearing) * worker.drop_distance
		world.hauling().drop(worker, surface)
		worker.carried = Ant.Carried.NOTHING
		world.weather()._until_look = 0.0
		world.weather().update(world, 0.05, Rng.new(1))
		loads += 1
	assert_lt(loads, 120, "sooner than if they dropped them anywhere: %d loads" % loads)


func test_it_runs_down_to_the_lowest_place_and_fills_it_from_the_bottom():
	_take_walls_away()
	_let_it_rain()
	_tick(25.0)
	assert_gt(_hanging(), 0, "some of it is always on its way down")
	assert_false(nest.terrain.water.runs[0].is_empty(), "one can see where it runs")
	_stop_raining()
	_tick(20.0)
	assert_lt(_hanging(), 4, "the last drops")
	nest.terrain.water.let_rest(nest.terrain)
	assert_eq(_hanging(), 0)
	# The deepest cells that it has got to lie in the deepest chamber that there is a way to.
	var lowest := 0
	for i in range(nest.terrain.water.cells.size()):
		if nest.terrain.water.cells[i] != 0:
			lowest = maxi(lowest, floori(float(i) / nest.terrain.width))
	var deepest := 0.0
	for chamber in nest.layout.chambers:
		deepest = maxf(deepest, chamber.floor_y)
	assert_almost_eq(lowest / 8.0, deepest, 1.0)


func test_a_closed_tunnel_holds_it_up():
	_take_walls_away()
	var shaft := Vector2(nest.entrances[0].x, 1.5)
	nest.terrain.fill_in(shaft, 1.4)
	_let_it_rain()
	_tick(30.0)
	for i in range(nest.terrain.water.cells.size()):
		if nest.terrain.water.cells[i] != 0:
			assert_lt(floori(float(i) / nest.terrain.width) / 8.0, 3.0)
			break
	assert_lt(_water(), 200, "there is only the bit of shaft above it")


func test_it_flows_on_into_what_is_dug_below_it():
	_take_walls_away()
	_let_it_rain()
	_tick(25.0)
	var had := _water()
	var pool := Vector2.ZERO
	for i in range(nest.terrain.water.cells.size() - 1, -1, -1):
		if nest.terrain.water.cells[i] != 0:
			pool = nest.terrain.cell_centre(Vector2i(i % nest.terrain.width, floori(float(i) / nest.terrain.width)))
			break
	_stop_raining()
	nest.terrain.hollow_out(pool + Vector2(0.0, 1.0), 1.1)
	assert_gt(_hanging(), 0)
	_tick(20.0)
	assert_lt(_hanging(), 4, "the last drops")
	nest.terrain.water.let_rest(nest.terrain)
	assert_eq(_hanging(), 0)
	assert_almost_eq(float(_water()), float(had), 3.0, "none is lost and none comes in")


# A shaft that leads down to a chamber, and what one pours into it. No ants, no rain, and nothing seeps away.
func _shaft_and_chamber() -> Terrain:
	var terrain := Terrain.from_dict({"width_tiles": 24, "height_tiles": 16, "tunnels": [{"width": 1.2, "points": [[6.0, 0.0], [6.0, 12.0]]}],
		"chambers": [{"centre_x": 11.0, "floor_y": 12.6, "width": 12.0, "height": 1.6}]}, tuning["terrain"])
	terrain.water = Water.new(terrain.width * terrain.height)
	return terrain


func _pour(terrain: Terrain, area: float) -> void:
	terrain.water.run_in(terrain, Entrance.new(0, 6.0), area)


func test_it_falls_faster_and_faster_and_all_of_it_together():
	var terrain := _shaft_and_chamber()
	terrain.fill_in(Vector2(6.0, 3.0), 0.7)
	for i in range(40):
		_pour(terrain, 0.03)
		terrain.water.update(terrain, 0.0, 0.05)
	terrain.water.let_rest(terrain)
	var had := terrain.water.count
	assert_gt(had, 50)
	var lowest := terrain.water.cells.rfind(Water.FULL)
	var highest := floori(terrain.water.cells.find(Water.FULL) / float(terrain.width))
	terrain.hollow_out(Vector2(6.0, 3.0), 0.75)
	var steps: Array[int] = []
	for i in range(6):
		terrain.water.update(terrain, 0.0, 0.05)
		var now := terrain.water.cells.rfind(Water.FULL)
		steps.append(floori(now / float(terrain.width)) - floori(lowest / float(terrain.width)))
		lowest = now
		assert_eq(terrain.water.count, had, "none is lost")
		assert_false(terrain.water.moves.is_empty(), "whoever draws it is told")
	assert_eq(steps[0], Water.FALLS_AT_FIRST)
	var fell := steps[0]
	for i in range(1, 6):
		assert_gt(steps[i], steps[i - 1])
		fell += steps[i]
	assert_almost_eq(floori(terrain.water.cells.find(Water.FULL) / float(terrain.width)), highest + fell, 6, "what was on top has come down as far")


func test_it_spreads_on_the_floor_and_comes_to_rest():
	var terrain := _shaft_and_chamber()
	for i in range(200):
		_pour(terrain, 0.02)
		terrain.water.update(terrain, 0.0, 0.05)
	var ticks := 0
	while ticks < 1200 and (terrain.water._is_uneven or not terrain.water._moving.is_empty()):
		terrain.water.update(terrain, 0.0, 0.05)
		ticks += 1
	assert_lt(ticks, 1200, "it does not go to and fro for ever")
	# Its top is level but for one row of cells, from one end of the chamber to the other.
	var tops := PackedInt32Array()
	for x in range(6 * 8, 16 * 8):
		for y in range(terrain.height):
			if terrain.water.cells[y * terrain.width + x] != 0:
				tops.append(y)
				break
	assert_eq(tops.size(), 80, "there is some everywhere on the floor")
	var sorted := Array(tops)
	assert_lte(sorted.max() - sorted.min(), 1)
	var changes := terrain.water.changes
	for i in range(20):
		terrain.water.update(terrain, 0.0, 0.05)
	assert_eq(terrain.water.changes, changes, "and then nothing is worked out any more")


func test_in_two_shafts_that_meet_below_it_stands_equally_high():
	var terrain := Terrain.from_dict({"width_tiles": 24, "height_tiles": 16, "tunnels": [{"width": 1.2, "points": [[6.0, 0.0], [6.0, 12.0]]}, {"width": 1.2, "points": [[14.0, 0.0], [14.0, 12.0]]}],
		"chambers": [{"centre_x": 10.0, "floor_y": 12.6, "width": 9.0, "height": 1.6}]}, tuning["terrain"])
	terrain.water = Water.new(terrain.width * terrain.height)
	for i in range(1200):
		_pour(terrain, 0.02)
		terrain.water.update(terrain, 0.0, 0.05)
	terrain.water.let_rest(terrain)
	var tops: Array[int] = []
	for x: int in [6 * 8, 14 * 8]:
		for y in range(terrain.height):
			if terrain.is_wet(Vector2i(x, y)):
				tops.append(y)
				break
	assert_eq(tops.size(), 2, "though all of it came in on the left")
	assert_lt(tops[0], 10 * 8, "the chamber is full, and it stands in the shafts")
	assert_almost_eq(tops[0], tops[1], 2)


func test_it_seeps_away():
	tuning["weather"]["seeps"] = 4.0
	_build()
	_take_walls_away()
	_let_it_rain()
	_tick(20.0)
	assert_gt(_water(), 100)
	world.weather().left = 0.1
	_tick(60.0)
	assert_eq(_water(), 0)


func test_a_tunnel_closed_where_there_is_water_pushes_it_out():
	_take_walls_away()
	_let_it_rain()
	_tick(15.0)
	world.weather().left = 0.1
	_tick(8.0)
	var i := nest.terrain.water.cells.find(Water.FULL)
	var place := nest.terrain.cell_centre(Vector2i(i % nest.terrain.width, floori(float(i) / nest.terrain.width)))
	nest.terrain.fill_in(place, 0.6)
	_tick(0.1)
	assert_false(nest.terrain.is_wet(nest.terrain.cell_at(place)))


# --- What it means for the colony ----------------------------------------------------------------

func test_the_larvae_are_carried_to_a_dry_chamber_and_back():
	tuning["colony"]["starting_larvae"] = 5
	tuning["weather"].merge({"drowns_in": 60.0, "seeps": 2.0}, true)
	_build()
	_take_walls_away()
	var home := nest.nursery
	_let_it_rain()
	var was_elsewhere := false
	for i in range(20 * 60):
		world.tick(TickInput.away())
		was_elsewhere = was_elsewhere or nest.nursery.y < home.y - 1.0
	assert_true(was_elsewhere, "they go up")
	_tick(120.0)
	assert_eq(_water(), 0)
	assert_gt(nest.nursery.y, home.y - 1.0, "and down again when it is dry")
	assert_eq(world.drain_events().filter(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_DROWNED).size(), 0)


# As if water had filled everything from this depth on, in tiles.
func _flood_below(depth: float) -> void:
	var terrain := nest.terrain
	terrain.water = Water.new(terrain.width * terrain.height)
	for i in range(terrain.water.cells.size()):
		var cell := Vector2i(i % terrain.width, floori(float(i) / terrain.width))
		if cell.y >= depth * terrain.cells_per_tile and not terrain.is_solid(cell):
			terrain.water.cells[i] = Water.FULL
			terrain.water.count += 1


func test_with_no_dry_bed_the_larvae_lie_beside_the_store_and_nobody_starves():
	# Workers used to stand there with the larvae in their jaws until the water was gone, or they were dead.
	tuning["colony"].merge({"starting_larvae": 4, "larva_maturation_time": 1e5}, true)
	tuning["weather"]["drowns_in"] = 60.0
	_build()
	nest.layout = null  # There is no other chamber that they could go to.
	_flood_below(nest.nursery.y - 1.0)
	for larva in world.colony.larvae:
		larva.growth = 1.0
	var ants := world.living_ants().size()
	_tick(60.0)
	for i in range(9):
		for larva in world.colony.larvae:
			assert_true(larva.is_at_home(), "after %d minutes" % (i + 1))
			assert_false(nest.terrain.is_under_water(larva.place))
			assert_lt(larva.place.distance_to(nest.floor_below(nest.stores[0].place)), 4.0)
		_tick(60.0)
	assert_eq(world.living_ants().size(), ants)
	assert_eq(world.colony.larvae.size(), 4)
	# When it is dry again they come back to bed.
	nest.terrain.water.cells.fill(0)
	nest.terrain.water.count = 0
	_tick(60.0)
	for larva in world.colony.larvae:
		assert_gt(larva.bed, -1)


func test_a_puddle_in_the_middle_leaves_the_other_beds():
	tuning["colony"]["starting_larvae"] = 2
	tuning["weather"]["drowns_in"] = 60.0
	_build()
	var middle := nest.floor_below(nest.nursery)
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	for x in range(-2, 3):
		var cell := nest.terrain.cell_at(middle - Vector2(0.0, 0.05)) + Vector2i(x, 0)
		for y in range(2):
			nest.terrain.water.cells[(cell.y - y) * nest.terrain.width + cell.x] = Water.FULL
			nest.terrain.water.count += 1
	for larva in world.colony.larvae:
		larva.bed = -1
	_tick(40.0)
	for larva in world.colony.larvae:
		assert_gt(larva.bed, -1)
		assert_false(nest.terrain.is_under_water(larva.place))


func test_a_larva_that_nobody_fetches_drowns():
	tuning["swimming"]["raft_holds"] = 0.0  # Nor is there a raft (Swimming).
	_build()
	_take_walls_away()
	var larva := world.colony.larvae[0]
	_let_it_rain()
	var gone := false
	for i in range(20 * 60):
		for ant in world.living_ants():
			ant.state = Ant.State.IDLE
			ant.position = nest.nursery + Vector2(0.0, -30.0) if ant.id < 0 else ant.position
			ant.larva = null
		for one in world.colony.larvae:
			one.carrier_id = 999  # As if somebody were on the way for ever.
		world.tick(TickInput.away())
		if not larva in world.colony.larvae:
			gone = true
			break
	assert_true(gone)
	assert_true(world.drain_events().any(func(event: SimEvent) -> bool: return event.type == SimEvent.Type.LARVA_DROWNED))


func test_a_store_under_water_rots():
	var store := nest.stores[0]
	store.tidy(world.colony.crumbs_stored())
	var had := world.colony.crumbs_stored()
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	var floor_cell := nest.terrain.cell_at(nest.floor_below(store.place) - Vector2(0.0, 0.05))
	for y in range(4):
		nest.terrain.water.put(nest.terrain, floor_cell - Vector2i(0, y))
	for ant in world.living_ants():
		ant.reserve = ant.full_reserve
	nest.queen.reserve = 1e6
	world.weather().rain = 0.0
	for i in range(100):
		world.weather()._let_rot(world, 0.1)
	assert_between(had - world.colony.crumbs_stored(), 4, 6)


func test_ants_are_slow_in_water():
	var ant := nest.ants[1]
	var place := nest.floor_below(nest.nursery)
	world.movement().place(ant, nest.terrain, place)
	ant.move_intent = Vector2.RIGHT
	for i in range(8):
		world.movement().step(ant, nest.terrain, 0.05)
	var from := ant.position
	for i in range(4):
		world.movement().step(ant, nest.terrain, 0.05)
	var dry := ant.position.distance_to(from)
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	nest.terrain.water.cells.fill(Water.FULL)
	nest.terrain.water.count = nest.terrain.water.cells.size()
	world.movement().in_water_share = 0.5
	from = ant.position
	for i in range(4):
		world.movement().step(ant, nest.terrain, 0.05)
	assert_true(ant.is_in_water)
	assert_almost_eq(ant.position.distance_to(from), dry * 0.5, dry * 0.1)


# --- Kept, and over two nests --------------------------------------------------------------------

func test_it_is_kept_with_the_colony():
	_take_walls_away()
	_let_it_rain()
	_tick(12.0)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.terrain.water.count, _water())
	for i in range(200):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.nest.terrain.water.cells, nest.terrain.water.cells)
	assert_eq(again.weather().rain, world.weather().rain)


func test_an_older_colony_gets_weather_too():
	world._weather = null
	assert_true(world.retune(tuning))
	assert_true(world.weather().is_on)
	_tick(1.0)


func test_the_same_seed_rains_alike():
	tuning["weather"]["first_rain"] = 3.0
	var sums := []
	for run in range(2):
		_build()
		_take_walls_away()
		_tick(30.0)
		sums.append([hash(nest.terrain.water.cells), world.rng_state(), world.weather().left])
	assert_eq(sums[0], sums[1])


# --- What it does to the ground outside ------------------------------------------------------------

func test_rain_washes_heaps_flatter_and_wider():
	tuning["weather"].merge({"washes_off": 0.2, "overgrown_in": 0.0, "rain_lasts": 40.0}, true)
	_build()
	var place := surface.entrances[0].place + Vector2(9.0, 9.0)
	for i in range(30):
		surface.pour(place, 0.12)
	var high := surface.earth.height_at(place)
	var beside := surface.earth.height_at(place + Vector2(2.1, 0.0))
	var all := surface.earth.amount()
	_let_it_rain()
	world.weather().left = 40.0
	_tick(50.0)
	assert_lt(surface.earth.height_at(place), high * 0.85, "its top is lower")
	assert_gt(surface.earth.height_at(place), high * 0.5)
	assert_gte(surface.earth.height_at(place + Vector2(2.1, 0.0)), beside)
	assert_lt(surface.earth.amount(), all)
	assert_gt(surface.earth.amount(), all * 0.6)


func test_a_wall_needs_fresh_earth_after_enough_rain():
	tuning["weather"].merge({"washes_off": 0.12, "overgrown_in": 0.0, "rain_lasts": 45.0}, true)
	_build()
	var entrance := surface.entrances[0]
	var rains := 0
	while world.weather().open_share(entrance, surface.earth) < 0.1 and rains < 40:
		for i in range(roundi(45.0 / Weather.SHAPES_EVERY)):
			surface.earth.wash(0.12 * Weather.SHAPES_EVERY / 45.0, surface.entrances)
		rains += 1
	assert_between(rains, 5, 25, "after %d rains the first wall has gaps" % rains)


func test_grass_grows_over_an_old_heap_and_holds_it():
	tuning["weather"].merge({"washes_off": 0.5, "overgrown_in": 20.0}, true)
	_build()
	var place := surface.entrances[0].place + Vector2(9.0, 9.0)
	for i in range(20):
		surface.pour(place, 0.12)
	assert_eq(surface.earth.grass_at(place), 0.0)
	_tick(30.0)
	assert_eq(surface.earth.grass_at(place), 1.0)
	var high := surface.earth.height_at(place)
	_let_it_rain()
	_tick(30.0)
	assert_almost_eq(surface.earth.height_at(place), high, 0.02)
	surface.pour(place, 0.05)
	assert_eq(surface.earth.grass_at(place), 0.0, "fresh earth lies over it")


func test_water_stands_in_hollows_for_a_while():
	tuning["weather"].merge({"puddles": 6, "in_puddle": 0.4}, true)
	_build()
	_tick(0.1)
	assert_eq(surface.puddles.size(), 6)
	var puddle := surface.puddles[0]
	var middle := Vector2(puddle.x, puddle.y)
	assert_eq(surface.pace_at(middle), 1.0)
	_let_it_rain()
	_tick(35.0)
	assert_eq(surface.pace_at(middle), 0.4)
	assert_eq(surface.pace_at(middle + Vector2(puddle.z + 0.5, 0.0)), 1.0)
	world.weather().left = 0.1
	_tick(120.0)
	assert_eq(surface.pace_at(middle), 1.0)
	# Always the same ones on the same ground.
	var again := World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	again.tick(TickInput.away())
	assert_eq(again.surface.puddles, surface.puddles)
