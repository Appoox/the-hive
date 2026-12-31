# game/start/start_sign.gd
# One of the signs on the start picture (DESIGN.md §15.5): go on, or begin a new colony with a
# large or a small nest. A picture and no words (NOT_IN_V1 #25). The third way to begin (§15.9) has
# one too, for the page where one chooses what is in the game, and that has one that goes back.
#
# Since v0.13 (§15.12) there is one for any new colony, which leads to the ants and then to the nests, and beside those of the two nests one for a queen alone in the air. Those three
# have a word below them, as the ants before them do.
#
# If there is something to lose, a tap is not enough: a finger has to stay on it until the ring
# around it is full. A quick tap makes the ring jump, to show that.
class_name StartSign
extends TouchControl

signal chosen

enum Kind { GO_ON, LARGE_NEST, SMALL_NEST, CHOOSE, GO_BACK, NEW, ALONE, FURTHER }

# In design pixels: how large it is, how thick the ring around it is, and how large the picture
# in it is, as a share.
const SIZE := 250.0
const RING_WIDTH := 9.0
const PICTURE := 0.62
# How long a finger has to stay on it, in seconds, and how far a tap makes the ring jump.
const HOLD_TIME := 1.2
const WORDS: Dictionary[Kind, String] = {Kind.LARGE_NEST: "Large nest", Kind.SMALL_NEST: "Small nest", Kind.ALONE: "Queen alone"}
const FONT_SIZE := 38
const JUMPS_TO := 0.3
const FALLS_BACK := 1.6
# What there is on the sign for the page where one chooses: which of it, and whether that is lit.
const TO_CHOOSE: Array[Array] = [[Choice.Of.WORM, true], [Choice.Of.RAIN, false], [Choice.Of.PLANTS, true], [Choice.Of.SEASONS, true]]
const SMALL_SIGN := 0.42
# The arrow that means go back, on a circle whose radius is 1.
const ARROW: Array[Vector2] = [Vector2(-0.8, 0.0), Vector2(-0.05, -0.62), Vector2(-0.05, -0.24), Vector2(0.78, -0.24), Vector2(0.78, 0.24), Vector2(-0.05, 0.24), Vector2(-0.05, 0.62)]
# The triangle that means go on, on a circle whose radius is 1.
const TRIANGLE: Array[Vector2] = [Vector2(-0.42, -0.72), Vector2(0.84, 0.0), Vector2(-0.42, 0.72)]
# The nests as cross-sections, on a square from -1 to 1: where the ground begins, the shaft, and
# the chambers as [middle x, floor y, half width]. How thick the shaft is and how high a chamber.
const GROUND := -0.62
const SHAFTS := {
	Kind.LARGE_NEST: [Vector2(-0.1, -0.7), Vector2(-0.22, -0.25), Vector2(-0.05, 0.2), Vector2(-0.18, 0.72)],
	Kind.SMALL_NEST: [Vector2(-0.1, -0.7), Vector2(-0.22, -0.3), Vector2(-0.12, 0.05)],
	Kind.NEW: [Vector2(-0.1, -0.7), Vector2(-0.22, -0.3), Vector2(-0.12, 0.05)],
	Kind.ALONE: [],
}
const CHAMBERS := {
	Kind.LARGE_NEST: [Vector3(0.24, -0.2, 0.46), Vector3(-0.42, 0.28, 0.42), Vector3(0.22, 0.8, 0.5)],
	Kind.SMALL_NEST: [Vector3(0.1, 0.12, 0.5)],
	Kind.NEW: [Vector3(0.1, 0.12, 0.5)],
	Kind.ALONE: [],
}
# On the sign for any new colony there is a plus: where it is, and how long its arms are. And on the one for a queen alone the land lies far below her.
const PLUS_AT := Vector2(0.58, 0.62)
const PLUS := 0.3
const LAND_FROM := 0.34
const QUEEN_LONG := 1.12
const SHAFT_WIDTH := 0.17
const CHAMBER_HEIGHT := 0.27

var kind := Kind.GO_ON
# Whether a tap is not enough.
var has_to_be_held := false
# Whether it can be chosen at all.
var is_there := true
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var sky_colour := Color.WHITE
var queen_colour := Color.WHITE
# For the sign for the page where one chooses, and for the queen.
var signs: Signs

# How full the ring is.
var _share := 0.0


func _init() -> void:
	super()
	size = Vector2(SIZE, SIZE)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if kind != Kind.CHOOSE:
		return
	for i in range(TO_CHOOSE.size()):
		var one := ChoiceSign.new()
		one.of = TO_CHOOSE[i][0]
		one.is_lit = TO_CHOOSE[i][1]
		one.has_word = false
		one.soil_colour = soil_colour
		one.air_colour = air_colour
		one.signs = signs
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		one.scale = Vector2.ONE * SMALL_SIGN
		one.position = size / 2.0 + Vector2(-1.0 if i % 2 == 0 else 1.0, -1.0 if i < 2 else 1.0) * SIZE * 0.168 - Vector2(ChoiceSign.WIDTH, ChoiceSign.SIZE) / 2.0 * SMALL_SIGN
		add_child(one)


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= SIZE / 2.0


