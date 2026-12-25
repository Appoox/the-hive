# sim/map_shapes.gd
# Turns a hand-made map, described as shapes, into terrain cells.
#
# Maps are authored in tiles as chambers, tunnels, pockets, pillars and rocks
# (data/maps/*.json) rather than cell by cell: at several cells per tile, a
# character grid is too big to draw by hand. This file is geometry only. It
# reads no files (CLAUDE.md hard rule 1); callers pass the parsed JSON.
class_name MapShapes
extends RefCounted

# Points sampled along each span of a tunnel's curve. Enough that the sampled
# line is smooth at cell resolution; it is precision, not feel, so it is not a
# tunable.
const TUNNEL_SAMPLES_PER_SPAN := 16
# How flat a chamber's ceiling is: 2 is half an ellipse, and the higher this is the
# nearer to the ends it stays level. Real ones are flat or only slightly domed
# (DESIGN.md §4.8).
const CHAMBER_FLATNESS := 5.0


# Returns {"width": cells, "height": cells, "materials": PackedByteArray of
# Terrain.TileMaterial, indexed y * width + x}, or {} after push_error.
#
# Shapes are applied in a fixed order, which is part of the map format:
# everything starts as SOIL, chambers, tunnels and pockets are carved to OPEN, pillars
# put SOIL back, and rocks go in last so they can bulge into tunnels.
static func rasterize(map: Dictionary, cells_per_tile: int) -> Dictionary:
	if not (_is_number(map.get("width_tiles")) and _is_number(map.get("height_tiles"))):
		push_error("MapShapes: map needs numeric \"width_tiles\" and \"height_tiles\".")
		return {}
	var width := roundi(float(map["width_tiles"]) * cells_per_tile)
	var height := roundi(float(map["height_tiles"]) * cells_per_tile)
	if width < 1 or height < 1:
		push_error("MapShapes: map must be at least one cell in each direction.")
		return {}

	var grid := Grid.new(width, height, cells_per_tile)
	for chamber in map.get("chambers", []):
		if not grid.carve_chamber(chamber):
			return {}
	for tunnel in map.get("tunnels", []):
		if not grid.carve_tunnel(tunnel):
			return {}
	# A pocket is a hollow that nobody has dug: a short tunnel that leads nowhere.
	for pocket in map.get("pockets", []):
		if not grid.carve_tunnel(pocket):
			return {}
	for pillar in map.get("pillars", []):
		if not grid.fill_ellipse(pillar, Terrain.TileMaterial.SOIL, "pillar"):
			return {}
	for rock in map.get("rocks", []):
		if not grid.fill_ellipse(rock, Terrain.TileMaterial.ROCK, "rock"):
			return {}

	return {"width": width, "height": height, "materials": grid.materials}


