# sim/border.gd
# Whose ground it is outside, yours or that of the rivals, and the border between the two, which moves (DESIGN.md §9.2).
#
# Ants leave the smell of their colony wherever they walk, and black garden ants keep away from the footprints of others (https://doi.org/10.1111/oik.03332). So the ground around a nest belongs to that nest, and so does whatever its
# ants walk over most. Where one side gives way in a fight the ground around becomes the other's. If nobody does anything about it, it goes back slowly to whoever lives nearer.
#
# On ground of the others workers turn round when they look for food, so what lies there is left to those. And on its own ground an ant is bolder (Brawl).
class_name Border
extends RefCounted

# The keys this class reads from the "border" section of data/tuning.json. Without it there is no border.
const ABOVE_ZERO: Array[String] = ["goes_back_in", "won_reach"]
const ZERO_OR_MORE: Array[String] = ["footprints", "won", "turns_from", "leaves_trail_from"]
# The ground is noted in squares of so many tiles, and looked after so often, in seconds.
const SQUARE := 5.0
const LOOKS_EVERY := 0.5
# How far ahead a worker smells whose ground it comes to, in tiles. And how sharply the ground around a nest belongs to that nest: at this times as far from yours as from theirs it is all theirs.
const FEELS_AHEAD := 3.0
const SHARPNESS := 1.6
# Ground that differs by no more than this smells the same.
const EVEN := 0.001

# After how many seconds without anybody doing anything about it ground belongs to whoever lives nearer again.
var goes_back_in := 1.0
# How much an ant makes it its own in a second, a fight that has been won, and how far around that reaches, in tiles.
var footprints := 0.0
var won := 0.0
var won_reach := 1.0
# How much the others' ground has to be for a worker to turn round that is looking for food, and one that follows a trail. All of it is 1.
var turns_from := 0.0
var leaves_trail_from := 0.0
var is_on := false

# Whose each square is, row by row: 1 is all yours, -1 all theirs, 0 nobody's. Goes up whenever it has been worked out again.
var ground := PackedFloat32Array()
var across := 0
var down := 0
var changes := 0

var _until_look := 0.0


static func is_tuning_valid(own: Dictionary) -> bool:
	return own.is_empty() or TuningCheck.passes("Border", own, ABOVE_ZERO, ZERO_OR_MORE, [])


func retune(own: Dictionary) -> void:
	is_on = not own.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(own[key]))


# How much a place is yours, from 1 to -1, evenly from the middle of one square to the next.
func at(place: Vector2) -> float:
	if ground.is_empty():
		return 0.0
	var spot := place / SQUARE - Vector2(0.5, 0.5)
	var x := clampi(floori(spot.x), 0, across - 1)
	var y := clampi(floori(spot.y), 0, down - 1)
	var right := mini(x + 1, across - 1)
	var below := mini(y + 1, down - 1)
	var share := Vector2(clampf(spot.x - x, 0.0, 1.0), clampf(spot.y - y, 0.0, 1.0))
	return lerpf(lerpf(ground[y * across + x], ground[y * across + right], share.x), lerpf(ground[below * across + x], ground[below * across + right], share.x), share.y)


# One tick of `dt` seconds. `yours` are all of your nests on this land.
func update(yours: Array[World], theirs: World, dt: float) -> void:
	if not is_on:
		return
	var is_new := ground.is_empty()
	if is_new:
		across = ceili(theirs.surface.size.x / SQUARE)
		down = ceili(theirs.surface.size.y / SQUARE)
		ground.resize(across * down)
	_until_look -= dt
	if _until_look > 0.0 and not is_new:
		return
	_until_look = LOOKS_EVERY
	for one in yours:
		for ant in one.surface.ants:
			_tread(ant, footprints * LOOKS_EVERY)
	for ant in theirs.surface.ants:
		_tread(ant, -footprints * LOOKS_EVERY)
	var share := 1.0 if is_new else LOOKS_EVERY / goes_back_in
	var your_holes := PackedVector2Array()
	for one in yours:
		if one == yours[0] or not one.surface.is_wild:  # A young queen of yours who is still looking for a place has no ground yet.
			your_holes.append_array(_holes_of(one))
	var their_holes := _holes_of(theirs)
	for y in range(down):
		for x in range(across):
			var i := y * across + x
			ground[i] = clampf(lerpf(ground[i], _by_distance((Vector2(x, y) + Vector2(0.5, 0.5)) * SQUARE, your_holes, their_holes), share), -1.0, 1.0)
	changes += 1


