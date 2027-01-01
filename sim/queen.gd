# sim/queen.gd
# The queen (DESIGN.md §7.2, §15.4): where she is in her chamber, and what she is doing.
#
# She lives on the floor of her chamber. There she strolls about, slowly:
# to the brood, to her own place, or anywhere. She stops for an ant that she meets, and lays
# wherever she is. When the worm or alarm comes near she gets away from it, as far as her
# chamber goes. And when the player's ant is close by with a crumb she comes to it.
#
# She only leaves it when most of the brood lies in another one: then she goes there, along the walls as everybody else, with some workers around her (since v0.11).
#
# How often she lays is up to Colony, and who bites her up to Raids.
#
# The player can go on as her (since v0.14). Then she goes along the walls wherever the thumb points, and lays where the button is touched. One who has founded
# her nest herself (Founding) is steered like that from the beginning, and digs and carries earth as well until the player leaves her for the first time.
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
	MOVING,   # To the chamber where the brood lies now, or wherever the player leads her.
}

# The keys this class reads from the "queen" section of data/tuning.json: those that must be
# above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["hurry_speed", "led_pace", "fills_out_in"]
const ZERO_OR_MORE: Array[String] = ["stroll_speed", "rest_time", "sees_worm_from", "sees_crumb_from", "moves_speed"]
# How long she is, in tiles, and how much room she needs above the floor. She never comes
# closer to a wall, or to a hole in the floor, than half her length.
const LENGTH := 1.9
const HEADROOM := 0.7
# Where her mouth is, ahead of her middle and above the floor, and how high the middle of her
# body is, in tiles.
const MOUTH_AHEAD := 0.8
# In how many steps a young queen gets as large as an old one, for whatever is only worked out again now and then.
const GROWS_BY := 20.0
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
# She moves to another chamber when more than this share of the larvae lies there. Whether it does is looked at once in so many seconds. If she gets no further on her
# way for so long, in seconds, because something is in it, she stays where she is, as soon as there is a floor.
const MOVES_FROM := 0.5
const LOOKS_AFTER_BROOD := 2.0
const GIVES_UP_AFTER := 25.0
# Workers go with her: how far ahead of her each of them keeps, or behind, along the way, in tiles, and from how far away they come for that.
const RETINUE: Array[float] = [1.7, -1.6, -2.5]
const CALLS_FROM := 14.0
# She is heavy. So stepping across to another wall is as far for her as so many tiles of walking, and she goes round by the wall where that is not too long.
const STEPS_ACROSS_LIKE := 8.0
# One who has founded her nest alone is as slender as when she came flying, and gets as large as any queen once her workers feed her: so long she is at first, as a share of LENGTH.
const SLENDER := 0.63
# While she is not steered her id as an ant is this much above the first that her colony has (World.from_dict).
const IDS_FROM := 99_999
# What is worked out anew when a kept colony is taken up again (WorldState).
const NOT_KEPT: Array[String] = ["_way", "_way_is_for"]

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
# How much more she can take from strangers of another colony that bite her, from 1 to 0 (Brawl).
var health := 1.0
# Her id for when the player steers her. If she has founded this nest it is the one that she came with.
var ant_id := -1
# How far she has filled out since she was a young queen, from 0 to 1.
var filled_out := 1.0
# Whether she has founded this nest and the player has steered her ever since. As long as that is so she can do whatever she could then.
var is_founder := false
var lasts := 600.0
var eggs_per_crumb := 0
# The larva that she has laid last: its id.
var larva_id := -1

var stroll_speed: float
var hurry_speed: float
# How fast she is when the player steers her, as a share of what an ant is, and how long it takes until she has filled out, in seconds.
var led_pace := 1.0
var fills_out_in := 1.0
# How fast she goes to another chamber, or 0 if she never does (DESIGN.md §7.2).
var moves_speed := 0.0
var rest_time: float
var sees_worm_from: float
var sees_crumb_from: float

