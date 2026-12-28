# game/food_pictures.gd
# The pictures of all kinds of food that is stored in crumbs (Crumb.Kind, DESIGN.md §8.8, §11.3): there are
# four of each kind, all in one picture that tools/draw_art.gd has drawn. As copies out of one picture a
# hundred crumbs are drawn in one go.
#
# Whoever draws them needs texture_filter LINEAR_WITH_MIPMAPS.
class_name FoodPictures
extends RefCounted

const PICTURE := preload("res://game/pictures/food.png")
const CELL := 128
const DIFFERENT := 4
const SIZE := Vector2i(CELL * DIFFERENT, CELL * 11)
# How large each kind is, as half of what its picture is wide, in crumbs' radii: seeds are long, and
# mushrooms and bread large.
const LARGER: Array[float] = [1.75, 1.6, 1.3, 1.2, 1.55, 1.5, 1.55, 1.45, 1.3, 1.35, 1.4]
# What fresh food looks like when it has gone bad.
const BAD_COLOUR := Color(0.5, 0.47, 0.33)


# Draws one crumb. `radius` is what a round one would have, `number` which one it is, so that not all look
# alike, and `bad` how far it has gone bad, from 0 to 1.
static func draw(canvas: CanvasItem, kind: int, number: int, middle: Vector2, radius: float, tint := Color.WHITE, bad := 0.0) -> void:
	var half := Vector2.ONE * radius * LARGER[kind]
	if tint.v > 0.0:
		# While the view leans over the ground is squashed, but a crumb is as high as it is wide. A shadow is black, and lies flat.
		var squashed := canvas.get_global_transform().get_scale()
		if squashed.y < squashed.x * 0.98:
			half.y *= squashed.x / maxf(squashed.y, 0.05)
			middle.y -= half.y * 0.5
	canvas.draw_texture_rect_region(PICTURE, Rect2(middle - half, half * 2.0), region(kind, number),
		tint if bad <= 0.0 else tint * Color.WHITE.lerp(BAD_COLOUR, bad))


# How flat the ground that this is drawn on looks now, from 1 when one sees it from above down to nearly 0 from the side. Whoever does not draw in every frame has to draw
# anew when it has changed: until v0.11 whatever had been drawn while the view tipped over stayed as tall as spikes afterwards.
static func flatness_of(canvas: CanvasItem) -> float:
	var squashed := canvas.get_global_transform().get_scale()
	return snappedf(squashed.y / maxf(squashed.x, 0.0001), 0.02)


static func region(kind: int, number: int) -> Rect2:
	return Rect2(Vector2(posmod(number, DIFFERENT), kind) * CELL, Vector2(CELL, CELL))
