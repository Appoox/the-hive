extends GutTest
# Roofs over the hills around the entrances (sim/roof.gd, DESIGN.md §4.10): who lays them and of what, how long they last, what they keep out, how the hole is
# covered, and the warmth below. And that the player can choose where the brood lies.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var surface: SurfaceSim
var nest: NestSim
var roof: Roof
var ant: Ant
var entrance: Entrance


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 9, "starting_soldiers": 1, "starting_food": 900}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"]["first_arrival"] = 1e9
	tuning["weather"]["first_rain"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["nestwork"]["haul_chance"] = 0.0
	tuning["foods"]["starting_meat"] = 40
	tuning["roof"].merge({"roofs_every": 1.0, "builders": 0, "roof_reach": 2.0, "needles_last": 4.0, "leaves_last": 1.0, "sheds": 0.75, "insulates": 0.8, "warms": 0.25, "warms_down_to": 11.0,
		"covered_in": 4.0, "pushes_through": 1.0}, true)
	for section: String in ["paving", "resin", "aphids", "nectar", "plants"]:
		tuning.erase(section)
	_build()


func _build() -> void:
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	surface = world.surface
	nest = world.nest
	roof = world.roof()
	entrance = surface.entrances[0]
	surface.obstacles.clear()
	surface._note_all_tiles()
	surface.litter.lying.clear()
	surface.litter.leaves.fill(0.0)
	for source in surface.sources:
		source.crumbs = 0
	ant = world.find_ant(world.possessed_id)
	_set_year(1.2)
	world.tick(TickInput.new())
	roof._until_look = 0.0
	world.tick(TickInput.new())


func _set_year(year: float) -> void:
	world.daytime.days = floori(year)
	world.daytime.hour = fposmod(year, 1.0)
	world.seasons().year = year


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * world.tick_hz)):
		world.tick(TickInput.new())


func _finish(of := Roof.Of.NEEDLES) -> void:
	for i in range(Roof.PIECES):
		roof.lay(entrance, i, of, surface)


func _press() -> void:
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


func _go_outside(place: Vector2) -> void:
	ant.entrance_id = 0
	world.go_out(ant)
	ant.position = place


func test_its_pieces_lie_in_rings_around_the_hole():
	for i in range(Roof.PIECES):
		var off := roof.place_of(entrance, i).distance_to(entrance.place) - entrance.radius
		assert_between(off, 0.15, 2.0)
		for k in range(i):
			assert_gt(roof.place_of(entrance, i).distance_to(roof.place_of(entrance, k)), 0.2)
	assert_eq(Roof.cover(entrance), 0.0)
	roof.lay(entrance, 0, Roof.Of.LEAF, surface)
	assert_almost_eq(Roof.cover(entrance), 1.0 / Roof.PIECES, 0.001)
	assert_eq(Roof.next_missing(entrance), 1)


func test_a_worker_fetches_needles_and_lays_them():
	roof.builders = 1.0
	var laid := 0
	for i in range(90 * 20):
		world.tick(TickInput.new())
		for event in world.drain_events():
			laid += 1 if event.type == SimEvent.Type.ROOF_LAID else 0
	assert_gt(laid, 2)
	assert_eq(entrance.roof[0], Roof.Of.NEEDLES, "right around the hole first")
	assert_eq(entrance.roof[1], Roof.Of.NEEDLES)
	assert_lte(world.living_ants().filter(func(one: Ant) -> bool: return one.state == Ant.State.ROOFING).size(), 1)


func test_only_a_worker_to_spare_is_sent_and_the_one_furthest_from_any_trail():
	var idle := nest.ants.filter(func(one: Ant) -> bool: return Roof._is_idle(one, nest))
	assert_gt(idle.size(), 4)
	nest.forage_scent.lay(nest.granary, 40.0)
	for i in range(idle.size()):
		world.movement().place(idle[i], nest.terrain, nest.floor_below(nest.nursery if i == 3 else nest.granary))
	assert_same(Roof._spare_worker_for(nest.entrances[0], nest, 2), idle[3], "whoever is on a trail follows that sooner or later")
	for i in range(idle.size() - 2):
		idle[i].state = Ant.State.DIGGING
	assert_null(Roof._spare_worker_for(nest.entrances[0], nest, 2), "two have to be left over")


func test_leaves_that_lie_nearer_come_first():
	roof.builders = 1.0
	var place := entrance.place + Vector2(6.0, 2.0)
	surface.litter.leaves[floori(place.y) * int(surface.size.x) + floori(place.x)] = 1.0
	_wait(40.0)
	assert_eq(entrance.roof[0], Roof.Of.LEAF)


