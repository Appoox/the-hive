# game/plant_shape.gd
# What a plant looks like (Plant, DESIGN.md §10.8, §11.3): which leaves and blossoms it has, where each is, how high, and of what colour,
# at any time of the year. It is made up here, always the same for the same plant. The sim only knows how large it is and how many
# seeds it carries.
#
# No two are alike: each has more or fewer leaves, longer or rounder ones, and a colour of its own.
#
# Everything is measured in tiles from its stem, for a plant that is as large as it gets.
class_name PlantShape
extends RefCounted


# One leaf, blade, twig or blossom.
class Piece:
	var part: PlantPictures.Part
	var number: int
	# The middle of its picture, how it is turned, and half of what its picture is long and high.
	var place: Vector2
	var turn: float
	var half: Vector2
	# How high it is above the ground, at the end where its stalk is and at its tip.
	var high: Vector2
	var tint: Color

	func _init(of: PlantPictures.Part, which: int, middle: Vector2, turned: float, size: Vector2, up: Vector2, colour: Color) -> void:
		part = of
		number = which
		place = middle
		turn = turned
		half = size
		high = up
		tint = colour


# A seed, a nut or a berry that it carries: where, and how high.
class Fruit:
	var kind: int
	var number: int
	var place: Vector2
	var high: float
	var size: float
	var tint: Color

	func _init(of: int, which: int, where: Vector2, up: float, radius: float, colour := Color.WHITE) -> void:
		kind = of
		number = which
		place = where
		high = up
		size = radius
		tint = colour


const GOLDEN_ANGLE := 2.39996
# By Plant.Species: leaves in the middle of the year, how they are before they fall or when they are ripe, and dry.
const GREEN: Array[Color] = [Color(0.4, 0.55, 0.2), Color(0.33, 0.49, 0.2), Color(0.35, 0.51, 0.21), Color(0.33, 0.49, 0.26), Color(0.42, 0.55, 0.27), Color(0.31, 0.48, 0.19),
	Color(0.33, 0.49, 0.23), Color(0.28, 0.45, 0.2), Color(0.36, 0.52, 0.18), Color(0.3, 0.52, 0.22), Color(0.34, 0.51, 0.2), Color(0.42, 0.52, 0.31)]
const FRESH := Color(0.55, 0.72, 0.28)
const OLD: Array[Color] = [Color(0.8, 0.69, 0.36), Color(0.62, 0.55, 0.22), Color(0.88, 0.69, 0.2), Color(0.76, 0.24, 0.17), Color(0.93, 0.74, 0.34), Color(0.68, 0.28, 0.16),
	Color(0.72, 0.52, 0.2), Color(0.6, 0.55, 0.2), Color(0.62, 0.55, 0.22), Color(0.5, 0.5, 0.22), Color(0.52, 0.52, 0.22), Color(0.7, 0.6, 0.34)]
const DRY: Array[Color] = [Color(0.76, 0.67, 0.45), Color(0.47, 0.37, 0.24), Color(0.5, 0.38, 0.24), Color(0.5, 0.3, 0.2), Color(0.8, 0.68, 0.42), Color(0.45, 0.3, 0.2),
	Color(0.48, 0.36, 0.22), Color(0.42, 0.36, 0.22), Color(0.46, 0.4, 0.24), Color(0.46, 0.4, 0.24), Color(0.46, 0.4, 0.24), Color(0.62, 0.53, 0.36)]
# When their leaves begin to turn, in seasons since the last winter: wheat is golden in summer already.
const TURNS: Array[float] = [2.05, 2.05, 2.05, 2.05, 1.35, 2.05, 2.05, 2.05, 2.05, 2.05, 2.05, 1.6]
const WOOD := Color(0.5, 0.4, 0.3)
const BLUEBERRY_WOOD := Color(0.45, 0.42, 0.28)
const RASPBERRY_WOOD := Color(0.55, 0.42, 0.3)
# Some sunflowers have dark red petals, and about one in three has several small blossoms instead of a large one.
const RED_ONES := 0.16
const MANY_HEADED := 0.34

# What it is put together from, the lowest first.
var pieces: Array[Piece] = []
var fruits: Array[Fruit] = []

