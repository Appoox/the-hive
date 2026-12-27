# game/aphid_pictures.gd
# The pictures of aphids, of the ladybirds and larvae that eat them, and of their eggs (Aphids, DESIGN.md §10.13, §11.3), all in one picture that
# tools/draw_art.gd has drawn. All of them look to the right.
class_name AphidPictures
extends RefCounted

# Which cell of the picture is what. Seen from the side they stand on something, and from above one sees their backs.
enum Cell { SIDE, SIDE_LIFTED, ABOVE, ABOVE_OTHER, LADYBIRD_SIDE, LADYBIRD_ABOVE, LADYBIRD_FLYING, NOTHING, LARVA_SIDE, LARVA_ABOVE, EGGS, EGGS_OTHER,
	DARK_SIDE, DARK_SIDE_LIFTED, DARK_ABOVE, DARK_ABOVE_OTHER }

const PICTURE := preload("res://game/pictures/aphids.png")
const ACROSS := 4
# Whoever is seen from the side has its feet so far below the middle of its cell, as a share of half of that.
const FEET := 0.8
# How large half a cell is for each of them, in tiles: a large aphid is nearly half as long as an ant, and a ladybird as long.
const APHID := 0.21
const LADYBIRD := 0.38
const LARVA := 0.4
const EGGS := 0.14
# Those that somebody has bitten are darker.
const DEAD := Color(0.72, 0.74, 0.6)


# Where a cell is in the picture, as shares of its size.
static func region(cell: Cell) -> Rect2:
	return Rect2(cell % ACROSS, floori(cell / float(ACROSS)), 1.0, 1.0)


# The same aphid in the other colour.
static func in_colour(cell: Cell, is_dark: bool) -> Cell:
	return (cell + Cell.DARK_SIDE) as Cell if is_dark and cell <= Cell.ABOVE_OTHER else cell


# Draws one with the middle of its cell here, `half` of that so large, looking this way. `flips` turns its back to the other side.
static func draw(canvas: CanvasItem, cell: Cell, middle: Vector2, half: float, way := Vector2.RIGHT, flips := false, tint := Color.WHITE) -> void:
	var ahead := way.normalized() * half
	var down := ahead.orthogonal() * (1.0 if flips else -1.0)
	var its := region(cell)
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.append(middle + ahead * corner.x + down * corner.y)
		places.append((its.position + (corner * 0.5 + Vector2(0.5, 0.5))) / ACROSS)
	canvas.draw_primitive(points, PackedColorArray([tint, tint, tint, tint]), places, PICTURE)
