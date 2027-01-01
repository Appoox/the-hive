# sim/terrain.gd
# The nest's terrain grid: what each cell is made of, and how far it has been dug.
#
# Pure data plus queries (DESIGN.md §4). Positions are in tile units, as
# everywhere in the sim; each tile is cells_per_tile x cells_per_tile terrain
# cells, so digging and the outline ants crawl on are finer than a tile.
# Cell (x, y) covers the square from x/N to (x+1)/N and y/N to (y+1)/N in tile
# units, N being cells_per_tile. y grows downward, matching Godot's screen
# space so game/ only has to scale. Row 0 is the top of the nest map, and a
# cell's depth is its distance below that edge, in tiles.
class_name Terrain
extends RefCounted

# Named TileMaterial rather than Material, which is a Godot class.
enum TileMaterial {
	SOIL,        # Diggable.
	ROCK,        # Never diggable.
	OPEN,        # Air.
	SPOIL_PILE,  # Open, holding dug dirt that is waiting to be hauled away.
}

# A piece of ground that hangs free in the open, with nothing but air around it, is left there if it has at least so many cells. A pillar between two tunnels is as large as that.
const PILLAR := 64
# What WorldState leaves out: the outline, which Surface works out again as it is asked for, and what is
# only remembered so as not to look for it again.
const NOT_KEPT: Array[String] = ["outline", "outline_graph", "dug_areas", "_soil_asked", "_soil_changes", "_soil_found"]
# What a cell with clay in it has in `clay`: as much as a byte holds, so that a picture can be made of them as they are (game/).
const FULL := 255
# How far above the floor water has to stand to cover what lies there, in tiles.
const COVERED_FROM := 0.2
# The keys this class reads from the "terrain" section of data/tuning.json.
const TUNING_KEYS: Array[String] = ["cells_per_tile", "dig_time_base", "dig_depth_multiplier"]

# Terrain cells along one edge of a tile.
var cells_per_tile: int = 0
# The grid's size in cells, not tiles.
var width: int = 0
var height: int = 0

# Which cells have clay on them, FULL or 0, or nothing if there is no clay anywhere (Clay): a wall that is coated with it, or loose dirt that is
# clay. Goes up whenever that has changed. And from which row on the ground is clay, for every column of cells.
var clay := PackedByteArray()
var clay_changes := 0
var clay_from := PackedInt32Array()

# Seconds for a cell to dig through at depth 0, and how much each tile of
# depth adds.
# The water that has run into it, or null if there has never been any (Weather).
var water: Water
var _soaked := 0.0
var _softened := 1.0
var _soaks_down := 0.0
var _dig_time_base: float = 0.0
var _dig_depth_multiplier: float = 0.0

# One entry per cell, indexed y * width + x. Flat packed arrays keep the grid
# compact and give it one fixed iteration order, which determinism needs.
var _materials: PackedByteArray = PackedByteArray()
# Float64 to match GDScript's float, so progress is not rounded on every store.
var _dig_progress: PackedFloat64Array = PackedFloat64Array()

# The pieces of outline that Surface has worked out so far, by square. They are
# Surface's to keep and to drop; they are here because they hold for this terrain
# only. Looked up, never iterated: the order squares were asked for in must not
# matter.
var outline: Dictionary[Vector2i, Array] = {}
# How those pieces lie next to each other, once anybody has had to find a way along them
# (OutlineGraph), and what has been dug since that was last looked at, in cells.
var outline_graph: OutlineGraph
# How often loose dirt has closed a way or opened one.
var dirt_changes := 0
var dug_areas: Array[Rect2i] = []
# How many cells have been dug open so far. Whoever works something out from the
# terrain can tell by it whether that still holds.
var cells_opened := 0
# And how many of those were so close to the top that they may have opened the ground to
# the outside (Surface.openings).
var cells_opened_at_top := 0
# How many cells have been filled in again (fill_in).
var cells_closed := 0
# Where something has been dug since take_loose_pieces() was asked last, in cells. Nothing has if it is empty.
var _loosened := Rect2i()
# How many cells are open altogether.
var _open_cells := 0
# Whether each whole tile has any open cell in it, 1 or 0, indexed y * width_tiles()
# + x. For scent, which is kept by the tile (PheromoneField).
var open_tiles := PackedByteArray()
# What soil_within() was asked for last, as centre, radius and half height, what it found, and how much had
# changed by then.
var _soil_asked := Vector4.ZERO
var _soil_changes := -1
var _soil_found: Array[Vector2i] = []