# Where she strolls to, and how long until she stops for an ant again, in seconds.
var _goal := 0.0
var _meets_in := 0.0
# Terrain.changes() as it was when she last looked at her floor.
var _floor_changes := -1
# And how much she had filled out then, in so many steps.
var _floor_grown := -1
# While she moves to another chamber the body of an ant goes along the walls for her (Movement), or null. How far she leans there, in radians, and which way she faces
# along the wall is `facing`. Who goes with her, by their ids. How close she has got to where the brood is, in tiles of the way, and for how long no closer.
var walker: Ant
var leans := 0.0
# How far she has rolled over there, because she steps across to another wall: from 1 when she stands on her feet to -1, as Ant.height().
var rolled := 1.0
var retinue := PackedInt32Array()
var _closest := INF
var _stuck_for := 0.0
# Her way there, and what it was worked out for: where the brood is, and Terrain.changes().
var _way: DistanceField
var _way_is_for := Vector3.INF
# Whether the player has steered her just before: then she may stay where she is.
var _was_led := false
var _until_look := LOOKS_AFTER_BROOD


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
	moves_speed = float(queen_tuning["moves_speed"])
	led_pace = float(queen_tuning["led_pace"])
	fills_out_in = float(queen_tuning["fills_out_in"])


# How large she is, as a share of a queen that has filled out, and how long she is then, in tiles.
func size() -> float:
	return lerpf(SLENDER, 1.0, filled_out)


func length() -> float:
	return LENGTH * size()


# Where her mouth is, in tiles. While she turns round it comes past her middle.
func mouth() -> Vector2:
	return place + Vector2(facing * MOUTH_AHEAD, -MOUTH_HEIGHT * rolled).rotated(leans) * size()


# Where the end of her abdomen is, close to the floor.
func tail() -> Vector2:
	return place + Vector2(-facing * LAID_BEHIND * size(), -0.1 * rolled).rotated(leans)


# How far somewhere is from her, in tiles, measured to the middle line of her body.
func distance_to(other: Vector2) -> float:
	var along := (other - place).rotated(-leans)
	return along.distance_to(Vector2(clampf(along.x, -length() / 2.0, length() / 2.0), -BODY_HEIGHT * size() * rolled))


func is_starved() -> bool:
	return eggs_per_crumb > 0 and reserve <= 0.0


# How hungry she is: 0 when she has just eaten, 1 when she starves.
func hunger() -> float:
	return clampf(1.0 - reserve / lasts, 0.0, 1.0) if eggs_per_crumb > 0 else 0.0


# Whether she could lay now. She stands still for it, and nobody lays while they eat or run. As long as the player steers her she only lays when the button is touched.
func can_lay() -> bool:
	return doing <= Doing.COMING and facing == side and crumbs == 0 and walker == null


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
	if walker == null:
		_look_at_floor(world.nest)
	time_left = maxf(time_left - dt, 0.0)
	_meets_in = maxf(_meets_in - dt, 0.0)
	filled_out = minf(filled_out + dt / fills_out_in, 1.0)
	if _is_held_by_worm(world):
		doing = Doing.BITTEN
		return
	if lift > 0.05:
		return  # She floats (Swimming), and there is nothing she could do.
	if walker != null:
		_go_on_moving(world, dt, rng)
		return
	if (doing == Doing.LAYING or doing == Doing.EATING) and time_left > 0.0:
		return
	if doing == Doing.EATING:
		_swallow()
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
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_AFTER_BROOD
		if moves_speed > 0.0 and _wants_to_move(world):
			_begin_to_move(world)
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


# She has finished the crumb in front of her.
func _swallow() -> void:
	crumbs = maxi(crumbs - 1, 0)
	if seeds > 0:
		seeds -= 1
	else:
		eggs = mini(eggs + eggs_per_crumb, MOST_EGGS)
	reserve = lasts


func _is_held_by_worm(world: World) -> bool:
	var worm := world.raids().worm
	return worm != null and worm.state == Worm.State.EATING and worm.prey == Worm.Prey.QUEEN


# --- When the player steers her ----------------------------------------------------------------

