# sim/swarming.gd
# Young queens with wings (DESIGN.md §8.7). A strong colony raises one or two. When a rain has just stopped on a warm day they
# walk out of the nest and fly off, and one of them founds a nest of her own (Kin).
#
# On the hill winged males from other nests have gathered, and she mates there first. For a while she waits then, because the player can go on as her and fly
# her by the thumb. In the air a bird hunts her. It is seen by its shadow, which glides over the land.
class_name Swarming
extends RefCounted

# The keys this class reads from the "flight" section of data/tuning.json: those that must be above 0, those that may be 0 too, and those that are whole
# numbers.
const ABOVE_ZERO: Array[String] = ["waits_for", "mates_in", "flies_at", "flight_turns", "flies_for", "bird_speed"]
const ZERO_OR_MORE: Array[String] = ["after_rain", "males", "bird_every", "bird_turns", "bird_stoops", "bird_catches"]
const WHOLE: Array[String] = ["males"]
# She stays in the nest for so long after she has come out of her pupa, in seconds.
const WAITS := 15.0
# She takes off so far from the entrance, in tiles, and is out of sight so many seconds later. She
# flies this fast at first, and gets faster by so much every second, in tiles. That is when she flies by herself.
const TAKES_OFF_AT := 2.4
const FLIGHT := 4.0
const FLIES_AT := 2.0
const FASTER := 2.5
# How high she flies, in tiles, how long it takes her to get up there and down again, in seconds, and how fast she gets faster or slower, in tiles a second
# every second. Without a thumb she glides on at this share of her speed. And with less strength than this she does not take off again.
const HIGH := 4.0
const RISES_IN := 1.4
const LANDS_IN := 1.1
const GETS_FASTER := 14.0
const GLIDES := 0.4
const TOO_TIRED := 0.08
# MALES come from so far away, in tiles, and stay within so many tiles of the hole. They see her from so far, and mate when they are so close. When there is
# nobody left to wait for they fly off after so many seconds.
const MALES_FROM := 13.0
const MALES_STAY := 3.4
const MALES_SEE := 6.0
const MATES_WITHIN := 0.95
const MALES_LEAVE_AFTER := 2.5
# THE BIRD begins so far from her, in tiles, and comes from the left or the right, up to so many radians off that: a phone shows more of the land there. When
# it is so far away again it is gone. The time until it comes back varies by these shares.
const BIRD_FROM := 30.0
const BIRD_ASIDE := 0.7
const BIRD_GONE := 38.0
const BIRD_VARIES := Vector2(0.7, 1.3)


# Its shadow on the ground: where that is, in tiles, which way it goes, and whether it goes straight on now.
class Bird:
	var position := Vector2.ZERO
	var bearing := 0.0
	var is_stooping := false


# Whether she can be flown by the player in this game: without the section she flies off by herself on any quiet day.
var is_on := false
var after_rain := 0.0
var waits_for := 1.0
var males := 0
var mates_in := 1.0
var flies_at := 1.0
var flight_turns := 1.0
var flies_for := 1.0
var bird_every := 0.0
var bird_speed := 1.0
var bird_turns := 0.0
var bird_stoops := 0.0
var bird_catches := 0.0
# How long ago it has rained last, in seconds.
var since_rain := INF
# For how much longer she waits on the hill for the player, in seconds. And how long there has been nobody that the males wait for.
var waits := 0.0
var _nobody_for := 0.0
# The bird that hunts her now, or null, and how long it is until one comes, in seconds.
var bird: Bird
var bird_in := 0.0


# Reads and checks the "flight" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(flight_tuning: Dictionary) -> Swarming:
	if not is_tuning_valid(flight_tuning):
		return null
	var swarming := Swarming.new()
	swarming.retune(flight_tuning)
	return swarming


static func is_tuning_valid(flight_tuning: Dictionary) -> bool:
	return flight_tuning.is_empty() or TuningCheck.passes("Swarming", flight_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


# Takes new values between ticks.
func retune(flight_tuning: Dictionary) -> void:
	is_on = not flight_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(flight_tuning[key]))


