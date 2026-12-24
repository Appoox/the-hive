# game/queen_renderer.gd
# Draws the queen (DESIGN.md §7.2, §11.3). Nobody should take her for one of the other
# ants, so she is over twice as long, of another colour, and has the shape of a real
# queen: a thorax that once held wing muscles, and an abdomen swollen with eggs, with
# pale stripes where its plates have been pushed apart.
#
# She never goes anywhere. That she breathes and moves her antennae is made up here, and so is
# how she lays and eats: in the sim a larva is just there, and a crumb gone, from one tick to
# the next. Here she bends down first, and the larva comes out of her (birth_share), or she
# nibbles away at the crumb.
class_name QueenRenderer
extends Node2D

# Her shape, in body lengths, laid out much as AntShape's is: she faces +x, and height is
# measured away from the ground. Body parts as [centre x, centre height, half length,
# half height].
const HEAD: Array[float] = [0.42, 0.235, 0.075, 0.066]
const THORAX: Array[float] = [0.235, 0.262, 0.145, 0.098]
const WAIST: Array[float] = [0.075, 0.215, 0.035, 0.04]
const ABDOMEN: Array[float] = [-0.225, 0.235, 0.275, 0.172]
# The stripes across her abdomen: how far along it each one is, from -1 at its end to
# 1 at the waist, and how far each bulges toward the end.
const STRIPES: Array[float] = [-0.62, -0.26, 0.1, 0.45]
const STRIPE_BULGE := 0.05
const STRIPE_POINTS := 10
# The scar where her wings were, along the top of the thorax, as [x, height] by turns.
const WING_SCAR: Array[float] = [0.31, 0.322, 0.26, 0.312, 0.2, 0.316]
# Legs as [hip x, hip height, knee x, knee height, foot x], the far ones first, and
# antennae as [base x, base height, elbow x, elbow height, tip x, tip height].
const LEGS: Array[Array] = [
	[0.31, 0.2, 0.41, 0.29, 0.51], [0.23, 0.2, 0.25, 0.3, 0.27], [0.15, 0.2, 0.07, 0.29, -0.03],
	[0.32, 0.18, 0.43, 0.31, 0.56], [0.24, 0.18, 0.21, 0.32, 0.19], [0.16, 0.18, 0.05, 0.31, -0.09],
]
const ANTENNAE: Array[Array] = [
	[0.47, 0.27, 0.51, 0.37, 0.62, 0.34],
	[0.455, 0.28, 0.475, 0.375, 0.58, 0.365],
]
# Line widths, in body lengths.
const LEG_WIDTH := 0.022
const ANTENNA_WIDTH := 0.014
const STRIPE_WIDTH := 0.02
const EDGE_WIDTH := 0.012
# How much darker her edge and her far legs are than she is.
const EDGE_SHADE := 0.55
# Her breathing: how much her abdomen swells, and how often, in breaths a second. And
# how far her antennae swing, in body lengths.
const BREATH_DEPTH := 0.035
const BREATHS_PER_SECOND := 0.35
const ANTENNA_SWING := 0.012
# LAYING. She bends the end of her abdomen to the ground, the larva comes out, and she
# straightens up: how long that takes, in seconds. How far she bends, in radians, about the
# place where her waist is, as [x, height]. And how much she swells with pressing, how often.
const BENDS_FOR := 0.8
const GIVES_BIRTH_FOR := 1.0
const STRAIGHTENS_FOR := 0.7
const BEND := 0.21
const WAIST_JOINT: Array[float] = [0.05, 0.225]
const PRESS_DEPTH := 0.075
const PRESSES_PER_SECOND := 1.6
# No more than so many wait their turn. When a colony lives faster than the game does, she lays
# faster than that can be shown.
const MOST_WAITING := 3
# EATING. How long a crumb lasts, in seconds, how often she bites and how far she nods. Where
# she holds it, as [x, height], and how large it is at first, half across, in tiles.
const EATS_FOR := 1.3
const BITES := 5
const NOD := 0.018
const CRUMB: Array[float] = [0.535, 0.185]
const CRUMB_RADIUS := 0.105
# BITTEN by the worm, she flinches: for so long, in seconds, so far, in body lengths, and so
# often a second. Every bite leaves a wound on her, at these places on her abdomen, along it
# and up, as shares of its size. Once the worm is gone they heal, one in so many seconds.
# There is no other sign of how much more she can take.
const FLINCHES_FOR := 0.5
const FLINCH := 0.022
const FLINCHES_PER_SECOND := 9.0
const WOUNDS: Array[Vector2] = [Vector2(-0.55, 0.15), Vector2(-0.1, -0.35), Vector2(0.3, 0.3), Vector2(-0.3, 0.55), Vector2(0.55, -0.2)]
const WOUND_RADIUS := 0.03
const HEALS_IN := 10.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# Where she stands, in tiles: a place on the floor.
var place := Vector2.ZERO
# Her length in tiles and her colours: the owning view's exports.
var body_length := 0.0
var colour := Color.BLACK
var stripe_colour := Color.WHITE
var crumb_colour := Color.WHITE
var wound_colour := Color.BLACK