func is_led() -> bool:
	return walker != null and walker.is_steered


# She as an ant, for whoever wants to know what the player could go on as. Where nobody steers her this is only a picture of her: be_led() makes an ant of her.
func as_ant() -> Ant:
	if walker != null and walker.id == ant_id:
		return walker
	var ant := Ant.new(ant_id)
	ant.caste = Ant.Caste.WINGED
	ant.is_wingless = true
	ant.scene_id = SceneSim.SceneId.NEST
	ant.position = place
	ant.normal = Vector2.UP.rotated(leans)
	return ant


# The player goes on as her. For that the body of an ant goes along the walls for her, as when she moves to another chamber.
func begin_to_be_led(world: World) -> Ant:
	if walker == null:
		walker = as_ant()
		world.movement().place(walker, world.nest.terrain, place)
		walker.facing_sign = 1 if side > 0.0 else -1
		walker.heading = 0.0 if side > 0.0 else PI
	_dismiss(world.nest)
	walker.id = ant_id
	walker.caste = Ant.Caste.WINGED
	walker.is_wingless = true
	walker.scene_id = world.nest.id
	walker.entrance_id = world.nest.entrances[0].id if walker.entrance_id < 0 else walker.entrance_id
	doing = Doing.MOVING
	_way = null
	return walker


# A young queen has come in who founds a nest here (Founding): from now on she is the queen of it, whether anybody else lives here yet or not.
func begin_with(ant: Ant) -> void:
	walker = ant
	ant_id = ant.id
	is_founder = true
	filled_out = 0.0
	doing = Doing.MOVING
	eggs = 0
	crumbs = 0
	seeds = 0
	_follow_walker()


# The player goes on as somebody else. She stays where she is if she has room there, and otherwise goes to where the brood is.
func leave(world: World) -> void:
	is_founder = false
	_was_led = true
	_closest = INF
	_stuck_for = 0.0
	_find_way(world)


# One tick of `dt` seconds in which the thumb says where she goes.
func be_led(world: World, dt: float) -> void:
	time_left = maxf(time_left - dt, 0.0)
	if world.founding == null:
		filled_out = minf(filled_out + dt / fills_out_in, 1.0)
		walker.full_reserve = maxf(lasts, 1.0)
		walker.reserve = walker.full_reserve if eggs_per_crumb == 0 else reserve
	if _is_held_by_worm(world):
		doing = Doing.BITTEN
		return
	if lift > 0.05:
		doing = Doing.MOVING
		return
	var wants_on := walker.move_intent != Vector2.ZERO
	if doing == Doing.LAYING and time_left > 0.0:
		return  # It does not take long.
	if doing == Doing.EATING and not wants_on:
		if time_left <= 0.0:
			_swallow()
			doing = Doing.MOVING
		return
	doing = Doing.MOVING
	if crumbs > 0 and not wants_on:
		doing = Doing.EATING
		time_left = EATS_FOR
		return
	# The larger she is the slower.
	walker.vigour = lerpf(1.0, led_pace, filled_out)
	var was := [walker.position, walker.facing_sign]
	world.nest.lead(walker, world.movement(), dt, world)
	if world.nest.entrance_at(walker) != null and world.movement().is_going_out(walker, world.nest.terrain):
		if world.founding != null and not world.nest.plugs.is_empty():
			pass
		elif world.founding != null:
			_follow_walker()
			world.go_out(walker)
			return
		# A queen who has workers never leaves the nest again.
		world.movement().place(walker, world.nest.terrain, was[0])
		walker.facing_sign = was[1]
	_follow_walker()


# She is where the ant is that goes along the walls for her.
func _follow_walker() -> void:
	place = walker.position
	facing = walker.facing()
	side = 1.0 if facing >= 0.0 else -1.0
	leans = walker.display_normal.angle() + PI / 2.0
	rolled = walker.height()


