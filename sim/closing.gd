# sim/closing.gd
# Closing a tunnel (DESIGN.md §4.6, §15.4). The player's ant can do that: it brings the
# earth down behind it, and nothing gets past there any more, neither the worm nor any ant.
# When all is quiet again the workers dig the tunnel open, as slowly as they dig anything.
# In winter workers close the shafts by themselves, if the player has not (Wintering).
class_name Closing
extends RefCounted

# The keys this class reads from the "nestwork" section of data/tuning.json: those that must
# be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["tunnel_width_max", "plug_radius", "tunnel_width_most", "scrape_rate"]
const ZERO_OR_MORE: Array[String] = ["close_time", "dirt_reach"]
# How far behind the ant the plug begins, in tiles.
const BEHIND := 0.45
# Around a bend that may still be too close to the ant, and the earth would come down on it. Then it is so much further at a time, so many times, and at least so far from the plug, all but the second in tiles.
const FURTHER := 0.2
const FURTHER_TRIES := 8
const CLEAR_OF_ANT := 0.05
# A plug keeps so far below the top of the ground, in tiles. An entrance itself never
# closes: there is always a hole for ants to go into, even if it leads nowhere.
const BELOW_TOP := 1.7
# A young queen closes the shaft of her first nest right below the top, and with less of it below that (Founding), both in tiles.
const FIRST_BELOW_TOP := 0.5
const FIRST_DEAD_END := 0.9
# The worm must be further from the plug than this, in tiles from its middle line.
const CLEAR_OF_WORM := 0.5
# If the tunnel ends within half of this many tiles on either side of the plug, there is
# nothing to close off. It is looked at in steps of this many. In tiles.
const DEAD_END := 5.0
const DEAD_END_STEP := 0.4
# The bite that opens a plug again is this much larger than the plug, in tiles.
const OPENED_WIDER := 0.12
# How far a plug in a wide tunnel goes into the walls on both sides, in tiles.
const WIDER := 0.3


# A place where a tunnel has been closed.
class Plug:
	var middle: Vector2
	# A place on the wall on either side of it, for the ways there.
	var ends := PackedVector2Array()
	# Which way the tunnel goes there, and how wide it is, in tiles.
	var way: Vector2
	var width := 0.0
	# How many times as long a worker digs there as through a tunnel that has been closed from inside.
	var packed := 1.0
	# The way there from everywhere, to whichever side of it is nearer, and for which Terrain.changes() that is
	# (NestSim). It can be worked out again.
	const NOT_KEPT: Array[String] = ["way_there", "known_for"]
	var way_there: DistanceField
	var known_for := -1

	func _init(place: Vector2, along: Vector2, radius: float, across := 0.0) -> void:
		middle = place
		way = along
		width = across
		ends = [place - along * (radius + 0.3), place + along * (radius + 0.3)]

	# Whether this ant can get to either side of it.
	func is_in_reach(ant: Ant) -> bool:
		return way_there != null and ant.is_on_surface() and way_there.distance_from(ant.square, ant.segment_index) < INF


# How long the button has to be held, in seconds. What is no wider than this is a tunnel, in
# tiles. And how far a plug goes from its middle.
var close_time: float
var tunnel_width_max: float
var plug_radius: float
# Wider ones, up to this many tiles, need more earth than a plain plug. Loose dirt from up to so
# many tiles away goes in first. What is lacking the ant scrapes off the walls, so many square
# tiles in a second.
var tunnel_width_most: float
var dirt_reach: float
var scrape_rate: float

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
	closing.tunnel_width_most = maxf(float(nestwork_tuning["tunnel_width_most"]), closing.tunnel_width_max)
	closing.dirt_reach = float(nestwork_tuning["dirt_reach"])
	closing.scrape_rate = float(nestwork_tuning["scrape_rate"])
	return closing


# Where the earth would come down behind this ant, or null if there is no tunnel, or that
# would be too close to the top or to the worm. The ant itself may be out of the tunnel
# already.
func plug_behind(ant: Ant, world: World) -> Plug:
	var nest := world.nest
	if ant.scene_id != nest.id or not ant.is_on_surface():
		return null
	var here := {"square": ant.square, "index": ant.segment_index, "point": ant.position}
	for i in range(FURTHER_TRIES + 1):
		var behind := Surface.along(nest.terrain, here, plug_radius + BEHIND + FURTHER * i, ant.facing_sign < 0)
		var plug := _plug_across(behind, world) if not behind.is_empty() else null
		# Until v0.11.7 the button offered to close one that was too close, too, and then nothing happened.
		if plug == null or plug.middle.distance_to(ant.position) >= plug_radius + CLEAR_OF_ANT:
			return plug
	return null


# The same for the shaft below an entrance, about so deep down. `is_first` is for the shaft of a nest that has only just been begun.
func plug_in_shaft(entrance: Entrance, depth: float, world: World, is_first := false) -> Plug:
	var nest := world.nest
	var way := entrance.way
	var there := Surface.nearest(nest.terrain, Vector2(entrance.x, depth))
	if there.is_empty() or absf(there["point"].y - depth) > 1.0 or way.distance_from(there["square"], there["index"]) == INF:
		return null
	return _plug_across(there, world, is_first)


