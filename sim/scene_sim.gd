# sim/scene_sim.gd
# One simulated space (DESIGN.md §2.5, §10.1). There are two, each with its own
# coordinate space: the nest (NestSim) and the surface above it (SurfaceSim). What
# they have in common is here: the ants in them and the entrances that join them.
#
# A scene does not tick itself. World calls into every scene one step at a
# time, in the fixed order of DESIGN.md §3.3, so each step runs across both
# scenes before the next begins; a scene running its whole tick before the
# other would change what each sees of the other through the entrances.
#
# The spatial index and worms (§2.5) join it later.
class_name SceneSim
extends RefCounted

enum SceneId { NEST, SURFACE }

var id: SceneId
# Every ant in this scene, in increasing id order. Ants update in this order
# (DESIGN.md §3.3 step 6), so keeping it sorted keeps the outcome stable.
var ants: Array[Ant] = []
# Where ants go from here to the other scene and come back. The same ones for both
# scenes, in one list that they share.
var entrances: Array[Entrance] = []
# The forage scent here (DESIGN.md §5). Null in a world without a colony.
var forage_scent: PheromoneField


func _init(scene_id: SceneId) -> void:
	id = scene_id


# Adds an ant in id order. Ants are mostly added in id order anyway (World
# hands out ids in sequence), but one coming in through an entrance is not, and
# appending it would make update order depend on arrival history.
func add_ant(ant: Ant) -> void:
	ant.scene_id = id
	var index := ants.size()
	while index > 0 and ants[index - 1].id > ant.id:
		index -= 1
	ants.insert(index, ant)


# The entrance that an ant is on its way out by, or came out of.
func entrance_of(ant: Ant) -> Entrance:
	return entrances[ant.entrance_id]


# The ant with this id, or null if it is not in this scene.
func find_ant(ant_id: int) -> Ant:
	for ant in ants:
		if ant.id == ant_id:
			return ant
	return null
