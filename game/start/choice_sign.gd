# game/start/choice_sign.gd
# One of the signs on the page where the player chooses what is in the game (ChoicePage, DESIGN.md §15.9): a picture, and a word
# below it. A tap turns it on or off, and what is lit is in the game.
class_name ChoiceSign
extends TouchControl

signal tapped

# In design pixels: how large the round part is, how thick the ring around it is, how much room there is for the word, and how
# large its letters are. The pictures are drawn on a square of 100, and made as large as fits.
const SIZE := 200.0
const RING_WIDTH := 8.0
const WORD_ROOM := 60.0
const FONT_SIZE := 36
const PICTURE := 1.35
# How wide the whole of it is, so that every word has room.
const WIDTH := 258.0
const WORDS: Dictionary[Choice.Of, String] = {
	Choice.Of.WORM: "Worm", Choice.Of.THIEVES: "Thief ants", Choice.Of.RAIN: "Rain", Choice.Of.NIGHT: "Night", Choice.Of.SEASONS: "Seasons",
	Choice.Of.PLANTS: "Plants", Choice.Of.TREES: "Trees", Choice.Of.APHIDS: "Aphids", Choice.Of.LEAVES: "Leaves", Choice.Of.OLD_AGE: "Old age",
	Choice.Of.HUNGRY_QUEEN: "Hungry queen", Choice.Of.SECOND_NEST: "Second nest", Choice.Of.RIVALS: "Rivals"}
# How long it takes to light up or to go dark, in seconds, and how dark it is then.
const TURNS_IN := 0.18
const DARK := Color(0.4, 0.38, 0.36, 0.5)
const WORD_WHEN_DARK := 0.42
# Colours that nothing else has yet.
const THIEF_COLOUR := Color(0.86, 0.66, 0.3)
const STEM_COLOUR := Color(0.42, 0.62, 0.26)
const BARK_COLOUR := Color(0.42, 0.29, 0.19)
const CROWN_COLOUR := Color(0.36, 0.56, 0.24)
const PINE_COLOUR := Color(0.2, 0.42, 0.29)
const OLD_COLOUR := Color(0.78, 0.76, 0.72)
# The haze of an ant that smells wrong, plainer than on the ground.
const RIVAL_COLOUR := Color(0.52, 0.34, 1.0, 0.66)

var of := Choice.Of.WORM
# Whether it is in the game.
var is_lit := true
# Whether the word stands below it. On the small ones that stand for the whole page there is none.
var has_word := true
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var signs: Signs

var _lit := 1.0
var _picture := Control.new()
# Kept, because what is drawn needs it for as long as it is on the screen.
var _ant: ArrayMesh


func _init() -> void:
	super()
	size = Vector2(WIDTH, SIZE + WORD_ROOM)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.position = Vector2(WIDTH, SIZE) / 2.0
	_picture.scale = Vector2.ONE * PICTURE
	_picture.draw.connect(_draw_picture)


func _ready() -> void:
	_lit = 1.0 if is_lit else 0.0
	_picture.modulate = DARK.lerp(Color.WHITE, _lit)
	add_child(_picture)


