# sim/paving.gd
# Small stones that ants lay on the hills around their entrances (DESIGN.md §4.9), as the western harvester ant does. Rain washes nothing
# away where they lie, and no worm digs in there, because the earth is not loose any more.
#
# They lie about outside, and every rain washes some more of them free. Now and then a worker goes out by itself and lays a few, one by one,
# wherever a hill is bare. Fresh earth that is dropped on them buries them until rain washes it off (EarthField), so a hill that still grows
# is never quite done.
class_name Paving
extends RefCounted

# The keys this class reads from the "paving" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["goes_every", "buried_by"]
const ZERO_OR_MORE: Array[String] = ["pebbles", "fetches_from", "washed_free", "holds"]
# How often it is looked for somebody who could lay some, in seconds.
const LOOKS_EVERY := 1.5
# How close an ant has to be to a stone to take it up, and to the place where it lays it, in tiles.
const TAKES_FROM := 0.4
const LAYS_WITHIN := 0.3
# A hill reaches no further from the edge of its hole than this, in tiles. Where the earth lies less high, stones are no use.
const HILL := 5.0
const WORTH_IT := 0.1
# And from so far beside the hole on.
const BESIDE_HOLE := 0.35
# A worker lays so many before it goes home again, and gives up after so many seconds without getting rid of one.
const LAYS_MOST := 4
const PATIENCE := 90.0
# None lies closer to an entrance than this at the beginning, in tiles, and there are never more than this.
const FROM_ENTRANCE := 4.0
const MOST := 160
const STONE_SEED := 6607

# How many lie about at the beginning, how long it takes after one worker has gone out for that until the next does, in seconds, and how far
# from the entrance they fetch them, in tiles.
var pebbles := 0.0
var goes_every := 1.0
var fetches_from := 0.0
# How many a rain washes free, how much of what it would take off a hill they hold, as a share, and how thick fresh earth has to lie on them
# to bury them, in tiles.
var washed_free := 0.0
var holds := 0.0
var buried_by := 1.0
var is_on := false
# How far from the edge of a hole its roof reaches, in tiles.
var roof_reaches := 0.0

var _until_look := 0.0
var _free_due := 0.0


# Reads and checks the "paving" tuning section. Without one nobody lays any stones. Returns null after push_error if anything is missing or
# out of range.
static func from_dict(paving_tuning: Dictionary) -> Paving:
	if not is_tuning_valid(paving_tuning):
		return null
	var paving := Paving.new()
	paving.retune(paving_tuning)
	return paving


static func is_tuning_valid(paving_tuning: Dictionary) -> bool:
	return paving_tuning.is_empty() or TuningCheck.passes("Paving", paving_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(paving_tuning: Dictionary) -> void:
	var was_on := is_on
	is_on = not paving_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(paving_tuning[key]))
	# At first there is more urgent work than this.
	_until_look = minf(_until_look, goes_every) if was_on else goes_every


# The stones that lie there from the beginning, always the same on the same ground: they come from its seed.
func strew(surface: SurfaceSim, seed_number: int) -> void:
	var chance := Rng.new(seed_number + STONE_SEED)
	for i in range(roundi(pebbles) if is_on else 0):
		_wash_free(surface, chance)


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on:
		return
	roof_reaches = world.roof().foot()
	world.surface.earth.stones_hold = holds
	world.surface.earth.stones_buried_by = buried_by
	_free_due += washed_free * world.weather().pours() * dt / maxf(world.weather().rain_lasts, 1.0)
	while _free_due >= 1.0:
		_free_due -= 1.0
		_wash_free(world.surface, rng)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = goes_every if _send(world) else LOOKS_EVERY
	for scene in world.scenes:
		# A copy, because some go to the other scene.
		for ant: Ant in scene.ants.duplicate():
			if ant.is_steered or (ant.state != Ant.State.PAVING and ant.carried != Ant.Carried.PEBBLE):
				continue
			if ant.state != Ant.State.PAVING:
				let_go(ant, world)  # It has something more urgent to do.
			elif scene == world.nest:
				_go_out(ant, world, dt)
			else:
				_go_on(ant, world, dt)


# --- Workers ------------------------------------------------------------------------------------

# Finds an idle worker for the next bare place. Returns whether there was one, and something for it to do.
func _send(world: World) -> bool:
	var nest := world.nest
	if nest.is_winter or nest.is_alarmed or world.raids().is_about() or nest.outings < 0.5 or world.surface.pebbles.is_empty():
		return false
	for entrance in world.surface.entrances:
		if entrance.is_fallen_in or bare_place(entrance, world.surface) == Vector2.INF or _nearest_pebble(entrance.place, world.surface) == Vector2.INF:
			continue
		var ant := SpatialIndex.nearest_of(nest.ants, Vector2(entrance.x, 0.0), INF, func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered \
			and one.state == Ant.State.IDLE and one.carried == Ant.Carried.NOTHING and one.is_on_surface() and one.hunger() < nest.hungry_from)
		if ant == null or nest.distance_to(entrance, ant) == INF:
			continue
		ant.state = Ant.State.PAVING
		ant.entrance_id = entrance.id
		ant.work_left = PATIENCE
		ant.stones_laid = 0
		return true
	return false