# Builds a terrain from an already-parsed map and the "terrain" tuning section.
# sim/ never reads files (CLAUDE.md hard rule 1), so the caller does the
# FileAccess and JSON parsing. Returns null after push_error if either
# dictionary is malformed: a broken map should stop loudly, not half-load.
# The map is described in shapes; MapShapes turns it into cells.
static func from_dict(map: Dictionary, terrain_tuning: Dictionary) -> Terrain:
	if not _is_tuning_valid(terrain_tuning):
		return null
	var raster := MapShapes.rasterize(map, int(terrain_tuning["cells_per_tile"]))
	if raster.is_empty():
		return null  # MapShapes has already reported why.

	var terrain := Terrain.new()
	terrain.cells_per_tile = int(terrain_tuning["cells_per_tile"])
	terrain.width = raster["width"]
	terrain.height = raster["height"]
	terrain._materials = raster["materials"]
	terrain._dig_progress.resize(terrain.width * terrain.height)
	terrain._dig_progress.fill(0.0)
	terrain._set_dig_times(terrain_tuning)
	terrain.open_tiles.resize(terrain.width_tiles() * terrain.height_tiles())
	# Most of it is soil, and find() jumps over that.
	var i := terrain._materials.find(TileMaterial.OPEN)
	while i >= 0:
		terrain._open_cells += 1
		terrain.open_tiles[terrain._tile_index(Vector2i(i % terrain.width, floori(float(i) / terrain.width)))] = 1
		i = terrain._materials.find(TileMaterial.OPEN, i + 1)
	return terrain


# Takes new dig times while the terrain stands (World.retune). Digging already
# done keeps its share, because progress is stored as one. Refuses, after
# push_error and changing nothing, values that from_dict() would refuse, and a
# change of cells_per_tile: that is the grid itself, so it takes a new terrain.
# Returns whether the values were taken.
func retune(terrain_tuning: Dictionary) -> bool:
	if not _is_tuning_valid(terrain_tuning):
		return false
	if int(terrain_tuning["cells_per_tile"]) != cells_per_tile:
		push_error("Terrain: cells_per_tile cannot change while the terrain stands.")
		return false
	_set_dig_times(terrain_tuning)
	return true


# Whether the values this class reads are all there and in range. Reports what
# is not.
static func _is_tuning_valid(terrain_tuning: Dictionary) -> bool:
	for key in TUNING_KEYS:
		if not terrain_tuning.has(key):
			push_error("Terrain: tuning is missing \"%s\"." % key)
			return false
	var cells := float(terrain_tuning["cells_per_tile"])
	var dig_time_base := float(terrain_tuning["dig_time_base"])
	var dig_depth_multiplier := float(terrain_tuning["dig_depth_multiplier"])
	# JSON numbers arrive as floats, so a whole number is checked for rather
	# than an int type.
	if cells < 1.0 or cells != floorf(cells):
		push_error("Terrain: cells_per_tile must be a whole number of at least 1, got %s." % cells)
		return false
	# A zero base would divide by zero in apply_dig; a negative multiplier
	# would make deep soil faster to dig than shallow soil.
	if dig_time_base <= 0.0:
		push_error("Terrain: dig_time_base must be above 0, got %s." % dig_time_base)
		return false
	if dig_depth_multiplier < 0.0:
		push_error("Terrain: dig_depth_multiplier must not be negative, got %s." % dig_depth_multiplier)
		return false
	return true


func _set_dig_times(terrain_tuning: Dictionary) -> void:
	_dig_time_base = float(terrain_tuning["dig_time_base"])
	_dig_depth_multiplier = float(terrain_tuning["dig_depth_multiplier"])


# The cell containing a tile-space position. Floors, so a point exactly on the
# line between two cells belongs to the one with the larger index. Ants sit on
# surfaces, so movement must find their surface through Surface, not by this.
func cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x * cells_per_tile), floori(pos.y * cells_per_tile))


# The centre of a cell, in tiles.
func cell_centre(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) / float(cells_per_tile)


# The map's size in whole tiles.
func width_tiles() -> int:
	return floori(float(width) / cells_per_tile)


func height_tiles() -> int:
	return floori(float(height) / cells_per_tile)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


# Everything outside the grid is ROCK: solid and never diggable, so the map
# edge is a wall an ant can crawl along but never dig through or leave by. All but
# the top edge: that is where the ground ends, and above it is open air. A tunnel
# that gets there is open to the outside.
func material_at(cell: Vector2i) -> TileMaterial:
	if cell.y < 0:
		return TileMaterial.OPEN
	if not in_bounds(cell):
		return TileMaterial.ROCK
	return _materials[_index(cell)] as TileMaterial


