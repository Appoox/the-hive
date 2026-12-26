# game/worm_head.gd
# The head of the worm in the nest, where it is seen from the side, and how it eats (DESIGN.md
# §9, §11.3): what WormRenderer draws over the front end of the body, and behind it.
#
# Real blind snakes eat in a way of their own: the front half of the lower jaw flexes rapidly
# in and out of the mouth, and with every stroke the prey is ratcheted in a little further. So
# a larva goes in jerk by jerk, and crumbs one after the other.
class_name WormHead
extends RefCounted

# What it has before its mouth.
enum Food { NONE, LARVA, CRUMBS }

# So many strokes of the jaw for a mouthful. In the first part of each the jaw goes out, until
# the one share of the stroke, and then it comes back in until the other, with the prey.
const STROKES := 5
const OUT_UNTIL := 0.4
const IN_UNTIL := 0.92
# All of it is measured in how thick the worm is, from its middle to its side: x goes ahead and
# y toward the ground. Its mouth when that is closed, from the front to the corner: the upper lip
# stays there. And the front end of that.
const MOUTH_LINE: Array[Vector2] = [Vector2(0.5, 0.2), Vector2(0.3, 0.25), Vector2(0.05, 0.25), Vector2(-0.2, 0.2), Vector2(-0.38, 0.12)]
const UPPER_LIP := Vector2(0.56, 0.18)
# The jaw: where its hinge is, how long it is, how thick from its middle to its side, how far
# it opens, in radians, and how much further it reaches out then.
const HINGE := Vector2(-0.42, 0.3)
const THROAT := Vector2(-0.55, 0.78)
const JAW_LENGTH := 0.92
const JAW_THICKNESS := 0.15
const JAW_OPENS := 0.72
const JAW_REACHES := 0.3
# Where its lips are, and how far behind them prey is cut off: there it is in the dark.
const LIPS := Vector2(0.42, 0.34)
const OUT_OF_SIGHT := 0.4
# Its one eye that shows, and how large that is.
const EYE := Vector2(0.1, -0.2)
const EYE_RADIUS := 0.085
const NOSTRIL := Vector2(0.42, -0.08)
# How far the head jerks back with every stroke. And until when in its mouthful it takes hold,
# as a share.
const JERKS := 0.16
const TAKES_HOLD_UNTIL := 0.1
# A larva wriggles on its way in, by so much, in radians, and so often in a second.
const WRIGGLE := 0.24
const WRIGGLES := 2.6
# Where crumbs lie before they are raked in: the nearest one, and how far apart they are.
const CRUMBS_FROM := Vector2(1.25, 0.72)
const CRUMBS_APART := 0.34
const CRUMB_RADIUS := 0.105

var colour := Color.WHITE
var edge_colour := Color.BLACK
# Inside its mouth.
var mouth_colour := Color(0.3, 0.05, 0.07)
var larva_colour := Color.WHITE
# What the crumbs are of that it eats (Crumb.Kind).
var crumb_kinds := PackedByteArray()
var edge_width := 0.035


# How far its jaw is out when it is this far through with a mouthful, both from 0 to 1.
static func jaw_out(share: float) -> float:
	var stroke := fposmod(share * STROKES, 1.0)
	return smoothstep(0.0, OUT_UNTIL, stroke) * (1.0 - smoothstep(OUT_UNTIL + 0.05, IN_UNTIL, stroke))


# How much of its prey is in by then, from 0 to 1. It only goes in while the jaw does.
static func swallowed(share: float) -> float:
	var strokes := clampf(share, 0.0, 1.0) * STROKES
	return minf((floorf(strokes) + smoothstep(OUT_UNTIL + 0.05, IN_UNTIL, strokes - floorf(strokes))) / STROKES, 1.0)


# How far ahead of where it is its head is drawn then, if it darts at something that is `reach`
# ahead.
static func dart(share: float, reach: float) -> float:
	return smoothstep(0.0, TAKES_HOLD_UNTIL, share) * (reach * (1.0 - smoothstep(0.85, 1.0, share)) - JERKS * (1.0 - jaw_out(share)))


