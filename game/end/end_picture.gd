# game/end/end_picture.gd
# What there is to see when the last ant of a colony is gone (DESIGN.md §15.5): its life once
# more, in a few seconds. The nest grows as it was dug, which the owning view shows
# (show_nest_at). Below it a curve is drawn of how many ants there were, with a sign for every
# worm that came, crossed out if it was killed, and one for the queen's death. Then there are
# five numbers: how many minutes it lived, how many ants it had at most, how many larvae it
# raised, how many crumbs it brought home, and how many of the worms it killed. And at last the
# sign for another colony.
#
# A touch anywhere goes straight to the numbers.
class_name EndPicture
extends CanvasLayer

signal begins_anew

# How long it takes to show a life, in seconds: so long for every minute of it, but no less and no
# more than this. And how long it waits before that.
const FOR_A_MINUTE := 0.22
const LAPSE := Vector2(5.0, 11.0)
const WAITS := 1.2
# How long a number counts up, and how long after it the next one begins, in seconds.
const COUNTS_UP_IN := 0.8
const NEXT_AFTER := 0.4
const DARKNESS := Color(0.05, 0.035, 0.025, 0.3)
# Where the curve is and where the numbers are, as shares of the height of the screen, and what is
# left free beside them, in design pixels: on the right there is room for the sign.
const CURVE := Vector2(0.72, 0.855)
const NUMBERS_AT := 0.93
const LEFT := 110.0
const RIGHT := 420.0
const LINE_WIDTH := 5.0
const FONT_SIZE := 52

# All set by the owning view before this enters the tree.
var chronicle: Chronicle
# Shows the nest as it was after so many seconds.
var show_nest_at: Callable
var signs := Signs.new()

var _dark := ColorRect.new()
var _drawing := Control.new()
var _again := AgainButton.new()
# How long it has been there, in seconds, and how much of the life has been shown, from 0 to 1.
var _passed := 0.0
var _share := 0.0
# How long the numbers have been there.
var _counting := 0.0


func _ready() -> void:
	_dark.color = Color(DARKNESS, 0.0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing behind it can be touched.
	_dark.gui_input.connect(_touched)
	add_child(_dark)
	_drawing.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drawing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawing.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.
	_drawing.draw.connect(_draw_life)
	add_child(_drawing)
	_again.is_large = true
	_again.visible = false
	_again.tapped.connect(func() -> void: begins_anew.emit())
	add_child(_again)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	show_nest_at.call(0.0)


func _fit_to_screen() -> void:
	var area := TouchControl.safe_area(get_viewport())
	_again.position = Vector2(area.end.x - AgainButton.LARGE.x - 70.0, area.end.y - AgainButton.LARGE.y - 48.0)


func _touched(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _passed > 0.5:
		_passed = maxf(_passed, WAITS + _lapse())


func _lapse() -> float:
	return clampf(chronicle.seconds / 60.0 * FOR_A_MINUTE, LAPSE.x, LAPSE.y)


func _process(delta: float) -> void:
	_passed += delta
	_dark.color.a = move_toward(_dark.color.a, DARKNESS.a, delta * 0.4)
	var share := clampf((_passed - WAITS) / _lapse(), 0.0, 1.0)
	if share != _share:
		_share = share
		show_nest_at.call(share * chronicle.seconds)
	if _share >= 1.0:
		_counting += delta
		_again.visible = _counting >= NEXT_AFTER * 5.0
	_drawing.queue_redraw()


# --- Drawing it -----------------------------------------------------------------------------

func _draw_life() -> void:
	var screen := _drawing.size
	var from := Vector2(LEFT, screen.y * CURVE.y)
	var reach := Vector2(screen.x - LEFT - RIGHT, screen.y * (CURVE.y - CURVE.x))
	_drawing.draw_line(from, from + Vector2(reach.x, 0.0), TouchControl.DIM_COLOUR, 3.0, true)
	var line := _curve(from, reach)
	if line.size() > 1:
		var filled := line.duplicate()
		filled.append(Vector2(line[-1].x, from.y))
		filled.append(from)
		if line[-1].x > from.x + 2.0:
			_drawing.draw_colored_polygon(filled, Color(TouchControl.TEXT_COLOUR, 0.12))
		_drawing.draw_polyline(line, TouchControl.TEXT_COLOUR, LINE_WIDTH, true)
	var now := _share * chronicle.seconds
	for i in range(chronicle.worms_at.size()):
		if chronicle.worms_at[i] <= now:
			var x := from.x + reach.x * chronicle.worms_at[i] / maxf(chronicle.seconds, 1.0)
			_drawing.draw_line(Vector2(x, from.y - reach.y - 6.0), Vector2(x, from.y), Color(signs.worm_colour, 0.35), 2.0, true)
			signs.draw_worm(_drawing, Vector2(x, from.y - reach.y - 30.0), chronicle.worms_ended[i] == Chronicle.Visit.KILLED)
	if chronicle.queen_died_at >= 0 and chronicle.queen_died_at <= now:
		var x := from.x + reach.x * chronicle.queen_died_at / maxf(chronicle.seconds, 1.0)
		_drawing.draw_line(Vector2(x, from.y - reach.y), Vector2(x, from.y), Color(signs.queen_colour, 0.6), 3.0, true)
		signs.draw_queen(_drawing, Vector2(x, from.y - reach.y - 74.0))
		signs.draw_cross(_drawing, Vector2(x, from.y - reach.y - 74.0))
	if _share < 1.0 and not line.is_empty():
		# An ant goes along the end of the curve.
		signs.draw_ant(_drawing, line[-1] + Vector2(6.0, -34.0))
	if _counting > 0.0:
		_draw_numbers(screen)


# How many ants there were up to now, as a line from the left.
func _curve(from: Vector2, reach: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	var now := _share * chronicle.seconds
	var most := maxf(chronicle.most_ants, 1.0)
	for i in range(chronicle.ants.size()):
		var at := i * Chronicle.COUNTS_EVERY
		var high := chronicle.ants[i] / most
		if at > now:
			if i > 0:
				var part := inverse_lerp(at - Chronicle.COUNTS_EVERY, at, now)
				line.append(from + Vector2(reach.x * now / maxf(chronicle.seconds, 1.0), -reach.y * lerpf(chronicle.ants[i - 1] / most, high, part)))
			break
		line.append(from + Vector2(reach.x * minf(at / maxf(chronicle.seconds, 1.0), 1.0), -reach.y * high))
	return line


func _draw_numbers(screen: Vector2) -> void:
	var step := (screen.x - LEFT - RIGHT) / 5.0
	for i in range(5):
		var counted := (_counting - NEXT_AFTER * i) / COUNTS_UP_IN
		if counted <= 0.0:
			return
		var share := smoothstep(0.0, 1.0, counted)
		var middle := Vector2(LEFT + step * i + Signs.SIZE / 2.0, screen.y * NUMBERS_AT)
		var text := ""
		match i:
			0:
				signs.draw_clock(_drawing, middle)
				text = str(roundi(chronicle.seconds / 60.0 * share))
			1:
				signs.draw_ant(_drawing, middle)
				text = str(roundi(chronicle.most_ants * share))
			2:
				signs.draw_larva(_drawing, middle)
				text = str(roundi(chronicle.larvae_raised * share))
			3:
				signs.draw_crumbs(_drawing, middle)
				text = str(roundi(chronicle.crumbs_brought * share))
			4:
				signs.draw_worm(_drawing, middle, true)
				text = "%d/%d" % [roundi(chronicle.worms_killed() * share), chronicle.worms_at.size()]
		Signs.draw_number(_drawing, middle, text, FONT_SIZE)
