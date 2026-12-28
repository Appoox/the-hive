# game/book/book_button.gd
# The button that opens the small book (DESIGN.md §11.5). It is among the buttons at the top during a pause. A golden disc says how many pages in it are new.
class_name BookButton
extends TouchControl

signal tapped

const SIZE := ScentButton.SIZE
# The open book that is its sign: half its width and height, as a share of the button, and how far its pages go up at the sides.
const HALF := Vector2(0.31, 0.2)
const RISES := 0.055
const PAGE_COLOUR := Color(0.95, 0.91, 0.82)
const LINE_COLOUR := Color(0.42, 0.34, 0.26)
const NEWS_COLOUR := Color(1.0, 0.76, 0.28)
const NEWS_RADIUS := 17.0
const NEWS_FONT := 24

var news := 0:
	set(new_news):
		news = new_news
		queue_redraw()


func _init() -> void:
	super()
	size = SIZE


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and Rect2(Vector2.ZERO, size).has_point(at):
		tapped.emit()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR
	box.set_corner_radius_all(ScentButton.CORNER_RADIUS)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	draw_book(self, size / 2.0, size.x)
	if news > 0:
		draw_news(self, Vector2(size.x - NEWS_RADIUS * 0.7, NEWS_RADIUS * 0.7), news)


# An open book around `middle`, for a button that is so wide.
static func draw_book(canvas: CanvasItem, middle: Vector2, wide: float, opacity := 1.0) -> void:
	var half := HALF * wide
	var rises := RISES * wide
	for side: float in [-1.0, 1.0]:
		var outline := PackedVector2Array()
		for edge: float in [-1.0, 1.0]:
			for i in range(9):
				var share := i / 8.0 if edge < 0.0 else 1.0 - i / 8.0
				# Each page bulges a little on its way from the middle to its outer edge.
				outline.append(middle + Vector2(side * share * half.x, edge * half.y - sin(share * PI) * rises))
		canvas.draw_colored_polygon(outline, Color(PAGE_COLOUR, opacity))
		for line in range(3):
			var y := lerpf(-0.45, 0.45, line / 2.0) * half.y
			canvas.draw_line(middle + Vector2(side * half.x * 0.22, y - rises * 0.7), middle + Vector2(side * half.x * 0.8, y - rises * 0.6), Color(LINE_COLOUR, 0.75 * opacity), maxf(wide * 0.022, 1.0), true)
	canvas.draw_line(middle + Vector2(0.0, -half.y), middle + Vector2(0.0, half.y), Color(LINE_COLOUR, opacity), maxf(wide * 0.022, 1.0), true)


# So many pages are new.
static func draw_news(canvas: CanvasItem, at: Vector2, count: int) -> void:
	canvas.draw_circle(at, NEWS_RADIUS, NEWS_COLOUR, true, -1.0, true)
	var font := ThemeDB.fallback_font
	var text := str(count)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NEWS_FONT).x
	canvas.draw_string(font, at + Vector2(-wide / 2.0, (font.get_ascent(NEWS_FONT) - font.get_descent(NEWS_FONT)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, NEWS_FONT, Color(0.16, 0.1, 0.05))
