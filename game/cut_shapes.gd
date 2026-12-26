# game/cut_shapes.gd
# Which part of the picture of a leaf or a stem there still is after somebody has cut it (Cutting, DESIGN.md §10.11, §11.3), as triangles.
#
# A place in a picture goes from 0 to 1 along it, from the stalk to the tip, and from 0 to 1 across it, with the middle at 0.5. `aspect` is how
# high a picture is drawn, as a share of how long it is drawn.
class_name CutShapes
extends RefCounted

# How many points there are along a half-moon, and how wide its fresh edge is seen, as a share of its size.
const ROUND := 14
const RIM := 0.11
# How wide a notch in a stem opens, as a share of how deep it is, both in tiles, and the narrowest, in tiles.
const OPENS := 0.75
const OPENS_AT_LEAST := 0.1
# How far to either side of its middle one sees the picture of a stem, the second blade of grass (PlantPictures), a tenth of its length after the
# other, as a share of how high it is.
const STEM_SEEN: Array[float] = [0.105, 0.12, 0.155, 0.175, 0.175, 0.16, 0.135, 0.115, 0.085, 0.05, 0.02]
# Beyond the edge of the picture, so that nothing of it is left there.
const OUTSIDE := 0.2


# What is left of a picture between these two places along it, as corners of triangles, three each. A half-moon says how far along its middle is
# (x), at which edge (y: 1 or -1), and how far it reaches (z), and `edge` says how far that edge is from the middle there, as a share of the length.
static func left_of(from: float, to: float, moons: Array, aspect: float, edge: Callable) -> PackedVector2Array:
	var shapes: Array[PackedVector2Array] = [PackedVector2Array([Vector2(from, 0.0), Vector2(to, 0.0), Vector2(to, 1.0), Vector2(from, 1.0)])]
	for moon: Vector3 in moons:
		shapes = without(shapes, gap(moon, aspect, edge.call(moon.x)))
	return triangles(shapes)


# The same shapes without this one.
static func without(shapes: Array[PackedVector2Array], cut: PackedVector2Array) -> Array[PackedVector2Array]:
	var left: Array[PackedVector2Array] = []
	for shape in shapes:
		for piece in Geometry2D.clip_polygons(shape, cut):
			if not Geometry2D.is_polygon_clockwise(piece):
				left.append(piece)
	return left


static func triangles(shapes: Array[PackedVector2Array]) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for shape in shapes:
		for index in Geometry2D.triangulate_polygon(shape):
			corners.append(shape[index])
	return corners


# Where the middle of a half-moon is.
static func middle_of(moon: Vector3, aspect: float, edge: float) -> Vector2:
	return Vector2(moon.x, 0.5 - moon.y * edge / aspect)


# The gap that a half-moon leaves: round toward the middle of the leaf, and open toward its edge.
static func gap(moon: Vector3, aspect: float, edge: float) -> PackedVector2Array:
	var middle := middle_of(moon, aspect, edge)
	var outside := -OUTSIDE if moon.y > 0.0 else 1.0 + OUTSIDE
	var shape := PackedVector2Array([Vector2(middle.x - moon.z, outside)])
	shape.append_array(arc(moon, aspect, edge, 1.0))
	shape.append(Vector2(middle.x + moon.z, outside))
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	return shape


# The points along its round side, from back along the leaf to ahead, so much larger, from here to there as shares of all of it.
static func arc(moon: Vector3, aspect: float, edge: float, larger: float, from := 0.0, to := 1.0) -> PackedVector2Array:
	var middle := middle_of(moon, aspect, edge)
	var points := PackedVector2Array()
	for i in range(ROUND + 1):
		var angle := PI * lerpf(from, to, i / float(ROUND))
		points.append(middle + Vector2(-cos(angle), signf(moon.y) * sin(angle) / aspect) * moon.z * larger)
	return points


# The piece itself: what an ant has in its jaws.
static func half_moon(moon: Vector3, aspect: float, edge: float) -> PackedVector2Array:
	return triangles([arc(moon, aspect, edge, 1.0)])


# A strip along the round side of a half-moon, from just inside it to just outside: the fresh edge of the leaf, or the slit while an ant still cuts,
# which goes from here to there along it.
static func along_arc(moon: Vector3, aspect: float, edge: float, inside: float, outside: float, from := 0.0, to := 1.0) -> PackedVector2Array:
	var inner := arc(moon, aspect, edge, inside, from, to)
	var outer := arc(moon, aspect, edge, outside, from, to)
	var corners := PackedVector2Array()
	for i in range(ROUND):
		corners.append_array([inner[i], outer[i], outer[i + 1], inner[i], outer[i + 1], inner[i + 1]])
	return corners


# A strip right across a leaf at this place along it, so long, from here to there across it.
static func across(at: float, long: float, from := 0.0, to := 1.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(at - long, from), Vector2(at, from), Vector2(at, to), Vector2(at - long, from), Vector2(at, to), Vector2(at - long, to)])


# A notch in a stem so far along it, so deep, from 0 to 1, on this side (1 or -1). `long` is how long the picture is drawn, in tiles.
static func notch(at: float, deep: float, side: float, aspect: float, long: float) -> PackedVector2Array:
	var tenth := clampf(at, 0.0, 1.0) * 10.0
	var half := lerpf(STEM_SEEN[floori(tenth)], STEM_SEEN[ceili(tenth)], fposmod(tenth, 1.0))
	var opens := maxf(half * 2.0 * deep * aspect * long * OPENS, OPENS_AT_LEAST) / long / 2.0
	var from := 0.5 + side * half
	var shape := PackedVector2Array([Vector2(at - opens, from + side * OUTSIDE), Vector2(at - opens, from), Vector2(at, from - side * half * 2.0 * deep), Vector2(at + opens, from),
		Vector2(at + opens, from + side * OUTSIDE)])
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	return shape
