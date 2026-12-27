# sim/queen.gd
# The queen (DESIGN.md §7.2, §15.4): where she is in her chamber, and what she is doing.
#
# She lives on the floor of her chamber and never leaves it. There she strolls about, slowly:
# to the brood, to her own place, or anywhere. She stops for an ant that she meets, and lays
# wherever she is. When the worm or alarm comes near she gets away from it, as far as her
# chamber goes. And when the player's ant is close by with a crumb she comes to it.
#
# How often she lays is up to Colony, and who bites her up to Raids.
class_name Queen
extends RefCounted

enum Doing {
	STANDING,
	STROLLING,
	MEETING,  # She has stopped on her way, because there is an ant in front of her.
	COMING,   # To the player's ant and its crumb. Once she is there she waits for it.
	FLEEING,
	EATING,
	LAYING,
	BITTEN,   # The worm has got hold of her.
}

# The keys this class reads from the "queen" section of data/tuning.json: those that must be
# above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["hurry_speed"]
const ZERO_OR_MORE: Array[String] = ["stroll_speed", "rest_time", "sees_worm_from", "sees_crumb_from"]
# How long she is, in tiles, and how much room she needs above the floor. She never comes
# closer to a wall, or to a hole in the floor, than half her length.
const LENGTH := 1.9
const HEADROOM := 0.7
# Where her mouth is, ahead of her middle and above the floor, and how high the middle of her
# body is, in tiles.
const MOUTH_AHEAD := 0.8
const MOUTH_HEIGHT := 0.4
const BODY_HEIGHT := 0.45
# How far behind her middle a larva comes to lie that she has laid, in tiles.
const LAID_BEHIND := 0.95
# How long it takes her to turn round, to lay a larva and to eat a crumb, in seconds.
const TURNS_IN := 1.2
const LAYS_FOR := 2.5
const EATS_FOR := 1.3
# She cannot have more eggs than this in her, however much she gets to eat.
const MOST_EGGS := 8
# She stands for between so much and so much of rest_time, as shares.
const REST_VARIES := Vector2(0.4, 1.6)
# When she strolls she goes to the brood, to her own place, or anywhere, so often each.
const GOES_TO_BROOD := 2.0
const GOES_HOME := 1.0
const GOES_ANYWHERE := 1.0
# She stops for an ant this close to her mouth and in front of her, in tiles, for so long, and
# not again for anybody within so long, both in seconds.
const MEETS_WITHIN := 0.7
const MEETS_FOR := 2.0
const MEETS_EVERY := 15.0
# To the player's ant she comes until there is so much between her mouth and the middle of it,
# in tiles: then they are face to face.
const FACE_TO_FACE := 0.8
# What is higher over her floor than this, or lower, is in another chamber or in a tunnel. And
# somebody who is this far beyond the ends of it to the side is still with her. In tiles.
const SAME_CHAMBER := 1.9
const BESIDE := 1.2
# She does not turn round for less than this, in tiles.
const NOT_WORTH_TURNING := 0.5
# So hungry she is before she comes for a sip of something sweet, as a share.
const WANTS_SIP_FROM := 0.1
# The floor is looked at in steps of this many tiles, as far away as this when there is none
# left under her.
const FLOOR_STEP := 0.1
const LOOKS_FOR_FLOOR := 8.0

# Where the map has her, on the floor: her own place.
var home: Vector2
# Where the middle of her body is now, on the floor, in tiles.
var place: Vector2
# How high above that she floats, because there is water, in tiles (Swimming).
var lift := 0.0
# Which way she is going, -1 for left and 1 for right, and which way she faces: the same, or
# somewhere in between while she turns round.
var side := -1.0
var facing := -1.0
var doing := Doing.STANDING
# How much longer she does that, in seconds, if it is something that ends by itself.
var time_left := 0.0
# How far to the left and right the middle of her body can go.
var left: float
var right: float
# The crumbs in front of her that she has been given and has not eaten yet.
var crumbs := 0
# How many of those are no meat, where she lays only for that (Foods).
var seeds := 0
# What the last of them is of, if it is no meat.
var crumb_kind := Crumb.Kind.GRASS_SEED
# How many eggs she can lay for what she has eaten, and how much longer she lives without eating
# again, in seconds (Eating). Where she lives off the store neither of them matters.
var eggs := 0
var reserve := 600.0
var lasts := 600.0
var eggs_per_crumb := 0
# The larva that she has laid last: its id.
var larva_id := -1

