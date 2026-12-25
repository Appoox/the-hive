# sim/nest_sim.gd
# The nest: a cross-section through the ground, seen from the side (DESIGN.md
# §10.1). It has terrain that ants crawl on and dig, and, once a colony lives in
# it, a granary, a nursery, and the ways there and out.
class_name NestSim
extends SceneSim

# What WorldState leaves out: all the ways, which build_ways() and whoever needs one work out
# again.
const NOT_KEPT: Array[String] = ["way_in", "way_to_brood", "way_to_alarm", "way_to_worm", "way_to_spoil", "way_to_bite", "_errands"]
# How far off the ground an ant's nose is, in tiles.
const NOSE_HEIGHT := 0.25
# How many ways there are besides those to the entrances (_build_next_way).
const OTHER_WAYS := 4
# So many ways to single places are kept at most (way_to_place), and one is worked out again
# at the earliest after this many ticks, when the ground has changed.
const MOST_ERRANDS := 6
const ERRAND_TICKS := 10


# The way to a single place that somebody has to get to.
class Errand:
	var place: Vector2
	var way: DistanceField
	var changes: int  # Terrain.changes() as it was when the way was worked out
	var ticks_ago := 0

var terrain: Terrain

# Where a colony living here stores its food and has its brood, in tiles, and its queen.
# The entrances are openings in the top of the ground.
var granary := Vector2.ZERO
var nursery := Vector2.ZERO
var queen: Queen
# The way to the granary from everywhere an ant can stand (DESIGN.md §6.3). Every
# entrance has the way out by it. Null until build_ways(): a nest with no colony does
# without.
var way_in: DistanceField
# And the way to the middle of the nursery.
var way_to_brood: DistanceField
# Whether there is alarm anywhere in here that ants react to, where it comes from, in tiles,
# and the way there (Alarm). Null while there is none. If it comes from outside, that is by
# this entrance.
var is_alarmed := false
var alarm_place := Vector2.ZERO
var alarm_entrance: Entrance
var way_to_alarm: DistanceField
# The way to the head of a worm that is in here, and away from it (Raids). Else null.
var way_to_worm: DistanceField
# The spoil that lies about, by the bites it was dug in, the oldest first (§4.3), and the
# way to the first of those. Null if there is none, and until the next time that ways are
# built.
var spoil: Array[Hauling.Pile] = []
var way_to_spoil: DistanceField
# Whether there are as many ants as the nest has room for (Digging). World says so.
var is_crowded := false
# The nest's plan, as digging goes by it, and what is being dug at the moment: the bites
# that are left of it, the next first, and the way to that one.
var layout: Digging.Layout
var bites: Array[Digging.Bite] = []
var way_to_bite: DistanceField
# Where tunnels have been closed and not opened again yet, the first first (Closing).
var plugs: Array[Closing.Plug] = []
# Hollows in the ground that nobody has dug into yet (§4.7). x and y are the middle of each, in
# tiles, and z is how large it is, in square tiles. Until then no way leads there, and they are
# no room for anybody.
var pockets: Array[Vector3] = []
# How often all the ways have been built, and terrain.changes() as it was when the last
# change was noticed.
var ways_built := 0
var _ways_changes := 0
# How many ways are out of date, because something has been dug since, and which of them
# was built last (_build_next_way).
var _ways_outdated := 0
var _last_way := 0
# terrain.cells_opened_at_top as it was when entrances were last looked for.
var _top_cells_opened := 0
var _errands: Array[Errand] = []
# Where it is written down what has been dug, for the end. Null if nobody lives here.
var chronicle: Chronicle


func _init(nest_terrain: Terrain) -> void:
	super(SceneId.NEST)
	terrain = nest_terrain


# Works out the ways out and to the granary for ants that move as `movement` has it.
func build_ways(movement: Movement) -> void:
	for entrance in entrances:
		entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	way_in = way_to(granary, movement)
	way_to_brood = way_to(nursery, movement)
	way_to_spoil = null if spoil.is_empty() else way_to(spoil[0].place, movement)
	way_to_bite = _way_to_next_bite(movement)
	ways_built += 1
	_ways_changes = terrain.changes()
	_ways_outdated = 0


