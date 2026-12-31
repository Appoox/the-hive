# game/waste_renderer.gd
# Draws what nobody has any use for (Waste, DESIGN.md §8.9): husks that lie open, food that has gone bad, and seeds that
# have sprouted, in the nest and on the heap outside. Dead ants AntRenderer draws.
class_name WasteRenderer
extends Node2D

# How large a crumb was of which that is left, in tiles, and how much larger it looks lying open.
const RADIUS := 0.11
const OPEN := 1.12
# The two halves of a husk: how far each has fallen to its side, as a share of its length, and how far round, in radians.
const FALLEN := 0.2
const TURNED := 0.38
# What it looks like inside, how much paler than a full one it is, and how much paler still after a while outside.
const INSIDE := Color(0.2, 0.14, 0.09)
const EMPTY := Color(0.86, 0.8, 0.7)
const BLEACHED := Color(0.72, 0.7, 0.64)
# Mould on food that has gone bad: where, and how large, as shares of its radius.
const MOULD: Array[Vector3] = [Vector3(-0.35, -0.3, 0.34), Vector3(0.3, 0.12, 0.27), Vector3(-0.1, 0.45, 0.22), Vector3(0.45, -0.42, 0.16)]
const MOULD_COLOUR := Color(0.75, 0.8, 0.72, 0.85)
# A shoot: how long, in radii, how thick, and how large its two leaves are.
const SHOOT := 2.1
const SHOOT_THICK := 0.2
const SHOOT_LEAF := Vector2(0.62, 0.26)
const GREEN := Color(0.45, 0.66, 0.24)
const SHADOW_OFFSET := Vector2(0.03, 0.045)
const SHADOW_COLOUR := Color(0.0, 0.0, 0.0, 0.3)

# Set by the owning view before this enters the tree.
var scene_sim: SceneSim
var world: World
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0

# What is drawn now: how many pieces, and the numbers of the first and the last.
var _shows := Vector3i(-1, -1, -1)
var _flatness := 1.0  # of the ground, when that was drawn (FoodPictures)
var _until_older := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Drawn again only when a piece has come or gone, and now and then because they bleach.
func _process(delta: float) -> void:
	var pieces := _pieces()
	var now := Vector3i(pieces.size(), pieces[0].number if not pieces.is_empty() else -1, pieces[-1].number if not pieces.is_empty() else -1)
	_until_older -= delta
	var flatness := FoodPictures.flatness_of(self)
	if now != _shows or _until_older <= 0.0 or flatness != _flatness:
		_flatness = flatness
		_shows = now
		_until_older = 5.0
		queue_redraw()


# What lies here. Outside that is what all nests of the colony have carried out, each onto a heap of its own (Kin).
func _pieces() -> Array[Waste.Piece]:
	return (scene_sim as SurfaceSim).waste_of_colony() if scene_sim is SurfaceSim else scene_sim.waste


func _draw() -> void:
	var is_nest := scene_sim.id == SceneSim.SceneId.NEST
	var pieces := _pieces()
	for is_shadow: bool in ([false] if is_nest else [true, false]):
		for piece in pieces:
			if piece.of == Waste.Of.DEAD_ANT:
				continue
			var place := piece.place - (Vector2(0.0, RADIUS * 0.8) if is_nest else Vector2.ZERO) + (SHADOW_OFFSET if is_shadow else Vector2.ZERO)
			var turned := 0.35 * sin(piece.number * 2.1) if is_nest else piece.bearing
			var bleached := 0.0 if is_nest else clampf(piece.age / maxf(world.waste().rots_in, 1.0), 0.0, 1.0)
			draw_piece(self, piece, place * tile_render_size, turned, RADIUS * tile_render_size, bleached, is_shadow)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# One piece around `middle`, in pixels. `radius` is what the crumb had that it is left of.
