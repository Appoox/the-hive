# sim/waste.gd
# What a colony has no use for any more (DESIGN.md §8.9): the husks of the seeds and nuts that ants eat at the stores, fresh
# food that has gone bad, seeds that have sprouted, and dead ants. It lies about in the nest until a worker carries it out
# to the waste heap, one piece at a time.
#
# The workers begin a heap a few tiles from the entrance. Where the player's ant drops a piece outside, there it is from
# then on.
class_name Waste
extends RefCounted

enum Of { HUSK, BAD_FOOD, SPROUT, DEAD_ANT, SEED, MOULD }

# The keys this class reads from the "waste" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["heap_from", "rots_in"]
const ZERO_OR_MORE: Array[String] = ["tidiers", "sprouts_in", "sprout_keeps", "meat_is_short"]
# How often it is looked for somebody to carry something out, and whether something sprouts, in seconds.
const LOOKS_EVERY := 1.0
# How close an ant has to be to take a piece up, and to the place where it drops it, in tiles.
const TAKES_FROM := 0.5
const DROPS_WITHIN := 0.35
# A worker that has not got rid of its piece after so many seconds drops it where it is.
const PATIENCE := 150.0
# If there is no way to a piece somebody tries again after so many seconds.
const TRIES_AGAIN_AFTER := 45.0
# On the heap each piece lies this much further round than the one before, and a little further out, in tiles.
const GOLDEN_ANGLE := 2.39996
const HEAP_SPACING := 0.24
# And no further out than so many do. More of them lie on top.
const LIES_WIDE := 60
# How many there can be altogether outside, and in the nest. If there are more the oldest are gone.
const MOST_OUTSIDE := 160
const MOST_INSIDE := 70
# How far a new heap keeps away from other entrances, and from stones and hollows, in tiles. In so many directions it is
# looked for a place.
const FROM_ENTRANCES := 4.5
const FROM_OTHERS := 1.2
const DIRECTIONS := 12


# One piece of it.
class Piece:
	var of: Waste.Of
	# What a husk, bad food or a sprout is of.
	var kind := Crumb.Kind.GRASS_SEED
	var place := Vector2.ZERO
	# For how long it has been there, in seconds, and the ant that has it, or is on its way to fetch it: its ID, or -1.
	var age := 0.0
	var carrier_id := -1
	# What tells it from others of its kind, for the eye, and how it lies: which way round on the surface, in radians, and in
	# the nest whether to the right, as +1 or -1. And whether a dead ant was a soldier.
	var number := 0
	var bearing := 0.0
	var facing_sign := 1
	var is_soldier := false
	# How fast it falls, in tiles a second, or 0 if it lies there (NestSim.tumble).
	var falls := 0.0
	# Somebody has found no way to it. Until it is this old nobody tries again.
	var left_until := 0.0

	func _init(what: Waste.Of, where: Vector2, of_kind := Crumb.Kind.GRASS_SEED) -> void:
		of = what
		place = where
		kind = of_kind


# Whether there is any waste in this game: without the section everything is as it was, and simply gone.
var is_on := false
# How many workers carry it out at a time, and how far from the entrance they begin a heap, in tiles.
var tidiers := 0.0
var heap_from := 1.0
# In how many seconds of spring a seed in a store sprouts, on average. And for how long it is good for the larvae then.
var sprouts_in := 0.0
var sprout_keeps := 0.0
# After how many seconds outside a piece has rotted away.
var rots_in := 1.0
# With fewer pieces of meat than this in the larder dead ants are eaten.
var meat_is_short := 0.0

# Where the heap is, on the surface, or Vector2.INF as long as there is none. And how many pieces have been dropped there.
var heap := Vector2.INF
var on_heap := 0

var _until_look := 0.0
var _next_number := 0
var _sprouts_due := 0.0


