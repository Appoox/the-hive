# sim/climbing.gd
# Ants up on plants (DESIGN.md §10.10): along stems and twigs and out onto the leaves (Limbs), on top of them and below. An ant is on one limb
# at a time, so far along it and on one side of it, and where another grows out of that it may go on there.
#
# Whoever steers one sees the plant from the side, and a little from above (game/nest_view/leaning.gd). So a drag goes along whatever limb it
# points along in that picture: up the stem, out to the tip of a leaf, or through a leaf to its other side.
#
# Workers climb by themselves for seeds that are ripe. They carry one down, and some let others fall for those below.
class_name Climbing
extends RefCounted

# What a worker climbs a plant for: a ripe seed, a stem that somebody has begun to gnaw at (Cutting), a drop of nectar (Nectar), aphids (Aphids), or to
# set down one of those that it has in its jaws. Or a piece of a leaf (Harvest).
enum Errand { SEED, NOTCH, NECTAR, HERD, SETTLE, LEAF }

# What WorldState leaves out: what plants look like is worked out again as somebody climbs one.
const NOT_KEPT: Array[String] = ["_limbs", "_limbs_for"]
# The keys this class reads from the "climbing" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["pace", "goes_round_in", "fruit_reach"]
const ZERO_OR_MORE: Array[String] = ["fetchers", "sees_seeds_from", "lets_fall"]

# From how far above the ground one looks at a plant that somebody climbs, in radians. That is part of the rules because a drag on the screen
# is a way in space by it.
const LOOKS_DOWN := deg_to_rad(24.0)
# A plant that is smaller than this, as a share of what it can get to, carries nobody.
const CARRIES_FROM := 0.3
# How close an ant has to get to where a plant without a stem comes out of the ground, in tiles, and to a stem beside that.
const GETS_ON_WITHIN := 0.3
const BESIDE_STEM := 0.14
# How straight the thumb has to pull there, as a cosine: 30 degrees to either side.
const STRAIGHT_AT := 0.86
# An ant can go over from one limb to another within this many tiles of where they meet, and from one stalk to the next near the ground.
const FORK_REACH := 0.3
const NEXT_STALK := 0.5
# The drag has to point along the other one so much better, and at least so well, as a cosine. After that it keeps to it for a moment, in
# seconds.
const BETTER_BY := 0.12
const WELL_ENOUGH := 0.5
const KEEPS_TO_IT := 0.25
# A drag that points this much down, as a sine, leads off the plant at its foot, and puts the ant down so far from it, in tiles.
const DOWN_FROM := 0.35
const STEPS_OFF := 0.12
# A limb that is seen end on hardly moves anybody. Below this much of its length it counts as that.
const END_ON := 0.12
# When the thumb has turned this far, in radians, since the ant got on, the drag means what it says again.
const TURNED := 1.0
# An ant hangs if its back points down by at least this much, and is pulled down if the drag does by at least that.
const HANGS := -0.35
const PULLED_DOWN := 0.75
# How often it is looked for somebody who could climb for seeds, and after how long one gives up, both in seconds.
const LOOKS_EVERY := 1.0
const PATIENCE := 60.0
const HALF_THICK := 0.02
# While it turns around its hind legs the middle of its body is so far ahead of them, in tiles.
const STANDS_AHEAD := 0.16
const NOBODY := -1

# How fast an ant is on a plant, against how fast it is on the ground, and how long the thumb has to push it against a leaf until it goes
# round to the other side, in seconds.
var pace := 1.0
var goes_round_in := 1.0
# From how far it takes a seed off the plant, in tiles.
var fruit_reach := 1.0
# How many workers climb for seeds at a time, from how far they see that there are any, in tiles, and how likely each is to let some fall.
var fetchers := 0.0
var sees_seeds_from := 0.0
var lets_fall := 0.0
var is_on := false

var _limbs: Dictionary[int, Limbs] = {}
var _limbs_for: Dictionary[int, Array] = {}
var _until_look := LOOKS_EVERY


# Reads and checks the "climbing" tuning section. Without one nobody climbs. Returns null after push_error if anything is missing or out of
# range.
static func from_dict(climbing_tuning: Dictionary) -> Climbing:
	if not is_tuning_valid(climbing_tuning):
		return null
	var climbing := Climbing.new()
	climbing.retune(climbing_tuning)
	return climbing


