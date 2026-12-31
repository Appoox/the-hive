extends GutTest
# How many soldiers there are, and what they do when workers are scarce (DESIGN.md §7.2, §15.12). Decided on 31 December 2026: "Both, as in nature".

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim


# A quiet colony with so many workers and soldiers, without rain, worms or anybody else.
func _build(workers: int, soldiers: int, changes := {}) -> void:
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": workers + soldiers, "starting_soldiers": soldiers, "starting_larvae": 0, "starting_food": 500}, true)
	tuning["worm"]["first_arrival"] = 1e9
	tuning["thieves"] = {}
	tuning["weather"]["rain_every"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["nestwork"]["dig_chance"] = 0.0
	for section: String in changes:
		tuning[section].merge(changes[section], true)
	world = World.from_dict(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)), tuning)
	nest = world.nest


func _wait(seconds: float) -> void:
	for i in range(roundi(seconds * 20)):
		world.tick(TickInput.new())


func _of(caste: Ant.Caste) -> Array[Ant]:
	return world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == caste)


# Nobody but these is left.
func _keep(count: int, caste: Ant.Caste) -> void:
	var all := _of(caste)
	# The player's ant goes last.
	all.sort_custom(func(a: Ant, b: Ant) -> bool: return a.id == world.possessed_id or (b.id != world.possessed_id and a.id < b.id))
	for ant: Ant in all.slice(count):
		world.scenes[ant.scene_id].ants.erase(ant)


# --- How many are born ------------------------------------------------------------------------------

func test_the_more_soldiers_there_are_the_fewer_larvae_become_one():
	_build(10, 0)
	var colony := world.colony
	var shares: Array[float] = []
	for per_worker: float in [0.0, 0.25, 0.3, 0.375, 0.45, 0.5, 0.9]:
		colony.soldiers_per_worker = per_worker
		shares.append(colony.soldier_share())
	assert_almost_eq(shares[0], 0.2, 1e-6)
	assert_almost_eq(shares[1], 0.2, 1e-6, "with one for four workers it is as it was")
	assert_almost_eq(shares[3], 0.1, 1e-6, "half as many in the middle")
	assert_eq(shares[5], 0.0, "and with one for two workers none")
	assert_eq(shares[6], 0.0)
	for i in range(1, shares.size()):
		assert_lte(shares[i], shares[i - 1] + 1e-6)


func test_however_much_alarm_there_was_never_more_than_one_for_two_workers():
	_build(8, 0)
	var colony := world.colony
	var rng := Rng.new(5)
	var ants: Array[Ant] = []
	for i in range(8):
		ants.append(colony.new_ant(i, Ant.Caste.WORKER, rng))
	for i in range(300):
		colony.alert = 1e6
		colony.count_castes(ants)
		ants.append(colony.new_ant(8 + i, colony.next_caste(rng), rng))
		var soldiers := ants.filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER).size()
		assert_lte(soldiers, ceili((ants.size() - soldiers) * 0.5) + 1)
	assert_between(colony.soldiers_per_worker, 0.3, 0.42, "with the most alarm there can be it is about three for eight")


func test_without_the_limit_it_is_as_it_was():
	_build(4, 4, {"colony": {"soldiers_per_worker_most": 0.0}})
	world.colony.count_castes(world.living_ants())
	assert_eq(world.colony.soldiers_per_worker, 1.0)
	assert_almost_eq(world.colony.soldier_share(), 0.2, 1e-6)


# --- What they do when workers are scarce -----------------------------------------------------------

func test_they_help_out_when_there_are_fewer_workers_than_soldiers():
	_build(6, 4)
	_wait(1.1)
	assert_false(world.colony.do_soldiers_help)
	_keep(4, Ant.Caste.WORKER)
	_wait(1.1)
	assert_false(world.colony.do_soldiers_help, "as many as soldiers are enough")
	_keep(3, Ant.Caste.WORKER)
	_wait(1.1)
	assert_true(world.colony.do_soldiers_help)
	assert_true(_of(Ant.Caste.SOLDIER).all(func(ant: Ant) -> bool: return ant.helps_out and ant.forages() and ant.nurses()))
	assert_true(_of(Ant.Caste.WORKER).all(func(ant: Ant) -> bool: return not ant.helps_out))
	world._add_colony_ant(Ant.Caste.WORKER, nest.granary)
	_wait(1.1)
	assert_true(world.colony.do_soldiers_help, "it does not change to and fro")
	world._add_colony_ant(Ant.Caste.WORKER, nest.granary)
	_wait(1.1)
	assert_false(world.colony.do_soldiers_help)
	assert_false(_of(Ant.Caste.SOLDIER).any(func(ant: Ant) -> bool: return ant.helps_out or ant.forages()))


func test_they_bring_home_food():
	_build(1, 5, {"foraging": {"scout_chance": 1.0}, "colony": {"starting_food": 200}})
	var was_out := false
	var carried := false
	for i in range(20 * 240):
		world.tick(TickInput.new())
		for ant in _of(Ant.Caste.SOLDIER):
			was_out = was_out or (ant.scene_id == SceneSim.SceneId.SURFACE and ant.state == Ant.State.FORAGING)
			carried = carried or (ant.scene_id == SceneSim.SceneId.NEST and (ant.has_food() or ant.has_brought))
		if carried:
			break
	assert_true(was_out)
	assert_true(carried)


