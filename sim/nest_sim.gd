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
# How often the ways have been built, and terrain.cells_opened as it was last time.
var ways_built := 0
var _ways_cells_opened := 0
# terrain.cells_opened_at_top as it was when entrances were last looked for.
var _top_cells_opened := 0


func _init(nest_terrain: Terrain) -> void:
	super(SceneId.NEST)
	terrain = nest_terrain


# Works out the ways out and to the granary for ants that move as `movement` has it.
func build_ways(movement: Movement) -> void:
	for entrance in entrances:
		entrance.way = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	way_in = DistanceField.to(terrain, granary, movement.step_across_reach, movement.step_cost())
	ways_built += 1
	_ways_cells_opened = terrain.cells_opened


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


# DESIGN.md §3.3 step 4: builds the ways again if the terrain has changed since,
# once for everything that was dug on the last tick. Returns the entrances that this has
# opened.
func update_ways(movement: Movement) -> Array[Entrance]:
	var opened: Array[Entrance] = []
	if ways_built > 0 and terrain.cells_opened != _ways_cells_opened:
		if terrain.cells_opened_at_top != _top_cells_opened:
			opened = look_for_entrances()
		build_ways(movement)
	return opened


# DESIGN.md §3.3 step 6: moves every ant in id order, and reports each dig
# bite that opened ground as a TILE_DUG event. Digging happens here rather than
# in a terrain step (§3.3 step 3) because the digging ant starts down into its
# own hole on the tick the hole opens; the order is to be revisited at v0.4, when
# many ants dig.
#
# The one the player steers goes by the thumb. Any other that is off somewhere follows
# the way there, and those that are not are idle. Returns the ants that have got
# somewhere, to an entrance on their way out or to the granary: what they do there is
# up to World.
func update_ants(movement: Movement, foraging: Foraging, dt: float, rng: Rng, events: Array[SimEvent]) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered:
			if ant.state != Ant.State.FORAGING and ant.state != Ant.State.RETURNING:
				foraging.idle(ant, self, movement, dt, rng)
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
			events.append(SimEvent.new(SimEvent.Type.TILE_DUG, id, dug["centre"], ant.id))
		foraging.lay_trail(ant, self, nose_of(ant), ant.position.distance_to(before))
		var brings_food := ant.carried == Ant.Carried.FOOD and ant.position.distance_to(granary) <= foraging.granary_reach
		if brings_food or (entrance_at(ant) != null and movement.is_going_out(ant, terrain)):
			arrived.append(ant)
	return arrived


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
