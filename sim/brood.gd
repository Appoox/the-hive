# sim/brood.gd
# Where the larvae are and who carries them (DESIGN.md §7.2, §8.2, §15.4). They lie in beds
# on the floor of the nursery. One that lies anywhere else, because the queen has just laid
# it or somebody has put it down, is fetched by an idle worker and put to bed.
#
# When there is alarm in the nest the workers take the larvae away from the worm, and bring
# them back when it has faded. Where to is up to Defence; the carrying is here.
class_name Brood
extends RefCounted

# Beds lie to the left and right of the middle of the nursery by turns, this far apart, in
# tiles, and only when the floor is full on top of each other, this much higher.
const BED_SPACING := 0.8
const BED_ROW_HEIGHT := 0.35
# How much of the floor the queen needs for herself, from her middle, in tiles.
const QUEEN_ROOM := 1.35
# How far behind her middle a larva comes to lie that the queen has laid, in tiles.
const LAID_BEHIND := 0.95
# From how close an ant gets hold of a larva, in tiles.
const GRASP := 0.45
# What lies this close to the middle of the nursery, to the side and in height, lies in the
# nursery. In tiles.
const ALONG_THE_FLOOR := 6.0
const ON_THE_FLOOR := 1.1
# An ant goes along the floor to a place that is no further off than this. It is a little
# more than what the nursery measures, so that it gets anywhere from the nursery's middle.
const FLOOR_WALK := 6.5
# From how far a worker outside notices a larva that lies there, in tiles.
const NOTICED_FROM := 1.2
# Who goes to fetch a larva must have it in this time, in seconds, or it gives up.
const PATIENCE := 25.0
# How often it is looked whether any larva needs somebody, in seconds.
const LOOK_INTERVAL := 0.5

var _until_look := 0.0


# Puts the first brood to bed.
func settle(colony: Colony, nest: NestSim) -> void:
	for larva in colony.larvae:
		put_to_bed(larva, colony, nest)


# Gives a larva the free bed that is nearest to the middle.
func put_to_bed(larva: Colony.Larva, colony: Colony, nest: NestSim) -> void:
	var bed := 0
	while colony.larvae.any(func(other: Colony.Larva) -> bool: return other != larva and other.bed == bed):
		bed += 1
	larva.bed = bed
	larva.place = bed_place(nest, bed)
	larva.scene_id = nest.id
	larva.is_carried = false
	larva.carrier_id = -1


# Where a bed is, in tiles. The middle itself is left free, because that is where ants come
# in and out.
static func bed_place(nest: NestSim, bed: int) -> Vector2:
	var floor_place := nest.floor_below(nest.nursery)
	var beside := minf(nest.floor_beside(floor_place), absf(nest.queen.x - nest.nursery.x) - QUEEN_ROOM)
	var in_a_row := maxi(2 * floori(beside / BED_SPACING), 2)
	var away := floori((bed % in_a_row) / 2.0) + 1
	var row := floori(float(bed) / in_a_row)
	var place := nest.floor_below(nest.nursery + Vector2((away if bed % 2 == 1 else -away) * BED_SPACING, 0.0))
	return place - Vector2(0.0, row * BED_ROW_HEIGHT)


# Whether a place is in the nursery.
static func is_in_nursery(place: Vector2, nest: NestSim) -> bool:
	return absf(place.y - nest.nursery.y) <= ON_THE_FLOOR and absf(place.x - nest.nursery.x) <= ALONG_THE_FLOOR


# Where a larva comes to lie that the queen lays: right behind her.
static func birth_place(nest: NestSim) -> Vector2:
	return nest.floor_below(nest.queen + Vector2(LAID_BEHIND, 0.0))


# An ant takes a larva in its jaws.
func take(ant: Ant, larva: Colony.Larva) -> void:
	ant.larva = larva
	ant.carried = Ant.Carried.LARVA
	larva.carrier_id = ant.id
	larva.is_carried = true
	larva.bed = -1


# An ant lets go of the larva that it has, or was going to fetch. One that it had lies where
# the ant is now. Larvae do not fall: real ones hold on with little hooks.
func let_go(ant: Ant) -> void:
	if ant.larva == null:
		return
	if ant.larva.carrier_id == ant.id:
		ant.larva.carrier_id = -1
		ant.larva.is_carried = false
	if ant.carried == Ant.Carried.LARVA:
		ant.carried = Ant.Carried.NOTHING
	ant.larva = null


# The nearest larva that nobody has in its jaws within `reach` tiles, or null.
func nearest(colony: Colony, scene_id: SceneSim.SceneId, place: Vector2, reach: float) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in colony.larvae:
		if larva.scene_id == scene_id and not larva.is_carried and larva.place.distance_to(place) <= reach:
			reach = larva.place.distance_to(place)
			found = larva
	return found