var _plant: Plant
var _year := 0.0
var _wide := 0.0
var _tall := 0.0
var _turn := 0.0
# How long its leaves are, how round, and what colour they have, next to others of its species.
var _long := 1.0
var _round := 1.0
var _hue := Color.WHITE


# `year` is how many seasons have gone by since the last winter ended, and `half_width` how far the widest of all plants reach.
func build(plant: Plant, year: float, half_width: float) -> void:
	pieces.clear()
	fruits.clear()
	_plant = plant
	_year = year
	_wide = half_width * Plant.WIDTHS[plant.species] * plant.stature()
	_tall = Plant.HEIGHTS[plant.species] * plant.stature()
	_turn = plant.own(1) * TAU
	_long = lerpf(0.88, 1.1, plant.own(2))
	_round = lerpf(0.8, 1.16, plant.own(3))
	_hue = Color(lerpf(0.86, 1.14, plant.own(4)), lerpf(0.93, 1.07, plant.own(5)), lerpf(0.78, 1.2, plant.own(6)))
	match plant.species:
		Plant.Species.GRASS:
			_build_grass()
		Plant.Species.SUNFLOWER:
			_build_sunflower()
		Plant.Species.HAZEL:
			_build_bush(34, 0.52, PlantPictures.Part.HAZEL_LEAF, WOOD)
			_hang_nuts()
		Plant.Species.BLUEBERRY:
			_build_bush(54, 0.42, PlantPictures.Part.BLUEBERRY_LEAF, BLUEBERRY_WOOD)
			_hang_fruit(PlantPictures.Part.BELL, 0.11, 16, 3, 0.1)
		Plant.Species.RASPBERRY:
			_build_bush(30, 0.6, PlantPictures.Part.RASPBERRY_LEAF, RASPBERRY_WOOD)
			_hang_fruit(PlantPictures.Part.STRAWBERRY_BLOSSOM, 0.13, 14, 2, 0.115)
		Plant.Species.WHEAT:
			_build_wheat()
		Plant.Species.STRAWBERRY:
			_build_rosette(17, 0.84, PlantPictures.Part.STRAWBERRY_LEAF, 0.7, 0.36)
			_add_blossoms(PlantPictures.Part.STRAWBERRY_BLOSSOM, 5, 0.17, 0.66)
			_lay_berries()
		Plant.Species.VIOLET:
			_build_rosette(15, 0.72, PlantPictures.Part.VIOLET_LEAF, 0.55, 0.45)
			_add_blossoms(PlantPictures.Part.VIOLET, 7, 0.2, 0.6)
			_hang_fruit(PlantPictures.Part.VIOLET, 0.0, 0, 3, 0.075)
		Plant.Species.DANDELION:
			_build_rosette(14, 0.98, PlantPictures.Part.DANDELION_LEAF, 0.25)
			_add_blossoms(PlantPictures.Part.DANDELION, 4, 0.27, 0.42)
			_add_clocks()
		Plant.Species.CLOVER:
			_build_rosette(26, 0.42, PlantPictures.Part.CLOVER_LEAF, 0.9)
			_add_blossoms(PlantPictures.Part.CLOVER, 6, 0.17, 0.75)
		Plant.Species.DAISY:
			_build_rosette(15, 0.8, PlantPictures.Part.DAISY_LEAF, 0.2)
			_add_blossoms(PlantPictures.Part.DAISY, 5, 0.24, 0.62)
		Plant.Species.POPPY:
			_build_rosette(12, 0.95, PlantPictures.Part.POPPY_LEAF, 0.35)
			_add_blossoms(PlantPictures.Part.POPPY, 4, 0.36, 0.62)
			_add_pods()
	pieces.sort_custom(func(a: Piece, b: Piece) -> bool: return a.high.x + a.high.y < b.high.x + b.high.y)


# A number from 0 to 1 that is always the same for this part of this plant.
func _own(i: int, which: int) -> float:
	return _plant.own(100 + which * 100 + i)


# So many of something, more or fewer.
func _about(count: int) -> int:
	return maxi(roundi(count * lerpf(0.75, 1.25, _plant.own(7))), 2)


