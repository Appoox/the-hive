# game/drop_texture.gd
# The picture of a small round drop of something sweet that light shines through, on plants (Nectar, DESIGN.md §10.12): nectar, and what aphids give.
# It is made by code, once.
class_name DropTexture
extends RefCounted

const SIZE := 64
const RIM := Color(0.72, 0.4, 0.05)
const BODY := Color(1.0, 0.68, 0.16)
const GLOW := Color(1.0, 0.92, 0.55)
# Where light comes from on the picture, and where the light that has gone through gathers.
const SHINES_AT := Vector2(-0.36, -0.4)
const GLOWS_AT := Vector2(0.3, 0.36)

static var _texture: ImageTexture


static func get_texture() -> ImageTexture:
	if _texture == null:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for y in range(SIZE):
			for x in range(SIZE):
				# From the middle, with the edge of the drop at 1.
				var at := (Vector2(x, y) + Vector2(0.5, 0.5)) / (SIZE * 0.5 - 1.0) - Vector2.ONE * (SIZE * 0.5) / (SIZE * 0.5 - 1.0)
				var out := at.length()
				var colour := BODY.lerp(RIM, smoothstep(0.55, 1.0, out))
				colour = colour.lerp(GLOW, 0.85 * (1.0 - smoothstep(0.0, 0.6, at.distance_to(GLOWS_AT))))
				colour = colour.lerp(Color.WHITE, 0.95 * (1.0 - smoothstep(0.1, 0.26, at.distance_to(SHINES_AT))))
				colour.a = clampf((1.0 - out) * SIZE * 0.5, 0.0, 1.0)
				image.set_pixel(x, y, colour)
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture
