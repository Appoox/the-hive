# game/morsel_texture.gd
# The picture every piece of meat is drawn from (DESIGN.md §8.8): an uneven lump, lit from the upper
# left, in shades of white to be given a colour. As with CrumbTexture, copies of one picture are
# drawn in one go.
class_name MorselTexture
extends RefCounted

const SIZE := 64
# How uneven it is: how far its edge goes in and out, as a share of its radius, and how often round.
const UNEVEN := 0.13
const LOBES := 3.0

static var _texture: ImageTexture


# Whoever draws it needs texture_filter LINEAR_WITH_MIPMAPS.
static func get_texture() -> ImageTexture:
	if _texture == null:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * (SIZE - 1) * 0.5
		var light := Vector2(-0.55, -0.72)
		for y in range(SIZE):
			for x in range(SIZE):
				var off := Vector2(x, y) - middle
				var way := off.angle()
				var radius := (SIZE * 0.5 - 1.0) * (1.0 - UNEVEN + UNEVEN * (0.6 * sin(way * LOBES + 0.7) + 0.4 * sin(way * (LOBES + 2.0) + 2.1)))
				var out := off.length() / radius
				# Fibres run through it, and it is dark round its edge.
				var fibres := 0.93 + 0.07 * sin(off.dot(Vector2(0.5, 0.86)) * 0.75)
				var lit := (0.84 + 0.36 * clampf(off.normalized().dot(light) * out, -1.0, 1.0)) * fibres * (1.0 - 0.42 * smoothstep(0.74, 1.0, out))
				image.set_pixel(x, y, Color(lit, lit, lit, clampf(radius - off.length(), 0.0, 1.0)))
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture


# Where to draw it for a piece of this radius.
static func rect(centre: Vector2, radius: float) -> Rect2:
	return CrumbTexture.rect(centre, radius)