# The colour of one of its leaves at this time of the year.
func _tint(i: int, later := 0.0) -> Color:
	var its := _own(i, 1)
	var species := _plant.species
	var colour := FRESH.lerp(GREEN[species], smoothstep(0.0, 1.0, _year + 0.5 * its if _plant.lives_on() else _plant.grown * 1.4)) * _hue
	colour = colour.lerp(OLD[species], smoothstep(0.0, 0.75, _year + later - TURNS[species] - its * (0.5 if _plant.lives_on() else 0.25)) if _year < 3.5 else 0.0)
	colour = colour.lerp(DRY[species], _plant.withered)
	return colour * lerpf(0.86, 1.12, _own(i, 2))


# A leaf that grows out of the stem at this place, with its stalk there, and points this way. How high its picture is goes by the part, and
# by how round the leaves of this plant are.
func _add_leaf(part: PlantPictures.Part, number: int, from: Vector2, way: float, length: float, high: Vector2, tint: Color, slim := 1.0) -> void:
	pieces.append(Piece.new(part, number, from + Vector2.from_angle(way) * length / 2.0, way, Vector2(length, length * PlantPictures.slimness(part) * slim) / 2.0, high, tint))


# Leaves come and go one by one.
func _shown(i: int) -> float:
	var its := _own(i, 11) * 0.7
	return smoothstep(its, its + 0.3, _plant.leaves)


# A stem goes straight up. So it only shows once the view tips over, and from above there is nothing to see of it.
func _add_stem(at: Vector2, tall: float, half_width: float, tint: Color) -> void:
	pieces.append(Piece.new(PlantPictures.Part.GRASS, 1, at, -PI / 2.0, Vector2(0.002, half_width / 0.42), Vector2(0.0, tall), tint))


# --- The tall ones -----------------------------------------------------------------------------------

func _build_sunflower() -> void:
	_add_stem(Vector2.ZERO, _tall * 1.12, 0.15, _tint(60))
	var count := _about(9)
	for i in range(count):
		var up := (i + 0.6) / count
		var length := _wide * lerpf(0.98, 0.66, up) * lerpf(0.88, 1.0, _own(i, 3))
		# Dry leaves hang down.
		var tip := up * _tall * lerpf(1.0, 0.35, _plant.withered) - 0.1
		_add_leaf(PlantPictures.Part.SUNFLOWER_LEAF, i, Vector2.from_angle(_turn + i * GOLDEN_ANGLE) * 0.06, _turn + i * GOLDEN_ANGLE, length * lerpf(1.0, 0.72, _plant.withered),
			Vector2(up * _tall * 0.86, maxf(tip, 0.1)), _tint(i), _round * lerpf(0.86, 1.06, _own(i, 4)))
	var from := Plant.BLOOMS[Plant.Species.SUNFLOWER]
	if _plant.grown < Plant.BLOOMS_FROM or _year < from.x * 0.8:
		return
	var is_ripe := _year >= from.y + 0.12 * _plant.own(8)
	var opened := lerpf(0.35, 1.0, smoothstep(from.x * 0.8, from.x + 0.15, _year))
	var petals := Color(0.78, 0.38, 0.22) if _plant.own(9) < RED_ONES else Color.WHITE.lerp(Color(1.0, 0.9, 0.72), _plant.own(10))
	var colour := petals.lerp(Color(0.66, 0.58, 0.52), _plant.withered) if not is_ripe else Color.WHITE.lerp(Color(0.66, 0.58, 0.52), _plant.withered)
	var part := PlantPictures.Part.RIPE_SUNFLOWER if is_ripe else PlantPictures.Part.SUNFLOWER
	var heads: Array[Vector3] = [Vector3(0.0, 0.0, 0.56)]
	if _plant.own(11) < MANY_HEADED:
		heads = [Vector3(0.0, 0.0, 0.36)]
		for i in range(3 + roundi(_plant.own(12) * 2.0)):
			var at := Vector2.from_angle(_turn + i * TAU / 4.6) * 0.52
			heads.append(Vector3(at.x, at.y, lerpf(0.22, 0.31, _own(i, 5))))
	for i in range(heads.size()):
		var size := _wide * heads[i].z * opened
		var high := _tall * (1.0 if i == 0 else lerpf(0.78, 0.93, _own(i, 6)))
		pieces.append(Piece.new(part, 0, Vector2(heads[i].x, heads[i].y) * _wide, 0.5 * (_own(i, 7) - 0.5), Vector2(size, size), Vector2(high, high), colour))
	# Its seeds sit in the discs, the outer ones first.
	var places := maxi(_plant.full, 1)
	for i in range(_plant.seeds):
		var head := heads[i % heads.size()]
		var its := floori(i / float(heads.size()))
		var of_them := ceilf(places / float(heads.size()))
		var out := sqrt(1.0 - (its + 0.5) / of_them * 0.94) * 0.46 * _wide * head.z * opened
		fruits.append(Fruit.new(_plant.crumb(), i, Vector2(head.x, head.y) * _wide + Vector2.from_angle(its * GOLDEN_ANGLE + _turn) * out, _tall + 0.05, 0.085))


