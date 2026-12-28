# game/hud/moon_button.gd
# The button with the moon (DESIGN.md §10.6), which is there in winter. When all is well in the nest it is bright, and with one tap the colony rests until spring: the time goes
# by quickly, and another tap wakes it up. As long as something is the matter the moon is pale, and a small sign says what: somebody is outside, a shaft is open, the brood
# lies in the cold, somebody starves, or there is danger. A tap shows where that is then. The ring says how much of the winter is over.
class_name MoonButton
extends TouchControl

signal rests
signal wakes
signal asks

# As large as the one with the wings, which is there at other times of the year.
const SIZE := WingsButton.SIZE
const RING_WIDTH := 5.0
# The moon: its radius, how far the circle is to the side that is cut out of it, as a share of that, and how large that one is. And how pale it is while something is the matter.
const MOON_RADIUS := 34.0
const CUT_ASIDE := 0.45
const CUT_RADIUS := 0.86
const MOON_POINTS := 24
const PALE := 0.3
# Two stars beside it: where, and how large.
const STARS: Array[Vector3] = [Vector3(20.0, -20.0, 8.0), Vector3(33.0, 4.0, 6.0)]
# Where the small sign is, on a disc of its own.
const MATTER_AT := Vector2(26.0, 28.0)
const MATTER_RADIUS := 27.0
# A flake of snow: half its size, and its branches: how far out they begin, and how long they are.
const FLAKE := 9.0
# When all is well it swells a little by turns, and when something has woken the colony it shakes for a moment, so far and so often a second.
const SWELLS := 0.05
const SWELLS_PER_SECOND := 0.7
const SHAKES_FOR := 1.6
const SHAKES := 7.0
const SHAKES_PER_SECOND := 9.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var moon_colour := Color.WHITE
var frosty_colour := Color.WHITE
var larva_colour := Color.WHITE
var soil_colour := Color.WHITE

# Whether the colony rests now. The view says so.
var is_resting := false:
	set(new_is_resting):
		if is_resting and not new_is_resting:
			_shakes_left = SHAKES_FOR if _matter != Rest.Matter.NOT_WINTER else 0.0
		is_resting = new_is_resting
		queue_redraw()

var _matter := Rest.Matter.NOT_WINTER
var _gone := 0.0
var _seconds := 0.0
var _shakes_left := 0.0
var _signs := Signs.new()


func _init() -> void:
	super()
	size = SIZE
	pivot_offset = SIZE / 2.0
	visible = false  # Until it is winter.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


func _ready() -> void:
	_signs.larva_colour = larva_colour.lerp(frosty_colour, 0.55)
	driver.ticked.connect(_read)
	_read()


# Only the circle counts, and not the corners around it.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= size.x / 2.0


func _process(delta: float) -> void:
	if not visible or driver.speed == 0:
		return
	_seconds += delta
	_shakes_left = maxf(_shakes_left - delta, 0.0)
	scale = Vector2.ONE * (1.0 + (SWELLS * sin(_seconds * SWELLS_PER_SECOND * TAU) if _matter == Rest.Matter.NONE else 0.0))
	rotation_degrees = SHAKES * sin(_seconds * SHAKES_PER_SECOND * TAU) * _shakes_left / SHAKES_FOR


func _read() -> void:
	var matter := driver.world.rest().look(driver.world, is_resting)
	var gone := 1.0 - driver.world.seasons().left() / (driver.world.seasons().days * driver.world.seasons().day_length)
	visible = matter != Rest.Matter.NOT_WINTER
	if matter != _matter or absf(gone - _gone) > 0.004:
		_matter = matter
		_gone = gone
		queue_redraw()


# What is the matter now, as it is shown.
func shown_matter() -> Rest.Matter:
	return _matter


func _landed(_at: Vector2) -> void:
	queue_redraw()
	if is_resting:
		wakes.emit()
	elif _matter == Rest.Matter.NONE:
		rests.emit()
	else:
		asks.emit()


