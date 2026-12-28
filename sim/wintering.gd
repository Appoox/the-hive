# sim/wintering.gd
# What the workers do about the cold (DESIGN.md §10.6). They close the shafts that the player has left open, but late: only
# when it has been frozen inside for a while, and slowly, one shaft after the other. In spring they open them again
# (Digging).
class_name Wintering
extends RefCounted

# A worker looks for a place in the shaft from so deep on, in tiles, and further down in such steps.
const FROM := 3.2
const STEP := 0.7
const TO := 12.0
# If it has not got there and done it by then, in seconds, somebody else has to try.
const PATIENCE := 90.0
# How often it is looked at where there is room to sit in the nursery, in seconds, and how far from the walls, in tiles.
const LOOKS_EVERY := 3.0
const AT_THE_ENDS := 0.5

# For how long it has been frozen inside, in seconds.
var frozen_for := 0.0

# The worker that is at it, by its ID, or -1. Where the earth is to come down, and where it stands for that.
var _worker_id := -1
var _plug: Closing.Plug
var _stand := Vector2.ZERO
var _patience := 0.0
var _until_look := 0.0


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	var frost := world.frost()
	if not world.nest.is_winter:
		_give_up(world)
		frozen_for = 0.0
		_until_look = 0.0
		return
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_EVERY
		var ends := world.nest.floor_ends(world.nest.floor_below(world.nest.nursery))
		world.nest.huddle = Vector2(maxf(ends.x + AT_THE_ENDS, world.nest.nursery.x - Foraging.HUDDLE), minf(ends.y - AT_THE_ENDS, world.nest.nursery.x + Foraging.HUDDLE))
	if not frost.is_on:
		return
	var ant := world.find_ant(_worker_id) if _worker_id >= 0 else null
	if ant != null:
		_go_on(ant, world, dt)
		return
	_worker_id = -1
	var entrance := _draughtiest(world)
	if entrance == null:
		frozen_for = 0.0
		return
	frozen_for += dt
	if frozen_for >= frost.closes_after:
		_send(entrance, world)


# The entrance that has let in the most frost, or null if it is not frozen inside because of any of them. One whose shaft
# is closed somewhere does not matter any more.
func _draughtiest(world: World) -> Entrance:
	var found: Entrance = null
	var frost := world.frost()
	for entrance in world.nest.entrances:
		if entrance.id < frost.let_in.size() and entrance.id < frost.gets_to_them.size() and frost.gets_to_them[entrance.id] == 1 \
				and frost.let_in[entrance.id] >= Frost.INSIDE_TILES and (found == null or frost.let_in[entrance.id] > frost.let_in[found.id]):
			found = entrance
	return found


func _send(entrance: Entrance, world: World) -> void:
	var nest := world.nest
	var plug := _place_in(entrance, world)
	if plug == null:
		frozen_for = 0.0  # It takes a while to look for one, so not again at once.
		return
	# On the side that is away from the entrance.
	var stand := plug.ends[0] if plug.ends[0].y > plug.ends[1].y else plug.ends[1]
	var ant := SpatialIndex.nearest_of(nest.ants, stand, INF, func(one: Ant) -> bool: return one.caste == Ant.Caste.WORKER and not one.is_steered \
		and one.state == Ant.State.IDLE and one.carried == Ant.Carried.NOTHING and one.position.y > plug.middle.y)
	if ant == null:
		return
	_plug = plug
	_stand = stand
	_worker_id = ant.id
	_patience = PATIENCE
	ant.state = Ant.State.CLOSING_UP
	ant.work_left = world.frost().closes_in


# Whether the shaft below an entrance could be closed anywhere (Rest).
func can_close(entrance: Entrance, world: World) -> bool:
	return _place_in(entrance, world) != null


# Where in the shaft below an entrance it could be closed, as near to the top as that goes, or null. Never between the
# brood and a store: there may be another way in, and then the cold still gets to one of them, but nobody starves.
func _place_in(entrance: Entrance, world: World) -> Closing.Plug:
	var y := FROM
	while y <= TO:
		var plug := world.closing().plug_in_shaft(entrance, y, world)
		if plug != null and world.closing().leaves_them_together(plug, world.nest):
			return plug
		y += STEP
	return null


# One tick in the life of the worker that closes a shaft: on its way there, or at it.
func _go_on(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	_patience -= dt * world.movement().quickness(ant)
	if ant.is_steered or ant.state != Ant.State.CLOSING_UP or _patience <= 0.0 or nest.terrain.is_solid(nest.terrain.cell_at(_plug.middle)):
		_give_up(world)
		return
	if not world.brood().go_to(ant, _stand, world, dt) and ant.position.distance_to(_stand) > 1.0:
		return
	world.movement().amble(ant, nest.terrain, 0.0, dt)
	ant.digging = true
	ant.bite_centre = _plug.middle
	ant.work_left -= dt
	if ant.work_left <= 0.0:
		world.closing().close(_plug, world)
		_give_up(world)
		frozen_for = 0.0


# Nobody is at it any more.
func _give_up(world: World) -> void:
	var ant := world.find_ant(_worker_id) if _worker_id >= 0 else null
	if ant != null and ant.state == Ant.State.CLOSING_UP:
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		ant.digging = false
	_worker_id = -1
	_plug = null
