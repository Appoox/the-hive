# game/plant_shape.gd
# What a plant looks like (Plant, DESIGN.md §10.8, §11.3): which leaves and blossoms it has, where each is, how high, and of what colour,
# at any time of the year. It is made up here, always the same for the same plant. The sim only knows how large it is and how many
# seeds it carries.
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
	var kind: Crumb.Kind
	var number: int
	var place: Vector2
	var high: float
	var size: float
	var tint: Color

	func _init(of: Crumb.Kind, which: int, where: Vector2, up: float, radius: float, colour := Color.WHITE) -> void:
		kind = of
		number = which
		place = where
		high = up
		size = radius
		tint = colour


const GOLDEN_ANGLE := 2.39996
# By Crumb.Kind: leaves in the middle of the year, how they are when they are new, before they fall or when they are ripe, and dry.
const GREEN: Array[Color] = [Color(0.4, 0.55, 0.2), Color(0.33, 0.49, 0.2), Color(0.35, 0.51, 0.21), Color(0.33, 0.49, 0.26)]
const FRESH := Color(0.55, 0.72, 0.28)
const OLD: Array[Color] = [Color(0.8, 0.69, 0.36), Color(0.62, 0.55, 0.22), Color(0.88, 0.69, 0.2), Color(0.76, 0.24, 0.17)]
const DRY: Array[Color] = [Color(0.76, 0.67, 0.45), Color(0.47, 0.37, 0.24), Color(0.5, 0.38, 0.24), Color(0.5, 0.3, 0.2)]
const WOOD := Color(0.5, 0.4, 0.3)
const BLUEBERRY_WOOD := Color(0.45, 0.42, 0.28)
# When a sunflower opens and when its petals wither, and when the berries have bells, in seasons since the year began.
const OPENS := 1.0
const WITHERS := 1.75
const BELLS := Vector2(0.45, 1.15)
# From this size on it has blossoms.
const BLOOMS_FROM := 0.45

# What it is put together from, the lowest first.
var pieces: Array[Piece] = []
var fruits: Array[Fruit] = []


# `year` is how many seasons have gone by since the last winter ended, and `half_width` how far the leaves of a full-grown one reach.
func build(plant: Plant, year: float, half_width: float) -> void:
	pieces.clear()
	fruits.clear()
	match plant.kind:
		Crumb.Kind.GRASS_SEED:
			_build_grass(plant, year, half_width)
		Crumb.Kind.SUNFLOWER_SEED:
			_build_sunflower(plant, year, half_width)
		Crumb.Kind.NUT:
			_build_bush(plant, year, half_width, 34, 0.52, PlantPictures.Part.HAZEL_LEAF, WOOD)
			_hang_nuts(plant, half_width)
		Crumb.Kind.BERRY:
			_build_bush(plant, year, half_width, 54, 0.42, PlantPictures.Part.BLUEBERRY_LEAF, BLUEBERRY_WOOD)
			_hang_berries(plant, year, half_width)
	pieces.sort_custom(func(a: Piece, b: Piece) -> bool: return a.high.x + a.high.y < b.high.x + b.high.y)


# A number from 0 to 1 that is always the same for this part of this plant.
static func own(plant: Plant, i: int, k: int) -> float:
	return fposmod(sin(plant.id * 7.13 + i * 12.9898 + k * 78.233) * 43758.5453, 1.0)


# The colour of one of its leaves at this time of the year.
func _tint(plant: Plant, i: int, year: float) -> Color:
	var its := own(plant, i, 1)
	var colour := FRESH.lerp(GREEN[plant.kind], smoothstep(0.0, 1.0, year + 0.5 * its if plant.is_bush() else plant.grown * 1.4))
	colour = colour.lerp(OLD[plant.kind], smoothstep(0.0, 0.75, year - 2.05 - its * 0.5) if year < 3.5 else 0.0)
	colour = colour.lerp(DRY[plant.kind], maxf(plant.withered, 0.0))
	return colour * lerpf(0.86, 1.12, own(plant, i, 2))


# A leaf that grows out of the stem at this place, with its stalk there, and points this way.
func _add_leaf(part: PlantPictures.Part, number: int, from: Vector2, way: float, length: float, slim: float, high: Vector2, tint: Color) -> void:
	pieces.append(Piece.new(part, number, from + Vector2.from_angle(way) * length / 2.0, way, Vector2(length, length * slim) / 2.0, high, tint))