func test_you_bring_needles_from_the_pine():
	var needles := roof.nearest_needles(entrance.place, surface)
	assert_ne(needles, Vector2.INF)
	assert_true(roof.has_needles_at(needles, surface))
	_go_outside(needles)
	assert_eq(world.deed(), Handling.Deed.TAKE_NEEDLES)
	_press()
	assert_eq(ant.carried, Ant.Carried.NEEDLES)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_NEEDLES, "here there is no hill")
	ant.position = roof.place_of(entrance, 5) + Vector2(0.2, 0.0)
	assert_eq(world.deed(), Handling.Deed.LAY_ROOF)
	_press()
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	assert_eq(entrance.roof[5], Roof.Of.NEEDLES, "where you are")


func test_a_leaf_does_as_well():
	_go_outside(roof.place_of(entrance, 20))
	ant.carried = Ant.Carried.LEAF
	assert_eq(world.deed(), Handling.Deed.LAY_ROOF)
	_press()
	assert_eq(entrance.roof[20], Roof.Of.LEAF)
	ant.carried = Ant.Carried.STICK
	assert_ne(world.deed(), Handling.Deed.LAY_ROOF, "but no stick")


func test_leaves_last_a_season_and_needles_a_year():
	roof.lay(entrance, 0, Roof.Of.NEEDLES, surface)
	roof.lay(entrance, 1, Roof.Of.LEAF, surface)
	var season := world.daytime.length * world.seasons().days
	for i in range(floori(season / 2.0)):
		roof._let_rot(entrance, world)
	assert_almost_eq(entrance.roof_left[0], 0.875, 0.01)
	assert_almost_eq(entrance.roof_left[1], 0.5, 0.01)
	for i in range(floori(season * 0.6)):
		roof._let_rot(entrance, world)
	assert_eq(entrance.roof[1], Roof.Of.NOTHING)
	assert_eq(entrance.roof[0], Roof.Of.NEEDLES)


func test_it_keeps_the_rain_out():
	var without := _water_after_rain(false, false)
	var open := _water_after_rain(true, false)
	var covered := _water_after_rain(true, true)
	assert_gt(without, 1.0)
	assert_lt(open, without * 0.4)
	assert_eq(covered, 0.0)


# How much water is in the nest after a minute of rain, without a wall of earth around the hole.
func _water_after_rain(has_roof: bool, is_covered: bool) -> float:
	_build()
	surface.earth.heights.fill(0.0)
	if has_roof:
		_finish()
	entrance.lid = 1.0 if is_covered else 0.0
	for one in nest.ants:
		one.is_steered = true  # Nobody covers it, or uncovers it.
	world.weather().begin(world, world._rng)
	world.weather().left = 60.0
	_wait(50.0)
	return nest.terrain.water.count if nest.terrain.water != null else 0


func test_rain_washes_nothing_away_below_it():
	var place := roof.place_of(entrance, 16)
	surface.earth.pour(place, 0.5, surface.entrances)
	var had := surface.earth.height_at(place)
	_finish()
	surface.earth.wash(0.3, surface.entrances)
	assert_almost_eq(surface.earth.height_at(place), had, 0.02)
	assert_true(surface.earth.is_roofed(place))
	assert_false(surface.earth.is_roofed(entrance.place + Vector2(entrance.radius + 3.5, 0.0)))


func test_no_worm_digs_in_below_it_and_stones_lie_further_out():
	surface.earth.pour(roof.place_of(entrance, 30), 1.0, surface.entrances)
	_finish()
	assert_false(world.raids().is_loose(roof.place_of(entrance, 30), world))
	assert_gt(entrance.roof_reach, 0.9)
	assert_lt(entrance.roof_reach, entrance.heap_reach - entrance.radius, "and not onto the foot of the hill")


func test_at_night_a_worker_covers_the_hole_and_in_the_morning_it_is_open_again():
	_finish()
	_set_year(1.4)
	_wait(5.0)
	assert_eq(entrance.lid, 0.0, "by day it is open")
	_set_year(1.9)
	_wait(40.0)
	assert_eq(entrance.lid, 1.0)
	_set_year(2.3)
	_wait(40.0)
	assert_eq(entrance.lid, 0.0)


func test_whoever_comes_home_has_to_push_through():
	_finish()
	_set_year(1.9)
	_go_outside(entrance.place + Vector2(entrance.radius + 1.0, 0.0))
	entrance.lid = 1.0
	ant.bearing = PI
	var ticks := 0
	while ant.scene_id == SceneSim.SceneId.SURFACE and ticks < 100:
		world.tick(TickInput.new(Vector2.LEFT))
		ticks += 1
	assert_between(ticks, 20, 40, "a second longer than usual")
	assert_eq(ant.scene_id, SceneSim.SceneId.NEST)


