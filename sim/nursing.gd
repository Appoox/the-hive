# sim/nursing.gd
# Workers that feed the larvae (DESIGN.md §8.2). A larva cannot get at the food in the stores by
# itself: a nurse fetches a crumb and gives it to all of them that lie close together. What each
# gets lasts it for a while, and after that it goes hungry and does not grow. Eggs and pupae need
# nothing.
#
# In real colonies it is the young workers that nurse and the old ones that go out. So the older
# ones only do it here when a larva has gone without already.
class_name Nursing
extends RefCounted

# How often it is looked which larvae need feeding, in seconds.
const LOOK_INTERVAL := 0.5
# A larva is due when what it has been given last is down to this share.
const DUE_FROM := 0.4
# A crumb goes round so many larvae, those within this many tiles of the first.
const PER_CRUMB := 4
const FEEDS_WITHIN := 1.8
# A nurse gives up after so many seconds.
const PATIENCE := 45.0
# Whoever has lived through this share of its life is an older one.
const YOUNG_UNTIL := 0.45

var _until_look := 0.0


# DESIGN.md §3.3 step 6, for the ants that feed larvae, in id order.
func update(world: World, dt: float) -> void:
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOK_INTERVAL
		_look(world)
	for ant in world.nest.ants:
		if ant.state == Ant.State.NURSING and not ant.is_steered:
			_nurse(ant, world, dt)


# Finds the larvae that are due and that nobody is on her way to, the hungriest first.
func _look(world: World) -> void:
	var colony := world.colony
	var wards: Array[Colony.Larva] = []
	world.nest.wards = wards
	if not colony.needs_nurses() or world.defence().is_unsafe(world):
		return
	for larva in colony.larvae:
		if larva.nurse_id >= 0:
			var nurse := world.nest.find_ant(larva.nurse_id)
			if nurse != null and nurse.state == Ant.State.NURSING:
				continue
			larva.nurse_id = -1
		if colony.is_due(larva, DUE_FROM):
			wards.append(larva)
	wards.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		return a.fed_for < b.fed_for or (a.fed_for == b.fed_for and a.id < b.id))


# Whether an idle worker goes to feed a larva. The others close to that one are hers too.
static func takes_up(ant: Ant, nest: NestSim) -> bool:
	if nest.wards.is_empty() or ant.caste != Ant.Caste.WORKER or ant.carried != Ant.Carried.NOTHING or not ant.is_on_surface():
		return false
	if ant.age_share() > YOUNG_UNTIL and nest.wards[0].fed_for > 0.0:
		return false
	var first := nest.wards[0]
	var hers := 0
	for larva: Colony.Larva in nest.wards.duplicate():
		if hers < PER_CRUMB and larva.place.distance_to(first.place) <= FEEDS_WITHIN:
			larva.nurse_id = ant.id
			nest.wards.erase(larva)
			hers += 1
	ant.ward = first
	ant.state = Ant.State.NURSING
	ant.work_left = PATIENCE
	return true


# One tick in the life of a nurse: to the nearest store for a crumb, and then to the larva.
func _nurse(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var ward := ant.ward
	ant.work_left -= dt
	if ward == null or not ward.is_at_home() or not ward in world.colony.larvae or ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_stop(ant)
		return
	if ant.carried == Ant.Carried.FOOD:
		if world.brood().go_to(ant, ward.place, world, dt):
			feed(ant, ward.place, world)
			_stop(ant)
		return
	if not world.colony.has_crumb() or (ant.is_on_surface() and nest.way_in.distance_from(ant.square, ant.segment_index) == INF):
		_stop(ant)
	elif world.movement().follow(ant, nest.terrain, nest.way_in, dt):
		var store := nest.store_near(ant.position)
		if world.colony.is_a_crumb(store.food):
			world.colony.take_crumb(store)
			ant.carried = Ant.Carried.FOOD
			world.report(SimEvent.Type.FOOD_TAKEN, nest.id, ant.position, ant.id)
		else:
			_stop(ant)


# She has done what she could. A crumb that she still has goes back to the store.
func _stop(ant: Ant) -> void:
	if ant.ward != null and ant.ward.nurse_id == ant.id:
		ant.ward.nurse_id = -1
	ant.ward = null
	ant.state = Ant.State.RETURNING if ant.carried == Ant.Carried.FOOD else Ant.State.IDLE
	ant.stride_left = 0.0


# An ant gives its crumb to the larvae around a place, the hungriest first. What they do not need
# goes back into the store. Returns how many have got something.
func feed(ant: Ant, place: Vector2, world: World) -> int:
	var around: Array[Colony.Larva] = []
	for larva in world.colony.larvae:
		if larva.place.distance_to(place) <= FEEDS_WITHIN and world.colony.is_due(larva, 0.95):
			around.append(larva)
	around.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		return a.fed_for < b.fed_for or (a.fed_for == b.fed_for and a.id < b.id))
	world.colony.feed_crumb(around.slice(0, PER_CRUMB))
	ant.carried = Ant.Carried.NOTHING
	for larva: Colony.Larva in around.slice(0, PER_CRUMB):
		larva.nurse_id = -1
		world.report(SimEvent.Type.LARVA_FED, larva.scene_id, larva.place, larva.id)
	return mini(around.size(), PER_CRUMB)
