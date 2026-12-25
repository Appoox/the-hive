# game/hud/deed_button.gd
# The button for what the player's ant can do where it is (DESIGN.md §11.1, §15.4): take up
# a crumb or a larva, put it down, bring food to the store or to the queen, or close a tunnel.
# It is only there while there is something to do, and its sign says what (sim/handling.gd).
class_name DeedButton
extends TouchControl

# It is as large as a thumb needs, in design pixels: about 11 mm on the OnePlus 12.
const SIZE := Vector2(170.0, 170.0)
const RING_WIDTH := 5.0
# The signs: how large a crumb, a larva and an ant are in them, and the arrowhead that says
# whether it is taken up or put down.
const CRUMB_RADIUS := 23.0
const LARVA_LENGTH := 34.0
const QUEEN_LENGTH := 78.0
const ANT_LENGTH := 92.0
const JAW_LENGTH := 40.0
const JAW_WIDTH := 13.0
const JAW_POINTS := 10
const ARROW := Vector2(30.0, 20.0)
const HEAP: Array[Vector2] = [Vector2(-27.0, 46.0), Vector2(-9.0, 46.0), Vector2(9.0, 46.0), Vector2(27.0, 46.0),
	Vector2(-18.0, 31.0), Vector2(0.0, 31.0), Vector2(18.0, 31.0)]
const HEAP_CRUMB_RADIUS := 9.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var crumb_colour := Color.WHITE
var larva_colour := Color.WHITE
var queen_colour := Color.WHITE
var soil_colour := Color.WHITE
var mark_colour := Color.WHITE
var thief_colour := Color.WHITE

var _deed := Handling.Deed.NONE
# How far the ant has got with closing a tunnel, from 0 to 1.
var _progress := 0.0
var _queen_sign: ArrayMesh
var _worker_sign: ArrayMesh
var _soldier_sign: ArrayMesh
var _thief_sign: ArrayMesh


func _init() -> void:
	super()
	size = SIZE
	visible = false  # Until there is something to do.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


func _ready() -> void:
	_queen_sign = AntShape.sign_from_above(QUEEN_LENGTH)
	_worker_sign = AntShape.sign_from_above(ANT_LENGTH)
	_soldier_sign = AntShape.sign_from_above(ANT_LENGTH, true)
	_thief_sign = AntShape.sign_from_above(ANT_LENGTH * 0.5)
	driver.ticked.connect(_read)
	_read()


# While a finger is on it, it goes on being there and saying what it did, so that nothing
# else turns up under the finger.
func _read() -> void:
	var progress := driver.world.closing_share()
	if progress != _progress:
		_progress = progress
		queue_redraw()
	var deed := driver.world.deed()
	if deed == _deed or _is_held:
		return
	_deed = deed
	visible = deed != Handling.Deed.NONE
	queue_redraw()


# While a soldier bites its jaws move.
func _process(_delta: float) -> void:
	if _deed == Handling.Deed.BITE and _is_held:
		queue_redraw()


# What its sign says now.
func shown_deed() -> Handling.Deed:
	return _deed


func _landed(_at: Vector2) -> void:
	driver.act(true)
	queue_redraw()


