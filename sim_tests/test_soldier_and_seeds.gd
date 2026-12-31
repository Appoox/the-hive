extends GutTest
# The player's ant as a soldier (DESIGN.md §7.4), and seeds that lie buried in the ground (§4.7).

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"

var tuning: Dictionary
var world: World
var nest: NestSim
var ant: Ant
var soldier: Ant


func before_each():
	tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	# A start of its own: how many the game begins with may change.
	tuning["colony"].merge({"starting_ants": 8, "starting_soldiers": 2, "starting_food": 60}, true)
	tuning.erase("foods")  # Everybody lives on crumbs here.
	tuning["worm"]["first_arrival"] = 1e9
	tuning["foraging"]["scout_chance"] = 0.0
	tuning["colony"]["starting_food"] = 1000.0
	_build(JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)))


func _build(map: Dictionary) -> void:
	world = World.from_dict(map, tuning)
	nest = world.nest
	ant = world.find_ant(world.possessed_id)
	soldier = world.living_ants().filter(func(other: Ant) -> bool: return other.caste == Ant.Caste.SOLDIER)[0]


func _press() -> void:
	var press := TickInput.new()
	press.act = true
	world.tick(press)
	world.tick(TickInput.new())


func _go_on() -> void:
	var press := TickInput.new()
	press.go_on = true
	world.tick(press)
	world.tick(TickInput.new())


# The player's ant and a soldier side by side, where there is nothing else to do.
func _put_together() -> void:
	world.tick(TickInput.new())
	world.movement().place(ant, nest.terrain, Vector2(34.0, 5.3))
	world.movement().place(soldier, nest.terrain, Vector2(34.4, 5.3))
	soldier.rest_left = 100.0


# --- A soldier ---------------------------------------------------------------------------------

func test_the_player_goes_on_as_a_soldier_near_its_ant_and_back():
	_put_together()
	assert_eq(world.other_to_go_on_as(), soldier)
	_go_on()
	assert_eq(world.possessed_id, soldier.id)
	assert_true(soldier.is_steered)
	assert_false(ant.is_steered, "the other lives on by itself")
	assert_eq(world.other_to_go_on_as().id, nest.queen.ant_id, "the queen is the next")
	world.colony.is_queen_dead = true
	assert_eq(world.other_to_go_on_as(), ant)
	_go_on()
	assert_eq(world.possessed_id, ant.id)
	assert_false(soldier.is_steered)


func test_it_does_not_matter_what_else_there_is_to_do():
	# Soldiers are mostly with the larvae, where the other button takes up a larva.
	_put_together()
	world.colony.larvae[0].place = ant.position
	assert_eq(world.deed(), Handling.Deed.TAKE_LARVA)
	assert_eq(world.other_to_go_on_as(), soldier)


func test_not_with_something_in_its_jaws_and_not_from_afar():
	_put_together()
	ant.carried = Ant.Carried.FOOD
	assert_null(world.other_to_go_on_as())
	_go_on()
	assert_eq(world.possessed_id, ant.id, "and the button does nothing then")
	ant.carried = Ant.Carried.NOTHING
	world.movement().place(soldier, nest.terrain, Vector2(28.0, 5.3))
	assert_ne(world.other_to_go_on_as(), soldier)


func test_a_soldier_carries_nothing_and_does_not_dig():
	_put_together()
	_go_on()
	nest.loose_crumbs.append(soldier.position)
	ant.position += Vector2(5.0, 0.0)
	world.movement().place(ant, nest.terrain, Vector2(28.5, 5.3))
	assert_eq(world.deed(), Handling.Deed.NONE)
	var dig := TickInput.new()
	dig.dig = true
	dig.strokes = 3
	var opened := nest.terrain.changes()
	for i in range(60):
		world.tick(dig)
	assert_eq(nest.terrain.changes(), opened)


func test_it_bites_while_the_button_is_held_and_only_then():
	_put_together()
	_go_on()
	world.raids().visits = 0
	var send := TickInput.new()
	send.send_worm = true
	world.tick(send)
	var worm := world.raids().worm
	worm.entrance_id = 0
	world.raids()._go_in(world, nest.entrances[0])
	for i in range(20 * 8):
		world.tick(TickInput.new())
	world.movement().place(soldier, nest.terrain, worm.mouth())
	for other: Ant in world.living_ants():
		if other != soldier:
			other.is_biting = false
			if other.caste == Ant.Caste.SOLDIER:
				world._die(other)
	assert_eq(world.deed(), Handling.Deed.BITE)
	var health := worm.health
	world.tick(TickInput.new())
	assert_eq(worm.health, health)
	var bite := TickInput.new()
	bite.act = true
	for i in range(10):
		world.movement().place(soldier, nest.terrain, worm.mouth())
		world.tick(bite)
	assert_almost_eq(worm.health, health - float(tuning["combat"]["soldier_damage_per_second"]) * 0.45, 0.3)


func test_when_only_soldiers_are_left_the_player_goes_on_as_one():
	world.tick(TickInput.new())
	for other: Ant in world.living_ants():
		if other.caste == Ant.Caste.WORKER and other != ant:
			world._die(other)
	world._die(ant)
	assert_eq(world.find_ant(world.possessed_id).caste, Ant.Caste.SOLDIER)


# --- Seeds ----------------------------------------------------------------------------------------

func test_every_nest_has_some_and_deeper_ones_are_larger():
	var shallow := 0.0
	var deep := 0.0
	for number in range(40):
		var map := NestPlan.draw_up(number, false, tuning["nest_plan"])
		assert_between(map["seeds"].size(), 2, 5)
		for find: Dictionary in map["seeds"]:
			if float(find["place"][1]) < 12.0:
				shallow = maxf(shallow, find["crumbs"])
			elif float(find["place"][1]) > 24.0:
				deep = maxf(deep, find["crumbs"])
	assert_gt(deep, shallow + 5.0)


func test_whoever_digs_them_up_finds_food():
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	map["seeds"] = [{"place": [34.0, 7.2], "crumbs": 4}]
	_build(map)
	assert_eq(nest.buried.size(), 1)
	for i in range(40):
		world.tick(TickInput.away())
	assert_eq(nest.buried.size(), 1, "nobody gets at them so far")
	nest.terrain.hollow_out(Vector2(34.0, 6.0), 1.05)
	for i in range(3):
		world.tick(TickInput.away())
	assert_eq(nest.buried.size(), 0)
	var find := nest.remains[0]
	assert_eq(find.of, Remains.Of.SEEDS)
	for i in range(20 * 90):
		world.tick(TickInput.away())
		if find.crumbs == 0:
			break
	assert_eq(find.crumbs, 0, "the others carry them to the store")


func test_they_are_kept():
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	map["seeds"] = [{"place": [34.0, 7.2], "crumbs": 4}]
	_build(map)
	var again := WorldState.give_back(WorldState.keep(world))
	assert_eq(again.nest.buried[0].crumbs, 4)
	assert_eq(again.nest.buried[0].left_for, INF)
