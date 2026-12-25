# game/hud/alarm_button.gd
# The button that raises the alarm (DESIGN.md §11.1, §15.4). One tap, and the player's ant lays
# alarm for a few seconds wherever it goes. The ring around the button shows how much longer.
# Nothing keeps the player from a false alarm.
class_name AlarmButton
extends TouchControl

# Much smaller than the button below it, so that nobody presses it by accident: about 7 mm on
# the OnePlus 12, in design pixels.
const SIZE := Vector2(104.0, 104.0)
const RING_WIDTH := 5.0
# The sign: a drop of scent, and rings that spread from it.
const DROP_RADIUS := 9.0
const WAVES: Array[float] = [20.0, 30.0]
const WAVE_ANGLE := 0.62
const WAVE_WIDTH := 5.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var colour := Color.WHITE

# How much of the time that it lays alarm is left, from 0 to 1.
var _left := 0.0


func _init() -> void:
	super()
	size = SIZE


func _ready() -> void:
	driver.ticked.connect(_read)


# Only the circle counts, and not the corners around it, for the same reason.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= size.x / 2.0


func _read() -> void:
	var ant := driver.possessed_ant()
	var left := ant.alarm_left / driver.world.alarm().lay_time if ant != null else 0.0
	if left != _left:
		_left = left
		queue_redraw()


func _landed(_at: Vector2) -> void:
	driver.raise_alarm()
	queue_redraw()


func _lifted(_at: Vector2, _canceled: bool) -> void:
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, 0.0, TAU, 48, Color(colour, 0.35), RING_WIDTH * 0.7, true)
	if _left > 0.0:
		draw_arc(middle, size.x / 2.0 - RING_WIDTH, -PI / 2.0, -PI / 2.0 + TAU * _left, 48, colour, RING_WIDTH * 1.4, true)
	draw_circle(middle, DROP_RADIUS, colour, true, -1.0, true)
	for i in range(WAVES.size()):
		for side: float in [0.0, PI]:
			draw_arc(middle, WAVES[i], side - WAVE_ANGLE, side + WAVE_ANGLE, 16, Color(colour, 1.0 - i * 0.25), WAVE_WIDTH, true)
