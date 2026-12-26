# game/plant_shape.gd
# What a plant looks like (Plant, DESIGN.md §10.8, §11.3): of what colour its leaves and blossoms are at any time of the year, how round,
# and which picture each has. Where they are and how large is up to the sim, because ants climb on them (Limbs).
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
	# Which of the plant's limbs it shows (Limbs), or -1.
	var limb := -1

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

	func _init(of: int, which: int, where: Vector2, up: float, radius: float) -> void:
		kind = of
		number = which
		place = where
		high = up
		size = radius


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
# Some sunflowers have dark red petals.
const RED_ONES := 0.16
# A stalk between a twig and a leaf is this thick, from the middle to the side, in tiles.
const LEAF_STALK := 0.018
# And one that is shorter than this, in tiles, nobody sees.
const SHOWS_FROM := 0.3

# What it is put together from, the lowest first.
var pieces: Array[Piece] = []
var fruits: Array[Fruit] = []
# Where everything is.
var limbs := Limbs.new()

var _plant: Plant
var _year := 0.0
# How round its leaves are, and what colour they have, next to others of its species.
var _round := 1.0
var _hue := Color.WHITE


# `year` is how many seasons have gone by since the last winter ended, and `half_width` how far the widest of all plants reach.
func build(plant: Plant, year: float, half_width: float) -> void:
	pieces.clear()
	fruits.clear()
	_plant = plant
	_year = year
	limbs.build(plant, year, half_width)
	_round = lerpf(0.8, 1.16, plant.own(3))
	_hue = Color(lerpf(0.86, 1.14, plant.own(4)), lerpf(0.93, 1.07, plant.own(5)), lerpf(0.78, 1.2, plant.own(6)))
	match plant.species:
		Plant.Species.GRASS:
			for blade in limbs.of_part(Limbs.Part.LEAF):
				_add_leaf(PlantPictures.Part.GRASS, blade.number, blade, _tint(blade.number), _round)
			_add_ears(PlantPictures.Part.EAR, 0.45)
		Plant.Species.SUNFLOWER:
			_build_sunflower()
		Plant.Species.HAZEL:
			_build_bush(PlantPictures.Part.HAZEL_LEAF, WOOD)
			_hang_nuts()
		Plant.Species.BLUEBERRY:
			_build_bush(PlantPictures.Part.BLUEBERRY_LEAF, BLUEBERRY_WOOD)
			_hang_fruit(PlantPictures.Part.BELL, 0.11, 16, 3, 0.1)
		Plant.Species.RASPBERRY:
			_build_bush(PlantPictures.Part.RASPBERRY_LEAF, RASPBERRY_WOOD)
			_hang_fruit(PlantPictures.Part.STRAWBERRY_BLOSSOM, 0.13, 14, 2, 0.115)
		Plant.Species.WHEAT:
			_build_wheat()
		Plant.Species.STRAWBERRY:
			_build_rosette(PlantPictures.Part.STRAWBERRY_LEAF)
			_add_blossoms(PlantPictures.Part.STRAWBERRY_BLOSSOM)
			_lay_berries()
		Plant.Species.VIOLET:
			_build_rosette(PlantPictures.Part.VIOLET_LEAF)
			_add_blossoms(PlantPictures.Part.VIOLET)
			_add_seed_stalks()
			_hang_fruit(PlantPictures.Part.VIOLET, 0.0, 0, 3, 0.075)
		Plant.Species.DANDELION:
			_build_rosette(PlantPictures.Part.DANDELION_LEAF)
			_add_blossoms(PlantPictures.Part.DANDELION)
			_add_clocks()
		Plant.Species.CLOVER:
			_build_rosette(PlantPictures.Part.CLOVER_LEAF)
			_add_blossoms(PlantPictures.Part.CLOVER)
		Plant.Species.DAISY:
			_build_rosette(PlantPictures.Part.DAISY_LEAF)
			_add_blossoms(PlantPictures.Part.DAISY)
		Plant.Species.POPPY:
			_build_rosette(PlantPictures.Part.POPPY_LEAF)
			_add_blossoms(PlantPictures.Part.POPPY)
			_add_pods()
	pieces.sort_custom(func(a: Piece, b: Piece) -> bool: return a.high.x + a.high.y < b.high.x + b.high.y)


