# sim/limbs.gd
# What a plant is made of, for whoever climbs it (Climbing, DESIGN.md §10.10): its stems, twigs, leaves and blossoms, each as a line in space,
# and which of them grows out of which. PlantShape (game/) draws them where they are here.
#
# It is worked out from what is the plant's own (Plant.own), always the same for the same plant. Everything is measured in tiles from where it
# comes out of the ground, for a plant that is as large as it gets: x to the right on the map, y toward the south, and z up.
class_name Limbs
extends RefCounted

enum Part { STEM, TWIG, LEAF, STALK, HEAD, EAR }

const GOLDEN_ANGLE := 2.39996
# The numbers of what grows beside the leaves and blossoms of a kind begin here, so that each part of a plant has one of its own.
const OTHERS_FROM := 100
# And the stalks that seeds have on a low plant have these.
const SEEDS_FROM := 200
# How high nuts and berries hang in a bush, as a share of how high its leaves are there.
const NUTS_AT := 0.93
const BERRIES_AT := 0.98
# How wide a leaf of each species is from its middle to its edge, as a share of how long it is.
const LEAF_HALF: Array[float] = [0.03, 0.34, 0.38, 0.25, 0.03, 0.36, 0.34, 0.4, 0.14, 0.42, 0.14, 0.2]
# How far the edge of a leaf of each species is from its middle line, a tenth of its length after the other, as a share of that. This is measured
# in the pictures that they have (PlantPictures): whoever paints new ones with another shape changes this too.
const LEAF_EDGES: Array[Array] = [
	[0.03, 0.035, 0.04, 0.045, 0.045, 0.04, 0.035, 0.03, 0.02, 0.01, 0.0], [0.02, 0.21, 0.33, 0.345, 0.335, 0.29, 0.23, 0.17, 0.1, 0.05, 0.0],
	[0.015, 0.015, 0.195, 0.305, 0.36, 0.37, 0.37, 0.32, 0.235, 0.14, 0.0], [0.015, 0.015, 0.115, 0.175, 0.21, 0.22, 0.21, 0.18, 0.13, 0.07, 0.0],
	[0.03, 0.035, 0.04, 0.045, 0.045, 0.04, 0.035, 0.03, 0.02, 0.01, 0.0], [0.015, 0.015, 0.015, 0.265, 0.395, 0.425, 0.335, 0.18, 0.185, 0.11, 0.0],
	[0.01, 0.01, 0.125, 0.245, 0.17, 0.265, 0.3, 0.14, 0.13, 0.075, 0.0], [0.015, 0.015, 0.18, 0.3, 0.375, 0.39, 0.38, 0.325, 0.26, 0.14, 0.0],
	[0.015, 0.035, 0.03, 0.05, 0.04, 0.06, 0.04, 0.075, 0.15, 0.08, 0.0], [0.015, 0.015, 0.335, 0.41, 0.43, 0.37, 0.18, 0.2, 0.2, 0.15, 0.0],
	[0.02, 0.02, 0.02, 0.02, 0.04, 0.115, 0.165, 0.16, 0.14, 0.085, 0.0], [0.01, 0.01, 0.07, 0.08, 0.093, 0.1, 0.105, 0.113, 0.11, 0.045, 0.0]]
# When less than this is left of a limb that has been cut there is nothing left of it, as a share.
const STUB_FROM := 0.04
# A blossom is a disc. One gets across it on a line that goes from one side to the other, this far, as a share of its half width.
const ACROSS_HEAD := 0.85
# Leaves that grow out of a twig further away than this have a stalk of their own up to there, in tiles.
const HAS_STALK_FROM := 0.12
# Some sunflowers have several small blossoms instead of a large one.
const MANY_HEADED := 0.34


