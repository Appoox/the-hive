# sim/water.gd
# Water that has run into the nest (DESIGN.md §10.5). It fills the ground's own cells, and each of them is full or empty. But it really moves: what has nothing
# under it falls, faster and faster, and all that stands above comes down along with it. Where it lands it runs out at the foot and spreads along the floor, over
# the next edge and further down. So it collects in the deepest chambers that lie on its way, fills them from the bottom up, and stands equally high in two shafts
# that meet below. Then it seeps away again. A tunnel that is closed holds it up, and one that is dug below it lets it out.
#
# (Until v0.14 each cell was put where it would come to lie at once. When a closed shaft was opened the water above it hung in the air for a moment and was gone.)
#
# Only what moves takes time to work out: the cells in `_moving`. Whatever comes to rest is left alone until something changes beside it.
class_name Water
extends RefCounted

# What WorldState leaves out: it is only there for whoever draws the last tick.
const NOT_KEPT: Array[String] = ["moves", "_is_told", "_is_listed"]
# So many cells come in at an entrance in one tick at most. What is left waits for the next.
const MOST_A_TICK := 80
# How often the way that it takes can go down anew, for drawing how it runs in, and once in so many ticks that is worked out.
const MOST_FALLS := 64
const LOOKS_FOR_RUN := 10
const NOWHERE := Vector2i(-1, -1)
# What stands for a full cell: as much as a byte holds, so that a picture can be made of them as they are (game/).
const FULL := 255
# How fast it falls, in cells a tick: at first, and at most. It gets faster by one each tick.
const FALLS_AT_FIRST := 2
const FALLS_AT_MOST := 7
# No more cells than this move in one tick. If more could they take turns, so that a flood never holds everything up.
const MOST_AT_ONCE := 160
# How many cells it runs along the ground in a tick. After a fall it does so for as many ticks as it was fast. At the foot of water that is as high as this, in
# cells, it runs out one cell further each.
const RUNS := 3
const RUNS_FURTHER_FOR := 6
# How far it goes for an edge where it can run further down, in cells. On top of other water it goes on looking, but it sets out no more than so often.
const LOOKS := 40
const TURNS := 3
# Once in so many ticks it is looked at whether water that hangs together stands higher in one place than in another, by more than this, in cells. Then so much
# comes up there, in cells.
const LEVELS_EVERY := 4
const LEVEL_WITHIN := 1
const LEVELS_AT_ONCE := 24
# After so many ticks it is taken to be at rest in any case (let_rest).
const RESTS_WITHIN := 2000
# How one that moves is noted: its place in the grid, and in the bits below that how fast it is, which way it runs, and how often it has turned round.
const PLACE_FROM := 8
const SPEED_FROM := 4
const TO_THE_RIGHT := 8
const TURNED := 7
const MOST_SPEED := 15

# Which cells of the ground are full of water, FULL or 0, as Terrain counts them, and how many are.
var cells := PackedByteArray()
var count := 0
# Goes up whenever anything has changed, so that whoever draws it can tell.
var changes := 0
# What has moved in the last tick, so that whoever draws it can show it on its way: for each cell its place in the grid times 512, plus 256 if it has been filled,
# plus when in the tick that was, from 0 to 255.
var moves := PackedInt32Array()
# How it runs down from each entrance, by the entrance's ID: from corner to corner, in tiles. Empty if nothing
# has come in there lately. And how much does so now, in cells a second.
var runs: Array[PackedVector2Array] = []
var flows := PackedFloat32Array()

# The ground that it is in, for as long as it is at work. The ground has the water, and if the water had the
# ground as well, neither would ever be let go of.
var _terrain: Terrain
# The cells that may be able to move (see PLACE_FROM), and which are among them, 1 or 0 for each cell of the ground.
var _moving := PackedInt32Array()
var _is_listed := PackedByteArray()
# Parts of a cell that have come in at each entrance.
var _due := PackedFloat64Array()
# How far the level has sunk since the last row of cells went, in cells.
var _sunk := 0.0
# How often the ground had changed when all of it was looked at last.
var _looked_for := -1
# Whether some of it may stand higher than the rest of it, and how many ticks it has been at work.
var _is_uneven := false
var _ticks := 0
# Whether `moves` are those of a tick that is over.
var _is_told := false


