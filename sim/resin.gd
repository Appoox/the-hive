# sim/resin.gd
# Drops of resin from the pine at the edge of the map (DESIGN.md §4.9), as wood ants bring into their nests: they keep mould and bacteria
# away. In a store what is fresh gets old more slowly for as long as there is some, and stays good for longer.
#
# It only comes out where the bark has been hurt: where a branch has broken off, or beetles have bored holes. There it runs down slowly, and
# a drop that has been taken comes again, until the wound has closed after about a season. Then a new one opens somewhere else.
#
# The player brings home the first drop. Its way back is a trail like any other, and whoever follows that to the pine brings one as well, for
# as long as there is fresh food at home and not enough resin. So nobody goes there without a trail.
class_name Resin
extends RefCounted

# The keys this class reads from the "resin" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["oozes_in", "bleeds_for", "lasts"]
const ZERO_OR_MORE: Array[String] = ["wounds", "ages_by", "wanted"]
# From how far an ant that has come along a trail smells a drop, how close it has to be to take it, and to the store, in tiles.
const SMELLS := 4.0
const TAKES_FROM := 0.6
# An ant that has not got rid of its drop after so many seconds lets go of it.
const PATIENCE := 150.0
# The drops hang no further round to either side of where the trunk sticks out most than this, in radians, and so far in front of the bark
# that an ant gets at them, in tiles. And no closer to the side edges of the map than this, nor to each other, if there is room.
const AROUND := 0.62
const OUT := 0.2
const FROM_EDGE := 4.0
const APART := 3.0
const TRIES := 12
# A wound bleeds for this share of its time to this many times as long, by chance. How long one still sees where it has been, in seconds.
const BLEEDS := Vector2(0.6, 1.4)
const SCAR_LASTS := 400.0
const RESIN_SEED := 9341
# From so much of its size on somebody takes it.
const RIPE := 1.0

# What has hurt the bark.
enum By { BRANCH, BEETLES }


# A place where resin comes out of the bark, or did.
class Wound:
	var by: Resin.By
	# Where its drop hangs, and how large that is by now, from 0 to 1.
	var place: Vector2
	var drop := 0.0
	# For how many seconds more it bleeds. Below 0 it has closed, and that is how long ago.
	var left := 0.0
	# What tells it from others, for the eye.
	var number := 0

	func _init(what: Resin.By, where: Vector2) -> void:
		by = what
		place = where

	func is_open() -> bool:
		return left > 0.0


# How many wounds there are at a time, how long a drop takes to grow, how long a wound bleeds, and how long a drop lasts in a store, all in
# seconds.
var wounds := 0.0
var oozes_in := 1.0
var bleeds_for := 1.0
var lasts := 1.0
# How fast fresh food gets old where there is some, against how fast it does otherwise. And how many of them a store should have.
var ages_by := 1.0
var wanted := 0.0
var is_on := false


# Reads and checks the "resin" tuning section. Without one there is none. Returns null after push_error if anything is missing or out of range.
static func from_dict(resin_tuning: Dictionary) -> Resin:
	if not is_tuning_valid(resin_tuning):
		return null
	var resin := Resin.new()
	resin.retune(resin_tuning)
	return resin


static func is_tuning_valid(resin_tuning: Dictionary) -> bool:
	return resin_tuning.is_empty() or TuningCheck.passes("Resin", resin_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(resin_tuning: Dictionary) -> void:
	is_on = not resin_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(resin_tuning[key]))


# The wounds that the pine has at the beginning, always the same on the same ground. All of them have a drop, and none closes at the same
# time as another.
func hurt(surface: SurfaceSim, seed_number: int) -> void:
	if not is_on:
		surface.wounds.clear()
		return
	var chance := Rng.new(seed_number + RESIN_SEED)
	for i in range(_missing(surface)):
		var wound := _open_one(surface, chance)
		if wound == null:
			return  # There is no pine.
		wound.drop = 1.0
		wound.left *= chance.float_between(0.3, 1.0)


# How many wounds there could be more.
func _missing(surface: SurfaceSim) -> int:
	return roundi(wounds) - surface.wounds.filter(func(wound: Wound) -> bool: return wound.is_open()).size()


# One more opens somewhere on the pine. Returns it, or null if there is none.
func _open_one(surface: SurfaceSim, chance: Rng) -> Wound:
	var pine: Trunk = null
	for trunk in surface.trunks:
		if trunk.kind == Trunk.Kind.PINE:
			pine = trunk
	if pine == null:
		return null
	var place := Vector2.ZERO
	for i in range(TRIES):
		place = pine.middle + pine.inward.rotated(chance.float_between(-AROUND, AROUND)) * (pine.radius + OUT)
		if place.x > FROM_EDGE and place.x < surface.size.x - FROM_EDGE \
				and surface.wounds.all(func(other: Wound) -> bool: return other.place.distance_to(place) >= APART):
			break
	place.x = clampf(place.x, FROM_EDGE, surface.size.x - FROM_EDGE)
	var wound := Wound.new(By.BRANCH if chance.next_float() < 0.5 else By.BEETLES, place)
	wound.left = bleeds_for * chance.float_between(BLEEDS.x, BLEEDS.y)
	surface.wounds_opened += 1
	wound.number = surface.wounds_opened
	surface.wounds.append(wound)
	return wound


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on or world.is_rival():
		return  # Only one colony on the same land fetches resin.
	var surface := world.surface
	if not surface.is_winter and not world.is_guest:  # In the cold nothing flows.
		for wound in surface.wounds.duplicate():
			wound.left -= dt
			if wound.is_open():
				wound.drop = minf(wound.drop + dt / oozes_in, RIPE)
			elif wound.left < -SCAR_LASTS:
				surface.wounds.erase(wound)
		if _missing(surface) > 0:
			_open_one(surface, rng)
	for store in world.nest.stores:
		_dry(store, dt)
	var is_wanted := is_wanted_in(world)
	for scene in world.scenes:
		# A copy, because some go to the other scene.
		for ant: Ant in scene.ants.duplicate():
			if ant.is_steered:
				continue
			if ant.state == Ant.State.BRINGING_RESIN:
				if scene == world.nest:
					_take_to_store(ant, world, dt)
				else:
					_go_on(ant, world, dt)
			elif ant.carried == Ant.Carried.RESIN:
				let_go(ant, world)  # It has something more urgent to do.
			elif is_wanted and scene == surface and ant.state == Ant.State.FORAGING and not ant.is_scouting and ant.carried == Ant.Carried.NOTHING \
					and _drop_near(surface, ant.position, SMELLS) != null:
				ant.state = Ant.State.BRINGING_RESIN
				ant.work_left = PATIENCE


