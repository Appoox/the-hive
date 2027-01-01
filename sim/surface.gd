# sim/surface.gd
# The outline ants crawl on (DESIGN.md §6.1): the line where the terrain's
# smoothed solidity (Terrain.density_at) crosses one half, traced with
# marching squares.
#
# Smoothing first is what gives slopes: raw cells would give stair-steps. The
# outline is never stored as a whole. Each square's piece is worked out from the
# terrain when first asked for, and kept until digging changes the ground near it
# (forget_around), so nothing else has to be kept in sync. Keeping it is what
# makes a colony affordable: a crawling ant asks for about a dozen pieces a tick,
# and nearly all of them have been asked for before.
#
# A square sits between four cell centres: square (i, j) has cell (i, j) at its
# top left, (i+1, j) top right, (i+1, j+1) bottom right and (i, j+1) bottom
# left. Every piece of outline is a straight Segment inside one square,
# pointing so that solid ground is on its right. Following the pointing
# direction therefore goes round a solid shape the same way everywhere, which
# is what lets an ant keep "going the way it was going" around corners.
#
# The outline goes round and round, with no beginning and no end, but for one place:
# where a tunnel is open to the outside it stops at the rim. The top of the ground
# is not part of it. Out there is another scene, seen from above (§10.1).
class_name Surface
extends RefCounted

# Solid above this density, open below. Densities are k/9, never exactly 0.5.
const LEVEL := 0.5
# Smoothed as it is, it runs no further than so many cells beside the nearest open one.
const SMOOTHED_BY := 3
# Shorter than anything on the outline, in tiles. A line that starts on the
# outline meets it there, give or take float error, and that does not count.
const LINE_START := 1e-3
# The outline runs along a direction if it is nearer along it than across it:
# within 45 degrees. This is the cosine of that.
const ALONG := cos(PI / 4.0)

# A square's edges, numbered clockwise on screen (y grows down). Edge k runs
# from corner k to corner k+1, corners being numbered the same way from the
# top left.
enum Edge { TOP, RIGHT, BOTTOM, LEFT }

# The square across each edge.
const EDGE_STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
# Corner offsets from a square's top-left cell, in corner order.
const CORNER_STEP: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]


# One straight piece of outline, from `from` to `to` in tiles, with solid
# ground on its right.
class Segment:
	var from: Vector2
	var to: Vector2
	var from_edge: int
	var to_edge: int
	# Worked out once, because a piece is kept and asked for these on every tick.
	var _direction: Vector2
	var _normal: Vector2

	func _init(start: Vector2, end: Vector2, start_edge: int, end_edge: int) -> void:
		from = start
		to = end
		from_edge = start_edge
		to_edge = end_edge
		_direction = (to - from).normalized()
		_normal = Vector2(_direction.y, -_direction.x)

	func direction() -> Vector2:
		return _direction

	# Out of the ground, into the air: the left of the pointing direction,
	# since the ground is on the right. On screen (y down), left of (1, 0) is
	# (0, -1).
	func normal() -> Vector2:
		return _normal

	func length() -> float:
		return from.distance_to(to)

	func closest_point(p: Vector2) -> Vector2:
		var along := to - from
		var length_squared := along.length_squared()
		if length_squared == 0.0:
			return from
		return from + along * clampf((p - from).dot(along) / length_squared, 0.0, 1.0)


# The outline pieces inside one square: none, one, or two where the outline
# passes between diagonal corners. Always in the same order for the same
# terrain, so a piece can be named by its index.
#
# The array is the kept one, not a copy: read it, never change it.
static func segments_in(terrain: Terrain, square: Vector2i) -> Array[Segment]:
	var kept = terrain.outline.get(square)
	if kept != null:
		return kept
	var segments := _work_out(terrain, square)
	terrain.outline[square] = segments
	return segments


# Drops the pieces kept around a cell that has just gone from solid to open, or back.
# Terrain calls this whenever that happens; the pieces are worked out afresh the
# next time they are asked for.
#
# The cell counts in the density of every cell up to one away from it, and those
# are the corners of the squares from two up and left of it to one down and right.
static func forget_around(terrain: Terrain, cell: Vector2i) -> void:
	for y in range(cell.y - 2, cell.y + 2):
		for x in range(cell.x - 2, cell.x + 2):
			terrain.outline.erase(Vector2i(x, y))