# Solid cells are what ants cling to. SPOIL_PILE is not solid: spoil does not
# block movement (DESIGN.md §4.3).
func is_solid(cell: Vector2i) -> bool:
	var material := material_at(cell)
	return material == TileMaterial.SOIL or material == TileMaterial.ROCK


# The ground straight below a place in the open, to within a small part of a cell. It looks at the array itself, because this is asked hundreds of times a tick.
func ground_below(place: Vector2) -> Vector2:
	var x := floori(place.x * cells_per_tile)
	var row := maxi(floori(place.y * cells_per_tile), 0)
	if x >= 0 and x < width:
		var i := row * width + x
		var end := _materials.size()
		while i < end and _materials[i] >= TileMaterial.OPEN:
			i += width
		row = floori(float(i) / width)
	while floori(place.y * cells_per_tile) < row:
		place.y += 0.2 / cells_per_tile
	return place


func is_diggable(cell: Vector2i) -> bool:
	return material_at(cell) == TileMaterial.SOIL


# How solid the neighbourhood of a cell is: the fraction of the 3x3 block of
# cells around it that is solid, outside the grid as material_at() has it. This
# smoothed field, not the raw cells, is what Surface traces: averaging turns
# stair-steps into slopes. Its values are k/9, so never exactly one half.
func density_at(cell: Vector2i) -> float:
	var solid := 0
	if cell.x >= 1 and cell.y >= 1 and cell.x < width - 1 and cell.y < height - 1:
		# The whole block is on the grid, so it can be read straight from the array.
		# The outline of a whole nest takes several hundred thousand of these.
		for row in range(_index(cell) - width - 1, _index(cell) + width, width):
			for i in range(row, row + 3):
				if _materials[i] == TileMaterial.SOIL or _materials[i] == TileMaterial.ROCK:
					solid += 1
		return solid / 9.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if is_solid(cell + Vector2i(dx, dy)):
				solid += 1
	return solid / 9.0


# How far a cell has been dug, from 0.0 to 1.0. A cell at 1.0 is still SOIL only
# while it waits for the rest of its bite (apply_bite); once open it is another
# material, and this reads 0.0 for every material but SOIL.
func dig_progress_at(cell: Vector2i) -> float:
	if not in_bounds(cell):
		return 0.0
	return _dig_progress[_index(cell)]


# How much of the ground is open, in square tiles: chambers, tunnels and whatever has been
# dug since.
func open_area() -> float:
	return float(_open_cells) / (cells_per_tile * cells_per_tile)


# All the open cells that hang together with the one at this point, by their places in the grid,
# or none if it is not open. It goes to every one of them, so it is for once in a while.
func hollow_around(point: Vector2) -> PackedInt32Array:
	var found := PackedInt32Array()
	var first := cell_at(point)
	if is_solid(first) or not in_bounds(first):
		return found
	var is_found := PackedByteArray()
	is_found.resize(width * height)
	found.append(_index(first))
	is_found[found[0]] = 1
	var next := 0
	while next < found.size():
		var cell := Vector2i(found[next] % width, floori(float(found[next]) / width))
		next += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if in_bounds(cell + step) and is_found[_index(cell + step)] == 0 and not is_solid(cell + step):
				found.append(_index(cell + step))
				is_found[_index(cell + step)] = 1
	return found


# How far below the top of the map a cell is, in tiles.
func depth_of(cell: Vector2i) -> float:
	return float(cell.y) / cells_per_tile


# Seconds to dig through one cell at this depth. Deeper soil is denser, so
# there is no hard floor; digging just becomes uneconomic (DESIGN.md §4.2).
func dig_time_at(cell: Vector2i) -> float:
	var seconds := _dig_time_base * (1.0 + depth_of(cell) * _dig_depth_multiplier)
	if _soaked <= 0.0:
		return seconds
	return seconds * lerpf(1.0, _softened, _soaked * clampf(1.0 - depth_of(cell) / _soaks_down, 0.0, 1.0))


# Rain has soaked into the ground so far, from 0 to 1. At the top, soil that is soaked takes only `softened` of
# the time to dig through, and that gets less and less from there down to so many tiles.
func soak(share: float, softened: float, down_to: float) -> void:
	_soaked = share if down_to > 0.0 else 0.0
	_softened = softened
	_soaks_down = down_to


# Whether there is water in this cell.
func is_wet(cell: Vector2i) -> bool:
	return water != null and water.count > 0 and in_bounds(cell) and water.cells[_index(cell)] != 0


