# game/hud/scent_button.gd
# The button that shows scent plainly, by how strong it is, instead of as faint
# strands (DESIGN.md §5.5, §11.1). It belongs to the game and not to the debug tools,
# so it has a sign and no words (NOT_IN_V1 #25): three curling strands.
class_name ScentButton
extends TouchControl

# It was tapped, and this is what it says from now on.
signal toggled(is_on: bool)

# In design pixels. As large as the debug tools' buttons, for a thumb.
const SIZE := Vector2(120.0, 90.0)
const CORNER_RADIUS := 12
# The strands: how far apart they are, how high, how far they swing to each side and
# how thick they are.
const STRAND_GAP := 24.0
const STRAND_HEIGHT := 50.0
const STRAND_SWING := 6.0
const STRAND_WIDTH := 5.0
const STRAND_POINTS := 16

var is_on := false


func _init() -> void:
	super()
	size = SIZE


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		is_on = not is_on
		toggled.emit(is_on)


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = LIT_FILL_COLOUR if is_on or _is_held else DARK_FILL_COLOUR
	box.set_corner_radius_all(CORNER_RADIUS)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	for strand in range(-1, 2):
		var points := PackedVector2Array()
		for i in range(STRAND_POINTS + 1):
			var up := float(i) / STRAND_POINTS
			points.append(size / 2.0 + Vector2(strand * STRAND_GAP + sin(up * TAU) * STRAND_SWING, (0.5 - up) * STRAND_HEIGHT))
		draw_polyline(points, TEXT_COLOUR, STRAND_WIDTH, true)
