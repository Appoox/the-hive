# sim/closing.gd
# Closing a tunnel (DESIGN.md §4.6, §15.4). The player's ant can do that: it brings the
# earth down behind it, and nothing gets past there any more, neither the worm nor any ant.
# When all is quiet again the workers dig the tunnel open, as slowly as they dig anything.
# But not one that a worm has dug: that stays closed, and its hole falls in, unless they need what is behind it.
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
# How often it is looked whether a tunnel stays closed and whether a shaft that leads nowhere is empty, in seconds.
const LOOKS_EVERY := 0.5
# Whether a worm has dug a tunnel is looked for in so many places on the way across it.
const ACROSS := 9
# So far below the top a hole is open for certain, and its shaft leans no further to the side than this right below it, both in tiles.
const IN_THE_HOLE := 0.1
const BELOW_HOLE := 1.5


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
	# Whether the player has just closed it, and it is still to be decided whether it stays closed (Closing.update). Until then nobody opens it.
	var is_fresh := false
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
var _until_look := 0.0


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


# The same from any place on a wall, as Surface.nearest() returns one, in a nest that has only just been begun (Founding).
func plug_from(place: Dictionary, world: World) -> Plug:
	return _plug_across(place, world, true)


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
	var width: float = behind["point"].distance_to(far_side["point"])
	if middle.y < BELOW_TOP + plug_radius:
		# The tunnel of a worm can be closed right below its hole: that falls in then, and often it runs into another shaft not much further down.
		if middle.y < FIRST_BELOW_TOP + plug_radius or not (is_first or _is_below_worms_hole(middle, segment.normal(), width, nest)):
			return null
	if not _is_clear_of_worm(middle, world):
		return null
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
	plug.is_fresh = true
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


# --- For good -----------------------------------------------------------------------------------------

# One tick of `dt` seconds. Once all is quiet at home it is decided what becomes of a tunnel that the player has closed. As long as there is a worm in the nest it is a closed tunnel like any other: the worm can still dig through it.
#
# It has to be decided right then. That is when those come home that have brought larvae to safety outside, and nobody is to go in by a hole that leads nowhere.
func update(world: World, dt: float) -> void:
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look = LOOKS_EVERY
	var nest := world.nest
	for entrance in nest.entrances:
		if entrance.is_falling_in:
			_fall_in(entrance, world)
	var worm := world.raids().worm
	if nest.is_alarmed or (worm != null and worm.is_alive() and worm.head.scene_id == nest.id):
		return
	for plug: Plug in nest.plugs.duplicate():
		if plug.is_fresh:
			plug.is_fresh = false
			_decide(plug, world)


# A tunnel that a worm has dug is no more than earth again from now on, and nobody opens it. Any other one the workers dig open, and that one too if they need what is behind it.
func _decide(plug: Plug, world: World) -> void:
	var nest := world.nest
	var before := joined_to_brood(nest)
	var after := joined_to_brood(nest, plug)
	var cut_off := nest.entrances.filter(func(entrance: Entrance) -> bool:
		return not entrance.is_fallen_in and is_joined(before, hole_of(entrance), nest) and not is_joined(after, hole_of(entrance), nest))
	if not _is_worms(plug, nest, cut_off) or _is_needed(before, after, world):
		return
	nest.plugs.erase(plug)
	for entrance: Entrance in cut_off:
		shut(entrance, world)


# Nobody goes in by this hole any more: it leads nowhere. Whoever is out and has come by it goes home by another.
func shut(entrance: Entrance, world: World) -> void:
	entrance.is_fallen_in = true
	entrance.is_falling_in = true
	world.go_by_another(entrance)
	_fall_in(entrance, world)


# Somebody has just dug up to the top from below. If that is from a place that is shut off from the brood, and nothing is kept there, the hole leads nowhere, and is gone again as soon as everybody is out. Until v0.14
# ants went home by it, and stood at the bottom for ever.
func look_at_new_hole(entrance: Entrance, world: World) -> void:
	var nest := world.nest
	if entrance.made_by_worm or world.founding != null or world.is_unsettled or world.surface.is_wild or is_joined(joined_to_brood(nest), hole_of(entrance), nest):
		return
	var shaft: Array[PackedByteArray] = [nest.terrain.cells_joined_to(hole_of(entrance))]
	if not world.colony.is_queen_dead and is_joined(shaft, nest.queen.place, nest):
		return
	if (nest.stores + nest.larders).any(func(store: NestSim.Store) -> bool: return store.food > 0.0 and is_joined(shaft, store.place, nest)):
		return
	if world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_at_home() and is_joined(shaft, larva.place, nest)):
		return
	shut(entrance, world)


# Whether a worm has dug this tunnel: most of the way across, or it leads to nothing but holes that worms have made.
func _is_worms(plug: Plug, nest: NestSim, cut_off: Array[Entrance]) -> bool:
	return _has_worm_dug(plug.middle, plug.way.orthogonal(), plug.width, nest) or (not cut_off.is_empty() and cut_off.all(func(entrance: Entrance) -> bool: return entrance.made_by_worm))


# Whether a worm has dug most of the way from wall to wall here.
func _has_worm_dug(middle: Vector2, across: Vector2, width: float, nest: NestSim) -> bool:
	# There may be hundreds of bites after a while, and only a few are close by.
	var close_by: Array[Vector3] = []
	for bite in nest.worms_bites:
		if middle.distance_to(Vector2(bite.x, bite.y)) <= bite.z + width / 2.0:
			close_by.append(bite)
	var dug := 0
	for i in range(ACROSS):
		var place := middle + across * width * ((i + 0.5) / ACROSS - 0.5)
		if close_by.any(func(bite: Vector3) -> bool: return place.distance_to(Vector2(bite.x, bite.y)) <= bite.z):
			dug += 1
	return dug * 2 > ACROSS


