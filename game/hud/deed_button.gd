# game/hud/deed_button.gd
# The button for what the player's ant can do where it is (DESIGN.md §11.1, §15.4): take up
# a crumb, a larva or a piece of meat, put it down, bring food to the store or to the queen, drink,
# give a sip of that to others, take hold of an insect, clear a leaf or a stick away, lay a small stone, press clay into a wall, fetch resin, carry a stiff ant home or waste out, or close a tunnel.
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
# Three crumbs or larvae that lie side by side: how far apart, and how large such a crumb is.
const LAID_APART := 36.0
const LAID_CRUMB_RADIUS := 13.0
# The larva on the sign, with half its length as 1: how thick it is, how far it is bent like a comma, how much thinner its head end is than the other, and how many
# points its outline has.
const LARVA_THICKNESS := 0.5
const LARVA_BEND := 0.34
const LARVA_TAPER := 0.45
const LARVA_POINTS := 28
const QUEEN_LENGTH := 78.0
const ANT_LENGTH := 92.0
const JAW_LENGTH := 40.0
const JAW_WIDTH := 13.0
const JAW_POINTS := 10
const ARROW := Vector2(30.0, 20.0)
const HEAP: Array[Vector2] = [Vector2(-27.0, 46.0), Vector2(-9.0, 46.0), Vector2(9.0, 46.0), Vector2(27.0, 46.0),
	Vector2(-18.0, 31.0), Vector2(0.0, 31.0), Vector2(18.0, 31.0)]
const HEAP_CRUMB_RADIUS := 9.0
# A piece of meat, a drop, which is round below and pointed on top, and a beetle: half its length.
const PIECE_RADIUS := 27.0
const DROP_RADIUS := 23.0
# How long a leaf is, from its stalk to its tip, and a stick.
const LEAF_LENGTH := 74.0
const SNIPPET_SIZE := 38.0
# An aphid and their eggs, as half of what their picture is wide.
const APHID_SIZE := 46.0
const NEEDLES_SIZE := 46.0
const EGGS_SIZE := 38.0
# A young queen, and an egg: half its length and half its width.
const YOUNG_QUEEN_LENGTH := 74.0
const EGG := Vector2(21.0, 13.0)
# When her wings have less strength left than this the ring says so.
const SOON_TIRED := 0.25
const SNIPPET_COLOUR := Color(0.4, 0.62, 0.24)
const FUNGUS_SIZE := 42.0
const STICK_LENGTH := 82.0
# And how large a small stone is, from the middle to the side.
const PEBBLE_SIZE := 32.0
const RESIN_SIZE := 25.0
const BEETLE := 36.0
# Not packed arrays: Godot 4.8 takes constant ones for what they are not, and draws wild lines.
const BEETLE_LEGS: Array[Array] = [[Vector2(0.3, 0.3), Vector2(0.5, 0.8), Vector2(0.85, 0.88)],
	[Vector2(0.0, 0.4), Vector2(-0.05, 0.92), Vector2(-0.22, 1.1)], [Vector2(-0.35, 0.36), Vector2(-0.6, 0.8), Vector2(-0.98, 0.86)]]

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var larva_colour := Color.WHITE
var queen_colour := Color.WHITE
var soil_colour := Color.WHITE
var clay_colour := Color.WHITE
var thief_colour := Color.WHITE
var meat_colour := Color.WHITE
var drop_colour := Color.WHITE
var leaf_colour := Color.WHITE
var stick_colour := Color.WHITE
var frosty_colour := Color.WHITE
var mark_colour := Color.WHITE

var _deed := Handling.Deed.NONE
# Whether it is meat that the ant has in its jaws, and not a crumb.
var _gives_meat := false
# Whether it is a stick that it clears away, and not a leaf. And whether the dirt that the ant has or could take is clay.
var _is_stick := false
var _is_clay := false
# The waste that it is about, or null.
var _piece: Waste.Piece
# What the crumb is of that it is about (Crumb.Kind).
var _kind := 0
# Who would get a sip (Sharing.Taker).
var _taker := Sharing.Taker.NOBODY
# Whether the aphid that it is about is a black one.
var _is_dark := false
# How many of the player's crumbs or larvae lie here already that are to draw all the others, or -1 where that is not the point (Handling.laid_here).
var _laid := -1
# How far the ant has got with closing a tunnel, from 0 to 1. For a young queen it is how far she has got with mating, or what strength her wings have left.
var _progress := 0.0
# Whether she still has to wait until she can take off.
var _is_waiting := false
var _is_flying := false
# How many ants walk behind the player's now (Leading).
var _row := 0
var _signs := Signs.new()
var _queen_sign: ArrayMesh
var _thief_sign: ArrayMesh
var _beetle_sign: ArrayMesh
var _stiff_sign: ArrayMesh
var _small_sign: ArrayMesh
var _gives_fungus := false


