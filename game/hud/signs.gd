# game/hud/signs.gd
# The signs that stand before numbers instead of words (NOT_IN_V1 #25, DESIGN.md §11.2,
# §15.5): each looks like the thing in the game that is counted. Whoever draws with them has a
# Signs of its own and keeps it, because what is drawn needs the meshes for as long as it is on
# the screen.
class_name Signs
extends RefCounted

# All of them are about this large, in design pixels.
const SIZE := 48.0
const LARVA_RADII := Vector2(23.0, 12.65)
const CRUMBS: Array[Vector2] = [Vector2(-11.5, 9.0), Vector2(11.5, 9.0), Vector2(0.0, -10.5)]
const CRUMB_RADIUS := 11.5
# What those are of: some of what there is.
const SHOWN: Array[Crumb.Kind] = [Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.NUT, Crumb.Kind.BERRY]
const PIECES: Array[Vector2] = [Vector2(-10.0, 5.0), Vector2(11.0, -5.0)]
const PIECE_RADIUS := 15.0
# How much darker one crumb is than the next.
const CRUMB_SHADE := 0.1
# An ant's feelers reach further ahead of its middle than its legs do behind it, by so much of
# its length on average.
const ANT_AHEAD := 0.1
# The worm, as a line that winds: how long, how far to each side and how thick.
const WORM_LENGTH := 46.0
const WORM_WINDS := 8.0
const WORM_WIDTH := 10.0
const WORM_POINTS := 16
const CLOUD_COLOUR := Color(0.74, 0.79, 0.84)
const RAIN_COLOUR := Color(0.5, 0.78, 1.0)
const SPROUT_COLOUR := Color(0.55, 0.82, 0.35)
const FLOWER_COLOUR := Color(0.98, 0.97, 0.93)
const RED_LEAF_COLOUR := Color(0.9, 0.42, 0.16)
const SNOW_COLOUR := Color(0.86, 0.95, 1.0)
# A young queen seen from above, who faces up: her wings, as [where they grow, which way and how long they are, and half how wide], in lengths of her body.
const YOUNG_WINGS: Array[Array] = [[Vector2(0.0, -0.12), Vector2(0.62, 0.42), 0.15], [Vector2(0.0, -0.05), Vector2(0.4, 0.56), 0.11]]
const WING_COLOUR := Color(0.88, 0.94, 1.0, 0.72)
# The sun and the moon.
const SKY_RADIUS := 9.5
const SUN_COLOUR := Color(1.0, 0.83, 0.36)
const MOON_COLOUR := Color(0.86, 0.9, 1.0)
const NIGHT_COLOUR := Color(0.13, 0.12, 0.13)

var larva_colour := Color.WHITE
var meat_colour := Color.WHITE
var worm_colour := Color.WHITE
var queen_colour := Color.WHITE

var _ant := AntShape.sign_from_above(SIZE)
var _young_queen: ArrayMesh
var _young_queen_length := 0.0
var _larva: ArrayMesh


func _init() -> void:
	var shape := Silhouette.new()
	shape.add_shape(AntShape.ellipse(Vector2.ZERO, LARVA_RADII), Vector2.ZERO)
	_larva = shape.to_mesh()


func draw_ant(canvas: CanvasItem, middle: Vector2, colour := TouchControl.TEXT_COLOUR) -> void:
	var ahead := Vector2.from_angle(-PI / 4.0)
	canvas.draw_mesh(_ant, null, Transform2D(ahead.angle(), middle - ahead * SIZE * ANT_AHEAD), colour)


func draw_larva(canvas: CanvasItem, middle: Vector2, share := 1.0) -> void:
	canvas.draw_mesh(_larva, null, Transform2D(-PI / 8.0, Vector2.ONE * share, 0.0, middle), larva_colour)


# Some eggs, as many as a queen might have in her.
func draw_eggs(canvas: CanvasItem, middle: Vector2) -> void:
	for at: Vector2 in [Vector2(-11.0, 8.0), Vector2(11.0, 8.0), Vector2(0.0, -9.0)]:
		var outline := AntShape.ellipse(middle + at, Vector2(12.0, 8.0))
		canvas.draw_colored_polygon(outline, larva_colour)
		outline.append(outline[0])
		canvas.draw_polyline(outline, larva_colour.darkened(0.35), 2.0, true)


