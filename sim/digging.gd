# sim/digging.gd
# How much room there is in the nest, and how workers make more (DESIGN.md §4.4, §8.3).
# Every ant needs some. When it is crowded the queen waits, and an idle worker digs: it
# widens a chamber, or digs a new one off the shaft, or takes the shaft further down.
# Whatever else has been dug, by the player above all, is room too.
#
# What is dug where goes by a plan (Layout), so that the nest keeps the shape of a real
# one (§4.8): low, flat chambers one below another, to the left and right of a steep
# shaft. Which of all that the ground has room for comes next is left to chance, so no
# two nests grow alike.
class_name Digging
extends RefCounted

# The keys this class reads from the "nestwork" section of data/tuning.json: those that
# must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["room_per_ant", "worker_dig_speed", "chamber_width_max", "chamber_spacing"]
const ZERO_OR_MORE: Array[String] = ["dig_chance"]
# How much ground is left standing between what is dug and anything open, in tiles.
const WALL := 1.2
# How far a chamber is widened at a time, and how far a new one goes at first, both in
# tiles. Less than the shortest is not worth the trouble.
const WIDEN_BY := 4.0
const FIRST_WIDTH := 6.0
const SHORTEST := 1.5
# How far each bite goes on from the last, in tiles.
const BITE_STEP := 0.6
# A bite of a chamber is this many times as far across as the chamber is high, and cut off
# flat at its floor and its roof. So those are level, however the bites follow each other,
# as they are in real nests.
const BITE_ACROSS := 1.25
# Half the width of the shaft, and half the height of a chamber, in tiles: about as in the
# hand-made nest.
const SHAFT_RADIUS := 0.62
const CHAMBER_RADIUS := 0.8
# How much deeper than the chamber across the shaft a new one lies, in tiles. Two at just
# the same height look built rather than dug.
const LOWER_BY := 0.5
# How far to one side the shaft may turn on its way down to the next chamber, in tiles.
const SHAFT_WANDER := 0.9
# In a nest that a young queen has founded the shaft goes on so far beyond the end of the first floor, and no stone may lie in its way for so much further
# than the next chamber is deep, in tiles.
const SHAFT_ASIDE := 0.3
const FIRST_DOWN := 2.0
# If the ground is not whole down there it is tried deeper: by this much at a time, in
# tiles, and so many times.
const DEEPER_BY := 1.5
const DEEPER_TRIES := 4
# Two chambers on the same side of the shaft may be this much closer to each other than
# the shaft goes down for the next one, as a share.
const CLOSEST := 0.75
# How likely each kind of work is, against the others.
const WIDENING := 3.0
const ACROSS := 2.0
const DEEPENING := 2.0
# When it looks whether ground is still whole it looks at places this far apart, in
# tiles. Nothing that ants dig is narrower.
const LOOK_STEP := 0.25
# A tunnel of the player's is one to go on with from so many bites on. Each of them begins no
# further than this from the last, in tiles.
const A_TUNNEL := 3
const NEXT_BITE := 1.6


# A chamber off the shaft.
class Chamber:
	var side: int       # 1 for one that lies to the right of the shaft, -1 to the left
	var far_end: float  # where it ends on that side, in tiles from the left of the map
	var floor_y: float
	var from_x: float   # where it begins: at the shaft, or at the end of a tunnel that the player has dug

	func _init(chamber_side: int, end: float, floor_height: float, start: float) -> void:
		side = chamber_side
		far_end = end
		floor_y = floor_height
		from_x = start

	# In the middle of it, just above its floor.
	func middle() -> Vector2:
		return Vector2((from_x + far_end) / 2.0, floor_y - 0.4)


# The tunnel that the player has dug last, up to where it ends now.
class Begun:
	var end: Vector2
	var way := Vector2.ZERO
	var bites := 1

	func _init(centre: Vector2) -> void:
		end = centre


# The shaft and the chambers off it, as far as digging goes by them.
class Layout:
	# From the top down.
	var shaft := PackedVector2Array()
	var chambers: Array[Chamber] = []

	# How far from the left the shaft is at this depth, in tiles.
	func shaft_x(depth: float) -> float:
		for i in range(1, shaft.size()):
			if depth <= shaft[i].y:
				return lerpf(shaft[i - 1].x, shaft[i].x, clampf(inverse_lerp(shaft[i - 1].y, shaft[i].y, depth), 0.0, 1.0))
		return shaft[-1].x

	# The lowest chamber.
	func deepest() -> Chamber:
		var found := chambers[0]
		for chamber in chambers:
			if chamber.floor_y > found.floor_y:
				found = chamber
		return found