var _seconds := 0.0
# The larvae that she has laid but that have not come out yet, as drawn: their ids, the next
# one first. How long she has been at that one, and how long she still eats, in seconds.
var _to_come: Array[int] = []
var _laying_for := 0.0
var _eats_for := 0.0
# How often the worm that is here has bitten her, how many wounds she still has from any, and
# how much longer she flinches, in seconds.
var _bites := 0
var _wounds := 0.0
var _flinches_for := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumb.


# Without her colony she does not live either.
func _process(delta: float) -> void:
	if world.colony.is_dead and not world.colony.is_queen_dead:
		return
	delta *= driver.speed  # In a pause everything holds still.
	_seconds += delta
	_feel_bites(delta)
	if _eats_for > 0.0:
		_eats_for = maxf(_eats_for - delta, 0.0)
	elif not _to_come.is_empty():
		_laying_for += delta
		if _laying_for >= BENDS_FOR + GIVES_BIRTH_FOR + STRAIGHTENS_FOR:
			_laying_for = 0.0
			_to_come.pop_front()
	queue_redraw()


func _feel_bites(delta: float) -> void:
	var worm := world.raids().worm
	var bites := worm.queen_bites if worm != null else 0
	if bites > _bites:
		_flinches_for = FLINCHES_FOR
		_wounds = maxf(_wounds, bites)
	elif bites == 0:
		_wounds = maxf(_wounds - delta / HEALS_IN, 0.0)
	_bites = bites
	_flinches_for = maxf(_flinches_for - delta, 0.0)


# She has laid this larva. If she is eating she finishes that first.
func lay(larva_id: int) -> void:
	_to_come.append(larva_id)
	if _to_come.size() > MOST_WAITING:
		_to_come.pop_front()
		_laying_for = 0.0


# Somebody has brought her a crumb.
func eat() -> void:
	_eats_for = EATS_FOR


# How much of a larva is out of her, from 0 to 1.
func birth_share(larva_id: int) -> float:
	var turn := _to_come.find(larva_id)
	if turn < 0:
		return 1.0
	return clampf((_laying_for - BENDS_FOR) / GIVES_BIRTH_FOR, 0.0, 1.0) if turn == 0 else 0.0


# Where the end of her abdomen is now, in tiles. She faces left.
func birth_place() -> Vector2:
	var end := Vector2(ABDOMEN[0] - ABDOMEN[2] * 0.9, ABDOMEN[1]) - Vector2(WAIST_JOINT[0], WAIST_JOINT[1])
	end = end.rotated(_bend()) + Vector2(WAIST_JOINT[0], WAIST_JOINT[1])
	return place - end * body_length


# How far her abdomen is bent to the ground now, in radians.
func _bend() -> float:
	if _to_come.is_empty():
		return 0.0
	var until := BENDS_FOR + GIVES_BIRTH_FOR
	return BEND * smoothstep(0.0, BENDS_FOR, _laying_for) * (1.0 - smoothstep(until, until + STRAIGHTENS_FOR, _laying_for))