# Reads and checks the "waste" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(waste_tuning: Dictionary) -> Waste:
	if not is_tuning_valid(waste_tuning):
		return null
	var waste := Waste.new()
	waste.retune(waste_tuning)
	return waste


static func is_tuning_valid(waste_tuning: Dictionary) -> bool:
	return waste_tuning.is_empty() or TuningCheck.passes("Waste", waste_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(waste_tuning: Dictionary) -> void:
	is_on = not waste_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(waste_tuning[key]))


# --- How it comes about ---------------------------------------------------------------------------

# Something is of no use from now on, and lies here.
func add(what: Of, scene: SceneSim, place: Vector2, kind := Crumb.Kind.GRASS_SEED) -> Piece:
	var piece := Piece.new(what, place, kind)
	piece.number = _next_number
	_next_number += 1
	piece.facing_sign = 1 if piece.number % 2 == 0 else -1
	piece.bearing = piece.number * GOLDEN_ANGLE
	scene.waste.append(piece)
	return piece


# An ant has finished a crumb in the nest. Of seeds and nuts the husk is left. Of a violet's seed ants only eat the small sweet piece that sits
# on it, and throw the rest away as it is, as real ones do. So a new violet grows on the heap (Plants), or wherever else they have eaten it.
func leave_husk(ant: Ant, scene: SceneSim, nest: NestSim) -> void:
	if is_on and ant.meal_kind == Crumb.Kind.VIOLET_SEED:
		add(Of.SEED, scene, nest.rests_at(NestSim.nose_of(ant)) if scene == nest else ant.position, Crumb.Kind.VIOLET_SEED)
	elif is_on and ant.scene_id == nest.id and ant.meal_kind >= 0 and Crumb.is_whole(ant.meal_kind as Crumb.Kind):
		add(Of.HUSK, nest, nest.rests_at(NestSim.nose_of(ant)), ant.meal_kind as Crumb.Kind)


# Whether dead ants are wanted as food, because there is hardly any meat left.
func is_meat_short(colony: Colony) -> bool:
	if colony.lives_on_fungus:
		return false
	return not is_on or colony.meat < meat_is_short * colony.food_per_crumb()


# An ant has died that nobody wants to eat.
func add_dead(ant: Ant, scene: SceneSim, nest: NestSim) -> void:
	var piece := add(Of.DEAD_ANT, scene, ant.position + ant.normal * 0.2 if scene == nest else ant.position)
	piece.falls = NestSim.JUST_FALLING if scene == nest else 0.0  # It drops off the wall.
	piece.is_soldier = ant.caste == Ant.Caste.SOLDIER
	piece.bearing = ant.bearing
	piece.facing_sign = ant.facing_sign if ant.facing_sign != 0 else 1


# In spring seeds and nuts begin to sprout in the stores, now and then. They lie beside the heap then.
func _let_sprout(world: World, dt: float, rng: Rng) -> void:
	var warm := world.seasons().share(Seasons.Season.SPRING) if world.seasons().is_on else 0.0
	if sprouts_in <= 0.0 or warm <= 0.0:
		return
	var crumb := world.colony.food_per_crumb()
	for store in world.nest.stores:
		_sprouts_due += minf(store.kinds.size(), store.food / crumb) * dt / sprouts_in * warm
		if _sprouts_due < 1.0 or store.food < crumb:
			continue
		# A number is drawn only now that something sprouts.
		_sprouts_due -= 1.0
		var which := floori(rng.next_float() * store.kinds.size())
		if not Crumb.is_whole(store.kinds[which] as Crumb.Kind):
			continue
		store.food -= crumb
		world.colony.food = maxf(world.colony.food - crumb, 0.0)
		var place := world.nest.floor_below(store.place) + Vector2(rng.float_between(-1.0, 1.0), 0.0)
		add(Of.SPROUT, world.nest, world.nest.floor_below(place - Vector2(0.0, 0.3)), store.remove(which))