# One of them.
class Limb:
	# What tells it from the others of its plant, all the year round.
	var id := 0
	var part: Limbs.Part
	var number := 0
	# From where it grows out of its parent up to its tip.
	var points := PackedVector3Array()
	var half_width := 0.0
	# What it grows out of: the id of that, or -1 if it comes out of the ground. How far along that one it does, and how far along itself one
	# gets onto it, as shares of their lengths: a blossom sits on its stalk with its middle.
	var parent := -1
	var at := 0.0
	var joins_at := 0.0
	# An ear without any grains left.
	var is_empty := false
	# How much of it is there, as a share of its length: less than 1 if somebody has cut through it (Cutting). Then these are the points that it
	# had before. Or it is a new one that is still small.
	var left := 1.0
	var whole := PackedVector3Array()
	var is_new := false

	func length() -> float:
		var sum := 0.0
		for i in range(1, points.size()):
			sum += points[i - 1].distance_to(points[i])
		return maxf(sum, 0.001)

	# The place so far along it, as a share, and which way it goes there.
	func point_at(share: float) -> Vector3:
		var rest := clampf(share, 0.0, 1.0) * length()
		for i in range(1, points.size()):
			var piece := points[i - 1].distance_to(points[i])
			if rest <= piece or i == points.size() - 1:
				return points[i - 1].lerp(points[i], rest / piece if piece > 0.0 else 0.0)
			rest -= piece
		return points[0]

	func way_at(share: float) -> Vector3:
		var rest := clampf(share, 0.0, 1.0) * length()
		for i in range(1, points.size()):
			var piece := points[i - 1].distance_to(points[i])
			if rest < piece or i == points.size() - 1:
				return points[i - 1].direction_to(points[i])
			rest -= piece
		return Vector3(0.0, 0.0, 1.0)

	# Where the leaf itself begins, after its stalk, as a share of its length.
	func blade_from() -> float:
		return 1.0 - points[-2].distance_to(points[-1]) / length() if points.size() > 2 else 0.0

	# Flat ones have an upper and a lower side, and one gets round them at the tip.
	func is_flat() -> bool:
		return part == Limbs.Part.LEAF or part == Limbs.Part.HEAD or part == Limbs.Part.EAR


var all: Array[Limb] = []
# Where its seeds, nuts or berries are, all that it had when they were ripe: in ears there are none to be seen one by one.
var fruits := PackedVector3Array()
# Where its drops of nectar are (Nectar): on which limb, by its id (x), or -1 if that is not there, how far along it (y), and on which side (z).
var nectaries := PackedVector3Array()
# How far it reaches to every side and up, which way it is turned, and how long its leaves are next to others of its species.
var wide := 0.0
var tall := 0.0
var turn := 0.0
var long := 1.0

# Whether to leave out that it leans over at a notch, and also what has been cut off it (Cutting).
var is_upright := false
var is_uncut := false

var _plant: Plant
var _year := 0.0
var _by_id: Dictionary[int, Limb] = {}


# `year` is how many seasons have gone by since the last winter ended, and `half_width` how far the widest of all plants reach.
static func of(plant: Plant, year: float, half_width: float) -> Limbs:
	var limbs := Limbs.new()
	limbs.build(plant, year, half_width)
	return limbs


# What it would be like if it stood upright, and if nobody had cut anything off it either.
static func straight(plant: Plant, world: World) -> Limbs:
	return _without(plant, world, false)


static func uncut(plant: Plant, world: World) -> Limbs:
	return _without(plant, world, true)


static func _without(plant: Plant, world: World, any_cut: bool) -> Limbs:
	var limbs := Limbs.new()
	limbs.is_upright = true
	limbs.is_uncut = any_cut
	limbs.build(plant, world.seasons().year if world.seasons().is_on else 1.5, world.surface.plants.widest / 2.0)
	return limbs