# Its eye, its nostril and its lips, over the front end of its body. `place` is the middle of its
# head and `radius` how thick it is, in pixels, `ahead` the way it faces and `down` the way to the
# ground that it is on.
func draw_face(canvas: CanvasItem, place: Vector2, radius: float, ahead: Vector2, down: Vector2, is_open: bool, tile: float) -> void:
	canvas.draw_set_transform_matrix(Transform2D(ahead, down, place))
	canvas.draw_circle(EYE * radius, EYE_RADIUS * radius, edge_colour, true, -1.0, true)
	canvas.draw_circle(NOSTRIL * radius, EYE_RADIUS * 0.4 * radius, edge_colour, true, -1.0, true)
	# Closed, its mouth is only a line. Open, that is the edge of the upper lip.
	canvas.draw_polyline(_scaled(MOUTH_LINE, radius), Color(edge_colour, 1.0 if is_open else 0.8), edge_width * tile * (1.2 if is_open else 0.8), true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# Its open mouth, behind the upper half of its head: the jaw, and what it is eating. `share` is
# how far it is through with its mouthful. `larva_size` is half the length of the larva, measured
# as `radius` is. `floor_y` is where the ground lies below, in pixels, and `seconds` is for what
# goes on by itself.
func draw_mouth(canvas: CanvasItem, place: Vector2, radius: float, ahead: Vector2, down: Vector2, share: float, food: Food, larva_size: float, floor_y: float, tile: float, seconds: float) -> void:
	canvas.draw_set_transform_matrix(Transform2D(ahead, down, place))
	var out := jaw_out(share)
	var along := Vector2.from_angle(JAW_OPENS * out)
	var tip := (HINGE + along * (JAW_LENGTH + JAW_REACHES * out)) * radius
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(MOUTH_LINE[-1].x, -0.1) * radius, Vector2(UPPER_LIP.x - 0.06, -0.1) * radius, UPPER_LIP * radius,
		tip + along * JAW_THICKNESS * radius, THROAT * radius]), mouth_colour)
	if food == Food.LARVA:
		var inside := swallowed(share)
		var turn := _off_the_ground(place + (ahead * LIPS.x + down * LIPS.y) * radius, ahead, down, larva_size * 2.0 * (1.0 - inside) * radius, floor_y)
		_draw_larva(canvas, radius, inside, larva_size, turn + sin(seconds * WRIGGLES * TAU) * WRIGGLE * (1.0 - inside))
	elif food == Food.CRUMBS:
		_draw_crumbs(canvas, radius, share, tile)
	# The jaw goes from the corner of its mouth to a round tip, and back to the throat below.
	var jaw := PackedVector2Array([MOUTH_LINE[-1] * radius])
	var across := along.orthogonal()
	for i in range(9):
		var turn := PI * i / 8.0 - PI / 2.0
		jaw.append(tip + (along * cos(turn) - across * sin(turn)) * JAW_THICKNESS * radius)
	jaw.append(THROAT * radius)
	canvas.draw_colored_polygon(jaw, colour)
	canvas.draw_polyline(jaw, edge_colour, edge_width * tile * 1.2, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _scaled(points: Array[Vector2], radius: float) -> PackedVector2Array:
	var scaled := PackedVector2Array()
	for point in points:
		scaled.append(point * radius)
	return scaled


# How far something this long has to be turned that sticks out of its mouth, so that it lies on
# the ground instead of in it. In radians, from straight ahead.
static func _off_the_ground(lips: Vector2, ahead: Vector2, down: Vector2, length: float, floor_y: float) -> float:
	if length <= 0.0 or lips.y + ahead.y * length <= floor_y:
		return 0.0
	var steepest := clampf((floor_y - lips.y) / length, -1.0, 1.0)
	# If it looks almost straight down, to the side that its mouth is on.
	var to := ahead.x if absf(ahead.x) > 0.5 else down.x
	var lies := Vector2(sqrt(1.0 - steepest * steepest) * (1.0 if to >= 0.0 else -1.0), steepest)
	return atan2(lies.dot(down), lies.dot(ahead))


# The larva lengthwise in its mouth, as far as it is not in yet, and turned about its lips.
func _draw_larva(canvas: CanvasItem, radius: float, inside: float, size: float, turn: float) -> void:
	var middle := size * (1.0 - 2.0 * inside)
	var outline := PackedVector2Array()
	for point in BroodRenderer.shape(BroodRenderer.THICKNESS, BroodRenderer.BEND * 0.5, BroodRenderer.TAPER):
		outline.append((LIPS + Vector2(middle + point.x * size, point.y * size).rotated(turn)) * radius)
	outline = _cut_off(outline, (LIPS.x - OUT_OF_SIGHT) * radius)
	if outline.size() < 3:
		return
	canvas.draw_colored_polygon(outline, larva_colour)
	outline.append(outline[0])
	canvas.draw_polyline(outline, larva_colour.darkened(0.32), 0.03 * radius, true)


# One crumb with every stroke. Those whose turn has not come yet lie on the ground before it.
func _draw_crumbs(canvas: CanvasItem, radius: float, share: float, tile: float) -> void:
	for i in range(STROKES):
		var raked := clampf(swallowed(share) * STROKES - i, 0.0, 1.0)
		if raked >= 1.0:
			continue
		var from := CRUMBS_FROM + Vector2(CRUMBS_APART * (i % 3), -0.16 if i >= 3 else 0.0)
		var place := from.lerp(LIPS, raked) * radius
		FoodPictures.draw(canvas, crumb_kinds[i % crumb_kinds.size()] if not crumb_kinds.is_empty() else 0, i, place, CRUMB_RADIUS * tile * (1.0 - raked * raked * 0.6))


# What is left of a shape beyond this line across it.
static func _cut_off(outline: PackedVector2Array, from_x: float) -> PackedVector2Array:
	var left := PackedVector2Array()
	for i in range(outline.size()):
		var here := outline[i]
		var next := outline[(i + 1) % outline.size()]
		if here.x >= from_x:
			left.append(here)
		if (here.x >= from_x) != (next.x >= from_x):
			left.append(here.lerp(next, inverse_lerp(here.x, next.x, from_x)))
	return left
