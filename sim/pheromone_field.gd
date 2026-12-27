# sim/pheromone_field.gd
# One kind of scent in one scene (DESIGN.md §5): a value for every tile. Ants lay
# it, it spreads to the tiles around, and it fades.
#
# There are three in each scene: forage scent, alarm (v0.5), and the scent of the worm, which no
# ant lays. Forage scent spreads slowly and lasts for minutes. Alarm is gone within a minute or
# two. Outside it stays where it was laid, more or less, but in the nest, where the air stands
# still and the tunnels are narrow, it soon fills everything. The worm's lasts about as long. It
# stays on the ground outside, and gets a few tiles through the tunnels.
class_name PheromoneField
extends RefCounted

enum Kind { FORAGE, ALARM_OUTSIDE, ALARM_IN_NEST, WORM_OUTSIDE, WORM_IN_NEST, FORAGE_IN_NEST }

# What WorldState leaves out: that is the terrain's own (spread_in).
const NOT_KEPT: Array[String] = ["_open_tiles"]
# The keys this class reads from the "pheromone" section of data/tuning.json: those
# that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["forage_half_life", "forage_half_life_in_nest", "alarm_half_life", "worm_half_life"]
const ZERO_OR_MORE: Array[String] = ["diffusion_rate", "alarm_diffusion_rate", "worm_diffusion_rate"]

# Which of them says how fast each kind fades, and how fast it spreads.
const HALF_LIFE: Array[String] = ["forage_half_life", "alarm_half_life", "alarm_half_life", "worm_half_life", "worm_half_life", "forage_half_life_in_nest"]
const SPREAD: Array[String] = ["diffusion_rate", "alarm_diffusion_rate", "alarm_diffusion_rate", "worm_diffusion_rate", "worm_diffusion_rate", "diffusion_rate"]
# Outside alarm and the worm's scent spread this much more slowly than in the nest, so that
# they still lead somewhere. The worm leaves a narrow track.
const SPREAD_SHARE: Array[float] = [1.0, 0.1, 1.0, 0.02, 1.0, 1.0]
# Spreading and fading take minutes, so there is no need to work them out for every
# tile on every tick. The field is gone through row by row, a few of them a tick, and
# is through once in this many seconds. Alarm in the nest is quicker, so it takes more
# rounds.
const ROUND_TIME: Array[float] = [1.0, 0.5, 0.1, 1.0, 0.2, 1.0]
# Less than this is nothing. It keeps a trail from spreading ever thinner over the
# whole map without ever being gone.
const FAINTEST := 1e-4

# In tiles.
var width: int
var height: int
var kind := Kind.FORAGE
# Whether there is none of it anywhere. Then there is nothing to work out either.
var is_empty := true

# Row by row. 32-bit floats, as a texture holds them.
var _values := PackedFloat32Array()
# Whether each tile has any open space in it for scent to be in, 1 or 0. Empty if
# all have. It is the terrain's own array and not a copy (Terrain.open_tiles), so
# scent gets into a new tunnel as soon as it is dug.
var _open_tiles := PackedByteArray()
# How much of a tile's scent goes to each of its neighbours in one round, and how
# much of it is left after one.
var _share := 0.0
var _kept := 1.0
# How much of it is left after one round in the rain that falls on it now (Weather), or 1 if there is none.
var rained_on := 1.0
# How many rows are due, a part of one included, and which is next.
var _rows_due := 0.0
var _next_row := 0
# The row above the next one, as it was before its turn.
var _row_above := PackedFloat32Array()
# Whether this round has come across any scent so far.
var _found_any := false


# Builds an empty field from the "pheromone" tuning section. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(size: Vector2i, open_tiles: PackedByteArray, pheromone_tuning: Dictionary, scent_kind := Kind.FORAGE) -> PheromoneField:
	if not is_tuning_valid(pheromone_tuning):
		return null
	var field := PheromoneField.new()
	field.kind = scent_kind
	field.width = size.x
	field.height = size.y
	field._values.resize(size.x * size.y)
	field._open_tiles = open_tiles
	field.retune(pheromone_tuning)
	return field