# From this place on a wall across to the other side, if that is a tunnel.
func _plug_across(behind: Dictionary, world: World, is_first := false) -> Plug:
	var nest := world.nest
	var segment: Surface.Segment = Surface.segments_in(nest.terrain, behind["square"])[behind["index"]]
	var far_side := Surface.first_hit(nest.terrain, behind["point"], segment.normal(), tunnel_width_most)
	var goes_on_for := FIRST_DEAD_END if is_first else DEAD_END
	if far_side.is_empty() or _is_dead_end(nest.terrain, behind, far_side["point"], true, goes_on_for) \
			or _is_dead_end(nest.terrain, behind, far_side["point"], false, goes_on_for):
		return null
	var middle: Vector2 = (behind["point"] + far_side["point"]) / 2.0
	if middle.y < (FIRST_BELOW_TOP if is_first else BELOW_TOP) + plug_radius:
		return null
	if not _is_clear_of_worm(middle, world):
		return null
	var width: float = behind["point"].distance_to(far_side["point"])
	if width > tunnel_width_max and _is_in_chamber(middle, nest):
		return null
	return Plug.new(middle, segment.direction(), plug_radius, width)


# A chamber is hardly higher than a wide tunnel is wide. But nobody means to wall one up.
func _is_in_chamber(place: Vector2, nest: NestSim) -> bool:
	if nest.layout == null:
		return false
	return nest.layout.chambers.any(func(chamber: Digging.Chamber) -> bool:
		var from := chamber.from_x
		return place.y < chamber.floor_y and place.y > chamber.floor_y - Digging.CHAMBER_RADIUS * 2.0 - 0.3 \
			and place.x > minf(from, chamber.far_end) and place.x < maxf(from, chamber.far_end))


# Whether the brood, the queen and the stores could still be reached from each other if a tunnel were closed there, as far
# as they can be now.
func leaves_them_together(plug: Plug, nest: NestSim) -> bool:
	var before := nest.terrain.tiles_joined_to(nest.nursery)
	var after := nest.terrain.tiles_joined_to(nest.nursery, plug.middle, maxf(plug_radius, plug.width / 2.0 + WIDER))
	var places := PackedVector2Array([nest.nursery, nest.queen.place])
	for store in nest.stores:
		if store.food > 0.0:
			places.append(store.place)
	for place in places:
		var tile := floori(place.y) * nest.terrain.width_tiles() + floori(place.x)
		if before[tile] == 1 and after[tile] == 0:
			return false
	return true


# How long it takes to close a tunnel there, in seconds. A wide one takes longer, unless there
# is loose dirt close by.
func time_for(plug: Plug, world: World) -> float:
	if plug == null or plug.width <= tunnel_width_max:
		return close_time
	var cells_in_tile := float(world.nest.terrain.cells_per_tile * world.nest.terrain.cells_per_tile)
	var lacking := (plug.width - tunnel_width_max) * plug_radius * 2.0 - world.nest.dirt_near(plug.middle, dirt_reach) / cells_in_tile
	return close_time + maxf(lacking, 0.0) / scrape_rate


# How far an ant has got with it, from 0 to 1.
func share_done(ant: Ant, world: World) -> float:
	if ant.closing_time <= 0.0:
		return 0.0
	return clampf(ant.closing_time / maxf(time_for(_last, world), 0.01), 0.0, 1.0)


func _is_clear_of_worm(middle: Vector2, world: World) -> bool:
	var worm := world.raids().worm
	return worm == null or worm.distance_to(middle, world.nest.id) >= plug_radius + CLEAR_OF_WORM


# Whether the outline soon comes round from `place` to the far side of the tunnel. That is so
# at the end of a chamber or of a tunnel that leads nowhere.
func _is_dead_end(terrain: Terrain, place: Dictionary, far_side: Vector2, forward: bool, goes_on_for: float) -> bool:
	var there := place
	var way := 0.0
	while way < goes_on_for:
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
	if ant.closing_time < time_for(_last, world):
		return false
	ant.closing_time = 0.0
	var plug := _last
	_last = null
	if plug == null or not _is_clear_of_worm(plug.middle, world) or ant.position.distance_to(plug.middle) < plug_radius:
		return false
	close(plug, world, ant.id)
	return true


# `closed_by` is the id of the ant that does it, if it is one.
func close(plug: Plug, world: World, closed_by := -1) -> void:
	var nest := world.nest
	var filled: Array[Vector2i]
	if plug.width <= tunnel_width_max:
		filled = nest.terrain.fill_in(plug.middle, plug_radius)
	else:
		# As thick as a plain plug, and right across. The earth for it comes from close by.
		filled = nest.terrain.fill_across(plug.middle, plug.way, plug_radius, plug.width / 2.0 + WIDER)
	nest.take_dirt(plug.middle, filled.size(), dirt_reach)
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
	world.report(SimEvent.Type.TILE_COLLAPSED, nest.id, plug.middle, closed_by)


# The bite that opens a plug again, for a worker that digs there (Digging).
func bite_for(plug: Plug) -> Digging.Bite:
	var bite := Digging.Bite.new(plug.middle, plug_radius + OPENED_WIDER, Vector2.ZERO)
	bite.plug = plug
	return bite