# Traces the pieces of outline inside one square, as segments_in() returns them.
static func _work_out(terrain: Terrain, square: Vector2i) -> Array[Segment]:
	var segments: Array[Segment] = []
	# These squares lie across the top of the ground.
	if square.y < 0:
		return segments
	var values: Array[float] = []
	var solid: Array[bool] = []
	for k in range(4):
		var value := terrain.density_at(square + CORNER_STEP[k])
		values.append(value)
		solid.append(value > LEVEL)

	# Where the outline crosses each edge, or null where it does not.
	var crossings: Array = []
	var crossed: Array[int] = []
	for edge in range(4):
		if solid[edge] == solid[(edge + 1) % 4]:
			crossings.append(null)
		else:
			crossings.append(_crossing(terrain, square, values, edge))
			crossed.append(edge)

	if crossed.size() == 2:
		# One piece. Solid ground goes on its right.
		var solid_centre := Vector2.ZERO
		var solid_count := 0
		for k in range(4):
			if solid[k]:
				solid_centre += _corner_position(terrain, square, k)
				solid_count += 1
		solid_centre /= solid_count
		segments.append(_pointed(crossings[crossed[0]], crossings[crossed[1]], crossed[0], crossed[1], solid_centre, true))
	elif crossed.size() == 4:
		# Two diagonal corners solid, two open. The middle of the square decides
		# which pair the outline joins up: if the middle is solid, the outline
		# cuts off the two open corners; if not, the two solid ones. An exact
		# half counts as open, like LEVEL itself.
		var middle_solid := (values[0] + values[1] + values[2] + values[3]) / 4.0 > LEVEL
		for k in range(4):
			if solid[k] != middle_solid:
				# Corner k is cut off by the edges either side of it.
				var before := (k + 3) % 4
				segments.append(_pointed(crossings[before], crossings[k], before, k,
						_corner_position(terrain, square, k), solid[k]))
	return segments


# The piece of outline that carries on from the end of `segment` (or from its
# start, going backwards) into the next square. Returns {"square", "index",
# "segment"}, or {} if there is none, which happens only at the rim of an opening
# to the outside.
static func next_segment(terrain: Terrain, square: Vector2i, segment: Segment, forward: bool) -> Dictionary:
	var edge := segment.to_edge if forward else segment.from_edge
	var point := segment.to if forward else segment.from
	var neighbour := square + EDGE_STEP[edge]
	var opposite := (edge + 2) % 4
	var candidates := segments_in(terrain, neighbour)
	for index in range(candidates.size()):
		var candidate := candidates[index]
		# Both squares work out the shared crossing from the same two cells in
		# the same order (_crossing), so the points match exactly.
		if forward and candidate.from_edge == opposite and candidate.from == point:
			return {"square": neighbour, "index": index, "segment": candidate}
		if not forward and candidate.to_edge == opposite and candidate.to == point:
			return {"square": neighbour, "index": index, "segment": candidate}
	return {}


# The closest point on the outline to `pos`. Returns {"square", "index",
# "point", "distance"}, or {} if the terrain has no outline at all. Searches
# outward in rings of squares and stops once no further ring could be closer.
# Ties go to the first found, in a fixed scan order, so the result is
# deterministic.
static func nearest(terrain: Terrain, pos: Vector2) -> Dictionary:
	var cell_size := 1.0 / terrain.cells_per_tile
	var centre := _square_at(terrain, pos)
	var best := {}
	var last_ring := maxi(terrain.width, terrain.height) + 2
	for ring in range(_first_ring(terrain, pos), last_ring + 1):
		for dy in range(-ring, ring + 1):
			# Above and below all of the row, and in between only both ends of it. (Until v0.14 it went over all that lies inside as well, every time.)
			for dx in range(-ring, ring + 1, 1 if absi(dy) == ring else ring * 2):
				var square := centre + Vector2i(dx, dy)
				if not _square_can_have_outline(terrain, square):
					continue
				var segments := segments_in(terrain, square)
				for index in range(segments.size()):
					var point := segments[index].closest_point(pos)
					var distance := point.distance_to(pos)
					if best.is_empty() or distance < best["distance"]:
						best = {"square": square, "index": index, "point": point, "distance": distance}
		# Every square in the next ring is at least `ring` cells away.
		if not best.is_empty() and best["distance"] <= ring * cell_size:
			break
	return best


# In which ring of squares around a place there can be any outline at the earliest. Where no cell of a tile is open there is none, so from deep in the ground most rings need not be looked at.
static func _first_ring(terrain: Terrain, pos: Vector2) -> int:
	var across := terrain.width_tiles()
	var down := terrain.height_tiles()
	var tile := Vector2i(floori(pos.x), floori(pos.y))
	for ring in range(across + down):
		for dy in range(-ring, ring + 1):
			var y := tile.y + dy
			if y < 0 or y >= down:
				continue
			for dx in range(-ring, ring + 1, 1 if absi(dy) == ring else ring * 2):
				var x := tile.x + dx
				if x >= 0 and x < across and terrain.open_tiles[y * across + x] == 1:
					return maxi((ring - 1) * terrain.cells_per_tile - SMOOTHED_BY, 0)
	return 0