# Whether whatever lies on the floor at this place, in tiles, is under water.
func is_under_water(place: Vector2) -> bool:
	return is_wet(cell_at(place - Vector2(0.0, COVERED_FROM)))


# Adds `seconds` of digging to a cell. Returns true only on the call that
# finishes it: the cell then becomes SPOIL_PILE, because every dug cell leaves
# spoil (DESIGN.md §4.2), and its progress resets. Anything that is not SOIL
# ignores digging and returns false, as does a non-positive `seconds`.
func apply_dig(cell: Vector2i, seconds: float) -> bool:
	if seconds <= 0.0 or not is_diggable(cell):
		return false
	if not _add_progress(cell, seconds):
		return false
	_open(cell)
	return true


# The cells a round bite digs: every diggable one whose centre lies within
# `radius` tiles of `centre`, in row-major order. None means nothing there gives
# way: it is all rock, or already open. A flat bite goes only half_height up and down.
func soil_within(centre: Vector2, radius: float, half_height := INF) -> Array[Vector2i]:
	# Whoever digs asks for the same bite several times on every tick. As long as no soil has gone or come
	# the answer is the same.
	var asked := Vector4(centre.x, centre.y, radius, half_height)
	if asked == _soil_asked and changes() == _soil_changes:
		return _soil_found.duplicate()
	var cells: Array[Vector2i] = []
	var reach := Vector2(radius, minf(radius, half_height))
	var low := cell_at(centre - reach)
	var high := cell_at(centre + reach)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			var place := cell_centre(cell)
			if place.distance_to(centre) <= radius and absf(place.y - centre.y) <= half_height and is_diggable(cell):
				cells.append(cell)
	_soil_asked = asked
	_soil_changes = changes()
	_soil_found = cells
	return cells.duplicate()


# A round bite: adds `seconds` of digging to every cell whose centre lies
# within `radius` tiles of `centre`. The cells dig in parallel, so a bite takes
# about one cell's dig time. Returns the cells this call finished, in row-major
# order, so the caller knows what changed.
#
# The bite opens whole, on the call that finishes its last cell; until then this
# returns none, and cells done sooner wait at full progress. They are not all
# done at once, because deeper cells take longer and some may have been part-dug
# before. If each opened by itself, the digging ant (Movement._dig) would sink
# into a half-open bite: digging sideways or up, it came out facing another way,
# or on the far side of ground it had not dug.
func apply_bite(centre: Vector2, radius: float, seconds: float, half_height := INF) -> Array[Vector2i]:
	if seconds <= 0.0:
		return []
	var bite := soil_within(centre, radius, half_height)
	var all_done := true
	for cell in bite:
		if not _add_progress(cell, seconds):
			all_done = false
	if not all_done:
		return []
	for cell in bite:
		_open(cell)
	if outline_graph != null and not bite.is_empty():
		dug_areas.append(_area_of(bite))
	return bite


# Takes off what is left standing between two bites of this size, so that the wall runs straight from the one to the other instead of in scallops. Returns the
# cells that this has opened. It is so little that it is done along with the bite.
func smooth_between(from: Vector2, to: Vector2, radius: float) -> Array[Vector2i]:
	var ridges: Array[Vector2i] = []
	var reach := Vector2.ONE * radius
	var low := cell_at(from.min(to) - reach)
	var high := cell_at(from.max(to) + reach)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			var place := cell_centre(cell)
			if place.distance_to(Geometry2D.get_closest_point_to_segment(place, from, to)) <= radius and is_diggable(cell):
				ridges.append(cell)
	for cell in ridges:
		_open(cell)
	if outline_graph != null and not ridges.is_empty():
		dug_areas.append(_area_of(ridges))
	return ridges


# How often anything has been dug or filled in, in cells. Whoever works something out from
# the terrain can tell by it whether that still holds.
func changes() -> int:
	return cells_opened + cells_closed + dirt_changes


