# game/surface_view/herd_shape.gd
# How the aphids on one plant are seen, and a ladybird or its larva that has come to eat them (Aphids, DESIGN.md §10.13, §11.3). PlantRenderer has one
# for each plant with aphids, and lays it over the leaves.
#
# Each aphid sits where the sim says (Aphids.seat). On the side of a stem one sees it from the side, and in the middle of the stem its back. When an ant
# taps it, it lifts its hind part, and the drop that it had there is gone.
class_name HerdShape
extends RefCounted

# From how far the way out of the stem points to whoever looks on one sees their backs, as a cosine.
const SEES_BACK_FROM := 0.8
# Seen end on one is drawn as if it went this way out of the stem instead.
const END_ON := 0.25
# How differently large they are, as shares, and how the young ones that there are most of.
const LARGE := Vector2(0.72, 1.12)
# How far they wag, in radians, and how fast.
const WAGS := 0.07
const WAGS_FAST := 2.2
# How long one lifts its hind part when it is tapped, in seconds.
const LIFTS_FOR := 0.7
# Where its drop hangs, as shares of half its cell: behind it, and out of the stem. And how large that is, in tiles.
const DROP_AT := Vector2(-0.68, 0.36)
const DROP := 0.055
# How fast a ladybird beats its wings, in radians a second, and how far one sees that, as a share. How a larva wriggles.
const BEATS := 70.0
const BEATS_FAR := 0.22
const WRIGGLES := Vector2(0.09, 7.0)
# How fast one turns over that somebody has thrown off, in radians a second.
const ROLLS := 9.0
# What one sees from above of whatever stands there.
const BACK_OF: Dictionary[AphidPictures.Cell, AphidPictures.Cell] = {AphidPictures.Cell.SIDE: AphidPictures.Cell.ABOVE, AphidPictures.Cell.SIDE_LIFTED: AphidPictures.Cell.ABOVE_OTHER,
	AphidPictures.Cell.LADYBIRD_SIDE: AphidPictures.Cell.LADYBIRD_ABOVE, AphidPictures.Cell.LARVA_SIDE: AphidPictures.Cell.LARVA_ABOVE}
# How high the shader can lift something, in tiles. Whatever flies higher is moved up in the picture.
const HIGHEST := PlantRenderer.HIGHEST - 0.1
# A herd that is only eggs: one picture for so many of them.
const EGGS_IN_ONE := 3.0

# Which of them have a drop by now, by their numbers, and which are lifting their hind part and for how much longer, in seconds.
var _has_drop: Dictionary[int, bool] = {}
var _lifts: Dictionary[int, float] = {}
# Where each hunter was before the last tick, and where it is now, by its id, in tiles from the plant.
var _was: Dictionary[int, Vector3] = {}
var _is_now: Dictionary[int, Vector3] = {}
var _seconds := 0.0

var _tile := 1.0
var _corners := PackedVector2Array()
var _colours := PackedColorArray()
var _places := PackedVector2Array()


# A drop: where the aphid sits that has it, how far from there it is seen, in pixels, and whether that is beyond a notch.
class Drop:
	var place: Vector3
	var off: Vector2
	var is_upper: bool

	func _init(where: Vector3, aside: Vector2, is_beyond: bool) -> void:
		place = where
		off = aside
		is_upper = is_beyond


# Once a tick: these are the ones that hunt on its plant.
func ticked(hunters: Array[Aphids.Hunter]) -> void:
	_was = _is_now
	_is_now = {}
	for hunter in hunters:
		_is_now[hunter.id] = hunter.place


func go_on(delta: float) -> void:
	_seconds += delta
	for number: int in _lifts.keys():
		_lifts[number] -= delta
		if _lifts[number] <= 0.0:
			_lifts.erase(number)