# DESIGN.md §3.3 step 6, after Defence: she runs from the worm as workers do.
func update(world: World, dt: float, rng: Rng) -> void:
	since_rain = 0.0 if world.weather().rain > 0.0 else since_rain + dt
	var is_time := world.daytime.darkness() == 0.0 and world.seasons().is_warm() and world.weather().rain == 0.0 and not world.nest.is_alarmed and not world.raids().is_about() \
		and (not is_on or not world.weather().is_on or since_rain <= after_rain)
	var awaited: Ant = null  # the young queen that the males come for
	for ant: Ant in world.nest.ants.duplicate():
		if ant.caste != Ant.Caste.WINGED or ant.is_steered or world.founding != null:
			continue
		if ant.state == Ant.State.IDLE and is_time and ant.age > WAITS:
			ant.state = Ant.State.SWARMING
			ant.entrance_id = world.nest.nearest_entrance(ant).id
		elif ant.state == Ant.State.SWARMING and not is_time:
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
		elif ant.state == Ant.State.SWARMING:
			awaited = ant
			if world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt):
				world.go_out(ant)
				waits = waits_for if is_on else 0.0
	var in_the_air: Ant = null
	for ant: Ant in world.surface.ants.duplicate():
		if ant.caste != Ant.Caste.WINGED:
			continue
		if is_on and ant.mated < 1.0:
			awaited = ant
			_mate(ant, world, dt)
		if ant.is_steered:
			if ant.altitude > 0.0:
				_steer(ant, world, dt)
				in_the_air = ant
		elif ant.altitude > 0.0 and ant.flight <= 0.0:
			_glide_down(ant, world, dt)  # The player has let go of her up there.
		elif world.founding == null and not ant.is_wingless:
			ant.state = Ant.State.SWARMING
			waits -= dt
			if is_on and ant.flight <= 0.0 and (waits > 0.0 or ant.mated < 1.0):
				_stay_on_hill(ant, world, dt, rng)
			else:
				_fly(ant, world, dt)
	if is_on:
		_gather(awaited, world, dt, rng)
		_hunt(in_the_air if in_the_air in world.surface.ants else null, world, dt, rng)


# The young queen that the player can go on as now, or null: she has come out of the nest, and has not flown yet.
func offered(world: World) -> Ant:
	if not is_on or world.possessed_id < 0:
		return null
	for ant in world.surface.ants:
		if ant.caste == Ant.Caste.WINGED and not ant.is_steered and ant.altitude <= 0.0 and ant.id != world.possessed_id and waits > 0.0:
			return ant
	return null


# Whether one can be sent out for trying things out: there is none yet.
func can_send(world: World) -> bool:
	return is_on and world.founding == null and not world.living_ants().any(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WINGED)


# What the button does for a young queen by the player's thumb, until she is on ground of her own (Founding).
func deed_for(ant: Ant, world: World) -> Handling.Deed:
	if ant.altitude > 0.0:
		return Handling.Deed.NONE if ant.is_landing else Handling.Deed.LAND
	if world.founding != null:
		return world.founding.deed_for(ant, world)
	if ant.scene_id != SceneSim.SceneId.SURFACE:
		return Handling.Deed.NONE
	if ant.mated >= 1.0 and not ant.is_wingless and Kin.can_begin_nest(ant, world):
		return Handling.Deed.SHED_WINGS  # Here she could have a nest of her own.
	return Handling.Deed.TAKE_OFF if ant.mated >= 1.0 and ant.wing_strength > TOO_TIRED and not ant.is_wingless else Handling.Deed.NONE


func take_off(ant: Ant, world: World) -> void:
	ant.altitude = 0.01
	ant.is_landing = false
	ant.air_speed = world.movement().crawl_speed
	bird_in = bird_every
	world.report(SimEvent.Type.QUEEN_TOOK_OFF, ant.scene_id, ant.position, ant.id)


func land(ant: Ant) -> void:
	ant.is_landing = true


func _fly(ant: Ant, world: World, dt: float) -> void:
	var from := world.surface.entrance_of(ant).place
	if ant.flight <= 0.0 and ant.position.distance_to(from) < TAKES_OFF_AT:
		ant.wanted_bearing = Vector2(world.kin_side, 0.35).angle()
		world.movement().walk(ant, 0.7, dt, world.surface)
		return
	ant.flight += dt
	ant.altitude = minf(ant.flight / RISES_IN, 1.0) * HIGH
	ant.bearing = rotate_toward(ant.bearing, Vector2(world.kin_side, -0.5).angle(), 2.0 * dt)
	ant.position += Vector2.from_angle(ant.bearing) * (FLIES_AT + FASTER * ant.flight) * dt
	if ant.flight >= FLIGHT:
		world.surface.ants.erase(ant)
		world.flown += 1
		world.report(SimEvent.Type.QUEEN_FLEW, world.surface.id, ant.position, ant.id)