# The colour of one of its leaves at this time of the year.
func _tint(i: int, later := 0.0) -> Color:
	var its := limbs.own(i, 1)
	var species := _plant.species
	var colour := FRESH.lerp(GREEN[species], smoothstep(0.0, 1.0, _year + 0.5 * its if _plant.lives_on() else _plant.grown * 1.4)) * _hue
	colour = colour.lerp(OLD[species], smoothstep(0.0, 0.75, _year + later - TURNS[species] - its * (0.5 if _plant.lives_on() else 0.25)) if _year < 3.5 else 0.0)
	colour = colour.lerp(DRY[species], _plant.withered)
	return colour * lerpf(0.86, 1.12, limbs.own(i, 2))


# The picture of a leaf, from where its stalk is to its tip. How high that is goes by the part, and by how round the leaves of this plant are.
# If it grows on a twig somewhat further off one sees its stalk up to there.
func _add_leaf(part: PlantPictures.Part, number_of_picture: int, limb: Limbs.Limb, tint: Color, slim := 1.0) -> void:
	var from := limb.points[-2]
	var line := Vector2(limb.points[-1].x - from.x, limb.points[-1].y - from.y)
	_add_line(part, number_of_picture, from, limb.points[-1], line.length() * PlantPictures.slimness(part) * slim / 2.0, tint)
	pieces[-1].limb = limb.id
	for i in range(1, limb.points.size() - 1):
		if limb.points[i - 1].distance_to(limb.points[i]) > SHOWS_FROM:
			_add_line(PlantPictures.Part.GRASS, 1, limb.points[i - 1], limb.points[i], LEAF_STALK / 0.42, tint.darkened(0.12))


# A picture that lies along a line in space, so wide from the middle to its side.
func _add_line(part: PlantPictures.Part, number_of_picture: int, from: Vector3, to: Vector3, half: float, tint: Color, of := -1) -> void:
	var line := Vector2(to.x - from.x, to.y - from.y)
	pieces.append(Piece.new(part, number_of_picture, Vector2(from.x, from.y) + line / 2.0, line.angle(), Vector2(line.length() / 2.0, half), Vector2(from.z, to.z), tint))
	pieces[-1].limb = of


# A stem goes straight up. So it only shows once the view tips over, and from above there is nothing to see of it.
func _add_stem(at: Vector2, tall: float, half_width: float, tint: Color, number := 0) -> void:
	pieces.append(Piece.new(PlantPictures.Part.GRASS, 1, at, -PI / 2.0, Vector2(0.002, half_width / 0.42), Vector2(0.0, tall), tint))
	pieces[-1].limb = Limbs.id_of(Limbs.Part.STEM, number)


# A blossom, a disc or a pod where the sim has one, `turned` by this much.
func _add_flat(part: PlantPictures.Part, head: Limbs.Limb, turned: float, tint: Color) -> void:
	var middle := head.point_at(0.5)
	pieces.append(Piece.new(part, 0, Vector2(middle.x, middle.y), turned, Vector2(head.half_width, head.half_width), Vector2(middle.z, middle.z), tint))
	pieces[-1].limb = head.id


func _add_fruit(i: int, size: float) -> void:
	var at := limbs.fruits[i]
	fruits.append(Fruit.new(_plant.crumb(), i, Vector2(at.x, at.y), at.z, size))


# --- The tall ones -----------------------------------------------------------------------------------

