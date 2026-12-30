extends GutTest
# What becomes of tunnels that a worm has dug (DESIGN.md §4.6, §9). "Once a tunnel has been dug by a worm, other workers don't allow me to close it" (30 December 2026): whatever the player closes of them stays closed.

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# Where the worm has come in: its tunnel leads from here down into the top chamber, which is to the right of the shaft with its floor at y = 5.4, and nowhere else.
const HOLE_X := 36.5
const INTO_CHAMBER := Vector2(35.0, 4.6)

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 1e4}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	tuning["weather"]["rain_every"] = 1e9
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)


# Digs as a worm does, from one place to another. Returns the entrance that it has made, if it has come from the top.
func _worm_digs(from: Vector2, to: Vector2) -> Entrance:
	var worm := Worm.new(1, 100.0, 1.0)
	world.raids().worm = worm
	var had := nest.entrances.size()
	for i in range(ceili(from.distance_to(to) / Raids.BITE_EVERY) + 1):
		worm.head.position = from.move_toward(to, i * Raids.BITE_EVERY)
		world.raids()._bite_ground(world)
	world.raids().worm = null
	_wait(1.0)
	return nest.entrances[-1] if nest.entrances.size() > had else null


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


# Puts the player's ant onto the wall that is nearest to a place, facing up the tunnel or down it, and holds the button.
func _close_from(at: Vector2, faces_up: bool, seconds := 1.2) -> void:
	world.movement().place(ant, nest.terrain, at)
	var along := Vector2(-ant.normal.y, ant.normal.x)
	ant.facing_sign = 1 if (along.y < 0.0) == faces_up else -1
	assert_eq(world.deed(), Handling.Deed.CLOSE_TUNNEL)
	for i in range(roundi(seconds * 20)):
		var input := TickInput.new()
		input.act = true
		world.tick(input)


func _is_open(entrance: Entrance) -> bool:
	return Closing.is_joined(Closing.joined_to_brood(nest), Closing.hole_of(entrance), nest)


func test_one_that_a_worm_has_dug_stays_closed():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	assert_true(hole.is_worms and hole.made_by_worm)
	assert_true(_is_open(hole))
	_close_from(Vector2(35.6, 4.0), false)
	_wait(90.0)
	assert_false(_is_open(hole), "nobody has opened it")
	assert_true(nest.plugs.is_empty(), "and nobody is waiting to")
	assert_true(_is_open(nest.entrances[0]))


func test_one_of_your_own_is_opened_again():
	# Just such a tunnel, but nobody has noted a worm there.
	var hole := _worm_digs(Vector2(44.0, 0.0), Vector2(44.0, 9.0))
	_worm_digs(Vector2(44.0, 9.0), Vector2(30.5, 9.2))
	nest.worms_bites.clear()
	hole.is_worms = false
	hole.made_by_worm = false
	_close_from(Vector2(42.0, 9.6), true)
	assert_eq(nest.plugs.size(), 1)
	_wait(60.0)
	assert_true(_is_open(hole))
	assert_false(hole.is_fallen_in)


func test_its_hole_falls_in_and_whoever_is_out_goes_home_by_another():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	var outside := nest.ants[1]
	outside.entrance_id = hole.id
	outside.state = Ant.State.FORAGING
	world.go_out(outside)
	outside.carried = Ant.Carried.FOOD
	assert_eq(world.surface.nearest_entrance(hole.place), hole)
	_close_from(Vector2(35.6, 4.0), false)
	_wait(1.0)
	assert_true(hole.is_fallen_in)
	assert_false(hole.is_falling_in, "the earth has come down")
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(Vector2(HOLE_X, 1.5))))
	assert_eq(world.surface.nearest_entrance(hole.place), nest.entrances[0])
	assert_eq(outside.entrance_id, 0)
	assert_eq(outside.state, Ant.State.RETURNING)