func test_without_enough_of_it_the_hole_stays_open():
	for i in range(5):
		roof.lay(entrance, i, Roof.Of.NEEDLES, surface)
	_set_year(1.9)
	_wait(30.0)
	assert_eq(entrance.lid, 0.0)


func test_it_keeps_the_cold_out():
	_finish()
	entrance.lid = 1.0
	_set_year(3.4)
	_wait(2.0)
	assert_almost_eq(entrance.draught, 0.2, 0.01)
	entrance.lid = 0.0
	for one in nest.ants:
		one.is_steered = true
	_wait(2.0)
	assert_almost_eq(entrance.draught, 1.0 - 0.8 * 0.3, 0.01)


func test_larvae_right_below_grow_faster_while_the_sun_shines():
	_finish()
	_set_year(1.4)
	var high := Vector2(entrance.x, 4.0)
	assert_almost_eq(roof.warmth_at(high, world), 0.25, 0.01)
	assert_eq(roof.warmth_at(Vector2(entrance.x, 14.0), world), 0.0, "deep down it is as cool as ever")
	assert_eq(roof.warmth_at(Vector2(entrance.x + 12.0, 4.0), world), 0.0)
	_set_year(3.4)
	assert_almost_eq(roof.warmth_at(high, world), 0.0, 0.01, "in winter there is no sun")


func test_the_worm_tears_it_open():
	_finish()
	entrance.lid = 1.0
	world.raids().send(world, world._rng)
	var worm := world.raids().worm
	assert_not_null(worm)
	var had := Roof.cover(entrance)
	for i in range(120 * 20):
		world.tick(TickInput.new())
		if worm.head.scene_id == SceneSim.SceneId.NEST:
			break
	_wait(3.0)
	assert_eq(entrance.lid, 0.0)
	assert_lt(Roof.cover(entrance), had)


func test_you_choose_another_chamber_for_the_brood():
	# With one larva, as it was before v0.11. Since then it takes three, and not only below a roof: test_hoarding.gd.
	tuning.erase("hoarding")
	_build()
	var top: Digging.Chamber = nest.layout.chambers[0]
	for chamber in nest.layout.chambers:
		if chamber.floor_y < top.floor_y:
			top = chamber
	assert_gt(absf(top.floor_y - nest.nursery.y), 3.0)
	var larva: Colony.Larva = world.colony.larvae[0]
	world.movement().place(ant, nest.terrain, nest.floor_below(top.middle()))
	world.brood().take(ant, larva)
	assert_eq(world.deed(), Handling.Deed.PUT_DOWN_LARVA, "without a roof it is just one larva")
	_finish()
	assert_eq(world.deed(), Handling.Deed.FOUND_NURSERY)
	_press()
	assert_almost_eq(nest.nursery.y, top.floor_y, 1.2)
	assert_true(larva.is_at_home())
	assert_eq(ant.carried, Ant.Carried.NOTHING)
	_wait(90.0)
	for one in world.colony.larvae:
		assert_lt(absf(one.place.y - top.floor_y), 1.5, "the workers have brought the others")
	assert_almost_eq(nest.nursery.y, top.floor_y, 1.2, "and nobody moves them down again")
	var deep: Digging.Chamber = nest.layout.chambers[0]
	for chamber in nest.layout.chambers:
		if chamber.floor_y > deep.floor_y and not nest.terrain.is_solid(nest.terrain.cell_at(chamber.middle())):
			deep = chamber
	world.movement().place(ant, nest.terrain, nest.floor_below(deep.middle()))
	world.brood().take(ant, larva)
	assert_eq(world.deed(), Handling.Deed.FOUND_NURSERY, "but you can")
	_press()
	assert_false(nest.is_nursery_yours)


func test_a_colony_that_is_kept_keeps_its_roof():
	_finish()
	entrance.lid = 0.6
	var again := WorldState.give_back(WorldState.keep(world))
	assert_true(again.retune(tuning))
	assert_eq(Roof.cover(again.surface.entrances[0]), 1.0)
	assert_almost_eq(again.surface.entrances[0].lid, 0.6, 0.001)


func test_without_its_section_nobody_builds_any():
	tuning.erase("roof")
	_build()
	assert_false(roof.is_on)
	_wait(5.0)
	assert_eq(Roof.cover(entrance), 0.0)
	assert_eq(roof.keeps_out(entrance), 0.0)