func test_they_go_home_when_there_are_enough_workers_again():
	_build(1, 3)
	_wait(1.1)
	var soldier := _of(Ant.Caste.SOLDIER)[0]
	soldier.state = Ant.State.FORAGING
	soldier.entrance_id = nest.entrances[0].id
	world.go_out(soldier)
	_wait(2.0)
	assert_eq(soldier.state, Ant.State.FORAGING)
	for i in range(4):
		world._add_colony_ant(Ant.Caste.WORKER, nest.granary)
	_wait(1.1)
	assert_eq(soldier.state, Ant.State.RETURNING)
	_wait(20.0)
	assert_eq(soldier.scene_id, SceneSim.SceneId.NEST)


func test_they_feed_the_brood():
	_build(1, 4)
	_keep(1, Ant.Caste.WORKER)
	world.find_ant(world.possessed_id).reserve = 1e6
	var three: Array[Colony.Larva] = []
	for i in range(3):
		var larva := world.colony.add_larva()
		larva.place = Brood.birth_place(nest)
		world.colony.give_growth(larva, 0.4)
		three.append(larva)
	var nurses: Dictionary[int, bool] = {}
	for i in range(20 * 60):
		world.tick(TickInput.new())
		for ant in nest.ants:
			if ant.state == Ant.State.NURSING and ant.caste == Ant.Caste.SOLDIER:
				nurses[ant.id] = true
	assert_false(nurses.is_empty())
	for larva in three:
		assert_lt(larva.hunger, 15.0, "none goes without for long: %.0f s" % larva.hunger)
		assert_gt(world.colony.growth_share(larva), 0.45)


func test_they_clear_dirt_away_that_shuts_them_in():
	_build(1, 5)
	nest.put_dirt(Vector2(30.1, 11.5), 300)
	_wait(1.5)
	for ant in _of(Ant.Caste.SOLDIER):
		world.movement().place(ant, nest.terrain, nest.nursery)
		assert_true(ant.helps_out)
	# The only worker is on the other side of it, and has nothing to do with that.
	for ant in _of(Ant.Caste.WORKER):
		world.surface.ants.erase(ant)
		nest.ants.erase(ant)
	_wait(0.2)
	assert_true(_of(Ant.Caste.SOLDIER).all(func(ant: Ant) -> bool: return nest.is_cut_off(ant)))
	_wait(60.0)
	assert_eq(nest.dirt_area(), 0.0)
	assert_false(_of(Ant.Caste.SOLDIER).any(func(ant: Ant) -> bool: return ant.scene_id == nest.id and nest.is_cut_off(ant)))


func test_when_there_is_danger_they_let_go_of_everything_but_a_larva():
	_build(1, 4)
	_wait(1.1)
	var soldiers := _of(Ant.Caste.SOLDIER)
	var with_crumb := soldiers[0]
	with_crumb.carried = Ant.Carried.FOOD
	with_crumb.state = Ant.State.RETURNING
	var with_larva := soldiers[1]
	var larva := world.colony.add_larva()
	larva.place = with_larva.position
	world.brood().take(with_larva, larva)
	with_larva.state = Ant.State.CARRYING_BROOD
	for ant: Ant in [with_crumb, with_larva]:
		world.movement().place(ant, nest.terrain, nest.granary)
	nest.alarm_scent.lay(NestSim.nose_of(with_crumb), 1e3)
	_wait(0.2)
	assert_eq(with_crumb.state, Ant.State.ATTACKING)
	assert_eq(with_crumb.carried, Ant.Carried.NOTHING)
	assert_eq(nest.loose_crumbs.size(), 1, "it lies where it has dropped it")
	assert_eq(with_larva.state, Ant.State.CARRYING_BROOD)
	assert_eq(with_larva.larva, larva)


func test_yours_can_take_food_then_too():
	_build(3, 2)
	_wait(1.1)
	var soldier := _of(Ant.Caste.SOLDIER)[0]
	world.go_on_as(soldier)
	world.movement().place(soldier, nest.terrain, nest.floor_below(nest.granary) - Vector2(0.0, 0.2))
	_wait(0.1)
	assert_ne(world.deed(), Handling.Deed.TAKE_FOOD, "as long as there are workers enough it does not")
	_keep(1, Ant.Caste.WORKER)
	_wait(1.1)
	assert_eq(world.deed(), Handling.Deed.TAKE_FOOD)
	var input := TickInput.new()
	input.act = true
	world.tick(input)
	assert_eq(soldier.carried, Ant.Carried.FOOD)
	for i in range(3):
		world._add_colony_ant(Ant.Caste.WORKER, nest.nursery)
	_wait(1.1)
	assert_false(soldier.helps_out)
	assert_eq(world.deed(), Handling.Deed.STORE_FOOD, "and it can still put it down")


func test_a_colony_with_hardly_any_workers_lives_on():
	# In v0.11.5 one of eight test colonies had fifteen soldiers and three workers in the end, and starved.
	_build(3, 12, {"foraging": {"scout_chance": 0.06}, "colony": {"starting_food": 150}})
	_wait(600.0)
	var alive := world.living_ants().size()
	assert_gte(alive, 8, "%d are left" % alive)
	assert_gt(_of(Ant.Caste.WORKER).size(), 3)