func _draw() -> void:
	if world.colony.is_queen_dead:
		return  # The worm has eaten her.
	# At the size she has on screen, then scaled back down, as in AntRenderer._draw_ant.
	var zoom := get_canvas_transform().get_scale().x
	var length_px := body_length * tile_render_size * zoom
	var flinch := sin(_flinches_for * FLINCHES_PER_SECOND * TAU) * FLINCH * _flinches_for / FLINCHES_FOR
	var facing_left := Transform2D(0.0, Vector2(-1.0, 1.0) / zoom, 0.0, (place + Vector2(flinch * body_length, 0.0)) * tile_render_size)
	draw_set_transform_matrix(facing_left)
	var edge_colour := colour.darkened(EDGE_SHADE)
	for i in range(LEGS.size()):
		var leg := LEGS[i]
		_draw_line([_point(leg[0], leg[1], length_px), _point(leg[2], leg[3], length_px), _point(leg[4], 0.0, length_px)],
			edge_colour if i < 3 else colour, LEG_WIDTH * length_px)
	var breath := sin(_seconds * BREATHS_PER_SECOND * TAU) * BREATH_DEPTH
	var bend := _bend()
	if bend > 0.0:
		breath = lerpf(breath, sin(_laying_for * PRESSES_PER_SECOND * TAU) * PRESS_DEPTH, bend / BEND)
	# While she eats her head goes down to the crumb with every bite.
	var bites := (1.0 - _eats_for / EATS_FOR) * BITES
	var nod := absf(sin(bites * PI)) * NOD if _eats_for > 0.0 else 0.0
	for i in range(ANTENNAE.size()):
		var antenna := ANTENNAE[i]
		var swing := sin(_seconds * (1.1 + i * 0.37)) * ANTENNA_SWING
		_draw_line([_point(antenna[0], antenna[1] - nod, length_px), _point(antenna[2], antenna[3] + swing - nod, length_px),
			_point(antenna[4] + swing, antenna[5] + swing * 2.0 - nod, length_px)], colour, ANTENNA_WIDTH * length_px)
	_draw_part(WAIST, 1.0, length_px, edge_colour)
	# Her abdomen turns about her waist. In pixels down is +y, so that the turn is the other way.
	var joint := _point(WAIST_JOINT[0], WAIST_JOINT[1], length_px)
	draw_set_transform_matrix(facing_left * Transform2D(-bend, joint) * Transform2D(0.0, -joint))
	_draw_part(ABDOMEN, 1.0 + breath, length_px, edge_colour)
	_draw_stripes(1.0 + breath, length_px)
	for i in range(mini(ceili(_wounds), WOUNDS.size())):
		var wound := Vector2(ABDOMEN[0] + WOUNDS[i].x * ABDOMEN[2], ABDOMEN[1] + WOUNDS[i].y * ABDOMEN[3])
		draw_circle(_point(wound.x, wound.y, length_px), WOUND_RADIUS * length_px, Color(wound_colour, minf(_wounds - i, 1.0)), true, -1.0, true)
	draw_set_transform_matrix(facing_left)
	_draw_part(THORAX, 1.0, length_px, edge_colour)
	_draw_line([_point(WING_SCAR[0], WING_SCAR[1], length_px), _point(WING_SCAR[2], WING_SCAR[3], length_px),
		_point(WING_SCAR[4], WING_SCAR[5], length_px)], edge_colour, LEG_WIDTH * length_px)
	if _eats_for > 0.0:
		var radius := CRUMB_RADIUS * tile_render_size * zoom * sqrt(_eats_for / EATS_FOR)
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(_point(CRUMB[0], CRUMB[1], length_px), radius), false, crumb_colour)
	_draw_part([HEAD[0], HEAD[1] - nod, HEAD[2], HEAD[3]], 1.0, length_px, edge_colour)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# One part of her body, with its edge. `swell` is how much higher it is than usual.
func _draw_part(part: Array[float], swell: float, length_px: float, edge_colour: Color) -> void:
	var outline := AntShape.ellipse(_point(part[0], part[1], length_px), Vector2(part[2], part[3] * swell) * length_px)
	draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	draw_polyline(outline, edge_colour, maxf(EDGE_WIDTH * length_px, AntShape.MIN_LINE_PX), true)


# From her back to her belly, each a little rounder than straight.
func _draw_stripes(swell: float, length_px: float) -> void:
	for along in STRIPES:
		var points: Array[Vector2] = []
		for i in range(STRIPE_POINTS + 1):
			var up := (float(i) / STRIPE_POINTS * 2.0 - 1.0) * 0.93
			var half_height := ABDOMEN[3] * swell * sqrt(1.0 - along * along)
			points.append(_point(ABDOMEN[0] + ABDOMEN[2] * along - STRIPE_BULGE * (1.0 - up * up), ABDOMEN[1] + half_height * up, length_px))
		_draw_line(points, stripe_colour, STRIPE_WIDTH * length_px)


func _draw_line(points: Array, line_colour: Color, width: float) -> void:
	draw_polyline(PackedVector2Array(points), line_colour, maxf(width, AntShape.MIN_LINE_PX), true)


# A point of her shape, from body lengths to local pixels.
func _point(x: float, height: float, length_px: float) -> Vector2:
	return Vector2(x, -height) * length_px