# For a ground with so many cells.
func _init(cell_count := 0) -> void:
	cells.resize(cell_count)


# So much more comes in at this entrance, in square tiles.
func run_in(terrain: Terrain, entrance: Entrance, area: float) -> void:
	_terrain = terrain
	_begin()
	_run_in(entrance, area)
	_terrain = null


# One tick of `dt` seconds: it finds its way where something has been dug, and sinks by so many tiles a minute.
func update(terrain: Terrain, seeps: float, dt: float) -> void:
	_terrain = terrain
	_begin()
	_is_told = true
	_ticks += 1
	if count > 0:
		if terrain.changes() != _looked_for:
			_look_everywhere()
		if not _moving.is_empty():
			var had := moves.size()
			_flow()
			_is_uneven = _is_uneven or moves.size() > had
		if _is_uneven and _ticks % LEVELS_EVERY == 0:
			_level_out()
		_sunk += seeps / 60.0 * dt * terrain.cells_per_tile
		if _sunk >= 1.0:
			_sunk -= 1.0
			_sink()
	_terrain = null


# This cell is full of water from now on. For tests and pictures.
func put(terrain: Terrain, cell: Vector2i) -> void:
	_terrain = terrain
	_begin()
	_fill(cell.y * terrain.width + cell.x, 0)
	_list(cell.y * terrain.width + cell.x, 0, 1, 0)
	_terrain = null


# Lets all of it get to where it comes to rest, at once. For tests and pictures too.
func let_rest(terrain: Terrain) -> void:
	_is_uneven = true
	for i in range(RESTS_WITHIN):
		update(terrain, 0.0, 0.0)
		if _moving.is_empty() and not _is_uneven:
			break


# Before anything moves in this tick. What the last one has done has been seen.
func _begin() -> void:
	if _is_told:
		_is_told = false
		if not moves.is_empty():
			moves = PackedInt32Array()
			changes += 1  # Everything is where it was going to now.
	if _is_listed.size() != cells.size():
		_is_listed.resize(cells.size())
		_is_listed.fill(0)
		for one in _moving:
			_is_listed[one >> PLACE_FROM] = 1


func _run_in(entrance: Entrance, area: float) -> void:
	while _due.size() <= entrance.id:
		_due.append(0.0)
	while runs.size() <= entrance.id:
		flows.append(0.0)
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


# --- Running in -----------------------------------------------------------------------------------

# One cell comes in at an entrance. Returns whether there was room for it.
func _let_in(entrance: Entrance) -> bool:
	var top := _top_of(entrance)
	if top == NOWHERE:
		return false
	if runs[entrance.id].is_empty() or _ticks % LOOKS_FOR_RUN == 0:
		runs[entrance.id] = _run_from(top)
	var place := top.y * _terrain.width + top.x
	_fill(place, 0)
	_list(place, FALLS_AT_FIRST, 1 if count % 2 == 0 else -1, 0)
	return true


# The way that water from here takes until it comes to lie, from corner to corner, in tiles.
func _run_from(from: Vector2i) -> PackedVector2Array:
	var corners := PackedVector2Array([_terrain.cell_centre(from)])
	var x := from.x
	var y := from.y
	for i in range(MOST_FALLS):
		var top := y
		while _is_free(x, y + 1):
			y += 1
		if y > top:
			corners.append(_terrain.cell_centre(Vector2i(x, y)))
		var over := _edge_beside(x, y)
		if over < 0:
			break
		x = over
		corners.append(_terrain.cell_centre(Vector2i(x, y)))
	return corners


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


# --- Moving ---------------------------------------------------------------------------------------

# This cell is full now, or empty, and when in this tick that was, from 0 to 255.
func _fill(place: int, when: int) -> void:
	cells[place] = FULL
	count += 1
	changes += 1
	moves.append(place * 512 + 256 + when)


