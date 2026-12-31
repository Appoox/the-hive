# sim/leading.gd
# An ant that others walk behind, in a row (DESIGN.md §9.2). At home the player touches one after the other with the button, and each comes along from then on: through the nest, out by the same hole, over
# the land, and into the nest of the rivals. Scouts of Megaponera walk in front of their raids like that (https://en.wikipedia.org/wiki/Megaponera).
#
# Each keeps close to the one in front of it. In a nest they all go along whatever leads to the one that leads them, and those that are closer to it go first. If that one has gone through a hole the others follow it there.
#
# In the nest of the others they know by themselves what to do: a worker takes the nearest larva and brings it home, and a soldier goes for whoever attacks, and for the queen if she is near (go_on_abroad).
class_name Leading
extends RefCounted

# Whoever walks behind an ant that goes into another nest of its colony comes along if it is no further away, in tiles (Kin).
const TOGETHER_OUTSIDE := 8.0

# The keys this class reads from the "leading" section of data/tuning.json. Without it nobody comes along.
const ABOVE_ZERO: Array[String] = ["touch_reach", "gap", "catches_up", "grabs_from", "fights_from"]
const ZERO_OR_MORE: Array[String] = ["leaves_from"]
# What WorldState leaves out: it is worked out again at once.
const NOT_KEPT: Array[String] = ["_way", "_way_changes", "_until_way"]
# How often the way to the one in front is worked out again, in seconds, and how far that has to have got for it, in tiles.
const WAY_EVERY := 0.3
const MOVED := 0.35
# One that has fallen behind by so many gaps hurries.
const BEHIND := 2.0
# When the one in front has stood still for so long, in seconds, the others gather around it. It stands still if it moves less than this in a tick, in tiles.
const GATHERS_AFTER := 1.2
const STILL := 0.02
# When the one in front is gone they wait so long for another one before they go home, in seconds.
const WAITS_FOR_NEXT := 0.5

# From how close the button gets at an ant, how far apart two of the row walk, both in tiles, and how much faster than usual one goes that has fallen behind.
var touch_reach := 0.0
var gap := 1.0
var catches_up := 1.0
# IN THE NEST OF THE OTHERS. From how far off a worker goes for a larva there, and a soldier for a stranger or the queen, in tiles.
var grabs_from := 0.0
var fights_from := 0.0
# From which hunger on one has enough, and goes home to eat.
var leaves_from := 1.0
var is_on := false

# Who is in front, by its id, or -1, and those behind it: the first is the closest.
var leader_id := -1
var row: Array[Ant] = []
# By which hole it has gone out last, and by which of the others it has gone in, and whether it has been in there since somebody has joined it.
var went_out_by := 0
var went_in_by := 0
# And where that hole is, because the others may have more than one nest (Kin). INF in a colony from before v0.14.
var went_in_at := Vector2.INF
var has_been_there := false
# Whether the workers take food in there as well.
var takes_food := false

var _way: DistanceField
var _way_changes := -1
var _way_to := Vector2.INF
var _until_way := 0.0
var _stands_for := 0.0
var _without_one_for := 0.0
var _stood_at := Vector2.INF


static func from_dict(own: Dictionary) -> Leading:
	if not is_tuning_valid(own):
		return null
	var leading := Leading.new()
	leading.retune(own)
	return leading


static func is_tuning_valid(own: Dictionary) -> bool:
	return own.is_empty() or TuningCheck.passes("Leading", own, ABOVE_ZERO, ZERO_OR_MORE, [])


func retune(own: Dictionary) -> void:
	is_on = not own.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(own[key]))


# --- Who comes along ------------------------------------------------------------------------------------

# The ant that this one could take along from where it is, or null: one at home that has nothing to do.
func who_could_come(ant: Ant, world: World) -> Ant:
	if not is_on or ant.scene_id != SceneSim.SceneId.NEST or ant.is_abroad or ant.carried != Ant.Carried.NOTHING or world.founding != null:
		return null
	return SpatialIndex.nearest_of(world.nest.ants, ant.position, touch_reach, func(other: Ant) -> bool: return other != ant and can_come(other) and Brawl.is_in_sight(ant, other, world.nest.terrain))


func can_come(ant: Ant) -> bool:
	return ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING and not ant.is_steered and ant.caste <= Ant.Caste.SOLDIER and ant.hunger() < leaves_from and not ant in row


func take_along(other: Ant, leader: Ant) -> void:
	if leader.id != leader_id:
		row.clear()
		leader_id = leader.id
		has_been_there = false
	row.append(other)
	other.state = Ant.State.FOLLOWING
	other.stride_left = 0.0
	other.rest_left = 0.0


