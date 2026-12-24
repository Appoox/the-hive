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
# tiles. The entrance is an opening in the top of the ground.
var granary := Vector2.ZERO
var nursery := Vector2.ZERO
var queen := Vector2.ZERO
# The way to the entrance, and to the granary, from everywhere an ant can stand
# (DESIGN.md §6.3). Null until build_ways(): a nest with no colony does without.
var way_out: DistanceField
var way_in: DistanceField
# How often they have been built, and terrain.cells_opened as it was last time.
var ways_built := 0
var _ways_cells_opened := 0


func _init(nest_terrain: Terrain) -> void:
	super(SceneId.NEST)
	terrain = nest_terrain


# Works out the ways to the entrance and the granary for ants that move as
# `movement` has it. way_out stays null if the ground is closed at the entrance.
func build_ways(movement: Movement) -> void:
	way_out = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	way_in = DistanceField.to(terrain, granary, movement.step_across_reach, movement.step_cost())
	ways_built += 1
	_ways_cells_opened = terrain.cells_opened


# How wide the entrance is at the top, in tiles.
func entrance_width() -> float:
	var rims := Surface.rims_at(terrain, entrance.x)
	return rims[0]["point"].distance_to(rims[1]["point"]) if rims.size() == 2 else 0.0


# The rim of the entrance on one side: the left one for a `side` below 0, or else the
# right one. In tiles.
func rim_toward(side: float) -> Vector2:
	var rims := Surface.rims_at(terrain, entrance.x)
	return rims[0 if side < 0.0 else rims.size() - 1]["point"]


# Where an ant smells and lays scent: a little off the ground it is on. The ground
# itself can be the edge of a tile that is not open.
static func nose_of(ant: Ant) -> Vector2:
	return ant.position + ant.normal * NOSE_HEIGHT


# DESIGN.md §3.3 step 4: builds the ways again if the terrain has changed since,
# once for everything that was dug on the last tick.
func update_ways(movement: Movement) -> void:
	if ways_built > 0 and terrain.cells_opened != _ways_cells_opened:
		build_ways(movement)


# DESIGN.md §3.3 step 6: moves every ant in id order, and reports each dig
# bite that opened ground as a TILE_DUG event. Digging happens here rather than
# in a terrain step (§3.3 step 3) because the digging ant starts down into its
# own hole on the tick the hole opens; the order is to be revisited at v0.4, when
# many ants dig.
#
# The one the player steers goes by the thumb. Any other that is off somewhere follows
# the way there, and those that are not are idle. Returns the ants that have got
# somewhere, to the entrance on their way out or to the granary: what they do there is
# up to World.
func update_ants(movement: Movement, foraging: Foraging, dt: float, rng: Rng, events: Array[SimEvent]) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered:
			if ant.state != Ant.State.FORAGING and ant.state != Ant.State.RETURNING:
				foraging.idle(ant, self, movement, dt, rng)
				continue
			var way := way_out if ant.state == Ant.State.FORAGING else way_in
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
		if brings_food or (is_at_entrance(ant) and movement.is_going_out(ant, terrain)):
			arrived.append(ant)
	return arrived


# Whether an ant is at one of the entrance's rims.
func is_at_entrance(ant: Ant) -> bool:
	return ant.is_on_surface() and way_out.way_from(ant.square, ant.segment_index) == DistanceField.Way.HERE
