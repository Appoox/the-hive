# game/brood_pictures.gd
# The pictures of eggs, larvae and pupae (DESIGN.md §8.2, §11.3), all in one picture that tools/draw_art.gd has drawn. A larva is straight in it, and gets bent here:
# it lies on its belly and holds its head up, higher when it is hungry.
#
# Whoever draws them gathers them in here and calls put() at the end, so that all of them are drawn in one go. It needs texture_filter
# LINEAR_WITH_MIPMAPS.
class_name BroodPictures
extends RefCounted

# Which cell of the picture is what. All of them have their heads to the right.
enum Cell { EGG, EGG_OTHER, EGG_THIRD, EGG_FOURTH, YOUNG, GROWN, FED, NOTHING, PUPA, PUPA_WITH_EYES, PUPA_AMBER, PUPA_READY }

const PICTURE := preload("res://game/pictures/brood.png")
const ACROSS := 4
const EGGS := 4
const PUPAE := 4
# Half a cell, measured as half the length of a body, and how much of that to each side of the middle line there is anything at all.
const REACH := 1.14
const HALF_HIGH := 0.75
# Half a larva's length in tiles, when it has just been laid and when it is grown. One that becomes a queen is larger.
const SMALLEST := 0.17
const LARGEST := 0.4
const ROYAL_LARGER := 1.3
# How thick it is in the picture, as a share of that, and how much thinner its head end is than the other.
const THICKNESS := 0.57
const TAPER := 0.45
# A pupa is so thick, and an egg.
const PUPA_THICKNESS := 0.34
const EGG_THICKNESS := 0.6
# From which size on a larva has rings and hairs, as a share of a grown one: it takes from the first to the second until one sees them all.
const GETS_RINGS := Vector2(0.3, 0.6)
# How far its head end and its tail are bent up, in radians, and where along it the one ends and the other begins.
const HEAD_UP := 0.75
const TAIL_UP := 0.22
const BENDS_AT := -0.15
# It is laid out in so many pieces along its length.
const PIECES := 9
# How high a pupa is in the picture above its middle line, and below it, at places that are as far apart from its tail to its head, all as shares of half its length. That
# is for the edge around one in the jaws of the player's ant (draw_edge).
const PUPA_ABOVE: Array[float] = [0.0, 0.22, 0.29, 0.33, 0.34, 0.32, 0.27, 0.2, 0.2, 0.23, 0.24, 0.24, 0.2, 0.2, 0.2, 0.15, 0.0]
const PUPA_BELOW: Array[float] = [0.0, 0.21, 0.28, 0.32, 0.33, 0.31, 0.27, 0.28, 0.27, 0.29, 0.28, 0.3, 0.28, 0.29, 0.28, 0.24, 0.0]
# That edge is laid out in so many steps along it.
const EDGE_STEPS := 24
# What a hungry one looks like (DESIGN.md §11.2): paler and thinner, by up to this much when it starves. And one in the frost.
const STARVED := Color(0.76, 0.76, 0.76)
const STARVED_THINNER := 0.45
const FROZEN := Color(0.72, 0.84, 1.0)
const FROZEN_FOR := 15.0  # seconds until it looks like that


# What one of them looks like at the moment.
class Look:
	var number := 0
	var stage := Colony.Stage.LARVA
	var half := LARGEST  # half its length, in tiles
	var size := 1.0  # as a share of a grown one
	var pupa_share := 0.0
	var hunger := 0.0
	var fed := 1.0  # how much there is in its belly, from 0 to 1
	var frost := 0.0


	# `fattened` is how much of what makes it a queen it has had already, from 0 to 1 (Rearing).
	static func of(larva: Colony.Larva, colony: Colony, fattened := 0.0) -> Look:
		var look := Look.new()
		look.number = larva.id
		look.stage = colony.stage_of(larva)
		look.size = colony.size_share(larva)
		look.half = lerpf(SMALLEST, LARGEST, look.size) * lerpf(1.0, ROYAL_LARGER, look.size * (1.0 if larva.is_royal and larva.pieces == 0 else fattened))
		look.pupa_share = colony.pupa_share(larva)
		look.hunger = colony.hunger_share(larva)
		look.fed = 1.0 - smoothstep(0.0, 0.5, look.hunger)
		look.frost = smoothstep(0.0, FROZEN_FOR, larva.frozen_for)
		return look


	# As a colour that is laid over the picture.
	func tint() -> Color:
		return Color.WHITE.lerp(STARVED, hunger).lerp(FROZEN, frost)


	# Half its thickness, as a share of half its length.
	func thickness() -> float:
		if stage == Colony.Stage.EGG:
			return EGG_THICKNESS
		return PUPA_THICKNESS if stage == Colony.Stage.PUPA else THICKNESS * (1.0 - STARVED_THINNER * hunger)