func _init() -> void:
	super()
	size = SIZE
	visible = false  # Until there is something to do.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


func _ready() -> void:
	_queen_sign = AntShape.sign_from_above(QUEEN_LENGTH)
	_thief_sign = AntShape.sign_from_above(ANT_LENGTH * 0.5)
	_beetle_sign = _beetle()
	_stiff_sign = AntShape.sign_from_above(ANT_LENGTH * 0.85)
	_small_sign = AntShape.sign_from_above(ANT_LENGTH * 0.62)
	driver.ticked.connect(_read)
	_read()


# While a finger is on it, it goes on being there and saying what it did, so that nothing
# else turns up under the finger.
func _read() -> void:
	var progress := driver.world.closing_share()
	var deed := driver.world.deed()
	var ant := driver.possessed_ant()
	var is_waiting := ant != null and ant.caste == Ant.Caste.WINGED and ant.mated < 1.0 and ant.scene_id == SceneSim.SceneId.SURFACE and ant.altitude <= 0.0
	_is_flying = ant != null and ant.altitude > 0.0
	if is_waiting:
		progress = snappedf(ant.mated, 0.01)
		deed = Handling.Deed.TAKE_OFF
	elif _is_flying:
		progress = snappedf(ant.wing_strength, 0.005)
	if progress != _progress or is_waiting != _is_waiting:
		_progress = progress
		_is_waiting = is_waiting
		queue_redraw()
	var row := driver.world.leading().row.size() if ant != null and not ant.is_abroad else 0
	if row != _row:
		_row = row
		queue_redraw()  # Also while a finger is on it: then every ant that it comes past comes along.
	var gives_meat := ant != null and ant.carried == Ant.Carried.MEAT
	var gives_fungus := ant != null and ant.carried == Ant.Carried.FUNGUS
	var kind := driver.world.crumb_kind_here(deed)
	var is_stick := ant != null and (ant.carried == Ant.Carried.STICK or (deed == Handling.Deed.TAKE_LITTER and driver.world.surface.litter.has_stick_at(ant.position)))
	var piece := ant.piece if ant != null else null
	if deed == Handling.Deed.TAKE_WASTE:
		piece = driver.world.waste().piece_near(driver.world.scenes[ant.scene_id], ant.position, driver.world.handling().take_reach)
	var is_clay := ant != null and (Clay.share_of(ant) > 0.5 or (deed == Handling.Deed.TAKE_DIRT and driver.world.nest.is_clay_near(NestSim.nose_of(ant), Hauling.GRASP)))
	var is_dark := ant != null and ant.is_load_dark
	if deed == Handling.Deed.TAKE_APHID and ant.carried == Ant.Carried.NOTHING:
		var herd := driver.world.aphids().near(ant, driver.world)
		var stray := Aphids.stray_near(ant.position, driver.world.surface, driver.world.handling().take_reach) if ant.scene_id == SceneSim.SceneId.SURFACE else null
		is_dark = herd.is_dark if herd != null else (stray.is_dark if stray != null else false)
	var laid := driver.world.handling().laid_here(deed, ant, driver.world)
	if deed == Handling.Deed.RAISE_QUEEN:
		laid = driver.world.rearing().larva_for(ant, driver.world).pieces
	var taker := driver.world.sharing().taker_for(ant, driver.world) if deed == Handling.Deed.GIVE_SIP else Sharing.Taker.NOBODY
	if (deed == _deed and gives_meat == _gives_meat and kind == _kind and is_stick == _is_stick and piece == _piece and is_clay == _is_clay and taker == _taker and is_dark == _is_dark and laid == _laid and gives_fungus == _gives_fungus) or _is_held:
		return
	_taker = taker
	_laid = laid
	_is_dark = is_dark
	_is_clay = is_clay
	_piece = piece
	_is_stick = is_stick
	_deed = deed
	_kind = kind
	_gives_meat = gives_meat
	_gives_fungus = gives_fungus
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
		draw_arc(middle, size.x / 2.0 - RING_WIDTH, -PI / 2.0, -PI / 2.0 + TAU * _progress, 48, CHANGED_COLOUR if _is_flying and _progress < SOON_TIRED else TEXT_COLOUR, RING_WIDTH * 1.8, true)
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
			if _laid >= 0:
				# With the third the others begin to bring theirs. Those that are still to come are pale.
				for i in range(_wanted()):
					FoodPictures.draw(self, _kind, i, middle + Vector2((i - (_wanted() - 1) / 2.0) * LAID_APART, 40.0), LAID_CRUMB_RADIUS, Color(1.0, 1.0, 1.0, 1.0 if i < _laid else 0.3))
			else:
				# Where there is no store yet the heap is still to come.
				var opacity := 1.0 if _deed == Handling.Deed.STORE_FOOD else 0.28
				for crumb in HEAP:
					FoodPictures.draw(self, _kind, roundi(crumb.x), middle + crumb, HEAP_CRUMB_RADIUS, Color(0.88, 0.88, 0.88, opacity))
		Handling.Deed.TAKE_LARVA:
			_draw_larva(middle + Vector2(0.0, 22.0))
			_draw_arrow(middle - Vector2(0.0, 32.0), -1.0)
		Handling.Deed.PUT_DOWN_LARVA:
			if _laid >= 0:
				_draw_laid_larvae(middle)
			else:
				_draw_larva(middle - Vector2(0.0, 22.0))
				_draw_arrow(middle + Vector2(0.0, 30.0), 1.0)
		Handling.Deed.RAISE_QUEEN:
			_draw_rearing(middle)
		Handling.Deed.CLOSE_GALLERY:
			_draw_plug(middle)
			_draw_thief(middle)
		Handling.Deed.BITE:
			_draw_jaws(middle)
		Handling.Deed.FEED_LARVAE:
			_draw_larva(middle + Vector2(16.0, 6.0))
			_draw_food(middle - Vector2(46.0, 0.0))
		Handling.Deed.FEED_QUEEN:
			draw_mesh(_queen_sign, null, Transform2D(PI, middle + Vector2(22.0, 0.0)), queen_colour)
			_draw_food(middle - Vector2(48.0, 0.0))
		Handling.Deed.CLOSE_TUNNEL:
			_draw_plug(middle)
		Handling.Deed.TAKE_DIRT:
			_draw_dirt(middle + Vector2(0.0, 24.0))
			_draw_arrow(middle - Vector2(0.0, 34.0), -1.0)
		Handling.Deed.PUT_DOWN_DIRT, Handling.Deed.BUILD_WALL when _laid >= 0:
			# With the third load the others begin to bring theirs. Those that are still to come are pale.
			_draw_dirt(middle - Vector2(0.0, 40.0))
			_draw_arrow(middle, 1.0)
			for i in range(_wanted_loads()):
				var at := middle + Vector2((i - (_wanted_loads() - 1) / 2.0) * LAID_APART, 42.0)
				for crumb: Vector3 in [Vector3(-7, 3, 7), Vector3(6, 4, 7), Vector3(0, -5, 7)]:
					draw_circle(at + Vector2(crumb.x, crumb.y), crumb.z, Color(soil_colour, 1.0 if i < _laid else 0.3), true, -1.0, true)
		Handling.Deed.PUT_DOWN_DIRT:
			_draw_dirt(middle - Vector2(0.0, 20.0))
			_draw_arrow(middle + Vector2(0.0, 36.0), 1.0)
		Handling.Deed.BUILD_WALL:
			_draw_wall(middle)
		Handling.Deed.FILL_HOLE:
			_draw_filling(middle)
		Handling.Deed.DRINK:
			Signs.draw_drop(self, middle + Vector2(0.0, 26.0), DROP_RADIUS, drop_colour)
			_draw_arrow(middle - Vector2(0.0, 44.0), -1.0)
		Handling.Deed.GIVE_SIP:
			# A drop, and who gets it.
			Signs.draw_drop(self, middle + Vector2(-48.0, 9.0), DROP_RADIUS * 0.8, drop_colour)
			if _taker == Sharing.Taker.QUEEN:
				draw_mesh(_queen_sign, null, Transform2D(PI, middle + Vector2(22.0, 0.0)), queen_colour)
			elif _taker == Sharing.Taker.LARVAE:
				_draw_larva(middle + Vector2(20.0, 6.0))
			else:
				draw_mesh(_stiff_sign, null, Transform2D(PI, middle + Vector2(22.0, 0.0)), TEXT_COLOUR)
		Handling.Deed.TAKE_MEAT:
			_draw_piece(middle + Vector2(0.0, 20.0), PIECE_RADIUS)
			_draw_arrow(middle - Vector2(0.0, 36.0), -1.0)
		Handling.Deed.PUT_DOWN_MEAT:
			_draw_piece(middle - Vector2(0.0, 22.0), PIECE_RADIUS)
			_draw_arrow(middle + Vector2(0.0, 34.0), 1.0)
		Handling.Deed.STORE_MEAT, Handling.Deed.FOUND_LARDER:
			_draw_piece(middle - Vector2(0.0, 40.0), PIECE_RADIUS * 0.85)
			_draw_arrow(middle, 1.0)
			if _laid >= 0:
				# As with seeds: with the third the others bring theirs here too. Those that are still to come are pale.
				for i in range(_wanted()):
					_draw_piece(middle + Vector2((i - (_wanted() - 1) / 2.0) * LAID_APART, 40.0), LAID_CRUMB_RADIUS, Color(meat_colour.darkened(0.12), 1.0 if i < _laid else 0.3))
			else:
				for crumb in HEAP:
					_draw_piece(middle + crumb, HEAP_CRUMB_RADIUS * 1.2, meat_colour.darkened(0.12))
		Handling.Deed.TAKE_FUNGUS:
			Signs.draw_fungus(self, middle + Vector2(0.0, 18.0), FUNGUS_SIZE)
			_draw_arrow(middle - Vector2(0.0, 44.0), -1.0)
		Handling.Deed.PUT_DOWN_FUNGUS, Handling.Deed.FOUND_GARDEN when _laid >= 0:
			# With the third the others go on there. Those that are still to come are pale.
			Signs.draw_fungus(self, middle - Vector2(0.0, 40.0), FUNGUS_SIZE * 0.72)
			_draw_arrow(middle, 1.0)
			for i in range(_wanted()):
				Signs.draw_fungus(self, middle + Vector2((i - (_wanted() - 1) / 2.0) * LAID_APART, 38.0), FUNGUS_SIZE * 0.5, 1.0 if i < _laid else 0.3)
		Handling.Deed.PUT_DOWN_FUNGUS:
			Signs.draw_fungus(self, middle - Vector2(0.0, 18.0), FUNGUS_SIZE)
			_draw_arrow(middle + Vector2(0.0, 44.0), 1.0)
		Handling.Deed.LAY_LEAF:
			Signs.draw_half_moon(self, middle - Vector2(0.0, 26.0), SNIPPET_SIZE * 0.72, SNIPPET_COLOUR)
			_draw_arrow(middle - Vector2(0.0, 6.0), 1.0)
			_draw_garden(middle + Vector2(0.0, 58.0), 1.0)
		Handling.Deed.PLANT_FUNGUS:
			Signs.draw_fungus(self, middle - Vector2(0.0, 36.0), FUNGUS_SIZE * 0.62)
			_draw_arrow(middle - Vector2(0.0, 2.0), 1.0)
			_draw_garden(middle + Vector2(0.0, 56.0), 0.3)
		Handling.Deed.TAKE_LITTER:
			_draw_litter(middle + Vector2(0.0, 22.0))
			_draw_arrow(middle - Vector2(0.0, 36.0), -1.0)
		Handling.Deed.PRESS_CLAY:
			_draw_coat(middle)
		Handling.Deed.TAKE_RESIN:
			ResinShape.draw(self, middle + Vector2(0.0, 26.0), RESIN_SIZE)
			_draw_arrow(middle - Vector2(0.0, 40.0), -1.0)
		Handling.Deed.PUT_DOWN_RESIN:
			ResinShape.draw(self, middle - Vector2(0.0, 14.0), RESIN_SIZE)
			_draw_arrow(middle + Vector2(0.0, 42.0), 1.0)
		Handling.Deed.STICK_RESIN:
			# It hangs from the ceiling, above what it keeps good.
			draw_line(middle + Vector2(-44.0, -44.0), middle + Vector2(44.0, -44.0), soil_colour, 12.0, true)
			ResinShape.draw(self, middle - Vector2(0.0, 10.0), RESIN_SIZE * 0.85)
			for i in range(3):
				FoodPictures.draw(self, [Crumb.Kind.BERRY, Crumb.Kind.STRAWBERRY, Crumb.Kind.BERRY][i], i, middle + Vector2((i - 1) * 26.0, 44.0), 13.0)
		Handling.Deed.TAKE_PEBBLE:
			PebblePictures.draw(self, 5, middle + Vector2(0.0, 22.0), PEBBLE_SIZE)
			_draw_arrow(middle - Vector2(0.0, 40.0), -1.0)
		Handling.Deed.PUT_DOWN_PEBBLE:
			PebblePictures.draw(self, 5, middle - Vector2(0.0, 22.0), PEBBLE_SIZE)
			_draw_arrow(middle + Vector2(0.0, 40.0), 1.0)
		Handling.Deed.PUT_DOWN_LITTER:
			_draw_litter(middle - Vector2(0.0, 22.0))
			_draw_arrow(middle + Vector2(0.0, 36.0), 1.0)
		Handling.Deed.TAKE_SNIPPET:
			Signs.draw_half_moon(self, middle + Vector2(0.0, 24.0), SNIPPET_SIZE, SNIPPET_COLOUR)
			_draw_arrow(middle - Vector2(0.0, 40.0), -1.0)
		Handling.Deed.PUT_DOWN_SNIPPET:
			Signs.draw_half_moon(self, middle - Vector2(0.0, 20.0), SNIPPET_SIZE, SNIPPET_COLOUR)
			_draw_arrow(middle + Vector2(0.0, 42.0), 1.0)
		Handling.Deed.TAKE_NEEDLES:
			ThatchPictures.draw(self, Roof.Of.NEEDLES, 1, middle + Vector2(0.0, 20.0), NEEDLES_SIZE)
			_draw_arrow(middle - Vector2(0.0, 38.0), -1.0)
		Handling.Deed.PUT_DOWN_NEEDLES:
			ThatchPictures.draw(self, Roof.Of.NEEDLES, 1, middle - Vector2(0.0, 18.0), NEEDLES_SIZE)
			_draw_arrow(middle + Vector2(0.0, 40.0), 1.0)
		Handling.Deed.LAY_ROOF:
			_draw_roof(middle)
		Handling.Deed.FOUND_NURSERY:
			_draw_laid_larvae(middle)
		Handling.Deed.TAKE_APHID:
			AphidPictures.draw(self, AphidPictures.in_colour(AphidPictures.Cell.SIDE, _is_dark), middle + Vector2(0.0, 18.0), APHID_SIZE)
			_draw_arrow(middle - Vector2(0.0, 44.0), -1.0)
		Handling.Deed.PUT_DOWN_APHID:
			AphidPictures.draw(self, AphidPictures.in_colour(AphidPictures.Cell.SIDE, _is_dark), middle - Vector2(0.0, 18.0), APHID_SIZE)
			_draw_arrow(middle + Vector2(0.0, 44.0), 1.0)
		Handling.Deed.THROW_OFF:
			# It goes off to the side, and over the edge.
			AphidPictures.draw(self, AphidPictures.Cell.LARVA_SIDE, middle - Vector2(8.0, 10.0), APHID_SIZE * 1.05, Vector2.from_angle(0.5))
			_draw_arrow(middle + Vector2(26.0, 40.0), 1.0)
		Handling.Deed.TAKE_APHID_EGGS:
			AphidPictures.draw(self, AphidPictures.Cell.EGGS, middle + Vector2(0.0, 22.0), EGGS_SIZE)
			_draw_arrow(middle - Vector2(0.0, 40.0), -1.0)
		Handling.Deed.PUT_DOWN_APHID_EGGS:
			AphidPictures.draw(self, AphidPictures.Cell.EGGS, middle - Vector2(0.0, 20.0), EGGS_SIZE)
			_draw_arrow(middle + Vector2(0.0, 42.0), 1.0)
		Handling.Deed.TAKE_WASTE:
			_draw_waste(middle + Vector2(0.0, 24.0))
			_draw_arrow(middle - Vector2(0.0, 36.0), -1.0)
		Handling.Deed.PUT_DOWN_WASTE:
			_draw_waste(middle - Vector2(0.0, 22.0))
			_draw_arrow(middle + Vector2(0.0, 34.0), 1.0)
		Handling.Deed.TAKE_ALONG:
			# One that walks behind yours, and how many do.
			draw_mesh(_small_sign, null, Transform2D(0.0, middle + Vector2(30.0, -14.0)), mark_colour)
			draw_mesh(_small_sign, null, Transform2D(0.0, middle + Vector2(-28.0, -14.0)), TEXT_COLOUR)
			_draw_row(middle + Vector2(0.0, 40.0))
		Handling.Deed.SEND_HOME:
			draw_circle(middle + Vector2(-42.0, -14.0), 21.0, soil_colour, true, -1.0, true)
			draw_circle(middle + Vector2(-42.0, -14.0), 13.0, Color(0.03, 0.02, 0.02), true, -1.0, true)
			draw_mesh(_small_sign, null, Transform2D(PI, middle + Vector2(20.0, -14.0)), TEXT_COLOUR)
			_draw_row(middle + Vector2(0.0, 40.0))
		Handling.Deed.TAKE_ANT:
			draw_mesh(_stiff_sign, null, Transform2D(0.0, middle + Vector2(0.0, 24.0)), frosty_colour)
			_draw_arrow(middle - Vector2(0.0, 36.0), -1.0)
		Handling.Deed.PUT_DOWN_ANT:
			draw_mesh(_stiff_sign, null, Transform2D(0.0, middle - Vector2(0.0, 24.0)), frosty_colour)
			_draw_arrow(middle + Vector2(0.0, 36.0), 1.0)
		Handling.Deed.TAKE_OFF:
			_signs.draw_young_queen(self, middle + Vector2(0.0, 18.0), YOUNG_QUEEN_LENGTH, Color(queen_colour, 0.35 if _is_waiting else 1.0), 0.35 if _is_waiting else 1.0)
			if not _is_waiting:
				_draw_arrow(middle - Vector2(0.0, 52.0), -1.0)
		Handling.Deed.LAND:
			_signs.draw_young_queen(self, middle - Vector2(0.0, 14.0), YOUNG_QUEEN_LENGTH, queen_colour)
			_draw_arrow(middle + Vector2(0.0, 52.0), 1.0)
		Handling.Deed.SHED_WINGS:
			# She stays, and they fall.
			_signs.draw_young_queen(self, middle - Vector2(0.0, 6.0), YOUNG_QUEEN_LENGTH, queen_colour, 0.0)
			for side: float in [-1.0, 1.0]:
				Signs.draw_wing(self, middle + Vector2(side * 22.0, 4.0), Vector2(side * 0.75, 0.66).normalized(), 46.0, 11.0)
		Handling.Deed.BREAK_GROUND:
			_draw_hole(middle)
		Handling.Deed.LAY_EGG:
			_draw_egg(middle - Vector2(0.0, 22.0), 1.0)
			_draw_arrow(middle + Vector2(0.0, 12.0), 1.0)
			for i in range(3):
				_draw_egg(middle + Vector2((i - 1) * 34.0, 44.0), 0.66)
		Handling.Deed.TAKE_HOLD:
			draw_mesh(_beetle_sign, null, Transform2D(0.0, middle + Vector2(0.0, 20.0)), TEXT_COLOUR)
			_draw_arrow(middle - Vector2(0.0, 46.0), -1.0)
		Handling.Deed.LET_GO:
			draw_mesh(_beetle_sign, null, Transform2D(0.0, middle - Vector2(0.0, 20.0)), TEXT_COLOUR)
			_draw_arrow(middle + Vector2(0.0, 46.0), 1.0)