func _go_out(ant: Ant, world: World, dt: float) -> void:
	ant.work_left -= dt
	if ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_stop(ant, world)
	elif world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt):
		world.go_out(ant)


# Outside: to a stone, back to the hill with it, and home again after a few.
func _go_on(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	var entrance := surface.entrance_of(ant)
	ant.work_left -= dt
	var goal := entrance.place
	if ant.carried == Ant.Carried.PEBBLE:
		var bare := bare_place(entrance, surface)
		if ant.work_left <= 0.0 or bare == Vector2.INF:
			let_go(ant, world)
			return
		goal = bare
		if ant.position.distance_to(goal) <= LAYS_WITHIN:
			ant.carried = Ant.Carried.NOTHING
			surface.earth.lay_stones(goal)
			ant.stones_laid += 1
			ant.work_left = PATIENCE
			return
	elif ant.work_left > 0.0 and ant.stones_laid < LAYS_MOST and ant.hunger() < world.nest.hungry_from and not world.nest.is_winter \
			and not world.nest.is_alarmed and not world.raids().is_about() and bare_place(entrance, surface) != Vector2.INF:
		var pebble := _nearest_pebble(entrance.place, surface)
		if pebble != Vector2.INF:
			goal = pebble
			if ant.position.distance_to(pebble) <= TAKES_FROM:
				take(ant, surface)
				ant.work_left = PATIENCE
				return
	ant.wanted_bearing = (goal - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	if goal == entrance.place and surface.is_going_in(ant):
		world.come_in(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0


# The next place on the hill of this entrance that has no stones yet and would be better for some: the nearest to the hole. Vector2.INF if
# there is none.
#
# Where the roof is, or will be, none are needed: they lie at the foot of the hill (Roof).
func bare_place(entrance: Entrance, surface: SurfaceSim) -> Vector2:
	var reach := entrance.radius + HILL
	var found := Vector2.INF
	var nearest := INF
	for y in range(maxi(floori(entrance.place.y - reach), 0), mini(ceili(entrance.place.y + reach), int(surface.size.y))):
		for x in range(maxi(floori(entrance.place.x - reach), 0), mini(ceili(entrance.place.x + reach), int(surface.size.x))):
			var middle := Vector2(x + 0.5, y + 0.5)
			var off := middle.distance_to(entrance.place) - entrance.radius
			# Where grass holds the earth nobody has to.
			if off >= maxf(BESIDE_HOLE, roof_reaches) and off < nearest and off <= HILL and surface.earth.stones_at(middle) < 0.5 and surface.earth.grass_at(middle) < 0.5 \
					and surface.earth.height_at(middle) >= WORTH_IT:
				nearest = off
				found = middle
	return found


# The stone that is nearest to an entrance, of those that are not too far off.
func _nearest_pebble(from: Vector2, surface: SurfaceSim) -> Vector2:
	var found := Vector2.INF
	var nearest := fetches_from
	for pebble in surface.pebbles:
		if pebble.distance_to(from) < nearest:
			nearest = pebble.distance_to(from)
			found = pebble
	return found


# --- In somebody's jaws ------------------------------------------------------------------------------

# Whether a stone lies here that somebody could take up.
func has_one_at(place: Vector2, scene: SceneSim, reach := TAKES_FROM) -> bool:
	return is_on and scene.pebbles.any(func(pebble: Vector2) -> bool: return pebble.distance_to(place) <= reach)


# An ant takes up the nearest.
func take(ant: Ant, scene: SceneSim) -> void:
	var nearest := -1
	for i in range(scene.pebbles.size()):
		if nearest < 0 or scene.pebbles[i].distance_to(ant.position) < scene.pebbles[nearest].distance_to(ant.position):
			nearest = i
	if nearest >= 0:
		scene.pebbles.remove_at(nearest)
		scene.pebble_changes += 1
		ant.carried = Ant.Carried.PEBBLE


# It drops its stone where it is. On a hill it covers that, and anywhere else it lies there, in the nest on the floor.
func let_go(ant: Ant, world: World) -> void:
	if ant.carried != Ant.Carried.PEBBLE:
		return
	ant.carried = Ant.Carried.NOTHING
	var scene := world.scenes[ant.scene_id]
	var place := scene.jaws_place(ant)
	if scene == world.nest:
		place = world.nest.floor_below(place)
	else:
		place = place.clamp(Vector2.ONE, world.surface.size - Vector2.ONE)
		if world.surface.earth.height_at(place) >= WORTH_IT and world.surface.earth.stones_at(place) < 1.0:
			world.surface.earth.lay_stones(place)
			return
	scene.pebbles.append(place)
	scene.pebble_changes += 1


func _stop(ant: Ant, world: World) -> void:
	let_go(ant, world)
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0


# One more comes to light somewhere.
func _wash_free(surface: SurfaceSim, chance: Rng) -> void:
	var place := Vector2(chance.float_between(3.0, surface.size.x - 3.0), chance.float_between(3.0, surface.size.y - 3.0))
	if surface.pebbles.size() < MOST and surface.obstacle_near(place) == null and not surface.has_root_at(place) \
			and surface.entrances.all(func(entrance: Entrance) -> bool: return entrance.place.distance_to(place) >= FROM_ENTRANCE):
		surface.pebbles.append(place)
		surface.pebble_changes += 1
