# sim/water.gd
# Water that has run into the nest (DESIGN.md §10.5). It fills the ground's own cells, one by one: each runs down
# and along the floors to the lowest place that it can get to, and stays there. So it collects in the deepest
# chambers that lie on its way, fills them from the bottom up, and flows over into the next when they are full.
# Then it seeps away again. A tunnel that is closed holds it up, and one that is dug below it lets it out.
class_name Water
extends RefCounted

# So many cells find their way in one tick at most. What is left waits for the next.
const MOST_A_TICK := 80
# How often water that runs down can fall anew, until it stays where it is.
const MOST_FALLS := 64
const NOWHERE := Vector2i(-1, -1)
# What stands for a full cell: as much as a byte holds, so that a picture can be made of them as they are (game/).
const FULL := 255

# Which cells of the ground are full of water, FULL or 0, as Terrain counts them, and how many are.
var cells := PackedByteArray()
var count := 0
# Goes up whenever anything has changed, so that whoever draws it can tell.
var changes := 0
# How it runs down from each entrance, by the entrance's ID: from corner to corner, in tiles. Empty if nothing
# has come in there lately. And how much does so now, in cells a second.
var runs: Array[PackedVector2Array] = []
var flows := PackedFloat32Array()

# The ground that it is in, for as long as it is at work. The ground has the water, and if the water had the
# ground as well, neither would ever be let go of.
var _terrain: Terrain
# The places of the full cells. Some that are empty again may still be among them.
var _full := PackedInt32Array()
# Parts of a cell that have come in at each entrance, and where the last of its falls began, so that the next cell
# need not come all the way.
var _due := PackedFloat64Array()
var _falls_from: Array[Vector2i] = []
# How far the level has sunk since the last row of cells went, in cells.
var _sunk := 0.0
# How often the ground had changed when the water had come to rest, and whether some of it is still moving.
var _at_rest_for := -1
var _is_moving := false
# Where the last thing that ran down began its last fall.
var _last_fall := NOWHERE


# For a ground with so many cells.
func _init(cell_count := 0) -> void:
	cells.resize(cell_count)


# So much more comes in at this entrance, in square tiles.
func run_in(terrain: Terrain, entrance: Entrance, area: float) -> void:
	_terrain = terrain
	_run_in(entrance, area)
	_terrain = null


# One tick of `dt` seconds: it finds its way where something has been dug, and sinks by so many tiles a minute.
func update(terrain: Terrain, seeps: float, dt: float) -> void:
	if count == 0:
		return
	_terrain = terrain
	_come_to_rest()
	_sunk += seeps / 60.0 * dt * terrain.cells_per_tile
	if _sunk >= 1.0:
		_sunk -= 1.0
		_sink()
	_terrain = null


func _run_in(entrance: Entrance, area: float) -> void:
	while _due.size() <= entrance.id:
		_due.append(0.0)
		flows.append(0.0)
		_falls_from.append(NOWHERE)
		runs.append(PackedVector2Array())
	flows[entrance.id] = lerpf(flows[entrance.id], 0.0, 0.1)
	if area <= 0.0:
		if flows[entrance.id] < 0.05 and not runs[entrance.id].is_empty():
			runs[entrance.id] = PackedVector2Array()
			flows[entrance.id] = 0.0
			changes += 1
		return
	_due[entrance.id] += area * _terrain.cells_per_tile * _terrain.cells_per_tile
	var let_in := 0
	while _due[entrance.id] >= 1.0 and let_in < MOST_A_TICK:
		_due[entrance.id] -= 1.0
		let_in += 1
		if not _let_in(entrance):
			_due[entrance.id] = 0.0
			let_in = 0
			break
	flows[entrance.id] = lerpf(flows[entrance.id], let_in * 20.0, 0.1)


# --- Running down -------------------------------------------------------------------------------

# One cell comes in at an entrance. Returns whether there was room for it.
func _let_in(entrance: Entrance) -> bool:
	var from := _falls_from[entrance.id]
	var cell := NOWHERE
	if from != NOWHERE and _is_free(from.x, from.y):
		cell = _run_down(from)
	if cell == NOWHERE or cell == from:
		var top := _top_of(entrance)
		if top == NOWHERE:
			return false
		var run := PackedVector2Array()
		cell = _run_down(top, run)
		if cell == NOWHERE:
			return false
		runs[entrance.id] = run
		_falls_from[entrance.id] = _last_fall
	_fill(cell)
	return true


