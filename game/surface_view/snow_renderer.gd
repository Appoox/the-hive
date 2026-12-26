# game/surface_view/snow_renderer.gd
# Draws the tracks that ants leave in the snow (Snow, DESIGN.md §10.6): two rows of small dents, fainter the more new snow
# has covered them. And the flakes that fly when somebody digs. The pits themselves are part of the ground
# (ground.gdshader).
class_name SnowRenderer
extends Node2D

# How far the dents are to either side, how large they are, half along the way and half across, and how much each lies
# ahead of the other side's, in tiles.
const ASIDE := 0.13
const DENT := Vector2(0.07, 0.045)
const STAGGERED := 0.08
# How far beyond the view they are drawn, so that it can move a little before they have to be drawn anew. In tiles.
const BEYOND := 2.5
# How many flakes fly at every stroke, how far, how large they are, in tiles, and for how long, in seconds.
const FLAKES := 9
const FLY := Vector2(0.35, 1.0)
const FLAKE := 0.05
const FLY_FOR := 0.5

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var tile_render_size: float = 0.0
var colour := Color(0.5, 0.6, 0.75, 0.55)
var flake_colour := Color(0.97, 0.98, 1.0)

var _shows := -1
var _view := Rect2()
# Strokes that have thrown snow: where, which way (x, y as a place, z as an angle), and how long ago, in seconds.
var _strokes: Array[Vector4] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Somebody has made a stroke here, in tiles, and faces this way.
func show_stroke(place: Vector2, bearing: float) -> void:
	_strokes.append(Vector4(place.x, place.y, bearing, 0.0))


func _process(delta: float) -> void:
	var view := _seen()
	var is_flying := not _strokes.is_empty()
	for i in range(_strokes.size()):
		_strokes[i].w += delta
	_strokes = _strokes.filter(func(stroke: Vector4) -> bool: return stroke.w < FLY_FOR)
	if driver.world.snow().track_changes != _shows or is_flying or not _view.grow(-0.5).encloses(view):
		_shows = driver.world.snow().track_changes
		_view = view.grow(BEYOND)
		queue_redraw()


# What is on the screen, in tiles.
func _seen() -> Rect2:
	var to_tiles := (get_canvas_transform() * global_transform).affine_inverse()
	return Rect2(to_tiles * Vector2.ZERO / tile_render_size, Vector2.ZERO).expand(to_tiles * get_viewport_rect().size / tile_render_size)


func _draw() -> void:
	var tracks := driver.world.snow().tracks
	var dent := CrumbTexture.get_texture()
	for i in range(tracks.size()):
		var place := Vector2(tracks[i].x, tracks[i].y)
		if not _view.has_point(place):
			continue
		# It goes the way from the last one to the next, if those are its own.
		var from := place
		if i > 0 and Vector2(tracks[i - 1].x, tracks[i - 1].y).distance_to(place) < Snow.TRACK_STEP * 2.5:
			from = Vector2(tracks[i - 1].x, tracks[i - 1].y)
		elif i + 1 < tracks.size() and Vector2(tracks[i + 1].x, tracks[i + 1].y).distance_to(place) < Snow.TRACK_STEP * 2.5:
			from = place * 2.0 - Vector2(tracks[i + 1].x, tracks[i + 1].y)
		var way := (place - from).normalized() if from != place else Vector2.RIGHT
		for side: float in [-1.0, 1.0]:
			var at := place + way.orthogonal() * side * ASIDE + way * side * STAGGERED
			draw_set_transform(at * tile_render_size, way.angle())
			draw_texture_rect(dent, Rect2(-DENT * tile_render_size, DENT * 2.0 * tile_render_size), false, Color(colour, colour.a * minf(tracks[i].z * 1.4, 1.0)))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for stroke in _strokes:
		var share := stroke.w / FLY_FOR
		for i in range(FLAKES):
			var own := fposmod(sin(i * 12.9898 + stroke.x * 78.233) * 43758.5453, 1.0)
			var way := Vector2.from_angle(stroke.z + PI + (own - 0.5) * 2.4)
			var at := Vector2(stroke.x, stroke.y) + way * lerpf(FLY.x, FLY.y, fposmod(own * 7.3, 1.0)) * sqrt(share)
			draw_circle(at * tile_render_size, FLAKE * (1.0 - share * 0.6) * (0.7 + 0.6 * own) * tile_render_size, Color(flake_colour, 1.0 - share), true, -1.0, true)