func has(ant: Ant) -> bool:
	return ant in row


# The player goes on as another one, and the one it was so far walks behind that like all the others.
func hand_over(before: Ant, after: Ant) -> void:
	if not has_leader(before):
		return
	pass_to(after)
	take_along(before, after)


func leave_row(ant: Ant) -> void:
	row.erase(ant)


func has_leader(ant: Ant) -> bool:
	return ant.id == leader_id and not row.is_empty()


# Another one goes in front from now on: one of the row, because the first has died, or the one that the player has gone on as.
func pass_to(ant: Ant) -> void:
	leader_id = ant.id
	row.erase(ant)
	_until_way = 0.0


# All of them go back to their own business.
func disband(world: World) -> void:
	var all := row.duplicate()
	row.clear()
	leader_id = -1
	_way = null
	for ant: Ant in all:
		_let_go(ant, world)


func _let_go(ant: Ant, world: World) -> void:
	row.erase(ant)
	if ant.is_abroad or ant.state != Ant.State.FOLLOWING:
		return  # In the nest of the others it finds its way out by itself.
	world.foraging().take_over(ant)
	if ant.scene_id == SceneSim.SceneId.SURFACE and ant.carried == Ant.Carried.NOTHING:
		ant.state = Ant.State.RETURNING


# The one of the row that is closest to a place, for the player to go on as when the one in front has died. Null if there is none.
func next_after(dead: Ant) -> Ant:
	var same := row.filter(func(ant: Ant) -> bool: return ant != dead and ant.health > 0.0 and ant.caste == Ant.Caste.WORKER and ant.is_abroad == dead.is_abroad and ant.scene_id == dead.scene_id)
	return SpatialIndex.nearest_of(same, dead.position, INF, func(_ant: Ant) -> bool: return true)


# --- Walking behind it --------------------------------------------------------------------------------

# One tick of `dt` seconds, for all those that are at home or outside.
func update(world: World, dt: float) -> void:
	if row.is_empty():
		return
	var leader := find_leader(world)
	if leader == null:
		_without_one_for += dt
		if _without_one_for > WAITS_FOR_NEXT:
			disband(world)
		return
	_without_one_for = 0.0
	if leader.is_abroad:
		has_been_there = true
		went_in_by = leader.entrance_id
		went_out_by = leader.left_by
	elif leader.scene_id == SceneSim.SceneId.SURFACE:
		went_out_by = leader.entrance_id
	elif has_been_there:
		disband(world)  # They are back home from there.
		return
	for ant: Ant in row.duplicate():
		if ant == leader or not _is_there(ant, world):
			row.erase(ant)
		elif ant.state == Ant.State.BRAWLING:
			continue  # It will come after them.
		elif ant.state != Ant.State.FOLLOWING:
			row.erase(ant)  # It has something more important to do.
		elif not ant.is_abroad and (ant.carried != Ant.Carried.NOTHING or ant.hunger() >= leaves_from):
			_let_go(ant, world)
	_look_for_way(leader, world.nest if not leader.is_abroad else null, world.movement(), dt)
	_stands_for = _stands_for + dt if leader.position.distance_to(_stood_at) < STILL else 0.0
	_stood_at = leader.position
	var before := leader
	for ant: Ant in row.duplicate():
		if ant.state != Ant.State.FOLLOWING or ant.is_abroad:
			continue
		if ant.scene_id == SceneSim.SceneId.NEST:
			_go_in_nest(ant, leader, world, dt)
		else:
			_go_outside(ant, leader, before, world, dt)
			if ant.scene_id == leader.scene_id:
				before = ant


func find_leader(world: World) -> Ant:
	return find(leader_id, world)


# The ant of this colony with this id, wherever it is, or null.
static func find(ant_id: int, world: World) -> Ant:
	for scene in world.scenes:
		var ant := scene.find_ant(ant_id)
		if ant != null:
			return ant
	for ant in world.abroad:
		if ant.id == ant_id:
			return ant
	return null


static func _is_there(ant: Ant, world: World) -> bool:
	return ant.health > 0.0 and (ant in world.abroad if ant.is_abroad else ant in world.scenes[ant.scene_id].ants)


