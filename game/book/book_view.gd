# game/book/book_view.gd
# The small book, open, over the game that is paused (DESIGN.md §11.5). It shows one page, with its picture and its text, and arrows to the next and the last one. A swipe
# turns the page too. The sign with small squares goes to an overview of all pages that there are, as small pictures, and a tap on one of them opens it. The cross closes it.
class_name BookView
extends TouchControl

signal closed

# In design pixels: the sheet that a page is on, the picture on it and the text below that.
const SHEET := Vector2(1180.0, 990.0)
const PICTURE := Vector2(1120.0, 630.0)
const MARGIN := 30.0
const TEXT_FROM := 34.0
const FONT_SIZE := 44
const LINE_GAP := 10.0
const NUMBER_SIZE := 28
const CORNER_RADIUS := 26
# The overview: how much room there is for the small pictures, how far they are apart, and how many there are in a row for so many pages at most.
const OVERVIEW := Vector2(1640.0, 990.0)
const GAP := 18.0
const IN_A_ROW: Array[Vector2i] = [Vector2i(12, 4), Vector2i(20, 5), Vector2i(30, 6), Vector2i(49, 7), Vector2i(56, 8), Vector2i(72, 9)]
# The round buttons beside the sheet.
const BUTTON := 118.0
const BESIDE := 44.0
# A swipe goes at least so far. And so long it takes until the next page is there, in seconds, which comes from so far beside.
const SWIPE := 90.0
const TURNS_IN := 0.22
const COMES_FROM := 90.0
const DIM_COLOUR_BEHIND := Color(0.03, 0.02, 0.015, 0.74)
const PAPER_COLOUR := Color(0.955, 0.915, 0.82)
const INK_COLOUR := Color(0.2, 0.14, 0.09)

enum Hit { NOTHING, CLOSE, OVERVIEW, LAST, NEXT }

# Set by the owning view before this enters the tree.
var book: Book

var _met: Array[Book.Page] = []
var _at := -1  # which of them is open, or -1 for the overview
var _picture: Texture2D
var _small: Texture2D
var _slides := 0.0  # from -1 or 1, for a page that has just been turned, to 0
var _came_down := Vector2.ZERO
var _pressed := Hit.NOTHING


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	get_tree().quit_on_go_back = false  # On a phone that closes the book, and not the game.
	_met = book.met()
	resized.connect(queue_redraw)
	# What is new comes first.
	for i in range(_met.size()):
		if not _met[i].is_read:
			_open(i)
			return


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		closed.emit()


func _process(delta: float) -> void:
	if _slides != 0.0:
		_slides = move_toward(_slides, 0.0, delta / TURNS_IN)
		queue_redraw()


# Which page is open, by its id, or "" for the overview. For the checks.
func shown() -> String:
	return _met[_at].id if _at >= 0 else ""


func _open(number: int, from := 0.0) -> void:
	_at = clampi(number, -1, _met.size() - 1)
	_slides = from
	if _at >= 0:
		_picture = book.picture_of(_met[_at])
		book.read(_met[_at])
	queue_redraw()


func _turn(by: int) -> void:
	if _at >= 0 and _at + by >= 0 and _at + by < _met.size():
		_open(_at + by, float(by))


# --- Where things are --------------------------------------------------------------------------------------

func _sheet() -> Rect2:
	var area := TouchControl.safe_area(get_viewport())
	var wanted := SHEET if _at >= 0 else OVERVIEW
	var fits := Vector2(minf(wanted.x, area.size.x - (BUTTON + BESIDE) * 2.0), minf(wanted.y, area.size.y - 60.0))
	return Rect2(area.get_center() - fits / 2.0, fits)


func _middle_of(button: Hit) -> Vector2:
	var sheet := _sheet()
	match button:
		Hit.CLOSE:
			return Vector2(sheet.end.x + BESIDE + BUTTON / 2.0, sheet.position.y + BUTTON / 2.0)
		Hit.OVERVIEW:
			return Vector2(sheet.position.x - BESIDE - BUTTON / 2.0, sheet.position.y + BUTTON / 2.0)
		Hit.LAST:
			return Vector2(sheet.position.x - BESIDE - BUTTON / 2.0, sheet.get_center().y)
	return Vector2(sheet.end.x + BESIDE + BUTTON / 2.0, sheet.get_center().y)


func _is_there(button: Hit) -> bool:
	match button:
		Hit.CLOSE:
			return true
		Hit.OVERVIEW:
			return _at >= 0 and _met.size() > 1
		Hit.LAST:
			return _at > 0
		Hit.NEXT:
			return _at >= 0 and _at < _met.size() - 1
	return false


# Where the small picture of a page is in the overview.
func _place_of(number: int) -> Rect2:
	var in_a_row := IN_A_ROW[-1].y
	for step in IN_A_ROW:
		if _met.size() <= step.x:
			in_a_row = step.y
			break
	var sheet := _sheet().grow(-MARGIN)
	var wide := (sheet.size.x - GAP * (in_a_row - 1)) / in_a_row
	var each := Vector2(wide, wide * PICTURE.y / PICTURE.x)
	return Rect2(sheet.position + Vector2((each.x + GAP) * (number % in_a_row), (each.y + GAP) * floori(number / float(in_a_row))), each)


