# game/surface_view/food_renderer.gd
# Draws the food that lies on the surface (DESIGN.md §8.1): every crumb that is
# there, so that they can be counted.
#
# The sim knows how many crumbs a source has, not where each of them lies. That is
# made up here, so it must never be read as something the sim said.
class_name FoodRenderer
extends Node2D

# A crumb's size, and how far apart they lie, in tiles. A full source is about as wide
# as an ant reaches from its middle (food_reach).
const CRUMB_RADIUS := 0.105
const CRUMB_SPACING := 0.15
# Each crumb lies this much further round than the one before and a little further
# out, as the seeds of a sunflower do. That fills a round patch evenly however many
# there are, and the last crumb is always the outermost.
const GOLDEN_ANGLE := 2.39996
# How much darker some crumbs are than others, so that they are not one blot.
const CRUMB_SHADES: Array[float] = [0.0, 0.12, 0.24]
# Their shadow, which sets them off from the ground: how far it falls, in tiles.
const SHADOW_OFFSET := Vector2(0.03, 0.045)
const SHADOW_COLOUR := Color(0.0, 0.0, 0.0, 0.35)

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var crumb_colour := Color.WHITE

# What is drawn now: where each source is and how many crumbs it has.
var _drawn: Array[Vector3] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Drawn again only when a crumb has gone or a source has come.
func _process(_delta: float) -> void:
	var now: Array[Vector3] = []
	for source in scene_sim.sources:
		if source.crumbs > 0:
			now.append(Vector3(source.position.x, source.position.y, source.crumbs))
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	for source in _drawn:
		var middle := Vector2(source.x, source.y)
		for pass_colour: Color in [SHADOW_COLOUR, crumb_colour]:
			var is_shadow := pass_colour == SHADOW_COLOUR
			for i in range(int(source.z)):
				var place := middle + Vector2.from_angle(i * GOLDEN_ANGLE) * CRUMB_SPACING * sqrt(i)
				if is_shadow:
					place += SHADOW_OFFSET
				# Mixed as if by chance, but always the same: presentation draws nothing at
				# random (CLAUDE.md hard rule 3 keeps chance to the sim).
				var shade := 0.0 if is_shadow else CRUMB_SHADES[hash(i) % CRUMB_SHADES.size()]
				draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(place * tile_render_size, CRUMB_RADIUS * tile_render_size),
					false, pass_colour.darkened(shade))