# Whether she stands on a floor on which she could live, in tiles.
func _has_room_here(nest: NestSim) -> bool:
	if not walker.is_on_surface() or walker.normal.y > -0.9:
		return false
	var ends := nest.floor_ends(nest.floor_below(place - Vector2(0.0, 0.2)))
	return ends.y - ends.x >= length() + 0.6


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
	_goal = ant.position.x - signf(gap) * (MOUTH_AHEAD * size() + FACE_TO_FACE - 0.05)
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
			return larva_x - signf(larva_x - place.x) * MOUTH_AHEAD * size()
		1:
			return home.x
	return rng.float_between(left, right)


# --- To another chamber ---------------------------------------------------------------------

# Whether most of the brood lies in the nursery, that is in another chamber than hers, and she can get there and has room.
func _wants_to_move(world: World) -> bool:
	var nest := world.nest
	var there := nest.floor_below(nest.nursery)
	if crumbs > 0 or nest.is_alarmed or world.raids().is_about() or not nest.plugs.is_empty() or _is_with_her(there):
		return false
	var in_it := 0
	var all := 0
	for larva in world.colony.larvae:
		if larva.scene_id == nest.id:
			all += 1
			in_it += 1 if not larva.is_carried and Brood.is_in_nursery(larva.place, nest) else 0
	if in_it <= all * MOVES_FROM or nest.is_unfit(there):
		return false
	var ends := nest.floor_ends(there)
	if ends.y - ends.x < length() + 0.6:
		return false
	var here := Surface.nearest(nest.terrain, place)
	return not here.is_empty() and nest.way_to_brood.distance_from(here["square"], here["index"]) < INF


func _begin_to_move(world: World) -> void:
	var nest := world.nest
	_find_way(world)
	walker = Ant.new(-1)
	world.movement().place(walker, nest.terrain, place)
	walker.facing_sign = 1 if side > 0.0 else -1
	walker.heading = 0.0 if side > 0.0 else PI
	doing = Doing.MOVING
	_closest = INF
	_stuck_for = 0.0
	_was_led = false
	retinue.clear()
	for keeps in RETINUE:
		var ant := SpatialIndex.nearest_of(nest.ants, place, CALLS_FROM, func(one: Ant) -> bool:
			return one.caste == Ant.Caste.WORKER and not one.is_steered and one.state == Ant.State.IDLE and one.carried == Ant.Carried.NOTHING and one.is_on_surface() \
				and _way.distance_from(one.square, one.segment_index) < INF and not one.id in retinue)
		if ant == null:
			break
		ant.state = Ant.State.ESCORTING
		retinue.append(ant.id)


# Along the walls of the tunnels, until she stands in the nursery.
func _go_on_moving(world: World, dt: float, rng: Rng) -> void:
	var nest := world.nest
	var movement := world.movement()
	_find_way(world)
	var speed := hurry_speed if world.raids().is_about() or nest.is_alarmed else maxf(moves_speed, 0.1)
	if _was_led and _has_room_here(nest):
		_settle_here(world, rng)  # Where the player has left her.
		return
	walker.vigour = 1.0
	var is_there := movement.follow(walker, nest.terrain, _way, dt, speed / movement.full_speed(walker))
	_follow_walker()
	var to_go := _way.distance_from(walker.square, walker.segment_index) if walker.is_on_surface() else _closest
	_stuck_for = 0.0 if to_go < _closest - 0.05 else _stuck_for + dt
	_closest = minf(_closest, to_go)
	_lead(nest, movement, to_go, speed, dt)
	var stands := walker.is_on_surface() and walker.normal.y < -0.9 and absf(wrapf(leans, -PI, PI)) < 0.2
	if stands and (is_there or _is_with_brood(nest) or _stuck_for > GIVES_UP_AFTER):
		_settle_here(world, rng)


func _find_way(world: World) -> void:
	var nest := world.nest
	var wanted := Vector3(nest.nursery.x, nest.nursery.y, nest.terrain.changes())
	if _way == null or wanted.x != _way_is_for.x or wanted.y != _way_is_for.y or (wanted.z != _way_is_for.z and world.is_every(20)):
		_way = DistanceField.to_any(nest.terrain, PackedVector2Array([nest.nursery]), world.movement().step_across_reach, STEPS_ACROSS_LIKE)
		_way_is_for = wanted


