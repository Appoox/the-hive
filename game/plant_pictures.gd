# game/plant_pictures.gd
# The parts that all plants are drawn from (Plant, DESIGN.md §10.8, §11.3): leaves, blades of grass and blossoms, all in one picture that
# tools/draw_art.gd has drawn. As copies out of one picture a whole meadow is drawn in one go.
#
# Leaves have no colour of their own: plant.gdshader gives them one, and lights them. Each has its stalk on the left and its tip on the
# right. Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name PlantPictures
extends RefCounted

enum Part {
	SUNFLOWER_LEAF, SUNFLOWER, RIPE_SUNFLOWER, HAZEL_LEAF, BLUEBERRY_LEAF, HUSK, BELL, GRASS, EAR,
	STRAWBERRY_LEAF, STRAWBERRY_BLOSSOM, RASPBERRY_LEAF, VIOLET_LEAF, VIOLET, CLOVER_LEAF, CLOVER, DAISY,
	DANDELION_LEAF, POPPY_LEAF, DANDELION, CLOCK, POPPY, POPPY_POD, DAISY_LEAF, WHEAT_EAR }

const PICTURE := preload("res://game/pictures/plants.png")
# Whether the leaves in it are painted in colours of their own. Ours are not: red says how light a place is, and green and blue which way
# it faces, so that every leaf is lit from the same side however it lies. Whoever paints leaves by hand sets this to true (ART.md).
const LEAVES_ARE_PAINTED := false
# Blossoms are in colour in any case.
const BLOSSOMS: Array[Part] = [Part.SUNFLOWER, Part.RIPE_SUNFLOWER, Part.BELL, Part.STRAWBERRY_BLOSSOM, Part.VIOLET, Part.CLOVER, Part.DAISY, Part.DANDELION,
	Part.CLOCK, Part.POPPY, Part.POPPY_POD]
const CELL := 512
const SIZE := Vector2i(CELL * 4, CELL * 4)
# In the lower half there are small cells, half as wide and high. Which one each of those parts is in, and how many it takes beside each
# other.
const SMALL: Dictionary[Part, Vector3i] = {
	Part.STRAWBERRY_LEAF: Vector3i(0, 4, 1), Part.STRAWBERRY_BLOSSOM: Vector3i(1, 4, 1), Part.RASPBERRY_LEAF: Vector3i(2, 4, 1), Part.VIOLET_LEAF: Vector3i(3, 4, 1),
	Part.VIOLET: Vector3i(4, 4, 1), Part.CLOVER_LEAF: Vector3i(5, 4, 1), Part.CLOVER: Vector3i(6, 4, 1), Part.DAISY: Vector3i(7, 4, 1),
	Part.DANDELION_LEAF: Vector3i(0, 5, 2), Part.POPPY_LEAF: Vector3i(2, 5, 2), Part.DANDELION: Vector3i(4, 5, 1), Part.CLOCK: Vector3i(5, 5, 1),
	Part.POPPY: Vector3i(6, 5, 1), Part.POPPY_POD: Vector3i(7, 5, 1), Part.DAISY_LEAF: Vector3i(0, 6, 2), Part.WHEAT_EAR: Vector3i(2, 6, 2)}
# Blades of grass and ears are so much longer than they are high.
const SLIM := 4.0


# Where a part is in the picture. Of some there are several, and `number` says which.
static func region(part: Part, number := 0) -> Rect2:
	var half := CELL / 2.0
	if SMALL.has(part):
		var cell := SMALL[part]
		return Rect2(cell.x * half, cell.y * half, cell.z * half, half)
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


# How high its picture is, as a share of how long it is.
static func slimness(part: Part) -> float:
	if part == Part.GRASS or part == Part.EAR:
		return 1.0 / SLIM
	return 1.0 / SMALL[part].z if SMALL.has(part) else 1.0
