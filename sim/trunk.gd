# sim/trunk.gd
# The foot of a tree at the edge of the surface (DESIGN.md §10.9). To an ant a tree is as wide as a house, so its middle lies far outside the
# map. What there is of it is a wall of bark along a part of the edge, and roots that reach onto the ground from there.
#
# Ants climb over its roots, as they do over stones (Obstacle). So those have a height, which is worked out once, on a grid finer than the
# tiles. Up the bark nobody gets.
class_name Trunk
extends RefCounted

enum Kind { OAK, PINE }

# What WorldState leaves out, because it is worked out again.
const NOT_KEPT: Array[String] = ["_heights", "_area"]
# How thick the trunk is, from its middle to the bark, in tiles.
const THICK := Vector2(21.0, 26.0)
# Of the roots of an oak and of a pine: how many there are, how long each is, how wide at the trunk, from the middle to the side, in tiles,
# how high its back is, as a share of that, and how likely it is to fork. A pine has fewer of them, which lie flatter.
const ROOTS: Array[int] = [7, 5]
const LONG: Array[Vector2] = [Vector2(9.0, 16.0), Vector2(11.0, 19.0)]
const WIDE: Array[Vector2] = [Vector2(1.7, 2.9), Vector2(1.3, 2.1)]
const HIGH: Array[float] = [0.85, 0.62]
const FORKS: Array[float] = [0.75, 0.4]
# How wide each is at its tip, and how round its back is (Obstacle.EDGE_EASED).
const TIP := 0.2
const EASED := 0.3
# A branch of one is so much thinner and shorter, turns off by so much, in radians, and comes after so much of the way.
const FORK_THINNER := 0.68
const FORK_SHORTER := 0.6
const FORK_TURNS := Vector2(0.45, 0.85)
const FORK_AT := Vector2(0.25, 0.5)
# A root is told in steps of so many tiles, begins so far inside the bark, and bends by no more than this from one to the next, in radians.
const STEP := 1.0
const BEGINS_INSIDE := 2.5
const BENDS := 0.13
const BENDS_MORE := 0.06
# At the bark the ground goes up to it, over so many tiles, and by so many.
const SKIRT := 2.4
const SKIRT_HIGH := 1.5
# There are so many places with a height for every tile, each way.
const FINE := 3
# The middle of an ant stays so far from the bark, in tiles.
const HALF_ANT := 0.35
# No root comes closer than this to the line on which entrances open.
const FROM_OPENINGS := 9.0

var kind: Kind
# Its middle, outside the map, and how far the bark is from there.
var middle: Vector2
var radius: float
# At which edge of the map it stands: how far down that is, and which way leads onto the map from there.
var edge: float
var inward: Vector2
# For every root the places along it, from inside the bark to its tip: x and y, and how far it reaches to either side there (z).
var roots: Array[PackedVector3Array] = []

# How high every place on the grid is, row by row, and which tiles that is for.
var _heights := PackedFloat32Array()
var _area := Rect2i()


# One whose bark `sticks_out` so far onto a map of this size, in the north or in the south.
static func grow(of: Kind, size: Vector2, is_north: bool, sticks_out: float, chance: Rng) -> Trunk:
	var trunk := Trunk.new()
	trunk.kind = of
	trunk.radius = chance.float_between(THICK.x, THICK.y)
	trunk.edge = 0.0 if is_north else size.y
	trunk.inward = Vector2.DOWN if is_north else Vector2.UP
	trunk.middle = Vector2(size.x * chance.float_between(0.28, 0.72), trunk.edge) - trunk.inward * (trunk.radius - sticks_out)
	# As far round to either side as there is bark on the map.
	var side := acos(clampf((trunk.radius - sticks_out) / trunk.radius, 0.0, 1.0)) * 1.05
	for i in range(ROOTS[of]):
		var turn := lerpf(-side, side, (i + chance.float_between(0.2, 0.8)) / ROOTS[of])
		trunk._put_out(trunk.middle + trunk.inward.rotated(turn) * (trunk.radius - BEGINS_INSIDE), trunk.inward.rotated(turn * 1.15),
			chance.float_between(WIDE[of].x, WIDE[of].y), chance.float_between(LONG[of].x, LONG[of].y) + BEGINS_INSIDE, size.y / 2.0 - FROM_OPENINGS, true, chance)
	return trunk


# A root from this place on, no further than `furthest` from the edge of the map, and perhaps a branch of it.
func _put_out(place: Vector2, way: Vector2, wide: float, long: float, furthest: float, may_fork: bool, chance: Rng) -> void:
	var points := PackedVector3Array()
	var bend := 0.0
	var forks_at := chance.float_between(FORK_AT.x, FORK_AT.y) if may_fork and chance.next_float() < FORKS[kind] else INF
	var walked := 0.0
	while walked <= long and absf(place.y - edge) <= furthest:
		var share := walked / long
		var half := lerpf(wide, TIP, pow(share, 0.7))
		points.append(Vector3(place.x, place.y, half))
		if share >= forks_at:
			forks_at = INF
			var turn := chance.float_between(FORK_TURNS.x, FORK_TURNS.y) * (1.0 if chance.next_float() < 0.5 else -1.0)
			_put_out(place, way.rotated(turn), half * FORK_THINNER, long * FORK_SHORTER, furthest, false, chance)
			way = way.rotated(-turn * 0.4)
		bend = clampf(bend + chance.float_between(-BENDS_MORE, BENDS_MORE), -BENDS, BENDS)
		way = way.rotated(bend)
		place += way * STEP
		walked += STEP
	if points.size() > 1:
		roots.append(points)


# How far a place is from its bark, in tiles. Below 0 is inside.
func distance_to(place: Vector2) -> float:
	return place.distance_to(middle) - radius


