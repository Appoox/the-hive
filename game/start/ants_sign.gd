# game/start/ants_sign.gd
# One of the three large pictures on which one chooses which ants one has (StartPicture, DESIGN.md §15.12), with a word below it: harvesters with a grain in their jaws beside their heap of seeds,
# leaf-cutters with a leaf held up over them beside their garden, and black ones who have both.
class_name AntsSign
extends TouchControl

signal chosen

# In design pixels: how large the round part is, how thick the ring around it, and how much room there is for the word and how large its letters are.
const SIZE := 380.0
const RING_WIDTH := 10.0
const WORD_ROOM := 78.0
const FONT_SIZE := 50
const WORDS: Dictionary[Choice.Ants, String] = {Choice.Ants.BOTH: "Both", Choice.Ants.HARVESTERS: "Harvesters", Choice.Ants.LEAF_CUTTERS: "Leaf-cutters"}
# In the picture, on a circle with a radius of 1: how high the floor is, where the ant stands on it and how long it is, and where what they live on lies. With both the garden lies behind the ant
# and the seeds before it.
const FLOOR := 0.4
const ANT_AT := 0.1
const ANT_LONG := 1.0
const STORE_AT := -0.58
const SEEDS_AT := 0.73
const TUFT := Vector2(0.2, 0.31)
const TUFTS_APART := 0.18
const SEED := 0.075
# From the bottom of a heap up: how many seeds lie in each row.
const HEAP: Array[int] = [4, 3, 2]
const FEW: Array[int] = [2, 1]
const LEAF := 0.3
const LEAF_COLOUR := Color(0.36, 0.58, 0.2)

var ants := Choice.Ants.BOTH
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var ant_colour := Color.BLACK
var cutter_colour := Color.BROWN

var _shape := AntShape.new()


func _init() -> void:
	super()
	size = Vector2(SIZE, SIZE + WORD_ROOM)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _landed(_at: Vector2) -> void:
	queue_redraw()


func _lifted(at: Vector2, canceled: bool) -> void:
	queue_redraw()
	if not canceled and _has_point(at):
		chosen.emit()


func _draw() -> void:
	var middle := Vector2.ONE * SIZE / 2.0
	_draw_picture(middle, SIZE / 2.0 - RING_WIDTH / 2.0)
	if is_held():
		draw_circle(middle, SIZE / 2.0, LIT_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, SIZE / 2.0 - RING_WIDTH / 2.0, 0.0, TAU, 96, TEXT_COLOUR, RING_WIDTH, true)
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(WORDS[ants], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(font, Vector2((SIZE - wide) / 2.0, SIZE + font.get_ascent(FONT_SIZE) + 6.0), WORDS[ants], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOUR)


# A chamber from the side, as if through a round window.
func _draw_picture(middle: Vector2, radius: float) -> void:
	draw_circle(middle, radius, air_colour, true, -1.0, true)
	var ground := PackedVector2Array()
	var from := asin(FLOOR)
	for i in range(41):
		ground.append(middle + Vector2.from_angle(lerpf(from, PI - from, i / 40.0)) * radius)
	draw_colored_polygon(ground, soil_colour)
	var is_cutter := ants == Choice.Ants.LEAF_CUTTERS
	if ants == Choice.Ants.HARVESTERS:
		_draw_heap(middle, radius, STORE_AT, HEAP)
	else:
		for i in range(3):
			GardenPictures.stand(self, GardenPictures.Cell.FUNGUS + i, middle + Vector2(STORE_AT + (i - 1) * TUFTS_APART, FLOOR + 0.02) * radius, Vector2(TUFT.x, TUFT.y * (1.2 if i == 1 else 0.92)) * radius)
	if ants == Choice.Ants.BOTH:
		_draw_heap(middle, radius, SEEDS_AT, FEW)
	_shape.length_px = ANT_LONG * radius
	var foot := middle + Vector2(ANT_AT, FLOOR) * radius
	var look := AntShape.look(false, false, AntShape.Pose.WALK, 5, 0.0, 0.0, 0.0, is_cutter)
	draw_mesh(_shape.mesh(look), null, Transform2D(0.0, foot), cutter_colour if is_cutter else ant_colour)
	var jaws := foot + _shape.held_at(look)
	if ants == Choice.Ants.HARVESTERS:
		FoodPictures.draw(self, Crumb.Kind.WHEAT, 1, jaws, radius * SEED * 1.15)
		return
	# The leaf stands up over it, as they carry them.
	draw_set_transform(jaws + Vector2(-0.1, -0.36) * radius, -0.35)
	Signs.draw_half_moon(self, Vector2.ZERO, radius * LEAF, LEAF_COLOUR)
	draw_set_transform(Vector2.ZERO)


# Seeds on a heap whose middle is here, so many in each row from the bottom up.
func _draw_heap(middle: Vector2, radius: float, at: float, rows: Array[int]) -> void:
	var kinds: Array[Crumb.Kind] = [Crumb.Kind.WHEAT, Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.GRASS_SEED, Crumb.Kind.WHEAT, Crumb.Kind.SUNFLOWER_SEED]
	var drawn := 0
	for row in range(rows.size()):
		for i in range(rows[row]):
			var place := Vector2(at + (i - (rows[row] - 1) / 2.0) * SEED * 1.7, FLOOR - SEED * (0.75 + row * 1.35))
			FoodPictures.draw(self, kinds[drawn % kinds.size()], drawn, middle + place * radius, radius * SEED)
			drawn += 1