# The canvas needs mipmaps for them (TEXTURE_FILTER_LINEAR_WITH_MIPMAPS).
func draw_crumbs(canvas: CanvasItem, middle: Vector2) -> void:
	for i in range(CRUMBS.size()):
		FoodPictures.draw(canvas, SHOWN[i], i, middle + CRUMBS[i], CRUMB_RADIUS)


# Pieces of meat, as they lie in the larder.
func draw_meat(canvas: CanvasItem, middle: Vector2) -> void:
	for i in range(PIECES.size()):
		draw_piece(canvas, middle + PIECES[i], PIECE_RADIUS, meat_colour.darkened(CRUMB_SHADE * i))


# A drop of something sweet, with the light on it: round below, where `at` is its middle, and pointed on top.
static func draw_drop(canvas: CanvasItem, at: Vector2, radius: float, colour: Color) -> void:
	var outline := PackedVector2Array([at - Vector2(0.0, radius * 1.9)])
	for i in range(25):
		outline.append(at + Vector2.from_angle(lerpf(-0.18 * PI, 1.18 * PI, i / 24.0)) * radius)
	canvas.draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	canvas.draw_polyline(outline, colour.darkened(0.35), 2.0, true)
	canvas.draw_circle(at + Vector2(-0.35, -0.17) * radius, radius * 0.22, Color(1.0, 1.0, 1.0, 0.8), true, -1.0, true)


func draw_piece(canvas: CanvasItem, middle: Vector2, radius: float, colour: Color) -> void:
	canvas.draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(middle, radius), false, colour)


func draw_crumb(canvas: CanvasItem, middle: Vector2, radius: float, colour: Color) -> void:
	canvas.draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(middle, radius), false, colour)


# For how long: a clock.
func draw_clock(canvas: CanvasItem, middle: Vector2) -> void:
	canvas.draw_arc(middle, SIZE * 0.42, 0.0, TAU, 40, TouchControl.TEXT_COLOUR, 4.5, true)
	canvas.draw_polyline(PackedVector2Array([middle + Vector2(0.0, -SIZE * 0.28), middle, middle + Vector2(SIZE * 0.19, SIZE * 0.1)]), TouchControl.TEXT_COLOUR, 4.5, true)


# What time of the day it is: the sun or the moon, as far on its way across the sky, from 0 to 1.
func draw_sky(canvas: CanvasItem, middle: Vector2, is_night: bool, share: float) -> void:
	var across := lerpf(-1.0, 1.0, share)
	var place := middle + Vector2(across * SIZE * 0.36, SIZE * (0.42 * across * across - 0.2))
	var colour := MOON_COLOUR if is_night else SUN_COLOUR
	canvas.draw_circle(place, SKY_RADIUS, colour, true, -1.0, true)
	if is_night:
		# The rest of the moon is in the dark.
		canvas.draw_circle(place + Vector2(5.5, -3.5), SKY_RADIUS * 0.86, NIGHT_COLOUR, true, -1.0, true)
	else:
		for i in range(8):
			var way := Vector2.from_angle(TAU * i / 8.0)
			canvas.draw_line(place + way * SKY_RADIUS * 1.35, place + way * SKY_RADIUS * 1.8, colour, 3.0, true)
	canvas.draw_line(middle + Vector2(-SIZE * 0.5, SIZE * 0.42), middle + Vector2(SIZE * 0.5, SIZE * 0.42), TouchControl.DIM_COLOUR, 3.5, true)


