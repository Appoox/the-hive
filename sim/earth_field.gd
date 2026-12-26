# sim/earth_field.gd
# The earth that has been carried out of the nest, where it lies on the surface (DESIGN.md §4.3,
# §10.1): how high it is heaped up at every place there.
#
# Whoever drops a load pours it out where it stands. Loose earth never lies steeper than it can: a
# load makes a small cone, and one that is poured on a heap runs down its sides until they are no
# steeper than that. So a heap gets wider as well as higher, and ants make a crater around their
# hole just by dropping what they carry a little way off, as real ones do. Ants and the worm climb
# over all of it, as over a stone (Obstacle).
#
# The heights are kept for the middle of every cell of a grid that is finer than tiles, and go over
# evenly in between.
class_name EarthField
extends RefCounted

const CELLS_PER_TILE := 4
# How far around the place it looks where a load can come to lie: so many times as far as it would get
# on level ground. If it runs down further than that it looks again, further out.
const LOOKS_AROUND := 2.5
# So far from the edge of a hole ants keep it clear, in tiles. From there on it lies as steep as
# everywhere: what falls back in is carried out again.
const CLEAR := 0.12
# How far apart an ant feels how steep it is, in tiles.
const FEET_APART := 0.6

var width := 0
var height := 0
# In tiles, row by row.
var heights := PackedFloat32Array()
# How steep it can lie, in tiles up for every tile to the side.
var steepness := 0.6
# For every tile whether there is any on it or right beside it, so that nobody has to look closer
# where there is none. And nowhere has it ever been higher than this.
var _is_any := PackedByteArray()
var _highest := 0.0


# Ground of this size, in tiles, with none on it.
static func bare(size: Vector2, how_steep: float) -> EarthField:
	var field := EarthField.new()
	field.width = int(size.x) * CELLS_PER_TILE
	field.height = int(size.y) * CELLS_PER_TILE
	field.heights.resize(field.width * field.height)
	field._is_any.resize(int(size.x) * int(size.y))
	field.steepness = how_steep
	return field


# How high it is heaped up at a place, in tiles.
func height_at(place: Vector2) -> float:
	if not is_any_near(place):
		return 0.0
	var across := place.x * CELLS_PER_TILE - 0.5
	var down := place.y * CELLS_PER_TILE - 0.5
	var x := floori(across)
	var y := floori(down)
	if x < 0 or y < 0 or x >= width - 1 or y >= height - 1:
		return 0.0
	var i := y * width + x
	return lerpf(lerpf(heights[i], heights[i + 1], across - x), lerpf(heights[i + width], heights[i + width + 1], across - x), down - y)


# How steeply it goes up for an ant at this place that walks `way`, in tiles up for every tile
# ahead. Below 0 it goes down.
func rise(place: Vector2, way: Vector2) -> float:
	if not is_any_near(place):
		return 0.0
	var half := way * FEET_APART / 2.0
	return (height_at(place + half) - height_at(place - half)) / FEET_APART


# Whether there is any on the tile of this place or right beside it.
func is_any_near(place: Vector2) -> bool:
	var x := floori(place.x)
	var y := floori(place.y)
	var tiles_across := floori(width / float(CELLS_PER_TILE))
	return x >= 0 and y >= 0 and x < tiles_across and y * tiles_across + x < _is_any.size() and _is_any[y * tiles_across + x] == 1


# Pours so many cubic tiles of it out here. It fills up a cone with its top above this place, so high
# that just so much fits between that and what lies there already. Of what would come to lie in one of
# these holes, or so close to it that it would slide in, nothing stays.
func pour(place: Vector2, poured: float, entrances: Array[Entrance]) -> void:
	if poured <= 0.0:
		return
	var reach := LOOKS_AROUND * pow(3.0 * poured / (PI * steepness), 1.0 / 3.0) + 1.0 / CELLS_PER_TILE
	while not _pour_within(reach, place, poured, entrances):
		reach *= 1.6