# The two rims of the opening to the outside around `x`, the left one first, as
# nearest() returns a place: where the outline of its left wall ends and that of its
# right wall. None if the ground is closed there.
static func rims_at(terrain: Terrain, x: float) -> Array[Dictionary]:
	var rims: Array[Dictionary] = []
	var column := floori(x * terrain.cells_per_tile)
	if terrain.density_at(Vector2i(column, 0)) > LEVEL:
		return rims
	var left := column
	while terrain.density_at(Vector2i(left, 0)) <= LEVEL:
		left -= 1
	var right := column
	while terrain.density_at(Vector2i(right, 0)) <= LEVEL:
		right += 1
	# Each wall crosses the top between its last open cell and its first solid one.
	for square: Vector2i in [Vector2i(left, 0), Vector2i(right - 1, 0)]:
		var segments := segments_in(terrain, square)
		for index in range(segments.size()):
			if segments[index].from_edge == Edge.TOP or segments[index].to_edge == Edge.TOP:
				var end := segments[index].from if segments[index].from_edge == Edge.TOP else segments[index].to
				rims.append({"square": square, "index": index, "point": end, "distance": 0.0})
	return rims


# Every opening to the outside, from left to right: where it begins and where it ends,
# in tiles from the left.
static func openings(terrain: Terrain) -> PackedVector2Array:
	var found := PackedVector2Array()
	var from := -1
	for column in range(terrain.width + 1):
		var is_open := column < terrain.width and terrain.density_at(Vector2i(column, 0)) <= LEVEL
		if is_open and from < 0:
			from = column
		elif not is_open and from >= 0:
			found.append(Vector2(from, column) / terrain.cells_per_tile)
			from = -1
	return found


# Where to step onto the outline from `pos` to get to `goal`, a place on it as
# nearest() returns one, by crawling forward or backward: the closest place to
# `pos` within the last `length` tiles of the way there. Returned as nearest()
# does, plus "to_go": how many tiles of outline are left from there to `goal`.
static func way_to(terrain: Terrain, goal: Dictionary, pos: Vector2, length: float, forward: bool) -> Dictionary:
	var best := {"square": goal["square"], "index": goal["index"], "point": goal["point"],
		"distance": pos.distance_to(goal["point"]), "to_go": 0.0}
	# Followed from the goal backward, so whatever is found does lead there.
	var square: Vector2i = goal["square"]
	var index: int = goal["index"]
	var segment := segments_in(terrain, square)[index]
	var end: Vector2 = goal["point"]
	var way := 0.0
	while way < length:
		var start := segment.from if forward else segment.to
		var point := Segment.new(start, end, segment.from_edge, segment.to_edge).closest_point(pos)
		var distance := point.distance_to(pos)
		if distance < best["distance"]:
			best = {"square": square, "index": index, "point": point, "distance": distance,
				"to_go": way + point.distance_to(end)}
		way += start.distance_to(end)
		var before := next_segment(terrain, square, segment, not forward)
		if before.is_empty():
			break
		square = before["square"]
		index = before["index"]
		segment = before["segment"]
		end = start
	return best


# The place on the outline that lies `length` tiles further on from `place`, forward or
# backward, both as nearest() returns one. {} if the outline ends before that, at a rim.
static func along(terrain: Terrain, place: Dictionary, length: float, forward: bool) -> Dictionary:
	var square: Vector2i = place["square"]
	var index: int = place["index"]
	var start: Vector2 = place["point"]
	while true:
		var segment := segments_in(terrain, square)[index]
		var end := segment.to if forward else segment.from
		if start.distance_to(end) >= length:
			return {"square": square, "index": index, "point": start.move_toward(end, length), "distance": 0.0}
		length -= start.distance_to(end)
		var next := next_segment(terrain, square, segment, forward)
		if next.is_empty():
			break
		square = next["square"]
		index = next["index"]
		start = end
	return {}