func _build_sunflower() -> void:
	_add_stem(Vector2.ZERO, limbs.tall * 1.12, 0.15, _tint(60))
	for leaf in limbs.of_part(Limbs.Part.LEAF):
		_add_leaf(PlantPictures.Part.SUNFLOWER_LEAF, leaf.number, leaf, _tint(leaf.number), _round * lerpf(0.86, 1.06, limbs.own(leaf.number, 4)))
	for stalk in limbs.of_part(Limbs.Part.STALK):
		_add_line(PlantPictures.Part.GRASS, 1, stalk.points[0], stalk.points[-1], stalk.half_width / 0.42, _tint(60 + stalk.number), stalk.id)
	var is_ripe := _year >= Plant.BLOOMS[Plant.Species.SUNFLOWER].y + 0.12 * _plant.own(8)
	var petals := Color(0.78, 0.38, 0.22) if _plant.own(9) < RED_ONES else Color.WHITE.lerp(Color(1.0, 0.9, 0.72), _plant.own(10))
	var colour := petals.lerp(Color(0.66, 0.58, 0.52), _plant.withered) if not is_ripe else Color.WHITE.lerp(Color(0.66, 0.58, 0.52), _plant.withered)
	for head in limbs.of_part(Limbs.Part.HEAD):
		_add_flat(PlantPictures.Part.RIPE_SUNFLOWER if is_ripe else PlantPictures.Part.SUNFLOWER, head, 0.5 * (limbs.own(head.number, 7) - 0.5), colour)
	for i in _plant.hanging():
		_add_fruit(i, 0.085)


func _build_wheat() -> void:
	for stalk in limbs.of_part(Limbs.Part.STEM):
		_add_stem(Vector2(stalk.points[0].x, stalk.points[0].y), stalk.points[-1].z, 0.035, _tint(stalk.number), stalk.number)
	for leaf in limbs.of_part(Limbs.Part.LEAF):
		_add_leaf(PlantPictures.Part.GRASS, floori(leaf.number / 2.0) + leaf.number % 2, leaf, _tint(leaf.number), _round * 1.1)
	_add_ears(PlantPictures.Part.WHEAT_EAR, 0.35)


# Ears on stalks. When their grains have fallen only the stalks are left.
func _add_ears(part: PlantPictures.Part, later: float) -> void:
	for ear in limbs.of_part(Limbs.Part.EAR):
		var colour := _tint(ear.number + 40, later) * 1.08
		if ear.is_empty:
			_add_leaf(PlantPictures.Part.GRASS, ear.number, ear, colour, 0.4)
		else:
			_add_leaf(part, ear.number, ear, colour)


# --- Bushes -------------------------------------------------------------------------------------------

func _build_bush(part: PlantPictures.Part, wood: Color) -> void:
	for stem in limbs.of_part(Limbs.Part.STEM):
		_add_stem(Vector2.ZERO, stem.points[-1].z, stem.half_width, wood * 0.95)
	for twig in limbs.of_part(Limbs.Part.TWIG):
		var is_fork := twig.number >= Limbs.OTHERS_FROM
		_add_leaf(PlantPictures.Part.GRASS, floori((twig.number - Limbs.OTHERS_FROM) / 2.0) + 1 if is_fork else twig.number, twig, wood * 1.06 if is_fork else wood, 0.6 if is_fork else 0.68)
	for leaf in limbs.of_part(Limbs.Part.LEAF):
		_add_leaf(part, leaf.number, leaf, _tint(leaf.number), _round)


# Nuts hang under the outer leaves, two or three together, each in a green cup that dries.
func _hang_nuts() -> void:
	for i in _plant.hanging():
		var at := limbs.fruits[i]
		pieces.append(Piece.new(PlantPictures.Part.HUSK, 0, Vector2(at.x, at.y), i * 1.9, Vector2(0.17, 0.17), Vector2(at.z, at.z), GREEN[Plant.Species.HAZEL].lerp(DRY[Plant.Species.HAZEL], 0.45) * 1.15))
		_add_fruit(i, 0.095)
		fruits[-1].high += 0.04