func _draw_crumb(at: Vector2) -> void:
	FoodPictures.draw(self, _kind, 0, at, CRUMB_RADIUS)


func _draw_litter(at: Vector2) -> void:
	if _is_stick:
		LitterRenderer.draw_sign(self, at, STICK_LENGTH, stick_colour)
	else:
		Signs.draw_leaf(self, at + Vector2(-0.46, 0.2) * LEAF_LENGTH, Vector2.from_angle(-0.4), LEAF_LENGTH, leaf_colour)


# Three tufts of a garden beside each other, with their feet there.
func _draw_garden(foot: Vector2, opacity: float) -> void:
	for i in range(3):
		GardenPictures.stand(self, GardenPictures.Cell.FUNGUS + i, foot + Vector2((i - 1) * 31.0, 0.0), Vector2(24.0, 27.0 if i == 1 else 21.0), Color(1.0, 1.0, 1.0, opacity))


# A dead ant lies on its side, so to speak: seen from above it is as good as any other, but pale.
func _draw_waste(at: Vector2) -> void:
	if _piece == null:
		return
	if _piece.of == Waste.Of.DEAD_ANT:
		draw_mesh(_stiff_sign, null, Transform2D(0.7, at), soil_colour)
		return
	WasteRenderer.draw_piece(self, _piece, at, 0.0, CRUMB_RADIUS)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# The ground from the side, and the hole that she makes in it.