# A tuft: blades from one place all round, and in summer some with ears.
func _build_grass() -> void:
	for i in range(_about(30)):
		var way := _turn + i * GOLDEN_ANGLE + 0.3 * (_own(i, 6) - 0.5)
		_add_leaf(PlantPictures.Part.GRASS, i, Vector2.from_angle(way) * 0.05, way, _wide * _long * lerpf(0.62, 0.96, _own(i, 7)), Vector2(0.1, _tall * lerpf(0.35, 0.85, _own(i, 8))), _tint(i), _round)
	if _plant.grown < Plant.BLOOMS_FROM or _year < 0.95:
		return
	_add_ears(PlantPictures.Part.EAR, _about(7), 0.04, 0.45)


# Stalks that stand upright in a small patch, each with an ear.
func _build_wheat() -> void:
	var count := _about(15)
	for i in range(count):
		var at := Vector2.from_angle(_turn + i * GOLDEN_ANGLE) * _wide * 0.42 * sqrt((i + 0.5) / count)
		_add_stem(at, _tall * lerpf(0.8, 1.0, _own(i, 5)), 0.035, _tint(i))
		for k in range(2):
			var way := _turn + i * 1.7 + k * 2.6
			_add_leaf(PlantPictures.Part.GRASS, i + k, at, way, _wide * _long * lerpf(0.55, 0.8, _own(i * 2 + k, 7)), Vector2(_tall * 0.25, _tall * lerpf(0.4, 0.7, _own(i, 8))), _tint(i * 2 + k), _round * 1.1)
	if _plant.grown < Plant.BLOOMS_FROM or _year < 0.9:
		return
	_add_ears(PlantPictures.Part.WHEAT_EAR, count, 0.42, 0.35)


# Ears on stalks. When their grains have fallen only the stalks are left.
func _add_ears(part: PlantPictures.Part, count: int, spread: float, later: float) -> void:
	var full := count if _plant.full == 0 or not _plant.has_carried else ceili(count * _plant.seeds / float(_plant.full))
	var shown := smoothstep(0.9, 1.3, _year)
	for i in range(count):
		var at := Vector2.from_angle(_turn + i * GOLDEN_ANGLE) * _wide * spread * sqrt((i + 0.5) / count)
		var way := (_turn + i * TAU / count + 0.4 * (_own(i, 17) - 0.5)) if spread < 0.1 else at.angle() + 0.9 * (_own(i, 17) - 0.5)
		var length := _wide * (lerpf(0.86, 1.06, _own(i, 18)) if spread < 0.1 else lerpf(0.72, 0.92, _own(i, 18))) * shown
		var colour := _tint(i + 40, later) * 1.08
		if i < full:
			_add_leaf(part, i, at, way, length, Vector2(_tall * (0.1 if spread < 0.1 else 0.9), _tall), colour)
		else:
			_add_leaf(PlantPictures.Part.GRASS, i, at, way, length * 0.8, Vector2(_tall * 0.5, _tall * 0.9), colour, 0.4)


# --- Bushes -------------------------------------------------------------------------------------------