# Whether this place not far below the top is in the tunnel of a worm. In a colony from before its bites were noted, it is if the nearest hole is one that a worm has made.
func _is_below_worms_hole(middle: Vector2, across: Vector2, width: float, nest: NestSim) -> bool:
	if _has_worm_dug(middle, across, width, nest):
		return true
	var nearest: Entrance = null
	for entrance in nest.entrances:
		if nearest == null or absf(entrance.x - middle.x) < absf(nearest.x - middle.x):
			nearest = entrance
	return nearest.made_by_worm and absf(nearest.x - middle.x) < BELOW_HOLE


# Whether the colony needs anything that was joined to the brood before and is not after: the queen, food, larvae, or the last way out. Or whether an ant is shut in there. Whoever can get out by a hole is not, and brings a larva along that it carries (Brood). But in winter nobody goes out.
func _is_needed(before: Array[PackedByteArray], after: Array[PackedByteArray], world: World) -> bool:
	var nest := world.nest
	var is_cut_off := func(place: Vector2) -> bool: return is_joined(before, place, nest) and not is_joined(after, place, nest)
	if not nest.entrances.any(func(entrance: Entrance) -> bool: return not entrance.is_fallen_in and is_joined(after, hole_of(entrance), nest)):
		return true
	if not world.colony.is_queen_dead and is_cut_off.call(nest.queen.place):
		return true
	if (nest.stores + nest.larders).any(func(store: NestSim.Store) -> bool: return store.food > 0.0 and is_cut_off.call(store.place)):
		return true
	if world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_at_home() and is_cut_off.call(larva.place)):
		return true
	var shafts: Array[PackedByteArray] = []
	for ant in nest.ants:
		var nose := NestSim.nose_of(ant)
		if not is_cut_off.call(nose):
			continue
		if nest.is_winter:
			return true
		if shafts.is_empty():
			for entrance in nest.entrances:
				if not entrance.is_fallen_in and is_cut_off.call(hole_of(entrance)):
					shafts.append(nest.terrain.cells_joined_to(hole_of(entrance)))
		if not is_joined(shafts, nose, nest):
			return true
	return false


# Everybody who is still in a shaft that leads nowhere comes out of it. Then the earth comes down.
func _fall_in(entrance: Entrance, world: World) -> void:
	var nest := world.nest
	var shaft: Array[PackedByteArray] = [nest.terrain.cells_joined_to(hole_of(entrance))]
	if is_joined(shaft, nest.nursery, nest):
		# Somebody has dug it open again meanwhile.
		entrance.is_falling_in = false
		entrance.is_fallen_in = false
		return
	world.go_by_another(entrance)
	var is_anybody_there := false
	for ant in nest.everybody():
		if not is_joined(shaft, NestSim.nose_of(ant), nest):
			continue
		is_anybody_there = true
		if _is_to_leave(ant, shaft, world):
			ant.state = Ant.State.FORAGING
			ant.entrance_id = entrance.id
	if is_anybody_there:
		return
	entrance.is_falling_in = false
	world.let_hole_fall_in(entrance, true)
	nest.note_hollow(shaft[0])


# Whether an ant has to be sent out of a shaft that leads nowhere any more. Whoever carries something out goes anyway, and so does whoever walks behind one that does.
func _is_to_leave(ant: Ant, shaft: Array[PackedByteArray], world: World) -> bool:
	if ant.is_steered or ant in world.nest.visitors or ant.state == Ant.State.ERRAND or not ant.carried in [Ant.Carried.NOTHING, Ant.Carried.FOOD, Ant.Carried.MEAT]:
		return false
	var leader := world.leading().find_leader(world) if ant.state == Ant.State.FOLLOWING else null
	return leader == null or (leader.scene_id == world.nest.id and not leader.is_abroad and not is_joined(shaft, NestSim.nose_of(leader), world.nest))


# What one can get to from the brood if every closed tunnel were open but this one: the others will be again. In pieces, each as Terrain.cells_joined_to has it. If cells are given it is as if those were solid.
static func joined_to_brood(nest: NestSim, closed: Plug = null, solid := PackedByteArray()) -> Array[PackedByteArray]:
	var joined: Array[PackedByteArray] = [nest.terrain.cells_joined_to(nest.nursery, solid)]
	var others := nest.plugs.filter(func(plug: Plug) -> bool: return plug != closed)
	var i := 0
	while i < others.size():
		var is_first := is_joined(joined, others[i].ends[0], nest)
		if is_first == is_joined(joined, others[i].ends[1], nest):
			i += 1
			continue
		joined.append(nest.terrain.cells_joined_to(others[i].ends[1 if is_first else 0], solid))
		others.remove_at(i)
		i = 0  # Behind it there may be the way to one that could not be got at before.
	return joined


static func hole_of(entrance: Entrance) -> Vector2:
	return Vector2(entrance.x, IN_THE_HOLE)


static func is_joined(joined: Array[PackedByteArray], place: Vector2, nest: NestSim) -> bool:
	return joined.any(func(cells: PackedByteArray) -> bool: return nest.terrain.is_among(cells, place))
