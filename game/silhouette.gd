# game/silhouette.gd
# Puts a shape of ellipses and lines together into one mesh, so that an ant is drawn in
# one go instead of piece by piece. A colony has a hundred ants, each of some twenty
# pieces, and a phone minds the number of pieces more than their size.
#
# Shapes are built in the pixels they are to have on screen. Their edges fade out over
# one pixel, because in the Compatibility renderer nothing else smooths them.
class_name Silhouette
extends RefCounted

# How wide the fading edge is, in pixels.
const FADE := 1.2

var _points := PackedVector2Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()


# A filled shape, such as an ellipse or a wedge. `outline` is its edge, going round
# once, and all of it must be in plain sight of `centre`. `light` is how bright it is at its centre (x) and at its edge (y), as shares of the colour that it will have.
func add_shape(outline: PackedVector2Array, centre: Vector2, light := Vector2.ONE) -> void:
	var count := outline.size()
	var first := _points.size()
	_add_point(centre, 1.0, light.x)
	for point in outline:
		var way_out := (point - centre).normalized() * FADE * 0.5
		_add_point(point - way_out, 1.0, light.y)
		_add_point(point + way_out, 0.0, light.y)
	for i in range(count):
		var inner := first + 1 + i * 2
		var next := first + 1 + (i + 1) % count * 2
		_indices.append_array([first, inner, next])
		_add_quad(inner, next, next + 1, inner + 1)


# A line through these points, `width` thick. Each piece goes on for half its width at
# both ends, which fills the corner where two meet.
func add_line(line: PackedVector2Array, width: float, light := 1.0) -> void:
	for i in range(line.size() - 1):
		var along := (line[i + 1] - line[i]).normalized() * width * 0.5
		var from := line[i] - along
		var to := line[i + 1] + along
		var across := along.orthogonal().normalized()
		var solid := across * maxf(width * 0.5 - FADE * 0.5, 0.0)
		var faded := across * (width * 0.5 + FADE * 0.5)
		var first := _points.size()
		for side: float in [1.0, -1.0]:
			_add_point(from + solid * side, 1.0, light)
			_add_point(to + solid * side, 1.0, light)
			_add_point(from + faded * side, 0.0, light)
			_add_point(to + faded * side, 0.0, light)
		_add_quad(first, first + 1, first + 5, first + 4)      # between the two sides
		_add_quad(first, first + 1, first + 3, first + 2)      # one fading edge
		_add_quad(first + 4, first + 5, first + 7, first + 6)  # and the other


# The whole shape, white, so that whatever draws it can give it a colour.
func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


func _add_point(point: Vector2, opacity: float, light := 1.0) -> void:
	_points.append(point)
	_colours.append(Color(light, light, light, opacity))


func _add_quad(a: int, b: int, c: int, d: int) -> void:
	_indices.append_array([a, b, c, a, c, d])