# A few stems from one place, and leaves all over them.
func _build_bush(count: int, leaf: float, part: PlantPictures.Part, wood: Color) -> void:
	for i in range(_about(8)):
		var way := _turn + i * TAU / _about(8) + 0.5 * (_own(i, 6) - 0.5)
		var length := _wide * lerpf(0.72, 0.94, _own(i, 7))
		_add_leaf(PlantPictures.Part.GRASS, i, Vector2.from_angle(way) * 0.05, way, length, Vector2(0.15, _tall * 0.62), wood, 0.68)
		# Each forks.
		for side: float in [-1.0, 1.0]:
			_add_leaf(PlantPictures.Part.GRASS, i + 1, Vector2.from_angle(way) * length * lerpf(0.34, 0.5, _own(i, 8)), way + side * lerpf(0.4, 0.75, _own(i, 10)), length * 0.5,
				Vector2(_tall * 0.4, _tall * 0.8), wood * 1.06, 0.6)
	var many := _about(count)
	for i in range(many):
		var shown := _shown(i)
		if shown <= 0.02:
			continue
		var out := sqrt((i + 0.4) / many) * _wide * 0.78
		var way := _turn + i * GOLDEN_ANGLE
		var up := _tall * (1.0 - 0.62 * pow(out / _wide, 1.6)) * lerpf(0.84, 1.0, _own(i, 12))
		var length := _wide * leaf * _long * lerpf(0.82, 1.1, _own(i, 13)) * shown
		_add_leaf(part, i, Vector2.from_angle(way) * maxf(out - length * 0.42, 0.02), way + (_own(i, 14) - 0.5) * 1.7, length, Vector2(up, up - 0.12), _tint(i), _round)


# Nuts hang under the outer leaves, two or three together, each in a green cup that dries.
func _hang_nuts() -> void:
	for i in range(_plant.seeds):
		var bunch := floori(i / 2.0)
		var place := Vector2.from_angle(bunch * GOLDEN_ANGLE + _turn + 0.7) * _wide * lerpf(0.34, 0.8, _own(bunch, 15)) + Vector2.from_angle(i * 2.9 + bunch) * 0.12
		var up := _tall * 0.94
		pieces.append(Piece.new(PlantPictures.Part.HUSK, 0, place, i * 1.9, Vector2(0.17, 0.17), Vector2(up, up), GREEN[Plant.Species.HAZEL].lerp(DRY[Plant.Species.HAZEL], 0.45) * 1.15))
		fruits.append(Fruit.new(_plant.crumb(), i, place, up + 0.04, 0.095))


# Small blossoms all over it, and later berries in the same places, a few together.
func _hang_fruit(blossom: PlantPictures.Part, half: float, blossoms: int, together: int, size: float) -> void:
	var up := _tall * 0.98
	if _plant.is_blooming(_year):
		var when := Plant.BLOOMS[_plant.species]
		var open := smoothstep(when.x, when.x + 0.15, _year) * (1.0 - smoothstep(when.y - 0.15, when.y, _year))
		for i in range(roundi(_about(blossoms) * open) if blossoms > 0 else 0):
			pieces.append(Piece.new(blossom, 0, _fruit_place(i, together), i * 1.3, Vector2(half, half), Vector2(up, up), Color.WHITE))
	for i in range(_plant.seeds):
		fruits.append(Fruit.new(_plant.crumb(), i, _fruit_place(i, together), up, size))


func _fruit_place(i: int, together: int) -> Vector2:
	var bunch := floori(i / float(together))
	return Vector2.from_angle(bunch * GOLDEN_ANGLE + 1.1 + _turn) * _wide * lerpf(0.2, 0.78, _own(bunch, 16)) + Vector2.from_angle(i * 2.1 + bunch) * 0.13


# --- Low ones -----------------------------------------------------------------------------------------

# Leaves from one place close to the ground, all round, the inner ones higher and shorter: the innermost by `shortest`.
func _build_rosette(count: int, length: float, part: PlantPictures.Part, rises: float, shortest := 0.58) -> void:
	var many := _about(count)
	for i in range(many):
		var shown := _shown(i)
		if shown <= 0.02:
			continue
		var inner := i / float(many)
		var way := _turn + i * GOLDEN_ANGLE + 0.35 * (_own(i, 6) - 0.5)
		var from := _wide * (0.03 if length > 0.6 else 0.62 * sqrt(1.0 - inner) - length * 0.35)
		_add_leaf(part, i, Vector2.from_angle(way) * maxf(from, 0.02), way + (0.0 if length > 0.6 else 1.4 * (_own(i, 14) - 0.5)), _wide * length * _long * lerpf(1.0, shortest, inner) * lerpf(0.86, 1.04, _own(i, 7)) * shown,
			Vector2(0.05 + 0.3 * inner, _tall * rises * lerpf(0.25, 0.8, inner)), _tint(i), _round)