# The sprout in the nest that larvae can still eat and nobody has fetched yet, or null.
func fresh_sprout(nest: NestSim) -> Piece:
	for piece in nest.waste:
		if piece.of == Of.SPROUT and piece.carrier_id < 0 and piece.age < sprout_keeps:
			return piece
	return null


# --- Carrying it out --------------------------------------------------------------------------------

# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on:
		return
	for piece in world.nest.waste:
		piece.age += dt
	var rotted := false
	for piece in world.surface.waste:
		piece.age += dt
		rotted = rotted or piece.age >= rots_in
	if rotted or world.surface.waste.size() > MOST_OUTSIDE:
		world.surface.waste = world.surface.waste.filter(func(piece: Piece) -> bool: return piece.age < rots_in).slice(-MOST_OUTSIDE)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_EVERY
		_let_sprout(world, LOOKS_EVERY, rng)
		_send(world)
	world.nest.has_sprout = world.foods().is_on and fresh_sprout(world.nest) != null
	if world.nest.waste.size() > MOST_INSIDE:
		world.nest.waste = world.nest.waste.slice(-MOST_INSIDE)
	for scene in world.scenes:
		# A copy, because some go to the other scene.
		for ant: Ant in scene.ants.duplicate():
			if ant.is_load_sprouted and ant.carried != Ant.Carried.MEAT:
				ant.is_load_sprouted = false
			if ant.is_steered or (ant.state != Ant.State.TIDYING and ant.piece == null):
				continue
			if ant.state != Ant.State.TIDYING:
				let_go(ant, world)  # It has something more urgent to do.
			elif scene == world.nest:
				_carry_out(ant, world, dt)
			else:
				_carry_on(ant, world, dt, rng)


# Finds an idle worker for the next piece, unless there are enough at it.
func _send(world: World) -> void:
	var nest := world.nest
	if nest.waste.is_empty() or nest.is_winter or nest.is_alarmed or world.raids().is_about() or nest.outings < 0.5:
		return
	var at_it := 0
	for ant in nest.ants + world.surface.ants:
		at_it += 1 if ant.state == Ant.State.TIDYING else 0
	if at_it >= roundi(tidiers):
		return
	for piece in nest.waste:
		if piece.carrier_id >= 0 or (piece.of == Of.SPROUT and piece.age < sprout_keeps) or piece.age < piece.left_until:
			continue
		var ant := SpatialIndex.nearest_of(nest.ants, piece.place, INF, func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered \
			and one.state == Ant.State.IDLE and one.carried == Ant.Carried.NOTHING and one.is_on_surface() and one.hunger() < nest.hungry_from)
		if ant == null:
			return
		if nest.distance_to(nest.nearest_entrance(ant), ant) == INF:
			return  # The way out is closed.
		ant.state = Ant.State.TIDYING
		ant.piece = piece
		ant.work_left = PATIENCE
		ant.held_for = 0.0
		ant.entrance_id = nest.nearest_entrance(ant).id
		piece.carrier_id = ant.id
		return