func test_whoever_is_in_the_shaft_comes_out_first():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	var some: Array[Ant] = [nest.ants[1], nest.ants[2], nest.ants[3]]
	some[0].state = Ant.State.IDLE
	some[1].state = Ant.State.RETURNING
	some[1].carried = Ant.Carried.FOOD
	some[2].state = Ant.State.PAVING  # She has work to do elsewhere, and no way there.
	some[2].entrance_id = 0
	some[2].work_left = 1000.0
	_close_from(Vector2(35.6, 4.0), false, 1.05)
	for i in range(3):
		world.movement().place(some[i], nest.terrain, Vector2(HOLE_X, 1.4 + 0.3 * i))
	_wait(0.6)
	assert_true(hole.is_fallen_in, "nobody goes in there any more")
	assert_true(hole.is_falling_in, "but it is still open for those that are in there")
	_wait(8.0)
	assert_false(hole.is_falling_in)
	for one in some:
		assert_eq(one.entrance_id, 0)
		if one.scene_id == nest.id:
			assert_true(Closing.is_joined(Closing.joined_to_brood(nest), NestSim.nose_of(one), nest), "nobody is shut in")


# Right after a raid those come home that have brought larvae to safety outside, many of them by the hole of the worm.
func test_whoever_has_a_larva_brings_it_round_by_another_entrance():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	var bearer := nest.ants[1]
	var larva: Colony.Larva = world.colony.larvae[0]
	_close_from(Vector2(35.6, 4.0), false, 1.05)
	bearer.state = Ant.State.CARRYING_BROOD
	world.brood().take(bearer, larva)
	world.movement().place(bearer, nest.terrain, Vector2(HOLE_X, 1.6))
	_wait(0.6)
	assert_true(hole.is_fallen_in, "one larva in the shaft is no reason to open it")
	var was_outside := false
	for i in range(20 * 60):
		world.tick(TickInput.new())
		was_outside = was_outside or bearer.scene_id == world.surface.id
		if larva.bed >= 0:
			break
	assert_true(was_outside)
	assert_gte(larva.bed, 0, "it is in its bed again")
	assert_true(Brood.is_in_nursery(larva.place, nest))
	assert_false(_is_open(hole))


func test_yours_may_stand_in_it_for_as_long_as_you_like():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	_close_from(Vector2(36.3, 0.8), true)
	assert_lt(ant.position.y, 1.5)
	_wait(20.0)
	assert_true(hole.is_falling_in)
	assert_false(nest.terrain.is_solid(nest.terrain.cell_at(ant.position + ant.normal * 0.2)))
	# And then it goes out by it, as one does that closes the tunnel behind itself.
	for i in range(200):
		if ant.scene_id == world.surface.id:
			break
		world.tick(TickInput.new(Vector2.UP))
	assert_eq(ant.scene_id, world.surface.id)
	_wait(1.0)
	assert_false(hole.is_falling_in, "now the earth has come down")
	assert_true(nest.terrain.is_solid(nest.terrain.cell_at(Vector2(HOLE_X, 1.2))))
	assert_eq(ant.entrance_id, 0, "and home is where the other entrance is")
	# Over the hollow it just walks on.
	ant.position = hole.place + Vector2(0.0, 1.0)
	for i in range(40):
		world.tick(TickInput.new(Vector2.UP))
	assert_eq(ant.scene_id, world.surface.id)


func test_right_below_its_hole_one_can_close_it_too():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	world.movement().place(ant, nest.terrain, Vector2(35.9, 2.7))
	for faces: int in [1, -1]:
		ant.facing_sign = faces
		var plug := world.closing().plug_behind(ant, world)
		if plug != null and plug.middle.y < ant.position.y:
			assert_lt(plug.middle.y, Closing.BELOW_TOP + world.closing().plug_radius)
			_close_from(ant.position, false)
			_wait(1.0)
			assert_false(_is_open(hole))
			return
	fail_test("the button does not offer it")


func test_an_entrance_of_your_own_still_never_closes():
	world.movement().place(ant, nest.terrain, Vector2(28.4, 2.7))
	for faces: int in [1, -1]:
		ant.facing_sign = faces
		var plug := world.closing().plug_behind(ant, world)
		assert_true(plug == null or plug.middle.y >= Closing.BELOW_TOP + world.closing().plug_radius)


