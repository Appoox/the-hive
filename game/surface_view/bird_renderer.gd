# game/surface_view/bird_renderer.gd
# The bird that hunts the young queen in the air (Swarming, DESIGN.md §8.7). It is never seen itself: its shadow glides over the land, a swallow's, with
# long wings and a forked tail. When it goes straight for her it folds them, and the shadow gets darker. As long as it is beyond the edge of the screen a mark
# there shows where it comes from.
class_name BirdRenderer
extends Node2D

# One half of its outline from the tip of the bill over the wing to the tail, in tiles, gliding and while it stoops. It flies to the right.
const GLIDING: Array[Vector2] = [Vector2(1.45, 0.0), Vector2(1.2, 0.16), Vector2(0.85, 0.26), Vector2(0.72, 0.42), Vector2(0.95, 1.1), Vector2(0.72, 1.95),
	Vector2(0.05, 2.85), Vector2(-0.75, 3.5), Vector2(-0.35, 2.6), Vector2(-0.05, 1.7), Vector2(-0.18, 0.9), Vector2(-0.3, 0.42), Vector2(-0.8, 0.26), Vector2(-1.35, 0.3),
	Vector2(-2.35, 0.72), Vector2(-1.55, 0.08)]
const STOOPING: Array[Vector2] = [Vector2(1.55, 0.0), Vector2(1.3, 0.16), Vector2(0.95, 0.28), Vector2(0.8, 0.46), Vector2(0.62, 0.82), Vector2(0.1, 1.08),
	Vector2(-0.85, 1.12), Vector2(-1.9, 0.98), Vector2(-1.15, 0.8), Vector2(-0.6, 0.62), Vector2(-0.45, 0.46), Vector2(-0.6, 0.32), Vector2(-1.0, 0.22), Vector2(-1.5, 0.2),
	Vector2(-2.5, 0.36), Vector2(-1.65, 0.06)]
# How long it takes to fold its wings, in seconds. While it glides it beats them now and then: so far, and so often a second.
const FOLDS_IN := 0.35
const BEATS := 0.16
const BEATS_PER_SECOND := 3.4
# How dark its shadow is, high up and close to the ground, and how soft its edge is, in tiles.
const DARK := Vector2(0.26, 0.42)
const SOFT := 0.3
const SOFTER := 4
# The mark at the edge of the screen, in design pixels: how far it is from there, and how large at most.
const MARK_FROM_EDGE := 70.0
const MARK_SIZE := 46.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var tile_render_size := 0.0
var shadow_colour := Color.BLACK
var alarm_colour := Color.WHITE

# Where it was before the last tick and is now, both as [x, y, bearing], or INF if there was none.
var _before := Vector3.INF
var _now := Vector3.INF
var _folds := 0.0
var _seconds := 0.0


func _ready() -> void:
	driver.ticked.connect(_read)


func _read() -> void:
	var bird := driver.world.swarming().bird
	var next := Vector3(bird.position.x, bird.position.y, bird.bearing) if bird != null else Vector3.INF
	_before = _now if _now != Vector3.INF and bird != null else next
	if _now != next:
		queue_redraw()
	_now = next


func _process(delta: float) -> void:
	if _now == Vector3.INF or driver.speed == 0:
		return
	_seconds += delta
	var bird := driver.world.swarming().bird
	_folds = move_toward(_folds, 1.0 if bird != null and bird.is_stooping and driver.possessed_ant() != null and driver.possessed_ant().altitude > 0.0 else 0.0, delta / FOLDS_IN)
	queue_redraw()


func _draw() -> void:
	if _now == Vector3.INF:
		return
	var share := driver.blend()
	var at := Vector2(_before.x, _before.y).lerp(Vector2(_now.x, _now.y), share)
	var bearing := lerp_angle(_before.z, _now.z, share)
	var folds := smoothstep(0.0, 1.0, _folds)
	var beat := 1.0 - BEATS * (1.0 - folds) * maxf(sin(_seconds * BEATS_PER_SECOND * TAU), 0.0) * smoothstep(0.2, 0.8, sin(_seconds * 1.7))
	var half: Array[Vector2] = []
	for i in range(GLIDING.size()):
		var point := GLIDING[i].lerp(STOOPING[i], folds)
		half.append(Vector2(point.x, point.y * beat))
	var dark := lerpf(DARK.x, DARK.y, folds) / SOFTER
	for ring in range(SOFTER):
		# Laid over each other a little larger each time, which makes its edge soft.
		var wider := SOFT * (ring / float(SOFTER - 1) - 0.5) * lerpf(1.0, 0.5, folds)
		var outline := PackedVector2Array()
		for side: float in [1.0, -1.0]:
			for i in range(half.size()):
				var point := half[i] if side > 0.0 else half[half.size() - 1 - i]
				if side < 0.0 and point.y == 0.0:
					continue
				outline.append((Vector2(point.x, point.y * side) + Vector2(point.x, point.y * side).limit_length(1.0) * wider) * tile_render_size)
		draw_set_transform(at * tile_render_size, bearing)
		_fill(outline, Color(shadow_colour, dark))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_mark_where_it_comes_from(at)


# Polygons that Godot cannot cut into triangles would be reported as errors, so it is cut in two halves along the back.
func _fill(outline: PackedVector2Array, colour: Color) -> void:
	var triangles := Geometry2D.triangulate_polygon(outline)
	if triangles.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, outline, PackedColorArray([colour]))


func _mark_where_it_comes_from(at: Vector2) -> void:
	var prey := driver.possessed_ant()
	if prey == null or prey.altitude <= 0.0:
		return
	var to_screen := get_global_transform_with_canvas()
	var screen := get_viewport_rect()
	var place := to_screen * (at * tile_render_size)
	var inner := screen.grow(-MARK_FROM_EDGE)
	if inner.has_point(place):
		return
	var middle := screen.get_center()
	var way := (place - middle).normalized()
	# Where the line from the middle to the bird leaves the screen.
	var reach := minf(inner.size.x / 2.0 / maxf(absf(way.x), 1e-4), inner.size.y / 2.0 / maxf(absf(way.y), 1e-4))
	var near := 1.0 - clampf((at.distance_to(prey.position) - 8.0) / 24.0, 0.0, 1.0)
	var large := MARK_SIZE * lerpf(0.6, 1.0, near) * (1.0 + 0.14 * sin(_seconds * 14.0))
	draw_set_transform_matrix(to_screen.affine_inverse() * Transform2D(way.angle(), middle + way * reach))
	draw_colored_polygon(PackedVector2Array([Vector2(large, 0.0), Vector2(-large * 0.7, large * 0.85), Vector2(-large * 0.25, 0.0), Vector2(-large * 0.7, -large * 0.85)]), Color(alarm_colour, lerpf(0.45, 1.0, near)))
	draw_set_transform_matrix(Transform2D.IDENTITY)
