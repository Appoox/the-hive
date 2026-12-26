# game/plant_pictures.gd
# The parts that all plants are drawn from (Plant, DESIGN.md §10.8, §11.3): leaves, blades of grass and blossoms, all in one picture that
# tools/draw_art.gd has drawn. As copies out of one picture a whole meadow is drawn in one go.
#
# Leaves have no colour of their own: plant.gdshader gives them one, and lights them. Each has its stalk on the left and its tip on the
# right. Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name PlantPictures
extends RefCounted

enum Part { SUNFLOWER_LEAF, SUNFLOWER, RIPE_SUNFLOWER, HAZEL_LEAF, BLUEBERRY_LEAF, HUSK, BELL, GRASS, EAR }

const PICTURE := preload("res://game/pictures/plants.png")
const CELL := 512
const SIZE := Vector2i(CELL * 4, CELL * 2)
# Blades of grass and ears are so much longer than they are high.
const SLIM := 4.0


# Where a part is in the picture. Of some there are several, and `number` says which.
static func region(part: Part, number := 0) -> Rect2:
	var half := CELL / 2.0
	match part:
		Part.SUNFLOWER_LEAF:
			return Rect2(posmod(number, 2) * CELL, 0, CELL, CELL)
		Part.SUNFLOWER:
			return Rect2(2 * CELL, 0, CELL, CELL)
		Part.RIPE_SUNFLOWER:
			return Rect2(3 * CELL, 0, CELL, CELL)
		Part.HAZEL_LEAF:
			return Rect2(posmod(number, 2) * CELL, CELL, CELL, CELL)
		Part.BLUEBERRY_LEAF:
			return Rect2(2 * CELL + posmod(number, 2) * half, CELL, half, half)
		Part.HUSK:
			return Rect2(2 * CELL, CELL + half, half, half)
		Part.BELL:
			return Rect2(2 * CELL + half, CELL + half, half, half)
		Part.GRASS:
			return Rect2(3 * CELL, CELL + posmod(number, 3) * CELL / SLIM, CELL, CELL / SLIM)
	return Rect2(3 * CELL, CELL + 3 * CELL / SLIM, CELL, CELL / SLIM)
