# game/garden_pictures.gd
# The pictures of what grows in a garden (Garden, DESIGN.md §8.10, §11.3), all in one picture that tools/draw_art.gd has drawn: tufts of fungus, clumps of chewed leaves and patches of mould, four of
# each, and single pieces of them.
#
# Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name GardenPictures
extends RefCounted

# Which cell of the picture is what. Of the first three there are four beside each other.
enum Cell { FUNGUS = 0, PULP = 4, MOULD = 8, PIECE = 12, ROT = 13, BEADS = 14, THREADS = 15 }

const PICTURE := preload("res://game/pictures/garden.png")
const ACROSS := 4
const DIFFERENT := 4
# Whatever stands on a floor has its foot here, in half cells below the middle of its own.
const FOOT := 0.8
# How high a tuft and a clump are there, from that up, in half cells.
const FUNGUS_HIGH := 1.55
const PULP_HIGH := 0.52


# Around `middle`, half as wide and as high as `half`, in pixels.
static func draw(canvas: CanvasItem, cell: int, middle: Vector2, half: Vector2, tint := Color.WHITE) -> void:
	canvas.draw_texture_rect_region(PICTURE, Rect2(middle - half, half * 2.0), region(cell), tint)


# The same, standing on `foot`.
static func stand(canvas: CanvasItem, cell: int, foot: Vector2, half: Vector2, tint := Color.WHITE) -> void:
	draw(canvas, cell, foot - Vector2(0.0, half.y * FOOT), half, tint)


static func region(cell: int) -> Rect2:
	var large := Vector2(PICTURE.get_size()) / ACROSS
	return Rect2(Vector2(cell % ACROSS, floori(cell / float(ACROSS))) * large, large)