func build(plant: Plant, year: float, half_width: float) -> void:
	all.clear()
	fruits.clear()
	nectaries.clear()
	_by_id.clear()
	_plant = plant
	_year = year
	wide = half_width * Plant.WIDTHS[plant.species] * plant.stature()
	tall = Plant.HEIGHTS[plant.species] * plant.stature()
	turn = plant.own(1) * TAU
	long = lerpf(0.88, 1.1, plant.own(2))
	match plant.species:
		Plant.Species.GRASS:
			_add_blades()
		Plant.Species.SUNFLOWER:
			_add_sunflower()
		Plant.Species.HAZEL:
			_add_bush(34, 0.52)
			_add_nuts()
		Plant.Species.BLUEBERRY:
			_add_bush(54, 0.42)
			_add_berries(3)
		Plant.Species.RASPBERRY:
			_add_bush(30, 0.6)
			_add_berries(2)
		Plant.Species.WHEAT:
			_add_wheat()
		Plant.Species.STRAWBERRY:
			_add_rosette(17, 0.84, 0.7, 0.36)
			_add_blossoms(5, 0.17, 0.66)
			_add_hanging_berries()
		Plant.Species.VIOLET:
			_add_rosette(15, 0.72, 0.55, 0.45)
			_add_blossoms(7, 0.2, 0.6)
			_add_seeds_on_stalks(3)
		Plant.Species.DANDELION:
			_add_rosette(14, 0.98, 0.25)
			_add_blossoms(4, 0.27, 0.42)
			_add_clocks()
		Plant.Species.CLOVER:
			_add_rosette(26, 0.42, 0.9)
			_add_blossoms(6, 0.17, 0.75)
		Plant.Species.DAISY:
			_add_rosette(15, 0.8, 0.2)
			_add_blossoms(5, 0.24, 0.62)
		Plant.Species.POPPY:
			_add_rosette(12, 0.95, 0.35)
			_add_blossoms(4, 0.36, 0.62)
			_add_pods()
	if Nectar.PLACES[plant.species] > 0:
		_add_nectaries(Nectar.PLACES[plant.species])
	if not plant.cut.is_empty() and not is_uncut:
		_take_off_what_is_cut()
		for i in range(nectaries.size()):
			if find(int(nectaries[i].x)) == null:
				nectaries[i] = Vector3(-1.0, 0.0, 1.0)
	if not plant.tipped.is_empty() and not is_upright:
		_lean_over()


# The first two of a sunflower are on the stem right below the blossom, and all others where a leaf begins, the upper ones first.
func _add_nectaries(count: int) -> void:
	var leaves := of_part(Part.LEAF)
	leaves.sort_custom(func(a: Limb, b: Limb) -> bool: return a.points[-2].z > b.points[-2].z if a.points[-2].z != b.points[-2].z else a.id < b.id)
	for i in range(count):
		if _plant.species == Plant.Species.SUNFLOWER and i < 2:
			nectaries.append(Vector3(id_of(Part.STEM, 0), 0.94 - 0.03 * i, 1 - 2 * i))
			continue
		# Not all of them on neighbouring leaves.
		var leaf := i * 2 + 1 - (2 if _plant.species == Plant.Species.SUNFLOWER else 0)
		if leaf < leaves.size():
			nectaries.append(Vector3(leaves[leaf].id, lerpf(leaves[leaf].blade_from(), 1.0, 0.12), 1))
		else:
			nectaries.append(Vector3(-1.0, 0.0, 1.0))


# Where one of them is in space.
func at_nectary(number: int) -> Vector3:
	var limb := find(int(nectaries[number].x))
	if limb == null:
		return Vector3(0.0, 0.0, -1e3)
	return limb.point_at(nectaries[number].y) + Climbing.out_of(limb, nectaries[number].y) * nectaries[number].z * (limb.half_width if not limb.is_flat() else 0.02)


# The one with this id, or null if it is not there now.
func find(id: int) -> Limb:
	return _by_id.get(id)


func of_part(part: Part) -> Array[Limb]:
	return all.filter(func(limb: Limb) -> bool: return limb.part == part)


static func id_of(part: Part, number: int) -> int:
	return part * 1000 + number


# How far the edge of a leaf is from its middle line, so far along it, both as shares of its length.
static func edge_of_leaf(species: Plant.Species, along: float) -> float:
	var tenth := clampf(along, 0.0, 1.0) * 10.0
	var row := LEAF_EDGES[species]
	return lerpf(row[floori(tenth)], row[ceili(tenth)], fposmod(tenth, 1.0))


# This limb and all that grows out of it, directly or not, beyond so much of its length.
func beyond(id: int, share: float) -> Array[Limb]:
	var found: Array[Limb] = [find(id)]
	for limb in all:
		var up := limb
		while up != null and up.parent != -1:
			if up.parent == id:
				if up.at >= share:
					found.append(limb)
				break
			up = find(up.parent)
	return found


# Where somebody is who has climbed so far from the ground on the way to a place on this limb, in tiles of a plant that is as large as it gets: on which
# limb, by its id (x), how far along it (y), and whether that is the place where it wants to go (z), 1 or 0.
func way_up(to: int, along: float, climbed: float) -> Vector3:
	var chain: Array[Limb] = []
	var one := find(to)
	while one != null:
		chain.push_front(one)
		one = find(one.parent) if one.parent != -1 else null
	for i in range(chain.size()):
		var limb := chain[i]
		var from := limb.joins_at if limb.parent != -1 else 0.0
		var goal := along if i == chain.size() - 1 else chain[i + 1].at
		var way := absf(goal - from) * limb.length()
		if climbed < way:
			return Vector3(limb.id, lerpf(from, goal, climbed / way), 0.0)
		climbed -= way
	return Vector3(to, along, 1.0)