func _empty(place: int, when: int) -> void:
	cells[place] = 0
	count -= 1
	changes += 1
	moves.append(place * 512 + when)


# This one may be able to move, from the next tick on.
func _list(place: int, speed: int, way: int, turns: int) -> void:
	if _is_listed[place] == 0:
		_is_listed[place] = 1
		_moving.append((place << PLACE_FROM) | (speed << SPEED_FROM) | (TO_THE_RIGHT if way > 0 else 0) | turns)


# The water beside this place, which has just got empty, can run in here.
func _wake_beside(place: int) -> void:
	var x := place % _terrain.width
	if x > 0 and cells[place - 1] != 0:
		_list(place - 1, 0, 1, TURNS)
	if x < _terrain.width - 1 and cells[place + 1] != 0:
		_list(place + 1, 0, -1, TURNS)


# One tick of all that moves, the lowest first: so there is room below for what comes after.
func _flow() -> void:
	var width := _terrain.width
	var size := cells.size()
	var ground := _terrain.materials()
	var list := _moving
	_moving = PackedInt32Array()
	list.sort()
	var turns := ceili(list.size() / float(MOST_AT_ONCE))
	for k in range(list.size() - 1, -1, -1):
		var one := list[k]
		if turns > 1 and (k + _ticks) % turns != 0:
			_moving.append(one)
			continue
		var place := one >> PLACE_FROM
		_is_listed[place] = 0
		if cells[place] == 0:
			continue  # It has come down along with something else.
		var speed := (one >> SPEED_FROM) & MOST_SPEED
		var way := 1 if (one & TO_THE_RIGHT) != 0 else -1
		var below := place + width
		if below < size and ground[below] >= Terrain.TileMaterial.OPEN and cells[below] == 0:
			_fall(place, clampi(speed + 1, FALLS_AT_FIRST, FALLS_AT_MOST), way, ground)
			continue
		var x := place % width
		var is_open_left := x > 0 and ground[place - 1] >= Terrain.TileMaterial.OPEN and cells[place - 1] == 0
		var is_open_right := x < width - 1 and ground[place + 1] >= Terrain.TileMaterial.OPEN and cells[place + 1] == 0
		if not is_open_left and not is_open_right:
			continue  # It lies still between the others.
		var top := place
		var high := 1
		while top >= width and cells[top - width] != 0:
			top -= width
			high += 1
		if high > 1:
			if not (is_open_right if way > 0 else is_open_left):
				way = -way
			_run_out(place, top, high, way, ground)
		else:
			_run_on(place, speed, way, one & TURNED, ground)


# It falls by up to so many cells, and all that stands above it comes down with it: what was at the very top is gone there, and there is as much below.
func _fall(place: int, speed: int, way: int, ground: PackedByteArray) -> void:
	var width := _terrain.width
	var size := cells.size()
	var fell := 0
	var foot := place
	while fell < speed and foot + width < size and ground[foot + width] >= Terrain.TileMaterial.OPEN and cells[foot + width] == 0:
		foot += width
		fell += 1
	var top := place
	var high := 1
	while top >= width and cells[top - width] != 0:
		top -= width
		high += 1
	for i in range(mini(high, fell)):
		_fill(foot - i * width, floori(255.0 * (fell - i) / fell))
		_empty(top + i * width, floori(255.0 * (i + 1) / fell))
		_wake_beside(top + i * width)
	_list(foot, speed, way, 0)


