# game/hud/pause_button.gd
# The button that stops the game and lets it go on (DESIGN.md §11.1). Its sign is what a
# tap does next: two bars to stop, and an arrowhead to go on.
class_name PauseButton
extends TouchControl

signal tapped

# In design pixels: as large as the button beside it.
const SIZE := ScentButton.SIZE
const BAR_SIZE := Vector2(11.0, 42.0)
const BAR_GAP := 13.0
# The arrowhead's height, and how far it reaches from its back to its tip.
const ARROW_SIZE := Vector2(38.0, 46.0)

var is_paused := false:
	set(new_is_paused):
		is_paused = new_is_paused
		queue_redraw()

# How many pages of the small book are new (Book). They are to be found in the pause.
var news := 0:
	set(new_news):
		news = new_news
		queue_redraw()

# The arrowhead. Kept, because what is drawn needs it for as long as it is on the screen.
var _arrow: ArrayMesh


func _init() -> void:
	super()
	size = SIZE
	# A little to the right of the middle: that is where it looks centred.
	var back := SIZE.x / 2.0 - ARROW_SIZE.x * 0.4
	var top := (SIZE.y - ARROW_SIZE.y) / 2.0
	var shape := Silhouette.new()
	shape.add_shape(PackedVector2Array([Vector2(back, top), Vector2(back + ARROW_SIZE.x, SIZE.y / 2.0), Vector2(back, top + ARROW_SIZE.y)]),
		Vector2(back + ARROW_SIZE.x / 3.0, SIZE.y / 2.0))
	_arrow = shape.to_mesh()


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = LIT_FILL_COLOUR if is_paused or _is_held else DARK_FILL_COLOUR
	box.set_corner_radius_all(ScentButton.CORNER_RADIUS)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	if news > 0 and not is_paused:
		BookButton.draw_news(self, Vector2(BookButton.NEWS_RADIUS * 0.7, size.y - BookButton.NEWS_RADIUS * 0.7), news)
	if is_paused:
		draw_mesh(_arrow, null, Transform2D.IDENTITY, TEXT_COLOUR)
		return
	for side: float in [-1.0, 1.0]:
		draw_rect(Rect2(size / 2.0 + Vector2(side * (BAR_SIZE.x + BAR_GAP) / 2.0, 0.0) - BAR_SIZE / 2.0, BAR_SIZE), TEXT_COLOUR)