# Whether any of them is so near to this place, in tiles.
func is_near(place: Vector3, within: float) -> bool:
	for limb in all:
		for i in range(5):
			if limb.point_at(i / 4.0).distance_to(place) <= within:
				return true
	return false


# On which limb each seed hangs, by its id: the nearest.
func carriers() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for fruit in fruits:
		var nearest := INF
		var carrier := -1
		for limb in all:
			for i in range(5):
				var off := limb.point_at(i / 4.0).distance_to(fruit)
				if off < nearest:
					nearest = off
					carrier = limb.id
		ids.append(carrier)
	return ids


# Of a limb that has been cut through only the lower part is there, and nothing that grew out of the rest.
func _take_off_what_is_cut() -> void:
	for id: int in _plant.cut:
		var limb := find(id)
		if limb == null:
			continue
		var share: float = _plant.cut[id]
		var gone := beyond(id, share)
		for one in gone:
			if one != limb:
				all.erase(one)
				_by_id.erase(one.id)
		if share <= STUB_FROM:
			all.erase(limb)
			_by_id.erase(id)
			continue
		var points := PackedVector3Array([limb.points[0]])
		var left := share * limb.length()
		for i in range(1, limb.points.size()):
			var piece := limb.points[i - 1].distance_to(limb.points[i])
			points.append(limb.points[i - 1].lerp(limb.points[i], minf(left / maxf(piece, 1e-6), 1.0)))
			left -= piece
			if left <= 0.0:
				break
		limb.whole = limb.points
		limb.points = points
		limb.left = share
		limb.is_new = _plant.regrows.get(id, 0.0) == Cutting.NEW_ONE
		for i in range(nectaries.size()):
			# Beyond the cut there is none any more, and on what is left it is where it was.
			if int(nectaries[i].x) == id:
				nectaries[i] = Vector3(id, nectaries[i].y / share, nectaries[i].z) if nectaries[i].y < share else Vector3(-1.0, 0.0, 1.0)
		for one in all:
			if one.parent == id:
				one.at = minf(one.at / share, 1.0)


# Whatever is beyond a notch leans over at that, or is falling (Cutting).
func _lean_over() -> void:
	for id: int in _plant.tipped:
		var limb := find(id)
		var tipped: Vector4 = _plant.tipped[id]
		if limb == null or tipped.w <= 0.0:
			continue
		var hinge := limb.point_at(tipped.x)
		var to := Vector2(tipped.y, tipped.z)
		var gone := beyond(id, tipped.x)
		var ids := PackedInt32Array()
		for one in gone:
			ids.append(one.id)
		var on := carriers() if not fruits.is_empty() else PackedInt32Array()
		for i in range(fruits.size()):
			if on[i] in ids and (on[i] != id or fruits[i].z > hinge.z):
				fruits[i] = tip_over(fruits[i], hinge, to, tipped.w)
		var bent := PackedVector3Array()
		var done := 0.0
		for i in range(limb.points.size()):
			if i > 0:
				var piece := limb.points[i - 1].distance_to(limb.points[i])
				if done < tipped.x * limb.length() and done + piece >= tipped.x * limb.length():
					bent.append(hinge)
				done += piece
			bent.append(tip_over(limb.points[i], hinge, to, tipped.w) if done > tipped.x * limb.length() else limb.points[i])
		for one in gone:
			if one != limb:
				for i in range(one.points.size()):
					one.points[i] = tip_over(one.points[i], hinge, to, tipped.w)
		limb.points = bent


# Where a place gets to if everything around this hinge has tipped over to that side by so much, in radians. Toward the end it slides off the stub,
# and nothing gets into the ground. The shader of the plants has the same (plant.gdshader).
static func tip_over(place: Vector3, hinge: Vector3, to: Vector2, angle: float) -> Vector3:
	var ahead := Vector2(place.x - hinge.x, place.y - hinge.y).dot(to)
	var up := place.z - hinge.z
	var by := to * (ahead * cos(angle) + up * sin(angle) - ahead)
	return Vector3(place.x + by.x, place.y + by.y, maxf(hinge.z * (1.0 - smoothstep(PI / 3.0, PI / 2.0, angle)) + up * cos(angle) - ahead * sin(angle), 0.02))


