# sim/founding.gd
# A young queen on her own (DESIGN.md §8.7), on land where nobody lives yet: from when she gets there (Kin) until her first worker comes out of its pupa.
#
# She lands, throws off her wings and breaks the ground open, while workers of other colonies hunt her. Below she digs a chamber and closes the shaft behind
# her. Then she lays eggs, and feeds the larvae from her own body. There is nothing else to eat for minutes: what she gives to one of them the others do not
# get. When the first worker is there the player goes on as that one, and it is a nest like any other from then on (World.settle).
class_name Founding
extends RefCounted

# The keys this class reads from the "founding" section of data/tuning.json: those that must be above 0, those that may be 0 too, and those that are whole
# numbers.
const ABOVE_ZERO: Array[String] = ["breaks_in", "stranger_pace", "queen_body", "first_eggs_take", "first_meals", "meal_keeps", "goes_without", "first_pupae_take"]
const ZERO_OR_MORE: Array[String] = ["rich_softer", "hunters", "hunters_after", "hunters_bite", "settled_width", "settled_food", "settled_meat", "settled_brood", "settled_garden", "settled_tufts"]
const WHOLE: Array[String] = ["hunters", "queen_body", "first_meals", "settled_brood", "settled_tufts"]
# STRANGERS come from so far away, in tiles, between these. They see her from so far, and go to where they saw her last when they do not. They bite when they
# are so close. When she is below the ground they stand about for so many seconds and go away.
const HUNTERS_FROM := Vector2(14.0, 18.0)
const HUNTERS_SEE := 10.0
const BITES_WITHIN := 0.85
const GIVES_UP_AFTER := 9.0
const IS_FAR_AWAY := 26.0
# Her nest needs so much room around it: from stones, twigs, trees and puddles, and from the edge of the land, in tiles.
const FROM_THINGS := 1.7
const FROM_EDGE := Vector2(9.0, 6.0)
# And from the holes of a colony that lives on this land already: near them she would not live for long.
const FROM_OTHERS := 28.0
# If she goes on with the button so close to where the ground is loose already it is the same hole, in tiles.
const SAME_HOLE := 1.0
# The hole that she breaks open: how deep it is at first, half its width, and in what steps it is dug, in tiles.
const FIRST_HOLE := 2.1
const HOLE_RADIUS := 0.62
const HOLE_STEP := 0.3
# She can close the shaft from wherever she is below it: at this depth at first, and in such steps further down, but at least so far above her, in tiles.
const CLOSES_FROM := 1.4
const CLOSES_STEP := 0.25
const CLOSES_ABOVE := 0.9
# She lays once her chamber has so much floor, in tiles. Eggs lie so far apart, no more than so many of them.
const FLOOR_TO_LAY := 3.2
const EGGS_APART := 0.45
const MOST_EGGS := 12
# A larva takes something when what she has given it last is down to this share. And she feeds the one that is this close to her, in tiles.
const HUNGRY_FROM := 0.4
const FEEDS_WITHIN := 1.1
# So many meals a larva is worth that has died.
const MEAL_OF_DEAD := 1.0
# When she has nothing left and there is no brood any more she lives for so many seconds.
const LIVES_ON_FOR := 25.0
# How large and how strong the first workers are: one that has gone hungry all the time as a larva, as a share of one that never has.
const SMALLEST := 0.72
# As a queen among her workers she is as well fed as she has something left, but no worse than this, as a share. And she has an egg left for so many meals.
const STARTS_AT_LEAST := 0.45
# So deep below its floor the chamber is filled in when it is made level, in tiles.
const LEVELS := 1.6
const MEALS_PER_EGG := 4.0

var hunters := 0
var hunters_after := 0.0
var hunters_bite := 0.0
var stranger_pace := 1.0
var breaks_in := 1.0
var rich_softer := 0.0
var queen_body := 1
var first_eggs_take := 1.0
var first_meals := 1
var meal_keeps := 1.0
var goes_without := 1.0
var first_pupae_take := 1.0
var settled_width := 0.0
var settled_food := 0.0
var settled_meat := 0.0
var settled_brood := 0

# So much wider is the chamber if there is a garden in it as well, in tiles, and so many tufts there are then.
var settled_garden := 0.0
var settled_tufts := 0
# Whether she still has the bit of fungus that she has brought along in her mouth, as young queens of leaf-cutters do (Garden).
var has_bit := false