# An ant with its jaws here, in tiles from where the plant stands, taps the nearest one that has a drop.
func tap(jaws: Vector3, herd: Aphids.Herd, limb: Limbs.Limb, grown: float) -> void:
	var nearest := INF
	var found := -1
	for number: int in _has_drop:
		var off := Aphids.seat(number, herd, limb, grown)[0].distance_to(jaws)
		if off < nearest:
			nearest = off
			found = number
	if found >= 0:
		_has_drop.erase(found)
		_lifts[found] = LIFTS_FOR


# As many of them have a drop as the sim says: the next one that gets one is any of the others.
func _hand_out_drops(herd: Aphids.Herd) -> void:
	var count := floori(herd.count)
	for number: int in _has_drop.keys():
		if number >= count:
			_has_drop.erase(number)
	while _has_drop.size() > floori(herd.ready):
		_has_drop.erase(_has_drop.keys()[0])
	for turn in range(count):
		if _has_drop.size() >= mini(floori(herd.ready), count):
			return
		var number := (turn * 7 + floori(herd.ready) * 3) % count
		if not _has_drop.has(number) and not _lifts.has(number):
			_has_drop[number] = true


# Draws all of it onto this canvas item, whose origin is where the plant stands. `tile` is how many pixels a tile has. From above, whatever is on an upright
# stem is hidden by what is over it. `is_upper` says of a place whether that is beyond a notch, so that it leans over with the rest (plant.gdshader).
func draw_on(item: RID, herd: Aphids.Herd, hunters: Array[Aphids.Hunter], limb: Limbs.Limb, grown: float, tile: float, is_from_above: bool, blend: float, is_upper: Callable) -> void:
	_tile = tile
	var drops: Array[Drop] = []
	if herd != null and limb != null and not (is_from_above and limb.part == Limbs.Part.STEM):
		_hand_out_drops(herd)
		for number in range(ceili(herd.eggs / EGGS_IN_ONE)):
			var seat := Aphids.seat(number, herd, limb, grown)
			_add_quad(AphidPictures.region((AphidPictures.Cell.EGGS + number % 2) as AphidPictures.Cell), AphidPictures.ACROSS, seat[0], Vector2.ZERO,
				Vector2(AphidPictures.EGGS * tile, 0.0).rotated(number * 1.3), is_upper.call(seat[0]))
		for number in range(floori(herd.count)):
			var seat := Aphids.seat(number, herd, limb, grown)
			var own := (hash(Vector2i(number * 5 + 1, herd.plant_id)) % 991) / 990.0
			var half := AphidPictures.APHID * lerpf(LARGE.x, LARGE.y, own * own)
			var lifts := _lifts.has(number)
			var turned := WAGS * sin(_seconds * WAGS_FAST + own * TAU) + (0.3 * sin(PI * _lifts[number] / LIFTS_FOR) if lifts else 0.0)
			var is_beyond: bool = is_upper.call(seat[0])
			var off := _add(AphidPictures.Cell.SIDE_LIFTED if lifts else AphidPictures.Cell.SIDE, seat[0], seat[1], seat[2], half, is_from_above, is_beyond, turned, herd.is_dark)
			if _has_drop.has(number):
				drops.append(Drop.new(seat[0], off, is_beyond))
	for hunter in hunters:
		if is_from_above and limb != null and limb.part == Limbs.Part.STEM and not hunter.is_off and hunter.lands_in <= 0.0:
			continue
		var now: Vector3 = _is_now.get(hunter.id, hunter.place)
		var before: Vector3 = _was.get(hunter.id, now)
		_add_hunter(hunter, before.lerp(now, blend), is_from_above)
	_lay(item, AphidPictures.PICTURE)
	for drop in drops:
		_add_quad(Rect2(0.0, 0.0, 1.0, 1.0), 1, drop.place, drop.off, Vector2(DROP * tile, 0.0), drop.is_upper)
	_lay(item, DropTexture.get_texture())