func _draw_hole(middle: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		var wall := PackedVector2Array([Vector2(62.0, 4.0), Vector2(14.0, 4.0), Vector2(12.0, 24.0), Vector2(16.0, 50.0), Vector2(44.0, 50.0), Vector2(56.0, 32.0)])
		for i in range(wall.size()):
			wall[i] = middle + Vector2(wall[i].x * side, wall[i].y)
		draw_colored_polygon(wall, soil_colour)
		draw_circle(middle + Vector2(side * 27.0, 1.0), 9.0, soil_colour.lightened(0.12), true, -1.0, true)
	_draw_arrow(middle - Vector2(0.0, 30.0), 1.0)


# The hole of the others from the side, and how full of earth it is already.
func _draw_filling(middle: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		var wall := PackedVector2Array([Vector2(62.0, 2.0), Vector2(15.0, 2.0), Vector2(13.0, 24.0), Vector2(15.0, 52.0), Vector2(42.0, 52.0), Vector2(56.0, 32.0)])
		for i in range(wall.size()):
			wall[i] = middle + Vector2(wall[i].x * side, wall[i].y)
		draw_colored_polygon(wall, soil_colour)
	var high := lerpf(8.0, 48.0, _progress)
	draw_rect(Rect2(middle + Vector2(-13.0, 52.0 - high), Vector2(26.0, high)), soil_colour.lightened(0.22))
	_draw_dirt(middle - Vector2(0.0, 44.0))
	_draw_arrow(middle - Vector2(0.0, 12.0), 1.0)


# A larva that comes to those that lie there already. Those that are still to come, until the others bring theirs, are pale.
func _draw_laid_larvae(middle: Vector2) -> void:
	_draw_larva(middle - Vector2(0.0, 40.0))
	_draw_arrow(middle - Vector2(0.0, 4.0), 1.0)
	for i in range(_wanted()):
		_draw_larva(middle + Vector2((i - (_wanted() - 1) / 2.0) * LAID_APART, 38.0), 0.62, Color(larva_colour, 1.0 if i < _laid else 0.34))


# A larva, what becomes of it, and how many pieces of meat that takes. Those that it has had already are bright, and the more there are the better one sees the queen.
func _draw_rearing(middle: Vector2) -> void:
	var needed := int(driver.world.rearing().pieces)
	_draw_larva(middle + Vector2(-38.0, -20.0), 0.8)
	_draw_arrow_ahead(middle + Vector2(-2.0, -20.0))
	_signs.draw_young_queen(self, middle + Vector2(36.0, -18.0), 44.0, Color(TEXT_COLOUR, lerpf(0.4, 1.0, _laid / float(needed))), lerpf(0.3, 0.9, _laid / float(needed)))
	for i in range(needed):
		var there := middle + Vector2((i - (needed - 1) / 2.0) * minf(22.0, 100.0 / needed), 34.0)
		if _gives_fungus:
			Signs.draw_fungus(self, there, 15.0, 1.0 if i < _laid else 0.3)
			continue
		var piece_colour := meat_colour if i < _laid else Color(meat_colour, 0.3)
		_draw_piece(there, 9.0, piece_colour)


# A dot for every ant that walks behind the player's. From so many on they are closer together.
func _draw_row(middle: Vector2) -> void:
	var apart := minf(17.0, 104.0 / maxi(_row, 1))
	for i in range(_row):
		draw_circle(middle + Vector2((i - (_row - 1) / 2.0) * apart, 0.0), minf(5.5, apart * 0.45), TEXT_COLOUR, true, -1.0, true)


func _draw_arrow_ahead(at: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-5.0, -8.0), at + Vector2(-5.0, 8.0), at + Vector2(8.0, 0.0)]), TEXT_COLOUR)