var stroll_speed: float
var hurry_speed: float
var rest_time: float
var sees_worm_from: float
var sees_crumb_from: float

# Where she strolls to, and how long until she stops for an ant again, in seconds.
var _goal := 0.0
var _meets_in := 0.0
# Terrain.changes() as it was when she last looked at her floor.
var _floor_changes := -1


# Builds the queen from the "queen" tuning section, on the floor below `at`. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(queen_tuning: Dictionary, at: Vector2, nest: NestSim) -> Queen:
	if not is_tuning_valid(queen_tuning):
		return null
	var queen := Queen.new()
	queen.retune(queen_tuning)
	queen.home = nest.floor_below(at)
	queen.place = queen.home
	queen.time_left = queen.rest_time
	queen._look_at_floor(nest)
	return queen


# She lives here from now on (World.settle).
func settle_at(at: Vector2, nest: NestSim) -> void:
	home = at
	place = at
	doing = Doing.STANDING
	time_left = rest_time
	crumbs = 0
	seeds = 0
	_floor_changes = -1
	_look_at_floor(nest)


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(queen_tuning: Dictionary) -> bool:
	return TuningCheck.passes("Queen", queen_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks (World.retune).
func retune(queen_tuning: Dictionary) -> void:
	stroll_speed = float(queen_tuning["stroll_speed"])
	hurry_speed = float(queen_tuning["hurry_speed"])
	rest_time = float(queen_tuning["rest_time"])
	sees_worm_from = float(queen_tuning["sees_worm_from"])
	sees_crumb_from = float(queen_tuning["sees_crumb_from"])


# Where her mouth is, in tiles. While she turns round it comes past her middle.
func mouth() -> Vector2:
	return place + Vector2(facing * MOUTH_AHEAD, -MOUTH_HEIGHT)


# Where the end of her abdomen is, close to the floor.
func tail() -> Vector2:
	return place + Vector2(-facing * LAID_BEHIND, -0.1)


# How far somewhere is from her, in tiles, measured to the middle line of her body.
func distance_to(other: Vector2) -> float:
	var nearest := Vector2(clampf(other.x, place.x - LENGTH / 2.0, place.x + LENGTH / 2.0), place.y - BODY_HEIGHT)
	return nearest.distance_to(other)


func is_starved() -> bool:
	return eggs_per_crumb > 0 and reserve <= 0.0


# How hungry she is: 0 when she has just eaten, 1 when she starves.
func hunger() -> float:
	return clampf(1.0 - reserve / lasts, 0.0, 1.0) if eggs_per_crumb > 0 else 0.0


# Whether she could lay now. She stands still for it, and nobody lays while they eat or run.
func can_lay() -> bool:
	return doing <= Doing.COMING and facing == side and crumbs == 0


# She lays this larva.
func lay(new_larva_id: int) -> void:
	larva_id = new_larva_id
	doing = Doing.LAYING
	time_left = LAYS_FOR


# Somebody gives her a crumb. If she is busy it waits in front of her.
func take_crumb(is_for_eggs := true, kind := Crumb.Kind.GRASS_SEED) -> void:
	crumbs += 1
	crumb_kind = kind
	if not is_for_eggs:
		seeds += 1


# Somebody gives her a sip from her crop, that is worth so many crumbs. It keeps her going, and she lays nothing for it.
func take_sip(worth: float) -> void:
	reserve = minf(reserve + lasts * worth, lasts)
	if doing == Doing.STANDING or doing == Doing.STROLLING:
		doing = Doing.MEETING
		time_left = MEETS_FOR


# DESIGN.md §3.3 step 7.
func update(world: World, dt: float, rng: Rng) -> void:
	_look_at_floor(world.nest)
	time_left = maxf(time_left - dt, 0.0)
	_meets_in = maxf(_meets_in - dt, 0.0)
	var worm := world.raids().worm
	if worm != null and worm.state == Worm.State.EATING and worm.prey == Worm.Prey.QUEEN:
		doing = Doing.BITTEN
		return
	if lift > 0.05:
		return  # She floats (Swimming), and there is nothing she could do.
	if (doing == Doing.LAYING or doing == Doing.EATING) and time_left > 0.0:
		return
	if doing == Doing.EATING:
		crumbs = maxi(crumbs - 1, 0)
		if seeds > 0:
			seeds -= 1
		else:
			eggs = mini(eggs + eggs_per_crumb, MOST_EGGS)
		reserve = lasts
		_rest(rng)
	var danger := _danger(world)
	if danger != Vector2.INF:
		if doing != Doing.FLEEING or _is_in_the_way(danger):
			_goal = _far_end(danger)
		doing = Doing.FLEEING
		_go(hurry_speed, dt)
		return
	if crumbs > 0:
		doing = Doing.EATING
		time_left = EATS_FOR
		return
	var giver := _giver(world)
	if giver != null:
		doing = Doing.COMING
		_come_to(giver, dt)
		return
	match doing:
		Doing.STANDING:
			if place.x < left or place.x > right:
				# The floor under her is not what it was.
				doing = Doing.STROLLING
				_goal = clampf(place.x, left, right)
			elif time_left <= 0.0 and stroll_speed > 0.0:
				doing = Doing.STROLLING
				_goal = _choose_goal(world, rng)
			else:
				_turn(dt)
		Doing.STROLLING:
			if _go(maxf(stroll_speed, 0.1), dt):
				_rest(rng)
			elif _meets_in <= 0.0 and facing == side and _meets_somebody(world.nest):
				doing = Doing.MEETING
				time_left = MEETS_FOR
				_meets_in = MEETS_EVERY
		Doing.MEETING:
			if time_left <= 0.0:
				doing = Doing.STROLLING
		_:
			# What she fled from is gone, the worm has let go of her, or the crumb is not for her.
			_rest(rng)


func _rest(rng: Rng) -> void:
	doing = Doing.STANDING
	time_left = rest_time * rng.float_between(REST_VARIES.x, REST_VARIES.y)


# --- Getting about --------------------------------------------------------------------------

# Goes on toward her goal, once she faces that way. Returns whether she is there.
func _go(speed: float, dt: float) -> bool:
	var gap := clampf(_goal, left, right) - place.x
	if absf(gap) <= speed * dt:
		place.x += gap
		_turn(dt)
		return facing == side
	if signf(gap) != side:
		if absf(gap) < NOT_WORTH_TURNING and place.x >= left and place.x <= right:
			_turn(dt)
			return facing == side
		side = signf(gap)
	if not _turn(dt):
		return false
	place.x += side * speed * dt
	return false


# Turns on the spot until she faces the way she is going. Returns whether she does.
func _turn(dt: float) -> bool:
	facing = move_toward(facing, side, 2.0 / TURNS_IN * dt)
	return facing == side


# To the ant that has a crumb for her, until her mouth is in front of it.
func _come_to(ant: Ant, dt: float) -> void:
	var gap := ant.position.x - place.x
	if absf(ant.position.x - mouth().x) <= FACE_TO_FACE:
		_turn(dt)
		return
	_goal = ant.position.x - signf(gap) * (MOUTH_AHEAD + FACE_TO_FACE - 0.05)
	if signf(gap) != side and absf(gap) > NOT_WORTH_TURNING:
		side = signf(gap)  # Even if she has no way to go.
	if signf(clampf(_goal, left, right) - place.x) == side:
		_go(hurry_speed, dt)
	else:
		_turn(dt)


# Where she strolls to next.
func _choose_goal(world: World, rng: Rng) -> float:
	var brood: Array[Colony.Larva] = []
	for larva in world.colony.larvae:
		if larva.is_at_home() and _is_with_her(larva.place):
			brood.append(larva)
	match rng.pick([0.0 if brood.is_empty() else GOES_TO_BROOD, GOES_HOME, GOES_ANYWHERE]):
		0:
			# So that she has it before her mouth.
			var larva_x := brood[mini(floori(rng.next_float() * brood.size()), brood.size() - 1)].place.x
			return larva_x - signf(larva_x - place.x) * MOUTH_AHEAD
		1:
			return home.x
	return rng.float_between(left, right)


# --- What she notices -----------------------------------------------------------------------

func _meets_somebody(nest: NestSim) -> bool:
	return SpatialIndex.nearest_of(nest.ants, mouth(), MEETS_WITHIN,
		func(ant: Ant) -> bool: return (ant.position.x - place.x) * side > MOUTH_AHEAD) != null


# Whether something is in the same chamber as she is.
func _is_with_her(there: Vector2) -> bool:
	return absf(there.y - place.y) <= SAME_CHAMBER and there.x >= left - LENGTH / 2.0 - BESIDE and there.x <= right + LENGTH / 2.0 + BESIDE


# The nurse that brings her a crumb, if she is close enough, or the player's ant if it has one, or something sweet in its crop. She
# leaves that alone at the store, or nobody could store anything with her around. While the player
# is away it lives as the others do, and they bring their crumbs to the store.
func _giver(world: World) -> Ant:
	var nurse := world.nest.find_ant(world.nest.queen_nurse_id) if world.nest.queen_nurse_id >= 0 else null
	if nurse != null and nurse.serves_queen and nurse.has_food() and _is_with_her(nurse.position) \
			and nurse.position.distance_to(mouth()) <= sees_crumb_from:
		return nurse
	var ant := world.nest.find_ant(world.possessed_id)
	if ant == null or not ant.is_steered or not (ant.has_food() or (hunger() >= WANTS_SIP_FROM and world.sharing().has_some(ant, world))) or not _is_with_her(ant.position) \
			or ant.position.distance_to(mouth()) > sees_crumb_from or world.deed() == Handling.Deed.STORE_FOOD or world.deed() == Handling.Deed.STORE_MEAT:
		return null
	return ant


# Where there is something to get away from, or Vector2.INF if there is nothing: the worm, when
# it is near, or whatever there is alarm about, when she smells that. Once she is on the run she
# goes on for as long as either of them is in the nest at all. Otherwise she would stop as soon
# as she no longer sees the worm, and let it come close again.
func _danger(world: World) -> Vector2:
	var nest := world.nest
	var worm := world.raids().worm
	var is_running := doing == Doing.FLEEING
	if world.raids().is_about() and not worm.is_in_ground() and worm.head.scene_id == nest.id \
			and (is_running or worm.distance_to(place, nest.id) <= sees_worm_from):
		return worm.mouth()
	if nest.is_alarmed and (is_running or nest.alarm_scent.at(place - Vector2(0.0, BODY_HEIGHT)) >= world.alarm().threshold):
		return nest.alarm_place
	return Vector2.INF


# The end of her chamber where she is furthest from it. If it has come in already, that is the
# one on her side of it: she cannot get past.
func _far_end(danger: Vector2) -> float:
	if absf(danger.y - place.y) <= HEADROOM * 2.0 and danger.x > left - LENGTH and danger.x < right + LENGTH:
		return right if danger.x < place.x else left
	return right if absf(danger.x - left) < absf(danger.x - right) else left


# Whether the way to where she flees to leads right to it.
func _is_in_the_way(danger: Vector2) -> bool:
	return absf(danger.y - place.y) <= HEADROOM * 2.0 and signf(danger.x - place.x) == signf(_goal - place.x) \
		and absf(danger.x - place.x) > LENGTH / 4.0


# --- Her floor ------------------------------------------------------------------------------

# Looks how far she can go, whenever something has been dug or filled in. If there is no floor
# left under her, or no room, it is the nearest there is at the same height.
func _look_at_floor(nest: NestSim) -> void:
	var terrain := nest.terrain
	if terrain.changes() == _floor_changes:
		return
	_floor_changes = terrain.changes()
	var footing := INF
	var away := 0.0
	while footing == INF and away <= LOOKS_FOR_FLOOR:
		for there: float in [place.x - away, place.x + away]:
			if _has_footing(terrain, there):
				footing = there
				break
		away += FLOOR_STEP
	if footing == INF:
		# All of it has been dug away.
		place = nest.floor_below(place)
		left = place.x
		right = place.x
		return
	left = _end_of_floor(terrain, footing, -1.0) + LENGTH / 2.0
	right = _end_of_floor(terrain, footing, 1.0) - LENGTH / 2.0
	if left > right:
		left = (left + right) / 2.0
		right = left


func _end_of_floor(terrain: Terrain, from: float, way: float) -> float:
	while _has_footing(terrain, from + way * FLOOR_STEP):
		from += way * FLOOR_STEP
	return from


# Whether there is level ground at this place, as high as where she is, and room above it.
func _has_footing(terrain: Terrain, x: float) -> bool:
	if not terrain.is_solid(terrain.cell_at(Vector2(x, place.y + 0.05))):
		return false
	for height: float in [0.1, HEADROOM / 2.0, HEADROOM]:
		if terrain.is_solid(terrain.cell_at(Vector2(x, place.y - height))):
			return false
	return true