# One bite to be taken out of the ground: where, how large, which way that is going, and
# how far up and down it goes if it is a flat one.
class Bite:
	var centre: Vector2
	var radius: float
	var direction: Vector2
	var half_height: float
	# What it opens, if that is a tunnel that somebody has closed. Else null.
	var plug: Closing.Plug

	func _init(middle: Vector2, bite_radius: float, way: Vector2, flat_at := INF) -> void:
		centre = middle
		radius = bite_radius
		direction = way
		half_height = flat_at


# How much open ground an ant needs, in square tiles.
var room_per_ant: float
# How fast a worker digs, as a share of how fast the player's ant does.
var worker_dig_speed: float
# How likely an idle worker is to take it up after a rest, when somebody should.
var dig_chance: float
# How far a chamber may go from the shaft, and how far down the shaft the next one is dug,
# in tiles.
var chamber_width_max: float
var chamber_spacing: float


# Reads and checks the "nestwork" tuning section. Returns null after push_error if
# anything is missing or out of range.
static func from_dict(nestwork_tuning: Dictionary) -> Digging:
	if not TuningCheck.passes("Digging", nestwork_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	if float(nestwork_tuning["dig_chance"]) > 1.0:
		push_error("Digging: dig_chance must be at most 1, got %s." % float(nestwork_tuning["dig_chance"]))
		return null
	var digging := Digging.new()
	digging.room_per_ant = float(nestwork_tuning["room_per_ant"])
	digging.worker_dig_speed = float(nestwork_tuning["worker_dig_speed"])
	digging.dig_chance = float(nestwork_tuning["dig_chance"])
	digging.chamber_width_max = float(nestwork_tuning["chamber_width_max"])
	digging.chamber_spacing = float(nestwork_tuning["chamber_spacing"])
	return digging


# The plan of a nest that a map describes in shapes (MapShapes): its tunnels, each
# beginning where the last ended, are the shaft. Those that lie aside are not: a second shaft, one
# way of a fork, or a loop (NestPlan). Nobody digs on by them.
static func layout_of(nest_map: Dictionary) -> Layout:
	var layout := Layout.new()
	for tunnel in nest_map.get("tunnels", []):
		if tunnel.get("is_aside", false):
			continue
		for point in tunnel["points"]:
			if layout.shaft.is_empty() or float(point[1]) > layout.shaft[-1].y:
				layout.shaft.append(Vector2(float(point[0]), float(point[1])))
	if layout.shaft.is_empty():
		return layout
	for chamber in nest_map.get("chambers", []):
		var middle := float(chamber["centre_x"])
		var floor_y := float(chamber["floor_y"])
		var side := 1 if middle > layout.shaft_x(floor_y) else -1
		layout.chambers.append(Chamber.new(side, middle + side * float(chamber["width"]) / 2.0, floor_y, layout.shaft_x(floor_y)))
	return layout


# The plan of a nest with a single chamber that a young queen has dug by the player's strokes (Founding). The shaft goes down to it, and later on from one end
# of its floor: straight on it would go through the middle of the brood. That is the end closer to the entrance, unless a stone lies below that one.
func layout_around(terrain: Terrain, entrance_x: float, ends: Vector2, floor_y: float) -> Layout:
	var layout := Layout.new()
	var side := 1 if ends.y - entrance_x > entrance_x - ends.x else -1
	var foot := 0.0
	for tried: int in [side, -side]:
		foot = ends.x - SHAFT_ASIDE if tried > 0 else ends.y + SHAFT_ASIDE
		var from := Vector2(foot, floor_y - CHAMBER_RADIUS)
		if not _hits_rock(terrain, from, from + Vector2(0.0, chamber_spacing + FIRST_DOWN)):
			side = tried
			break
	foot = ends.x - SHAFT_ASIDE if side > 0 else ends.y + SHAFT_ASIDE
	layout.shaft.append(Vector2(entrance_x, -2.0))
	layout.shaft.append(Vector2(entrance_x, floor_y - CHAMBER_RADIUS))
	layout.shaft.append(Vector2(foot, floor_y - CHAMBER_RADIUS))
	layout.chambers.append(Chamber.new(side, ends.y if side > 0 else ends.x, floor_y, foot))
	return layout


# The radius of the largest bite that workers take, in tiles.
func largest_bite() -> float:
	return maxf(CHAMBER_RADIUS * BITE_ACROSS, SHAFT_RADIUS)


# How many ants the nest has room for.
func room_for(nest: NestSim) -> int:
	return floori(nest.open_area() / room_per_ant)


# The same once all the loose dirt in it has been carried out.
func room_to_come(nest: NestSim) -> int:
	return floori((nest.open_area() + nest.dirt_area()) / room_per_ant)


# Whether an idle worker that has rested takes it up now, by chance: if it is crowded, or
# something has been begun and not finished, and nobody is at it. One ant at a time is
# as many as there is room for at the end of a tunnel. Hungry ones have more urgent
# things to do.
#
# A closed tunnel comes before everything else, and even a hungry ant digs there: its food may
# be on the other side.
func takes_up(ant: Ant, nest: NestSim, rng: Rng, closing: Closing = null) -> bool:
	if ant.caste == Ant.Caste.WORKER and closing != null and not nest.plugs.is_empty() and not nest.is_alarmed:
		# In winter it is closed for a good reason, unless the store is on the other side.
		if not (nest.is_winter and ant.is_on_surface() and nest.way_in.distance_from(ant.square, ant.segment_index) < INF):
			return _opens_plug(ant, nest, closing)
	if nest.is_winter and not nest.needs_earth:
		return false  # Nobody could carry the dirt out.
	if ant.caste != Ant.Caste.WORKER or ant.hunger() > nest.hungry_from or not (nest.needs_room or nest.is_nursery_full or nest.needs_earth or not nest.bites.is_empty()):
		return false
	if rng.next_float() >= dig_chance:
		return false
	for other in nest.ants:
		if other.state == Ant.State.DIGGING:
			return false
	if nest.bites.is_empty():
		nest.bites = _plan(nest, rng)
	if nest.bites.is_empty():
		return false  # There is nowhere left to dig. The colony has to make do.
	ant.state = Ant.State.DIGGING
	return true


# Whether this worker is the one that opens the first of the closed tunnels that it can get to. Behind one there may be
# another.
func _opens_plug(ant: Ant, nest: NestSim, closing: Closing) -> bool:
	for other in nest.ants:
		if other.state == Ant.State.DIGGING and other != ant:
			return false
	var plug: Closing.Plug = null
	for one in nest.plugs:
		if one.is_in_reach(ant) and not one.is_fresh:
			plug = one
			break
	if plug == null:
		return false
	if nest.bites.is_empty() or nest.bites[0].plug != plug:
		# Another one that somebody was about to open has to wait.
		nest.bites = nest.bites.filter(func(bite: Bite) -> bool: return bite.plug == null)
		nest.bites.push_front(closing.bite_for(plug))
		nest.way_to_bite = null
	# It needs its jaws. Somebody will take the crumb to the store.
	nest.let_fall(ant)
	ant.state = Ant.State.DIGGING
	return true


# What an ant does that has got to where the next bite goes: it digs, for `dt` seconds.
# Returns what that has opened, as Movement.dig_at() does. Then the next one is due.
func work(ant: Ant, nest: NestSim, movement: Movement, dt: float) -> Array[Vector2i]:
	var bite := nest.bites[0]
	# A closed tunnel can be opened from either side.
	var way := bite.direction if bite.plug == null else (bite.centre - ant.position).normalized()
	var opened := movement.dig_at(ant, nest.terrain, bite.centre, bite.radius, way, dt * worker_dig_speed / (bite.plug.packed if bite.plug != null else 1.0),
		bite.half_height)
	if not opened.is_empty():
		nest.plugs.erase(bite.plug)
		nest.bites.pop_front()
		nest.way_to_bite = null
	return opened


# --- What to dig next -------------------------------------------------------------

# The bites of the next piece of work, in order. None if the ground has no room for any.
# The layout already has it from then on.
func _plan(nest: NestSim, rng: Rng) -> Array[Bite]:
	if nest.layout == null or nest.layout.chambers.is_empty():
		return []
	# First what the player has begun.
	var bites := _finish_tunnel(nest, rng)
	if not bites.is_empty():
		return bites
	# If it is only the brood that lacks room, its chamber is the one to widen. If a stone or another tunnel is in the way, it needs another
	# chamber, further down (Brood._look_deeper): until v0.11 nobody dug anything then, and the queen stopped laying for good.
	if nest.is_nursery_full and not nest.needs_room:
		for chamber in nest.layout.chambers:
			if absf(chamber.floor_y - nest.nursery.y) < CHAMBER_RADIUS and absf(chamber.middle().x - nest.nursery.x) < absf(chamber.far_end - chamber.from_x):
				bites = _widen(nest, chamber)
				return bites if not bites.is_empty() else _dig_for_brood(nest, rng)
	# Everything that could be done, and how likely each is.
	var options: Array[Callable] = []
	var weights: Array[float] = []
	for chamber in nest.layout.chambers:
		options.append(_widen.bind(nest, chamber))
		weights.append(WIDENING)
		options.append(_dig_across.bind(nest, chamber))
		weights.append(ACROSS)
	options.append(_deepen.bind(nest, rng))
	weights.append(DEEPENING)
	# Looking whether the ground has room takes a while, so only at what comes up.
	while not options.is_empty():
		var i := rng.pick(weights)
		bites = options[i].call()
		if not bites.is_empty():
			return bites
		options.remove_at(i)
		weights.remove_at(i)
	return []


# Notes where the player's ant digs, so that others can go on there.
static func note_begun(nest: NestSim, centre: Vector2, is_through: bool) -> void:
	if is_through:
		nest.begun = null  # It leads somewhere already.
	elif nest.begun != null and nest.begun.end.distance_to(centre) <= NEXT_BITE:
		nest.begun.way = nest.begun.end.direction_to(centre)
		nest.begun.end = centre
		nest.begun.bites += 1
	else:
		nest.begun = Begun.new(centre)


# A chamber at the end of the tunnel that the player has dug last: to the side that it leads to,
# or if that is neither, to any that the ground has room on.
func _finish_tunnel(nest: NestSim, rng: Rng) -> Array[Bite]:
	var begun := nest.begun
	if begun == null or begun.bites < A_TUNNEL:
		return []
	nest.begun = null
	var first := (1 if begun.way.x > 0.0 else -1) if absf(begun.way.x) > 0.35 else (1 if rng.next_float() < 0.5 else -1)
	for side: int in [first, -first]:
		for lower: float in [0.6, 0.2, -0.3]:
			var chamber := Chamber.new(side, begun.end.x + side * FIRST_WIDTH, begun.end.y + lower, begun.end.x)
			if _is_whole(nest.terrain, begun.end.x + side * (CHAMBER_RADIUS + LOOK_STEP * 2.0), chamber.far_end, chamber.floor_y):
				nest.layout.chambers.append(chamber)
				return _gallery(begun.end.x, chamber)
	return []


# Another place for the brood, deep enough that it moves there: a chamber down there that can still be made wider, or else a new one.
func _dig_for_brood(nest: NestSim, rng: Rng) -> Array[Bite]:
	for chamber in nest.layout.chambers:
		if chamber.floor_y > nest.nursery.y + Brood.DEEPER:
			var bites := _widen(nest, chamber)
			if not bites.is_empty():
				return bites
	return _deepen(nest, rng)


# Takes a chamber further out from the shaft.
func _widen(nest: NestSim, chamber: Chamber) -> Array[Bite]:
	var furthest := chamber.from_x + chamber.side * chamber_width_max
	var more := minf((furthest - chamber.far_end) * chamber.side, WIDEN_BY)
	if more < SHORTEST or not _is_whole(nest.terrain, chamber.far_end + chamber.side * LOOK_STEP * 2.0, chamber.far_end + chamber.side * more, chamber.floor_y):
		return []
	var from := chamber.far_end
	chamber.far_end += chamber.side * more
	return _gallery(from - chamber.side * CHAMBER_RADIUS, chamber)


# Digs a chamber on the other side of the shaft from this one.
func _dig_across(nest: NestSim, chamber: Chamber) -> Array[Bite]:
	return _new_chamber(nest, -chamber.side, chamber.floor_y + LOWER_BY)


# Takes the shaft further down, and digs a chamber there: on the other side from the
# deepest so far, if it can be. The shaft itself may cross what somebody else has dug on
# its way down. Or a single tunnel right across would keep the nest from growing deeper
# for ever.
func _deepen(nest: NestSim, rng: Rng) -> Array[Bite]:
	var layout := nest.layout
	var bottom := layout.shaft[-1]
	var deepest := layout.deepest()
	var x := bottom.x + rng.float_between(-SHAFT_WANDER, SHAFT_WANDER)
	for i in range(DEEPER_TRIES):
		var floor_y := deepest.floor_y + chamber_spacing + DEEPER_BY * i
		var end := Vector2(x, floor_y - CHAMBER_RADIUS)
		if _hits_rock(nest.terrain, bottom, end):
			return []
		layout.shaft.append(end)
		var chamber := _new_chamber(nest, -deepest.side, floor_y)
		if chamber.is_empty():
			chamber = _new_chamber(nest, deepest.side, floor_y)
		if chamber.is_empty():
			layout.shaft.remove_at(layout.shaft.size() - 1)
			continue  # It would lead nowhere.
		var bites: Array[Bite] = []
		var way := (end - bottom).normalized()
		for k in range(1, floori(bottom.distance_to(end) / BITE_STEP) + 1):
			bites.append(Bite.new(bottom + way * BITE_STEP * k, SHAFT_RADIUS, way))
		return bites + chamber
	return []


# A new chamber on this side of the shaft with its floor at this depth.
func _new_chamber(nest: NestSim, side: int, floor_y: float) -> Array[Bite]:
	for other in nest.layout.chambers:
		if other.side == side and absf(other.floor_y - floor_y) < chamber_spacing * CLOSEST:
			return []
	var shaft_x := nest.layout.shaft_x(floor_y - CHAMBER_RADIUS)
	var chamber := Chamber.new(side, shaft_x + side * FIRST_WIDTH, floor_y, shaft_x)
	if not _is_whole(nest.terrain, shaft_x + side * (SHAFT_RADIUS + LOOK_STEP * 2.0), chamber.far_end, floor_y):
		return []
	nest.layout.chambers.append(chamber)
	return _gallery(shaft_x, chamber)


# The bites that take a chamber from `from` to its far end.
func _gallery(from: float, chamber: Chamber) -> Array[Bite]:
	var bites: Array[Bite] = []
	var radius := CHAMBER_RADIUS * BITE_ACROSS
	var length := (chamber.far_end - from) * chamber.side - radius
	for i in range(1, ceili(length / BITE_STEP) + 1):
		var x := from + chamber.side * minf(BITE_STEP * i, length)
		bites.append(Bite.new(Vector2(x, chamber.floor_y - CHAMBER_RADIUS), radius, Vector2(chamber.side, 0.0), CHAMBER_RADIUS))
	return bites


# Whether the ground is whole where a chamber is to go from one place to another, with a
# wall's thickness all round it but where it begins.
func _is_whole(terrain: Terrain, from: float, to: float, floor_y: float) -> bool:
	var side := signf(to - from)
	return _is_whole_box(terrain, Vector2(minf(from, to + side * WALL), floor_y - CHAMBER_RADIUS * 2.0 - WALL),
		Vector2(maxf(from, to + side * WALL), floor_y + WALL))


# Whether a shaft from one place down to another would run into a rock, or off the map.
func _hits_rock(terrain: Terrain, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / LOOK_STEP)
	for i in range(steps + 1):
		var middle := from.lerp(to, i / float(steps))
		for off in [-SHAFT_RADIUS, 0.0, SHAFT_RADIUS]:
			if terrain.material_at(terrain.cell_at(middle + Vector2(off, 0.0))) == Terrain.TileMaterial.ROCK:
				return true
	return false


# Whether there is nothing but soil in this box: no rock, nothing open, and not the edge
# of the map.
func _is_whole_box(terrain: Terrain, low: Vector2, high: Vector2) -> bool:
	var place := low
	while place.y <= high.y:
		place.x = low.x
		while place.x <= high.x:
			if not terrain.is_diggable(terrain.cell_at(place)):
				return false
			place.x += LOOK_STEP
		place.y += LOOK_STEP
	return true
