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
# Rain washes it flatter and wider bit by bit (wash). But where nobody drops anything for a while grass grows over
# it, and that holds it (grow). So do the small stones that ants lay on it (Paving). Fresh earth buries those, until rain washes it off again.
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
# When rain takes a share off a heap, so many times that share of the steps between two places is evened out. Less
# than this, in tiles, is gone. And so many times that share of any stones that fresh earth has buried comes to light again.
const SPREADS := 2.5
const FREES_STONES := 6.0
# Where ants keep the ground bare grass that is there already goes so many times as fast as it comes up elsewhere.
const BITTEN_OFF := 12.0
# How thick earth has to lie on top for nothing below to be seen, in tiles.
const HIDES := 0.03
# As much of a heap is left where something has broken through, as a share.
const TORN_TO := 0.1
const THINNEST := 0.012

var width := 0
var height := 0
# In tiles, row by row.
var heights := PackedFloat32Array()
# How steep it can lie, in tiles up for every tile to the side.
var steepness := 0.6
# For every tile whether there is any on it or right beside it, so that nobody has to look closer
# where there is none. And nowhere has it ever been higher than this.
var _is_any := PackedByteArray()
# How far grass has grown over it, from 0 to 1, for every tile.
var grass := PackedFloat32Array()
# Goes up whenever grass has grown or gone, or clay has come to lie somewhere, so that whoever draws it can tell.
var grass_changes := 0
# How much of every tile small stones cover, from 0 to 1, and whether there are any below that fresh earth has buried, as 1 or 0. How much of
# what rain would take they hold, as a share, and how thick fresh earth has to lie on them to bury them, in tiles (Paving). And goes up
# whenever some have come or gone.
var stones := PackedFloat32Array()
var stones_below := PackedByteArray()
# How much of what lies on top is clay, from 0 to 1, for every tile, or nothing if there has never been any (Clay). That is only for the eye:
# one sees outside how deep a nest goes.
var clay := PackedFloat32Array()
var stones_hold := 1.0
# Which tiles are below a roof (Roof): 1, or 0. Rain does nothing to those, and no grass grows there. Nothing at all as long as there is no roof.
var roofed := PackedByteArray()
var stones_buried_by := 0.15
var stone_changes := 0
var _highest := 0.0


# Ground of this size, in tiles, with none on it.
static func bare(size: Vector2, how_steep: float) -> EarthField:
	var field := EarthField.new()
	field.width = int(size.x) * CELLS_PER_TILE
	field.height = int(size.y) * CELLS_PER_TILE
	field.heights.resize(field.width * field.height)
	field._is_any.resize(int(size.x) * int(size.y))
	field.grass.resize(field._is_any.size())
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
func pour(place: Vector2, poured: float, entrances: Array[Entrance], clay_share := 0.0) -> void:
	if poured <= 0.0:
		return
	if clay_share > 0.0 and clay.is_empty():
		clay.resize(_is_any.size())
	var reach := LOOKS_AROUND * pow(3.0 * poured / (PI * steepness), 1.0 / 3.0) + 1.0 / CELLS_PER_TILE
	while not _pour_within(reach, place, poured, entrances, clay_share):
		reach *= 1.6


# The same, if it all comes to lie no further away than this. Otherwise it does nothing, and returns
# false.
func _pour_within(reach: float, place: Vector2, poured: float, entrances: Array[Entrance], clay_share: float) -> bool:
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
		return not entrance.is_fallen_in and entrance.place.distance_to(place) < reach * 3.0 + entrance.radius)
	k = 0
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			if top > from[k]:
				var high := heights[y * width + x] + top - from[k]
				for entrance: Entrance in holes:
					high = minf(high, _highest_beside(entrance, x, y))
				if high > 0.0:
					_bury_stones(x, y, high - heights[y * width + x])
					_colour(x, y, high - heights[y * width + x], clay_share)
					heights[y * width + x] = high
					_highest = maxf(_highest, high)
					_note(x, y)
					_bury_grass(x, y)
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


# Rain takes this share off the top of every heap, but not where grass holds it. Most of that comes to lie right
# beside, so heaps get flatter and wider, and some is gone for good.
func wash(share: float, entrances: Array[Entrance]) -> void:
	_make_room_for_grass()
	var before := heights.duplicate()
	var tiles_across := floori(width / float(CELLS_PER_TILE))
	for tile in range(_is_any.size()):
		if _is_any[tile] == 0:
			continue
		var bare_share := share * (1.0 - grass[tile]) * (1.0 - stones_hold * (stones[tile] if tile < stones.size() else 0.0))
		if tile < stones.size() and stones_below[tile] == 1 and stones[tile] < 1.0:
			stones[tile] = minf(stones[tile] + share * FREES_STONES, 1.0)
			stone_changes += 1
		if bare_share <= 0.0 or (tile < roofed.size() and roofed[tile] == 1):
			continue
		var corner := Vector2i(tile % tiles_across, floori(float(tile) / tiles_across)) * CELLS_PER_TILE
		for y in range(maxi(corner.y, 1), mini(corner.y + CELLS_PER_TILE, height - 1)):
			for x in range(maxi(corner.x, 1), mini(corner.x + CELLS_PER_TILE, width - 1)):
				var i := y * width + x
				var around := (before[i - 1] + before[i + 1] + before[i - width] + before[i + width]) / 4.0
				var high := lerpf(before[i], around, minf(bare_share * SPREADS, 0.9)) * (1.0 - bare_share)
				if high < THINNEST:
					heights[i] = 0.0
				else:
					heights[i] = high
					if before[i] == 0.0:
						_note(x, y)
	for entrance in entrances:
		if not entrance.is_fallen_in:
			keep_clear(entrance)


