# tools/touch_button.gd
# A button for the debug tools, tapped by any finger (TouchControl).
class_name TouchButton
extends TouchControl

# A finger that landed on the button lifted while still over it.
signal tapped

const FONT_SIZE := 28
const CORNER_RADIUS := 12
# Room on either side of the words, unless somebody sets another.
const PADDING := 14.0

var padding := PADDING:
	set(new_padding):
		padding = new_padding
		update_minimum_size()
var text := "":
	set(new_text):
		text = new_text
		update_minimum_size()
		queue_redraw()
# Drawn as the chosen one, for a tab.
var is_chosen := false:
	set(new_is_chosen):
		is_chosen = new_is_chosen
		queue_redraw()
# Drawn in the colour for whatever differs from tuning.json.
var is_marked := false:
	set(new_is_marked):
		is_marked = new_is_marked
		queue_redraw()
# Whether it lies right on the game, which can be as bright as snow, and not on a panel, which is dark.
var is_on_game := false:
	set(new_is_on_game):
		is_on_game = new_is_on_game
		queue_redraw()
# A disabled button is dim and cannot be tapped.
var is_enabled := true:
	set(new_is_enabled):
		is_enabled = new_is_enabled
		queue_redraw()


func _get_minimum_size() -> Vector2:
	var words := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	return Vector2(words.x + padding * 2.0, words.y)


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if is_enabled and not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = LIT_FILL_COLOUR if is_enabled and (is_chosen or _is_held) else (DARK_FILL_COLOUR if is_on_game else FILL_COLOUR)
	box.set_corner_radius_all(CORNER_RADIUS)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var colour := TEXT_COLOUR
	if not is_enabled:
		colour = DIM_COLOUR
	elif is_marked:
		colour = CHANGED_COLOUR
	var font := ThemeDB.fallback_font
	# Centred by the height of the font rather than of these letters, so that
	# the words on a row of buttons line up.
	var baseline := (size.y + font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	draw_string(font, Vector2(0.0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, colour)
