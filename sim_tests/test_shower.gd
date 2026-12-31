extends GutTest
# What rain does to ants outside (sim/shower.gd, DESIGN.md §10.5): whoever is out runs home, some let go of what they carry, and the player's ant gets wet.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["colony"].merge({"starting_ants": 12, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["foraging"].merge({"scout_chance": 0.0, "discouraged_time": 600.0}, true)
	tuning["weather"].merge({"first_rain": 1e9, "rain_every": 6000.0, "rain_lasts": 60.0, "clouds_before": 5.0, "puddles": 0}, true)
	tuning["shower"].merge({"hurries": 1.33, "drops_load": 0.0, "wet_in": 8.0, "wet_pace": 0.6, "dry_in": 10.0}, true)
	tuning["day"]["starts_at"] = 0.3
	for section: String in ["roof", "litter", "plants"]:
		tuning.erase(section)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	surface.obstacles.clear()
	surface.trunks.clear()


func _tick(seconds: float, input := TickInput.away()) -> void:
	for i in range(roundi(seconds / world.tick_seconds)):
		world.tick(input)


# Until it pours.
func _let_it_rain() -> void:
	var input := TickInput.away()
	input.send_rain = true
	world.tick(input)
	for i in range(1200):
		if world.weather().pours() >= 0.9:
			return
		world.tick(TickInput.away())
	fail_test("It does not rain")


# So many workers that look for food, so far away from the entrance.
func _out(count: int, off: Vector2) -> Array[Ant]:
	var out: Array[Ant] = []
	for ant: Ant in world.nest.ants.duplicate():
		if out.size() < count and ant.caste == Ant.Caste.WORKER and ant.id != world.possessed_id:
			ant.entrance_id = 0
			world.go_out(ant)
			ant.state = Ant.State.FORAGING
			ant.search_left = 1e6
			ant.position = surface.entrances[0].place + off
			ant.reserve = ant.full_reserve
			out.append(ant)
	return out


func _yours(off: Vector2) -> Ant:
	var ant := world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = surface.entrances[0].place + off
	return ant


func test_whoever_is_out_runs_home_when_it_begins_to_rain():
	var ants := _out(4, Vector2(18.0, 0.0))
	_tick(3.0)
	for ant in ants:
		assert_eq(ant.state, Ant.State.FORAGING)
	_let_it_rain()
	_tick(1.0)
	for ant in ants:
		assert_true(ant.state == Ant.State.RETURNING or ant.scene_id == SceneSim.SceneId.NEST, "on its way home")
	_tick(25.0)
	for ant in ants:
		assert_eq(ant.scene_id, SceneSim.SceneId.NEST, "and there soon")


func test_they_run_a_third_faster_than_usual():
	var ant := _out(1, Vector2(30.0, 0.0))[0]
	ant.state = Ant.State.RETURNING
	ant.bearing = PI
	_tick(1.0)
	var before := ant.position
	_tick(1.0)
	var usual := before.distance_to(ant.position)
	_let_it_rain()
	ant = _out(1, Vector2(30.0, 0.0))[0]
	ant.bearing = PI
	_tick(1.0)
	before = ant.position
	_tick(1.0)
	assert_almost_eq(before.distance_to(ant.position) / usual, 1.33, 0.05)


func test_some_let_go_of_what_they_carry():
	tuning["shower"]["drops_load"] = 1.0
	_build()
	var ants := _out(3, Vector2(25.0, 0.0))
	for ant in ants:
		ant.carried = Ant.Carried.FOOD
		ant.state = Ant.State.RETURNING
	var before := surface.loose_crumbs.size()
	_let_it_rain()
	assert_eq(surface.loose_crumbs.size(), before + 3)
	for ant in ants:
		assert_eq(ant.carried, Ant.Carried.NOTHING)
	# Nobody drops anything later on.
	var late := _out(1, Vector2(25.0, 0.0))[0]
	late.carried = Ant.Carried.FOOD
	late.state = Ant.State.RETURNING
	_tick(3.0)
	assert_eq(late.carried, Ant.Carried.FOOD)


func test_whoever_the_rain_sent_home_goes_out_again_afterward():
	var ants := _out(2, Vector2(8.0, 0.0))
	_let_it_rain()
	_tick(12.0)
	for ant in ants:
		assert_eq(ant.scene_id, SceneSim.SceneId.NEST)
		assert_eq(ant.discouraged_left, 0.0, "that says nothing about the food")


func test_a_very_hungry_ant_goes_on_looking():
	var ant := _out(1, Vector2(20.0, 0.0))[0]
	_let_it_rain()
	ant.state = Ant.State.FORAGING
	ant.position = surface.entrances[0].place + Vector2(20.0, 0.0)
	ant.reserve = ant.full_reserve * 0.2
	ant.fled_rain = false
	_tick(1.0)
	assert_ne(ant.state, Ant.State.RETURNING)
	assert_false(ant.fled_rain)


func test_the_players_ant_gets_wet_and_slower_and_dries_in_the_nest():
	var ant := _yours(Vector2(12.0, 0.0))
	_let_it_rain()
	ant.wet = 0.0
	_tick(4.0, TickInput.new())
	assert_between(ant.wet, 0.35, 0.6)
	_tick(6.0, TickInput.new())
	assert_almost_eq(ant.wet, 1.0, 0.01)
	assert_almost_eq(ant.rushes, 0.6, 0.01)
	ant.position = surface.entrances[0].place
	world.come_in(ant)
	_tick(5.0, TickInput.new())
	assert_between(ant.wet, 0.4, 0.6)
	_tick(6.0, TickInput.new())
	assert_eq(ant.wet, 0.0)


func test_leaves_keep_the_rain_off():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning.erase("garden")  # Nobody grows anything here (test_garden.gd).
	tuning["weather"].merge({"first_rain": 1e9, "rain_lasts": 60.0, "clouds_before": 5.0}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["day"]["starts_at"] = 0.3
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	var ant := _yours(Vector2(12.0, 0.0))
	var bush := surface.plants.all[0]
	bush.grown = 1.0
	bush.place = ant.position + Vector2(0.5, 0.0)
	assert_true(world.shower().is_sheltered(ant, surface))
	_let_it_rain()
	_tick(6.0, TickInput.new())
	assert_eq(ant.wet, 0.0)
	bush.place = ant.position + Vector2(30.0, 0.0)
	surface.plants.all = [bush] as Array[Plant]
	surface.trunks.clear()
	assert_false(world.shower().is_sheltered(ant, surface))


func test_snow_wets_nobody_and_without_the_section_nothing_happens():
	assert_true(Shower.is_tuning_valid({}))
	assert_false(Shower.is_tuning_valid({"hurries": 1.0}))
	assert_push_error("missing")
	tuning.erase("shower")
	_build()
	var ants := _out(2, Vector2(18.0, 0.0))
	_let_it_rain()
	_tick(2.0)
	for ant in ants:
		assert_eq(ant.state, Ant.State.FORAGING)
		assert_eq(ant.rushes, 1.0)
