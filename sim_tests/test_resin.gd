extends GutTest
# Resin from the pine, which keeps fresh food good for longer (sim/resin.gd, DESIGN.md §4.9).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var surface: SurfaceSim
var resin: Resin


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 11, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning.erase("paving")
	tuning.erase("litter")
	tuning["resin"].merge({"wounds": 6, "oozes_in": 100.0, "bleeds_for": 5000.0, "lasts": 200.0, "ages_by": 0.25, "wanted": 2}, true)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	surface = world.surface
	resin = world.resin()


func _tick(seconds: float, input: TickInput = null) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(input if input != null else TickInput.away())


func _pine() -> Trunk:
	return surface.trunks.filter(func(trunk: Trunk) -> bool: return trunk.kind == Trunk.Kind.PINE)[0]


func _spot(i: int) -> Vector2:
	return surface.wounds[i].place


# A worker outside, on its way along a trail.
func _follower(place: Vector2) -> Ant:
	var ant: Ant = nest.ants.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered)[0]
	ant.state = Ant.State.FORAGING
	ant.is_scouting = false
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place
	ant.search_left = 200.0
	return ant


func _lay_in(kind: Crumb.Kind, count: int) -> void:
	for i in range(count):
		nest.stores[0].kinds[i] = kind
		nest.stores[0].ages[i] = 0.0


# --- On the tree ----------------------------------------------------------------------------------------------

func test_the_pine_is_hurt_always_in_the_same_places():
	assert_eq(surface.wounds.size(), 6)
	for i in range(surface.wounds.size()):
		assert_almost_eq(_pine().distance_to(_spot(i)), Resin.OUT, 0.3)
		assert_true(Rect2(Vector2.ZERO, surface.size).has_point(_spot(i)), str(_spot(i)))
	var before := surface.wounds.map(func(wound: Resin.Wound) -> Array: return [wound.place, wound.by, wound.left])
	_build()
	assert_eq(surface.wounds.map(func(wound: Resin.Wound) -> Array: return [wound.place, wound.by, wound.left]), before)


func test_a_wound_closes_after_a_season_and_a_new_one_opens_somewhere_else():
	var first := surface.wounds[0]
	first.left = 5.0
	first.drop = 0.4
	_tick(10.0)
	assert_false(first.is_open())
	assert_almost_eq(first.drop, 0.45, 0.02, "nothing comes out any more")
	assert_eq(surface.wounds.size(), 7, "a new one has opened, and one still sees the old")
	var latest: Resin.Wound = surface.wounds[-1]
	assert_true(latest.is_open())
	for wound in surface.wounds.slice(0, 6):
		assert_gt(latest.place.distance_to(wound.place), 0.5)
	assert_lt(latest.drop, 0.1)
	_tick(Resin.SCAR_LASTS)
	assert_false(first in surface.wounds, "until that is gone too")
	assert_eq(surface.wounds.size(), 6)


func test_in_winter_nothing_flows():
	surface.wounds[0].drop = 0.2
	var left := surface.wounds[0].left
	surface.is_winter = true
	for i in range(200):
		resin.update(world, 0.05, world._rng)
	assert_eq(surface.wounds[0].drop, 0.2)
	assert_eq(surface.wounds[0].left, left)


func test_everybody_gets_at_it():
	for i in range(surface.wounds.size()):
		var stands := surface.beside_trunks(_spot(i), 0.0)
		assert_true(resin.is_in_reach(surface, stands), str(stands.distance_to(_spot(i))))


func test_one_that_has_been_taken_comes_again():
	var ant := _follower(surface.beside_trunks(_spot(2), 0.0))
	resin.take(ant, surface)
	assert_eq(ant.carried, Ant.Carried.RESIN)
	assert_eq(surface.wounds[2].drop, 0.0)
	assert_false(resin.is_in_reach(surface, ant.position))
	ant.carried = Ant.Carried.NOTHING
	ant.state = Ant.State.RETURNING
	_tick(50.0)
	assert_almost_eq(surface.wounds[2].drop, 0.5, 0.02)
	_tick(51.0)
	assert_eq(surface.wounds[2].drop, 1.0)


# --- What it is good for ------------------------------------------------------------------------------------------

func test_fresh_food_gets_old_more_slowly_beside_it():
	var ages: Array[float] = []
	for has_some: bool in [false, true]:
		_build()
		_tick(1.0)
		_lay_in(Crumb.Kind.BERRY, 5)
		if has_some:
			nest.stores[0].resin.append(1.0)
		_tick(20.0)
		ages.append(Array(nest.stores[0].ages).max())
	assert_almost_eq(ages[0], 20.0, 1.0)
	assert_almost_eq(ages[1], 5.0, 1.0)


func test_it_dries_up_one_drop_after_the_other():
	nest.stores[0].resin = PackedFloat32Array([1.0, 1.0])
	_tick(100.0)
	assert_almost_eq(nest.stores[0].resin[0], 0.5, 0.02)
	assert_eq(nest.stores[0].resin[1], 1.0)
	_tick(101.0)
	assert_eq(nest.stores[0].resin.size(), 1)
	_tick(200.0)
	assert_eq(nest.stores[0].resin.size(), 0)


# --- Workers --------------------------------------------------------------------------------------------------------

func test_whoever_has_come_along_a_trail_brings_some_home():
	_tick(1.0)
	_lay_in(Crumb.Kind.BERRY, 6)
	var ant := _follower(_spot(1) + _pine().inward * 3.0)
	_tick(4.0)
	assert_eq(ant.state, Ant.State.BRINGING_RESIN)
	assert_eq(ant.carried, Ant.Carried.RESIN)
	_tick(4.0)
	assert_gt(surface.forage_scent.at(ant.position), 0.0, "and lays a trail")
	for i in range(120 * 20):
		world.tick(TickInput.away())
		if not nest.stores[0].resin.is_empty():
			break
	assert_eq(nest.stores[0].resin.size(), 1)
	assert_ne(ant.state, Ant.State.BRINGING_RESIN)


