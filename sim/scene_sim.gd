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
# And the alarm scent, and that of the worm.
var alarm_scent: PheromoneField
var worm_scent: PheromoneField
# Crumbs that somebody has put down here on the way, in tiles, the oldest first. The food
# that lies in sources and in the granary is not among them.
var loose_crumbs := PackedVector2Array()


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


# The nearest crumb that lies about within `reach` tiles: its place in loose_crumbs, or -1.
func loose_crumb_near(place: Vector2, reach: float) -> int:
	var found := -1
	for i in range(loose_crumbs.size()):
		if loose_crumbs[i].distance_to(place) <= reach:
			reach = loose_crumbs[i].distance_to(place)
			found = i
	return found


# Where the jaws of an ant are, in tiles: that is where it puts things down, and where it
# smells and lays scent.
func nose_place(ant: Ant) -> Vector2:
	return ant.position


# The ant with this id, or null if it is not in this scene.
func find_ant(ant_id: int) -> Ant:
	for ant in ants:
		if ant.id == ant_id:
			return ant
	return null
