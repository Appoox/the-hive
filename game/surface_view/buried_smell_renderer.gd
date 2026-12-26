# game/surface_view/buried_smell_renderer.gd
# Draws the smell of what lies under the snow (Snow, DESIGN.md §10.6), in the same strands as that of other food. But one
# only notices it from close by, so it is drawn only for what lies near the player's ant.
class_name BuriedSmellRenderer
extends FoodSmellRenderer

# It drifts this much further than it can be smelled all round, as a share.
const DRIFTS := 1.3

# Set by the owning view before this enters the tree.
var driver: WorldDriver


func _origins() -> Array[Vector4]:
	var origins: Array[Vector4] = []
	var ant := driver.possessed_ant()
	if ant == null or ant.scene_id != scene_sim.id:
		return origins
	for source in scene_sim.sources:
		if source.is_buried and source.crumbs > 0 and source.position.distance_to(ant.position) <= driver.world.snow().smells_from:
			origins.append(Vector4(source.position.x, source.position.y, 0.0, _own(hash(source.position))))
	return origins


func _reach() -> float:
	return driver.world.snow().smells_from * DRIFTS


func _near() -> float:
	return driver.world.snow().smells_from
