# tools/touch_slider.gd
# One row of the tuning overlay: the name of a value, the value, and a slider
# that any finger can drag (TouchControl).
class_name TouchSlider
extends TouchControl

# The finger asks for this value. The slider does not take it by itself: its
# owner sets `value` once whatever uses the value has accepted it, so the slider
# always shows what is in force.
signal asked(new_value: float)
# The finger has lifted.
signal let_go

# How far a finger moves, in design pixels, before the slider follows it: a
# little under a millimetre on the OnePlus 12. A touch that was not meant as a
# drag wobbles by less.
const SLACK := 12.0

const NAME_FONT_SIZE := 30
const VALUE_FONT_SIZE := 34
const FILE_FONT_SIZE := 22
# Where things are in the row, down from its top.
const TEXT_BASELINE := 40.0
const TRACK_Y := 82.0
const FILE_BASELINE := 130.0
const TRACK_WIDTH := 8.0
const HANDLE_RADIUS := 24.0

# The section of tuning.json that has the value, and its key there.
var section := ""
var value_name := ""
# Follows the number, with a space if it takes one.
var unit := ""
var lowest := 0.0
var highest := 1.0
var step := 0.1
# The value in force.
var value := 0.0:
	set(new_value):
		value = new_value
		queue_redraw()
# The value in tuning.json, marked on the track once the two differ.
var file_value := 0.0

# Where the finger started to pull the handle, and the value there.
var _start_x := 0.0
var _start_value := 0.0
var _is_pulling := false


# Whether the value in force is another than tuning.json's.
func is_changed() -> bool:
	return value != file_value


func _landed(at: Vector2) -> void:
	_start_x = at.x
	_start_value = value
	_is_pulling = false
	queue_redraw()


# The handle moves as far as the finger has moved, wherever in the row the
# finger landed. If it jumped to the finger, any stray touch would change the
# value, and a thumb would hide the handle it is pulling.
func _moved(to: Vector2) -> void:
	if not _is_pulling:
		if absf(to.x - _start_x) < SLACK:
			return
		_is_pulling = true
		_start_x = to.x
	var pulled := (to.x - _start_x) / _track_length() * (highest - lowest)
	var on_step := lowest + roundf((_start_value + pulled - lowest) / step) * step
	# Through text and back, so that the value in force is exactly the one shown
	# and copied: 0.05 * 3 is not quite 0.15.
	var new_value := float(_written(clampf(on_step, lowest, highest)))
	if new_value != value:
		asked.emit(new_value)


func _lifted(_at: Vector2, _canceled: bool) -> void:
	queue_redraw()
	let_go.emit()


func _track_length() -> float:
	return size.x - HANDLE_RADIUS * 2.0


# How far along the row a value is.
func _x_of(some_value: float) -> float:
	return HANDLE_RADIUS + _track_length() * inverse_lerp(lowest, highest, some_value)


# A number as it is written in tuning.json.
func _written(number: float) -> String:
	return JSON.stringify(number)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0.0, TEXT_BASELINE), value_name, HORIZONTAL_ALIGNMENT_LEFT, -1,
		NAME_FONT_SIZE, TEXT_COLOUR)
	draw_string(font, Vector2(0.0, TEXT_BASELINE), _written(value) + unit, HORIZONTAL_ALIGNMENT_RIGHT, size.x,
		VALUE_FONT_SIZE, CHANGED_COLOUR if is_changed() else TEXT_COLOUR)

	var start := Vector2(HANDLE_RADIUS, TRACK_Y)
	var handle := Vector2(_x_of(value), TRACK_Y)
	draw_line(start, Vector2(size.x - HANDLE_RADIUS, TRACK_Y), LIT_FILL_COLOUR, TRACK_WIDTH)
	draw_line(start, handle, DIM_COLOUR, TRACK_WIDTH)
	if is_changed():
		var x := _x_of(file_value)
		draw_line(Vector2(x, TRACK_Y - HANDLE_RADIUS), Vector2(x, TRACK_Y + HANDLE_RADIUS), TEXT_COLOUR, 3.0)
		# Centred on the mark, but kept within the row.
		var words := _written(file_value)
		var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, FILE_FONT_SIZE).x
		draw_string(font, Vector2(clampf(x - width * 0.5, 0.0, size.x - width), FILE_BASELINE), words,
			HORIZONTAL_ALIGNMENT_LEFT, -1, FILE_FONT_SIZE, TEXT_COLOUR)
	draw_circle(handle, HANDLE_RADIUS * (1.2 if _is_held else 1.0),
		CHANGED_COLOUR if is_changed() else TEXT_COLOUR, true, -1.0, true)
