# game/resin_shape.gd
# How a drop of resin looks (Resin, DESIGN.md §4.9, §11.3): clear, the colour of honey, with the light from the upper left going through it.
# When it dries it gets smaller, darker and dull.
class_name ResinShape
extends RefCounted

const POINTS := 22
# How long it is from the middle to the end, against how wide, and how slender at the top.
const LONG := 1.22
const SLENDER := 0.95
const EDGE := Color(0.45, 0.24, 0.05)
const BODY := Color(0.84, 0.54, 0.14)
const GLOW := Color(1.0, 0.85, 0.47)
const DRY := Color(0.42, 0.25, 0.1)
# The tip of one is so far from the middle of its thick end, for every tile of its radius.
const TIP := LONG * 2.0 - 1.0
# Of how many pieces a run on the bark is made, and how crooked it is, as a share of how wide.
const RUN_PIECES := 9
const RUN_CROOKED := 0.55


# `at` is the middle of its thick end, `radius` how far that is to its side, `down` which way it hangs, and `left` how much has not dried yet.
static func draw(canvas: CanvasItem, at: Vector2, radius: float, down := Vector2.DOWN, left := 1.0) -> void:
	var size := size_of(radius, left)
	var dry := pow(1.0 - left, 1.5)
	canvas.draw_colored_polygon(_outline(at, size, down), EDGE.lerp(DRY.darkened(0.4), dry))
	canvas.draw_colored_polygon(_outline(at, size * 0.86, down), BODY.lerp(DRY, dry))
	# What light goes through it falls on the far side.
	canvas.draw_circle(at + Vector2(0.17, 0.22) * size, size * 0.55, Color(GLOW.lerp(DRY.lightened(0.15), dry), 0.6), true, -1.0, true)
	canvas.draw_circle(at + Vector2(0.24, 0.32) * size, size * 0.3, Color(GLOW.lightened(0.35).lerp(DRY.lightened(0.2), dry), 0.55), true, -1.0, true)
	canvas.draw_circle(at + Vector2(-0.34, -0.3) * size, size * 0.15, Color(1.0, 1.0, 0.95, 0.9 * (1.0 - dry)), true, -1.0, true)


# How large it is still, when so much of it has not dried yet.
static func size_of(radius: float, left: float) -> float:
	return radius * lerpf(0.6, 1.0, left)


# How it has run down the bark from here to there: thin and crooked, and one sees through it. Where nothing flows any more it is dry, and
# goes away bit by bit: `left` says how much of it is still to be seen.
static func draw_run(canvas: CanvasItem, from: Vector2, to: Vector2, radius: float, is_dry := false, left := 1.0) -> void:
	var down := (to - from).normalized()
	var aside := down.orthogonal()
	for layer: Array in [[1.0, Color(EDGE, 0.7)], [0.62, Color(BODY.lerp(DRY, 0.8) if is_dry else BODY, 0.75)], [0.18, Color(GLOW, 0.0 if is_dry else 0.7)]]:
		var to_left := PackedVector2Array()
		var to_right := PackedVector2Array()
		for i in range(RUN_PIECES + 1):
			var share := i / float(RUN_PIECES)
			var middle := from.lerp(to, share) + aside * sin(share * 7.0 + from.x * 0.05) * radius * RUN_CROOKED * (1.0 - share)
			var half: float = radius * lerpf(0.16, 0.5, share * share) * (1.0 + 0.25 * sin(share * 17.0 + from.x)) * layer[0]
			to_left.append(middle - aside * half)
			to_right.append(middle + aside * half)
		to_right.reverse()
		var tint: Color = layer[1]
		if tint.a > 0.0:
			canvas.draw_colored_polygon(to_left + to_right, Color(tint, tint.a * left))


static func _outline(at: Vector2, size: float, down: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var aside := down.orthogonal()
	for i in range(POINTS):
		var turn := TAU * i / POINTS
		# From the tip on, down one side and up the other.
		points.append(at + aside * sin(turn) * pow(sin(turn / 2.0), SLENDER) * size * 1.08 + down * (1.0 - LONG - cos(turn) * LONG) * size)
	return points