# What time of the year it is: a sprout, a flower, a red leaf or a snowflake.
func draw_season(canvas: CanvasItem, middle: Vector2, season: Seasons.Season) -> void:
	match season:
		Seasons.Season.SPRING:
			canvas.draw_polyline(PackedVector2Array([middle + Vector2(0.0, 15.0), middle + Vector2(-1.0, 3.0), middle + Vector2(0.0, -4.0)]), SPROUT_COLOUR, 4.0, true)
			for side: float in [-1.0, 1.0]:
				_draw_leaf(canvas, middle + Vector2(0.0, -3.0), Vector2.UP.rotated(side * 0.95), 15.0, 0.34, SPROUT_COLOUR if side < 0.0 else SPROUT_COLOUR.lightened(0.18))
		Seasons.Season.SUMMER:
			for i in range(8):
				_draw_leaf(canvas, middle, Vector2.from_angle(TAU * i / 8.0), 16.0, 0.26, FLOWER_COLOUR)
			canvas.draw_circle(middle, 5.5, SUN_COLOUR, true, -1.0, true)
		Seasons.Season.AUTUMN:
			canvas.draw_line(middle + Vector2(-13.0, 13.0), middle + Vector2(-5.0, 5.0), RED_LEAF_COLOUR.darkened(0.35), 3.5, true)
			_draw_leaf(canvas, middle + Vector2(-8.0, 8.0), Vector2(1.0, -1.0).normalized(), 28.0, 0.33, RED_LEAF_COLOUR)
			canvas.draw_line(middle + Vector2(-7.0, 7.0), middle + Vector2(8.0, -8.0), RED_LEAF_COLOUR.darkened(0.3), 2.0, true)
		Seasons.Season.WINTER:
			for i in range(3):
				var way := Vector2.from_angle(PI * i / 3.0 + PI / 2.0) * 15.0
				canvas.draw_line(middle - way, middle + way, SNOW_COLOUR, 3.0, true)
				for end: float in [-1.0, 1.0]:
					var at := middle + way * end * 0.62
					for side: float in [-1.0, 1.0]:
						canvas.draw_line(at, at + (way * end).normalized().rotated(side * 0.8) * 6.0, SNOW_COLOUR, 2.5, true)


# A piece of the fungus that grows in a garden (Garden). Whoever draws it needs texture_filter LINEAR_WITH_MIPMAPS.
static func draw_fungus(canvas: CanvasItem, middle: Vector2, half: float, opacity := 1.0) -> void:
	GardenPictures.draw(canvas, GardenPictures.Cell.PIECE, middle, Vector2.ONE * half, Color(1.0, 1.0, 1.0, opacity))


# A half-moon that has been cut out of a leaf (Cutting), standing on its straight side.
static func draw_half_moon(canvas: CanvasItem, middle: Vector2, radius: float, colour: Color) -> void:
	var points := PackedVector2Array()
	for i in range(19):
		points.append(middle + Vector2(-cos(PI * i / 18.0), 0.45 - sin(PI * i / 18.0) * 0.95) * radius)
	canvas.draw_colored_polygon(points, colour)
	for i in range(3):
		var foot := middle + Vector2(-0.5 + i * 0.42, 0.45) * radius
		canvas.draw_line(foot, foot + Vector2(0.34, -0.6 + 0.1 * absf(i - 1)) * radius, colour.darkened(0.28), radius * 0.07, true)
	canvas.draw_polyline(points, colour.lerp(Color(0.95, 1.0, 0.75), 0.65), radius * 0.13, true)