# Whether there is a store with something fresh in it that has not enough of it.
func is_wanted_in(world: World) -> bool:
	return is_on and not world.nest.is_winter and world.nest.stores.any(func(store: NestSim.Store) -> bool:
		return store.resin.size() < roundi(wanted) and store.has_fresh())


# How fast what is fresh gets old in this store, against how fast it does without any.
func speed_in(store: NestSim.Store) -> float:
	return ages_by if is_on and not store.resin.is_empty() else 1.0


# The first drop dries up, and then the next.
func _dry(store: NestSim.Store, dt: float) -> void:
	if store.resin.is_empty():
		return
	store.resin[0] -= dt / lasts
	if store.resin[0] <= 0.0:
		store.resin.remove_at(0)


# --- Workers ------------------------------------------------------------------------------------

# Outside: to the drop, and then home with it. It lays a trail as with food.
func _go_on(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	ant.work_left -= dt
	var goal := surface.entrance_of(ant).place
	if ant.work_left <= 0.0 and ant.carried == Ant.Carried.RESIN:
		let_go(ant, world)
	if ant.carried != Ant.Carried.RESIN:
		var wound := _drop_near(surface, ant.position, SMELLS * 2.0)
		if ant.work_left <= 0.0 or wound == null:
			ant.state = Ant.State.RETURNING  # Somebody else was quicker.
			return
		goal = wound.place
		if ant.position.distance_to(goal) <= TAKES_FROM:
			take(ant, surface)
			ant.work_left = PATIENCE
			return
	var before := ant.position
	ant.wanted_bearing = (goal - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = surface.beside_trunks(ant.position.clamp(Vector2.ZERO, surface.size), ant.bearing)
	world.foraging().lay_trail(ant, surface, ant.position, ant.position.distance_to(before))
	if ant.carried == Ant.Carried.RESIN and surface.is_going_in(ant):
		world.come_in(ant)


# In the nest: to the store.
func _take_to_store(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	ant.work_left -= dt
	if ant.carried != Ant.Carried.RESIN or ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		let_go(ant, world)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	var before := ant.position
	if world.movement().follow(ant, nest.terrain, nest.way_in, dt) or nest.is_at_heap(ant):
		stick(ant, nest)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	world.foraging().lay_trail(ant, nest, NestSim.nose_of(ant), ant.position.distance_to(before))


# --- In somebody's jaws ------------------------------------------------------------------------------

# The wound with the nearest drop that is large enough to take, no further away than this, or null. What hangs there when it has closed can
# still be taken.
func _drop_near(surface: SurfaceSim, place: Vector2, reach: float) -> Wound:
	var found: Wound = null
	for wound in surface.wounds:
		if wound.drop >= RIPE and wound.place.distance_to(place) <= reach:
			reach = wound.place.distance_to(place)
			found = wound
	return found


# Whether an ant could take some here: from the bark, or where somebody has let go of some.
func is_in_reach(scene: SceneSim, place: Vector2) -> bool:
	return is_on and (scene.lumps.any(func(lump: Vector2) -> bool: return lump.distance_to(place) <= TAKES_FROM) \
		or (scene is SurfaceSim and _drop_near(scene as SurfaceSim, place, TAKES_FROM) != null))


func take(ant: Ant, scene: SceneSim) -> void:
	for i in range(scene.lumps.size()):
		if scene.lumps[i].distance_to(ant.position) <= TAKES_FROM:
			scene.lumps.remove_at(i)
			ant.carried = Ant.Carried.RESIN
			return
	var wound := _drop_near(scene as SurfaceSim, ant.position, TAKES_FROM) if scene is SurfaceSim else null
	if wound != null:
		wound.drop = 0.0
		ant.carried = Ant.Carried.RESIN


# It sticks its drop to the wall beside the store that it is at.
func stick(ant: Ant, nest: NestSim) -> void:
	ant.carried = Ant.Carried.NOTHING
	nest.store_near(ant.position).resin.append(1.0)


# It lets go of it wherever it is.
func let_go(ant: Ant, world: World) -> void:
	if ant.carried != Ant.Carried.RESIN:
		return
	ant.carried = Ant.Carried.NOTHING
	var scene := world.scenes[ant.scene_id]
	var place := scene.jaws_place(ant)
	scene.lumps.append(world.nest.floor_below(place) if scene == world.nest else place)