# The grid being built. The shape methods live here, writing to their own
# member, because that is the only way GDScript writes a packed array in place:
# writing one held by another object or a Dictionary copies the whole array.
class Grid:
	var width: int
	var height: int
	var cells_per_tile: int
	var materials := PackedByteArray()

	func _init(grid_width: int, grid_height: int, grid_cells_per_tile: int) -> void:
		width = grid_width
		height = grid_height
		cells_per_tile = grid_cells_per_tile
		materials.resize(width * height)
		materials.fill(Terrain.TileMaterial.SOIL)

	# A chamber has a flat floor at floor_y and a slightly domed ceiling up to
	# height tiles above it, as real ant chambers have (CHAMBER_FLATNESS). Width is
	# the floor's length.
	func carve_chamber(chamber) -> bool:
		if not (chamber is Dictionary and MapShapes._is_number(chamber.get("centre_x"))
				and MapShapes._is_number(chamber.get("floor_y"))
				and MapShapes._is_positive(chamber.get("width")) and MapShapes._is_positive(chamber.get("height"))):
			push_error("MapShapes: a chamber needs numeric centre_x and floor_y, and positive width and height.")
			return false
		var centre_x := float(chamber["centre_x"])
		var floor_y := float(chamber["floor_y"])
		var half_width := float(chamber["width"]) * 0.5
		var dome := float(chamber["height"])
		for cell in cells_in_box(Vector2(centre_x - half_width, floor_y - dome), Vector2(centre_x + half_width, floor_y)):
			var centre := cell_centre(cell)
			var u := (centre.x - centre_x) / half_width
			var v := (centre.y - floor_y) / dome
			if centre.y <= floor_y and pow(absf(u), MapShapes.CHAMBER_FLATNESS) + v * v <= 1.0:
				materials[cell.y * width + cell.x] = Terrain.TileMaterial.OPEN
		return true

	# A tunnel is a curve through its points (Catmull-Rom, so it passes through
	# every point) with round ends, carved width tiles wide.
	func carve_tunnel(tunnel) -> bool:
		if not (tunnel is Dictionary and MapShapes._is_positive(tunnel.get("width")) and tunnel.get("points") is Array):
			push_error("MapShapes: a tunnel needs a positive width and a \"points\" array.")
			return false
		var points: Array[Vector2] = []
		for point in tunnel["points"]:
			if not MapShapes._is_pair(point):
				push_error("MapShapes: tunnel points must be [x, y] pairs of numbers.")
				return false
			points.append(Vector2(float(point[0]), float(point[1])))
		if points.size() < 2:
			push_error("MapShapes: a tunnel needs at least two points.")
			return false

		var radius := float(tunnel["width"]) * 0.5
		var line := MapShapes._sample_curve(points)
		for i in range(line.size() - 1):
			var a := line[i]
			var b := line[i + 1]
			var low := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(radius, radius)
			var high := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(radius, radius)
			for cell in cells_in_box(low, high):
				if MapShapes._distance_to_segment(cell_centre(cell), a, b) <= radius:
					materials[cell.y * width + cell.x] = Terrain.TileMaterial.OPEN
		return true

	func fill_ellipse(shape, material: Terrain.TileMaterial, kind: String) -> bool:
		if not (shape is Dictionary and MapShapes._is_pair(shape.get("centre")) and MapShapes._is_pair(shape.get("radius"))
				and float(shape["radius"][0]) > 0.0 and float(shape["radius"][1]) > 0.0):
			push_error("MapShapes: a %s needs a [x, y] centre and a positive [x, y] radius." % kind)
			return false
		var centre := Vector2(float(shape["centre"][0]), float(shape["centre"][1]))
		var radius := Vector2(float(shape["radius"][0]), float(shape["radius"][1]))
		for cell in cells_in_box(centre - radius, centre + radius):
			var offset := (cell_centre(cell) - centre) / radius
			if offset.length_squared() <= 1.0:
				materials[cell.y * width + cell.x] = material
		return true

	# Every cell whose centre could lie inside the box from low to high
	# (tiles), clipped to the grid, in row-major order.
	func cells_in_box(low: Vector2, high: Vector2) -> Array[Vector2i]:
		var x0 := maxi(ceili(low.x * cells_per_tile - 0.5), 0)
		var y0 := maxi(ceili(low.y * cells_per_tile - 0.5), 0)
		var x1 := mini(floori(high.x * cells_per_tile - 0.5), width - 1)
		var y1 := mini(floori(high.y * cells_per_tile - 0.5), height - 1)
		var cells: Array[Vector2i] = []
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				cells.append(Vector2i(x, y))
		return cells

	func cell_centre(cell: Vector2i) -> Vector2:
		return (Vector2(cell) + Vector2(0.5, 0.5)) / float(cells_per_tile)


# The curve through all points as a polyline. The first and last points are
# repeated as their own neighbours so the curve starts and ends exactly on them.
static func _sample_curve(points: Array[Vector2]) -> Array[Vector2]:
	var line: Array[Vector2] = [points[0]]
	for i in range(points.size() - 1):
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, points.size() - 1)]
		for step in range(1, TUNNEL_SAMPLES_PER_SPAN + 1):
			var t := float(step) / TUNNEL_SAMPLES_PER_SPAN
			line.append(points[i].cubic_interpolate(points[i + 1], before, after, t))
	return line


static func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_squared := ab.length_squared()
	if length_squared == 0.0:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _is_number(value) -> bool:
	return value is float or value is int


static func _is_positive(value) -> bool:
	return _is_number(value) and float(value) > 0.0


static func _is_pair(value) -> bool:
	return value is Array and value.size() == 2 and _is_number(value[0]) and _is_number(value[1])