# It stands on something, with more water above it, and there is room beside it. So it runs out there, and what is above comes down.
func _run_out(place: int, top: int, high: int, way: int, ground: PackedByteArray) -> void:
	var width := _terrain.width
	var size := cells.size()
	var foot := place
	var x := place % width
	var runs_for := mini(1 + floori(high / float(RUNS_FURTHER_FOR)), RUNS)
	for i in range(runs_for):
		x += way
		if high <= 1 or x < 0 or x >= width or ground[foot + way] < Terrain.TileMaterial.OPEN or cells[foot + way] != 0:
			break
		foot += way
		var when := floori(255.0 * (i + 1) / runs_for)
		_fill(foot, when)
		_empty(top, when)
		_wake_beside(top)
		top += width
		high -= 1
		if foot + width < size and ground[foot + width] >= Terrain.TileMaterial.OPEN and cells[foot + width] == 0:
			break  # From here it falls.
	_list(foot, 0, way, 0)
	# The rest of it goes on, by turns to both sides.
	_list(place, 0, -way, 0)


# It lies there alone: on the ground, or on top of other water. After a fall it still runs for a while, and then to wherever it can get further down.
func _run_on(place: int, speed: int, way: int, turns: int, ground: PackedByteArray) -> void:
	var width := _terrain.width
	var size := cells.size()
	if speed == 0:
		# What has lain still until now only sets out if it sees where to. Or on a wide surface one would wake the next for ever.
		var gap := _way_to_edge(place, ground, turns < TURNS)
		if gap == 0:
			return  # Here it stays.
		way = signi(gap)
		speed = clampi(ceili(absi(gap) / float(RUNS)), 1, MOST_SPEED)
		turns += 1 if absi(gap) >= LOOKS else 0
	var foot := place
	var x := place % width
	for i in range(RUNS):
		x += way
		if x < 0 or x >= width or ground[foot + way] < Terrain.TileMaterial.OPEN or cells[foot + way] != 0:
			way = -way
			turns += 1
			break
		foot += way
		if foot + width < size and ground[foot + width] >= Terrain.TileMaterial.OPEN and cells[foot + width] == 0:
			break
	if foot != place:
		_fill(foot, 128)
		_empty(place, 128)
		_wake_beside(place)
	_list(foot, speed - 1, way, mini(turns, TURNED))


# How far it is along the floor to where it goes further down, in cells: below 0 to the left, and 0 if it does not. On top of other water, where no end is to be
# seen to one side, it is as far as one sees, if `goes_on`.
func _way_to_edge(place: int, ground: PackedByteArray, goes_on := true) -> int:
	var width := _terrain.width
	var size := cells.size()
	var x := place % width
	var to_left := true
	var to_right := true
	for out in range(1, LOOKS + 1):
		if to_left:
			var there := place - out
			to_left = out <= x and ground[there] >= Terrain.TileMaterial.OPEN and cells[there] == 0
			if to_left and there + width < size and ground[there + width] >= Terrain.TileMaterial.OPEN and cells[there + width] == 0:
				return -out
		if to_right:
			var there := place + out
			to_right = x + out < width and ground[there] >= Terrain.TileMaterial.OPEN and cells[there] == 0
			if to_right and there + width < size and ground[there + width] >= Terrain.TileMaterial.OPEN and cells[there + width] == 0:
				return out
		if not to_left and not to_right:
			return 0
	if goes_on and place + width < size and cells[place + width] != 0:
		return LOOKS if to_right else -LOOKS
	return 0


# --- When the ground around it changes ------------------------------------------------------------

# Something has been dug, or filled in. Whatever has room below it or beside it may move now.
func _look_everywhere() -> void:
	_looked_for = _terrain.changes()
	var width := _terrain.width
	var size := cells.size()
	var ground := _terrain.materials()
	var place := cells.find(FULL)
	while place >= 0:
		if ground[place] < Terrain.TileMaterial.OPEN:
			_empty(place, 0)  # A tunnel has been closed here.
		elif _is_listed[place] == 0:
			var x := place % width
			if (place + width < size and ground[place + width] >= Terrain.TileMaterial.OPEN and cells[place + width] == 0) \
					or (x > 0 and ground[place - 1] >= Terrain.TileMaterial.OPEN and cells[place - 1] == 0) \
					or (x < width - 1 and ground[place + 1] >= Terrain.TileMaterial.OPEN and cells[place + 1] == 0):
				_list(place, 0, 1 if place % 2 == 0 else -1, TURNS)
		place = cells.find(FULL, place + 1)