func _process(delta: float) -> void:
	var before := _share
	if _is_held and has_to_be_held and is_there:
		_share += delta / HOLD_TIME
		if _share >= 1.0:
			_is_held = false
			_share = 0.0
			chosen.emit()
	else:
		_share = maxf(_share - FALLS_BACK * delta, 0.0)
	if _share != before:
		queue_redraw()


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if canceled or not is_there or not _has_point(at):
		return
	if has_to_be_held:
		_share = maxf(_share, JUMPS_TO)
	else:
		chosen.emit()


func _draw() -> void:
	var middle := size / 2.0
	var brightness := 1.0 if is_there else 0.28
	if WORDS.has(kind):
		var font := ThemeDB.fallback_font
		var wide := font.get_string_size(WORDS[kind], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		draw_string(font, Vector2((SIZE - wide) / 2.0, SIZE + font.get_ascent(FONT_SIZE) + 6.0), WORDS[kind], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOUR)
	draw_circle(middle, SIZE / 2.0, Color(DARK_FILL_COLOUR, 0.72), true, -1.0, true)
	if _is_held and is_there:
		draw_circle(middle, SIZE / 2.0, LIT_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, SIZE / 2.0 - RING_WIDTH / 2.0, 0.0, TAU, 72, Color(TEXT_COLOUR, 0.3 * brightness), RING_WIDTH * 0.5, true)
	if _share > 0.0:
		draw_arc(middle, SIZE / 2.0 - RING_WIDTH / 2.0, -PI / 2.0, -PI / 2.0 + TAU * minf(_share, 1.0), 72, TEXT_COLOUR, RING_WIDTH, true)
	var scale_to := SIZE / 2.0 * PICTURE
	if kind == Kind.GO_ON:
		var triangle := PackedVector2Array()
		for corner in TRIANGLE:
			triangle.append(middle + corner * scale_to)
		draw_colored_polygon(triangle, Color(TEXT_COLOUR, brightness))
		triangle.append(triangle[0])
		draw_polyline(triangle, Color(TEXT_COLOUR, brightness), 3.0, true)
	elif kind == Kind.GO_BACK or kind == Kind.FURTHER:
		var arrow := PackedVector2Array()
		for corner in ARROW:
			arrow.append(middle + corner * scale_to * Vector2(1.0 if kind == Kind.GO_BACK else -1.0, 1.0))
		draw_colored_polygon(arrow, Color(TEXT_COLOUR, brightness))
	elif kind == Kind.ALONE:
		_draw_flight(middle, scale_to)
	elif kind != Kind.CHOOSE:
		_draw_nest(middle, scale_to, brightness)
		if kind == Kind.NEW:
			var plus := middle + PLUS_AT * scale_to
			draw_circle(plus, PLUS * 1.35 * scale_to, Color(DARK_FILL_COLOUR, 0.92), true, -1.0, true)
			for arm: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(plus - arm * PLUS * 0.8 * scale_to, plus + arm * PLUS * 0.8 * scale_to, TEXT_COLOUR, scale_to * 0.13, true)


# A young queen with her wings, high over the land.
func _draw_flight(middle: Vector2, scale_to: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = sky_colour
	box.set_corner_radius_all(roundi(scale_to * 0.16))
	draw_style_box(box, Rect2(middle - Vector2.ONE * scale_to, Vector2.ONE * scale_to * 2.0))
	box.bg_color = soil_colour
	box.corner_radius_top_left = 0
	box.corner_radius_top_right = 0
	draw_style_box(box, Rect2(middle + Vector2(-1.0, 1.0 - LAND_FROM) * scale_to, Vector2(2.0, LAND_FROM) * scale_to))
	draw_set_transform(middle + Vector2(0.0, -0.18) * scale_to, 0.62)
	signs.draw_young_queen(self, Vector2.ZERO, QUEEN_LONG * scale_to, queen_colour)
	draw_set_transform(Vector2.ZERO)


func _draw_nest(middle: Vector2, scale_to: float, brightness: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(sky_colour, brightness)
	box.set_corner_radius_all(roundi(scale_to * 0.16))
	draw_style_box(box, Rect2(middle - Vector2.ONE * scale_to, Vector2.ONE * scale_to * 2.0))
	box.bg_color = Color(soil_colour, brightness)
	box.corner_radius_top_left = 0
	box.corner_radius_top_right = 0
	draw_style_box(box, Rect2(middle + Vector2(-1.0, GROUND) * scale_to, Vector2(2.0, 1.0 - GROUND) * scale_to))
	var shaft := PackedVector2Array()
	for point: Vector2 in SHAFTS[kind]:
		shaft.append(middle + point * scale_to)
	draw_polyline(shaft, Color(air_colour, brightness), SHAFT_WIDTH * scale_to, true)
	for point in shaft.slice(1):
		draw_circle(point, SHAFT_WIDTH * scale_to / 2.0, Color(air_colour, brightness), true, -1.0, true)
	for chamber: Vector3 in CHAMBERS[kind]:
		var round_box := StyleBoxFlat.new()
		round_box.bg_color = Color(air_colour, brightness)
		round_box.set_corner_radius_all(roundi(CHAMBER_HEIGHT * scale_to * 0.45))
		round_box.corner_radius_bottom_left = roundi(CHAMBER_HEIGHT * scale_to * 0.2)
		round_box.corner_radius_bottom_right = round_box.corner_radius_bottom_left
		draw_style_box(round_box, Rect2(middle + Vector2(chamber.x - chamber.z, chamber.y - CHAMBER_HEIGHT) * scale_to, Vector2(chamber.z * 2.0, CHAMBER_HEIGHT) * scale_to))