static func draw_piece(canvas: CanvasItem, piece: Waste.Piece, middle: Vector2, turned: float, radius: float, bleached := 0.0, is_shadow := false, under := Transform2D.IDENTITY) -> void:
	var there := under * Transform2D(turned, middle)
	match piece.of:
		Waste.Of.HUSK:
			_draw_husk(canvas, piece, there, radius * OPEN, bleached, is_shadow)
		Waste.Of.BAD_FOOD:
			canvas.draw_set_transform_matrix(there)
			if is_shadow:
				FoodPictures.draw(canvas, piece.kind, piece.number, Vector2.ZERO, radius, SHADOW_COLOUR)
				return
			FoodPictures.draw(canvas, piece.kind, piece.number, Vector2.ZERO, radius, Color.WHITE.darkened(0.25 * bleached), 1.0)
			for spot in MOULD:
				canvas.draw_circle(Vector2(spot.x, spot.y) * radius, spot.z * radius * (1.0 + 0.4 * bleached), MOULD_COLOUR, true, -1.0, true)
		Waste.Of.SPROUT:
			canvas.draw_set_transform_matrix(there)
			if not is_shadow:
				draw_shoot(canvas, radius)
			FoodPictures.draw(canvas, piece.kind, piece.number, Vector2.ZERO, radius, SHADOW_COLOUR if is_shadow else Color.WHITE)
		Waste.Of.MOULD:
			canvas.draw_set_transform_matrix(there)
			GardenPictures.draw(canvas, GardenPictures.Cell.ROT, Vector2.ZERO, Vector2.ONE * radius * 1.7, SHADOW_COLOUR if is_shadow else Color.WHITE.darkened(0.2 * bleached))
		Waste.Of.SEED:
			canvas.draw_set_transform_matrix(there)
			FoodPictures.draw(canvas, piece.kind, piece.number, Vector2.ZERO, radius * 0.9, SHADOW_COLOUR if is_shadow else Color.WHITE.darkened(0.15))


# A shell that has been cracked open: its two halves lie side by side, and one looks into them.
static func _draw_husk(canvas: CanvasItem, piece: Waste.Piece, there: Transform2D, radius: float, bleached: float, is_shadow: bool) -> void:
	var half := radius * FoodPictures.LARGER[piece.kind]
	var region := FoodPictures.region(piece.kind, piece.number)
	for side: float in [-1.0, 1.0]:
		canvas.draw_set_transform_matrix(there * Transform2D(TURNED * side, Vector2(0.0, FALLEN * side * half)))
		var from := region.position + Vector2(0.0, region.size.y / 2.0 if side > 0.0 else 0.0)
		var at := Rect2(-half, 0.0 if side > 0.0 else -half, half * 2.0, half)
		canvas.draw_texture_rect_region(FoodPictures.PICTURE, at, Rect2(from, region.size * Vector2(1.0, 0.5)), SHADOW_COLOUR if is_shadow else EMPTY.lerp(BLEACHED, bleached))
		if not is_shadow:
			# What was in it is gone.
			var hollow := AntShape.ellipse(Vector2(0.0, half * 0.045 * side), Vector2(half * 0.5, half * 0.13))
			canvas.draw_colored_polygon(hollow, INSIDE.lerp(BLEACHED, bleached * 0.4))


# The shoot that comes out of a seed around the origin, with its first two leaves.
static func draw_shoot(canvas: CanvasItem, radius: float) -> void:
	var points := PackedVector2Array()
	for i in range(9):
		var share := i / 8.0
		points.append(Vector2(0.55 + 0.5 * sin(share * 2.4), -share * SHOOT) * radius)
	canvas.draw_polyline(points, GREEN.darkened(0.25), SHOOT_THICK * 1.5 * radius, true)
	canvas.draw_polyline(points, GREEN.lightened(0.15), SHOOT_THICK * radius, true)
	for side: float in [-1.0, 1.0]:
		Signs.draw_leaf(canvas, points[-1], Vector2.from_angle(-PI / 2.0 + side * 1.0), SHOOT_LEAF.x * radius * 1.7, GREEN)