var _order := PackedInt32Array()
var _corners := PackedVector2Array()
var _places := PackedVector2Array()
var _tints := PackedColorArray()
# The middle line of the larva that is being laid out, from its tail to its head, and which way is up from there, both measured as half its length.
var _line := PackedVector2Array()
var _up := PackedVector2Array()


# Lays one of them out. `middle` is its middle, `ahead` goes from there to its head and is half its length, and `down` is as long and goes to its belly, all in
# pixels. If `is_lying`, `middle` is where it touches the ground instead. `lifts` bends a larva's head up further, in radians. Of `breathes` one sees that it lives:
# it gets a little thicker and thinner along it as that goes on. What of it is further back than `from`, measured as half its length, is left out. Returns where
# its mouth is.
func add(look: Look, middle: Vector2, ahead: Vector2, down: Vector2, lifts := 0.0, breathes := 0.0, is_lying := true, from := -REACH) -> Vector2:
	if is_lying and look.stage != Colony.Stage.LARVA:
		middle -= down * look.thickness()
	match look.stage:
		Colony.Stage.EGG:
			_add_cell(posmod(look.number, EGGS), middle, ahead, down, look.tint())
			return middle + ahead * 0.9
		Colony.Stage.PUPA:
			# One look goes over into the next.
			var at := clampf(look.pupa_share, 0.0, 1.0) * (PUPAE - 1.0)
			var first := mini(floori(at), PUPAE - 2)
			_add_cell(Cell.PUPA + first, middle, ahead, down, look.tint())
			_add_cell(Cell.PUPA + first + 1, middle, ahead, down, Color(look.tint(), smoothstep(0.0, 1.0, at - first)))
			return middle + ahead * 0.9 + down * 0.2
	var thick := look.thickness() / THICKNESS
	_bend(HEAD_UP + lifts, TAIL_UP, thick, is_lying)
	var ringed := smoothstep(GETS_RINGS.x, GETS_RINGS.y, look.size)
	if ringed < 1.0:
		_add_bent(Cell.YOUNG, middle, ahead, down, thick, breathes, look.tint(), from)
	if ringed > 0.0:
		_add_bent(Cell.GROWN, middle, ahead, down, thick, breathes, Color(look.tint(), ringed), from)
	if look.fed > 0.0:
		_add_bent(Cell.FED, middle, ahead, down, thick, breathes, Color(look.tint(), look.fed), from)
	var mouth := _line[PIECES - 1].lerp(_line[PIECES], ((1.0 + REACH) * PIECES / (2.0 * REACH)) - (PIECES - 1))
	return middle + ahead * mouth.x + down * mouth.y


# Draws the shape of one of them in one colour, `edge` pixels further out than it is, for the same place and way as in add(). That is the edge around one that the player's
# ant carries, so it does not lie on anything.
func draw_edge(canvas: CanvasItem, look: Look, middle: Vector2, ahead: Vector2, down: Vector2, lifts: float, edge: float, colour: Color) -> void:
	var thick := look.thickness() / THICKNESS
	if look.stage == Colony.Stage.LARVA:
		_bend(HEAD_UP + lifts, TAIL_UP, thick, false)
	# In strips from side to side, from the tail to the head. An outline would cross itself as long as it is still tiny.
	var corners := PackedVector2Array()
	var order := PackedInt32Array()
	for i in range(-1, EDGE_STEPS + 2):
		var share := clampf(i / float(EDGE_STEPS), 0.0, 1.0)
		var on := Vector2(share * 2.0 - 1.0, 0.0)
		var up := Vector2.UP
		var high := Vector2.ONE * EGG_THICKNESS * sqrt(maxf(1.0 - on.x * on.x, 0.0))  # above its middle line, and below
		if look.stage == Colony.Stage.PUPA:
			var at := share * (PUPA_ABOVE.size() - 1)
			var first := mini(floori(at), PUPA_ABOVE.size() - 2)
			high = Vector2(lerpf(PUPA_ABOVE[first], PUPA_ABOVE[first + 1], at - first), lerpf(PUPA_BELOW[first], PUPA_BELOW[first + 1], at - first))
		elif look.stage == Colony.Stage.LARVA:
			high = Vector2.ONE * _round_at(on.x) * thick
			var along := (on.x + REACH) * PIECES / (2.0 * REACH)
			var first := mini(floori(along), PIECES - 1)
			up = _up[first].lerp(_up[first + 1], along - first).normalized()
			on = _line[first].lerp(_line[first + 1], along - first)
		var out := ahead * up.x + down * up.y
		# The two steps beyond its ends are for the edge there.
		var past := ahead.normalized() * edge * (-1.0 if i < 0 else (1.0 if i > EDGE_STEPS else 0.0))
		var wide := edge * (0.45 if past != Vector2.ZERO else 1.0)
		var there := middle + ahead * on.x + down * on.y + past
		corners.append(there + out * high.x + out.normalized() * wide)
		corners.append(there - out * high.y - out.normalized() * wide)
		var last := corners.size() - 1
		if last >= 3:
			order.append_array([last - 3, last - 1, last - 2, last - 2, last - 1, last])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), order, corners, PackedColorArray([colour]))