func _add_hunter(hunter: Aphids.Hunter, place: Vector3, is_from_above: bool) -> void:
	if hunter.is_larva:
		var rolls := hunter.off_for * ROLLS if hunter.is_off and place.z > 0.0 else 0.0
		_add(AphidPictures.Cell.LARVA_SIDE, place, hunter.up, hunter.ahead, AphidPictures.LARVA, is_from_above, false, WRIGGLES.x * sin(_seconds * WRIGGLES.y + hunter.id) + rolls)
	elif not hunter.is_off and hunter.lands_in <= 0.0:
		_add(AphidPictures.Cell.LADYBIRD_SIDE, place, hunter.up, hunter.ahead, AphidPictures.LADYBIRD, is_from_above, false, 0.05 * sin(_seconds * 5.0 + hunter.id))
	else:
		# In the air one sees it from above, whichever way it flies.
		var goes := hunter.speed if hunter.is_off else -Aphids.COMES_FROM
		var way := (Vector2(goes.x, goes.y) if is_from_above else Climbing.seen(goes)).normalized() * AphidPictures.LADYBIRD * 1.15 * _tile
		var wide := 1.0 - BEATS_FAR * (0.5 + 0.5 * sin(_seconds * BEATS))
		var above := maxf(place.z - HIGHEST, 0.0) * (0.0 if is_from_above else cos(Climbing.LOOKS_DOWN))
		_add_quad(AphidPictures.region(AphidPictures.Cell.LADYBIRD_FLYING), AphidPictures.ACROSS, place, Vector2(0.0, -above * _tile), way, false, way.orthogonal() * wide)


# One that sits here on a stem, with this way out of it, and looks this way. Returns how far from there its drop is seen, in pixels.
func _add(cell: AphidPictures.Cell, place: Vector3, out: Vector3, ahead: Vector3, half: float, is_from_above: bool, is_upper: bool, turned: float, is_dark := false) -> Vector2:
	var way := Vector2(ahead.x, ahead.y) if is_from_above else Climbing.seen(ahead)
	var away := Vector2(out.x, out.y) if is_from_above else Climbing.seen(out)
	if way.length() < END_ON:
		way = away.orthogonal() if away.length() > 0.01 else Vector2.RIGHT
	way = way.normalized()
	var side := away - way * away.dot(way)
	var sees_back := (out.z if is_from_above else Climbing.nearer(out)) >= SEES_BACK_FROM or side.length() < 0.05
	side = side.normalized() if side.length() >= 0.05 else way.orthogonal()
	if sees_back:
		cell = BACK_OF[cell]
	cell = AphidPictures.in_colour(cell, is_dark)
	var middle := (Vector2.ZERO if sees_back else side * half * AphidPictures.FEET) * _tile
	way = way.rotated(turned) * half * _tile
	side = side.rotated(turned) * half * _tile
	_add_quad(AphidPictures.region(cell), AphidPictures.ACROSS, place, middle, way, is_upper, -side)
	return middle + way * DROP_AT.x + side * (0.0 if sees_back else DROP_AT.y)


# A square whose middle is so far from where this place is seen, by which way its picture goes ahead and which way down, in pixels. `cell` is where it is
# in the picture, in cells, of which there are so many beside each other.
func _add_quad(cell: Rect2, across: int, place: Vector3, middle: Vector2, ahead: Vector2, is_upper: bool, down := Vector2.INF) -> void:
	if down == Vector2.INF:
		down = -ahead.orthogonal()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var off := middle + ahead * corner.x + down * corner.y
		_corners.append(Vector2(place.x, place.y) * _tile + off)
		_places.append((cell.position + cell.size * (corner * 0.5 + Vector2(0.5, 0.5))) / across + (PlantRenderer.UPPER if is_upper else Vector2.ZERO))
		# As the shader wants it: how far below its place this corner is seen, and how high up that is.
		_colours.append(Color(off.y, 0.0, 0.0, clampf(place.z, 0.0, HIGHEST) / PlantRenderer.HIGHEST))


func _lay(item: RID, picture: Texture2D) -> void:
	if not _corners.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item, PackedInt32Array(range(_corners.size())), _corners, _colours, _places, PackedInt32Array(), PackedFloat32Array(), picture.get_rid())
	_corners.clear()
	_colours.clear()
	_places.clear()