# --- What several of them have in common ------------------------------------------------------------

# A number from 0 to 1 that is always the same for this part of this plant.
func own(i: int, which: int) -> float:
	return _plant.own(100 + which * 100 + i)


# How high the leaves of a bush are so far out from its middle: it is round on top.
func canopy(out: float) -> float:
	return tall * (1.0 - 0.62 * pow(minf(out / wide, 1.0), 1.6))


# So many of something, more or fewer.
func about(count: int) -> int:
	return maxi(roundi(count * lerpf(0.75, 1.25, _plant.own(7))), 2)


# How much there is of this leaf now, from 0 to 1. They come and go one by one.
func shown(i: int) -> float:
	var its := own(i, 11) * 0.7
	return smoothstep(its, its + 0.3, _plant.leaves)


func _add(part: Part, number: int, points: Array[Vector3], half_width: float, parent: Limb = null, at := 0.0) -> Limb:
	var limb := Limb.new()
	limb.id = id_of(part, number)
	limb.part = part
	limb.number = number
	limb.points = PackedVector3Array(points)
	limb.half_width = half_width
	limb.parent = parent.id if parent != null else -1
	limb.at = clampf(at, 0.0, 1.0)
	all.append(limb)
	_by_id[limb.id] = limb
	return limb


# A leaf or a blade from this place on, so long this way, from the one height up to the other. It has a stalk of its own if it grows somewhere
# else than out of its parent.
func _add_leaf(part: Part, number: int, from: Vector2, way: float, length: float, high: Vector2, parent: Limb = null, at := 0.0) -> Limb:
	var tip := from + Vector2.from_angle(way) * length
	var points: Array[Vector3] = [_up(from, high.x), _up(tip, high.y)]
	var root := parent.point_at(at) if parent != null else Vector3.ZERO
	if root.distance_to(points[0]) > HAS_STALK_FROM:
		points.push_front(root)
	return _add(part, number, points, length * LEAF_HALF[_plant.species], parent, at)


# A blossom, or whatever is as flat and lies as high, on the tip of its stalk.
func _add_head(number: int, middle: Vector2, high: float, half: float, parent: Limb) -> Limb:
	var reach := Vector2(half * ACROSS_HEAD, 0.0)
	var limb := _add(Part.HEAD, number, [_up(middle - reach, high), _up(middle + reach, high)], half, parent, 1.0)
	limb.joins_at = 0.5
	return limb


func _add_stalk(number: int, to: Vector2, high: float) -> Limb:
	return _add(Part.STALK, number, [_up(Vector2.ZERO, 0.05), _up(to, high)], 0.02)


static func _up(place: Vector2, high: float) -> Vector3:
	return Vector3(place.x, place.y, high)


# --- The tall ones -----------------------------------------------------------------------------------

