# sim/rest.gd
# Whether the colony can rest until spring, or what is still in the way of that (DESIGN.md §10.6). In winter ants sit close together and wait. Whoever shows the World can let that
# time go by quickly while all is well, and has to stop as soon as something is the matter.
class_name Rest
extends RefCounted

enum Matter {
	NONE,
	NOT_WINTER,   # Or it is over in a moment.
	DANGER,
	OUTSIDE,      # Somebody is out in the snow.
	OPEN_SHAFT,   # The cold gets in there.
	COLD_BROOD,
	HUNGER,       # And there is nothing left in any store.
}

# It has to stay winter for so long, in seconds, or it is not worth it to begin.
const WORTH_IT := 20.0
# An ant is in need when it is so hungry, as a share.
const IN_NEED := 0.8
# Whether a shaft could be closed at all takes long to find out, so it is looked at again only after so many ticks, unless something has been dug.
const LOOKS_AGAIN := 200

# Where that is, in tiles, and in which scene.
var place := Vector2.ZERO
var scene_id := SceneSim.SceneId.NEST

# Which entrances could be closed, by their ids, and what that was worked out for: Terrain.changes() and the tick.
var _closable: Dictionary[int, bool] = {}
var _closable_for := Vector2i(-1, 0)


# What is the matter now, or NONE. It changes nothing in the World. Whoever rests already goes on until spring.
func look(world: World, is_resting := false) -> Matter:
	var nest := world.nest
	place = nest.nursery
	scene_id = nest.id
	if not world.seasons().is_winter() or world.founding != null or (not is_resting and world.seasons().left() < WORTH_IT):
		return Matter.NOT_WINTER
	if nest.is_alarmed or world.raids().is_about() or not world.thieves().thieves.is_empty():
		return Matter.DANGER
	for ant in world.surface.ants + world.abroad:
		place = ant.position
		scene_id = world.surface.id
		return Matter.OUTSIDE
	var entrance := _open_shaft(world)
	if entrance != null:
		place = Vector2(entrance.x, 0.0)
		return Matter.OPEN_SHAFT
	for larva in world.colony.larvae:
		if larva.scene_id == nest.id and world.frost().is_on and world.frost().is_too_cold(larva.place):
			place = larva.place
			return Matter.COLD_BROOD
	if nest.crumbs_to_spare <= 0 and not nest.has_meat:
		for ant in nest.ants:
			if ant.hunger() >= IN_NEED and ant.crop <= 0.0:
				place = ant.position
				return Matter.HUNGER
	return Matter.NONE


# An entrance through which the cold gets to the brood, the queen or a store, if it could be closed, or null.
func _open_shaft(world: World) -> Entrance:
	var frost := world.frost()
	if not frost.is_on:
		return null
	var now := Vector2i(world.nest.terrain.changes(), world.tick_count)
	if now.x != _closable_for.x or now.y - _closable_for.y > LOOKS_AGAIN or now.y < _closable_for.y:
		_closable.clear()
		_closable_for = now
	for entrance in world.nest.entrances:
		if entrance.id >= frost.gets_to_them.size() or frost.gets_to_them[entrance.id] == 0 or world.seasons().cold() * entrance.draught < Frost.FROZEN:
			continue
		if not _closable.has(entrance.id):
			_closable[entrance.id] = world.wintering().can_close(entrance, world)
		if _closable[entrance.id]:
			return entrance
	return null