func test_they_open_it_if_they_need_what_is_behind_it():
	# The worm has dug down beside the shaft, and the player closes that. But the queen sits in a hollow that nothing else leads to.
	_worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	_worm_digs(Vector2(36.8, 5.0), Vector2(42.0, 7.0))
	for i in range(8):
		nest.terrain.clear_spoil(nest.terrain.apply_bite(Vector2(42.0 + i * 0.4, 7.0), 0.8, INF))
	_wait(1.0)
	var before := Closing.joined_to_brood(nest)
	assert_true(Closing.is_joined(before, Vector2(43.5, 7.0), nest))
	var plug := Closing.Plug.new(Vector2(39.4, 6.0), Vector2(5.2, 2.0).normalized(), world.closing().plug_radius, 1.0)
	plug.is_fresh = true
	world.closing().close(plug, world)
	var after := Closing.joined_to_brood(nest, plug)
	assert_false(Closing.is_joined(after, Vector2(43.5, 7.0), nest))
	assert_false(world.closing()._is_needed(before, after, world), "nobody needs an empty hollow")
	var larva: Colony.Larva = world.colony.larvae[0]
	var bed := larva.place
	larva.place = Vector2(43.5, 7.0)
	assert_true(world.closing()._is_needed(before, after, world), "a larva")
	larva.place = bed
	var place := nest.queen.place
	nest.queen.place = Vector2(43.5, 7.0)
	assert_true(world.closing()._is_needed(before, after, world), "the queen")
	nest.queen.place = place
	nest.stores.append(NestSim.Store.new(Vector2(43.5, 7.0)))
	nest.stores[-1].food = 10.0
	assert_true(world.closing()._is_needed(before, after, world), "food")
	nest.stores.pop_back()
	world.movement().place(nest.ants[2], nest.terrain, Vector2(43.5, 7.6))
	assert_true(world.closing()._is_needed(before, after, world), "or somebody who is shut in there")
	world.closing()._decide(plug, world)
	assert_true(plug in nest.plugs, "so that is a closed tunnel like any other, and somebody opens it")


func test_the_last_way_out_is_opened_again():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	nest.cave_in(nest.entrances[0], true)
	_wait(1.0)
	assert_false(_is_open(nest.entrances[0]))
	_close_from(Vector2(35.6, 4.0), false)
	_wait(90.0)
	assert_true(_is_open(hole))
	assert_false(hole.is_fallen_in)


func test_while_there_is_a_worm_it_can_still_dig_through():
	_worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	var worm := Worm.new(2, 100.0, 1.0)
	worm.head.scene_id = nest.id
	world.movement().place(worm.head, nest.terrain, Vector2(28.4, 3.0))
	worm.state = Worm.State.LEAVING
	world.raids().worm = worm
	world.movement().place(ant, nest.terrain, Vector2(35.6, 4.0))
	var plug: Closing.Plug = null
	for faces: int in [1, -1]:
		ant.facing_sign = faces
		plug = world.closing().plug_behind(ant, world) if plug == null else plug
	plug.is_fresh = true
	world.closing().close(plug, world)
	for i in range(4):
		world.closing()._until_look = 0.0
		world.closing().update(world, 0.05)
	assert_true(plug in nest.plugs)
	assert_true(plug.is_fresh, "it is decided when all is quiet")
	world.raids().worm = null
	nest.is_alarmed = false
	world.closing()._until_look = 0.0
	world.closing().update(world, 0.05)
	assert_false(plug in nest.plugs)


func test_a_hollow_that_is_left_is_no_room_for_anybody():
	# Straight down beside everything, a long one, that is closed at its lower end.
	var hole := _worm_digs(Vector2(44.0, 0.0), Vector2(44.0, 9.0))
	_worm_digs(Vector2(44.0, 9.0), Vector2(30.5, 9.2))
	assert_true(_is_open(hole))
	var room := nest.open_area()
	_close_from(Vector2(42.0, 9.6), true)
	_wait(3.0)
	assert_true(hole.is_fallen_in)
	assert_eq(nest.pockets.size(), 1)
	assert_lt(nest.open_area(), room - 8.0)


