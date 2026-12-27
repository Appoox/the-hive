# game/thatch_pictures.gd
# The pictures of what ants make their roofs of (Roof, DESIGN.md §4.10, §11.3): needles, leaves and cut pieces, and needles that lie over a hole, four of
# each, all in one picture that tools/draw_art.gd has drawn. Down the hill is to the right.
#
# Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name ThatchPictures
extends RefCounted

const PICTURE := preload("res://game/pictures/thatch.png")
const ACROSS := 4
# In which row each kind is, by Roof.Of, and the needles over a hole. The round side of a cut piece points down in its picture, so it has to be turned.
const ROWS: Array[int] = [0, 0, 1, 2]
const OVER_HOLE := 3
const TURNED: Array[float] = [0.0, 0.0, 0.0, -PI / 2.0]


# Where one is in the picture, as shares of its size. `number` says which of the four.
static func region(row: int, number: int) -> Rect2:
	return Rect2(Vector2(posmod(number, ACROSS), row) / ACROSS, Vector2.ONE / ACROSS)


# Draws one of this kind with its middle here, half as large as this, pointing this way.
static func draw(canvas: CanvasItem, of: Roof.Of, number: int, middle: Vector2, half: float, way := 0.0, tint := Color.WHITE) -> void:
	var along := Vector2.from_angle(way + TURNED[of]) * half
	var down := Vector2(-along.y, along.x)
	var its := region(ROWS[of], number)
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.append(middle + along * corner.x + down * corner.y)
		places.append(its.position + its.size * (corner * 0.5 + Vector2(0.5, 0.5)))
	canvas.draw_primitive(points, PackedColorArray([tint, tint, tint, tint]), places, PICTURE)
