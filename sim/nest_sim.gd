# sim/nest_sim.gd
# The nest: a cross-section through the ground, seen from the side (DESIGN.md
# §10.1). It has terrain that ants crawl on and dig, and, once a colony lives in
# it, a granary, a nursery, and the ways there and out.
class_name NestSim
extends SceneSim

# How far off the ground an ant's nose is, in tiles.
const NOSE_HEIGHT := 0.25

var terrain: Terrain

# Where a colony living here stores its food, has its brood and has its queen, in
# tiles. The entrances are openings in the top of the ground.
var granary := Vector2.ZERO
var nursery := Vector2.ZERO
var queen := Vector2.ZERO
# The way to the granary from everywhere an ant can stand (DESIGN.md §6.3). Every
# entrance has the way out by it. Null until build_ways(): a nest with no colony does
# without.
var way_in: DistanceField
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
# How often all the ways have been built, and terrain.cells_opened as it was when the last
# change was noticed.
var ways_built := 0
var _ways_cells_opened := 0
# How many ways are out of date, because something has been dug since, and which of them
# was built last (_build_next_way).
var _ways_outdated := 0
var _last_way := 0
# terrain.cells_opened_at_top as it was when entrances were last looked for.
var _top_cells_opened := 0


func _init(nest_terrain: Terrain) -> void:
	super(SceneId.NEST)
	terrain = nest_terrain


# Works out the ways out and to the granary for ants that move as `movement` has it.
func build_ways(movement: Movement) -> void:
	for entrance in entrances:
		entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	way_in = _way_to(granary, movement)
	way_to_spoil = null if spoil.is_empty() else _way_to(spoil[0].place, movement)
	way_to_bite = _way_to_next_bite(movement)
	ways_built += 1
	_ways_cells_opened = terrain.cells_opened
	_ways_outdated = 0


func _way_to(place: Vector2, movement: Movement) -> DistanceField:
	return DistanceField.to(terrain, place, movement.step_across_reach, movement.step_cost())


# The way to the next bite that there is anything left to dig of. Those that somebody else
# has taken meanwhile are left out.
func _way_to_next_bite(movement: Movement) -> DistanceField:
	while not bites.is_empty() and terrain.soil_within(bites[0].centre, bites[0].radius, bites[0].half_height).is_empty():
		bites.pop_front()
	return null if bites.is_empty() else _way_to(bites[0].centre, movement)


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
	if terrain.cells_opened != _ways_cells_opened:
		_ways_cells_opened = terrain.cells_opened
		if terrain.cells_opened_at_top != _top_cells_opened:
			opened = look_for_entrances()
			for entrance in opened:
				entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
		_ways_outdated = entrances.size() + 3
	# First those that somebody is waiting for.
	if way_to_bite == null and not bites.is_empty():
		way_to_bite = _way_to_next_bite(movement)
	elif way_to_spoil == null and not spoil.is_empty():
		way_to_spoil = _way_to(spoil[0].place, movement)
	elif _ways_outdated > 0:
		_build_next_way(movement)
	return opened


# Builds one of the ways again. They take turns, and go on doing so when something else is
# dug before all have had theirs. So however much is dug, none is ever long out of date.
func _build_next_way(movement: Movement) -> void:
	_last_way = (_last_way + 1) % (entrances.size() + 3)
	if _last_way < entrances.size():
		var entrance := entrances[_last_way]
		entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	elif _last_way == entrances.size():
		way_in = _way_to(granary, movement)
	elif _last_way == entrances.size() + 1:
		way_to_spoil = null if spoil.is_empty() else _way_to(spoil[0].place, movement)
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
		events: Array[SimEvent]) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered:
			if ant.state == Ant.State.HAULING_SPOIL:
				if _haul(ant, movement, foraging, hauling, dt, events):
					arrived.append(ant)
				continue
			if ant.state == Ant.State.DIGGING:
				_dig(ant, movement, foraging, digging, dt, events)
				continue
			if ant.state != Ant.State.FORAGING and ant.state != Ant.State.RETURNING:
				foraging.idle(ant, self, movement, hauling, digging, dt, rng)
				continue
			var way := entrance_of(ant).way if ant.state == Ant.State.FORAGING else way_in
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
		var brings_food := ant.carried == Ant.Carried.FOOD and ant.position.distance_to(granary) <= foraging.granary_reach
		if brings_food or (entrance_at(ant) != null and movement.is_going_out(ant, terrain)):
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
	if bites.is_empty() or ant.hunger() > 0.0:
		ant.state = Ant.State.IDLE
		ant.stride_left = foraging.stride
	elif way_to_bite == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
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
