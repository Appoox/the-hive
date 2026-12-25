# game/hud/again_button.gd
# An arrow that goes round, for beginning another colony (DESIGN.md §8.5, §15.5). It is large at
# the end of one, and small among the buttons at the top as soon as the queen is dead: from then
# on nothing is lost by leaving the old one alone.
class_name AgainButton
extends TouchControl

signal tapped

# In design pixels, how large it is and its arrow, for the large one. The small one is as large
# as the buttons beside it.
const LARGE := Vector2(240.0, 240.0)
const SMALL := ScentButton.SIZE
const RADIUS := 62.0
const WIDTH := 14.0
const HEAD := 34.0
const SMALL_SHARE := 0.42

var is_large := false:
	set(new_is_large):
		is_large = new_is_large
		size = LARGE if is_large else SMALL


func _init() -> void:
	super()
	size = SMALL


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var middle := size / 2.0
	if is_large:
		draw_circle(middle, size.x / 2.0, Color(DARK_FILL_COLOUR, 0.75), true, -1.0, true)
		if _is_held:
			draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR, true, -1.0, true)
	else:
		var box := StyleBoxFlat.new()
		box.bg_color = LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR
		box.set_corner_radius_all(ScentButton.CORNER_RADIUS)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
	var share := 1.0 if is_large else SMALL_SHARE
	draw_arc(middle, RADIUS * share, -PI * 0.3, PI * 1.35, 48, TEXT_COLOUR, WIDTH * share, true)
	var tip := middle + Vector2.from_angle(-PI * 0.3) * RADIUS * share
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-HEAD * 0.75, -HEAD * 0.55) * share, tip + Vector2(HEAD * 0.45, -HEAD * 0.75) * share,
		tip + Vector2(HEAD * 0.25, HEAD * 0.6) * share]), TEXT_COLOUR)