# How many crumbs or larvae of the player's it takes until the others bring theirs (Hoarding).
func _wanted_loads() -> int:
	return int(driver.world.walling().loads_to_fill)


func _wanted() -> int:
	return int(driver.world.hoarding().tips_from) if driver.world.hoarding().is_on else 3


func _draw_egg(at: Vector2, large: float) -> void:
	var outline := AntShape.ellipse(at, EGG * large)
	draw_colored_polygon(outline, larva_colour)
	outline.append(outline[0])
	draw_polyline(outline, larva_colour.darkened(0.3), 2.0, true)


# What the ant has in its jaws to give away. A young queen has only what is in her own body.
func _draw_food(at: Vector2) -> void:
	var giver := driver.possessed_ant()
	if giver != null and giver.caste == Ant.Caste.WINGED:
		Signs.draw_drop(self, at + Vector2(0.0, 6.0), DROP_RADIUS * 0.8, drop_colour)
	elif _gives_fungus:
		Signs.draw_fungus(self, at, FUNGUS_SIZE * 0.72)
	elif _gives_meat:
		_draw_piece(at, PIECE_RADIUS * 0.9)
	else:
		_draw_crumb(at)


func _draw_piece(at: Vector2, radius: float, colour := meat_colour) -> void:
	draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(at, radius), false, colour)