func _add_sunflower() -> void:
	var stem := _add(Part.STEM, 0, [Vector3.ZERO, Vector3(0.0, 0.0, tall)], 0.15)
	var count := about(9)
	for i in range(count):
		var up := (i + 0.6) / count
		var length := wide * lerpf(0.98, 0.66, up) * lerpf(0.88, 1.0, own(i, 3))
		# Dry leaves hang down.
		var tip := up * tall * lerpf(1.0, 0.35, _plant.limpness()) - 0.1
		var high := Vector2(up * tall * 0.86, maxf(tip, 0.1))
		_add_leaf(Part.LEAF, i, Vector2.from_angle(turn + i * GOLDEN_ANGLE) * 0.06, turn + i * GOLDEN_ANGLE, length * lerpf(1.0, 0.72, _plant.limpness()), high, stem, high.x / tall)
	var from := Plant.BLOOMS[Plant.Species.SUNFLOWER]
	if _plant.grown < Plant.BLOOMS_FROM or _year < from.x * 0.8:
		return
	var opened := lerpf(0.35, 1.0, smoothstep(from.x * 0.8, from.x + 0.15, _year))
	# Where each blossom is, and how large, in shares of how wide the plant is.
	var heads: Array[Vector3] = [Vector3(0.0, 0.0, 0.56)]
	if _plant.own(11) < MANY_HEADED:
		heads = [Vector3(0.0, 0.0, 0.36)]
		for i in range(3 + roundi(_plant.own(12) * 2.0)):
			var at := Vector2.from_angle(turn + i * TAU / 4.6) * 0.52
			heads.append(Vector3(at.x, at.y, lerpf(0.22, 0.31, own(i, 5))))
	var highs := PackedFloat32Array()
	for i in range(heads.size()):
		var middle := Vector2(heads[i].x, heads[i].y) * wide
		var high := tall * (1.0 if i == 0 else lerpf(0.78, 0.93, own(i, 6)))
		highs.append(high)
		var carries := stem
		if i > 0:
			carries = _add(Part.STALK, i, [stem.point_at(0.62), _up(middle, high)], 0.05, stem, 0.62)
		_add_head(i, middle, high, wide * heads[i].z * opened, carries)
	# Its seeds sit in the discs, the outer ones first.
	var places := maxi(_plant.full, 1)
	for i in range(_plant.full):
		var head := heads[i % heads.size()]
		var its := floori(i / float(heads.size()))
		var of_them := ceilf(places / float(heads.size()))
		var out := sqrt(1.0 - (its + 0.5) / of_them * 0.94) * 0.46 * wide * head.z * opened
		fruits.append(_up(Vector2(head.x, head.y) * wide + Vector2.from_angle(its * GOLDEN_ANGLE + turn) * out, highs[i % heads.size()] + 0.05))


# A tuft: blades from one place all round, and in summer some with ears.
func _add_blades() -> void:
	for i in range(about(30)):
		var way := turn + i * GOLDEN_ANGLE + 0.3 * (own(i, 6) - 0.5)
		_add_leaf(Part.LEAF, i, Vector2.from_angle(way) * 0.05, way, wide * long * lerpf(0.62, 0.96, own(i, 7)), Vector2(0.1, tall * lerpf(0.35, 0.85, own(i, 8))))
	if _plant.grown >= Plant.BLOOMS_FROM and _year >= 0.95:
		_add_ears(about(7), 0.04, [])


# Stalks that stand upright in a small patch, each with an ear.
func _add_wheat() -> void:
	var count := about(15)
	var stalks: Array[Limb] = []
	for i in range(count):
		var at := Vector2.from_angle(turn + i * GOLDEN_ANGLE) * wide * 0.42 * sqrt((i + 0.5) / count)
		var high := tall * lerpf(0.8, 1.0, own(i, 5))
		stalks.append(_add(Part.STEM, i, [_up(at, 0.0), _up(at, high)], 0.035))
		for k in range(2):
			_add_leaf(Part.LEAF, i * 2 + k, at, turn + i * 1.7 + k * 2.6, wide * long * lerpf(0.55, 0.8, own(i * 2 + k, 7)), Vector2(tall * 0.25, tall * lerpf(0.4, 0.7, own(i, 8))),
				stalks[i], tall * 0.25 / high)
	if _plant.grown >= Plant.BLOOMS_FROM and _year >= 0.9:
		_add_ears(count, 0.42, stalks)


# Ears, on stalks if there are any. When their grains have fallen only the stalks are left.
func _add_ears(count: int, spread: float, stalks: Array[Limb]) -> void:
	var full := count if _plant.full == 0 or not _plant.has_carried else ceili(count * _plant.seeds / float(_plant.full))
	var opened := smoothstep(0.9, 1.3, _year)
	for i in range(count):
		var at := Vector2.from_angle(turn + i * GOLDEN_ANGLE) * wide * spread * sqrt((i + 0.5) / count)
		var way := (turn + i * TAU / count + 0.4 * (own(i, 17) - 0.5)) if stalks.is_empty() else at.angle() + 0.9 * (own(i, 17) - 0.5)
		var length := wide * (lerpf(0.86, 1.06, own(i, 18)) if stalks.is_empty() else lerpf(0.72, 0.92, own(i, 18))) * opened
		var high := Vector2(tall * (0.1 if stalks.is_empty() else 0.9), tall)
		if i >= full:
			length *= 0.8
			high = Vector2(tall * 0.5, tall * 0.9)
		var ear := _add_leaf(Part.EAR, i, at, way, length, high, stalks[i] if not stalks.is_empty() else null, high.x / stalks[i].points[-1].z if not stalks.is_empty() else 0.0)
		ear.is_empty = i >= full


