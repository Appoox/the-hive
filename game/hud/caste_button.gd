# game/hud/caste_button.gd
# The button that makes the player go on as another ant (DESIGN.md §7.4): from a worker as a soldier
# that is near, and from a soldier as a worker. Its sign shows which. It has a place of its own beside
# the button for everything else (DeedButton), because soldiers are mostly with the larvae, and there
# that one is for taking up a larva.
class_name CasteButton
extends TouchControl

# About 8 mm on the OnePlus 12, in design pixels.
const SIZE := Vector2(120.0, 120.0)
const RING_WIDTH := 5.0
const ANT_LENGTH := 70.0
# Ants come and go. It stays for so long after the last one has gone, in seconds.
const STAYS_FOR := 0.6

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var mark_colour := Color.WHITE

var _is_soldier_near := false
var _gone_for := INF
var _worker_sign: ArrayMesh
var _soldier_sign: ArrayMesh


func _init() -> void:
	super()
	size = SIZE
	visible = false  # Until there is somebody.


func _ready() -> void:
	_worker_sign = AntShape.sign_from_above(ANT_LENGTH)
	_soldier_sign = AntShape.sign_from_above(ANT_LENGTH, true)
	driver.ticked.connect(_read)
	_read()


# Only the circle counts, and not the corners around it.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= size.x / 2.0


func shows_soldier() -> bool:
	return visible and _is_soldier_near


func _read() -> void:
	var other := driver.world.other_to_go_on_as()
	if other == null:
		_gone_for += driver.world.tick_seconds
		visible = _is_held or _gone_for < STAYS_FOR
		return
	_gone_for = 0.0
	visible = true
	var is_soldier := other.caste == Ant.Caste.SOLDIER
	if is_soldier != _is_soldier_near:
		_is_soldier_near = is_soldier
		queue_redraw()


func _landed(_at: Vector2) -> void:
	driver.go_on()
	queue_redraw()


func _lifted(_at: Vector2, _canceled: bool) -> void:
	queue_redraw()


# The ant that the player would go on as, in the colour that marks the player's.
func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, 0.0, TAU, 48, Color(mark_colour, 0.5), RING_WIDTH, true)
	draw_mesh(_soldier_sign if _is_soldier_near else _worker_sign, null, Transform2D(-PI / 2.0, middle + Vector2(0.0, 5.0)), mark_colour)