# Something large breaks through here: hardly anything is left of a heap so far around. What goes comes to lie further off,
# too thin to matter.
func tear(place: Vector2, reach: float) -> void:
	_make_room_for_grass()
	var from := Vector2i(((place - Vector2.ONE * reach) * CELLS_PER_TILE).floor()).clamp(Vector2i.ZERO, Vector2i(width - 1, height - 1))
	var to := Vector2i(((place + Vector2.ONE * reach) * CELLS_PER_TILE).ceil()).clamp(Vector2i.ZERO, Vector2i(width - 1, height - 1))
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var off := (Vector2(x + 0.5, y + 0.5) / CELLS_PER_TILE).distance_to(place) / reach
			var high := heights[y * width + x]
			if off < 1.0 and high > 0.0:
				heights[y * width + x] = high * lerpf(TORN_TO, 1.0, smoothstep(0.7, 1.0, off))
				_bury_grass(x, y)
				_bury_stones(x, y, INF)


# Grass spreads over whatever nobody has dropped anything on, by this share. `bare` are places that ants keep free of it, each as [x, y, how far around it],
# in tiles: they bite off what comes up there.
func grow(share: float, kept_bare: Array[Vector3] = []) -> void:
	_make_room_for_grass()
	var across := floori(width / float(CELLS_PER_TILE))
	for place in kept_bare:
		var reach := ceili(place.z)
		for y in range(floori(place.y) - reach, floori(place.y) + reach + 1):
			for x in range(floori(place.x) - reach, floori(place.x) + reach + 1):
				var tile := y * across + x
				if x >= 0 and x < across and tile >= 0 and tile < grass.size() and Vector2(x + 0.5, y + 0.5).distance_to(Vector2(place.x, place.y)) <= place.z:
					# As much as comes up now goes again below, and what is there already goes as well.
					grass[tile] = maxf(grass[tile] - share * (1.0 + BITTEN_OFF), -share)
	for tile in range(_is_any.size()):
		# Nothing comes up between stones.
		if _is_any[tile] == 1 and grass[tile] < 1.0 and (tile >= stones.size() or stones[tile] < 0.5) and (tile >= roofed.size() or roofed[tile] == 0):
			grass[tile] = clampf(grass[tile] + share, 0.0, 1.0) if grass[tile] > -share * 0.999 else 0.0
		elif grass[tile] < 0.0:
			grass[tile] = 0.0
	grass_changes += 1


# How far it has grown over the tile that this place is in.
func grass_at(place: Vector2) -> float:
	var tiles_across := floori(width / float(CELLS_PER_TILE))
	var tile := floori(place.y) * tiles_across + floori(place.x)
	return grass[tile] if tile >= 0 and tile < grass.size() else 0.0


# A colony from before there was any.
func _make_room_for_grass() -> void:
	if grass.size() != _is_any.size():
		grass.resize(_is_any.size())


# Fresh earth lies over it.
func _bury_grass(x: int, y: int) -> void:
	_make_room_for_grass()
	var tile := floori(y / float(CELLS_PER_TILE)) * floori(width / float(CELLS_PER_TILE)) + floori(x / float(CELLS_PER_TILE))
	if grass[tile] > 0.0:
		grass[tile] = 0.0
		grass_changes += 1


# Small stones cover the tile that this place is on.
func lay_stones(place: Vector2) -> void:
	if stones.size() != _is_any.size():
		stones.resize(_is_any.size())  # Nobody had laid any so far.
		stones_below.resize(_is_any.size())
	var tile := _tile_of(place)
	if tile >= 0:
		stones[tile] = 1.0
		stones_below[tile] = 1
		stone_changes += 1


func stones_at(place: Vector2) -> float:
	var tile := _tile_of(place)
	return stones[tile] if tile >= 0 and tile < stones.size() else 0.0


func is_roofed(place: Vector2) -> bool:
	var tile := _tile_of(place)
	return tile >= 0 and tile < roofed.size() and roofed[tile] == 1


# How much of what lies on top here is clay, as a share.
func clay_at(place: Vector2) -> float:
	var tile := _tile_of(place)
	return clay[tile] if tile >= 0 and tile < clay.size() else 0.0


func _tile_of(place: Vector2) -> int:
	var tiles_across := floori(width / float(CELLS_PER_TILE))
	var tile := floori(place.y) * tiles_across + floori(place.x)
	return tile if place.x >= 0.0 and place.x < tiles_across and tile >= 0 and tile < _is_any.size() else -1


# So much earth has come to lie on this cell, in tiles. What there is on all cells of a tile buries its stones. INF means that they are gone
# for good.
func _bury_stones(x: int, y: int, thick: float) -> void:
	if stones.is_empty() or thick <= 0.0:
		return
	var tile := floori(y / float(CELLS_PER_TILE)) * floori(width / float(CELLS_PER_TILE)) + floori(x / float(CELLS_PER_TILE))
	if thick == INF:
		stones_below[tile] = 0
	if stones[tile] > 0.0:
		stones[tile] = maxf(stones[tile] - thick / (stones_buried_by * CELLS_PER_TILE * CELLS_PER_TILE), 0.0) if thick < INF else 0.0
		stone_changes += 1


# So much earth has come to lie on this cell, in tiles, and this share of it is clay.
func _colour(x: int, y: int, thick: float, clay_share: float) -> void:
	if clay.is_empty() or thick <= 0.0:
		return
	var tile := floori(y / float(CELLS_PER_TILE)) * floori(width / float(CELLS_PER_TILE)) + floori(x / float(CELLS_PER_TILE))
	clay[tile] = lerpf(clay[tile], clay_share, minf(thick / (HIDES * CELLS_PER_TILE * CELLS_PER_TILE), 1.0))
	grass_changes += 1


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