# --- Bushes -------------------------------------------------------------------------------------------

# One stem in the middle, a few from the same place that lean out and fork, and leaves all over them.
func _add_bush(count: int, leaf: float) -> void:
	_add(Part.STEM, 0, [Vector3.ZERO, Vector3(0.0, 0.0, tall * 0.92)], Plant.STEMS[_plant.species] * 0.5)
	var twigs := about(8)
	for i in range(twigs):
		var way := turn + i * TAU / twigs + 0.5 * (own(i, 6) - 0.5)
		var length := wide * lerpf(0.72, 0.94, own(i, 7))
		var twig := _add(Part.TWIG, i, [_up(Vector2.from_angle(way) * 0.05, 0.15), _up(Vector2.from_angle(way) * (0.05 + length), canopy(0.05 + length) * 0.9)], 0.05)
		var forks_at := lerpf(0.34, 0.5, own(i, 8))
		for side: int in [0, 1]:
			var its_way := way + (side * 2 - 1) * lerpf(0.4, 0.75, own(i, 10))
			var root := twig.point_at(forks_at)
			var tip := Vector2(root.x, root.y) + Vector2.from_angle(its_way) * length * 0.5
			_add(Part.TWIG, OTHERS_FROM + i * 2 + side, [root, _up(tip, canopy(tip.length()) * 0.92)], 0.035, twig, forks_at)
	var wood := all.duplicate()
	var many := about(count)
	for i in range(many):
		var size := shown(i)
		if size <= 0.02:
			continue
		var out := sqrt((i + 0.4) / many) * wide * 0.78
		var way := turn + i * GOLDEN_ANGLE
		var up := canopy(out) * lerpf(0.84, 1.0, own(i, 12))
		var length := wide * leaf * long * lerpf(0.82, 1.1, own(i, 13)) * size
		var from := Vector2.from_angle(way) * maxf(out - length * 0.42, 0.02)
		var nearest := _nearest_on(wood, _up(from, up))
		_add_leaf(Part.LEAF, i, from, way + (own(i, 14) - 0.5) * 1.7, length, Vector2(up, up - 0.12), nearest[0], nearest[1])


# Which of these stems and twigs a leaf grows out of, and how far along that, as a share: the nearest below it, because leaves reach up.
func _nearest_on(wood: Array[Limb], place: Vector3) -> Array:
	var found: Limb = wood[0]
	var at := 0.0
	var nearest := INF
	for limb in wood:
		var from := limb.points[0]
		var line := limb.points[-1] - from
		# A stalk goes up at least as steeply as this, so it begins a little lower than right beside the leaf.
		var share := clampf((place - Vector3(0.0, 0.0, 0.25) - from).dot(line) / line.length_squared(), 0.25, 1.0)
		var distance := (from + line * share).distance_to(place)
		if distance < nearest:
			nearest = distance
			found = limb
			at = share
	return [found, at]


# Nuts hang between the outer leaves, two or three together.
func _add_nuts() -> void:
	for i in range(_plant.full):
		var bunch := floori(i / 2.0)
		var place := Vector2.from_angle(bunch * GOLDEN_ANGLE + turn + 0.7) * wide * lerpf(0.34, 0.8, own(bunch, 15)) + Vector2.from_angle(i * 2.9 + bunch) * 0.12
		fruits.append(_up(place, canopy(place.length()) * NUTS_AT))


# Berries, a few together, all over it.
func _add_berries(together: int) -> void:
	for i in range(_plant.full):
		var place := fruit_place(i, together)
		fruits.append(_up(place, canopy(place.length()) * BERRIES_AT))


# On a low plant each few seeds have a stalk of their own, as long as any of them are left.
func _add_seeds_on_stalks(together: int) -> void:
	var hanging := _plant.hanging()
	for i in range(_plant.full):
		var bunch := floori(i / float(together))
		if i % together == 0 and range(i, i + together).any(func(k: int) -> bool: return k in hanging):
			var middle := Vector2.from_angle(bunch * GOLDEN_ANGLE + 1.1 + turn) * wide * lerpf(0.2, 0.78, own(bunch, 16))
			_add_stalk(SEEDS_FROM + bunch, middle, tall * 0.94)
		fruits.append(_up(fruit_place(i, together), tall * 0.98))