# An insect from above, as something to drag.
func _beetle() -> ArrayMesh:
	var shape := Silhouette.new()
	for side: float in [1.0, -1.0]:
		for leg: Array in BEETLE_LEGS:
			var points := PackedVector2Array()
			for point: Vector2 in leg:
				points.append(Vector2(point.x, point.y * side) * BEETLE)
			shape.add_line(points, 4.5)
	for part: Rect2 in [Rect2(-0.26, 0.0, 0.76, 0.5), Rect2(0.58, 0.0, 0.25, 0.36), Rect2(0.88, 0.0, 0.16, 0.2)]:
		shape.add_shape(AntShape.ellipse(part.position * BEETLE, part.size * BEETLE), part.position * BEETLE)
	return shape.to_mesh()


func _draw_larva(at: Vector2, large := 1.0, colour := larva_colour) -> void:
	var outline := PackedVector2Array()
	for i in range(LARVA_POINTS):
		var way := Vector2.from_angle(TAU * i / LARVA_POINTS)
		outline.append(at + Vector2(way.x, way.y * LARVA_THICKNESS * (1.0 - LARVA_TAPER * maxf(way.x, 0.0)) + LARVA_BEND * (way.x * way.x - 0.35)) * LARVA_LENGTH * large)
	draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	draw_polyline(outline, colour.darkened(0.3), 2.0, true)


