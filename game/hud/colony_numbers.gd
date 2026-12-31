# game/hud/colony_numbers.gd
# How the colony is doing, always on the screen (DESIGN.md §11.2): how many crumbs are in
# the granary and how many pieces of meat in the larder, how many pieces of fungus there are to be had in the garden, how much all ants have in their crops together, how many ants and larvae there are, what the
# player's ant has in its jaws, and how far the day has got. In signs and numbers, without a word (NOT_IN_V1 #25).
#
# A number changes colour if that is what holds the colony back: food and meat when there is
# none left, ants when the nest has no room for another (§8.3), and larvae when all the beds are
# taken or the queen is dead.
#
# A finger that rests on it for some seconds shows the tools or hides them (§12). Nothing on the
# screen says so. It only watches the finger: a drag that begins here steers the ant, as one
# does anywhere else.
class_name ColonyNumbers
extends Control

signal held_long

# In design pixels: the strip that all of it is on, its margins, and how large a sign is
# and how far from its number and from the next one.
const HEIGHT := 72.0
const PADDING := 24.0
const CORNER_RADIUS := 18
const SIGN_SIZE := Signs.SIZE
const SIGN_GAP := 12.0
const NEXT_GAP := 42.0
const FONT_SIZE := 40
# Room for so many digits, so that nothing moves about while the numbers change.
const DIGITS := 3
# While a young queen founds a nest there are only two: what she has left to give, and her brood.
const FOUNDER_NUMBERS := 2
# How far the sky is from what the ant carries.
const SKY_GAP := 30.0
# And between that and the sign for the season.
const SEASON_GAP := 14.0
# In autumn and winter there is a bar below the number of ants: how much of the fat that they need for the winter all of them have on them together. So far below the
# middle, and so high.
const FAT_BELOW := 27.0
const FAT_HEIGHT := 6.0
# The place for what the ant carries: a frame, and the crumb in it.
const FRAME_WIDTH := 3
const CARRIED_RADIUS := 14.0
const CARRIED_LARVA_SCALE := 0.8
# How long a finger has to rest on it for the tools, in seconds, and how far it may slip
# meanwhile.
const HOLDS_FOR := 3.0
const SLIPS := 40.0
const NOBODY := -2  # Touch indices count up from 0, and the mouse is TouchControl.MOUSE.

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var meat_colour := Color.WHITE
var drop_colour := Color.WHITE
var larva_colour := Color.WHITE
var soil_colour := Color.WHITE
var clay_colour := Color.WHITE
var leaf_colour := Color.WHITE
var stick_colour := Color.WHITE
var frosty_colour := Color.WHITE
var fat_colour := Color.WHITE

# Whether there is any night at all.
var has_days: bool:
	get:
		return driver.home.daytime.length > 0.0

# Whether there are any seasons.
var has_seasons: bool:
	get:
		return driver.home.seasons().is_on

# Whether there are more kinds of food than one.
var has_foods: bool:
	get:
		return driver.home.foods().is_on

# Whether they grow a garden, and whether that is all they live on. Then there are no seeds and no meat.
var has_garden: bool:
	get:
		return driver.home.garden().is_on

var lives_on_fungus: bool:
	get:
		return driver.home.nest.lives_on_fungus

# What it says now: crumbs, ants, larvae, what the ant has in its jaws, whether anybody
# goes hungry, whether it is crowded, whether there can be no more larvae, whether it is night,
# how far the sun or the moon has got, pieces of meat, what kind of crumb the ant has, how thick the clouds are,
# whether it rains, what season it is, whether it snows, whether the dirt that the ant has is clay, and how many crumbs' worth there is in all
# crops. And for a young queen how many meals she has left to give, and whether that is not enough for her brood. How much fat they have on them, and how many pieces of fungus there are to be had.
var _said: Array = []
var _signs := Signs.new()
var _stiff_sign: ArrayMesh
var _is_founder := false
# Whether there is one number more, because the player steers the queen.
var _is_queens := false
# Which finger rests on it, where it came down, and for how long it has been there, in seconds.
var _finger := NOBODY
var _came_down_at := Vector2.ZERO
var _held_for := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # The thumb steers right through it.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