func test_nobody_takes_any_that_scouts_or_when_there_is_nothing_fresh_or_enough():
	var ant := _follower(_spot(1) + _pine().inward * 2.0)
	_tick(1.0)
	_lay_in(Crumb.Kind.ACORN, nest.stores[0].kinds.size())
	_tick(0.5)
	assert_eq(ant.state, Ant.State.FORAGING, "acorns keep without it")
	_lay_in(Crumb.Kind.BERRY, 6)
	nest.stores[0].resin = PackedFloat32Array([1.0, 1.0])
	_tick(0.5)
	assert_eq(ant.state, Ant.State.FORAGING, "it has enough")
	nest.stores[0].resin.clear()
	ant.is_scouting = true
	_tick(0.5)
	assert_eq(ant.state, Ant.State.FORAGING, "a scout looks for food")
	ant.is_scouting = false
	ant.position = _spot(1) + _pine().inward * 2.0
	_tick(0.1)
	assert_eq(ant.state, Ant.State.BRINGING_RESIN)


func test_others_go_on_along_your_trail():
	tuning["colony"]["starting_food"] = 2400
	_build()
	_tick(1.0)
	_lay_in(Crumb.Kind.BERRY, 40)
	for source in surface.sources:
		source.crumbs = 0
	surface.insects.clear()
	surface.drops.clear()
	# The way that the player's ant has come with the first drop: from the pine to the entrance, and down to the store.
	var from := _spot(3) + _pine().inward * 1.0
	var to := surface.entrances[0].place
	for round_trip in range(3):
		for i in range(200):
			surface.forage_scent.lay(from.lerp(to, i / 199.0), 12.0)
		for i in range(60):
			nest.forage_scent.lay(Vector2(nest.entrances[0].x, 0.3).lerp(nest.stores[0].place, i / 59.0), 12.0)
	var most := 0
	for i in range(150 * 20):
		world.tick(TickInput.away())
		most = maxi(most, nest.stores[0].resin.size())
	assert_gte(most, 1, "somebody has brought a drop")
	assert_lte(most, 4, "and they stop when there is enough")


func test_a_worker_with_something_more_urgent_lets_go_of_it():
	var ant := _follower(_spot(1) + _pine().inward * 5.0)
	ant.carried = Ant.Carried.RESIN
	ant.state = Ant.State.FLEEING
	resin.update(world, 0.05, world._rng)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(surface.lumps.size(), 1)


# --- Yours ----------------------------------------------------------------------------------------------------------

func test_yours_takes_a_drop_and_sticks_it_to_the_store():
	var ant := world.find_ant(world.possessed_id)
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = surface.beside_trunks(_spot(0), 0.0)
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.TAKE_RESIN)
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.RESIN)
	world.tick(TickInput.new())
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.PUT_DOWN_RESIN)
	surface.ants.erase(ant)
	nest.add_ant(ant)
	world.movement().place(ant, nest.terrain, nest.stores[0].place + Vector2(0.0, 0.3))
	assert_eq(world.handling().deed_for(ant, world), Handling.Deed.STICK_RESIN)
	world.tick(press)
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(nest.stores[0].resin.size(), 1)


func test_whatever_somebody_lets_go_of_can_be_taken_up_again():
	var ant := world.find_ant(world.possessed_id)
	ant.carried = Ant.Carried.RESIN
	resin.let_go(ant, world)
	assert_eq(nest.lumps.size(), 1)
	ant.position = nest.lumps[0]
	assert_true(resin.is_in_reach(nest, ant.position))
	resin.take(ant, nest)
	assert_eq(ant.carried, Ant.Carried.RESIN)
	assert_eq(nest.lumps.size(), 0)


func test_without_the_section_or_without_a_pine_there_is_none():
	tuning.erase("resin")
	_build()
	assert_eq(surface.wounds.size(), 0)
	_tick(1.0)
	tuning["resin"] = {"wounds": 4, "oozes_in": 100.0, "bleeds_for": 600.0, "lasts": 200.0, "ages_by": 0.25, "wanted": 2}
	assert_true(world.retune(tuning))
	assert_eq(surface.wounds.size(), 4, "a colony from before gets some")
	tuning.erase("trees")
	_build()
	assert_eq(surface.wounds.size(), 0)
	_tick(1.0)


func test_it_is_kept():
	nest.stores[0].resin = PackedFloat32Array([0.4, 1.0])
	surface.lumps = [Vector2(20.0, 20.0)] as Array[Vector2]
	surface.wounds[1].drop = 0.3
	surface.wounds[2].left = 2.0
	var again := WorldState.give_back(WorldState.keep(world))
	for i in range(100):
		world.tick(TickInput.away())
		again.tick(TickInput.away())
	assert_eq(again.nest.stores[0].resin, nest.stores[0].resin)
	assert_eq(again.surface.wounds.map(func(wound: Resin.Wound) -> Array: return [wound.place, wound.drop, wound.left]),
		surface.wounds.map(func(wound: Resin.Wound) -> Array: return [wound.place, wound.drop, wound.left]))
	assert_eq(again.surface.lumps, surface.lumps)
	assert_eq(again.nest.ants.map(func(ant: Ant) -> Vector2: return ant.position), nest.ants.map(func(ant: Ant) -> Vector2: return ant.position))