# Small blossoms all over it, and later berries in the same places, a few together.
func _hang_fruit(blossom: PlantPictures.Part, half: float, blossoms: int, together: int, size: float) -> void:
	var is_bush := _plant.species in [Plant.Species.BLUEBERRY, Plant.Species.RASPBERRY]
	if _plant.is_blooming(_year):
		var when := Plant.BLOOMS[_plant.species]
		var open := smoothstep(when.x, when.x + 0.15, _year) * (1.0 - smoothstep(when.y - 0.15, when.y, _year))
		for i in range(roundi(limbs.about(blossoms) * open) if blossoms > 0 else 0):
			var place := limbs.fruit_place(i, together)
			var up := limbs.canopy(place.length()) * Limbs.BERRIES_AT if is_bush else limbs.tall * 0.98
			pieces.append(Piece.new(blossom, 0, place, i * 1.3, Vector2(half, half), Vector2(up, up), Color.WHITE))
	for i in _plant.hanging():
		_add_fruit(i, size)


# --- Low ones -----------------------------------------------------------------------------------------

func _build_rosette(part: PlantPictures.Part) -> void:
	for leaf in limbs.of_part(Limbs.Part.LEAF):
		_add_leaf(part, leaf.number, leaf, _tint(leaf.number), _round)


# Blossoms on stalks of their own.
func _add_blossoms(part: PlantPictures.Part) -> void:
	for head in limbs.of_part(Limbs.Part.HEAD):
		if head.number < Limbs.OTHERS_FROM:
			_add_stalk(head, 70)
			# They all look the same way up, only a little turned, because they are lit already.
			_add_flat(part, head, 0.9 * (limbs.own(head.number, 15) - 0.5), Color.WHITE.lerp(Color(lerpf(0.86, 1.0, _plant.own(4)), lerpf(0.86, 1.0, _plant.own(5)), 1.0), 0.7))


func _add_stalk(head: Limbs.Limb, tint_from: int) -> void:
	_draw_stalk(limbs.find(head.parent), _tint(head.number % Limbs.OTHERS_FROM + tint_from))


func _draw_stalk(stalk: Limbs.Limb, tint: Color) -> void:
	var length := maxf(Vector2(stalk.points[-1].x, stalk.points[-1].y).length(), 0.02)
	_add_leaf(PlantPictures.Part.GRASS, 1, stalk, tint, 0.045 / maxf(length * 0.1, 0.02))


# On a low plant seeds have stalks of their own.
func _add_seed_stalks() -> void:
	for stalk in limbs.of_part(Limbs.Part.STALK):
		if stalk.number >= Limbs.SEEDS_FROM:
			_draw_stalk(stalk, _tint(stalk.number % Limbs.OTHERS_FROM + 70))


# When a dandelion has bloomed its seeds stand there ready to fly, and then they are gone.
func _add_clocks() -> void:
	for head in limbs.of_part(Limbs.Part.HEAD):
		if head.number >= Limbs.OTHERS_FROM:
			_add_stalk(head, 70)
			_add_flat(PlantPictures.Part.CLOCK, head, limbs.own(head.number - Limbs.OTHERS_FROM, 15) * TAU, Color.WHITE)


func _add_pods() -> void:
	for head in limbs.of_part(Limbs.Part.HEAD):
		if head.number >= Limbs.OTHERS_FROM:
			_add_stalk(head, 70)
			_add_flat(PlantPictures.Part.POPPY_POD, head, 0.4 * limbs.own(head.number - Limbs.OTHERS_FROM, 15), Color.WHITE.lerp(Color(0.8, 0.68, 0.5), maxf(smoothstep(2.0, 2.6, _year), _plant.withered)))


# Strawberries hang on thin stalks that bend down to the ground around the leaves.
func _lay_berries() -> void:
	for i in _plant.hanging():
		var at := limbs.fruits[i]
		var line := Vector2(at.x, at.y)
		_add_line(PlantPictures.Part.GRASS, 1, Vector3(0.0, 0.0, limbs.tall), Vector3(at.x, at.y, 0.3), line.length() * PlantPictures.slimness(PlantPictures.Part.GRASS) * 0.36 / 2.0, _tint(i + 70).lerp(Color(0.62, 0.3, 0.2), 0.35))
		_add_fruit(i, 0.115)
