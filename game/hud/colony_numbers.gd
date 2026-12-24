# game/hud/colony_numbers.gd
# How the colony is doing, always on the screen (DESIGN.md §11.2): how many crumbs are in
# the granary, how many ants and larvae there are, and what the player's ant has in its
# jaws. In signs and numbers, without a word (NOT_IN_V1 #25).
#
# A number changes colour if that is what holds the colony back: food when there is
# none left, and ants when the nest has no room for another (§8.3).
class_name ColonyNumbers
extends Control

# In design pixels: the strip that all of it is on, its margins, and how large a sign is
# and how far from its number and from the next one.
const HEIGHT := 72.0
const PADDING := 24.0
const CORNER_RADIUS := 18
const SIGN_SIZE := 48.0
const SIGN_GAP := 12.0
const NEXT_GAP := 42.0
const FONT_SIZE := 40
# Room for so many digits, so that nothing moves about while the numbers change.
const DIGITS := 3
# The signs. An ant from above, a larva as it lies in the nursery, and crumbs heaped up as
# they are in the granary: where each lies, from the middle, and how large they are.
const ANT_LENGTH := 48.0
# With its antennae an ant reaches further ahead of its middle than behind it, by so much
# of its length on average.
const ANT_AHEAD := 0.1
const LARVA_RADII := Vector2(23.0, 12.65)
const CRUMBS: Array[Vector2] = [Vector2(-11.5, 9.0), Vector2(11.5, 9.0), Vector2(0.0, -10.5)]
const CRUMB_RADIUS := 11.5
# How much darker one is than the next.
const CRUMB_SHADE := 0.1
# The place for what the ant carries: a frame, and the crumb in it.
const FRAME_WIDTH := 3
const CARRIED_RADIUS := 14.0
const CARRIED_LARVA_SCALE := 0.8

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var crumb_colour := Color.WHITE
var larva_colour := Color.WHITE

# What it says now: crumbs, ants, larvae, what the ant has in its jaws, whether anybody
# goes hungry and whether it is crowded.
var _said: Array = []
var _ant_sign: ArrayMesh
var _larva_sign: ArrayMesh


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # The thumb steers right through it.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


func _ready() -> void:
	_ant_sign = AntRenderer.sign_from_above(ANT_LENGTH)
	var larva := Silhouette.new()
	larva.add_shape(AntRenderer.ellipse(Vector2.ZERO, LARVA_RADII), Vector2.ZERO)
	_larva_sign = larva.to_mesh()
	size = Vector2(PADDING * 2.0 + (SIGN_SIZE + SIGN_GAP + _number_width() + NEXT_GAP) * 3.0 + SIGN_SIZE, HEIGHT)
	driver.ticked.connect(_read)
	_read()


# Read after every tick, and drawn again only if it says something else.
func _read() -> void:
	var world := driver.world
	var ant := driver.possessed_ant()
	var says := [world.colony.crumbs_stored(), world.living_ants().size(), world.colony.larvae.size(),
		ant.carried if ant != null else Ant.Carried.NOTHING, world.colony.food <= 0.0, world.nest.is_crowded]
	if says != _said:
		_said = says
		queue_redraw()


func _draw() -> void:
	var strip := StyleBoxFlat.new()
	strip.bg_color = TouchControl.DARK_FILL_COLOUR
	strip.set_corner_radius_all(CORNER_RADIUS)
	draw_style_box(strip, Rect2(Vector2.ZERO, size))
	var step := SIGN_SIZE + SIGN_GAP + _number_width() + NEXT_GAP
	var middle := Vector2(PADDING + SIGN_SIZE / 2.0, HEIGHT / 2.0)
	for i in range(CRUMBS.size()):
		_draw_crumb(middle + CRUMBS[i], CRUMB_RADIUS, crumb_colour.darkened(CRUMB_SHADE * i))
	_draw_number(middle, _said[0], _said[4])
	middle.x += step
	var ahead := Vector2.from_angle(-PI / 4.0)
	draw_mesh(_ant_sign, null, Transform2D(ahead.angle(), middle - ahead * ANT_LENGTH * ANT_AHEAD), TouchControl.TEXT_COLOUR)
	_draw_number(middle, _said[1], _said[5])
	middle.x += step
	draw_mesh(_larva_sign, null, Transform2D(-PI / 8.0, middle), larva_colour)
	_draw_number(middle, _said[2], false)
	middle.x += step
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_corner_radius_all(floori(CORNER_RADIUS * 0.6))
	frame.set_border_width_all(FRAME_WIDTH)
	frame.border_color = TouchControl.DIM_COLOUR
	draw_style_box(frame, Rect2(middle - Vector2.ONE * SIGN_SIZE / 2.0, Vector2.ONE * SIGN_SIZE))
	if _said[3] == Ant.Carried.FOOD:
		_draw_crumb(middle, CARRIED_RADIUS, crumb_colour)
	elif _said[3] == Ant.Carried.LARVA:
		draw_mesh(_larva_sign, null, Transform2D(-PI / 8.0, Vector2.ONE * CARRIED_LARVA_SCALE, 0.0, middle), larva_colour)


# To the right of the sign around `middle`.
func _draw_number(middle: Vector2, number: int, is_what_it_lacks: bool) -> void:
	var font := ThemeDB.fallback_font
	var baseline := middle.y + (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	draw_string(font, Vector2(middle.x + SIGN_SIZE / 2.0 + SIGN_GAP, baseline), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE,
		TouchControl.CHANGED_COLOUR if is_what_it_lacks else TouchControl.TEXT_COLOUR)


func _draw_crumb(middle: Vector2, radius: float, colour: Color) -> void:
	draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(middle, radius), false, colour)


func _number_width() -> float:
	return ThemeDB.fallback_font.get_string_size("0".repeat(DIGITS), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