func _ready() -> void:
	_stiff_sign = AntShape.sign_from_above(SIGN_SIZE * 0.86)
	_signs.larva_colour = larva_colour
	_signs.meat_colour = meat_colour
	fit()
	driver.ticked.connect(_read)
	_read()


# As long as what it has to say.
func fit() -> void:
	_is_founder = driver.home.founding != null
	var numbers := FOUNDER_NUMBERS if _is_founder else (5 if has_foods else 3) + (1 if has_garden else 0) - (2 if lives_on_fungus else 0) + (1 if _is_queens else 0)
	size = Vector2(PADDING * 2.0 + (SIGN_SIZE + SIGN_GAP + _number_width() + NEXT_GAP) * numbers + (0.0 if _is_founder else SIGN_SIZE) \
		+ (SIGN_SIZE + SKY_GAP if has_days else 0.0) + (SIGN_SIZE + SEASON_GAP if has_seasons else 0.0), HEIGHT)
	queue_redraw()


func _input(event: InputEvent) -> void:
	# Godot sends every touch a second time as a mouse event, marked as emulated.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_notice(event.index, event.position, event.pressed)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_notice(TouchControl.MOUSE, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_let_slip(event.index, event.position)
	elif event is InputEventMouseMotion:
		_let_slip(TouchControl.MOUSE, event.position)


func _notification(what: int) -> void:
	# If the app loses focus with a finger down, the lift may never be reported.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_finger = NOBODY


func _notice(pointer: int, at: Vector2, is_down: bool) -> void:
	if is_down and is_visible_in_tree() and get_global_rect().has_point(at):
		_finger = pointer
		_came_down_at = at
		_held_for = 0.0
	elif pointer == _finger:
		_finger = NOBODY


func _let_slip(pointer: int, to: Vector2) -> void:
	if pointer == _finger and to.distance_to(_came_down_at) > SLIPS:
		_finger = NOBODY


func _process(delta: float) -> void:
	if _finger == NOBODY:
		return
	_held_for += delta
	if _held_for >= HOLDS_FOR:
		_finger = NOBODY  # Once is enough until it comes down again.
		held_long.emit()


# Read after every tick, and drawn again only if it says something else.
func _read() -> void:
	var world := driver.home
	var ant := driver.possessed_ant()
	var says := [world.colony.crumbs_stored(), world.living_ants().size(), world.colony.larvae.size(),
		ant.carried if ant != null else Ant.Carried.NOTHING, world.colony.food <= 0.0, world.nest.is_crowded,
		world.colony.is_queen_dead or world.nest.is_nursery_full, world.daytime.is_night(),
		snappedf(world.daytime.way_across(), 0.01), world.colony.pieces_stored(), ant.load_kind if ant != null else 0,
		snappedf(world.weather().clouds(), 0.05), world.weather().left > 0.0, world.seasons().current(), world.seasons().is_winter(), Clay.share_of(ant) > 0.5 if ant != null else false,
		world.crumbs_in_crops(), floori(world.founding.body_left) if world.founding != null else 0,
		world.founding != null and world.founding.is_short(world), _fat_to_show(), world.garden().to_spare, _queens_number()]
	if says != _said:
		_said = says
		if (_said[21] >= 0) != _is_queens:
			_is_queens = _said[21] >= 0
			fit()
		queue_redraw()


# While the player steers the queen of a colony: what she still has of her own to give, or once that is gone how many eggs she could lay. Below 0 if nobody steers her.
func _queens_number() -> int:
	var world := driver.world
	if world.founding != null or not world.nest.queen.is_led():
		return -1
	return floori(world.first_brood.body_left) if world.first_brood != null else world.nest.queen.eggs


