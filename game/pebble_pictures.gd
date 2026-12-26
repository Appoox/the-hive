# game/pebble_pictures.gd
# The pictures of small stones (Paving, DESIGN.md §4.9, §11.3): sixteen different ones, all in one picture that tools/draw_art.gd has drawn.
#
# Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name PebblePictures
extends RefCounted

const PICTURE := preload("res://game/pictures/pebbles.png")
const CELL := 128
const ACROSS := 4
const SIZE := Vector2i(CELL * ACROSS, CELL * ACROSS)
# How large its cell is around a stone, as a share.
const LARGER := 1.2


# One stone. `number` says which, so that they do not all look alike.
static func draw(canvas: CanvasItem, number: int, middle: Vector2, radius: float, tint := Color.WHITE) -> void:
	var half := Vector2.ONE * radius * LARGER
	canvas.draw_texture_rect_region(PICTURE, Rect2(middle - half, half * 2.0), region(number), tint)


static func region(number: int) -> Rect2:
	var which := posmod(number, ACROSS * ACROSS)
	return Rect2(which % ACROSS * CELL, floori(which / float(ACROSS)) * CELL, CELL, CELL)
