# sim/soil.gd
# How rich the ground is outside (DESIGN.md §10.8): some of it is by nature, and whatever rots makes it richer, such as what lies on the
# waste heap. Plants on rich ground carry more seeds. One sees it by the grass, which is greener there.
class_name Soil
extends RefCounted

# By nature it goes up and down over so many tiles, and over a third of that by a little more. The richest is this rich, as a share of
# what waste can make of it.
const PATCHES := 13.0
const FINER := 0.35
const RICHEST := 0.75
const BENDS := 0.3
# What rots enriches the ground so far around it, in tiles.
const REACH := 3.6

# For every tile, from 0 to 1.
var richness := PackedFloat32Array()
# Goes up whenever something has changed, so that whoever draws it can tell.
var changes := 0

var _width := 0


# The same ground always has the same soil: it comes from its seed.
static func of(size: Vector2, seed_number: int) -> Soil:
	var soil := Soil.new()
	soil._width = int(size.x)
	soil.richness.resize(int(size.x) * int(size.y))
	var chance := Rng.new(seed_number + 2741)
	# Three of them, each turned another way, or one would see that they are made on a grid. The last bends the others.
	var large := _Lattice.new(size, PATCHES, 0.5, chance)
	var small := _Lattice.new(size, PATCHES * FINER, 1.3, chance)
	var bent := _Lattice.new(size, PATCHES * 0.6, 2.2, chance)
	for i in range(soil.richness.size()):
		var place := Vector2(i % soil._width + 0.5, floori(i / float(soil._width)) + 0.5)
		place += Vector2.from_angle(bent.at(place) * TAU) * PATCHES * BENDS
		var high := large.at(place) * 0.72 + small.at(place) * 0.28
		soil.richness[i] = smoothstep(0.34, 0.74, high) * RICHEST
	return soil


# How rich it is at a place.
func at(place: Vector2) -> float:
	var tile := _tile(place)
	return richness[tile] if tile >= 0 else 0.0


# Something rots here.
func enrich(place: Vector2, amount: float) -> void:
	for y in range(floori(place.y - REACH), ceili(place.y + REACH)):
		for x in range(floori(place.x - REACH), ceili(place.x + REACH)):
			var tile := _tile(Vector2(x, y))
			var off := Vector2(x + 0.5, y + 0.5).distance_to(place) / REACH
			if tile >= 0 and off < 1.0:
				richness[tile] = minf(richness[tile] + amount * (1.0 - off * off), 1.0)
	changes += 1


func _tile(place: Vector2) -> int:
	var x := floori(place.x)
	var tile := floori(place.y) * _width + x
	return tile if x >= 0 and x < _width and tile >= 0 and tile < richness.size() else -1


# Numbers by chance on a wide grid, and what lies between them.
class _Lattice:
	var _apart: float
	var _turn: float
	var _middle: Vector2
	var _across: int
	var _values := PackedFloat32Array()

	func _init(size: Vector2, apart: float, turn: float, chance: Rng) -> void:
		_apart = apart
		_turn = turn
		_middle = size / 2.0
		_across = ceili(size.length() * 1.2 / apart) + 3
		for i in range(_across * _across):
			_values.append(chance.next_float())

	func at(place: Vector2) -> float:
		var scaled := (place - _middle).rotated(_turn) / _apart + Vector2.ONE * _across / 2.0
		var x := floori(scaled.x)
		var y := floori(scaled.y)
		var share := Vector2(smoothstep(0.0, 1.0, scaled.x - x), smoothstep(0.0, 1.0, scaled.y - y))
		var first := y * _across + x
		return lerpf(lerpf(_values[first], _values[first + 1], share.x), lerpf(_values[first + _across], _values[first + _across + 1], share.x), share.y)