# A fallen leaf with its midrib, from its stalk this way, so long.
static func draw_leaf(canvas: CanvasItem, from: Vector2, way: Vector2, length: float, colour: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(24):
		var share := i / 12.0 if i <= 12 else 2.0 - i / 12.0
		outline.append(from + way * length * share + way.orthogonal() * (1.0 if i <= 12 else -1.0) * length * 0.27 * sin(PI * pow(share, 0.85)))
	canvas.draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	canvas.draw_polyline(outline, colour.darkened(0.35), maxf(length * 0.025, 1.0), true)
	canvas.draw_line(from, from + way * length * 0.96, colour.darkened(0.35), maxf(length * 0.03, 1.0), true)


# Pointed at both ends, from `from` this way, so long, and half so wide for its length.
func _draw_leaf(canvas: CanvasItem, from: Vector2, way: Vector2, length: float, wide: float, colour: Color) -> void:
	var outline := PackedVector2Array()
	for side: float in [-1.0, 1.0]:
		for i in range(8):
			var share := i / 7.0 if side < 0.0 else 1.0 - i / 7.0
			if side > 0.0 and i == 0 or side > 0.0 and i == 7:
				continue
			outline.append(from + way * length * share + way.orthogonal() * side * length * wide * sin(PI * share))
	canvas.draw_colored_polygon(outline, colour)


# Clouds over that, from 0 to 1, and rain that falls from them, or snow.
func draw_clouds(canvas: CanvasItem, middle: Vector2, thickness: float, does_rain: bool, does_snow := false) -> void:
	if thickness <= 0.0:
		return
	var colour := Color(CLOUD_COLOUR, minf(thickness * 1.6, 1.0))
	var place := middle + Vector2(lerpf(SIZE * 0.35, 0.0, thickness), -SIZE * 0.08)
	for puff: Array in [[Vector2(-10.0, 2.0), 8.0], [Vector2(0.0, -3.5), 10.5], [Vector2(11.0, 2.5), 7.5]]:
		canvas.draw_circle(place + puff[0], puff[1], colour, true, -1.0, true)
	canvas.draw_rect(Rect2(place + Vector2(-12.0, 1.0), Vector2(25.0, 9.0)), colour)
	if does_rain:
		for i in range(3):
			var from := place + Vector2(-8.0 + i * 8.5, 13.0)
			if does_snow:
				canvas.draw_circle(from + Vector2(-1.0, 3.0 + 4.0 * (i % 2)), 2.6, SNOW_COLOUR, true, -1.0, true)
			else:
				canvas.draw_line(from, from + Vector2(-3.0, 8.0), RAIN_COLOUR, 3.0, true)


# A worm, crossed out if it has been killed.
func draw_worm(canvas: CanvasItem, middle: Vector2, is_killed: bool) -> void:
	var line := PackedVector2Array()
	for i in range(WORM_POINTS + 1):
		var along := i / float(WORM_POINTS) - 0.5
		line.append(middle + Vector2(along * WORM_LENGTH, sin(along * TAU * 1.25) * WORM_WINDS))
	canvas.draw_polyline(line, worm_colour, WORM_WIDTH, true)
	for end: Vector2 in [line[0], line[-1]]:
		canvas.draw_circle(end, WORM_WIDTH / 2.0, worm_colour, true, -1.0, true)
	if is_killed:
		draw_cross(canvas, middle)


func draw_queen(canvas: CanvasItem, middle: Vector2) -> void:
	for part: Array in [[Vector2(-9.0, 0.0), Vector2(15.0, 9.5)], [Vector2(10.0, 0.0), Vector2(8.0, 5.5)], [Vector2(21.0, 0.0), Vector2(5.0, 4.5)]]:
		canvas.draw_colored_polygon(AntShape.ellipse(middle + part[0], part[1]), queen_colour)


# A young queen with her wings spread, so long without her feelers. With `wings` at 0 she has none.
func draw_young_queen(canvas: CanvasItem, middle: Vector2, length: float, colour: Color, wings := 1.0) -> void:
	if _young_queen == null or _young_queen_length != length:
		_young_queen_length = length
		_young_queen = AntShape.sign_from_above(length)
	if wings > 0.0:
		for wing: Array in YOUNG_WINGS:
			for side: float in [-1.0, 1.0]:
				var way := Vector2(wing[1].x * side, wing[1].y) * length * 0.86
				draw_wing(canvas, middle + wing[0] * length, way.normalized(), way.length(), wing[2] * length, wings)
	canvas.draw_mesh(_young_queen, null, Transform2D(-PI / 2.0, middle), colour)


# One wing of an ant, from where it grows this way, so long and half so wide, with the vein along its front.
static func draw_wing(canvas: CanvasItem, from: Vector2, way: Vector2, length: float, wide: float, opacity := 1.0) -> void:
	var outline := PackedVector2Array()
	for i in range(28):
		var share := i / 14.0 if i <= 14 else 2.0 - i / 14.0
		# Narrow where it grows, and widest near its round tip.
		outline.append(from + way * length * share + way.orthogonal() * (1.0 if i <= 14 else -1.0) * wide * pow(share, 0.6) * sqrt(maxf(1.0 - pow(share, 7.0), 0.0)))
	var colour := Color(WING_COLOUR, WING_COLOUR.a * opacity)
	canvas.draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	canvas.draw_polyline(outline, Color(colour.darkened(0.45), opacity * 0.8), maxf(length * 0.02, 1.0), true)


func draw_cross(canvas: CanvasItem, middle: Vector2) -> void:
	for side: float in [1.0, -1.0]:
		var half := Vector2(SIZE * 0.32, SIZE * 0.32 * side)
		canvas.draw_line(middle - half, middle + half, TouchControl.TEXT_COLOUR, 4.0, true)


# A number to the right of a sign around `middle`, as high as the sign.
static func draw_number(canvas: CanvasItem, middle: Vector2, text: String, font_size: int, colour := TouchControl.TEXT_COLOUR) -> void:
	var font := ThemeDB.fallback_font
	var baseline := middle.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	canvas.draw_string(font, Vector2(middle.x + SIZE / 2.0 + 12.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
