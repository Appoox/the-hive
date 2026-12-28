# game/haze_texture.gd
# A soft white puff that fades out toward its edge, to be given a colour: the haze around an ant that smells wrong (AntRenderer).
class_name HazeTexture
extends RefCounted

# Its size in pixels.
const SIZE := 64

static var _texture: ImageTexture


static func get_texture() -> ImageTexture:
	if _texture == null:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * (SIZE - 1) * 0.5
		for y in range(SIZE):
			for x in range(SIZE):
				var out := clampf(Vector2(x, y).distance_to(middle) / (SIZE * 0.5 - 1.0), 0.0, 1.0)
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(1.0 - out * out, 2.0)))
		_texture = ImageTexture.create_from_image(image)
	return _texture