func way_to(place: Vector2, movement: Movement) -> DistanceField:
	return DistanceField.to(terrain, place, movement.step_across_reach, movement.step_cost())


# The way to any single place, such as one where a larva has been put down. It is kept for
# whoever asks again.
func way_to_place(place: Vector2, movement: Movement) -> DistanceField:
	for errand in _errands:
		if errand.place.distance_to(place) > 0.05:
			continue
		if errand.changes != terrain.changes() and errand.ticks_ago >= ERRAND_TICKS:
			_plan(errand, movement)
		return errand.way
	if _errands.size() >= MOST_ERRANDS:
		_errands.pop_front()
	var errand := Errand.new()
	errand.place = place
	_plan(errand, movement)
	_errands.append(errand)
	return errand.way


func _plan(errand: Errand, movement: Movement) -> void:
	errand.way = way_to(errand.place, movement)
	errand.changes = terrain.changes()
	errand.ticks_ago = 0


# The ground straight below a place in the open, to within a small part of a cell.
func floor_below(place: Vector2) -> Vector2:
	while not terrain.is_solid(terrain.cell_at(place)):
		place.y += 0.2 / terrain.cells_per_tile
	return place


# How far the floor goes on to both sides of a place on it, in tiles, before it ends at a
# wall or a hole on either.
func floor_beside(place: Vector2) -> float:
	var step := 0.2 / terrain.cells_per_tile
	var far := INF
	for side: float in [-1.0, 1.0]:
		var away := 0.0
		while not terrain.is_solid(terrain.cell_at(place + Vector2(side * away, -0.1))) \
				and terrain.is_solid(terrain.cell_at(place + Vector2(side * away, step * 2.0))):
			away += step
		far = minf(far, away)
	return far


# The way to the next bite that there is anything left to dig of. Those that somebody else
# has taken meanwhile are left out.
func _way_to_next_bite(movement: Movement) -> DistanceField:
	while not bites.is_empty() and terrain.soil_within(bites[0].centre, bites[0].radius, bites[0].half_height).is_empty():
		plugs.erase(bites.pop_front().plug)
	if bites.is_empty():
		return null
	if bites[0].plug != null:
		# From either side of it.
		return DistanceField.to_either(terrain, bites[0].plug.ends, movement.step_across_reach, movement.step_cost())
	return way_to(bites[0].centre, movement)


# Makes the opening in the top of the ground around `x` an entrance, and returns it. Null
# if the ground is closed there.
func open_entrance(x: float) -> Entrance:
	if Surface.rims_at(terrain, x).size() != 2:
		return null
	var entrance := Entrance.new(entrances.size(), x)
	entrances.append(entrance)
	_measure(entrance)
	return entrance


# Makes every opening an entrance that is not one yet, from left to right, and returns
# the new ones. Those there are already may have been dug wider since.
func look_for_entrances() -> Array[Entrance]:
	_top_cells_opened = terrain.cells_opened_at_top
	var opened: Array[Entrance] = []
	for entrance in entrances:
		_measure(entrance)
	for opening in Surface.openings(terrain):
		if not entrances.any(func(entrance: Entrance) -> bool: return entrance.x >= opening.x and entrance.x <= opening.y):
			opened.append(open_entrance((opening.x + opening.y) / 2.0))
	return opened


# Looks how wide an entrance is at the top.
func _measure(entrance: Entrance) -> void:
	var rims := Surface.rims_at(terrain, entrance.x)
	entrance.radius = maxf(rims[0]["point"].distance_to(rims[1]["point"]) / 2.0, Entrance.SMALLEST_RADIUS)


# The rim of an entrance on one side: the left one for a `side` below 0, or else the
# right one. In tiles.
func rim_toward(entrance: Entrance, side: float) -> Vector2:
	var rims := Surface.rims_at(terrain, entrance.x)
	return rims[0 if side < 0.0 else rims.size() - 1]["point"]


# The entrance that an ant has the shortest way to. The first of all if it cannot get to
# any.
func nearest_entrance(ant: Ant) -> Entrance:
	var nearest := entrances[0]
	for entrance in entrances:
		if distance_to(entrance, ant) < distance_to(nearest, ant):
			nearest = entrance
	return nearest


# How far an ant has to crawl to an entrance, in tiles. INF if there is no way.
func distance_to(entrance: Entrance, ant: Ant) -> float:
	return entrance.way.distance_from(ant.square, ant.segment_index)


# Where an ant smells and lays scent: a little off the ground it is on. The ground
# itself can be the edge of a tile that is not open.
static func nose_of(ant: Ant) -> Vector2:
	return ant.position + ant.normal * NOSE_HEIGHT


func nose_place(ant: Ant) -> Vector2:
	return nose_of(ant)


# DESIGN.md §3.3 step 4: builds the ways again if the terrain has changed since. Returns
# the entrances that this has opened.
#
# One way is built on a tick, so that no tick takes long. Until its turn comes each goes on
# as it was, which is right everywhere but where something was dug. There an ant waits for
# the few ticks that it takes.
func update_ways(movement: Movement) -> Array[Entrance]:
	var opened: Array[Entrance] = []
	if ways_built == 0:
		return opened  # Nobody lives here.
	for errand in _errands:
		errand.ticks_ago += 1
	if terrain.changes() != _ways_changes:
		_ways_changes = terrain.changes()
		if terrain.cells_opened_at_top != _top_cells_opened:
			opened = look_for_entrances()
			for entrance in opened:
				entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
		_ways_outdated = entrances.size() + OTHER_WAYS
	# First those that somebody is waiting for.
	if way_to_bite == null and not bites.is_empty():
		way_to_bite = _way_to_next_bite(movement)
	elif way_to_spoil == null and not spoil.is_empty():
		way_to_spoil = way_to(spoil[0].place, movement)
	elif _ways_outdated > 0:
		_build_next_way(movement)
	return opened


# Notes a hollow, given by any place in it.
func note_pocket(place: Vector2) -> void:
	var cells := terrain.hollow_around(place).size()
	pockets.append(Vector3(place.x, place.y, float(cells) / (terrain.cells_per_tile * terrain.cells_per_tile)))


# A hollow that somebody has dug into is part of the nest from then on.
func _look_for_pockets() -> void:
	for i in range(pockets.size() - 1, -1, -1):
		var wall := Surface.nearest(terrain, Vector2(pockets[i].x, pockets[i].y))
		if way_in.distance_from(wall["square"], wall["index"]) < INF:
			pockets.remove_at(i)


# How much open ground belongs to the nest, in square tiles.
func open_area() -> float:
	var area := terrain.open_area()
	for pocket in pockets:
		area -= pocket.z
	return area


# Builds one of the ways again. They take turns, and go on doing so when something else is
# dug before all have had theirs. So however much is dug, none is ever long out of date.
func _build_next_way(movement: Movement) -> void:
	_last_way = (_last_way + 1) % (entrances.size() + OTHER_WAYS)
	if _last_way < entrances.size():
		var entrance := entrances[_last_way]
		entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	elif _last_way == entrances.size():
		way_in = way_to(granary, movement)
		_look_for_pockets()
	elif _last_way == entrances.size() + 2:
		way_to_brood = way_to(nursery, movement)
	elif _last_way == entrances.size() + 1:
		way_to_spoil = null if spoil.is_empty() else way_to(spoil[0].place, movement)
	else:
		way_to_bite = _way_to_next_bite(movement)
	_ways_outdated -= 1
	if _ways_outdated == 0:
		ways_built += 1


# What digging has opened: `cells`, in a bite around `centre`. It is reported, and what was
# in there is spoil from now on.
func _dug(ant: Ant, centre: Vector2, cells: Array[Vector2i], events: Array[SimEvent]) -> void:
	events.append(SimEvent.new(SimEvent.Type.TILE_DUG, id, centre, ant.id))
	spoil.append(Hauling.Pile.new(centre, cells))
	if chronicle != null:
		chronicle.note_bite(cells, terrain.width)


