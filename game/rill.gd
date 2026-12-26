# game/rill.gd
# Water that runs along a way, as a few strands that wind round each other and slide on (DESIGN.md §10.5). Down
# the shafts of the nest (WaterRenderer), and into the entrances (RainRenderer).
class_name Rill
extends RefCounted

# How far apart its points are, in tiles, and how many strands there are.
const STEP := 0.12
const STRANDS := 4
# How thick a strand is, how much of the whole width they wind across, and how fast they slide on, in tiles a
# second, as shares of the width and in tiles.
const STRAND_WIDTH := 0.2
const WINDS_ACROSS := 0.34


# Draws one along these places, in tiles, so wide at its end, and `opacity` strong. `seconds` moves it on, at so
# many tiles a second. It gets wider and stronger over the first `swells` tiles.
static func draw(canvas: CanvasItem, way: PackedVector2Array, tile_px: float, width: float, water: Color, light: Color, opacity: float, seconds: float, speed: float, swells := 0.6) -> void:
	var places := _points_along(way)
	if places.size() < 3 or opacity <= 0.0:
		return
	var colours := PackedColorArray()
	var strands: Array[PackedVector2Array] = []
	for k in range(STRANDS + 1):
		strands.append(PackedVector2Array())
	var lights := PackedColorArray()
	for i in range(places.size()):
		var gone := i * STEP
		var full := smoothstep(0.0, swells, gone)
		var across := (places[mini(i + 1, places.size() - 1)] - places[maxi(i - 1, 0)]).normalized().orthogonal()
		var slid := gone - seconds * speed
		strands[0].append((places[i] + across * sin(slid * 2.1) * width * 0.08) * tile_px)
		colours.append(Color(water, water.a * opacity * full * 0.8))
		lights.append(Color(light, opacity * full * (0.32 + 0.24 * sin(slid * 3.7))))
		for k in range(STRANDS):
			var aside := sin(slid * (3.1 + k * 0.7) + k * 1.9) * 0.6 + sin(slid * (6.3 - k * 0.9) + k * 4.1) * 0.4
			strands[k + 1].append((places[i] + across * aside * width * WINDS_ACROSS * full) * tile_px)
	canvas.draw_polyline_colors(strands[0], colours, width * tile_px, true)
	for k in range(STRANDS):
		canvas.draw_polyline_colors(strands[k + 1], lights, width * STRAND_WIDTH * tile_px, true)


# The same way with points at even distances, and its corners a little rounded.
static func _points_along(way: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	if way.size() < 2:
		return points
	var left := 0.0
	for i in range(1, way.size()):
		var length := way[i - 1].distance_to(way[i])
		while left < length:
			points.append(way[i - 1].lerp(way[i], left / length))
			left += STEP
		left -= length
	points.append(way[-1])
	for turn in range(3):
		var rounded := points.duplicate()
		for i in range(1, points.size() - 1):
			rounded[i] = (points[i - 1] + points[i] * 2.0 + points[i + 1]) / 4.0
		points = rounded
	return points