# The stem goes straight up. So it only shows once the view tips over, and from above there is nothing to see of it.
func _add_stem(tall: float, half_width: float, tint: Color) -> void:
	pieces.append(Piece.new(PlantPictures.Part.GRASS, 1, Vector2.ZERO, -PI / 2.0, Vector2(0.002, half_width / 0.42), Vector2(0.0, tall), tint))


func _build_sunflower(plant: Plant, year: float, half_width: float) -> void:
	var tall := Plant.HEIGHTS[plant.kind]
	var turn := own(plant, 0, 9) * TAU
	_add_stem(tall * 1.12, 0.15, _tint(plant, 60, year))
	var count := 9
	for i in range(count):
		var up := (i + 0.6) / count
		var length := half_width * lerpf(0.98, 0.66, up) * lerpf(0.88, 1.0, own(plant, i, 3))
		# Dry leaves hang down.
		var tip := up * tall * lerpf(1.0, 0.35, plant.withered) - 0.1
		_add_leaf(PlantPictures.Part.SUNFLOWER_LEAF, i, Vector2.from_angle(turn + i * GOLDEN_ANGLE) * 0.06, turn + i * GOLDEN_ANGLE, length * lerpf(1.0, 0.72, plant.withered), 1.0,
			Vector2(up * tall * 0.86, maxf(tip, 0.1)), _tint(plant, i, year))
	if plant.grown < BLOOMS_FROM or year < OPENS * 0.8:
		return
	var is_ripe := year >= WITHERS + 0.12 * own(plant, 0, 4)
	var opened := smoothstep(OPENS * 0.8, OPENS + 0.15, year)
	var size := half_width * 0.56 * lerpf(0.35, 1.0, opened)
	var dry := Color.WHITE.lerp(Color(0.66, 0.58, 0.52), plant.withered)
	pieces.append(Piece.new(PlantPictures.Part.RIPE_SUNFLOWER if is_ripe else PlantPictures.Part.SUNFLOWER, 0, Vector2.ZERO, turn * 0.0 + 0.25 * (own(plant, 0, 5) - 0.5), Vector2(size, size), Vector2(tall, tall), dry))
	# Its seeds sit in the disc, the outer ones first.
	var places := maxi(plant.full, 1)
	for i in range(plant.seeds):
		var out := sqrt(1.0 - (i + 0.5) / places * 0.94) * 0.46 * size
		fruits.append(Fruit.new(plant.kind, i, Vector2.from_angle(i * GOLDEN_ANGLE + turn) * out, tall + 0.05, 0.085))


# Hazels and blueberries: a few stems from one place, and leaves all over them.
func _build_bush(plant: Plant, year: float, half_width: float, count: int, leaf: float, part: PlantPictures.Part, wood: Color) -> void:
	var tall := Plant.HEIGHTS[plant.kind]
	var wide := half_width * Plant.WIDTHS[plant.kind]
	var turn := own(plant, 0, 9) * TAU
	for i in range(8):
		var way := turn + i * TAU / 8.0 + 0.5 * (own(plant, i, 6) - 0.5)
		var length := wide * lerpf(0.72, 0.94, own(plant, i, 7))
		_add_leaf(PlantPictures.Part.GRASS, i, Vector2.from_angle(way) * 0.05, way, length, 0.17, Vector2(0.15, tall * 0.62), wood)
		# Each forks.
		for side: float in [-1.0, 1.0]:
			_add_leaf(PlantPictures.Part.GRASS, i + 1, Vector2.from_angle(way) * length * lerpf(0.34, 0.5, own(plant, i, 8)), way + side * lerpf(0.4, 0.75, own(plant, i, 10)), length * 0.5, 0.15,
				Vector2(tall * 0.4, tall * 0.8), wood * 1.06)
	for i in range(count):
		# They come and go one by one.
		var its := own(plant, i, 11) * 0.7
		var shown := smoothstep(its, its + 0.3, plant.leaves)
		if shown <= 0.02:
			continue
		var out := sqrt((i + 0.4) / count) * wide * 0.78
		var way := turn + i * GOLDEN_ANGLE
		var up := tall * (1.0 - 0.62 * pow(out / wide, 1.6)) * lerpf(0.84, 1.0, own(plant, i, 12))
		var length := wide * leaf * lerpf(0.82, 1.1, own(plant, i, 13)) * shown
		_add_leaf(part, i, Vector2.from_angle(way) * maxf(out - length * 0.42, 0.02), way + (own(plant, i, 14) - 0.5) * 1.7, length, 1.0, Vector2(up, up - 0.12), _tint(plant, i, year))