# The way to the one in front, in the nest that it is in, and the row in the order in which they come to it.
func _look_for_way(leader: Ant, nest: NestSim, movement: Movement, dt: float) -> void:
	_until_way -= dt
	if leader.scene_id == SceneSim.SceneId.SURFACE:
		_way = null
		if _until_way <= 0.0:
			_until_way = WAY_EVERY
			_sort_by(func(ant: Ant) -> float: return ant.position.distance_to(leader.position) if ant.scene_id == leader.scene_id else INF)
		return
	if nest == null or _until_way > 0.0:
		return
	_until_way = WAY_EVERY
	if _way == null or _way_changes != nest.terrain.changes() or _way_to.distance_to(leader.position) > MOVED:
		_way = DistanceField.to_any(nest.terrain, PackedVector2Array([leader.position]), movement.step_across_reach, movement.step_cost())
		_way_changes = nest.terrain.changes()
		_way_to = leader.position
	_sort_by(func(ant: Ant) -> float: return _way.distance_from(ant.square, ant.segment_index) if ant.scene_id == leader.scene_id and ant.is_abroad == leader.is_abroad and ant.is_on_surface() else INF)


func _sort_by(how_far: Callable) -> void:
	var far := {}
	for ant in row:
		far[ant] = how_far.call(ant)
	# Where two are equally far away the older one goes first, so that chance has no say in it.
	row.sort_custom(func(one: Ant, other: Ant) -> bool: return far[one] < far[other] if far[one] != far[other] else one.id < other.id)