# Where a cell of water from here comes to lie. `corners` takes its way there, in tiles.
func _run_down(from: Vector2i, corners := PackedVector2Array()) -> Vector2i:
	var x := from.x
	var y := from.y
	if not _is_free(x, y):
		return NOWHERE
	corners.append(_terrain.cell_centre(from))
	for i in range(MOST_FALLS):
		var top := Vector2i(x, y)
		while _is_free(x, y + 1):
			y += 1
		if y > top.y:
			_last_fall = top
			corners.append(_terrain.cell_centre(Vector2i(x, y)))
		elif i == 0:
			_last_fall = top
		var over := _edge_beside(x, y)
		if over < 0:
			break
		x = over
		corners.append(_terrain.cell_centre(Vector2i(x, y)))
	return Vector2i(x, y)


# Along the floor from here to both sides: where it goes further down first. -1 if it does not.
func _edge_beside(x: int, y: int) -> int:
	var to_left := true
	var to_right := true
	var out := 1
	while to_left or to_right:
		to_left = to_left and _is_free(x - out, y)
		if to_left and _is_free(x - out, y + 1):
			return x - out
		to_right = to_right and _is_free(x + out, y)
		if to_right and _is_free(x + out, y + 1):
			return x + out
		out += 1
	return -1


# The open cell at the top of the ground where water comes in at this entrance.
func _top_of(entrance: Entrance) -> Vector2i:
	var middle := _terrain.cell_at(Vector2(entrance.x, 0.0)).x
	for off in range(ceili((entrance.radius + 0.5) * _terrain.cells_per_tile)):
		for x: int in [middle + off, middle - off]:
			if _is_free(x, 0):
				return Vector2i(x, 0)
	return NOWHERE


# Whether water can get in here: it is open, or there is only loose dirt, and no water yet.
func _is_free(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _terrain.width or y >= _terrain.height:
		return false
	return cells[y * _terrain.width + x] == 0 and not _terrain.is_solid(Vector2i(x, y))


func _fill(cell: Vector2i) -> void:
	var i := cell.y * _terrain.width + cell.x
	cells[i] = FULL
	_full.append(i)
	count += 1
	changes += 1


func _empty(i: int) -> void:
	cells[i] = 0
	count -= 1
	changes += 1


# --- When the ground around it changes ----------------------------------------------------------

# Whatever has nothing under it any more falls, and whatever has room beside it further down flows there.
func _come_to_rest() -> void:
	if not _is_moving and _terrain.changes() == _at_rest_for:
		return
	var width := _terrain.width
	var moved := 0
	for k in range(_full.size()):
		var i := _full[k]
		if cells[i] == 0:
			continue
		var x := i % width
		var y := floori(float(i) / width)
		if _terrain.is_solid(Vector2i(x, y)):
			_empty(i)  # A tunnel has been closed here.
			continue
		var goal := NOWHERE
		var from := i
		if _is_free(x, y + 1):
			goal = _run_down(Vector2i(x, y + 1))
		else:
			for side: int in [-1, 1]:
				if _is_free(x + side, y):
					# The top of what stands above here goes, as far as that is any higher than where it gets to.
					while from >= width and cells[from - width] != 0:
						from -= width
					goal = _run_down(Vector2i(x + side, y))
					if goal.y > floori(float(from) / width):
						break
					goal = NOWHERE
					from = i
		if goal != NOWHERE:
			_empty(from)
			_fill(goal)
			moved += 1
			if moved >= MOST_A_TICK:
				break
	_is_moving = moved > 0
	if not _is_moving:
		_at_rest_for = _terrain.changes()
	_tidy()


# The top row of all of it goes.
func _sink() -> void:
	var tops := PackedInt32Array()
	for i in _full:
		if cells[i] != 0 and (i < _terrain.width or cells[i - _terrain.width] == 0):
			tops.append(i)
	for i in tops:
		if cells[i] != 0:
			_empty(i)
	_tidy()


# Forgets the places that are empty by now, and those that are in there twice.
func _tidy() -> void:
	if _full.size() == count:
		return
	var left := PackedInt32Array()
	var is_in := {}
	for i in _full:
		if cells[i] != 0 and not is_in.has(i):
			is_in[i] = true
			left.append(i)
	_full = left