# Nuts hang under the outer leaves, two or three together, each in a green cup that dries.
func _hang_nuts(plant: Plant, half_width: float) -> void:
	for i in range(plant.seeds):
		var bunch := floori(i / 2.0)
		var out := half_width * lerpf(0.34, 0.8, own(plant, bunch, 15))
		var place := Vector2.from_angle(bunch * GOLDEN_ANGLE + own(plant, 0, 9) * TAU + 0.7) * out + Vector2.from_angle(i * 2.9 + bunch) * 0.12
		var up := Plant.HEIGHTS[plant.kind] * 0.94
		pieces.append(Piece.new(PlantPictures.Part.HUSK, 0, place, i * 1.9, Vector2(0.17, 0.17), Vector2(up, up), GREEN[2].lerp(DRY[2], 0.45) * 1.15))
		fruits.append(Fruit.new(plant.kind, i, place, up + 0.04, 0.095))


func _hang_berries(plant: Plant, year: float, half_width: float) -> void:
	var wide := half_width * Plant.WIDTHS[plant.kind]
	var up := Plant.HEIGHTS[plant.kind] * 0.98
	if plant.grown >= BLOOMS_FROM and year > BELLS.x and year < BELLS.y:
		var open := smoothstep(BELLS.x, BELLS.x + 0.15, year) * (1.0 - smoothstep(BELLS.y - 0.15, BELLS.y, year))
		for i in range(roundi(16 * open)):
			pieces.append(Piece.new(PlantPictures.Part.BELL, 0, _berry_place(plant, i, wide), i * 1.3, Vector2(0.11, 0.11), Vector2(up, up), Color.WHITE))
	for i in range(plant.seeds):
		fruits.append(Fruit.new(plant.kind, i, _berry_place(plant, i, wide), up, 0.1))


func _berry_place(plant: Plant, i: int, wide: float) -> Vector2:
	var bunch := floori(i / 3.0)
	return Vector2.from_angle(bunch * GOLDEN_ANGLE + 1.1) * wide * lerpf(0.2, 0.78, own(plant, bunch, 16)) + Vector2.from_angle(i * 2.1 + bunch) * 0.13


# A tuft: blades from one place all round, and in summer some with ears.
func _build_grass(plant: Plant, year: float, half_width: float) -> void:
	var tall := Plant.HEIGHTS[plant.kind]
	var wide := half_width * Plant.WIDTHS[plant.kind]
	var turn := own(plant, 0, 9) * TAU
	for i in range(30):
		var way := turn + i * GOLDEN_ANGLE + 0.3 * (own(plant, i, 6) - 0.5)
		var length := wide * lerpf(0.62, 1.0, own(plant, i, 7))
		_add_leaf(PlantPictures.Part.GRASS, i, Vector2.from_angle(way) * 0.05, way, length, 0.25, Vector2(0.1, tall * lerpf(0.35, 0.85, own(plant, i, 8))), _tint(plant, i, year))
	if plant.grown < BLOOMS_FROM or year < 0.95:
		return
	var ears := 7
	var full := ears if plant.full == 0 or not plant.has_carried else ceili(ears * plant.seeds / float(plant.full))
	for i in range(ears):
		var way := turn + i * TAU / ears + 0.4 * (own(plant, i, 17) - 0.5)
		var shown := smoothstep(0.95, 1.3, year)
		# When its grains have fallen only the stalk is left.
		var part := PlantPictures.Part.EAR if i < full else PlantPictures.Part.GRASS
		_add_leaf(part, i, Vector2.from_angle(way) * 0.04, way, wide * lerpf(0.86, 1.06, own(plant, i, 18)) * shown, 0.25 if i < full else 0.1, Vector2(0.2, tall), _tint(plant, i + 40, year + 0.45) * 1.08)