# The same, if it all comes to lie no further away than this. Otherwise it does nothing, and returns
# false.
func _pour_within(reach: float, place: Vector2, poured: float, entrances: Array[Entrance]) -> bool:
	var cells := _cells_around(place, reach)
	if not cells.has_area():
		return true
	# How high the top has to be for the cone to get to each cell.
	var from := PackedFloat32Array()
	from.resize(cells.size.x * cells.size.y)
	var k := 0
	for y in range(cells.position.y, cells.end.y):
		var down := (y + 0.5) / CELLS_PER_TILE - place.y
		for x in range(cells.position.x, cells.end.x):
			var across := (x + 0.5) / CELLS_PER_TILE - place.x
			from[k] = heights[y * width + x] + steepness * sqrt(across * across + down * down)
			k += 1
	# While the top goes up it gets to one after the other, and to those that it has got to already more
	# is added all the while.
	var sorted := from.duplicate()
	sorted.sort()
	var left := poured * CELLS_PER_TILE * CELLS_PER_TILE
	var top := sorted[0]
	for i in range(1, sorted.size()):
		var more := (sorted[i] - sorted[i - 1]) * i
		if more >= left:
			top = sorted[i - 1] + left / i
			break
		left -= more
		top = sorted[i]
	if top > steepness * reach:
		# It might go on beyond where it has looked, but only if the ground there is as low as level ground.
		k = 0
		for y in range(cells.position.y, cells.end.y):
			for x in range(cells.position.x, cells.end.x):
				if top > from[k] and (x == cells.position.x or y == cells.position.y or x == cells.end.x - 1 or y == cells.end.y - 1) \
						and x > 0 and y > 0 and x < width - 1 and y < height - 1:
					return false
				k += 1
	var holes := entrances.filter(func(entrance: Entrance) -> bool:
		return entrance.place.distance_to(place) < reach * 3.0 + entrance.radius)
	k = 0
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			if top > from[k]:
				var high := heights[y * width + x] + top - from[k]
				for entrance: Entrance in holes:
					high = minf(high, _highest_beside(entrance, x, y))
				if high > 0.0:
					heights[y * width + x] = high
					_highest = maxf(_highest, high)
					_note(x, y)
			k += 1
	return true


# How high it can lie in this cell so near to a hole.
func _highest_beside(entrance: Entrance, x: int, y: int) -> float:
	var off := Vector2((x + 0.5) / CELLS_PER_TILE, (y + 0.5) / CELLS_PER_TILE).distance_to(entrance.place) - entrance.radius - CLEAR
	return maxf(off, 0.0) * steepness


# A hole has opened here, or got wider. What lay there is gone, and what lies around it slides in until
# it is no steeper than it can be.
func keep_clear(entrance: Entrance) -> void:
	var cells := _cells_around(entrance.place, entrance.radius + CLEAR + _highest / steepness)
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var i := y * width + x
			if heights[i] > 0.0:
				heights[i] = minf(heights[i], _highest_beside(entrance, x, y))


# How much there is all in all, in cubic tiles.
func amount() -> float:
	var sum := 0.0
	for high in heights:
		sum += high
	return sum / (CELLS_PER_TILE * CELLS_PER_TILE)


func _cells_around(place: Vector2, reach: float) -> Rect2i:
	var low := Vector2i(((place - Vector2(reach, reach)) * CELLS_PER_TILE).floor())
	var high := Vector2i(((place + Vector2(reach, reach)) * CELLS_PER_TILE).ceil())
	return Rect2i(low, high - low).intersection(Rect2i(0, 0, width, height))


# There is some in this cell now: notes that for its tile, and for any other that is right beside it.
func _note(x: int, y: int) -> void:
	var tiles_across := floori(width / float(CELLS_PER_TILE))
	for down: int in [-2, 2]:
		for across: int in [-2, 2]:
			var tile_x := clampi(floori((x + across) / float(CELLS_PER_TILE)), 0, tiles_across - 1)
			var tile_y := clampi(floori((y + down) / float(CELLS_PER_TILE)), 0, floori(height / float(CELLS_PER_TILE)) - 1)
			_is_any[tile_y * tiles_across + tile_x] = 1