static func is_tuning_valid(climbing_tuning: Dictionary) -> bool:
	return climbing_tuning.is_empty() or TuningCheck.passes("Climbing", climbing_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(climbing_tuning: Dictionary) -> void:
	is_on = not climbing_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(climbing_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	var plants := world.surface.plants
	if not is_on or plants == null:
		return
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_EVERY
		_send(world)
	for ant: Ant in world.surface.ants.duplicate():
		if ant.plant_id == NOBODY:
			if ant.is_steered:
				_may_get_on(ant, world)
			elif ant.state == Ant.State.CLIMBING:
				_walk_there(ant, world, dt, rng)
			continue
		if ant.fall_speed > 0.0:
			_fall_on(ant, world, dt)
			continue
		var plant := plants.find(ant.plant_id)
		if plant == null or (not ant.is_steered and ant.state != Ant.State.CLIMBING):
			fall(ant, world)  # The plant is gone, or the ant has something more urgent to do and lets go.
			continue
		var limbs := limbs_of(plant, world)
		if limbs.find(ant.limb) == null:
			fall(ant, world)  # The leaf that it was on has come down.
			continue
		ant.keeps_to_it = maxf(ant.keeps_to_it - dt, 0.0)
		var speed := world.movement().full_speed(ant) * pace
		if ant.is_steered:
			if ant.strokes_due > 0:
				world.cutting().gnaw(ant, limbs, plant, ant.strokes_due, world)
				ant.strokes_due = 0
				if ant.plant_id == NOBODY or ant.fall_speed > 0.0:
					continue
				limbs = limbs_of(plant, world)
			_crawl(ant, limbs, plant, _drag(ant), speed, dt, world)
		else:
			_fetch(ant, limbs, plant, speed, dt, world, rng)
		if ant.plant_id != NOBODY and ant.fall_speed <= 0.0:
			_settle(ant, limbs_of(plant, world), plant)
	for id: int in _limbs.keys():
		if not world.surface.ants.any(func(ant: Ant) -> bool: return ant.plant_id == id) and not world.surface.hunters.any(func(one: Aphids.Hunter) -> bool: return one.plant_id == id and not one.is_off):
			_limbs.erase(id)
			_limbs_for.erase(id)


# The limbs of a plant as it is now.
func limbs_of(plant: Plant, world: World) -> Limbs:
	var year := world.seasons().year if world.seasons().is_on else 1.5
	var now := [plant.grown >= Plant.BLOOMS_FROM, roundi(year * 40.0), plant.full, plant.seeds, plant.has_carried, roundi(plant.leaves * 24.0), roundi(plant.limpness() * 12.0),
		plant.is_dying, world.surface.plants.widest, plant.cuts]
	if not _limbs.has(plant.id) or _limbs_for[plant.id] != now:
		_limbs[plant.id] = Limbs.of(plant, year, world.surface.plants.widest / 2.0)
		_limbs_for[plant.id] = now
	return _limbs[plant.id]


# Where a way in space goes in the picture that one sees of a plant: x to the right, y down.
static func seen(way: Vector3) -> Vector2:
	return Vector2(way.x, way.y * sin(LOOKS_DOWN) - way.z * cos(LOOKS_DOWN))


# How much nearer to whoever looks on from the side something is that is so far away in this direction, in tiles.
static func nearer(way: Vector3) -> float:
	return way.y * cos(LOOKS_DOWN) + way.z * sin(LOOKS_DOWN)


# Whether an ant that is up on a plant is over its leaves as seen from above: on top of one, or on a blossom, and not on the stem or below.
static func is_on_top(ant: Ant) -> bool:
	return ant.limb_side > 0 and floori(ant.limb / 1000.0) in [Limbs.Part.LEAF, Limbs.Part.HEAD]


# Which way is up for an ant on the first side of a limb: out of the upper side of a leaf, and to the right of a stem.
static func out_of(limb: Limbs.Limb, along: float) -> Vector3:
	var way := limb.way_at(along)
	var up := Vector3(1.0, 0.0, 0.0) if absf(way.z) > 0.9 else Vector3(0.0, 0.0, 1.0)
	return (up - way * way.dot(up)).normalized()


# --- Getting on and off -----------------------------------------------------------------------------

# Whether the plant is large enough to carry somebody.
static func carries(plant: Plant) -> bool:
	return plant.grown >= CARRIES_FROM


# The player's ant gets onto a plant that the thumb pulls it against.
func _may_get_on(ant: Ant, world: World) -> void:
	if ant.move_intent.length() < 0.3 or ant.insect_id >= 0 or ant.burden != null:
		return
	for plant: Plant in world.surface.plants.near(ant.position, GETS_ON_WITHIN + Plants.THICKEST + Plants.HALF_ANT):
		var off := plant.place - ant.position
		var within := plant.stem() + Plants.HALF_ANT + BESIDE_STEM if plant.stem() > 0.0 else GETS_ON_WITHIN
		if carries(plant) and off.length() <= within and (off.length() < 0.05 or off.normalized().dot(ant.move_intent.normalized()) >= STRAIGHT_AT):
			get_on(ant, plant, world)
			return


func get_on(ant: Ant, plant: Plant, world: World) -> void:
	var limbs := limbs_of(plant, world)
	var from := ant.position - plant.place
	var drag := ant.move_intent.normalized() if ant.is_steered else Vector2.UP
	var found: Limbs.Limb = null
	var best := -INF
	for limb in limbs.all:
		if limb.parent != -1:
			continue
		# A stem before any leaf, and of several stalks the nearest. Otherwise whichever goes furthest where the thumb pulls: one that leads away
		# from whoever looks on is seen short.
		var worth := 10.0 - from.distance_to(Vector2(limb.points[0].x, limb.points[0].y) * plant.grown) if limb.part == Limbs.Part.STEM \
			else drag.dot(seen(limb.point_at(1.0) - limb.points[0]))
		if worth > best:
			best = worth
			found = limb
	if found == null:
		return
	ant.plant_id = plant.id
	ant.limb = found.id
	ant.limb_at = minf(0.04 / found.length(), 0.5)
	ant.limb_side = 1 if from.x >= 0.0 or found.is_flat() else -1
	ant.limb_way = 1
	ant.keeps_to_it = 0.0
	ant.goes_round_for = 0.0
	# Whoever walks up to a stem from behind it pulls down, and that would lead straight off again. Until the thumb turns or lifts the drag
	# means what it meant: go on up.
	ant.drag_on = ant.move_intent.normalized() if ant.is_steered else Vector2.ZERO
	_settle(ant, limbs, plant)


# What the thumb means to an ant on a plant.
func _drag(ant: Ant) -> Vector2:
	if ant.drag_on != Vector2.ZERO:
		if ant.move_intent.length() < 0.05 or absf(ant.drag_on.angle_to(ant.move_intent)) > TURNED:
			ant.drag_on = Vector2.ZERO
		elif ant.drag_on.y > -0.5:
			return Vector2(0.0, -ant.move_intent.length())
	return ant.move_intent


# It steps off at the foot of the plant, to this side as seen from there.
func _get_off(ant: Ant, plant: Plant, drag: Vector2, world: World) -> void:
	var out := drag.normalized() if drag != Vector2.ZERO else Vector2.DOWN
	_leave(ant)
	ant.position = (plant.place + out * (plant.stem() + Plants.HALF_ANT + STEPS_OFF)).clamp(Vector2.ZERO, world.surface.size)
	ant.bearing = out.angle()
	ant.wanted_bearing = ant.bearing


# It lets go and falls, from wherever it is. That hurts nobody who is so light. On the way it turns until its feet are down.
func fall(ant: Ant, world: World) -> void:
	var level := Vector2(ant.perch_ahead.x, ant.perch_ahead.y)
	if level.length() < 0.1:
		level = Vector2.from_angle(ant.bearing)
	ant.perch_ahead = Vector3(level.x, level.y, 0.0).normalized()
	ant.perch_up = Vector3(0.0, 0.0, 1.0)
	ant.bearing = level.angle()
	ant.wanted_bearing = ant.bearing
	ant.limb = NOBODY
	ant.is_slicing = false
	ant.goes_round_for = 0.0
	ant.lets_go_for = 0.0
	ant.fall_speed = world.movement().gravity * Movement.START_OF_FALL


func _fall_on(ant: Ant, world: World, dt: float) -> void:
	ant.fall_speed = minf(ant.fall_speed + world.movement().gravity * dt, Movement.FASTEST_FALL)
	ant.perch.z -= ant.fall_speed * dt
	if ant.perch.z > 0.0:
		return
	_leave(ant)
	ant.position = world.surface.plants.beside_stems(ant.position.clamp(Vector2.ZERO, world.surface.size))
	if ant.state == Ant.State.CLIMBING:
		world.foraging().take_over(ant)


func _leave(ant: Ant) -> void:
	ant.plant_id = NOBODY
	ant.errand = Errand.SEED
	ant.is_slicing = false
	ant.arc_due = 0.0
	ant.drag_on = Vector2.ZERO
	ant.goes_round_for = 0.0
	ant.lets_go_for = 0.0
	ant.fall_speed = 0.0


# Works out where in space it is now, and above which place on the ground.
func _settle(ant: Ant, limbs: Limbs, plant: Plant) -> void:
	var limb := limbs.find(ant.limb)
	if limb == null:
		return  # It has just been cut off, and the ant falls on the next tick.
	var out := out_of(limb, ant.limb_at) * ant.limb_side
	var thick := limb.half_width * plant.grown if not limb.is_flat() else HALF_THICK
	ant.perch = limb.point_at(ant.limb_at) * plant.grown + out * thick
	ant.perch_up = out
	ant.perch_ahead = limb.way_at(ant.limb_at) * ant.limb_way
	if ant.is_slicing:
		_turn_around_hind_legs(ant, limb, plant, out)
	ant.position = plant.place + Vector2(ant.perch.x, ant.perch.y)
	# From above it is seen to go that way, or if it goes straight up to face the stem.
	var level := Vector2(ant.perch_ahead.x, ant.perch_ahead.y)
	ant.bearing = level.angle() if level.length() > 0.2 else Vector2(-out.x, -out.y).angle()
	ant.wanted_bearing = ant.bearing


# While it slices through a leaf (Cutting) its hind feet stand at the edge, or in the middle if it cuts right across, and it turns around them:
# from back along the leaf by way of its middle to ahead along it.
func _turn_around_hind_legs(ant: Ant, limb: Limbs.Limb, plant: Plant, out: Vector3) -> void:
	var way := limb.way_at(ant.slice_at)
	var inward := -Cutting.across(limb, ant.slice_at) * (ant.slice_side if ant.slice_side != 0 else 1)
	var turned := ant.sliced / Cutting.HALF_ROUND * PI
	ant.perch_ahead = (-way * cos(turned) * ant.slice_way + inward * sin(turned)).normalized()
	var edge := limb.point_at(ant.slice_at) - inward * Cutting.width_at(limb, plant.species, ant.slice_at) * absf(ant.slice_side)
	ant.perch = edge * plant.grown + out * HALF_THICK + ant.perch_ahead * STANDS_AHEAD


# --- Along the limbs ---------------------------------------------------------------------------------

# One tick of the player's ant on a plant.
func _crawl(ant: Ant, limbs: Limbs, plant: Plant, drag: Vector2, speed: float, dt: float, world: World) -> void:
	if world.cutting().slices(ant, limbs, plant, dt, world) or ant.fall_speed > 0.0:
		return
	var strength := minf(drag.length(), 1.0)
	if strength < 0.05:
		ant.goes_round_for = 0.0
		ant.lets_go_for = 0.0
		return
	drag = drag.normalized()
	var limb := limbs.find(ant.limb)
	var pull := _pull_along(limb, ant.limb_at, drag)
	if ant.keeps_to_it <= 0.0 and _goes_over(ant, limb, limbs, plant, drag, pull):
		return
	if _lets_go(ant, limb, drag, pull, world.movement().lets_go_in, dt):
		fall(ant, world)
		return
	if _goes_round(ant, limb, drag, pull, dt):
		return
	if limb.parent == -1 and ant.limb_at <= 0.001 and drag.y >= DOWN_FROM and ant.drag_on == Vector2.ZERO and pull <= 0.0:
		_get_off(ant, plant, drag, world)
		return
	_move(ant, limb, plant, pull * strength * speed * dt)
	if pull < 0.0 and ant.limb_at <= 0.0 and limb.parent != -1:
		# Back where a leaf or a twig grows out it steps over to what that grows out of, wherever the thumb points then.
		var root := limbs.find(limb.parent)
		ant.limb_side = _side_on(root, limb, limbs, ant)
		ant.limb = root.id
		ant.limb_at = limb.at
		ant.keeps_to_it = KEEPS_TO_IT


func _move(ant: Ant, limb: Limbs.Limb, plant: Plant, distance: float) -> void:
	if absf(distance) > 1e-5:
		ant.limb_way = 1 if distance > 0.0 else -1
	ant.limb_at = clampf(ant.limb_at + distance / maxf(limb.length() * plant.grown, 0.05), 0.0, 1.0)


# How well a drag points along a limb where the ant is, from -1 for back along it to 1.
func _pull_along(limb: Limbs.Limb, along: float, drag: Vector2) -> float:
	var way := seen(limb.way_at(along))
	return drag.dot(way.normalized()) if way.length() > END_ON else 0.0


# Goes over to another limb if it is at a fork and the drag points along that one better. Returns whether it has.
func _goes_over(ant: Ant, limb: Limbs.Limb, limbs: Limbs, plant: Plant, drag: Vector2, pull: float) -> bool:
	# On the way that it is on there may be nothing left.
	var stays := absf(pull) if (pull > 0.0 and ant.limb_at < 0.995) or (pull < 0.0 and ant.limb_at > 0.005) else 0.0
	var best := maxf(stays + BETTER_BY, WELL_ENOUGH)
	var goes_to: Limbs.Limb = null
	var there := 0.0
	var goes_way := 1
	for other in limbs.all:
		if other == limb:
			continue
		var at := _meets(limb, ant.limb_at, other, limbs, plant.grown)
		if at < 0.0:
			continue
		for way: int in [1, -1]:
			if (way > 0 and at > 0.97) or (way < 0 and at < 0.03):
				continue
			var worth := _pull_along(other, at, drag) * way
			if worth > best:
				best = worth
				goes_to = other
				there = at
				goes_way = way
	if goes_to == null:
		return false
	ant.limb_side = _side_on(goes_to, limb, limbs, ant)
	ant.limb = goes_to.id
	ant.limb_at = there
	ant.limb_way = goes_way
	ant.keeps_to_it = KEEPS_TO_IT
	return true


# How far along `other` an ant would be that goes over to it from this far along `limb`, as a share, or -1 if they do not meet there.
func _meets(limb: Limbs.Limb, along: float, other: Limbs.Limb, limbs: Limbs, grown: float) -> float:
	if other.parent == limb.id:
		return other.joins_at if absf(other.at - along) * limb.length() * grown <= FORK_REACH else -1.0
	if limb.parent == other.id:
		return limb.at if absf(limb.joins_at - along) * limb.length() * grown <= FORK_REACH else -1.0
	if limb.parent == -1 and other.parent == -1 and along * limb.length() * grown <= FORK_REACH:
		return 0.0 if limb.points[0].distance_to(other.points[0]) * grown <= NEXT_STALK else -1.0
	# Two that grow out of the same place.
	if limb.parent != -1 and limb.parent == other.parent and absf(limb.joins_at - along) * limb.length() * grown <= FORK_REACH:
		var parent := limbs.find(limb.parent)
		return other.joins_at if absf(other.at - limb.at) * parent.length() * grown <= FORK_REACH else -1.0
	return -1.0


# On which side of a limb an ant comes out that goes over to it: on top of a leaf, below a blossom, whose stalk is there, and on the side of a
# stem that the leaf was on.
func _side_on(goes_to: Limbs.Limb, from: Limbs.Limb, limbs: Limbs, ant: Ant) -> int:
	if goes_to.part == Limbs.Part.HEAD:
		return -1
	if goes_to.is_flat():
		return 1
	if from.is_flat() and from.parent == goes_to.id:
		var root := limbs.find(from.parent)
		return 1 if from.point_at(0.5).x >= root.point_at(from.at).x else -1
	return ant.limb_side


# An ant that hangs below something, or has got to the tip of it, lets go when the thumb pulls it down for a moment, as from a ceiling in the
# nest (Movement). So however one has got up there, pulling down always gets one to the ground. Returns whether it lets go now.
func _lets_go(ant: Ant, limb: Limbs.Limb, drag: Vector2, pull: float, after: float, dt: float) -> bool:
	var hangs := out_of(limb, ant.limb_at).z * ant.limb_side <= HANGS and absf(pull) < 0.7
	var is_at_tip := ant.limb_at >= 0.995 and pull > 0.0
	if after <= 0.0 or drag.y < PULLED_DOWN or not (hangs or is_at_tip):
		ant.lets_go_for = 0.0
		return false
	ant.lets_go_for += dt
	return ant.lets_go_for >= after


# Pushed against what it is on, it goes round to the other side after a moment. Returns whether it does nothing else meanwhile.
func _goes_round(ant: Ant, limb: Limbs.Limb, drag: Vector2, pull: float, dt: float) -> bool:
	var through := seen(-out_of(limb, ant.limb_at) * ant.limb_side)
	if absf(pull) > 0.7 or through.length() < END_ON or drag.dot(through.normalized()) < 0.72:
		ant.goes_round_for = 0.0
		return false
	ant.goes_round_for += dt
	if ant.goes_round_for >= goes_round_in:
		ant.goes_round_for = 0.0
		ant.limb_side *= -1
	return true


# --- Seeds --------------------------------------------------------------------------------------------

# Whether there is anything ripe on it to take.
func is_ripe(plant: Plant, world: World) -> bool:
	var year := world.seasons().year if world.seasons().is_on else 1.5
	return plant.seeds > 0 and plant.crumb() >= 0 and not plant.is_dying and year >= Plant.RIPENS[plant.species].x and carries(plant)


# The number of the seed that is nearest to this ant, no further than it can reach, or -1. In an ear one is as good as another.
func seed_near(ant: Ant, world: World) -> int:
	var plant := world.surface.plants.find(ant.plant_id) if ant.plant_id != NOBODY and world.surface.plants != null else null
	if plant == null or ant.fall_speed > 0.0 or not is_ripe(plant, world):
		return -1
	var limbs := limbs_of(plant, world)
	var found := -1
	var reach := fruit_reach
	var hanging := plant.hanging()
	if limbs.fruits.is_empty():
		for ear in limbs.of_part(Limbs.Part.EAR):
			if not ear.is_empty and (ear.id == ant.limb or ear.point_at(0.7).distance_to(ant.perch / plant.grown) * plant.grown <= reach):
				return hanging[-1]
		return -1
	for i in hanging:
		var off := (limbs.fruits[i] * plant.grown).distance_to(ant.perch)
		if off <= reach:
			reach = off
			found = i
	return found


# The ant takes this one off the plant into its jaws. Returns what it is of.
func pick(ant: Ant, number: int, world: World) -> int:
	var plant := world.surface.plants.find(ant.plant_id)
	take_off(plant, number)
	return plant.crumb()


static func take_off(plant: Plant, number: int) -> void:
	plant.picked.append(number)
	plant.seeds -= 1


# --- Workers ------------------------------------------------------------------------------------------

# Finds somebody who is looking for food near a plant that has something ripe on it.
func _send(world: World) -> void:
	var surface := world.surface
	if fetchers < 1.0 or surface.is_winter or world.weather().pours() > 0.0:
		return
	# Those who look after aphids stay up there for long, and are not counted. Neither are those who cut leaves.
	if surface.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.CLIMBING and ant.errand < Errand.HERD).size() >= roundi(fetchers):
		return
	for ant in surface.ants:
		if ant.is_steered or ant.state != Ant.State.FORAGING or ant.carried != Ant.Carried.NOTHING or ant.caste != Ant.Caste.WORKER:
			continue
		for plant: Plant in surface.plants.near(ant.position, sees_seeds_from):
			# If there are ripe seeds as well some go for those and some for the nectar.
			var is_any_ripe := is_ripe(plant, world) and not world.nest.lives_on_fungus
			var is_sweet := world.nectar().has_some(plant) and carries(plant) and world.foods().is_thirsty(ant, world.colony) and (ant.id % 2 == 0 or not is_any_ripe)
			if (is_sweet or is_any_ripe) and not surface.ants.any(func(other: Ant) -> bool: return other.climbs_for == plant.id and other.state == Ant.State.CLIMBING and other.errand < Errand.HERD):
				ant.state = Ant.State.CLIMBING
				ant.climbs_for = plant.id
				ant.errand = Errand.NECTAR if is_sweet else Errand.SEED
				ant.work_left = PATIENCE
				ant.seed_wanted = -1
				return


# This one goes up this plant for something else than a seed.
func send(ant: Ant, plant: Plant, errand: Errand) -> void:
	ant.state = Ant.State.CLIMBING
	ant.climbs_for = plant.id
	ant.errand = errand
	ant.work_left = PATIENCE
	ant.seed_wanted = -1


# On the ground: up to the plant that it wants to climb.
func _walk_there(ant: Ant, world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	var plant := surface.plants.find(ant.climbs_for)
	ant.work_left -= dt
	if plant == null or ant.work_left <= 0.0 or (ant.carried != Ant.Carried.NOTHING and ant.errand != Errand.SETTLE) or not _is_worth_it(ant, plant, world):
		ant.state = Ant.State.RETURNING if ant.has_food() or ant.work_left <= 0.0 else Ant.State.FORAGING
		ant.errand = Errand.SEED
		return
	var off := plant.place - ant.position
	if off.length() <= maxf(plant.stem() + Plants.HALF_ANT + BESIDE_STEM, GETS_ON_WITHIN):
		get_on(ant, plant, world)
		if ant.plant_id != NOBODY and ant.errand == Errand.NECTAR:
			_choose_drop(ant, limbs_of(plant, world), plant)
		elif ant.plant_id != NOBODY and ant.errand == Errand.SEED:
			_choose_seed(ant, limbs_of(plant, world), plant, rng)
		elif ant.plant_id != NOBODY and ant.errand == Errand.LEAF:
			world.harvest().choose_leaf(ant, limbs_of(plant, world), plant, world, rng)
		return
	ant.wanted_bearing = off.angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = surface.beside_trunks(ant.position.clamp(Vector2.ZERO, surface.size), ant.bearing)


# Whether what it climbs for is still there.
func _is_worth_it(ant: Ant, plant: Plant, world: World) -> bool:
	match ant.errand:
		Errand.NOTCH:
			return Cutting.notch_to_go_on_with(plant) >= 0
		Errand.NECTAR:
			return world.nectar().has_some(plant)
		Errand.HERD, Errand.SETTLE:
			return world.aphids().is_worth_it(ant, plant, world)
		Errand.LEAF:
			return world.harvest().is_worth_it(plant)
	return is_ripe(plant, world)


# The drop of nectar that is lowest down.
func _choose_drop(ant: Ant, limbs: Limbs, plant: Plant) -> void:
	var lowest := INF
	for i in range(mini(plant.nectar.size(), limbs.nectaries.size())):
		if plant.nectar[i] >= 1.0 and limbs.nectaries[i].x >= 0.0 and limbs.at_nectary(i).z < lowest:
			lowest = limbs.at_nectary(i).z
			ant.seed_wanted = i
			ant.climbs_to = int(limbs.nectaries[i].x)
			ant.climbs_along = limbs.nectaries[i].y


# Any of those that still hang there, and where on the plant one gets at it best.
func _choose_seed(ant: Ant, limbs: Limbs, plant: Plant, rng: Rng) -> void:
	var hanging := plant.hanging()
	if limbs.fruits.is_empty():
		var ears := limbs.of_part(Limbs.Part.EAR).filter(func(one: Limbs.Limb) -> bool: return not one.is_empty)
		if ears.is_empty():
			return
		var ear: Limbs.Limb = ears[rng.int_between(0, ears.size() - 1)]
		ant.seed_wanted = hanging[-1]
		ant.climbs_to = ear.id
		ant.climbs_along = 0.7
		return
	ant.seed_wanted = hanging[rng.int_between(0, hanging.size() - 1)]
	var nearest := INF
	for limb in limbs.all:
		for i in range(1, 9):
			var off := limb.point_at(i / 8.0).distance_to(limbs.fruits[ant.seed_wanted])
			if off < nearest:
				nearest = off
				ant.climbs_to = limb.id
				ant.climbs_along = i / 8.0


# One tick of a worker on a plant: up to its seed, and down again.
func _fetch(ant: Ant, limbs: Limbs, plant: Plant, speed: float, dt: float, world: World, rng: Rng) -> void:
	ant.work_left -= dt
	if ant.errand == Errand.LEAF:
		# If nothing is left of the leaf she comes down together with her piece.
		if world.harvest().goes_on(ant, limbs, plant, speed, dt, world) or ant.fall_speed > 0.0:
			return
		ant.errand = Errand.SEED
		ant.seed_wanted = -1
	if ant.errand == Errand.HERD or ant.errand == Errand.SETTLE:
		if world.aphids().goes_on(ant, limbs, plant, speed, dt, world, rng):
			return
		ant.errand = Errand.SEED
		ant.seed_wanted = -1  # Down again.
	var at := Cutting.notch_to_go_on_with(plant) if ant.errand == Errand.NOTCH and ant.work_left > 0.0 else NOBODY
	if at != NOBODY and limbs.find(at) != null:
		# Up to right below the notch, so that this is before its jaws.
		if goes_toward(ant, limbs, plant, at, maxf(plant.notches[at].x - Cutting.JAWS_AHEAD / (limbs.find(at).length() * plant.grown), 0.0), speed * dt):
			ant.limb_way = 1
			ant.work_left = maxf(ant.work_left, PATIENCE / 2.0)
			world.cutting().gnaw(ant, limbs, plant, world.cutting().helper_strokes * dt, world)
		return
	if ant.errand == Errand.NOTCH:
		ant.errand = Errand.SEED
	var is_going_down := ant.carried != Ant.Carried.NOTHING or ant.seed_wanted < 0 or ant.work_left <= 0.0 or limbs.find(ant.climbs_to) == null
	if is_going_down:
		if ant.busy_left > 0.0:
			return
		if goes_toward(ant, limbs, plant, -1, 0.0, speed * dt):
			_get_off(ant, plant, Vector2.from_angle(rng.float_between(-PI, PI)), world)
			world.foraging().take_over(ant)  # Home with what it has, or on with the search.
		return
	if ant.busy_left > 0.0:
		return  # It drinks.
	if not goes_toward(ant, limbs, plant, ant.climbs_to, ant.climbs_along, speed * dt):
		return
	if ant.errand == Errand.NECTAR:
		if ant.seed_wanted < plant.nectar.size() and plant.nectar[ant.seed_wanted] >= 1.0:
			world.nectar().drink(ant, ant.seed_wanted, world)
		ant.errand = Errand.SEED
		ant.seed_wanted = -1
		return
	if not ant.seed_wanted in plant.hanging():
		ant.seed_wanted = -1  # It has fallen meanwhile, or somebody else has it.
		return
	if rng.next_float() < lets_fall:
		_let_some_fall(ant.seed_wanted, limbs, plant, world, rng)
	if ant.seed_wanted in plant.hanging():
		take_off(plant, ant.seed_wanted)
		ant.carried = Ant.Carried.FOOD
		ant.load_kind = plant.crumb() as Crumb.Kind
		ant.is_scouting = false
	ant.seed_wanted = -1


# Moves an ant toward a place on another limb, or down to the ground if that is -1. Returns whether it is there. Every limb leads down to the
# one that it grows out of, so it goes down until it is on the way there, and then up.
func goes_toward(ant: Ant, limbs: Limbs, plant: Plant, to: int, along: float, distance: float) -> bool:
	var chain: Array[Limbs.Limb] = []
	var one := limbs.find(to) if to != -1 else null
	while one != null:
		chain.push_front(one)
		one = limbs.find(one.parent) if one.parent != -1 else null
	var limb := limbs.find(ant.limb)
	var i := chain.find(limb)
	var goal := along
	var next: Limbs.Limb = null
	if i < 0:
		goal = limb.joins_at if limb.parent != -1 else 0.0
		next = limbs.find(limb.parent) if limb.parent != -1 else (chain[0] if not chain.is_empty() else null)
	elif i < chain.size() - 1:
		next = chain[i + 1]
		goal = next.at
	var left := (goal - ant.limb_at) * limb.length() * plant.grown
	if absf(left) > distance:
		_move(ant, limb, plant, signf(left) * distance)
		return false
	ant.limb_at = goal
	if next == null:
		return true
	ant.limb_side = _side_on(next, limb, limbs, ant)
	ant.limb_at = next.joins_at if next.parent == limb.id else (limb.at if limb.parent == next.id else 0.0)
	ant.limb = next.id
	return false


# Up to three of those around the one that it has come for come down, for whoever is below.
func _let_some_fall(number: int, limbs: Limbs, plant: Plant, world: World, rng: Rng) -> void:
	var fallen := 0
	for i in plant.hanging():
		if fallen >= 3 or i == number:
			continue
		if limbs.fruits.is_empty() or limbs.fruits[i].distance_to(limbs.fruits[number]) * plant.grown <= fruit_reach * 1.5:
			var place := limbs.fruits[i] if not limbs.fruits.is_empty() else Vector3(rng.float_between(-0.6, 0.6), rng.float_between(-0.6, 0.6), 1.0)
			take_off(plant, i)
			let_fall(plant.place + Vector2(place.x, place.y) * plant.grown, place.z * plant.grown, plant.crumb() as Crumb.Kind, world)
			fallen += 1


# Something to eat falls from so high up, in tiles, and lies below.
func let_fall(place: Vector2, high: float, kind: Crumb.Kind, world: World, is_yours := false) -> void:
	var surface := world.surface
	place = surface.plants.beside_stems(place).clamp(Vector2.ONE, surface.size - Vector2.ONE)
	surface.drop_crumb(place, kind, is_yours)
	world.report(SimEvent.Type.SEED_FELL, surface.id, place, roundi(high * 100.0))
