# game/hud/wings_button.gd
# The button that makes the player go on as the young queen who is ready to fly (DESIGN.md §8.7). It is there only while she waits on the hill, wherever the
# player's ant is by then, and the ring around it shows for how much longer that will be. After that she flies off by herself.
class_name WingsButton
extends TouchControl

# About 9 mm on the OnePlus 12, in design pixels.
const SIZE := Vector2(136.0, 136.0)
const RING_WIDTH := 5.0
const QUEEN_LENGTH := 62.0
# It swells a little by turns, because it is there only once in a game: by this share, so often a second.
const SWELLS := 0.05
const SWELLS_PER_SECOND := 0.8

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var queen_colour := Color.WHITE
var mark_colour := Color.WHITE

var _left := 0.0
var _seconds := 0.0
var _signs := Signs.new()


func _init() -> void:
	super()
	size = SIZE
	pivot_offset = SIZE / 2.0
	visible = false  # Until there is one.


func _ready() -> void:
	driver.ticked.connect(_read)
	_read()


# Only the circle counts, and not the corners around it.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= size.x / 2.0


func _process(delta: float) -> void:
	if not visible or driver.speed == 0:
		return
	_seconds += delta
	scale = Vector2.ONE * (1.0 + SWELLS * sin(_seconds * SWELLS_PER_SECOND * TAU))


func _read() -> void:
	var swarming := driver.world.swarming()
	visible = _is_held or swarming.offered(driver.world) != null
	var left := clampf(swarming.waits / swarming.waits_for, 0.0, 1.0)
	if visible and absf(left - _left) > 0.004:
		_left = left
		queue_redraw()


func _landed(_at: Vector2) -> void:
	driver.fly()
	queue_redraw()


func _lifted(_at: Vector2, _canceled: bool) -> void:
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, 0.0, TAU, 48, Color(mark_colour, 0.22), RING_WIDTH, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, -PI / 2.0, -PI / 2.0 + TAU * _left, 48, mark_colour, RING_WIDTH * 1.3, true)
	_signs.draw_young_queen(self, middle + Vector2(0.0, 6.0), QUEEN_LENGTH, queen_colour)
