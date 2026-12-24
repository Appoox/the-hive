# game/crumb_texture.gd
# The picture every crumb of food is drawn from: a white disc, to be given a colour.
# Drawn as circles, hundreds of crumbs are hundreds of pieces for the phone; as copies
# of one picture they are drawn in one go.
class_name CrumbTexture
extends RefCounted

# Its size in pixels, larger than a crumb ever is on screen.
const SIZE := 64

static var _texture: ImageTexture


# With smaller copies of itself for crumbs that are small on screen. Whoever draws it
# needs texture_filter LINEAR_WITH_MIPMAPS to use them.
static func get_texture() -> ImageTexture:
	if _texture == null:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * (SIZE - 1) * 0.5
		for y in range(SIZE):
			for x in range(SIZE):
				# The edge fades out over a pixel, and there is a pixel to spare around it.
				var inside := clampf(SIZE * 0.5 - 1.0 - Vector2(x, y).distance_to(middle), 0.0, 1.0)
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, inside))
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture


# Where to draw it for a crumb of this radius.
static func rect(centre: Vector2, radius: float) -> Rect2:
	var half := radius * SIZE / (SIZE - 2.0)
	return Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
