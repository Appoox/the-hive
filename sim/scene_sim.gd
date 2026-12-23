# sim/scene_sim.gd
# One simulated space: the nest or the surface (DESIGN.md §2.5, §10.1). Each
# has its own coordinate space, its own terrain and the ants currently in it.
#
# A scene does not tick itself. World calls into every scene one step at a
# time, in the fixed order of DESIGN.md §3.3, so each step runs across both
# scenes before the next begins; a scene running its whole tick before the
# other would change what each sees of the other through the entrances.
#
# v0.1 has only the nest, holding terrain and ants. The pheromone field,
# distance field, spatial index and worms (§2.5) join it later, as does the
# surface scene, whose terrain is still to be designed (v0.4).
class_name SceneSim
extends RefCounted

enum SceneId { NEST, SURFACE }

var id: SceneId
var terrain: Terrain
# Every ant in this scene, in increasing id order. Ants update in this order
# (DESIGN.md §3.3 step 6), so keeping it sorted keeps the outcome stable.
var ants: Array[Ant] = []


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


# DESIGN.md §3.3 step 6: moves every ant in id order, and reports each dig
# bite that opened ground as a TILE_DUG event. Digging happens here rather than
# in a terrain step (§3.3 step 3) because the digging ant starts down into its
# own hole on the tick the hole opens; the order is to be revisited at v0.2, when
# many ants dig.
func update_ants(movement: Movement, dt: float, events: Array[SimEvent]) -> void:
	for ant in ants:
		var dug := movement.step(ant, terrain, dt)
		if not dug.is_empty():
			events.append(SimEvent.new(SimEvent.Type.TILE_DUG, id, dug["centre"], ant.id))