# Behind it along the walls, or out of the hole by which it has left.
func _go_in_nest(ant: Ant, leader: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var movement := world.movement()
	if leader.scene_id == SceneSim.SceneId.NEST and not leader.is_abroad:
		walk_behind(ant, row.find(ant), nest, movement, dt)
		return
	var entrance := nest.entrances[went_out_by] if went_out_by < nest.entrances.size() else nest.entrances[0]
	ant.entrance_id = entrance.id
	if movement.follow(ant, nest.terrain, entrance.way, dt, catches_up) and nest.entrance_at(ant) != null:
		world.go_out(ant)
		if leader.scene_id == SceneSim.SceneId.SURFACE:
			ant.bearing = (leader.position - ant.position).angle()


# In the nest that the one in front is in too. `place` is how many go before it.
func walk_behind(ant: Ant, place: int, nest: NestSim, movement: Movement, dt: float) -> void:
	if _way == null or not ant.is_on_surface():
		movement.amble(ant, nest.terrain, 0.0, dt)
		return
	var far := _way.distance_from(ant.square, ant.segment_index)
	if far <= gap * (place + 1):
		movement.amble(ant, nest.terrain, 0.0, dt)
	else:
		movement.follow(ant, nest.terrain, _way, dt, catches_up if far > gap * (place + 1 + BEHIND) else 1.0)


# After the one that goes before it, or into the hole into which that has gone.
func _go_outside(ant: Ant, leader: Ant, before: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	var goal := before.position
	var keeps := gap
	if leader.scene_id == SceneSim.SceneId.SURFACE and _stands_for > GATHERS_AFTER:
		# It waits. So they come together around it, each in a place of its own.
		var place := row.find(ant)
		goal = leader.position + Vector2.from_angle(place * 2.4 + leader.bearing + PI) * gap * (1.0 + 0.55 * sqrt(place))
		keeps = 0.2
	elif leader.is_abroad:
		goal = went_in_at if went_in_at != Vector2.INF else surface.others_entrances[went_in_by].place if went_in_by < surface.others_entrances.size() else ant.position
		keeps = 0.0
	elif leader.scene_id == SceneSim.SceneId.NEST:
		goal = surface.entrances[leader.entrance_id].place
		keeps = 0.0
	if walk_to(ant, goal, keeps, catches_up if goal.distance_to(ant.position) > gap * BEHIND else 1.0, world, dt):
		return
	if leader.scene_id == SceneSim.SceneId.NEST and not leader.is_abroad and surface.is_going_in(ant):
		world.come_in(ant)


# One tick on the way to a place outside, at this share of its speed. Returns whether it is within `keeps` tiles of it.
static func walk_to(ant: Ant, goal: Vector2, keeps: float, share: float, world: World, dt: float) -> bool:
	var way := goal - ant.position
	if way.length() <= keeps:
		return true
	ant.wanted_bearing = way.angle()
	world.movement().walk(ant, share, dt, world.surface)
	ant.position = world.surface.beside_trunks(ant.position.clamp(Vector2.ZERO, world.surface.size), ant.bearing)
	if world.surface.plants != null:
		ant.position = world.surface.plants.beside_stems(ant.position, ant.bearing)
	return false


# Whether an ant that is outside goes into the nest of the others now (Visits).
func goes_in(ant: Ant, world: World) -> bool:
	if ant.state != Ant.State.FOLLOWING or not ant in row:
		return false
	var leader := find_leader(world)
	return leader != null and leader.is_abroad


# --- In the nest of the others -----------------------------------------------------------------------

# One tick for all ants of `guests` that are in the nest of `host` and that nobody steers. Those that are being held do what they can about that (Brawl).
func go_on_abroad(guests: World, host: World, brawl: Brawl, dt: float) -> void:
	var nest := host.nest
	if nest.visitors.is_empty():
		return
	var leader := find_leader(guests)
	if leader != null and leader.is_abroad and not row.is_empty():
		_look_for_way(leader, nest, host.movement(), dt)
	for ant: Ant in nest.visitors.duplicate():
		if ant.guest_of != guests.nest_number:
			continue  # It has come from another nest of the same colony (Kin).
		if ant.is_steered or ant.health <= 0.0 or ant.was_held or ant.dazed_left > 0.0 or ant.state == Ant.State.ERRAND:
			continue
		if ant.carried != Ant.Carried.NOTHING or leader == null or not leader.is_abroad or not ant in row or ant.hunger() >= leaves_from or brawl.is_badly_hurt(ant, guests):
			_get_out(ant, host, dt)
		elif ant.is_biting:
			host.movement().amble(ant, nest.terrain, 0.0, dt)
		elif ant.caste == Ant.Caste.SOLDIER and _goes_for_queen(ant, host, brawl, dt):
			continue
		elif ant.caste == Ant.Caste.WORKER and (_goes_for_larva(ant, host, dt) or (takes_food and _goes_for_food(ant, host, dt))):
			continue
		else:
			walk_behind(ant, row.find(ant), nest, host.movement(), dt)


# By the nearest hole, with whatever it has. Outside it goes home.
func _get_out(ant: Ant, host: World, dt: float) -> void:
	var nest := host.nest
	if ant.larva != null and ant.carried != Ant.Carried.LARVA:
		host.brood().let_go(ant)
	if ant.is_on_surface() and nest.way_in.distance_from(ant.square, ant.segment_index) == INF:
		host.movement().amble(ant, nest.terrain, 0.0, dt)  # Somebody has closed the way. It waits.
		return
	var entrance := nest.nearest_entrance(ant)
	if host.movement().follow(ant, nest.terrain, entrance.way, dt, catches_up) and nest.entrance_at(ant) != null:
		ant.entrance_id = nest.entrance_at(ant).id
		host.leaving.append(ant)


# A larva close by that nobody has, and that no other one of them is after.
func _goes_for_larva(ant: Ant, host: World, dt: float) -> bool:
	var larva := ant.larva
	if larva == null or larva.is_carried or not larva in host.colony.larvae or larva.place.distance_to(ant.position) > grabs_from * 1.5:
		host.brood().let_go(ant)
		larva = null
		var closest := grabs_from
		for one in host.colony.larvae:
			if one.scene_id == host.nest.id and not one.is_carried and one.carrier_id < 0 and one.place.distance_to(ant.position) < closest:
				closest = one.place.distance_to(ant.position)
				larva = one
		if larva == null:
			return false
		ant.larva = larva
		larva.carrier_id = ant.id
	if host.brood().go_to(ant, larva.place, host, dt):
		host.brood().take(ant, larva)
	return true


# A piece of meat or a crumb, whatever is close by.
func _goes_for_food(ant: Ant, host: World, dt: float) -> bool:
	var nest := host.nest
	var larder := host.foods().larder_with_meat(nest)
	if larder != null and larder.place.distance_to(ant.position) <= host.handling().granary_reach:
		host.foods().take_piece(larder, ant, host)
		return true
	var store := nest.store_near(ant.position)
	if not host.colony.is_a_crumb(store.food):
		return false
	if store.place.distance_to(ant.position) <= host.handling().granary_reach:
		ant.load_kind = host.colony.take_crumb(store)
		ant.carried = Ant.Carried.FOOD
		host.report(SimEvent.Type.FOOD_TAKEN, nest.id, ant.position, ant.id)
		return true
	host.movement().follow(ant, nest.terrain, nest.way_to_place(store.place, host.movement()), dt)
	return true


func _goes_for_queen(ant: Ant, host: World, brawl: Brawl, dt: float) -> bool:
	var queen := host.nest.queen
	if host.colony.is_queen_dead or queen.place.distance_to(ant.position) > fights_from:
		return false
	if Brawl.can_bite_queen(ant, host):
		brawl.bite_queen(ant, host, dt)
	else:
		host.brood().go_to(ant, queen.place, host, dt)
	return true