# Where the blossoms are, and later the berries.
func fruit_place(i: int, together: int) -> Vector2:
	var bunch := floori(i / float(together))
	return Vector2.from_angle(bunch * GOLDEN_ANGLE + 1.1 + turn) * wide * lerpf(0.2, 0.78, own(bunch, 16)) + Vector2.from_angle(i * 2.1 + bunch) * 0.13


# --- Low ones -----------------------------------------------------------------------------------------

# Leaves from one place close to the ground, all round, the inner ones higher and shorter: the innermost by `shortest`.
func _add_rosette(count: int, length: float, rises: float, shortest := 0.58) -> void:
	var many := about(count)
	for i in range(many):
		var size := shown(i)
		if size <= 0.02:
			continue
		var inner := i / float(many)
		var way := turn + i * GOLDEN_ANGLE + 0.35 * (own(i, 6) - 0.5)
		var from := wide * (0.03 if length > 0.6 else 0.62 * sqrt(1.0 - inner) - length * 0.35)
		_add_leaf(Part.LEAF, i, Vector2.from_angle(way) * maxf(from, 0.02), way + (0.0 if length > 0.6 else 1.4 * (own(i, 14) - 0.5)),
			wide * length * long * lerpf(1.0, shortest, inner) * lerpf(0.86, 1.04, own(i, 7)) * size, Vector2(0.05 + 0.3 * inner, tall * rises * lerpf(0.25, 0.8, inner)))


# Blossoms on stalks of their own, which open and wither one after the other. `half` is half of what each is wide, in tiles, and `out` how
# far they stand from the middle at the most.
func _add_blossoms(count: int, half: float, out: float) -> void:
	if _plant.grown < Plant.BLOOMS_FROM or _plant.is_dying:
		return
	var when := Plant.BLOOMS[_plant.species]
	for i in range(about(count)):
		var its := (when.y - when.x) * 0.35 * own(i, 9)
		var open := smoothstep(when.x + its * 0.8, when.x + its * 0.8 + 0.1, _year) * (1.0 - smoothstep(when.y - its - 0.06, when.y - its, _year))
		if open <= 0.03:
			continue
		var at := blossom_place(i, out)
		var high := tall * lerpf(0.78, 1.0, own(i, 10))
		_add_head(i, at, high, half * lerpf(0.84, 1.14, own(i, 13)) * open * _plant.stature(), _add_stalk(i, at, high))


func blossom_place(i: int, out: float) -> Vector2:
	return Vector2.from_angle(turn + 0.8 + i * GOLDEN_ANGLE) * wide * out * sqrt(0.15 + 0.85 * own(i, 12))


# When a dandelion has bloomed its seeds stand there ready to fly, and then they are gone.
func _add_clocks() -> void:
	if _plant.grown < Plant.BLOOMS_FROM:
		return
	for i in range(about(4)):
		var from := 0.8 + 0.4 * own(i, 9)
		var open := smoothstep(from, from + 0.12, _year) * (1.0 - smoothstep(from + 0.45, from + 0.55, _year))
		if open > 0.03:
			_add_head(OTHERS_FROM + i, blossom_place(i, 0.5), tall, 0.27 * open, _add_stalk(OTHERS_FROM + i, blossom_place(i, 0.5), tall))


func _add_pods() -> void:
	if _plant.grown < Plant.BLOOMS_FROM or _year < 1.45:
		return
	for i in range(about(4)):
		var ripe := smoothstep(1.45 + 0.2 * own(i, 9), 1.75, _year)
		if ripe > 0.03:
			_add_head(OTHERS_FROM + i, blossom_place(i, 0.62), tall, 0.13 * ripe, _add_stalk(OTHERS_FROM + i, blossom_place(i, 0.62), tall))


# Strawberries hang on thin stalks that bend down to the ground around the leaves.
func _add_hanging_berries() -> void:
	for i in range(_plant.full):
		var place := Vector2.from_angle(turn + i * GOLDEN_ANGLE + 0.4) * wide * lerpf(0.72, 0.96, own(i, 16))
		fruits.append(_up(place, 0.2 + 0.15 * own(i, 17)))