# Draws all that have been laid out, and forgets them.
func put(canvas: CanvasItem) -> void:
	if not _order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _order, _corners, _tints, _places, PackedInt32Array(), PackedFloat32Array(), PICTURE.get_rid())
	_order.clear()
	_corners.clear()
	_places.clear()
	_tints.clear()


# The middle line of a larva whose ends are bent up so far. It is as long as when it was straight.
func _bend(head_up: float, tail_up: float, thick: float, is_lying: bool) -> void:
	_line.resize(PIECES + 1)
	_up.resize(PIECES + 1)
	var step := 2.0 * REACH / PIECES
	var at := Vector2.ZERO
	var lowest := -INF
	var middle := Vector2.ZERO
	for i in range(PIECES + 1):
		var along := -REACH + step * i
		var turned := head_up * maxf((along - BENDS_AT) / (1.0 - BENDS_AT), 0.0) ** 1.6 if along > BENDS_AT else -tail_up * minf((BENDS_AT - along) / (1.0 + BENDS_AT), 1.2)
		var way := Vector2(cos(turned), -sin(turned))
		if i > 0:
			at += way * step
		_line[i] = at
		_up[i] = Vector2(way.y, -way.x)
		middle += at / (PIECES + 1.0)
		lowest = maxf(lowest, at.y - _up[i].y * _round_at(along) * thick)
	var shift := Vector2(-middle.x, -lowest if is_lying else -middle.y)
	for i in range(PIECES + 1):
		_line[i] += shift


# Half its thickness at this place along it, as it is in the picture.
static func _round_at(along: float) -> float:
	return THICKNESS * sqrt(maxf(1.0 - along * along, 0.0)) * (1.0 - TAPER * maxf(along, 0.0))


func _add_bent(cell: int, middle: Vector2, ahead: Vector2, down: Vector2, thick: float, breathes: float, tint: Color, from: float) -> void:
	var corner := Vector2(cell % ACROSS, floori(cell / float(ACROSS)))
	var high := HALF_HIGH / REACH * 0.5
	var first := _corners.size()
	var step := 2.0 * REACH / PIECES
	var count := 0
	for i in range(PIECES + 1):
		var along := -REACH + step * i
		if along + step <= from:
			continue
		var on := _line[i]
		var up := _up[i]
		if along < from and i < PIECES:
			var share := (from - along) / step
			on = on.lerp(_line[i + 1], share)
			along = from
		up *= HALF_HIGH * thick * (1.0 + 0.05 * sin(breathes - along * 2.4))
		_corners.append(middle + ahead * (on.x + up.x) + down * (on.y + up.y))
		_corners.append(middle + ahead * (on.x - up.x) + down * (on.y - up.y))
		var across := along / REACH * 0.5 + 0.5
		_places.append((corner + Vector2(across, 0.5 - high)) / ACROSS)
		_places.append((corner + Vector2(across, 0.5 + high)) / ACROSS)
		_tints.append(tint)
		_tints.append(tint)
		if count > 0:
			var last := first + count * 2
			_order.append_array([last - 2, last, last - 1, last - 1, last, last + 1])
		count += 1


func _add_cell(cell: int, middle: Vector2, ahead: Vector2, down: Vector2, tint: Color) -> void:
	var corner := Vector2(cell % ACROSS, floori(cell / float(ACROSS)))
	var first := _corners.size()
	for at: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_corners.append(middle + (ahead * at.x + down * at.y) * REACH)
		_places.append((corner + at * 0.5 + Vector2(0.5, 0.5)) / ACROSS)
		_tints.append(tint)
	_order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