# DESIGN.md §3.3 step 6: moves every ant in id order, and reports each dig
# bite that opened ground as a TILE_DUG event. Digging happens here rather than
# in a terrain step (§3.3 step 3) because the digging ant starts down into its
# own hole on the tick the hole opens.
#
# The one the player steers goes by the thumb. Any other that is off somewhere follows
# the way there, and those that are not are idle. Returns the ants that have got
# somewhere, to an entrance on their way out or to the granary: what they do there is
# up to World.
func update_ants(movement: Movement, foraging: Foraging, hauling: Hauling, digging: Digging, dt: float, rng: Rng,
		events: Array[SimEvent], closing: Closing = null) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered:
			if ant.state >= Ant.State.CARRYING_BROOD:
				continue  # Those are up to Brood and Defence.
			if ant.state == Ant.State.HAULING_SPOIL:
				if _haul(ant, movement, foraging, hauling, dt, events):
					arrived.append(ant)
				continue
			if ant.state == Ant.State.DIGGING:
				_dig(ant, movement, foraging, digging, dt, events)
				continue
			if ant.state != Ant.State.FORAGING and ant.state != Ant.State.RETURNING:
				foraging.idle(ant, self, movement, hauling, digging, dt, rng, closing)
				continue
			var way := entrance_of(ant).way if ant.state == Ant.State.FORAGING else way_in
			if not plugs.is_empty() and ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF:
				# The player has closed the way. It waits here, and may help to open it again.
				ant.state = Ant.State.IDLE
				ant.stride_left = 0.0
				continue
			var before := ant.position
			if movement.follow(ant, terrain, way, dt):
				arrived.append(ant)
			foraging.lay_trail(ant, self, nose_of(ant), ant.position.distance_to(before))
			continue
		var before := ant.position
		var dug := movement.step(ant, terrain, dt)
		if not dug.is_empty():
			_dug(ant, dug["centre"], dug["cells"], events)
		foraging.lay_trail(ant, self, nose_of(ant), ant.position.distance_to(before))
		if entrance_at(ant) != null and movement.is_going_out(ant, terrain):
			arrived.append(ant)
	return arrived


# One tick in the life of an ant that carries spoil out: on its way to the entrance with a
# load, on its way to the next, or gathering it. Returns whether it is at the entrance.
func _haul(ant: Ant, movement: Movement, foraging: Foraging, hauling: Hauling, dt: float, events: Array[SimEvent]) -> bool:
	if ant.carried == Ant.Carried.SPOIL:
		return movement.follow(ant, terrain, entrance_of(ant).way, dt)
	if spoil.is_empty():
		hauling.go_on(ant, self, foraging.stride)
	elif way_to_spoil == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
	elif movement.follow(ant, terrain, way_to_spoil, dt):
		var cleared := hauling.gather(ant, self, dt)
		if not cleared.is_empty():
			events.append(SimEvent.new(SimEvent.Type.SPOIL_TAKEN, id, cleared["place"], ant.id))
	return false


# One tick in the life of an ant that makes room: on its way to where the next bite goes,
# or digging there.
func _dig(ant: Ant, movement: Movement, foraging: Foraging, digging: Digging, dt: float, events: Array[SimEvent]) -> void:
	if bites.is_empty() or (ant.hunger() > 0.0 and bites[0].plug == null):
		ant.state = Ant.State.IDLE
		ant.stride_left = foraging.stride
	elif way_to_bite == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
	elif not plugs.is_empty() and ant.is_on_surface() and way_to_bite.distance_from(ant.square, ant.segment_index) == INF:
		ant.state = Ant.State.IDLE  # It is on neither side of what is to be dug.
		ant.stride_left = 0.0
	elif movement.follow(ant, terrain, way_to_bite, dt):
		var centre := bites[0].centre
		var opened := digging.work(ant, self, movement, dt)
		if not opened.is_empty():
			_dug(ant, centre, opened, events)


# The entrance at one of whose rims an ant is, or null. Its own, if two of them have been
# dug into one opening.
func entrance_at(ant: Ant) -> Entrance:
	if not ant.is_on_surface():
		return null
	if _is_at(entrance_of(ant), ant):
		return entrance_of(ant)
	for entrance in entrances:
		if _is_at(entrance, ant):
			return entrance
	return null


func _is_at(entrance: Entrance, ant: Ant) -> bool:
	return entrance.way.way_from(ant.square, ant.segment_index) == DistanceField.Way.HERE