func test_a_colony_from_before_knows_it_by_when_the_hole_was_dug():
	world.chronicle.worms_at.append(100)
	world.chronicle.worms_ended.append(Chronicle.Visit.LEFT)
	world.chronicle.seconds = 150.0
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	world.chronicle.seconds = 900.0
	for y in range(0, 12):
		var opened := nest.terrain.apply_bite(Vector2(44.0, y * 0.4), 0.7, INF)
		nest.chronicle.note_bite(opened, nest.terrain.width)
	_wait(1.0)
	assert_eq(nest.entrances.size(), 3)
	# With a wall of earth around it, it was an entrance like any other.
	hole.is_worms = false
	hole.made_by_worm = false
	nest.worms_bites.clear()
	nest.notes_worms = false
	var again := WorldState.give_back(WorldState.keep(world))
	assert_true(again.nest.notes_worms)
	assert_eq(again.nest.entrances.map(func(entrance: Entrance) -> bool: return entrance.made_by_worm), [false, true, false])


func test_what_a_worm_comes_through_is_not_its_own():
	# Straight down through the top chamber: only the ground above it and below it counts.
	_worm_digs(Vector2(34.0, 0.0), Vector2(34.0, 8.0))
	assert_gt(nest.worms_bites.size(), 6)
	for bite in nest.worms_bites:
		assert_false(bite.y > 4.4 and bite.y < 5.2, "in the middle of the chamber")


# --- When a hole falls in ---------------------------------------------------------------------------------

# In three of sixteen nests nobody got out any more when the hole of a worm fell in after some rains, because its tunnel ran into the shaft right below the top.
func test_the_shaft_that_a_worms_tunnel_runs_into_stays_open():
	var hole := _worm_digs(Vector2(25.6, 0.0), Vector2(28.4, 3.0))
	assert_not_null(hole)
	assert_true(_is_open(hole))
	assert_true(world.let_hole_fall_in(hole))
	assert_true(hole.is_fallen_in)
	assert_false(_is_open(hole))
	assert_true(_is_open(nest.entrances[0]), "the way out")


func test_if_they_are_one_from_the_top_it_does_not_fall_in():
	var hole := _worm_digs(Vector2(26.9, 0.0), Vector2(28.0, 1.2))
	if hole == null:
		pass_test("it is just the same opening")
		return
	assert_false(world.let_hole_fall_in(hole))
	assert_false(hole.is_fallen_in)
	assert_true(_is_open(nest.entrances[0]))


# Three loads of earth in one place (Walling) close it for good as well, whoever has dug it. Until then ants went on going in by the hole and stood there.
func test_a_hole_above_what_has_been_filled_up_falls_in_too():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	hole.is_worms = false
	hole.made_by_worm = false
	nest.worms_bites.clear()
	for i in range(3):
		world.movement().place(ant, nest.terrain, Vector2(35.9, 2.7))
		ant.carried = Ant.Carried.SPOIL
		ant.load_cells = 200
		world.walling().put_down(ant, world)
	world.movement().place(ant, nest.terrain, nest.floor_below(nest.nursery))
	_wait(3.0)
	assert_false(_is_open(hole))
	assert_true(hole.is_fallen_in)
	assert_true(_is_open(nest.entrances[0]))


func test_it_is_kept():
	var hole := _worm_digs(Vector2(HOLE_X, 0.0), INTO_CHAMBER)
	_close_from(Vector2(36.3, 0.8), true, 1.05)
	_wait(1.0)
	assert_true(hole.is_falling_in)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.worms_bites, nest.worms_bites)
	assert_true(again.nest.entrances[1].is_falling_in)
	assert_true(again.nest.entrances[1].made_by_worm)