# Which tiles air from outside gets to, and which way: [tiles, from]. The tiles are in the order in which it gets there, as
# places in open_tiles, and `from` has the one that it comes from for each, or -1 at the top of the ground. It goes from
# cell to cell, so a tunnel that has been closed really keeps it out.
func tiles_with_air() -> Array[PackedInt32Array]:
	var tiles := PackedInt32Array()
	var from := PackedInt32Array()
	var is_reached := PackedByteArray()
	is_reached.resize(open_tiles.size())
	var is_seen := PackedByteArray()
	is_seen.resize(_materials.size())
	var cells := PackedInt32Array()
	var across := width_tiles()
	for x in range(width):
		if is_solid(Vector2i(x, 0)):
			continue
		is_seen[x] = 1
		cells.append(x)
		var tile := floori(x / float(cells_per_tile))
		if is_reached[tile] == 0:
			is_reached[tile] = 1
			tiles.append(tile)
			from.append(-1)
	var next := 0
	while next < cells.size():
		var cell := cells[next]
		next += 1
		var x := cell % width
		var here := floori(cell / float(width * cells_per_tile)) * across + floori(x / float(cells_per_tile))
		for other: int in [cell - width, cell + width, cell - 1 if x > 0 else -1, cell + 1 if x < width - 1 else -1]:
			if other < 0 or other >= _materials.size() or is_seen[other] == 1 or _materials[other] == TileMaterial.SOIL or _materials[other] == TileMaterial.ROCK:
				continue
			is_seen[other] = 1
			cells.append(other)
			var tile := floori(other / float(width * cells_per_tile)) * across + floori((other % width) / float(cells_per_tile))
			if is_reached[tile] == 0:
				is_reached[tile] = 1
				tiles.append(tile)
				from.append(here)
	return [tiles, from]


# Which cells one can get to from a place through the open, as 1 or 0 for each, by their places in the grid. None if the place is in the ground. Unlike the tiles below it tells two tunnels apart that have only a
# thin wall between them. If other cells are given it is as if those were solid.
func cells_joined_to(place: Vector2, solid := PackedByteArray()) -> PackedByteArray:
	var is_reached := PackedByteArray()
	is_reached.resize(_materials.size())
	var start := cell_in_open(place)
	if start.y < 0:
		return is_reached
	var cells := PackedInt32Array([_index(start)])
	is_reached[cells[0]] = 1
	var next := 0
	while next < cells.size():
		var cell := cells[next]
		next += 1
		var x := cell % width
		for other: int in [cell - width, cell + width, cell - 1 if x > 0 else -1, cell + 1 if x < width - 1 else -1]:
			if other < 0 or other >= _materials.size() or is_reached[other] == 1 or _materials[other] == TileMaterial.SOIL or _materials[other] == TileMaterial.ROCK \
					or (not solid.is_empty() and solid[other] == 1):
				continue
			is_reached[other] = 1
			cells.append(other)
	return is_reached


# These cells as cells_joined_to has them: 1 for each of them, by their places in the grid.
func marked(rows: Array[Array]) -> PackedByteArray:
	var marks := PackedByteArray()
	marks.resize(_materials.size())
	for row in rows:
		for cell: Vector2i in row:
			marks[_index(cell)] = 1
	return marks


# Whether a place is among these cells (cells_joined_to).
func is_among(cells: PackedByteArray, place: Vector2) -> bool:
	var cell := cell_in_open(place)
	return cell.y >= 0 and cells[_index(cell)] == 1


# The cell at a place, or the first open one above it: a place on a floor may lie just in the ground. (-1, -1) if there is none within a tile. Whatever sticks out at the top is still in the hole there.
func cell_in_open(place: Vector2) -> Vector2i:
	var cell := cell_at(place.max(Vector2(0.0, 0.0)))
	for i in range(cells_per_tile + 1):
		if in_bounds(cell) and not is_solid(cell):
			return cell
		cell.y -= 1
	return Vector2i(-1, -1)


# Which tiles one can get to from a place through the open, as 1 or 0 for each, in the order of open_tiles. None if the
# place is in the ground. If a radius is given it is as if everything so close to `closed_at` were solid.
func tiles_joined_to(place: Vector2, closed_at := Vector2.INF, closed_radius := 0.0) -> PackedByteArray:
	var is_reached := PackedByteArray()
	is_reached.resize(open_tiles.size())
	var is_seen := PackedByteArray()
	is_seen.resize(_materials.size())
	var middle := closed_at * cells_per_tile
	var too_close := pow(closed_radius * cells_per_tile, 2.0)
	var start := cell_at(place)
	# A place on a floor may lie just in the ground.
	for i in range(cells_per_tile):
		if not is_solid(start):
			break
		start.y -= 1
	if is_solid(start):
		return is_reached
	var cells := PackedInt32Array([start.y * width + start.x])
	is_seen[cells[0]] = 1
	var across := width_tiles()
	var next := 0
	while next < cells.size():
		var cell := cells[next]
		next += 1
		var x := cell % width
		var y := floori(cell / float(width))
		is_reached[floori(y / float(cells_per_tile)) * across + floori(x / float(cells_per_tile))] = 1
		for other: int in [cell - width, cell + width, cell - 1 if x > 0 else -1, cell + 1 if x < width - 1 else -1]:
			if other < 0 or other >= _materials.size() or is_seen[other] == 1 or _materials[other] == TileMaterial.SOIL or _materials[other] == TileMaterial.ROCK:
				continue
			if closed_radius > 0.0 and Vector2(other % width + 0.5, floori(other / float(width)) + 0.5).distance_squared_to(middle) <= too_close:
				continue
			is_seen[other] = 1
			cells.append(other)
	return is_reached


