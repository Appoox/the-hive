# game/surface_view/food_renderer.gd
# Draws the food that lies on the surface (DESIGN.md §8.1, §8.8): every crumb that is there, so that they can
# be counted, and under them what they come from (food_source.gdshader).
#
# The sim knows how many crumbs a source has and of what kind, not where each of them lies. That is
# made up here, so it must never be read as something the sim said.
class_name FoodRenderer
extends Node2D

const SOURCE_SHADER := preload("res://game/surface_view/food_source.gdshader")
# A crumb's size, and how far apart they lie, in tiles, for each kind (Crumb.Kind). A full source is about as
# wide as an ant reaches from its middle (food_reach).
const CRUMB_RADIUS := 0.115
const SPACING: Array[float] = [0.15, 0.142, 0.19, 0.18, 0.2, 0.19, 0.145, 0.19, 0.18, 0.15, 0.17]
# How far what they come from reaches beyond the outermost of them, as a share and in tiles.
const AROUND: Array[Vector2] = [Vector2(1.0, 0.45), Vector2(1.38, 0.12), Vector2(1.05, 0.5), Vector2(1.05, 0.5), Vector2(1.12, 0.35), Vector2(1.0, 0.4),
	Vector2(1.0, 0.45), Vector2(1.05, 0.5), Vector2(1.05, 0.5), Vector2(1.0, 0.45), Vector2(0.0, 1.3)]
# What the kinds that only plants carry look as if they came from, as the shader has it. They lie there when the snow has covered them.
const COMES_FROM: Array[int] = [0, 1, 2, 3, 4, 5, 0, 3, 3, 0, 6]
# An acorn is as large as this, however much there is in it (AROUND), and only so many pieces lie around it. The others are still inside, and
# one sees by how much of that is left how many there are.
const LOOSE_PIECES := 7
const PIECES_FROM := 0.86
# Each crumb lies this much further round than the one before and a little further
# out, as the seeds of a sunflower do. That fills a round patch evenly however many
# there are, and the last crumb is always the outermost.
const GOLDEN_ANGLE := 2.39996
# How much darker some crumbs are than others, so that they are not one blot.
const CRUMB_SHADES: Array[float] = [0.0, 0.08, 0.16]
# Their shadow, which sets them off from the ground: how far it falls, in tiles. And that of what they lie
# on.
const SHADOW_OFFSET := Vector2(0.03, 0.045)
const SHADOW_COLOUR := Color(0.0, 0.0, 0.0, 0.35)
const LIES_HIGH := 0.1

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0

# What is drawn now: where each source is, how many crumbs it has and how many it had, and what they are of.
var _drawn: Array[Array] = []
var _flatness := 1.0  # of the ground, when that was drawn (FoodPictures)
var _under := Node2D.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var skin := ShaderMaterial.new()
	skin.shader = SOURCE_SHADER
	_under.material = skin
	_under.show_behind_parent = true
	_under.draw.connect(_draw_sources)
	add_child(_under)


# Drawn again only when a crumb has gone or a source has come.
func _process(_delta: float) -> void:
	var now: Array[Array] = []
	for source in scene_sim.sources:
		if source.crumbs > 0 and not source.is_buried:
			now.append([source.position, source.crumbs, maxi(source.full, source.crumbs), source.kind])
	var flatness := FoodPictures.flatness_of(self)
	if now != _drawn or flatness != _flatness:
		_flatness = flatness
		_drawn = now
		queue_redraw()
		_under.queue_redraw()


func _draw() -> void:
	for source in _drawn:
		var kind: int = source[3]
		for is_shadow: bool in [true, false]:
			for i in range(source[1] if kind != Crumb.Kind.ACORN else mini(source[1], LOOSE_PIECES)):
				var out := SPACING[kind] * sqrt(i) + (PIECES_FROM if kind == Crumb.Kind.ACORN else 0.0)
				var place: Vector2 = source[0] + Vector2.from_angle(i * GOLDEN_ANGLE) * out
				# Mixed as if by chance, but always the same: presentation draws nothing at
				# random (CLAUDE.md hard rule 3 keeps chance to the sim).
				FoodPictures.draw(self, kind, hash(i * 7), (place + (SHADOW_OFFSET if is_shadow else Vector2.ZERO)) * tile_render_size, CRUMB_RADIUS * tile_render_size,
					SHADOW_COLOUR if is_shadow else Color.WHITE.darkened(CRUMB_SHADES[hash(i) % CRUMB_SHADES.size()]))


func _draw_sources() -> void:
	for source in _drawn:
		var kind: int = source[3]
		var reach: float = SPACING[kind] * sqrt(source[2]) * AROUND[kind].x + AROUND[kind].y
		var own := fposmod(source[0].x * 0.37 + source[0].y * 0.61, 1.0)
		var bearing := own * TAU * 3.0
		for is_shadow: bool in [true, false]:
			var middle: Vector2 = source[0] + (ObstacleRenderer.SHADOW_FALL * LIES_HIGH if is_shadow else Vector2.ZERO)
			var told := Color((COMES_FROM[kind] + (0.5 if is_shadow else 0.0)) / 8.0, source[1] / float(source[2]), own, fposmod(bearing / TAU, 1.0))
			var points := PackedVector2Array()
			var uvs := PackedVector2Array([Vector2(-1.05, -1.05), Vector2(1.05, -1.05), Vector2(1.05, 1.05), Vector2(-1.05, 1.05)])
			for uv in uvs:
				points.append((middle + (uv * reach).rotated(bearing)) * tile_render_size)
			_under.draw_polygon(points, PackedColorArray([told, told, told, told]), uvs)