func _hit(at: Vector2) -> Hit:
	for button: Hit in [Hit.CLOSE, Hit.OVERVIEW, Hit.LAST, Hit.NEXT]:
		if _is_there(button) and at.distance_to(_middle_of(button)) <= BUTTON * 0.62:
			return button
	return Hit.NOTHING


# --- The finger --------------------------------------------------------------------------------------------

func _landed(at: Vector2) -> void:
	_came_down = at
	_pressed = _hit(at)
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	var button := _pressed
	_pressed = Hit.NOTHING
	queue_redraw()
	if canceled:
		return
	if button != Hit.NOTHING:
		if _hit(at) == button:
			match button:
				Hit.CLOSE:
					closed.emit()
				Hit.OVERVIEW:
					_open(-1)
				Hit.LAST:
					_turn(-1)
				Hit.NEXT:
					_turn(1)
		return
	var gone := at.x - _came_down.x
	if _at >= 0:
		if absf(gone) >= SWIPE and absf(gone) > absf(at.y - _came_down.y):
			_turn(-1 if gone > 0.0 else 1)
		return
	for i in range(_met.size()):
		if _place_of(i).has_point(at) and _place_of(i).has_point(_came_down):
			_open(i)
			return


# --- Drawing -----------------------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM_COLOUR_BEHIND)
	var sheet := _sheet()
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER_COLOUR
	paper.set_corner_radius_all(CORNER_RADIUS)
	paper.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	paper.shadow_size = 22
	draw_style_box(paper, sheet)
	if _at >= 0:
		_draw_page(sheet)
	else:
		_draw_overview()
	for button: Hit in [Hit.CLOSE, Hit.OVERVIEW, Hit.LAST, Hit.NEXT]:
		if _is_there(button):
			_draw_button(button)


func _draw_page(sheet: Rect2) -> void:
	var page := _met[_at]
	var font := ThemeDB.fallback_font
	var opacity := 1.0 - absf(_slides)
	var aside := Vector2(_slides * COMES_FROM, 0.0)
	var wide := sheet.size.x - MARGIN * 2.0
	var picture := Rect2(sheet.position + Vector2(MARGIN, MARGIN) + aside, Vector2(wide, wide * PICTURE.y / PICTURE.x))
	if _picture != null:
		draw_texture_rect(_picture, picture, false, Color(Color.WHITE, opacity))
	draw_rect(picture, Color(INK_COLOUR, 0.55 * opacity), false, 3.0)
	# In the middle of the room below the picture, however many lines it has.
	var room := sheet.end.y - picture.end.y - TEXT_FROM - NUMBER_SIZE * 1.6
	var text_wide := wide - MARGIN * 2.0
	var high := font.get_multiline_string_size(page.text, HORIZONTAL_ALIGNMENT_CENTER, text_wide, FONT_SIZE).y
	var from := Vector2(sheet.position.x + MARGIN * 2.0 + aside.x, picture.end.y + TEXT_FROM + maxf((room - high) / 2.0, 0.0) + font.get_ascent(FONT_SIZE))
	draw_multiline_string(font, from, page.text, HORIZONTAL_ALIGNMENT_CENTER, text_wide, FONT_SIZE, -1, Color(INK_COLOUR, opacity))
	var number := "%d / %d" % [_at + 1, _met.size()]
	draw_string(font, Vector2(sheet.position.x, sheet.end.y - NUMBER_SIZE * 0.7), number, HORIZONTAL_ALIGNMENT_CENTER, sheet.size.x, NUMBER_SIZE, Color(INK_COLOUR, 0.55))


func _draw_overview() -> void:
	if _small == null:
		_small = load(Book.SMALL) as Texture2D
	var rows := ceilf(book.pages.size() / float(Book.SMALL_ACROSS))
	var cell := _small.get_size() / Vector2(Book.SMALL_ACROSS, rows)
	for i in range(_met.size()):
		var place := _place_of(i)
		var number := _met[i].number
		draw_texture_rect_region(_small, place, Rect2(Vector2(number % Book.SMALL_ACROSS, floori(number / float(Book.SMALL_ACROSS))) * cell, cell))
		var is_new := not _met[i].is_read
		draw_rect(place, BookButton.NEWS_COLOUR if is_new else Color(INK_COLOUR, 0.55), false, 7.0 if is_new else 3.0)


func _draw_button(button: Hit) -> void:
	var middle := _middle_of(button)
	draw_circle(middle, BUTTON / 2.0, Color(DARK_FILL_COLOUR, 0.8), true, -1.0, true)
	if _pressed == button:
		draw_circle(middle, BUTTON / 2.0, LIT_FILL_COLOUR, true, -1.0, true)
	match button:
		Hit.CLOSE:
			for side: float in [-1.0, 1.0]:
				draw_line(middle + Vector2(-21.0, -21.0 * side), middle + Vector2(21.0, 21.0 * side), TEXT_COLOUR, 9.0, true)
		Hit.OVERVIEW:
			for x in range(3):
				for y in range(3):
					draw_rect(Rect2(middle + Vector2(-27.0 + x * 20.0, -27.0 + y * 20.0), Vector2(14.0, 14.0)), TEXT_COLOUR)
		_:
			var way := -1.0 if button == Hit.LAST else 1.0
			draw_polyline(PackedVector2Array([middle + Vector2(-10.0 * way, -25.0), middle + Vector2(13.0 * way, 0.0), middle + Vector2(-10.0 * way, 25.0)]), TEXT_COLOUR, 10.0, true)
