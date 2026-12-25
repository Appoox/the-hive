# game/surface_view/worm_smell_renderer.gd
# Draws the smell of the worm that the wind carries off it (DESIGN.md §5.5, §9), in the same
# strands as that of food but in a colour of its own, and just as far as ants notice it. So
# whoever comes across them knows that there is a worm where the wind comes from.
#
# What it leaves on the ground is another thing, and drawn by a ScentOverlay.
class_name WormSmellRenderer
extends FoodSmellRenderer

# Set by the owning view before this enters the tree: it knows where the worm is drawn.
var worm_renderer: WormRenderer
var driver: WorldDriver


# From the same places along its body as in the sim.
func _origins() -> Array[Vector2]:
	var origins: Array[Vector2] = []
	for i in range(Raids.SMELLS_FROM):
		var place := worm_renderer.drawn_place(i / float(Raids.SMELLS_FROM - 1))
		if place != Vector2.INF:
			origins.append(place)
	return origins


func _reach() -> float:
	return driver.world.raids().smell_reach()


# Upwind nobody smells it.
func _near() -> float:
	return 0.01


# The worm moves, and the strands go with it.
func _own(i: int, _origin: Vector2) -> Color:
	return Color(i * 0.31, 0.2 + i * 0.27, 0.0)
