# game/surface_view/glow_renderer.gd
# The red glow at an entrance when there is alarm in the nest (DESIGN.md §5.4, §10.4). It is
# the alarm scent itself that leaks out of the hole, as much of it as there is on this side.
# It is the only thing that tells somebody out here how the nest is doing.
class_name GlowRenderer
extends Node2D

# How far the glow reaches from the middle of the hole, in tiles.
const REACH := 3.4
# As much alarm as this makes it half as bright as it can be.
const HALF_BRIGHT := 0.6
# How much it swells and fades, and how often, in times a second.
const PULSE := 0.18
const PULSES_PER_SECOND := 1.1
const TEXTURE_SIZE := 128

static var _texture: ImageTexture

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
var colour := Color.WHITE
# How bright it is altogether, from the "presentation" section of tuning.json.
var brightness := 1.0

var _seconds := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if _texture == null:
		var image := Image.create_empty(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
		for y in range(TEXTURE_SIZE):
			for x in range(TEXTURE_SIZE):
				var out := (Vector2(x, y) * 2.0 / (TEXTURE_SIZE - 1.0) - Vector2.ONE).length()
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(maxf(1.0 - out, 0.0), 1.8)))
		_texture = ImageTexture.create_from_image(image)


func _process(delta: float) -> void:
	_seconds += delta
	queue_redraw()


func _draw() -> void:
	if scene_sim.alarm_scent.is_empty:
		return
	for entrance: Entrance in scene_sim.entrances + scene_sim.friends_entrances:
		if entrance.is_fallen_in:
			continue
		var alarm := scene_sim.alarm_scent.at(entrance.place)
		var strength := alarm / (alarm + HALF_BRIGHT) * brightness * (1.0 + PULSE * sin(_seconds * PULSES_PER_SECOND * TAU))
		if strength > 0.01:
			var half := Vector2.ONE * (REACH + entrance.radius) * tile_render_size
			draw_texture_rect(_texture, Rect2(entrance.place * tile_render_size - half, half * 2.0), false, Color(colour, minf(strength, 1.0)))