# Fills every open cell with soil whose centre lies within `radius` tiles of `centre`, for a
# tunnel that is closed. Returns those cells, in row-major order.
func fill_in(centre: Vector2, radius: float) -> Array[Vector2i]:
	return _fill(centre, radius, func(from_centre: Vector2) -> bool: return from_centre.length() <= radius)


# The same right across a wide tunnel that goes this way: `thickness` tiles to both sides along it,
# and `reach` tiles to both sides across.
func fill_across(centre: Vector2, way: Vector2, thickness: float, reach: float) -> Array[Vector2i]:
	return _fill(centre, maxf(thickness, reach) * 1.5, func(from_centre: Vector2) -> bool:
		return absf(from_centre.dot(way)) <= thickness and absf(from_centre.cross(way)) <= reach)


# Fills every open cell below a floor with soil, between these two places from left to right and no more than so far down, so that the floor is level there.
func level(floor_y: float, ends: Vector2, down_to: float) -> void:
	_fill(Vector2((ends.x + ends.y) / 2.0, floor_y), maxf(ends.y - ends.x, down_to), func(from_centre: Vector2) -> bool:
		return from_centre.y > 0.0 and from_centre.y <= down_to and absf(from_centre.x) <= (ends.y - ends.x) / 2.0)


func _fill(centre: Vector2, radius: float, is_in_it: Callable) -> Array[Vector2i]:
	var filled := open_cells_in(centre, radius, is_in_it)
	fill_cells(filled)
	return filled


# The cells that are not solid within `radius` tiles of `centre` to every side, and for which this is so of the way from the centre to them. In row-major order.
func open_cells_in(centre: Vector2, radius: float, is_in_it: Callable) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var low := cell_at(centre - Vector2(radius, radius))
	var high := cell_at(centre + Vector2(radius, radius))
	for y in range(maxi(low.y, 0), mini(high.y, height - 1) + 1):
		for x in range(maxi(low.x, 0), mini(high.x, width - 1) + 1):
			var cell := Vector2i(x, y)
			if not is_solid(cell) and is_in_it.call(cell_centre(cell) - centre):
				found.append(cell)
	return found


# Fills these cells with soil. None of them may be solid.
func fill_cells(filled: Array[Vector2i]) -> void:
	for cell in filled:
		_materials[_index(cell)] = TileMaterial.SOIL
		_dig_progress[_index(cell)] = 0.0
		_open_cells -= 1
		cells_closed += 1
		Surface.forget_around(self, cell)
	for cell in filled:
		open_tiles[_tile_index(cell)] = 1 if _has_open_cell(_tile_index(cell)) else 0
	if outline_graph != null and not filled.is_empty():
		dug_areas.append(_area_of(filled))


# Whether there is any open cell in a tile, given as its place in open_tiles.
func _has_open_cell(tile: int) -> bool:
	var corner := Vector2i(tile % width_tiles(), floori(float(tile) / width_tiles())) * cells_per_tile
	for y in range(corner.y, corner.y + cells_per_tile):
		for x in range(corner.x, corner.x + cells_per_tile):
			if not is_solid(Vector2i(x, y)):
				return true
	return false


# The smallest rectangle that all these cells are in.
static func _area_of(cells: Array[Vector2i]) -> Rect2i:
	var area := Rect2i(cells[0], Vector2i.ONE)
	for cell in cells:
		area = area.merge(Rect2i(cell, Vector2i.ONE))
	return area


# How large the map is, in tiles.
func size_in_tiles() -> Vector2:
	return Vector2(width_tiles(), height_tiles())


# Opens the ground around `centre` at once and leaves no loose dirt in it, as nobody can who
# digs. For tests and measurements. Returns how many cells that has opened.
func hollow_out(centre: Vector2, radius: float) -> int:
	var opened := apply_bite(centre, radius, INF)
	clear_spoil(opened)
	return opened.size()


# All cells with loose dirt in them, from the top down.
func spoil_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var i := _materials.find(TileMaterial.SPOIL_PILE)
	while i >= 0:
		cells.append(Vector2i(i % width, floori(i / float(width))))
		i = _materials.find(TileMaterial.SPOIL_PILE, i + 1)
	return cells