func _draw() -> void:
	var strip := StyleBoxFlat.new()
	strip.bg_color = TouchControl.DARK_FILL_COLOUR
	strip.set_corner_radius_all(CORNER_RADIUS)
	draw_style_box(strip, Rect2(Vector2.ZERO, size))
	var step := SIGN_SIZE + SIGN_GAP + _number_width() + NEXT_GAP
	var middle := Vector2(PADDING + SIGN_SIZE / 2.0, HEIGHT / 2.0)
	if _is_founder:
		Signs.draw_drop(self, middle + Vector2(0.0, SIGN_SIZE * 0.17), SIGN_SIZE * 0.27, drop_colour)
		_draw_number(middle, _said[17], _said[18])
		middle.x += step
		_signs.draw_larva(self, middle)
		_draw_number(middle, _said[2], false)
		middle.x += step - SIGN_SIZE - SKY_GAP
		_draw_time(middle)
		return
	if _is_queens:
		if driver.world.first_brood != null:
			Signs.draw_drop(self, middle + Vector2(0.0, SIGN_SIZE * 0.17), SIGN_SIZE * 0.27, drop_colour)
		else:
			_signs.draw_eggs(self, middle)
		_draw_number(middle, _said[21], _said[21] == 0)
		middle.x += step
	if not lives_on_fungus:
		_signs.draw_crumbs(self, middle)
		_draw_number(middle, _said[0], _said[4])
		middle.x += step
	if has_foods and not lives_on_fungus:
		_signs.draw_meat(self, middle)
		_draw_number(middle, _said[9], _said[9] == 0)
		middle.x += step
	if has_garden:
		Signs.draw_fungus(self, middle, SIGN_SIZE * 0.62)
		_draw_number(middle, _said[20], _said[20] == 0 and lives_on_fungus)
		middle.x += step
	if has_foods:
		# That is no store that could be empty, so nobody lacks anything if it is.
		Signs.draw_drop(self, middle + Vector2(0.0, SIGN_SIZE * 0.17), SIGN_SIZE * 0.27, drop_colour)
		_draw_number(middle, _said[16], false)
		middle.x += step
	_signs.draw_ant(self, middle)
	_draw_number(middle, _said[1], _said[5])
	if _said[19] >= 0.0:
		_draw_fat(middle, _said[19])
	middle.x += step
	_signs.draw_larva(self, middle)
	_draw_number(middle, _said[2], _said[6])
	middle.x += step
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_corner_radius_all(floori(CORNER_RADIUS * 0.6))
	frame.set_border_width_all(FRAME_WIDTH)
	frame.border_color = TouchControl.DIM_COLOUR
	draw_style_box(frame, Rect2(middle - Vector2.ONE * SIGN_SIZE / 2.0, Vector2.ONE * SIGN_SIZE))
	if _said[3] == Ant.Carried.FOOD:
		FoodPictures.draw(self, _said[10], 0, middle, CARRIED_RADIUS)
	elif _said[3] == Ant.Carried.MEAT:
		_signs.draw_piece(self, middle, CARRIED_RADIUS * 1.2, meat_colour)
	elif _said[3] == Ant.Carried.FUNGUS:
		Signs.draw_fungus(self, middle, SIGN_SIZE * 0.52)
	elif _said[3] == Ant.Carried.SNIPPET:
		Signs.draw_half_moon(self, middle + Vector2(0.0, SIGN_SIZE * 0.22), SIGN_SIZE * 0.42, DeedButton.SNIPPET_COLOUR)
	elif _said[3] == Ant.Carried.LARVA:
		_signs.draw_larva(self, middle, CARRIED_LARVA_SCALE)
	elif _said[3] == Ant.Carried.SPOIL:
		_signs.draw_crumb(self, middle, CARRIED_RADIUS, clay_colour if _said[15] else soil_colour)
	elif _said[3] == Ant.Carried.LEAF:
		Signs.draw_leaf(self, middle + Vector2(-0.4, 0.2) * SIGN_SIZE, Vector2.from_angle(-0.45), SIGN_SIZE * 0.9, leaf_colour)
	elif _said[3] == Ant.Carried.APHID:
		var bearer := driver.possessed_ant()
		AphidPictures.draw(self, AphidPictures.in_colour(AphidPictures.Cell.SIDE, bearer != null and bearer.is_load_dark), middle, CARRIED_RADIUS * 2.0)
	elif _said[3] == Ant.Carried.APHID_EGGS:
		AphidPictures.draw(self, AphidPictures.Cell.EGGS, middle, CARRIED_RADIUS * 1.8)
	elif _said[3] == Ant.Carried.NEEDLES:
		ThatchPictures.draw(self, Roof.Of.NEEDLES, 0, middle, SIGN_SIZE * 0.5)
	elif _said[3] == Ant.Carried.WASTE:
		var ant := driver.possessed_ant()
		if ant != null and ant.piece != null and ant.piece.of != Waste.Of.DEAD_ANT:
			WasteRenderer.draw_piece(self, ant.piece, middle, 0.0, CARRIED_RADIUS)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			draw_mesh(_stiff_sign, null, Transform2D(0.7, middle), soil_colour)
	elif _said[3] == Ant.Carried.ANT:
		draw_mesh(_stiff_sign, null, Transform2D(0.0, middle), frosty_colour)
	elif _said[3] == Ant.Carried.RESIN:
		ResinShape.draw(self, middle + Vector2(0.0, 3.0), SIGN_SIZE * 0.32)
	elif _said[3] == Ant.Carried.PEBBLE:
		PebblePictures.draw(self, 5, middle, SIGN_SIZE * 0.4)
	elif _said[3] == Ant.Carried.STICK:
		LitterRenderer.draw_sign(self, middle, SIGN_SIZE * 0.86, stick_colour)
	_draw_time(middle)