# Spreads only where these tiles say that there is any open space. The array itself is kept, and
# not a copy, so it finds out by itself when more is dug.
func spread_in(open_tiles: PackedByteArray) -> void:
	_open_tiles = open_tiles


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(pheromone_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("PheromoneField", pheromone_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return false
	# At 1 a tile would keep none of its scent, and it would jump to and fro.
	for i in range(Kind.size()):
		if float(pheromone_tuning[SPREAD[i]]) * SPREAD_SHARE[i] > 0.8 / ROUND_TIME[i]:
			push_error("PheromoneField: %s must be at most %s, got %s." % [SPREAD[i], 0.8 / ROUND_TIME[i], float(pheromone_tuning[SPREAD[i]])])
			return false
	return true


# Takes new rates between ticks (World.retune). Refuses, after push_error and
# changing nothing, values that from_dict() would refuse. Returns whether they were
# taken.
func retune(pheromone_tuning: Dictionary) -> bool:
	if not is_tuning_valid(pheromone_tuning):
		return false
	_share = float(pheromone_tuning[SPREAD[kind]]) * SPREAD_SHARE[kind] * ROUND_TIME[kind] / 4.0
	_kept = pow(0.5, ROUND_TIME[kind] / float(pheromone_tuning[HALF_LIFE[kind]]))
	return true


# Lays scent at a place, in tiles. It goes to the four tiles whose middles are
# around the place, most to the nearest, so that a trail is as strong and as wide
# whichever way it runs across the grid.
func lay(place: Vector2, amount: float) -> void:
	var own := _own_tile(place)
	if own < 0 or amount <= 0.0:
		return
	is_empty = false
	_found_any = true
	var corner := (place - Vector2(0.5, 0.5)).floor()
	var part := place - Vector2(0.5, 0.5) - corner
	for i in range(4):
		var weight := (part.x if i % 2 == 1 else 1.0 - part.x) * (part.y if i >= 2 else 1.0 - part.y)
		var tile := _index(int(corner.x) + i % 2, int(corner.y) + floori(i / 2.0))
		# What would go into the ground stays where the ant is.
		_values[tile if _is_open(tile) else own] += amount * weight


# How strong the scent is at a place, in tiles: between the middles of tiles it
# changes gradually, just as it is laid.
func at(place: Vector2) -> float:
	var own := _own_tile(place)
	if own < 0:
		return 0.0
	var corner := (place - Vector2(0.5, 0.5)).floor()
	var part := place - Vector2(0.5, 0.5) - corner
	var value := 0.0
	for i in range(4):
		var weight := (part.x if i % 2 == 1 else 1.0 - part.x) * (part.y if i >= 2 else 1.0 - part.y)
		var tile := _index(int(corner.x) + i % 2, int(corner.y) + floori(i / 2.0))
		value += _values[tile if _is_open(tile) else own] * weight
	return value


# DESIGN.md §3.3 step 1: spreads and fades the rows that are due after `dt` seconds.
func update(dt: float) -> void:
	if is_empty:
		return
	_rows_due += height * dt / ROUND_TIME[kind]
	while _rows_due >= 1.0:
		_rows_due -= 1.0
		_update_row(_next_row)
		_next_row = (_next_row + 1) % height
		if _next_row == 0:
			is_empty = not _found_any
			_found_any = false


# Lets scent pass between a place in this field and one in another, both in tiles: this
# share of what is on either side goes over to the other. There that is not a single tile but
# the four whose middles are around the place, because the hole that it comes through is
# larger than a tile.
func share_with(other: PheromoneField, here: Vector2, there: Vector2, share: float) -> void:
	var own := _own_tile(here)
	if own < 0:
		return
	var corner := (there - Vector2(0.5, 0.5)).floor()
	var is_any := false
	for i in range(4):
		var tile := other._index(int(corner.x) + i % 2, int(corner.y) + floori(i / 2.0))
		if not other._is_open(tile):
			continue
		var over := (_values[own] - other._values[tile]) * share * 0.5
		_values[own] -= over
		other._values[tile] += over
		is_any = is_any or over != 0.0
	if not is_any:
		return
	for field: PheromoneField in [self, other]:
		field.is_empty = false
		field._found_any = true


# The tile with the most scent: its middle (x, y), in tiles, and how much there is (z).
func strongest() -> Vector3:
	var best := 0
	if is_empty:
		return Vector3.ZERO
	for i in range(1, _values.size()):
		if _values[i] > _values[best]:
			best = i
	return Vector3(best % width + 0.5, floori(float(best) / width) + 0.5, _values[best])


# All the scent there is.
func total() -> float:
	var sum := 0.0
	for value in _values:
		sum += value
	return sum


# Every tile's scent, indexed y * width + x, for presentation to draw from without
# reaching into the sim's arrays.
func snapshot() -> PackedFloat32Array:
	return _values.duplicate()


# Each tile gives _share of its scent to each of its open neighbours, and gets the
# same share of theirs. What would go into the ground or off the map stays.
#
# This is done in place: the rows above have had their turn already, so of the last
# one the values from before are kept.
func _update_row(y: int) -> void:
	var start := y * width
	var here := _values.slice(start, start + width)
	var above := _row_above if y > 0 else here
	var below := _values.slice(start + width, start + 2 * width) if y < height - 1 else here
	var kept := _kept * rained_on
	for x in range(width):
		var value := here[x]
		if _open_tiles.is_empty():
			var left := here[x - 1] if x > 0 else value
			var right := here[x + 1] if x < width - 1 else value
			value += _share * (left + right + above[x] + below[x] - 4.0 * value)
		elif _open_tiles[start + x] == 1:
			var gained := 0.0
			if x > 0 and _open_tiles[start + x - 1] == 1:
				gained += here[x - 1] - value
			if x < width - 1 and _open_tiles[start + x + 1] == 1:
				gained += here[x + 1] - value
			if y > 0 and _open_tiles[start + x - width] == 1:
				gained += above[x] - value
			if y < height - 1 and _open_tiles[start + x + width] == 1:
				gained += below[x] - value
			value += _share * gained
		value *= kept
		if value >= FAINTEST:
			_found_any = true
			_values[start + x] = value
		else:
			_values[start + x] = 0.0
	_row_above = here


# The index of the tile a place is in, or -1 if it is off the map or in the ground.
func _own_tile(place: Vector2) -> int:
	var own := _index(floori(place.x), floori(place.y))
	return own if _is_open(own) else -1


# -1 for a tile off the map.
func _index(x: int, y: int) -> int:
	return y * width + x if x >= 0 and y >= 0 and x < width and y < height else -1


func _is_open(tile: int) -> bool:
	return tile >= 0 and (_open_tiles.is_empty() or _open_tiles[tile] == 1)