# --- On the hill --------------------------------------------------------------------------------

# She walks about beside the hole for as long as she waits.
func _stay_on_hill(ant: Ant, world: World, dt: float, rng: Rng) -> void:
	_walk_about(ant, world.surface.entrance_of(ant).place, TAKES_OFF_AT, 0.35, world, dt, rng)


# Goes this way and that, within so many tiles of a place.
func _walk_about(ant: Ant, around: Vector2, within: float, share: float, world: World, dt: float, rng: Rng) -> void:
	if ant.stride_left <= 0.0:
		ant.stride_left = rng.float_between(0.4, 1.6)
		ant.wanted_bearing = ant.bearing + rng.float_between(-1.4, 1.4)
	if ant.position.distance_to(around) > within:
		ant.wanted_bearing = (around - ant.position).angle()
	elif ant.position.distance_to(around) < 1.1:
		ant.wanted_bearing = (ant.position - around).angle()  # Not into the hole.
	world.movement().walk(ant, share, dt, world.surface)


# As long as one of the males is with her she gets on with it.
func _mate(queen: Ant, world: World, dt: float) -> void:
	if males <= 0:
		queen.mated = 1.0  # Nobody comes in this game, so she need not wait for anybody.
		return
	if queen.altitude > 0.0 or not world.surface.strangers.any(func(male: Ant) -> bool: return male.caste == Ant.Caste.MALE and male.altitude <= 0.0 \
			and male.position.distance_to(queen.position) <= MATES_WITHIN):
		return
	queen.mated = minf(queen.mated + dt / mates_in, 1.0)
	if queen.mated >= 1.0:
		world.report(SimEvent.Type.QUEEN_MATED, queen.scene_id, queen.position, queen.id)