# What a straight line through the air from `pos` runs into: the first place
# within `length` tiles where it goes into the ground, as nearest() returns one.
# {} if there is none, or if the line goes into the ground at `pos` itself.
# `direction` is a unit vector.
static func first_hit(terrain: Terrain, pos: Vector2, direction: Vector2, length: float) -> Dictionary:
	var cell_size := 1.0 / terrain.cells_per_tile
	var square := _square_at(terrain, pos)
	var travelled := 0.0
	# Square by square along the line, so what is met first is found first.
	while travelled <= length:
		var best := {}
		var goes_in := false
		var segments := segments_in(terrain, square)
		for index in range(segments.size()):
			var piece := segments[index].to - segments[index].from
			# Below 0 where the line goes into the ground, because the ground is on
			# the segment's right; above 0 where it comes out.
			var facing := direction.cross(piece)
			if facing == 0.0:
				continue  # The line runs beside this piece.
			var offset := segments[index].from - pos
			var distance := offset.cross(piece) / facing
			var share := offset.cross(direction) / facing
			# A little over at both ends, so the line cannot slip between two pieces.
			if distance < LINE_START or distance > length or share < -LINE_START or share > 1.0 + LINE_START:
				continue
			if best.is_empty() or distance < best["distance"]:
				best = {"square": square, "index": index, "point": segments[index].closest_point(pos + direction * distance),
					"distance": distance}
				goes_in = facing < 0.0
		if not best.is_empty():
			# Coming out of the ground first means it has been in it all along.
			return best if goes_in else {}
		# On into whichever neighbour the line gets to first.
		var side := (Vector2(square) + Vector2(1.5 if direction.x > 0.0 else 0.5, 1.5 if direction.y > 0.0 else 0.5)) * cell_size
		var to_side := (side.x - pos.x) / direction.x if direction.x != 0.0 else INF
		var to_level := (side.y - pos.y) / direction.y if direction.y != 0.0 else INF
		if to_side < to_level:
			square.x += 1 if direction.x > 0.0 else -1
			travelled = to_side
		else:
			square.y += 1 if direction.y > 0.0 else -1
			travelled = to_level
	return {}


# Follows the outline from `place` (as nearest() returns one), forward or
# backward, to the first place where going on runs along `direction`, a unit
# vector. Returned as nearest() does, with "distance" along the outline. {} if
# there is none within `length` tiles.
static func where_it_runs(terrain: Terrain, place: Dictionary, direction: Vector2, length: float, forward: bool) -> Dictionary:
	var square: Vector2i = place["square"]
	var index: int = place["index"]
	var segment := segments_in(terrain, square)[index]
	var start: Vector2 = place["point"]
	var way := 0.0
	while way <= length:
		if segment.direction().dot(direction) * (1.0 if forward else -1.0) >= ALONG:
			return {"square": square, "index": index, "point": start, "distance": way}
		var end := segment.to if forward else segment.from
		way += start.distance_to(end)
		var next := next_segment(terrain, square, segment, forward)
		if next.is_empty():
			break
		square = next["square"]
		index = next["index"]
		segment = next["segment"]
		start = end
	return {}


# The square whose corners surround `pos`. Squares sit half a cell off the cell
# grid, because their corners are cell centres.
static func _square_at(terrain: Terrain, pos: Vector2) -> Vector2i:
	var n := terrain.cells_per_tile
	return Vector2i(floori(pos.x * n - 0.5), floori(pos.y * n - 0.5))


# Squares wholly outside the grid have four solid corners and so no outline, and
# those along its top have none either (_work_out). To the sides it can lie one
# square further out: a tunnel that comes out in a top corner of the map has that
# corner rounded off by the air above.
static func _square_can_have_outline(terrain: Terrain, square: Vector2i) -> bool:
	return square.x >= -2 and square.y >= 0 and square.x <= terrain.width and square.y < terrain.height


static func _corner_position(terrain: Terrain, square: Vector2i, corner: int) -> Vector2:
	return terrain.cell_centre(square + CORNER_STEP[corner])


# Where the outline crosses an edge, by linear interpolation of density. Always
# interpolated from the edge's left or top corner, whichever square is asking,
# so neighbouring squares get bit-identical points for the edge they share.
static func _crossing(terrain: Terrain, square: Vector2i, values: Array[float], edge: int) -> Vector2:
	var a := edge
	var b := (edge + 1) % 4
	# Top runs left to right already; bottom runs right to left, so swap it.
	# Right runs top to bottom already; left runs bottom to top, so swap it.
	if edge == Edge.BOTTOM or edge == Edge.LEFT:
		var swap := a
		a = b
		b = swap
	var start := _corner_position(terrain, square, a)
	var end := _corner_position(terrain, square, b)
	var t := (LEVEL - values[a]) / (values[b] - values[a])
	return start + (end - start) * t


# A segment between two crossings, pointed so `known` is on its right when
# `known_is_solid`, and on its left otherwise.
static func _pointed(p: Vector2, q: Vector2, p_edge: int, q_edge: int, known: Vector2, known_is_solid: bool) -> Segment:
	var d := q - p
	var right := Vector2(-d.y, d.x)
	var on_right := (known - (p + q) * 0.5).dot(right) > 0.0
	if on_right == known_is_solid:
		return Segment.new(p, q, p_edge, q_edge)
	return Segment.new(q, p, q_edge, p_edge)