func _lifted(_at: Vector2, _canceled: bool) -> void:
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, size.x / 2.0, LIT_FILL_COLOUR if _is_held or is_resting else DARK_FILL_COLOUR, true, -1.0, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, 0.0, TAU, 48, Color(moon_colour, 0.2), RING_WIDTH, true)
	draw_arc(middle, size.x / 2.0 - RING_WIDTH, -PI / 2.0, -PI / 2.0 + TAU * _gone, 48, moon_colour, RING_WIDTH * 1.3, true)
	var is_well := _matter == Rest.Matter.NONE
	var colour := Color(moon_colour, 1.0 if is_well else PALE)
	draw_colored_polygon(_crescent(middle + Vector2(-4.0, -2.0)), colour)
	if is_well:
		for star in STARS:
			_draw_star(middle + Vector2(star.x, star.y), star.z, colour)
		return
	draw_circle(middle + MATTER_AT, MATTER_RADIUS, Color(DARK_FILL_COLOUR, 0.92), true, -1.0, true)
	draw_arc(middle + MATTER_AT, MATTER_RADIUS, 0.0, TAU, 32, frosty_colour, 2.0, true)
	_draw_matter(middle + MATTER_AT)


func _crescent(middle: Vector2) -> PackedVector2Array:
	# Where the two circles cross, seen from the middle of the large one.
	var across := acos(clampf((1.0 + CUT_ASIDE * CUT_ASIDE - CUT_RADIUS * CUT_RADIUS) / (2.0 * CUT_ASIDE), -1.0, 1.0))
	var cut := middle + Vector2(CUT_ASIDE * MOON_RADIUS, 0.0)
	var tip := middle + Vector2.from_angle(across) * MOON_RADIUS
	var from := (tip - cut).angle()
	var outline := PackedVector2Array()
	for i in range(MOON_POINTS + 1):
		outline.append(middle + Vector2.from_angle(lerpf(across, TAU - across, i / float(MOON_POINTS))) * MOON_RADIUS)
	for i in range(1, MOON_POINTS):
		outline.append(cut + Vector2.from_angle(lerpf(TAU - from, from, i / float(MOON_POINTS))) * CUT_RADIUS * MOON_RADIUS)
	return outline


func _draw_star(at: Vector2, radius: float, colour: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(8):
		outline.append(at + Vector2.from_angle(TAU * i / 8.0) * (radius if i % 2 == 0 else radius * 0.35))
	draw_colored_polygon(outline, colour)


func _draw_matter(at: Vector2) -> void:
	match _matter:
		Rest.Matter.OUTSIDE:
			draw_set_transform(at + Vector2(-2.0, 2.0), 0.0, Vector2.ONE * 0.8)
			_signs.draw_ant(self, Vector2.ZERO, frosty_colour)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_draw_flake(at + Vector2(14.0, -13.0), 0.7)
		Rest.Matter.OPEN_SHAFT:
			for side: float in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([at + Vector2(side * 7.0, -2.0), at + Vector2(side * 22.0, -2.0), at + Vector2(side * 15.0, 19.0), at + Vector2(side * 7.0, 19.0)]), soil_colour)
			_draw_flake(at + Vector2(0.0, 5.0), 0.62)
			_draw_flake(at + Vector2(0.0, -13.0), 0.8)
		Rest.Matter.COLD_BROOD:
			draw_set_transform(at + Vector2(-1.0, 7.0), 0.0, Vector2.ONE * 0.95)
			_signs.draw_larva(self, Vector2.ZERO)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_draw_flake(at + Vector2(0.0, -11.0), 0.85)
		Rest.Matter.HUNGER:
			draw_set_transform(at, 0.0, Vector2.ONE * 0.8)
			_signs.draw_crumbs(self, Vector2.ZERO)
			_signs.draw_cross(self, Vector2.ZERO)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		Rest.Matter.DANGER:
			draw_set_transform(at, 0.0, Vector2.ONE * 0.8)
			_signs.draw_worm(self, Vector2.ZERO, false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_flake(at: Vector2, large: float) -> void:
	for i in range(6):
		var way := Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * FLAKE * large
		draw_line(at, at + way, TEXT_COLOUR, 2.0, true)
		for side: float in [-1.0, 1.0]:
			draw_line(at + way * 0.55, at + way * 0.55 + way.rotated(side * 0.9) * 0.4, TEXT_COLOUR, 1.6, true)
