# game/hud/again_button.gd
# Begins another colony when this one is dead (DESIGN.md §8.5): an arrow that goes round, in
# the middle of the screen. How a game ends will get more than that in v0.6.
class_name AgainButton
extends TouchControl

signal tapped

const SIZE := Vector2(240.0, 240.0)
const RADIUS := 62.0
const WIDTH := 14.0
const HEAD := 34.0


func _init() -> void:
	super()
	size = SIZE
	visible = false


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, Color(DARK_FILL_COLOUR, 0.75), true, -1.0, true)
	if _is_held:
		draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, RADIUS, -PI * 0.3, PI * 1.35, 48, TEXT_COLOUR, WIDTH, true)
	var tip := middle + Vector2.from_angle(-PI * 0.3) * RADIUS
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-HEAD * 0.75, -HEAD * 0.55), tip + Vector2(HEAD * 0.45, -HEAD * 0.75), tip + Vector2(HEAD * 0.25, HEAD * 0.6)]), TEXT_COLOUR)
