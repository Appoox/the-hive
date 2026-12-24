# sim/closing.gd
# Closing a tunnel (DESIGN.md §4.6, §15.4). Only the player's ant can do that: it brings the
# earth down behind it, and nothing gets past there any more, neither the worm nor any ant.
# When all is quiet again the workers dig the tunnel open, as slowly as they dig anything.
class_name Closing
extends RefCounted

# The keys this class reads from the "nestwork" section of data/tuning.json: those that must
# be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["tunnel_width_max", "plug_radius"]
const ZERO_OR_MORE: Array[String] = ["close_time"]
# How far behind the ant the plug begins, in tiles.
const BEHIND := 0.45
# A plug keeps so far below the top of the ground, in tiles. An entrance itself never
# closes: there is always a hole for ants to go into, even if it leads nowhere.
const BELOW_TOP := 1.7
# The worm must be further from the plug than this, in tiles from its middle line.
const CLEAR_OF_WORM := 0.5
# If the tunnel ends within half of this many tiles on either side of the plug, there is
# nothing to close off. It is looked at in steps of this many. In tiles.
const DEAD_END := 5.0
const DEAD_END_STEP := 0.4
# The bite that opens a plug again is this much larger than the plug, in tiles.
const OPENED_WIDER := 0.12


# A place where a tunnel has been closed.
class Plug:
	var middle: Vector2
	# A place on the wall on either side of it, for the ways there.
	var ends := PackedVector2Array()

	func _init(place: Vector2, along: Vector2, radius: float) -> void:
		middle = place
		ends = [place - along * (radius + 0.3), place + along * (radius + 0.3)]


# How long the button has to be held, in seconds. What is no wider than this is a tunnel, in
# tiles. And how far a plug goes from its middle.
var close_time: float
var tunnel_width_max: float
var plug_radius: float

# The last place that could be closed while the button has been held, or null.
var _last: Plug


# Reads and checks what it needs of the "nestwork" tuning section. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(nestwork_tuning: Dictionary) -> Closing:
	if not TuningCheck.passes("Closing", nestwork_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	# Any smaller, and there would be a way past it along the walls.
	if float(nestwork_tuning["plug_radius"]) < float(nestwork_tuning["tunnel_width_max"]) / 2.0:
		push_error("Closing: plug_radius must be at least half of tunnel_width_max, got %s." % float(nestwork_tuning["plug_radius"]))
		return null
	var closing := Closing.new()
	closing.close_time = float(nestwork_tuning["close_time"])
	closing.tunnel_width_max = float(nestwork_tuning["tunnel_width_max"])
	closing.plug_radius = float(nestwork_tuning["plug_radius"])
	return closing


# Where the earth would come down behind this ant, or null if there is no tunnel, or that
# would be too close to the top or to the worm. The ant itself may be out of the tunnel
# already.
func plug_behind(ant: Ant, world: World) -> Plug:
	var nest := world.nest
	if ant.scene_id != nest.id or not ant.is_on_surface():
		return null
	var here := {"square": ant.square, "index": ant.segment_index, "point": ant.position}
	var behind := Surface.along(nest.terrain, here, plug_radius + BEHIND, ant.facing_sign < 0)
	if behind.is_empty():
		return null
	var segment: Surface.Segment = Surface.segments_in(nest.terrain, behind["square"])[behind["index"]]
	var far_side := Surface.first_hit(nest.terrain, behind["point"], segment.normal(), tunnel_width_max)
	if far_side.is_empty() or _is_dead_end(nest.terrain, behind, far_side["point"], true) \
			or _is_dead_end(nest.terrain, behind, far_side["point"], false):
		return null
	var middle: Vector2 = (behind["point"] + far_side["point"]) / 2.0
	if middle.y < BELOW_TOP + plug_radius:
		return null
	if not _is_clear_of_worm(middle, world):
		return null
	return Plug.new(middle, segment.direction(), plug_radius)


func _is_clear_of_worm(middle: Vector2, world: World) -> bool:
	var worm := world.raids().worm
	return worm == null or worm.distance_to(middle, world.nest.id) >= plug_radius + CLEAR_OF_WORM


# Whether the outline soon comes round from `place` to the far side of the tunnel. That is so
# at the end of a chamber or of a tunnel that leads nowhere.
func _is_dead_end(terrain: Terrain, place: Dictionary, far_side: Vector2, forward: bool) -> bool:
	var there := place
	var way := 0.0
	while way < DEAD_END:
		there = Surface.along(terrain, there, DEAD_END_STEP, forward)
		if there.is_empty():
			return false  # Out at the rim of an entrance.
		way += DEAD_END_STEP
		if there["point"].distance_to(far_side) <= DEAD_END_STEP:
			return true
	return false


# One tick with the button held. Once it has been held for long enough the earth comes down,
# wherever that is behind the ant by then. If the ant has run out of the tunnel meanwhile, it
# comes down at the last place that the ant came through. Returns whether it has.
func press(ant: Ant, world: World, dt: float) -> bool:
	if ant.closing_time <= dt:
		_last = null  # The button has only just been pressed.
	var here := plug_behind(ant, world)
	if here != null:
		_last = here
	ant.closing_time += dt
	if ant.closing_time < close_time:
		return false
	ant.closing_time = 0.0
	var plug := _last
	_last = null
	if plug == null or not _is_clear_of_worm(plug.middle, world) or ant.position.distance_to(plug.middle) < plug_radius:
		return false
	close(plug, world)
	return true


func close(plug: Plug, world: World) -> void:
	var nest := world.nest
	var filled := nest.terrain.fill_in(plug.middle, plug_radius)
	for pile in nest.spoil:
		pile.cells = pile.cells.filter(func(cell: Vector2i) -> bool: return not cell in filled)
	nest.spoil = nest.spoil.filter(func(pile: Hauling.Pile) -> bool: return not pile.cells.is_empty())
	nest.way_to_spoil = null
	nest.plugs.append(plug)
	# What lay there lies beside it now.
	for larva in world.colony.larvae:
		if larva.scene_id == nest.id and larva.place.distance_to(plug.middle) < plug_radius:
			larva.place = plug.ends[0]
	for i in range(nest.loose_crumbs.size()):
		if nest.loose_crumbs[i].distance_to(plug.middle) < plug_radius:
			nest.loose_crumbs[i] = plug.ends[0]
	world.report(SimEvent.Type.TILE_COLLAPSED, nest.id, plug.middle)


# The bite that opens a plug again, for a worker that digs there (Digging).
func bite_for(plug: Plug) -> Digging.Bite:
	var bite := Digging.Bite.new(plug.middle, plug_radius + OPENED_WIDER, Vector2.ZERO)
	bite.plug = plug
	return bite