# A hill with needles on both sides of its hole, and whatever the ant has on its way down to it.
func _draw_roof(middle: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([middle + Vector2(-58, 40), middle + Vector2(-22, 12), middle + Vector2(-13, 40)]), soil_colour)
	draw_colored_polygon(PackedVector2Array([middle + Vector2(58, 40), middle + Vector2(22, 12), middle + Vector2(13, 40)]), soil_colour)
	for side: float in [-1.0, 1.0]:
		for i in range(2):
			ThatchPictures.draw(self, Roof.Of.NEEDLES, i, middle + Vector2(side * (48.0 - i * 16.0), 28.0 - i * 12.0), 21.0, 0.62 if side > 0.0 else PI - 0.62)
	var ant := driver.possessed_ant()
	ThatchPictures.draw(self, maxi(Roof.material_in_jaws(ant) if ant != null else 0, 1) as Roof.Of, 1, middle - Vector2(0.0, 38.0), 30.0)
	_draw_arrow(middle - Vector2(0.0, 2.0), 1.0)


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
		draw_circle(at + Vector2(crumb.x, crumb.y), crumb.z, clay_colour if _is_clay else soil_colour, true, -1.0, true)


# A tunnel between two walls. One of them gets thicker, and there the earth goes.
func _draw_wall(middle: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		draw_line(middle + Vector2(52.0 * side, -50.0), middle + Vector2(52.0 * side, 50.0), soil_colour, 15.0, true)
	for i in range(4):
		draw_circle(middle + Vector2(34.0, 42.0 - i * 17.0), 11.0, soil_colour.lightened(0.12), true, -1.0, true)
	_draw_dirt(middle + Vector2(-16.0, -14.0))
	_draw_arrow_ahead(middle + Vector2(18.0, -30.0))


# A wall, half of it coated, and a lump of clay that is pressed against it.
func _draw_coat(middle: Vector2) -> void:
	draw_line(middle + Vector2(-50.0, 34.0), middle + Vector2(50.0, 34.0), soil_colour, 20.0, true)
	for crumb: Vector3 in [Vector3(-42, 19, 9), Vector3(-29, 18, 10), Vector3(-15, 19, 9), Vector3(-2, 18, 10)]:
		draw_circle(middle + Vector2(crumb.x, crumb.y), crumb.z, clay_colour, true, -1.0, true)
	draw_circle(middle + Vector2(16.0, 5.0), 17.0, clay_colour, true, -1.0, true)
	draw_circle(middle + Vector2(11.0, 0.0), 5.0, clay_colour.lightened(0.3), true, -1.0, true)
	_draw_arrow(middle + Vector2(16.0, -34.0), 1.0)


# Two walls, and earth between them.
func _draw_plug(middle: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		draw_line(middle + Vector2(-46.0, side * 30.0), middle + Vector2(46.0, side * 30.0), TEXT_COLOUR, 7.0, true)
	for crumb: Vector3 in [Vector3(-12, -14, 15), Vector3(10, -16, 13), Vector3(-10, 13, 14), Vector3(12, 11, 16), Vector3(0, 0, 13)]:
		draw_circle(middle + Vector2(crumb.x, crumb.y), crumb.z, soil_colour, true, -1.0, true)