# The males fly in when a young queen is on her way out, run to her as soon as they see her, and fly off when there is none left.
func _gather(queen: Ant, world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	var here := surface.strangers.filter(func(one: Ant) -> bool: return one.caste == Ant.Caste.MALE)
	if queen != null and here.is_empty():
		for i in range(males):
			var male := Ant.new(world.take_stranger_id())
			male.caste = Ant.Caste.MALE
			male.scene_id = surface.id
			male.entrance_id = queen.entrance_id
			var hill := surface.entrances[queen.entrance_id].place
			var way := rng.float_between(-PI, PI)
			male.position = (hill + Vector2.from_angle(way) * MALES_FROM * rng.float_between(0.8, 1.5)).clamp(Vector2.ZERO, surface.size)
			male.bearing = (hill - male.position).angle()
			male.altitude = HIGH
			surface.strangers.append(male)
	_nobody_for = 0.0 if queen != null else _nobody_for + dt
	for male: Ant in here:
		var hill := surface.entrance_of(male).place
		if _nobody_for > MALES_LEAVE_AFTER:
			male.flight += dt
			male.altitude = minf(male.altitude + HIGH / RISES_IN * dt, HIGH)
			male.position += Vector2.from_angle(male.bearing) * (FLIES_AT + FASTER * male.flight) * dt
			if male.flight >= FLIGHT:
				surface.strangers.erase(male)
		elif male.altitude > 0.0:
			# In from the side, and down beside the hole.
			var to := hill - male.position
			male.bearing = rotate_toward(male.bearing, to.angle(), 3.0 * dt)
			male.position += Vector2.from_angle(male.bearing) * flies_at * 0.5 * dt
			if to.length() < MALES_STAY:
				male.altitude = maxf(male.altitude - HIGH / LANDS_IN * dt, 0.0)
		elif queen != null and queen.scene_id == surface.id and queen.altitude <= 0.0 and male.position.distance_to(queen.position) < MALES_SEE:
			var to := queen.position - male.position
			male.wanted_bearing = to.angle()
			if to.length() > MATES_WITHIN * 0.75:
				world.movement().walk(male, 0.8, dt, surface)
			else:
				male.bearing = rotate_toward(male.bearing, male.wanted_bearing, 4.0 * dt)
		else:
			_walk_about(male, hill, MALES_STAY, 0.5, world, dt, rng)


# --- In the air ---------------------------------------------------------------------------------

# One tick by the thumb. She turns in a curve and never stops: without a thumb she glides on.
func _steer(ant: Ant, world: World, dt: float) -> void:
	ant.wing_strength = maxf(ant.wing_strength - dt / flies_for, 0.0)
	if ant.wing_strength <= 0.0:
		ant.is_landing = true
	var pull := minf(ant.move_intent.length(), 1.0)
	if pull > 0.0:
		ant.wanted_bearing = ant.move_intent.angle()
	ant.bearing = wrapf(rotate_toward(ant.bearing, ant.wanted_bearing, flight_turns * dt), -PI, PI)
	ant.air_speed = move_toward(ant.air_speed, flies_at * lerpf(GLIDES, 1.0, pull), GETS_FASTER * dt)
	_go_on_in_air(ant, world, dt)


# Nobody steers her any more, so she comes down.
func _glide_down(ant: Ant, world: World, dt: float) -> void:
	ant.is_landing = true
	_go_on_in_air(ant, world, dt)


func _go_on_in_air(ant: Ant, world: World, dt: float) -> void:
	ant.altitude = clampf(ant.altitude - dt * HIGH / LANDS_IN if ant.is_landing else ant.altitude + dt * HIGH / RISES_IN, 0.0, HIGH)
	ant.position = (ant.position + Vector2.from_angle(ant.bearing) * ant.air_speed * dt).clamp(Vector2.ZERO, world.surface.size)
	if ant.altitude > 0.0:
		return
	ant.is_landing = false
	ant.air_speed = 0.0
	ant.position = world.surface.beside_trunks(ant.position, ant.bearing)
	if world.surface.plants != null:
		ant.position = world.surface.plants.beside_stems(ant.position, ant.bearing)
	ant.wanted_bearing = ant.bearing
	waits = waits_for  # If the player leaves her here she does not fly off at once.
	world.report(SimEvent.Type.QUEEN_LANDED, ant.scene_id, ant.position, ant.id)


# The bird makes for where she will be, but it cannot turn as sharply as she can. When she is on the ground it flies on.
func _hunt(prey: Ant, world: World, dt: float, rng: Rng) -> void:
	if bird == null:
		if prey == null or prey.is_landing or bird_every <= 0.0:
			return
		bird_in -= dt
		if bird_in > 0.0:
			return
		bird = Bird.new()
		bird.position = prey.position + Vector2.from_angle((0.0 if rng.next_float() < 0.5 else PI) + rng.float_between(-BIRD_ASIDE, BIRD_ASIDE)) * BIRD_FROM
		bird.bearing = (prey.position - bird.position).angle()
		world.report(SimEvent.Type.BIRD_CAME, world.surface.id, bird.position)
	if prey == null:
		bird.is_stooping = true
	elif not bird.is_stooping:
		var way := (_where_it_meets(prey) - bird.position).angle()
		bird.is_stooping = prey.position.distance_to(bird.position) <= bird_stoops
		bird.bearing = way if bird.is_stooping else rotate_toward(bird.bearing, way, bird_turns * dt)
	bird.position += Vector2.from_angle(bird.bearing) * bird_speed * dt
	if prey != null and prey.position.distance_to(bird.position) <= bird_catches:
		world.report(SimEvent.Type.QUEEN_CAUGHT, prey.scene_id, prey.position, prey.id)
		world.lose_young_queen(prey)
		prey = null
	var middle := prey.position if prey != null else world.surface.size / 2.0
	var is_gone := bird.position.distance_to(middle) > BIRD_GONE if prey != null else not Rect2(Vector2.ZERO, world.surface.size).grow(BIRD_FROM / 2.0).has_point(bird.position)
	if bird.is_stooping and is_gone:
		bird = null
		bird_in = bird_every * rng.float_between(BIRD_VARIES.x, BIRD_VARIES.y)


# Where she will be when the bird gets there, if she flies on as she does now.
func _where_it_meets(prey: Ant) -> Vector2:
	var flies := Vector2.from_angle(prey.bearing) * prey.air_speed
	var to := prey.position - bird.position
	# How long it takes until both have come to the same place: |to + flies * t| = bird_speed * t.
	var a := bird_speed * bird_speed - flies.length_squared()
	var b := to.dot(flies)
	var takes := to.length() / bird_speed if a <= 0.0 else (b + sqrt(b * b + a * to.length_squared())) / a
	return prey.position + flies * takes