# Clears these cells of spoil: somebody has carried it away. The ground stays as it is, but
# where the dirt was in the way there is a way again (OutlineGraph).
func clear_spoil(cells: Array[Vector2i]) -> void:
	for cell in cells:
		if material_at(cell) == TileMaterial.SPOIL_PILE:
			_materials[_index(cell)] = TileMaterial.OPEN
			_set_clay(_index(cell), 0)
	_look_for_dirt(cells)


# Puts loose dirt down: into as many open cells as this, those that are nearest to a place.
# Returns them. There may be fewer, if so many do not hang together there.
func put_spoil(place: Vector2, count: int) -> Array[Vector2i]:
	var filled: Array[Vector2i] = []
	var first := cell_at(place)
	if is_solid(first):
		return filled
	# From there outward, ring by ring, through what is open.
	var waiting: Array[Vector2i] = [first]
	var is_seen := {first: true}
	var next := 0
	while next < waiting.size() and filled.size() < count:
		var cell := waiting[next]
		next += 1
		# The first may be in the open air above the ground, where nothing stays. (Until v0.14 that made a hole in the lowest row instead.)
		if in_bounds(cell) and material_at(cell) == TileMaterial.OPEN:
			_materials[_index(cell)] = TileMaterial.SPOIL_PILE
			filled.append(cell)
		for step: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			if in_bounds(cell + step) and not is_seen.has(cell + step) and not is_solid(cell + step):
				is_seen[cell + step] = true
				waiting.append(cell + step)
	_look_for_dirt(filled)
	return filled


func _look_for_dirt(cells: Array[Vector2i]) -> void:
	if outline_graph != null and not cells.is_empty() and outline_graph.look_for_dirt(self, _area_of(cells)):
		dirt_changes += 1


# What every cell is made of, indexed y * width + x, for whoever has to look at very many of them on every tick (Water). It is the grid itself and no copy, so
# nobody may write to it.
func materials() -> PackedByteArray:
	return _materials


# A copy of every cell's material, indexed y * width + x, for presentation to
# draw from without reaching into the sim's arrays.
func materials_snapshot() -> PackedByteArray:
	return _materials.duplicate()


# The same for every cell's dig progress (dig_progress_at).
func dig_progress_snapshot() -> PackedFloat64Array:
	return _dig_progress.duplicate()


# A terrain of the same size, made of these materials: this one as it was when they were noted
# (Chronicle). It is only for showing.
func as_it_was(made_of: PackedByteArray) -> Terrain:
	var past := Terrain.new()
	past.cells_per_tile = cells_per_tile
	past.width = width
	past.height = height
	past._materials = made_of.duplicate()
	past._dig_progress.resize(width * height)
	return past


# Opens cells in such a terrain, given by their places in the grid.
func show_open(places: PackedInt32Array) -> void:
	for place in places:
		_materials[place] = TileMaterial.OPEN


# Digs a SOIL cell for `seconds`, up to a progress of 1.0. Returns whether it
# is fully dug. It stays SOIL; opening it is the caller's decision.
func _add_progress(cell: Vector2i, seconds: float) -> bool:
	var i := _index(cell)
	_dig_progress[i] = minf(_dig_progress[i] + seconds / dig_time_at(cell), 1.0)
	return _dig_progress[i] >= 1.0


# Turns a dug-through cell into spoil and clears its progress.
func _open(cell: Vector2i) -> void:
	var i := _index(cell)
	_materials[i] = TileMaterial.SPOIL_PILE
	_set_clay(i, FULL if not clay_from.is_empty() and cell.y >= clay_from[cell.x] else 0)
	_dig_progress[i] = 0.0
	open_tiles[_tile_index(cell)] = 1
	cells_opened += 1
	_open_cells += 1
	_loosened = _loosened.merge(Rect2i(cell, Vector2i.ONE)) if _loosened.has_area() else Rect2i(cell, Vector2i.ONE)
	if cell.y <= 1:
		cells_opened_at_top += 1
	Surface.forget_around(self, cell)


