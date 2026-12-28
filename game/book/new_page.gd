# game/book/new_page.gd
# Looks out for what the player meets for the first time (Encounters), and puts its page into the small book. Then a little open book flies from the player's ant to the pause
# button, and that has a golden disc on it until all new pages have been looked at (DESIGN.md §11.5).
class_name NewPage
extends Control

# How often it looks, how long it takes at least from one new page to the next, and until the first, all in seconds.
const LOOKS_EVERY := 0.5
const APART := 9.0
const FIRST_AFTER := 6.0
# So long the little book flies, in seconds, how large it is at first and in the end, in design pixels, and how far it goes up on its way.
const FLIES_FOR := 1.5
const LARGE := Vector2(190.0, 70.0)
const ARC := 160.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var book: Book
var pause_button: PauseButton
var tile_render_size := 0.0

var _until_look := LOOKS_EVERY
var _until_next := FIRST_AFTER
var _played := 0.0
var _flown := -1.0
var _from := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_news()


# The disc on the pause button says how many pages are new.
func show_news() -> void:
	pause_button.news = book.unread()


func _process(delta: float) -> void:
	if _flown >= 0.0:
		_flown += delta
		if _flown >= FLIES_FOR:
			_flown = -1.0
			show_news()
		queue_redraw()
	if driver.speed != 1 or not is_visible_in_tree():
		return  # In a pause, and while the colony rests, nobody meets anything.
	_played += delta
	_until_next -= delta
	_until_look -= delta
	if _until_look > 0.0 or _until_next > 0.0:
		return
	_until_look = LOOKS_EVERY
	for page in book.pages:
		if not page.is_met and Encounters.has_met(page.id, driver, _played):
			book.meet(page)
			_until_next = APART
			_set_off()
			return


func _set_off() -> void:
	var ant := driver.possessed_ant()
	_from = get_viewport().get_canvas_transform() * (driver.drawn_pose(ant).position * tile_render_size) if ant != null else size / 2.0
	_from = _from.clamp(size * 0.15, size * 0.85)
	_flown = 0.0


func _draw() -> void:
	if _flown < 0.0:
		return
	var share := smoothstep(0.0, 1.0, clampf((_flown - 0.45) / (FLIES_FOR - 0.45), 0.0, 1.0))
	var appears := smoothstep(0.0, 0.3, _flown)
	var at := _from.lerp(pause_button.global_position + pause_button.size / 2.0, share) - Vector2(0.0, ARC * sin(share * PI) + 40.0 * appears * (1.0 - share))
	var wide := lerpf(LARGE.x, LARGE.y, share) * (0.6 + 0.4 * appears)
	draw_circle(at, wide * 0.42, Color(BookButton.NEWS_COLOUR, 0.22 * appears * (1.0 - share)), true, -1.0, true)
	BookButton.draw_book(self, at, wide, appears)