func _is_with_brood(nest: NestSim) -> bool:
	var there := nest.floor_below(nest.nursery)
	return absf(there.y - place.y) <= 0.3 and absf(there.x - place.x) <= LENGTH


# From here on this is her chamber. Her own place is at the end of it that is further from the way out.
func _settle_here(world: World, rng: Rng) -> void:
	var nest := world.nest
	place = nest.floor_below(place - Vector2(0.0, 0.2))
	walker = null
	leans = 0.0
	rolled = 1.0
	facing = side
	_was_led = false
	_floor_changes = -1
	_look_at_floor(nest)
	home = Vector2(left + 0.2 if _way_out_from(left, nest) > _way_out_from(right, nest) else right - 0.2, place.y)
	home.x = clampf(home.x, left, right)
	_dismiss(nest)
	_rest(rng)


# Those that went with her have nothing more to do here.
func _dismiss(nest: NestSim) -> void:
	for id in retinue:
		var ant := nest.find_ant(id)
		if ant != null and ant.state == Ant.State.ESCORTING:
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
	retinue.clear()


func _way_out_from(x: float, nest: NestSim) -> float:
	var there := Surface.nearest(nest.terrain, Vector2(x, place.y))
	var nearest := INF
	for entrance in nest.entrances:
		if entrance.way != null and not there.is_empty():
			nearest = minf(nearest, entrance.way.distance_from(there["square"], there["index"]))
	return nearest if nearest < INF else 0.0


# Those who go with her keep their distance, along the way: one goes ahead and the others behind.
func _lead(nest: NestSim, movement: Movement, to_go: float, speed: float, dt: float) -> void:
	for i in range(retinue.size()):
		var ant := nest.find_ant(retinue[i])
		if ant == null or ant.state != Ant.State.ESCORTING or ant.is_steered:
			continue
		var its := _way.distance_from(ant.square, ant.segment_index) if ant.is_on_surface() else INF
		var too_far := its - (to_go - RETINUE[i])
		if its == INF or too_far <= -0.3:
			movement.amble(ant, nest.terrain, 0.0, dt)
		else:
			# Whoever has fallen behind catches up.
			movement.follow(ant, nest.terrain, _way, dt, speed * (1.0 if too_far < 0.3 else 2.2) / movement.full_speed(ant))


# --- What she notices -----------------------------------------------------------------------

func _meets_somebody(nest: NestSim) -> bool:
	return SpatialIndex.nearest_of(nest.ants, mouth(), MEETS_WITHIN,
		func(ant: Ant) -> bool: return (ant.position.x - place.x) * side > MOUTH_AHEAD * size()) != null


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
	if absf(danger.y - place.y) <= HEADROOM * 2.0 and danger.x > left - length() and danger.x < right + length():
		return right if danger.x < place.x else left
	return right if absf(danger.x - left) < absf(danger.x - right) else left


# Whether the way to where she flees to leads right to it.
func _is_in_the_way(danger: Vector2) -> bool:
	return absf(danger.y - place.y) <= HEADROOM * 2.0 and signf(danger.x - place.x) == signf(_goal - place.x) \
		and absf(danger.x - place.x) > length() / 4.0


# --- Her floor ------------------------------------------------------------------------------

# Looks how far she can go, whenever something has been dug or filled in, or she has grown a little. If there is no floor
# left under her, or no room, it is the nearest there is at the same height.
func _look_at_floor(nest: NestSim) -> void:
	var terrain := nest.terrain
	var grown := floori(filled_out * GROWS_BY)
	if terrain.changes() == _floor_changes and grown == _floor_grown:
		return
	_floor_changes = terrain.changes()
	_floor_grown = grown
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
	left = _end_of_floor(terrain, footing, -1.0) + length() / 2.0
	right = _end_of_floor(terrain, footing, 1.0) - length() / 2.0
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