func _lifted(_at: Vector2, _canceled: bool) -> void:
	driver.act(false)
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR if _is_held else DARK_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, 0.0, TAU, 48, DIM_COLOUR, RING_WIDTH, true)
	if _progress > 0.0:
		draw_arc(middle, size.x / 2.0 - RING_WIDTH, -PI / 2.0, -PI / 2.0 + TAU * _progress, 48, TEXT_COLOUR, RING_WIDTH * 1.8, true)
	match _deed:
		Handling.Deed.TAKE_FOOD:
			_draw_crumb(middle + Vector2(0.0, 20.0))
			_draw_arrow(middle - Vector2(0.0, 34.0), -1.0)
		Handling.Deed.PUT_DOWN_FOOD:
			_draw_crumb(middle - Vector2(0.0, 22.0))
			_draw_arrow(middle + Vector2(0.0, 30.0), 1.0)
		Handling.Deed.STORE_FOOD, Handling.Deed.FOUND_STORE:
			_draw_crumb(middle - Vector2(0.0, 40.0))
			_draw_arrow(middle, 1.0)
			# Where there is no store yet the heap is still to come.
			var opacity := 1.0 if _deed == Handling.Deed.STORE_FOOD else 0.28
			for crumb in HEAP:
				draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(middle + crumb, HEAP_CRUMB_RADIUS), false, Color(crumb_colour.darkened(0.12), opacity))
		Handling.Deed.TAKE_LARVA:
			_draw_larva(middle + Vector2(0.0, 22.0))
			_draw_arrow(middle - Vector2(0.0, 32.0), -1.0)
		Handling.Deed.PUT_DOWN_LARVA:
			_draw_larva(middle - Vector2(0.0, 22.0))
			_draw_arrow(middle + Vector2(0.0, 30.0), 1.0)
		Handling.Deed.CLOSE_GALLERY:
			_draw_plug(middle)
			_draw_thief(middle)
		Handling.Deed.BITE:
			_draw_jaws(middle)
		Handling.Deed.GO_ON_AS_SOLDIER, Handling.Deed.GO_ON_AS_WORKER:
			# The ant that the player goes on as, in the colour that marks the player's.
			var is_soldier := _deed == Handling.Deed.GO_ON_AS_SOLDIER
			draw_mesh(_soldier_sign if is_soldier else _worker_sign, null, Transform2D(-PI / 2.0, middle + Vector2(0.0, 6.0)), mark_colour)
		Handling.Deed.FEED_LARVAE:
			_draw_larva(middle + Vector2(16.0, 6.0))
			_draw_crumb(middle - Vector2(46.0, 0.0))
		Handling.Deed.FEED_QUEEN:
			draw_mesh(_queen_sign, null, Transform2D(PI, middle + Vector2(22.0, 0.0)), queen_colour)
			_draw_crumb(middle - Vector2(48.0, 0.0))
		Handling.Deed.CLOSE_TUNNEL:
			_draw_plug(middle)
		Handling.Deed.TAKE_DIRT:
			_draw_dirt(middle + Vector2(0.0, 24.0))
			_draw_arrow(middle - Vector2(0.0, 34.0), -1.0)
		Handling.Deed.PUT_DOWN_DIRT:
			_draw_dirt(middle - Vector2(0.0, 20.0))
			_draw_arrow(middle + Vector2(0.0, 36.0), 1.0)


func _draw_crumb(at: Vector2) -> void:
	draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(at, CRUMB_RADIUS), false, crumb_colour)


func _draw_larva(at: Vector2) -> void:
	var outline := BroodRenderer.shape(BroodRenderer.THICKNESS, BroodRenderer.BEND, BroodRenderer.TAPER)
	for i in range(outline.size()):
		outline[i] = at + outline[i] * LARVA_LENGTH
	draw_colored_polygon(outline, larva_colour)
	outline.append(outline[0])
	draw_polyline(outline, larva_colour.darkened(0.3), 2.0, true)


# An arrowhead, up for -1 and down for 1.
func _draw_arrow(at: Vector2, way: float) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-ARROW.x, -ARROW.y * way) / 2.0, at + Vector2(ARROW.x, -ARROW.y * way) / 2.0,
		at + Vector2(0.0, ARROW.y * way) / 2.0]), TEXT_COLOUR)


# A thief ant, small as it is, on the plug that keeps it out.
func _draw_thief(at: Vector2) -> void:
	draw_mesh(_thief_sign, null, Transform2D(-PI / 2.0, at), thief_colour)


# A pair of jaws from above, open. While a soldier bites they open and close.
func _draw_jaws(at: Vector2) -> void:
	var open := 0.3 + 0.3 * sin(Time.get_ticks_msec() * 0.014) if _is_held else 0.55
	for side: float in [1.0, -1.0]:
		var points := PackedVector2Array()
		for i in range(JAW_POINTS + 1):
			var way := lerpf(0.15, 2.5, i / float(JAW_POINTS))
			points.append(at + Vector2(0.0, 40.0) + Vector2(sin(way) * JAW_LENGTH * side, (cos(way) - 1.0) * JAW_LENGTH).rotated(open * side))
		draw_polyline(points, TEXT_COLOUR, JAW_WIDTH, true)
		draw_circle(points[0], JAW_WIDTH / 2.0, TEXT_COLOUR, true, -1.0, true)


# A handful of loose dirt.
func _draw_dirt(at: Vector2) -> void:
	for crumb: Vector3 in [Vector3(-17, 8, 13), Vector3(4, 11, 14), Vector3(21, 7, 11), Vector3(-8, -9, 12), Vector3(12, -8, 12)]:
		draw_circle(at + Vector2(crumb.x, crumb.y), crumb.z, soil_colour, true, -1.0, true)


# Two walls, and earth between them.
func _draw_plug(middle: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		draw_line(middle + Vector2(-46.0, side * 30.0), middle + Vector2(46.0, side * 30.0), TEXT_COLOUR, 7.0, true)
	for crumb: Vector3 in [Vector3(-12, -14, 15), Vector3(10, -16, 13), Vector3(-10, 13, 14), Vector3(12, 11, 16), Vector3(0, 0, 13)]:
		draw_circle(middle + Vector2(crumb.x, crumb.y), crumb.z, soil_colour, true, -1.0, true)