# Blossoms on stalks of their own, which open and wither one after the other. `half` is half of what each is wide, in tiles, and `out` how
# far they stand from the middle at the most.
func _add_blossoms(part: PlantPictures.Part, count: int, half: float, out: float) -> void:
	if _plant.grown < Plant.BLOOMS_FROM or _plant.is_dying:
		return
	var when := Plant.BLOOMS[_plant.species]
	for i in range(_about(count)):
		var its := (when.y - when.x) * 0.35 * _own(i, 9)
		var open := smoothstep(when.x + its * 0.8, when.x + its * 0.8 + 0.1, _year) * (1.0 - smoothstep(when.y - its - 0.06, when.y - its, _year))
		if open <= 0.03:
			continue
		var at := _blossom_place(i, out)
		var up := _tall * lerpf(0.78, 1.0, _own(i, 10))
		_add_stalk(at, up, _tint(i + 70))
		var size := half * lerpf(0.84, 1.14, _own(i, 13)) * open * _plant.stature()
		# They all look the same way up, only a little turned, because they are lit already.
		pieces.append(Piece.new(part, 0, at, 0.9 * (_own(i, 15) - 0.5), Vector2(size, size), Vector2(up, up), Color.WHITE.lerp(Color(lerpf(0.86, 1.0, _plant.own(4)), lerpf(0.86, 1.0, _plant.own(5)), 1.0), 0.7)))


func _blossom_place(i: int, out: float) -> Vector2:
	return Vector2.from_angle(_turn + 0.8 + i * GOLDEN_ANGLE) * _wide * out * sqrt(0.15 + 0.85 * _own(i, 12))


func _add_stalk(at: Vector2, up: float, tint: Color) -> void:
	_add_leaf(PlantPictures.Part.GRASS, 1, Vector2.ZERO, at.angle(), maxf(at.length(), 0.02), Vector2(0.05, up), tint, 0.045 / maxf(at.length() * 0.1, 0.02))


# When a dandelion has bloomed its seeds stand there ready to fly, and then they are gone.
func _add_clocks() -> void:
	if _plant.grown < Plant.BLOOMS_FROM:
		return
	for i in range(_about(4)):
		var from := 0.8 + 0.4 * _own(i, 9)
		var open := smoothstep(from, from + 0.12, _year) * (1.0 - smoothstep(from + 0.45, from + 0.55, _year))
		if open <= 0.03:
			continue
		var at := _blossom_place(i, 0.5)
		_add_stalk(at, _tall, _tint(i + 70))
		pieces.append(Piece.new(PlantPictures.Part.CLOCK, 0, at, _own(i, 15) * TAU, Vector2(0.27, 0.27) * open, Vector2(_tall, _tall), Color.WHITE))


func _add_pods() -> void:
	if _plant.grown < Plant.BLOOMS_FROM or _year < 1.45:
		return
	for i in range(_about(4)):
		var ripe := smoothstep(1.45 + 0.2 * _own(i, 9), 1.75, _year)
		var at := _blossom_place(i, 0.62)
		if ripe > 0.03:
			_add_stalk(at, _tall, _tint(i + 70))
			pieces.append(Piece.new(PlantPictures.Part.POPPY_POD, 0, at, 0.4 * _own(i, 15), Vector2(0.13, 0.13) * ripe, Vector2(_tall, _tall), Color.WHITE.lerp(Color(0.8, 0.68, 0.5), maxf(smoothstep(2.0, 2.6, _year), _plant.withered))))


# Strawberries hang on thin stalks that bend down to the ground around the leaves.
func _lay_berries() -> void:
	for i in range(_plant.seeds):
		var place := Vector2.from_angle(_turn + i * GOLDEN_ANGLE + 0.4) * _wide * lerpf(0.72, 0.96, _own(i, 16))
		_add_leaf(PlantPictures.Part.GRASS, 1, Vector2.ZERO, place.angle(), place.length(), Vector2(_tall, 0.3), _tint(i + 70).lerp(Color(0.62, 0.3, 0.2), 0.35), 0.36)
		fruits.append(Fruit.new(_plant.crumb(), i, place, 0.2 + 0.15 * _own(i, 17), 0.115))