# How high the ground is there, in tiles: a root, or where it goes up to the bark. Anywhere else it is 0.
func height_at(place: Vector2) -> float:
	if _heights.is_empty():
		_work_out_heights()
	if not is_near(place):
		return 0.0
	# Between four places on the grid.
	var at := (place - Vector2(_area.position)) * FINE - Vector2(0.5, 0.5)
	var from := Vector2i(at.floor())
	var share := at - at.floor()
	return lerpf(lerpf(_height(from.x, from.y), _height(from.x + 1, from.y), share.x),
		lerpf(_height(from.x, from.y + 1), _height(from.x + 1, from.y + 1), share.x), share.y)


# How steeply it goes up for an ant at this place that walks `way`, in tiles up for every tile ahead.
func rise(place: Vector2, way: Vector2) -> float:
	var half := way * Obstacle.FEET_APART / 2.0
	return (height_at(place + half) - height_at(place - half)) / Obstacle.FEET_APART


# Whether there may be any of it at a place, so that nobody further off has to look any closer.
func is_near(place: Vector2) -> bool:
	if _heights.is_empty():
		_work_out_heights()
	return Rect2(_area).has_point(place)


# Whether there is nothing of it within `gap` tiles.
func is_clear(place: Vector2, gap: float) -> bool:
	if distance_to(place) < gap + SKIRT:
		return false
	for root in roots:
		for k in range(1, root.size()):
			var from := Vector2(root[k - 1].x, root[k - 1].y)
			var line := Vector2(root[k].x, root[k].y) - from
			var along := clampf((place - from).dot(line) / line.length_squared(), 0.0, 1.0)
			# The heights are told on a grid, so each root is seen a little wider than it is.
			if place.distance_to(from + line * along) < gap + lerpf(root[k - 1].z, root[k].z, along) + 1.0 / FINE:
				return false
	return true


# This place, or if that is up the bark the nearest beside it. Whoever comes up against that, on its way to `bearing`, goes along it as
# fast as it would have gone on.
func beside(place: Vector2, bearing := INF) -> Vector2:
	var off := place - middle
	var gap := radius + HALF_ANT
	if off.length_squared() >= gap * gap:
		return place
	var out := off.normalized()
	if bearing != INF:
		var side := 1.0 if out.cross(Vector2.from_angle(bearing)) >= 0.0 else -1.0
		out = out.rotated(side * (gap - off.length()) / gap)
	return middle + out * gap


# Somewhere under its leaves, no further than `crown` tiles from the bark. Vector2.INF if that is not on the map, or a root is there.
func under_crown(crown: float, size: Vector2, margin: float, gap: float, rng: Rng) -> Vector2:
	var way := inward.rotated(rng.float_between(-1.0, 1.0))
	var place := middle + way * (radius + SKIRT + rng.next_float() * maxf(crown - SKIRT, 0.0))
	return place if Rect2(Vector2.ZERO, size).grow(-margin).has_point(place) and is_clear(place, gap) else Vector2.INF


# How much of its leaves is above a place: 1 at the bark, and 0 from `crown` tiles away.
func cover(place: Vector2, crown: float) -> float:
	return 1.0 - smoothstep(crown * 0.35, crown, distance_to(place))


func _height(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= _area.size.x * FINE or y >= _area.size.y * FINE:
		return 0.0
	return _heights[y * _area.size.x * FINE + x]


func _work_out_heights() -> void:
	var around := Rect2(middle + inward * radius, Vector2.ZERO)
	for root in roots:
		for point in root:
			around = around.merge(Rect2(point.x - point.z, point.y - point.z, point.z * 2.0, point.z * 2.0))
	# The bark itself reaches further to both sides, along the edge of the map.
	var half := sqrt(maxf(radius * radius - pow(absf(edge - middle.y), 2.0), 0.0)) + SKIRT
	around = around.merge(Rect2(middle.x - half, edge, half * 2.0, 0.0))
	_area = Rect2i(around.grow(1.0))
	_area.size += Vector2i.ONE
	_heights.resize(_area.size.x * _area.size.y * FINE * FINE)
	var across := _area.size.x * FINE
	for i in range(_heights.size()):
		var gap := distance_to(_place_of(i % across, floori(i / float(across))))
		_heights[i] = SKIRT_HIGH * pow(clampf(1.0 - gap / SKIRT, 0.0, 1.0), 2.0)
	for root in roots:
		for k in range(1, root.size()):
			_raise(root[k - 1], root[k], across)


# A piece of a root, as high as it is above everything else there.
func _raise(from: Vector3, to: Vector3, across: int) -> void:
	var start := Vector2(from.x, from.y)
	var line := Vector2(to.x, to.y) - start
	var reach := maxf(from.z, to.z)
	var box := Rect2(start, Vector2.ZERO).expand(start + line).grow(reach)
	var first := Vector2i(((box.position - Vector2(_area.position)) * FINE).floor()).max(Vector2i.ZERO)
	var last := Vector2i(((box.end - Vector2(_area.position)) * FINE).ceil()).min(_area.size * FINE - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var place := _place_of(x, y)
			var along := clampf((place - start).dot(line) / line.length_squared(), 0.0, 1.0)
			var half := lerpf(from.z, to.z, along)
			var out := place.distance_to(start + line * along) / half
			if out < 1.0:
				var up := sqrt(1.0 - out * out)
				_heights[y * across + x] = maxf(_heights[y * across + x], HIGH[kind] * half * (up - EASED * log((up + EASED) / EASED)))


func _place_of(x: int, y: int) -> Vector2:
	return Vector2(_area.position) + Vector2(x + 0.5, y + 0.5) / FINE