# The young queen: her id, how much she still has to give, in meals, and how much more she can take from the strangers, from 1 to 0.
var queen_id := -1
var body_left := 0.0
var health := 1.0
# Where her wings lie since she has thrown them off, and which way they point (z), or Vector3.INF. And how far she has got with breaking the ground, from 0
# to 1, and where that is.
var wings_at := Vector3.INF
var broken := 0.0
var broken_at := Vector2.INF
var is_open := false
# How long she has been on the ground, in seconds, and where strangers have seen her last. How long they have been looking for her in vain.
var on_ground_for := 0.0
var seen_at := Vector2.INF
var looked_for := 0.0
var _have_come := false
var _starves_for := 0.0
# How long after her first worker is there the first worm comes, in seconds.
var worm_in := 0.0


# Reads and checks the "founding" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(founding_tuning: Dictionary) -> Founding:
	if not is_tuning_valid(founding_tuning) or founding_tuning.is_empty():
		return null
	var founding := Founding.new()
	founding.retune(founding_tuning)
	founding.body_left = founding.queen_body
	return founding


static func is_tuning_valid(founding_tuning: Dictionary) -> bool:
	return founding_tuning.is_empty() or TuningCheck.passes("Founding", founding_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


# Takes new values between ticks.
func retune(founding_tuning: Dictionary) -> void:
	if founding_tuning.is_empty():
		return
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		set(key, float(founding_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	var queen := world.find_ant(queen_id)
	if queen == null:
		return
	queen.reserve = queen.full_reserve  # She lives on her own body, and how much of that is left is counted in meals.
	if queen.scene_id == world.nest.id:
		on_ground_for = 0.0
		_sweep(world)
		_raise(queen, world, dt)
	elif queen.altitude <= 0.0:
		on_ground_for += dt
	_hunt(queen, world, dt, rng)


func is_shut_in(queen: Ant, world: World) -> bool:
	return queen.scene_id == world.nest.id and queen.is_on_surface() and not world.nest.plugs.is_empty() \
		and world.nest.distance_to(world.nest.entrances[0], queen) == INF


# What the button does for her on her own land.
func deed_for(queen: Ant, world: World) -> Handling.Deed:
	if queen.scene_id == world.surface.id:
		if is_open or not has_room_for_nest(queen.position, world.surface):
			return Handling.Deed.NONE  # She has a nest already, or it is no good place for one.
		return Handling.Deed.BREAK_GROUND if queen.is_wingless else Handling.Deed.SHED_WINGS
	if not is_shut_in(queen, world):
		return Handling.Deed.CLOSE_TUNNEL if plug_above(queen, world) != null else Handling.Deed.NONE
	if has_bit:
		return Handling.Deed.PLANT_FUNGUS if floor_length(queen, world) >= FLOOR_TO_LAY and not queen.is_on_its_way() else Handling.Deed.NONE
	if hungry_larva_near(queen, world) != null:
		return Handling.Deed.FEED_LARVAE if body_left >= 1.0 else Handling.Deed.NONE
	return Handling.Deed.LAY_EGG if can_lay(queen, world) else Handling.Deed.NONE


# Whether there is room for a nest here: no stone, no tree and no water close by, and not the edge of the land.
static func has_room_for_nest(place: Vector2, surface: SurfaceSim) -> bool:
	if not Rect2(FROM_EDGE, surface.size - FROM_EDGE * 2.0).has_point(place):
		return false
	var obstacle := surface.obstacle_near(place)
	if obstacle != null and obstacle.distance_to(place) < FROM_THINGS:
		return false
	if surface.others_entrances.any(func(hole: Entrance) -> bool: return not hole.is_fallen_in and hole.place.distance_to(place) < FROM_OTHERS):
		return false
	return not surface.trunks.any(func(trunk: Trunk) -> bool: return not trunk.is_clear(place, FROM_THINGS)) \
		and not surface.puddles.any(func(puddle: Vector3) -> bool: return Vector2(puddle.x, puddle.y).distance_to(place) < surface.puddle_reach(puddle.z) + FROM_THINGS)


func shed_wings(queen: Ant, world: World) -> void:
	queen.is_wingless = true
	wings_at = Vector3(queen.position.x, queen.position.y, queen.bearing)
	world.report(SimEvent.Type.WINGS_SHED, queen.scene_id, queen.position, queen.id)


# How long it takes to break the ground open here, in seconds. Rich ground (Soil) is softer than poor ground, and wet ground than dry (Weather).
func takes_to_break(place: Vector2, world: World) -> float:
	var plants := world.surface.plants
	return breaks_in * (1.0 - minf(rich_softer, 0.9) * (plants.soil.at(place) if plants != null else 0.0)) * maxf(lerpf(1.0, world.weather().softens, world.weather().wet), 0.1)


# One tick with the button held while she stands on the ground without wings.
func break_ground(queen: Ant, world: World, dt: float) -> void:
	if queen.move_intent != Vector2.ZERO:
		return  # She runs on, and what she has done so far waits for her there.
	if not is_at_loose_ground(queen):
		broken_at = queen.position
		broken = 0.0
	broken = minf(broken + dt / takes_to_break(broken_at, world), 1.0)
	queen.digging = true
	if broken >= 1.0:
		is_open = true
		world.break_ground(queen)


# Whether she stands where she has begun to break the ground open.
func is_at_loose_ground(queen: Ant) -> bool:
	return broken_at.distance_to(queen.position) <= SAME_HOLE


# Where the shaft could be closed above her, or null.
func plug_above(queen: Ant, world: World) -> Closing.Plug:
	var depth := CLOSES_FROM
	while depth <= queen.position.y - CLOSES_ABOVE:
		var plug := world.closing().plug_in_shaft(world.nest.entrances[0], depth, world, true)
		if plug != null and plug.middle.distance_to(queen.position) > world.closing().plug_radius:
			return plug
		depth += CLOSES_STEP
	return null


# One tick with the button held in the open nest.
func close_shaft(queen: Ant, world: World, dt: float) -> void:
	queen.closing_time += dt
	if queen.closing_time < world.closing().close_time:
		return
	queen.closing_time = 0.0
	var plug := plug_above(queen, world)
	if plug != null:
		world.closing().close(plug, world, queen.id)


# --- The strangers --------------------------------------------------------------------------------

# They come once she has been on the ground for a while, run to her when they see her, and bite. Once she is below the ground they lose her.
func _hunt(queen: Ant, world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	var is_outside := queen.scene_id == surface.id and queen.altitude <= 0.0
	# If she comes out again later there will be others.
	_have_come = _have_come and (is_outside or surface.strangers.any(func(one: Ant) -> bool: return one.caste != Ant.Caste.MALE))
	if not _have_come and is_outside and on_ground_for >= hunters_after:
		_have_come = true
		looked_for = 0.0
		seen_at = queen.position
		var way := rng.float_between(-PI, PI)
		for i in range(hunters):
			var one := Ant.new(world.take_stranger_id())
			one.scene_id = surface.id
			way += TAU / hunters * rng.float_between(0.6, 1.4)
			one.position = (queen.position + Vector2.from_angle(way) * rng.float_between(HUNTERS_FROM.x, HUNTERS_FROM.y)).clamp(Vector2.ZERO, surface.size)
			one.bearing = (queen.position - one.position).angle()
			surface.strangers.append(one)
	var is_seen := false
	for one: Ant in surface.strangers.duplicate():
		if one.caste == Ant.Caste.MALE:
			continue
		one.is_biting = false
		var far := one.position.distance_to(queen.position) if is_outside else INF
		if far <= BITES_WITHIN:
			one.is_biting = true
			one.bearing = rotate_toward(one.bearing, (queen.position - one.position).angle(), 6.0 * dt)
			health -= hunters_bite * dt
			is_seen = true
			continue
		is_seen = is_seen or far <= HUNTERS_SEE
		if looked_for >= GIVES_UP_AFTER:
			one.wanted_bearing = (one.position - queen.position).angle() if is_outside else (one.position - seen_at).angle()
			if one.position.distance_to(seen_at) > IS_FAR_AWAY or not Rect2(Vector2.ONE, surface.size - Vector2.ONE * 2.0).has_point(one.position):
				surface.strangers.erase(one)
				continue
		elif far <= HUNTERS_SEE:
			one.wanted_bearing = (queen.position - one.position).angle()
		elif one.position.distance_to(seen_at) > 1.6:
			one.wanted_bearing = (seen_at - one.position).angle()
		elif one.stride_left <= 0.0:
			one.stride_left = rng.float_between(0.5, 2.0)
			one.wanted_bearing = one.bearing + rng.float_between(-1.5, 1.5)
		world.movement().walk(one, stranger_pace, dt, surface)
		one.position = surface.beside_trunks(one.position.clamp(Vector2.ZERO, surface.size), one.bearing)
	if is_seen:
		seen_at = queen.position
		looked_for = 0.0
	else:
		looked_for += dt
	if health <= 0.0:
		world.lose_young_queen(queen)


# --- Below the ground -----------------------------------------------------------------------------

# What she digs out she throws out behind her as long as the shaft is open, and presses into the walls afterwards. So nothing lies in her way.
func _sweep(world: World) -> void:
	var nest := world.nest
	if nest.spoil.is_empty():
		return
	for pile in nest.spoil:
		var area := pile.cells.size() / float(nest.terrain.cells_per_tile * nest.terrain.cells_per_tile)
		nest.terrain.clear_spoil(pile.cells)
		if nest.plugs.is_empty():
			world.hauling().throw_out(nest.entrances[0], area, world.surface)
		world.report(SimEvent.Type.SPOIL_TAKEN, nest.id, pile.place)
	nest.spoil.clear()


# The larva beside her that wants something most, or null.
func hungry_larva_near(queen: Ant, world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in world.colony.larvae:
		if larva.place.distance_to(queen.position) <= FEEDS_WITHIN and world.colony.is_due(larva, HUNGRY_FROM) and (found == null or larva.fed_for < found.fed_for):
			found = larva
	return found


# She lays on the floor of a chamber that is large enough, as long as she has something left.
func can_lay(queen: Ant, world: World) -> bool:
	return body_left >= 1.0 and world.colony.larvae.size() < MOST_EGGS and queen.normal.y < -0.7 and not queen.is_on_its_way() \
		and floor_length(queen, world) >= FLOOR_TO_LAY and _place_for_egg(queen, world) != Vector2.INF


# How long the floor is that she stands on, in tiles, or 0 if she does not. The rim of the hole is none.
func floor_length(queen: Ant, world: World) -> float:
	if queen.scene_id != world.nest.id or queen.normal.y > -0.7 or queen.position.y < CLOSES_FROM:
		return 0.0
	var ends := world.nest.floor_ends(world.nest.floor_below(queen.position - Vector2(0.0, 0.2)))
	return ends.y - ends.x


# Right behind her, or as close to that as there is room between the others.
func _place_for_egg(queen: Ant, world: World) -> Vector2:
	var nest := world.nest
	var behind := queen.position - queen.along() * 0.5
	var ends := nest.floor_ends(nest.floor_below(queen.position - Vector2(0.0, 0.2)))
	for i in range(2 * MOST_EGGS):
		var x := behind.x + ceili(i / 2.0) * EGGS_APART * (1.0 if i % 2 == 0 else -1.0)
		if x < ends.x + 0.25 or x > ends.y - 0.25:
			continue
		var place := nest.floor_below(Vector2(x, queen.position.y - 0.25))
		if not world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.place.distance_to(place) < EGGS_APART * 0.9):
			return place
	return Vector2.INF


# She plants her bit of fungus on the floor. It will be the garden of her colony.
func plant(queen: Ant, world: World) -> void:
	has_bit = false
	world.garden().begin_with(world.nest.floor_below(queen.position - Vector2(0.0, 0.3)), 1, world.nest)
	world.report(SimEvent.Type.GARDEN_BEGUN, world.nest.id, world.nest.plots[-1].place, queen.id)


func lay_egg(queen: Ant, world: World) -> void:
	var place := _place_for_egg(queen, world)
	var egg := world.colony.add_larva()
	egg.place = place
	body_left -= 1.0
	world.report(SimEvent.Type.LARVA_LAID, world.nest.id, place, egg.id)


func feed(queen: Ant, world: World) -> void:
	var larva := hungry_larva_near(queen, world)
	if larva == null or body_left < 1.0:
		return
	body_left -= 1.0
	world.colony.give_first_meal(larva)
	world.report(SimEvent.Type.LARVA_FED, world.nest.id, larva.place, larva.id)


# Whether she has not enough left for all of her brood, because she has laid too many eggs.
func is_short(world: World) -> bool:
	var needed := 0
	for larva in world.colony.larvae:
		needed += world.colony.meals_to_come(larva, first_meals * meal_keeps, meal_keeps)
	return body_left < needed


# One tick in the lives of her brood. The first that is grown takes over.
func _raise(queen: Ant, world: World, dt: float) -> void:
	var colony := world.colony
	var grown: Colony.Larva = null
	for larva: Colony.Larva in colony.larvae.duplicate():
		# If she digs away the floor below it, it falls.
		larva.place = world.nest.floor_below(larva.place - Vector2(0.0, 0.1))
		if colony.grow_by_hand(larva, dt, first_eggs_take, first_meals * meal_keeps, meal_keeps, goes_without, first_pupae_take):
			grown = larva if grown == null else grown
	for larva in colony.take_starved():
		body_left += MEAL_OF_DEAD  # She eats it, and has that for the others.
		world.report(SimEvent.Type.LARVA_DIED, larva.scene_id, larva.place, larva.id)
	if grown != null:
		world.settle(grown)
		return
	if body_left < 1.0 and colony.larvae.is_empty():
		_starves_for += dt
		if _starves_for >= LIVES_ON_FOR:
			world.lose_young_queen(queen)


# How large a worker gets that has gone without food for so long as a larva, in seconds.
func build_after(hungry_for: float) -> float:
	return lerpf(1.0, SMALLEST, clampf(hungry_for / goes_without, 0.0, 1.0))