# In the nest: to the piece, and then with it to the entrance.
func _carry_out(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	ant.work_left -= dt * world.movement().quickness(ant)
	if ant.piece == null or ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_stop(ant, world)
	elif ant.carried == Ant.Carried.WASTE:
		if world.movement().follow(ant, nest.terrain, nest.entrance_of(ant).way, dt):
			world.go_out(ant)
	elif not ant.piece in nest.waste:
		_stop(ant, world)
	elif world.brood().go_to(ant, ant.piece.place, world, dt, _by(ant.piece, nest)) or ant.position.distance_to(ant.piece.place) <= TAKES_FROM:
		take(ant, ant.piece, nest)
	elif Brood.is_held_up(ant):
		# Loose dirt is in the way, or earth. Until v0.14 it stood there until its patience was at an end, and then another went for the very same piece.
		ant.piece.left_until = ant.piece.age + TRIES_AGAIN_AFTER
		ant.held_for = 0.0
		_stop(ant, world)


# Most of it lies at the stores. The way there is known already, and it takes long to find another.
func _by(piece: Piece, nest: NestSim) -> Vector2:
	var store := nest.store_near(piece.place)
	return store.place if store.place.distance_to(piece.place) < 3.0 else piece.place


# Outside: to the heap, and home again.
func _carry_on(ant: Ant, world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	ant.work_left -= dt * world.movement().quickness(ant)
	if ant.piece != null and ant.work_left <= 0.0:
		let_go(ant, world)
	if ant.piece == null:
		ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()
		world.movement().walk(ant, 1.0, dt, surface)
		if surface.is_going_in(ant):
			world.come_in(ant)
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
		return
	if heap == Vector2.INF:
		heap = _new_place(surface.entrance_of(ant), surface, rng)
	var goal := heap + Vector2.from_angle(on_heap * GOLDEN_ANGLE) * HEAP_SPACING * sqrt(on_heap % LIES_WIDE)
	ant.wanted_bearing = (goal - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	if ant.position.distance_to(goal) <= DROPS_WITHIN:
		var piece := ant.piece
		let_go(ant, world)
		piece.place = goal
		on_heap += 1
		if surface.plants != null:
			surface.plants.enrich(goal)


# Where the workers begin a heap: a few tiles from the entrance, away from others and from whatever lies about.
func _new_place(entrance: Entrance, surface: SurfaceSim, rng: Rng) -> Vector2:
	var turned := rng.float_between(-PI, PI)
	var place := entrance.place + Vector2.from_angle(turned) * heap_from
	for i in range(DIRECTIONS):
		var there := entrance.place + Vector2.from_angle(turned + i * TAU / DIRECTIONS) * heap_from
		if Rect2(Vector2.ONE * 3.0, surface.size - Vector2.ONE * 6.0).has_point(there) \
				and surface.entrances.all(func(other: Entrance) -> bool: return other.place.distance_to(there) >= FROM_ENTRANCES) \
				and surface.obstacles.all(func(obstacle: Obstacle) -> bool: return obstacle.distance_to(there) >= FROM_OTHERS) \
				and surface.puddles.all(func(puddle: Vector3) -> bool: return Vector2(puddle.x, puddle.y).distance_to(there) >= puddle.z + FROM_OTHERS):
			return there
	return place


# --- In somebody's jaws ------------------------------------------------------------------------------

# The nearest piece that somebody could take up here, or null.
func piece_near(scene: SceneSim, place: Vector2, reach: float) -> Piece:
	var found: Piece = null
	for piece in scene.waste:
		if piece.place.distance_to(place) <= reach:
			reach = piece.place.distance_to(place)
			found = piece
	return found


func take(ant: Ant, piece: Piece, scene: SceneSim) -> void:
	scene.waste.erase(piece)
	piece.carrier_id = ant.id
	ant.piece = piece
	ant.carried = Ant.Carried.WASTE


# An ant lets go of its piece where it is, or of the thought of fetching it.
func let_go(ant: Ant, world: World) -> void:
	if ant.piece == null:
		return
	var scene := world.scenes[ant.scene_id]
	var piece := ant.piece
	if ant.carried == Ant.Carried.WASTE:
		piece.place = scene.jaws_place(ant)
		piece.bearing = ant.bearing + piece.number * GOLDEN_ANGLE
		if scene == world.nest:
			piece.place = world.nest.rests_at(piece.place)
		scene.waste.append(piece)
		ant.carried = Ant.Carried.NOTHING
	piece.carrier_id = -1
	ant.piece = null


# The player's ant drops its piece. Outside that is where the heap is from now on.
func put_down(ant: Ant, world: World) -> void:
	let_go(ant, world)
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		heap = world.surface.jaws_place(ant)
		on_heap = 1
		if world.surface.plants != null:
			world.surface.plants.enrich(heap)


func _stop(ant: Ant, world: World) -> void:
	let_go(ant, world)
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