# What time of the day and of the year it is, to the right of this.
func _draw_time(middle: Vector2) -> void:
	if has_days:
		middle.x += SIGN_SIZE + SKY_GAP
		_signs.draw_sky(self, middle, _said[7], _said[8])
		_signs.draw_clouds(self, middle, _said[11], _said[12], _said[14])
	if has_seasons:
		_signs.draw_season(self, middle + Vector2(SIGN_SIZE + SEASON_GAP, 0.0), _said[13])


# How much fat all the ants have on them together, from 0 to 1, or -1 in spring and summer, when nobody needs any.
func _fat_to_show() -> float:
	var world := driver.home
	if not world.fat().is_on or world.founding != null or not (world.seasons().is_winter() or world.fat().autumn >= 0.0):
		return -1.0
	return snappedf(world.fat().share_of(world.living_ants(), world.colony), 0.02)


func _draw_fat(middle: Vector2, share: float) -> void:
	var length := SIGN_SIZE + SIGN_GAP + _number_width() * 0.7
	var from := middle + Vector2(-SIGN_SIZE / 2.0 + FAT_HEIGHT / 2.0, FAT_BELOW)
	for part: Array in [[1.0, Color(fat_colour, 0.22)], [share, fat_colour]]:
		var to := from + Vector2((length - FAT_HEIGHT) * part[0], 0.0)
		if part[0] > 0.0:
			draw_line(from, to, part[1], FAT_HEIGHT)
			draw_circle(from, FAT_HEIGHT / 2.0, part[1], true, -1.0, true)
			draw_circle(to, FAT_HEIGHT / 2.0, part[1], true, -1.0, true)


func _draw_number(middle: Vector2, number: int, is_what_it_lacks: bool) -> void:
	Signs.draw_number(self, middle, str(number), FONT_SIZE, TouchControl.CHANGED_COLOUR if is_what_it_lacks else TouchControl.TEXT_COLOUR)


func _number_width() -> float:
	return ThemeDB.fallback_font.get_string_size("0".repeat(DIGITS), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