func _tread(ant: Ant, amount: float) -> void:
	if ant.altitude > 0.0:
		return
	var i := clampi(floori(ant.position.y / SQUARE), 0, down - 1) * across + clampi(floori(ant.position.x / SQUARE), 0, across - 1)
	ground[i] = clampf(ground[i] + amount, -1.0, 1.0)


# Whose a place is if nobody does anything about it, by the holes of both. Where nobody lives any more it is the other's.
static func _by_distance(place: Vector2, your_holes: PackedVector2Array, their_holes: PackedVector2Array) -> float:
	if their_holes.is_empty() or your_holes.is_empty():
		return 0.0 if their_holes.is_empty() == your_holes.is_empty() else (1.0 if their_holes.is_empty() else -1.0)
	var to_you := INF
	for hole in your_holes:
		to_you = minf(to_you, place.distance_to(hole))
	var to_them := INF
	for hole in their_holes:
		to_them = minf(to_them, place.distance_to(hole))
	return clampf((to_them - to_you) / maxf(to_them + to_you, 0.01) * SHARPNESS, -1.0, 1.0)


# Where the entrances of a colony are, or the first of them if every one has fallen in, as SurfaceSim.nearest_entrance() has it. None if the colony is dead.
static func _holes_of(world: World) -> PackedVector2Array:
	var holes := PackedVector2Array()
	if world.colony.is_dead:
		return holes
	for entrance in world.surface.entrances:
		if not entrance.is_fallen_in:
			holes.append(entrance.place)
	if holes.is_empty():
		holes.append(world.surface.entrances[0].place)
	return holes


# Somebody has given way there. `is_yours`: it was one of theirs, so the ground goes to you.
func win(place: Vector2, is_yours: bool, share := 1.0) -> void:
	if not is_on or ground.is_empty():
		return
	var reach := ceili(won_reach / SQUARE)
	var middle := Vector2i((place / SQUARE).floor())
	for y in range(maxi(middle.y - reach, 0), mini(middle.y + reach, down - 1) + 1):
		for x in range(maxi(middle.x - reach, 0), mini(middle.x + reach, across - 1) + 1):
			var off := ((Vector2(x, y) + Vector2(0.5, 0.5)) * SQUARE).distance_to(place)
			var i := y * across + x
			ground[i] = clampf(ground[i] + won * share * maxf(1.0 - off / won_reach, 0.0) * (1.0 if is_yours else -1.0), -1.0, 1.0)
	changes += 1


# Where a worker of one colony goes on that comes to ground of the other, as an angle, or INF if there is nothing in its way. On a trail it dares to go further. `home` is where its hole is: deep in their ground everything
# smells of them alike, and only that shows the way out.
func turns_to(ant: Ant, is_yours: bool, follows_trail: bool, home: Vector2) -> float:
	if not is_on or ground.is_empty():
		return INF
	var side := 1.0 if is_yours else -1.0
	var ahead := ant.position + Vector2.from_angle(ant.wanted_bearing) * FEELS_AHEAD
	var most := leaves_trail_from if follows_trail else turns_from
	var change := (at(ahead) - at(ant.position)) * side
	if at(ahead) * side > -most or change > EVEN:
		return INF
	var way := Vector2(at(ant.position + Vector2(SQUARE, 0.0)) - at(ant.position - Vector2(SQUARE, 0.0)), at(ant.position + Vector2(0.0, SQUARE)) - at(ant.position - Vector2(0.0, SQUARE))) * side
	if way.length() > EVEN:
		return way.angle()
	var homeward := (home - ant.position).angle()
	return homeward if absf(angle_difference(ant.wanted_bearing, homeward)) > PI / 2.0 else INF