# Small pieces of ground that hang free since something has been dug beside them. They cannot stay up there, so they are open from now on. Returns the cells of
# each, for whoever puts the loose dirt somewhere (NestSim).
func take_loose_pieces() -> Array[Array]:
	var pieces: Array[Array] = []
	if not _loosened.has_area():
		return pieces
	var area := _loosened.grow(1).intersection(Rect2i(0, 0, width, height))
	_loosened = Rect2i()
	# What has been looked at already: part of the ground at large.
	var is_firm := {}
	for y in range(area.position.y, area.end.y - 1):
		for x in range(area.position.x, area.end.x):
			# Whatever hangs free has something open right below its lowest cell.
			var i := y * width + x
			if _materials[i] != TileMaterial.SOIL or _materials[i + width] < TileMaterial.OPEN or is_firm.has(i):
				continue
			var piece: Array[Vector2i] = [Vector2i(x, y)]
			var is_seen := {i: true}
			var next := 0
			var is_loose := true
			while is_loose and next < piece.size():
				var cell := piece[next]
				next += 1
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var other := cell + step
					if not is_solid(other):
						continue
					var place := _index(other)
					if other.y < 0 or not in_bounds(other) or _materials[place] == TileMaterial.ROCK or is_firm.has(place) or piece.size() >= PILLAR:
						is_loose = false
						break
					if not is_seen.has(place):
						is_seen[place] = true
						piece.append(other)
			if not is_loose:
				is_firm.merge(is_seen)
				continue
			for cell in piece:
				_open(cell)
			clear_spoil(piece)
			if outline_graph != null:
				dug_areas.append(_area_of(piece))
			pieces.append(piece)
	_loosened = Rect2i()
	return pieces


# --- Clay (sim/clay.gd) -------------------------------------------------------------------------

# How many of these cells are full of loose clay.
func count_clay(cells: Array[Vector2i]) -> int:
	var count := 0
	if not clay.is_empty():
		for cell in cells:
			if clay[_index(cell)] == FULL:
				count += 1
	return count


# The first so many of these cells of loose dirt are clay.
func mark_clay(cells: Array[Vector2i], count: int) -> void:
	for cell in cells.slice(0, count):
		_set_clay(_index(cell), FULL)


# The cells of soil beside something open that have no clay on them yet, no further from this place than `reach` tiles: the nearest so many.
func bare_wall_near(place: Vector2, reach: float, most: int) -> Array[Vector2i]:
	var near: Array[Vector3] = []
	var low := cell_at(place - Vector2(reach, reach))
	var high := cell_at(place + Vector2(reach, reach))
	for y in range(maxi(low.y, 0), mini(high.y, height - 1) + 1):
		for x in range(maxi(low.x, 0), mini(high.x, width - 1) + 1):
			if clay[y * width + x] == 0 and is_wall(Vector2i(x, y)):
				var distance := cell_centre(Vector2i(x, y)).distance_squared_to(place)
				if distance <= reach * reach:
					near.append(Vector3(distance, x, y))
	# By distance, and those that are equally near in one order.
	near.sort()
	var cells: Array[Vector2i] = []
	for one in near.slice(0, most):
		cells.append(Vector2i(int(one.y), int(one.z)))
	return cells


# Whether this cell is soil that has something open beside it, above it or below it.
func is_wall(cell: Vector2i) -> bool:
	return is_diggable(cell) and not (is_solid(cell + Vector2i.LEFT) and is_solid(cell + Vector2i.RIGHT) and is_solid(cell + Vector2i.UP) and is_solid(cell + Vector2i.DOWN))


# These cells have clay on them now.
func coat(cells: Array[Vector2i]) -> void:
	for cell in cells:
		_set_clay(_index(cell), FULL)


# How much of the walls in a part of the ground, in tiles, is coated, as a share. 0 if there are none.
func coated_share(area: Rect2) -> float:
	var walls := 0
	var coated := 0
	for cell in _walls_in(area):
		walls += 1
		coated += 1 if clay[_index(cell)] == FULL else 0
	return coated / float(walls) if walls > 0 else 0.0


# The clay on all walls in there is gone.
func uncoat(area: Rect2) -> void:
	for cell in _walls_in(area):
		_set_clay(_index(cell), 0)


func _walls_in(area: Rect2) -> Array[Vector2i]:
	var walls: Array[Vector2i] = []
	if clay.is_empty():
		return walls
	var low := cell_at(area.position)
	var high := cell_at(area.end)
	for y in range(maxi(low.y, 0), mini(high.y, height - 1) + 1):
		for x in range(maxi(low.x, 0), mini(high.x, width - 1) + 1):
			if is_wall(Vector2i(x, y)):
				walls.append(Vector2i(x, y))
	return walls


func _set_clay(i: int, value: int) -> void:
	if not clay.is_empty() and clay[i] != value:
		clay[i] = value
		clay_changes += 1


func _index(cell: Vector2i) -> int:
	return cell.y * width + cell.x


# Where in open_tiles the tile is that this cell is part of.
func _tile_index(cell: Vector2i) -> int:
	return floori(float(cell.y) / cells_per_tile) * width_tiles() + floori(float(cell.x) / cells_per_tile)