func _process(delta: float) -> void:
	var goal := 1.0 if is_lit else 0.0
	if _lit == goal:
		return
	_lit = move_toward(_lit, goal, delta / TURNS_IN)
	_picture.modulate = DARK.lerp(Color.WHITE, _lit)
	queue_redraw()


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var middle := Vector2(WIDTH, SIZE) / 2.0
	var radius := SIZE / 2.0
	draw_circle(middle, radius, Color(DARK_FILL_COLOUR, lerpf(0.5, 0.82, _lit)), true, -1.0, true)
	if is_held():
		draw_circle(middle, radius, FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, radius - RING_WIDTH / 2.0, 0.0, TAU, 64, Color(TEXT_COLOUR, lerpf(0.2, 0.95, _lit)), RING_WIDTH * lerpf(0.4, 1.0, _lit), true)
	if not has_word:
		return
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(WORDS[of], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(font, Vector2((WIDTH - wide) / 2.0, SIZE + font.get_ascent(FONT_SIZE) + 4.0), WORDS[of], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE,
		Color(TEXT_COLOUR, lerpf(WORD_WHEN_DARK, 1.0, _lit)))


# --- The pictures, on a square from -50 to 50 ---------------------------------------------------------

func _draw_picture() -> void:
	match of:
		Choice.Of.WORM:
			_draw_worm()
		Choice.Of.THIEVES:
			_draw_thief()
		Choice.Of.RAIN:
			_picture.draw_set_transform(Vector2(0.0, -6.0), 0.0, Vector2.ONE * 1.9)
			signs.draw_clouds(_picture, Vector2.ZERO, 1.0, true)
		Choice.Of.NIGHT:
			_draw_night()
		Choice.Of.SEASONS:
			for season in range(4):
				_picture.draw_set_transform(Vector2(-23.0 + 46.0 * (season % 2), -23.0 + 46.0 * floori(season / 2.0)), 0.0, Vector2.ONE * 1.12)
				signs.draw_season(_picture, Vector2.ZERO, season as Seasons.Season)
		Choice.Of.PLANTS:
			_draw_plant()
		Choice.Of.TREES:
			_draw_trees()
		Choice.Of.APHIDS:
			_draw_aphids()
		Choice.Of.LEAVES:
			for i in range(3):
				ThatchPictures.draw(_picture, Roof.Of.LEAF, i, [Vector2(-17.0, -16.0), Vector2(20.0, -4.0), Vector2(-8.0, 25.0)][i], 27.0, [-0.5, 1.1, 2.7][i])
		Choice.Of.OLD_AGE:
			_picture.draw_arc(Vector2.ZERO, 44.0, -PI / 2.0, PI * 1.2, 48, OLD_COLOUR, 5.0, true)
			_draw_clock_marks()
			_ant = AntShape.sign_from_above(56.0)
			_picture.draw_mesh(_ant, null, Transform2D(-PI / 2.0, Vector2(0.0, 4.0)), OLD_COLOUR.darkened(0.12))
		Choice.Of.HUNGRY_QUEEN:
			_draw_hungry_queen()
		Choice.Of.SECOND_NEST:
			_draw_second_nest()
		Choice.Of.RIVALS:
			_draw_rivals()


# It winds, gets thicker toward its head, and flicks its tongue.
func _draw_worm() -> void:
	var colour := signs.worm_colour
	var points := PackedVector2Array()
	for i in range(61):
		var share := i / 60.0
		points.append(Vector2(lerpf(-46.0, 32.0, share), 20.0 * sin(share * TAU * 1.15 + 0.4) * lerpf(0.55, 1.0, share)))
	for outer: float in [2.0, 0.0]:
		for i in range(points.size()):
			_picture.draw_circle(points[i], lerpf(3.5, 11.0, sqrt(i / 60.0)) + outer, colour.darkened(0.5) if outer > 0.0 else colour, true, -1.0, true)
	var head := points[-1]
	var ahead := (points[-1] - points[-4]).normalized()
	_picture.draw_colored_polygon(AntShape.ellipse(head + ahead * 5.0, Vector2(12.0, 10.0)), colour)
	_picture.draw_circle(head + ahead * 7.0 + ahead.orthogonal() * 4.5, 2.6, Color(0.1, 0.06, 0.05), true, -1.0, true)
	var lips := head + ahead * 16.0
	for side: float in [-0.35, 0.35]:
		_picture.draw_polyline(PackedVector2Array([lips, lips + ahead * 6.0, lips + ahead * 6.0 + ahead.rotated(side) * 7.0]), Color(0.75, 0.2, 0.25), 2.0, true)


# A small yellow ant that makes off with a larva.
func _draw_thief() -> void:
	var ahead := Vector2.from_angle(-PI / 5.0)
	_picture.draw_set_transform(ahead * 27.0, ahead.angle() + 0.9, Vector2.ONE * 0.95)
	signs.draw_larva(_picture, Vector2.ZERO)
	_picture.draw_set_transform_matrix(Transform2D.IDENTITY)
	_ant = AntShape.sign_from_above(62.0)
	_picture.draw_mesh(_ant, null, Transform2D(ahead.angle(), -ahead * 13.0), THIEF_COLOUR)


# The moon, and a few stars.
func _draw_night() -> void:
	# From one tip round its bright side to the other, and back along the edge of the dark one.
	var middle := Vector2(-8.0, 2.0)
	var moon := PackedVector2Array()
	for i in range(25):
		moon.append(middle + Vector2.from_angle(lerpf(0.22, 1.42, i / 24.0) * PI - PI * 0.07) * 37.0)
	var from := moon[-1]
	var to := moon[0]
	for i in range(1, 24):
		var share := i / 24.0
		moon.append(from.lerp(to, share) + Vector2.from_angle(PI * 0.75) * sin(PI * share) * 17.0)
	_picture.draw_colored_polygon(moon, Signs.MOON_COLOUR)
	for star: Vector3 in [Vector3(26.0, -24.0, 9.0), Vector3(38.0, 6.0, 6.0), Vector3(14.0, 2.0, 5.0)]:
		var points := PackedVector2Array()
		for i in range(8):
			points.append(Vector2(star.x, star.y) + Vector2.from_angle(TAU * i / 8.0) * star.z * (1.0 if i % 2 == 0 else 0.34))
		_picture.draw_colored_polygon(points, Signs.MOON_COLOUR)


func _draw_plant() -> void:
	_picture.draw_polyline(PackedVector2Array([Vector2(2.0, 47.0), Vector2(-1.0, 20.0), Vector2(1.0, -14.0)]), STEM_COLOUR, 6.0, true)
	Signs.draw_leaf(_picture, Vector2(-1.0, 30.0), Vector2.from_angle(-2.55), 36.0, STEM_COLOUR.lightened(0.1))
	Signs.draw_leaf(_picture, Vector2(-1.0, 22.0), Vector2.from_angle(-0.55), 38.0, STEM_COLOUR.lightened(0.18))
	_picture.draw_texture_rect_region(PlantPictures.PICTURE, Rect2(Vector2(-31.0, -47.0), Vector2.ONE * 62.0), PlantPictures.region(PlantPictures.Part.SUNFLOWER))


# An oak, and a pine behind it.
func _draw_trees() -> void:
	for i in range(4):
		var low := 24.0 - i * 16.0
		var wide := 23.0 - i * 4.4
		_picture.draw_colored_polygon(PackedVector2Array([Vector2(24.0 - wide, low), Vector2(24.0, low - 27.0), Vector2(24.0 + wide, low)]), PINE_COLOUR.lightened(0.05 * i))
	_picture.draw_rect(Rect2(20.5, 24.0, 7.0, 18.0), BARK_COLOUR.darkened(0.15))
	_picture.draw_colored_polygon(PackedVector2Array([Vector2(-25.0, 44.0), Vector2(-19.5, 8.0), Vector2(-12.5, 8.0), Vector2(-7.0, 44.0)]), BARK_COLOUR)
	for puff: Vector3 in [Vector3(-30.0, -2.0, 15.0), Vector3(-3.0, -2.0, 15.0), Vector3(-27.0, -20.0, 15.0), Vector3(-6.0, -20.0, 15.0), Vector3(-16.0, -30.0, 15.0), Vector3(-16.0, -10.0, 18.0)]:
		_picture.draw_circle(Vector2(puff.x, puff.y), puff.z, CROWN_COLOUR.lightened(0.012 * (-puff.y)), true, -1.0, true)


func _draw_aphids() -> void:
	var from := Vector2(-34.0, 44.0)
	var to := Vector2(30.0, -46.0)
	_picture.draw_line(from, to, STEM_COLOUR.darkened(0.12), 10.0, true)
	_picture.draw_line(from + Vector2(-1.6, -1.2), to + Vector2(-1.6, -1.2), STEM_COLOUR.lightened(0.16), 3.0, true)
	var up := (to - from).normalized()
	for i in range(3):
		AphidPictures.draw(_picture, AphidPictures.Cell.SIDE, from.lerp(to, [0.24, 0.52, 0.8][i]) + up.orthogonal() * -15.0 * (1.0 if i != 1 else -1.0), [21.0, 23.0, 17.0][i], up, i != 1)


func _draw_clock_marks() -> void:
	for i in range(12):
		var way := Vector2.from_angle(TAU * i / 12.0)
		_picture.draw_line(way * 36.0, way * 40.0, Color(OLD_COLOUR, 0.7), 2.5, true)


# She looks for what is not there.
func _draw_hungry_queen() -> void:
	var ahead := Vector2.from_angle(-PI / 5.0)
	var middle := Vector2(-6.0, 5.0)
	_ant = AntShape.sign_from_above(70.0)
	_picture.draw_mesh(_ant, null, Transform2D(ahead.angle(), middle), signs.queen_colour)
	# Hers is a good deal larger than any other ant's behind.
	_picture.draw_set_transform(middle - ahead * 21.0, ahead.angle(), Vector2.ONE)
	_picture.draw_colored_polygon(AntShape.ellipse(Vector2.ZERO, Vector2(20.0, 13.0)), signs.queen_colour)
	for i in range(3):
		var across := Vector2(9.0 - i * 9.0, 0.0)
		var half := 13.0 * sqrt(1.0 - pow(across.x / 20.0, 2.0)) * 0.86
		_picture.draw_line(across - Vector2(0.0, half), across + Vector2(0.0, half), signs.queen_colour.darkened(0.4), 2.5, true)
	_picture.draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in range(10):
		_picture.draw_arc(Vector2(34.0, -29.0), 11.0, TAU * i / 10.0, TAU * (i + 0.55) / 10.0, 5, TEXT_COLOUR, 3.0, true)


# Two ants of the same kind, jaw to jaw. Around one of them there is a haze.
func _draw_rivals() -> void:
	var ahead := Vector2.from_angle(-PI / 5.0)
	for puff: Vector3 in [Vector3(26.0, 0.0, 28.0), Vector3(14.0, -9.0, 20.0), Vector3(38.0, 9.0, 21.0), Vector3(33.0, -11.0, 18.0), Vector3(17.0, 11.0, 19.0)]:
		var middle := ahead * puff.x + ahead.orthogonal() * puff.y
		_picture.draw_texture_rect(HazeTexture.get_texture(), Rect2(middle - Vector2.ONE * puff.z, Vector2.ONE * puff.z * 2.0), false, RIVAL_COLOUR)
	_ant = AntShape.sign_from_above(58.0)
	_picture.draw_mesh(_ant, null, Transform2D(ahead.angle(), -ahead * 25.0), TEXT_COLOUR)
	_picture.draw_mesh(_ant, null, Transform2D(ahead.angle() + PI, ahead * 25.0), TEXT_COLOUR)


# Two nests from the side, and the way that a young queen flies from one to the other.
func _draw_second_nest() -> void:
	for nest: Array in [[-24.0, 0.0, 1.0], [25.0, 4.0, 0.72]]:
		var x: float = nest[0]
		var large: float = nest[2]
		var ground := 0.0
		_picture.draw_colored_polygon(PackedVector2Array([Vector2(x - 20.0 * large, ground), Vector2(x - 5.0 * large, ground - 9.0 * large), Vector2(x + 5.0 * large, ground - 9.0 * large), Vector2(x + 20.0 * large, ground)]), soil_colour.lightened(0.12))
	_picture.draw_rect(Rect2(-48.0, 0.0, 96.0, 38.0), soil_colour)
	for nest: Array in [[-24.0, 34.0, 1.0], [25.0, 20.0, 0.72]]:
		var x: float = nest[0]
		var deep: float = nest[1]
		var large: float = nest[2]
		_picture.draw_line(Vector2(x, -9.0 * large), Vector2(x, deep - 4.0), air_colour, 5.0 * large + 1.0, true)
		_picture.draw_colored_polygon(AntShape.ellipse(Vector2(x + 5.0 * large, 11.0), Vector2(14.0, 4.5) * large), air_colour)
		if large == 1.0:
			_picture.draw_colored_polygon(AntShape.ellipse(Vector2(x - 6.0, 28.0), Vector2(15.0, 5.0)), air_colour)
	for i in range(7):
		var share := i / 6.0
		_picture.draw_circle(Vector2(lerpf(-22.0, 24.0, share), -14.0 - 26.0 * sin(PI * share)), 2.4, TEXT_COLOUR, true, -1.0, true)
	_picture.draw_colored_polygon(PackedVector2Array([Vector2(16.0, -18.0), Vector2(31.0, -19.0), Vector2(26.0, -6.0)]), TEXT_COLOUR)