# DESIGN.md §3.3 step 6, for the ants that fetch and carry larvae, in id order: first those
# in the nest, and then those outside. Afterwards every larva that is carried is where its
# ant has got to.
func update(world: World, dt: float) -> void:
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOK_INTERVAL
		_look_after(world)
	# A copy, because an ant may go to the other scene.
	for ant: Ant in world.nest.ants.duplicate():
		if ant.state != Ant.State.CARRYING_BROOD or ant.is_steered:
			continue
		if ant.carried != Ant.Carried.LARVA:
			fetch(ant, world, dt)
		elif world.defence().is_unsafe(world):
			world.defence().bring_to_safety(ant, world, dt)
		else:
			bring_to_bed(ant, world, dt)
	for ant: Ant in world.surface.ants.duplicate():
		if ant.state == Ant.State.CARRYING_BROOD and not ant.is_steered:
			_bring_home(ant, world, dt)
	for larva in world.colony.larvae:
		if larva.is_carried:
			_go_along(larva, world)


# Sends an idle worker for each larva that lies about in the nest, the nearest to it, and
# when there is alarm for those in their beds as well. One that lies outside is taken up by
# any worker that comes past with nothing in its jaws.
func _look_after(world: World) -> void:
	var is_unsafe := world.defence().is_unsafe(world)
	for larva in world.colony.larvae:
		if larva.is_carried or larva.carrier_id >= 0 or (larva.bed >= 0 and not is_unsafe):
			continue
		if larva.scene_id == SceneSim.SceneId.NEST:
			# When there is alarm only those go that have smelled it.
			send_for(larva, world, func(ant: Ant) -> bool:
				return ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING and (not is_unsafe or ant.roused_left > 0.0))
			continue
		for ant in world.surface.ants:
			if ant.caste == Ant.Caste.WORKER and not ant.is_steered and ant.carried == Ant.Carried.NOTHING \
					and ant.position.distance_to(larva.place) <= NOTICED_FROM:
				take(ant, larva)
				ant.state = Ant.State.CARRYING_BROOD
				break


# One tick in the life of an ant that has a larva outside: it goes home with it, as soon as
# that is safe.
func _bring_home(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	if not world.defence().wait_outside(ant, world, dt):
		return
	ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface.obstacle_near(ant.position))
	if surface.is_going_in(ant):
		world.come_in(ant)


# Sends the nearest worker that is free, as `is_free` has it, to fetch a larva. Returns
# whether there was one.
func send_for(larva: Colony.Larva, world: World, is_free: Callable) -> bool:
	var found: Ant = null
	for ant in world.nest.ants:
		if ant.caste != Ant.Caste.WORKER or ant.is_steered or not is_free.call(ant):
			continue
		if found == null or ant.position.distance_to(larva.place) < found.position.distance_to(larva.place):
			found = ant
	if found == null:
		return false
	found.state = Ant.State.CARRYING_BROOD
	found.larva = larva
	found.work_left = PATIENCE
	larva.carrier_id = found.id
	return true


# One tick in the life of an ant in the nest that is on its way to fetch a larva. Returns
# whether it has it now.
func fetch(ant: Ant, world: World, dt: float) -> bool:
	var larva := ant.larva
	ant.work_left -= dt
	if world.raids().is_seen_from(ant.position, world.nest.id):
		# It is too late for this one, unless the worm goes elsewhere.
		let_go(ant)
		ant.state = Ant.State.FLEEING
		return false
	if larva.is_carried or larva.carrier_id != ant.id or not larva in world.colony.larvae or ant.work_left <= 0.0:
		let_go(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return false
	if go_to(ant, larva.place, world, dt):
		take(ant, larva)
		return true
	return false


# One tick in the life of an ant that brings a larva to the nursery.
func bring_to_bed(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if go_to(ant, nest.floor_below(nest.nursery), world, dt):
		var larva := ant.larva
		let_go(ant)
		put_to_bed(larva, world.colony, nest)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0


# Takes an ant one tick of `dt` seconds toward a place in the nest where a larva lies or is
# to lie. Returns whether it is there.
#
# In the nursery it goes along the floor, as if the thumb pointed that way. To get to it, it
# follows the way there. Anywhere else a larva has a way of its own.
func go_to(ant: Ant, place: Vector2, world: World, dt: float) -> bool:
	var nest := world.nest
	var to := place - ant.position
	if to.length() <= GRASP or (absf(to.x) <= GRASP * 0.5 and absf(to.y) <= ON_THE_FLOOR):
		return true
	if absf(to.y) <= ON_THE_FLOOR and absf(to.x) <= FLOOR_WALK and ant.normal.y < 0.0 and not ant.is_on_its_way():
		ant.move_intent = Vector2(signf(to.x), 0.0)
		world.movement().step(ant, nest.terrain, dt)
		ant.move_intent = Vector2.ZERO
		return false
	var is_there := is_in_nursery(place, nest)
	var way := nest.way_to_brood if is_there else nest.way_to_place(place, world.movement())
	return world.movement().follow(ant, nest.terrain, way, dt) and not is_there


# A larva that is carried is where its ant is.
func _go_along(larva: Colony.Larva, world: World) -> void:
	if larva.carrier_id == Worm.IN_ITS_MOUTH:
		return
	var ant := world.find_ant(larva.carrier_id)
	if ant == null:
		larva.is_carried = false
		larva.carrier_id = -1
		return
	larva.place = ant.position
	larva.scene_id = ant.scene_id