# --- How high it stands ---------------------------------------------------------------------------

# Water that hangs together stands equally high everywhere. If two shafts meet in a chamber that is full, it comes up in the one as it is poured into the other.
func _level_out() -> void:
	var width := _terrain.width
	var ground := _terrain.materials()
	# All of it in rows without a gap: where each begins and ends, and which others it hangs together with, as the number of the first of them.
	var begins := PackedInt32Array()
	var ends := PackedInt32Array()
	var joined := PackedInt32Array()
	var above := 0
	var from := cells.find(FULL)
	while from >= 0:
		var to := cells.find(0, from)
		var row_ends := (floori(from / float(width)) + 1) * width
		to = row_ends if to < 0 else mini(to, row_ends)
		var number := begins.size()
		begins.append(from)
		ends.append(to)
		joined.append(number)
		while above < number and ends[above] <= from - width:
			above += 1
		var other := above
		while other < number and begins[other] < to - width:
			var a := _first_of(joined, number)
			var b := _first_of(joined, other)
			joined[maxi(a, b)] = mini(a, b)
			other += 1
		# At both ends of a row it may be able to run on, since something further down has gone on its way. What is on its way already needs no looking at.
		if _is_listed[from] == 0 and from % width > 0 and cells[from - 1] == 0 and ground[from - 1] >= Terrain.TileMaterial.OPEN and _way_to_edge(from, ground, false) != 0:
			_list(from, 0, -1, TURNS)
		if _is_listed[to - 1] == 0 and to % width > 0 and cells[to] == 0 and ground[to] >= Terrain.TileMaterial.OPEN and _way_to_edge(to - 1, ground, false) != 0:
			_list(to - 1, 0, 1, TURNS)
		from = cells.find(FULL, to) if to < cells.size() else -1
	# For each body of water the row where it stands highest and the one where it stands lowest with air above it, and the cells there.
	var highest := {}
	var lowest := {}
	for i in range(begins.size()):
		var is_covered := begins[i] >= width and cells.slice(begins[i] - width, ends[i] - width).count(FULL) == ends[i] - begins[i]
		if is_covered:
			continue
		var open := PackedInt32Array()
		for place in range(begins[i], ends[i]):
			if place < width or (cells[place - width] == 0 and ground[place - width] >= Terrain.TileMaterial.OPEN):
				open.append(place)
		if open.is_empty():
			continue
		var body := _first_of(joined, i)
		var row := floori(begins[i] / float(width))
		if not highest.has(body):
			highest[body] = [row, open]
		if lowest.has(body) and row == lowest[body][0]:
			var beside: PackedInt32Array = lowest[body][1]
			beside.append_array(open)
			lowest[body] = [row, beside]
		else:
			lowest[body] = [row, open]  # They come from the top down.
	_is_uneven = false
	for body: int in highest:
		var down: PackedInt32Array = highest[body][1]
		var up: PackedInt32Array = lowest[body][1]
		if lowest[body][0] - highest[body][0] <= LEVEL_WITHIN:
			continue
		_is_uneven = true
		for i in range(mini(LEVELS_AT_ONCE, mini(down.size(), up.size()))):
			var when := floori(255.0 * (i + 1) / LEVELS_AT_ONCE)
			_empty(down[i], when)
			_wake_beside(down[i])
			_fill(up[i] - width, when)
			_list(up[i] - width, 0, 1 if i % 2 == 0 else -1, 0)


# The number of the first of those that hang together with this one.
static func _first_of(joined: PackedInt32Array, number: int) -> int:
	while joined[number] != number:
		number = joined[number]
	return number


# The top row of all of it goes.
func _sink() -> void:
	var width := _terrain.width
	var tops := PackedInt32Array()
	var place := cells.find(FULL)
	while place >= 0:
		if place < width or cells[place - width] == 0:
			tops.append(place)
		place = cells.find(FULL, place + 1)
	for top in tops:
		_empty(top, 255)
