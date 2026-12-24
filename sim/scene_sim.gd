# sim/scene_sim.gd
# One simulated space: the nest or the surface (DESIGN.md §2.5, §10.1). Each
# has its own coordinate space, its own terrain and the ants currently in it.
#
# A scene does not tick itself. World calls into every scene one step at a
# time, in the fixed order of DESIGN.md §3.3, so each step runs across both
# scenes before the next begins; a scene running its whole tick before the
# other would change what each sees of the other through the entrances.
#
# So far there is only the nest, holding terrain and ants, and, once a colony
# lives in it, the ways to its entrance and granary (v0.2). The pheromone field,
# spatial index and worms (§2.5) join it later, as does the surface scene, whose
# terrain is still to be designed (v0.4).
class_name SceneSim
extends RefCounted

enum SceneId { NEST, SURFACE }

var id: SceneId
var terrain: Terrain
# Every ant in this scene, in increasing id order. Ants update in this order
# (DESIGN.md §3.3 step 6), so keeping it sorted keeps the outcome stable.
var ants: Array[Ant] = []

# Where a colony living here goes in and out, stores its food and has its brood,
# in tiles. The entrance is an opening in the top of the ground.
var entrance := Vector2.ZERO
var granary := Vector2.ZERO
var nursery := Vector2.ZERO
# The way to the entrance, and to the granary, from everywhere an ant can stand
# (DESIGN.md §6.3). Null until build_ways(): a scene with no colony does without.
var way_out: DistanceField
var way_in: DistanceField
# How often they have been built, and terrain.cells_opened as it was last time.
var ways_built := 0
var _ways_cells_opened := 0


func _init(scene_id: SceneId, scene_terrain: Terrain) -> void:
	id = scene_id
	terrain = scene_terrain


# Adds an ant in id order. Ants are mostly added in id order anyway (World
# hands out ids in sequence), but one walking in through an entrance later will
# not be, and appending it would make update order depend on arrival history.
func add_ant(ant: Ant) -> void:
	var index := ants.size()
	while index > 0 and ants[index - 1].id > ant.id:
		index -= 1
	ants.insert(index, ant)


# The ant with this id, or null if it is not in this scene.
func find_ant(ant_id: int) -> Ant:
	for ant in ants:
		if ant.id == ant_id:
			return ant
	return null


# Works out the ways to the entrance and the granary for ants that move as
# `movement` has it. way_out stays null if the ground is closed at the entrance.
func build_ways(movement: Movement) -> void:
	way_out = DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost())
	way_in = DistanceField.to(terrain, granary, movement.step_across_reach, movement.step_cost())
	ways_built += 1
	_ways_cells_opened = terrain.cells_opened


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
# An ant that is off somewhere by itself follows the way there; any other goes by
# its intent, which is the thumb's, or none. Returns the ants that have got where
# they were going: what they do there is up to World.
func update_ants(movement: Movement, dt: float, events: Array[SimEvent]) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if ant.state == Ant.State.FORAGING or ant.state == Ant.State.RETURNING:
			var way := way_out if ant.state == Ant.State.FORAGING else way_in
			if movement.follow(ant, terrain, way, dt):
				arrived.append(ant)
			continue
		var dug := movement.step(ant, terrain, dt)
		if not dug.is_empty():
			events.append(SimEvent.new(SimEvent.Type.TILE_DUG, id, dug["centre"], ant.id))
	return arrived
