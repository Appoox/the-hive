# tools/draw_art.gd
# Draws the game's icon and its splash screen (DESIGN.md §15.5) and writes them to art/. The
# icon is an ant with a berry in a chamber. The splash screen is the game's name, dug into the
# ground, with a colony living in it. Both are in the game's own ground and colours. Run it
# again when those have changed, and then let the editor import the pictures.
#
#   "$GODOT" --path . -s res://tools/draw_art.gd
#
# After a `--` it draws something else instead:
#
#   food     all kinds of food (food_pictures.gdshader)
#   plants   all leaves and blossoms (plant_pictures.gdshader)
#   bark     the bark of both trees, and needles (bark_pictures.gdshader)
#   pebbles  small stones (pebble_pictures.gdshader)
#   wounds   broken branches and beetle holes in the bark of the pine (wound_pictures.gdshader)
#   aphids   aphids, ladybirds and their larvae, and aphids' eggs (aphid_pictures.gdshader)
#   brood    eggs, larvae and pupae (brood_pictures.gdshader)
#   thatch   what ants make their roofs of (thatch_pictures.gdshader)
#   garden   what grows in a garden: fungus, chewed leaves and mould (garden_pictures.gdshader)
#   guides   food and plants once more, with the name of everything beside it, for whoever paints
#
#   "$GODOT" --path . -s res://tools/draw_art.gd -- food
#
# Whoever has put pictures of their own in the place of those must not run `food`, `plants`, `bark`, `pebbles`, `wounds`, `aphids`, `brood`, `thatch` or `garden` any more: that would draw over
# them. How to replace what is drawn is in ART.md.
#
# It needs a screen, because the same shaders draw it all as in the game. Nothing in the game
# uses it.
extends SceneTree

const VIEW := "res://game/nest_view/nest_view.tscn"
const TUNING_PATH := "res://data/tuning.json"
const OUT := "res://art/"
# What the game itself draws with lies here. The app has no `art/` in it: the export leaves that out, but for the icon and the splash
# screen (export_presets.cfg).
const PICTURES := "res://game/pictures/"
# How wide the splash is for its height: as the widest phones are. What a screen is too narrow
# for is cut off at the sides, so the name keeps to the middle. All places in it are in tiles:
# how many there are across, how much of that is sky, where the name begins, and how wide its
# strokes are, which is as wide as a tunnel.
const SPLASH_SIZE := Vector2i(2400, 1080)
const SPLASH_WIDTH := 57.0
const SKY := 2.6
const NAME_AT := Vector2(10.5, 7.5)
const STROKE := 1.375
# Ants are longer in it than in the game, or nobody would see them.
const SPLASH_ANT := 1.15
# The icon's layers, as Android wants them, and how much of that is certain to be seen: a
# circle in the middle. And the one picture that everything else uses, which shows this share
# of a layer.
const LAYER := 432
const SURE := 264.0
const ICON := 512
const SHOWN := 0.74
# How long the ant is on a layer, as a share of the circle. From its tail to the tip of its
# feelers, in lengths of its body, and how far ahead of its middle the middle of that is.
const ANT_SHARE := 0.9
const ANT_SPAN := 1.2
const ANT_MIDDLE := 0.085
# How many tiles of ground such an ant is long. That sets how coarse the ground looks.
const ANT_TILES := 3.4
# How far down the layer the ground begins, and where the ant stands in it, as shares of it.
const LEVELS := Vector2(0.235, 0.625)
# How thick the edge around the ant is, in lengths of its body: thick, because an icon is small.
const EDGE := 0.036
# The pictures of bark and needles, and how large each is.
const BARK: Array[String] = ["bark_oak.png", "bark_pine.png", "needles.png"]
const BARK_SIZE := Vector2i(1024, 1024)
# Of the guides: what is behind everything, how green leaves are there, and the frames and names.
const GUIDE_BACK := Color(0.86, 0.87, 0.82)
const GUIDE_LEAF := Color(0.35, 0.51, 0.21, 0.0)
const GUIDE_INK := Color(0.25, 0.25, 0.3)
# Everything is drawn larger than it is needed, and made smaller then: that is smoother.
const FINER := 3

var _look: Node
# The pictures of the food, before they were made smaller: the icon shows one of them large.
var _finer_food: ImageTexture


func _initialize() -> void:
	_draw_all()


func _draw_all() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var wanted := OS.get_cmdline_user_args()
	if "plants" in wanted:
		await _draw_plants()
	if "food" in wanted:
		await _draw_food(true)
	if "bark" in wanted:
		await _draw_bark()
	if "pebbles" in wanted:
		await _draw_square("pebbles.png", "pebble_pictures", 512)
	if "wounds" in wanted:
		await _draw_square("wounds.png", "wound_pictures", 512)
	if "aphids" in wanted:
		await _draw_square("aphids.png", "aphid_pictures", 1024)
	if "brood" in wanted:
		await _draw_square("brood.png", "brood_pictures", 1024)
	if "thatch" in wanted:
		await _draw_square("thatch.png", "thatch_pictures", 1024)
	if "garden" in wanted:
		await _draw_square("garden.png", "garden_pictures", 1024)
	if "guides" in wanted:
		await _draw_guides()
	if not wanted.is_empty():
		quit()
		return
	await _draw_food(false)  # The icon shows a berry.
	_look = load(VIEW).instantiate()  # Only for its colours.
	await _draw_splash()
	await _draw_icon()
	_look.free()
	quit()


# --- The food -------------------------------------------------------------------------------------

func _draw_food(is_kept: bool) -> void:
	var viewport := _viewport(FoodPictures.SIZE, true)
	var sheet := ColorRect.new()
	sheet.size = Vector2(FoodPictures.SIZE * FINER)
	var skin := ShaderMaterial.new()
	skin.shader = load("res://tools/food_pictures.gdshader")
	sheet.material = skin
	viewport.add_child(sheet)
	await _wait(6)
	_finer_food = ImageTexture.create_from_image(viewport.get_texture().get_image())
	if is_kept:
		_picture(viewport, FoodPictures.SIZE).save_png(PICTURES + "food.png")
	viewport.queue_free()


# --- The plants -----------------------------------------------------------------------------------

# Its size is not taken from PlantPictures, because that needs the picture to be there already.
func _draw_plants() -> void:
	var size := Vector2i(2048, 2048)
	var viewport := _viewport(size, true)
	var sheet := ColorRect.new()
	sheet.size = Vector2(size * FINER)
	var skin := ShaderMaterial.new()
	skin.shader = load("res://tools/plant_pictures.gdshader")
	sheet.material = skin
	viewport.add_child(sheet)
	await _wait(4)
	_picture(viewport, size).save_png(PICTURES + "plants.png")
	viewport.queue_free()


# --- Small stones, wounds in the bark, aphids and roofs -----------------------------------------------------

# A square picture of this name, as large as this, that one shader draws all of. Its size is not taken from the class that uses it, because
# that needs the picture to be there already.
func _draw_square(picture_name: String, shader: String, large: int) -> void:
	var size := Vector2i(large, large)
	var viewport := _viewport(size, true)
	var sheet := ColorRect.new()
	sheet.size = Vector2(size * FINER)
	var skin := ShaderMaterial.new()
	skin.shader = load("res://tools/%s.gdshader" % shader)
	sheet.material = skin
	viewport.add_child(sheet)
	await _wait(4)
	_picture(viewport, size).save_png(PICTURES + picture_name)
	viewport.queue_free()


# --- Bark and needles -----------------------------------------------------------------------------

# Three pictures of their own, because the game lays each beside itself again and again.
func _draw_bark() -> void:
	for i in range(BARK.size()):
		var viewport := _viewport(BARK_SIZE, true)
		var sheet := ColorRect.new()
		sheet.size = Vector2(BARK_SIZE * FINER)
		var skin := ShaderMaterial.new()
		skin.shader = load("res://tools/bark_pictures.gdshader")
		skin.set_shader_parameter("kind", i)
		sheet.material = skin
		viewport.add_child(sheet)
		await _wait(4)
		_picture(viewport, BARK_SIZE).save_png(PICTURES + BARK[i])
		viewport.queue_free()


# --- Guides for whoever paints ---------------------------------------------------------------------

# What is where in both pictures, each with a frame and a name (ART.md).
func _draw_guides() -> void:
	var places: Array[Rect2] = []
	var names: Array[String] = []
	var tints: Array[Color] = []
	for kind in range(Crumb.Kind.size()):
		for number in range(FoodPictures.DIFFERENT):
			places.append(FoodPictures.region(kind, number))
			names.append("%s %d" % [_name_of(Crumb.Kind.keys()[kind]), number + 1])
			tints.append(Color.WHITE)
	await _draw_guide(FoodPictures.PICTURE, places, names, tints, null, 13, "guide_food.jpg")
	places.clear()
	names.clear()
	tints.clear()
	for part in range(PlantPictures.Part.size()):
		var is_blossom := part in PlantPictures.BLOSSOMS
		for number in range(3):
			var place := PlantPictures.region(part, number)
			if place in places:
				break
			places.append(place)
			names.append(_name_of(PlantPictures.Part.keys()[part]) + (" %d" % (number + 1) if PlantPictures.region(part, 1) != PlantPictures.region(part, 0) else ""))
			tints.append(Color.WHITE if is_blossom else GUIDE_LEAF)
	var skin := ShaderMaterial.new()
	skin.shader = load("res://game/surface_view/plant.gdshader")
	skin.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	await _draw_guide(PlantPictures.PICTURE, places, names, tints, skin, 26, "guide_plants.jpg")


func _draw_guide(picture: Texture2D, places: Array[Rect2], names: Array[String], tints: Array[Color], skin: Material, letters: int, file_name: String) -> void:
	var size := Vector2i(picture.get_size())
	var viewport := _viewport(size, false)
	var back := ColorRect.new()
	back.color = GUIDE_BACK
	back.size = Vector2(size * FINER)
	viewport.add_child(back)
	var parts := Node2D.new()
	parts.scale = Vector2.ONE * FINER
	parts.material = skin
	parts.draw.connect(func() -> void:
		for i in range(places.size()):
			parts.draw_texture_rect_region(picture, places[i], places[i], tints[i]))
	viewport.add_child(parts)
	var words := Node2D.new()
	words.scale = parts.scale
	words.draw.connect(func() -> void:
		for i in range(places.size()):
			words.draw_rect(places[i].grow(-letters / 26.0), GUIDE_INK, false, letters / 13.0)
			words.draw_string(ThemeDB.fallback_font, places[i].position + Vector2(0.4, 1.15) * letters, names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, GUIDE_INK))
	viewport.add_child(words)
	await _wait(6)
	_picture(viewport, Vector2i(1024, roundi(1024.0 * size.y / size.x))).save_jpg(OUT + file_name, 0.85)
	viewport.queue_free()


func _name_of(key: String) -> String:
	return key.to_lower().replace("_", " ")


# --- The splash screen ----------------------------------------------------------------------------

# The strokes of each letter, from its upper left corner, and how far it is to the next letter,
# in tiles. Capitals are 8 tiles high and the others 5.
func _letters() -> Array[Array]:
	var e := [[Vector2(0.25, 5.5), Vector2(3.125, 5.5)],
		[Vector2(3.125, 5.5), Vector2(2.75, 3.95), Vector2(1.55, 3.15), Vector2(0.35, 3.95), Vector2(0.0, 5.55), Vector2(0.4, 7.2), Vector2(1.7, 8.0), Vector2(3.0, 7.45)]]
	return [
		[[[Vector2(0.0, 0.0), Vector2(4.5, 0.0)], [Vector2(2.25, 0.0), Vector2(2.25, 8.0)]], 6.75],
		[[[Vector2(0.0, 0.0), Vector2(0.0, 8.0)], [Vector2(0.0, 5.0), Vector2(0.9, 3.55), Vector2(2.1, 3.3), Vector2(3.0, 4.75)], [Vector2(3.0, 4.75), Vector2(3.0, 8.0)]], 5.375],
		[e, 6.75],
		[[[Vector2(0.0, 0.0), Vector2(0.0, 8.0)], [Vector2(4.25, 0.0), Vector2(4.25, 8.0)], [Vector2(0.0, 4.25), Vector2(4.25, 4.25)]], 6.75],
		[[[Vector2(0.0, 3.25), Vector2(0.0, 8.0)], [Vector2(-0.125, 0.5), Vector2(0.125, 0.5)]], 2.375],
		[[[Vector2(0.0, 3.25), Vector2(1.75, 7.875)], [Vector2(1.75, 7.875), Vector2(3.5, 3.25)]], 5.125],
		[e, 0.0],
	]


# The letters are a nest, and a colony lives in them: the real thing, only that nothing moves.
func _draw_splash() -> void:
	var tunnels: Array[Dictionary] = []
	var corners: Array[Vector2] = []
	var at := NAME_AT
	for letter in _letters():
		corners.append(at)
		for stroke: Array in letter[0]:
			tunnels.append({"width": STROKE, "points": stroke.map(func(point: Vector2) -> Array: return [at.x + point.x, at.y + point.y])})
		at.x += letter[1]
	# The right stem of the H goes on up to the surface.
	var top := corners[3] + Vector2(4.25, 0.0)
	tunnels.append({"width": STROKE, "points": [[top.x + 0.7, -2.4], [top.x + 0.5, 0.4], [top.x - 0.25, top.y / 2.0], [top.x, top.y]]})
	var queen := corners[3] + Vector2(2.125, 4.6)
	var bowl := corners[6] + Vector2(1.7, 7.9)
	var map := {"width_tiles": SPLASH_WIDTH, "height_tiles": 26, "ant_start": [queen.x, queen.y], "entrance": [top.x + 0.5, 0.0],
		"granary": [corners[0].x + 1.0, NAME_AT.y + 0.3], "nursery": [bowl.x, bowl.y], "queen": [queen.x, queen.y], "tunnels": tunnels,
		"rocks": [{"centre": [4.4, 10.2], "radius": [1.7, 1.4]}, {"centre": [7.6, 19.6], "radius": [1.0, 0.8]}, {"centre": [21.5, 20.2], "radius": [2.1, 1.6]},
			{"centre": [51.6, 17.6], "radius": [1.9, 1.5]}, {"centre": [38.4, 19.4], "radius": [0.8, 0.65]}, {"centre": [50.4, 4.9], "radius": [0.9, 0.75]},
			{"centre": [17.5, 3.6], "radius": [0.85, 0.7]}]}
	# Where each ant is: at which letter, where in it, which way along the ground it goes, and what
	# it carries. The first is the player's.
	var places: Array[Array] = [
		[0, Vector2(3.8, 0.6), 1.0, Ant.Carried.FOOD], [1, Vector2(0.6, 1.6), -1.0, Ant.Carried.NOTHING], [1, Vector2(3.6, 6.4), 1.0, Ant.Carried.NOTHING],
		[2, Vector2(1.9, 6.0), 1.0, Ant.Carried.NOTHING], [3, Vector2(-0.6, 6.4), -1.0, Ant.Carried.NOTHING], [3, Vector2(4.8, 7.0), 1.0, Ant.Carried.NOTHING],
		[4, Vector2(0.6, 5.4), 1.0, Ant.Carried.NOTHING], [5, Vector2(3.4, 5.3), 1.0, Ant.Carried.FOOD], [6, Vector2(1.6, 5.0), -1.0, Ant.Carried.NOTHING]]
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	tuning["colony"].merge({"starting_ants": places.size(), "starting_larvae": 3}, true)
	# Twice as fine as in the game, so that the letters are round.
	tuning["terrain"]["cells_per_tile"] *= 2
	var viewport := _viewport(SPLASH_SIZE, false)
	var view: Node2D = load(VIEW).instantiate()
	view.begins_at_once = true
	view.debug_tools = false
	view.ant_length_tiles = SPLASH_ANT
	viewport.add_child(view)
	view._clear()
	view._start(tuning, map)
	view._show_portrait()
	view._driver.speed = 0
	var world: World = view._driver.world
	for i in range(places.size()):
		var ant := world.nest.ants[i]
		ant.caste = Ant.Caste.WORKER
		world._movement.place(ant, world.nest.terrain, corners[places[i][0]] + places[i][1])
		ant.heading = places[i][2]
		ant.carried = places[i][3]
		ant.load_kind = Crumb.Kind.BERRY if i == 0 else Crumb.Kind.SUNFLOWER_SEED
	for i in range(world.colony.larvae.size()):
		world.colony.larvae[i].place = world.nest.floor_below(bowl + Vector2(-0.75 + i * 0.8, -0.2)) - Vector2(0.0, 0.1)
	await _wait(20)
	# Only now, because the view fits its camera to the whole nest first.
	view._fade.color.a = 0.0
	var zoom: float = SPLASH_SIZE.x * FINER / (SPLASH_WIDTH * view._tile_size)
	view._camera.zoom = Vector2.ONE * zoom
	view._camera.position = Vector2(SPLASH_WIDTH / 2.0, SPLASH_WIDTH * SPLASH_SIZE.y / SPLASH_SIZE.x / 2.0 - SKY) * view._tile_size
	await _wait(6)
	var picture := _picture(viewport, SPLASH_SIZE)
	picture.convert(Image.FORMAT_RGB8)
	picture.save_png(OUT + "splash.png")
	viewport.queue_free()


# --- The icon --------------------------------------------------------------------------------------

func _draw_icon() -> void:
	var ant_length := SURE * ANT_SHARE / ANT_SPAN
	var tile := ant_length / ANT_TILES
	var stands_at := Vector2(0.5, LEVELS.y) * LAYER
	# The layer behind the ant: a chamber, with a shaft to the sky.
	var middle := LAYER / tile / 2.0
	var floor_y := LAYER * (LEVELS.y - LEVELS.x) / tile
	var behind := _viewport(Vector2i(LAYER, LAYER), false)
	var ground := _ground({"width_tiles": ceili(middle * 2.0), "height_tiles": 8,
		"chambers": [{"centre_x": middle, "floor_y": floor_y, "width": 6.3, "height": 2.15}],
		"tunnels": [{"width": 1.25, "points": [[middle - 0.75, -2.0], [middle - 0.7, 0.2], [middle - 0.95, 1.5]]}]},
		tile * FINER, LEVELS.x * LAYER * FINER)
	behind.add_child(ground)
	ground.rebuild()
	# The ant, alone, and once more in plain white, for phones that colour all icons alike.
	var front := _viewport(Vector2i(LAYER, LAYER), true)
	front.add_child(_ant(ant_length, stands_at, EDGE))
	var plain := _viewport(Vector2i(LAYER, LAYER), true)
	plain.add_child(_ant(ant_length, stands_at, 0.0))
	await _wait(6)
	var background := _picture(behind, Vector2i(LAYER, LAYER))
	var foreground := _picture(front, Vector2i(LAYER, LAYER))
	background.save_png(OUT + "icon_background.png")
	foreground.save_png(OUT + "icon_foreground.png")
	_picture(plain, Vector2i(LAYER, LAYER)).save_png(OUT + "icon_monochrome.png")
	# Both layers in one, without most of the margin that a phone cuts off.
	background.convert(Image.FORMAT_RGBA8)
	background.blend_rect(foreground, Rect2i(0, 0, LAYER, LAYER), Vector2i.ZERO)
	var margin := roundi(LAYER * (1.0 - SHOWN) / 2.0)
	var whole := background.get_region(Rect2i(margin, margin, LAYER - margin * 2, LAYER - margin * 2))
	whole.resize(ICON, ICON, Image.INTERPOLATE_LANCZOS)
	_round_corners(whole)
	whole.save_png(OUT + "icon.png")
	print("The icon and the splash screen are in ", OUT)


# --- What they are made of ------------------------------------------------------------------------

# The game's ground, with a tile this many pixels large, beginning so far down.
func _ground(map: Dictionary, tile_px: float, from_top: float) -> TerrainRenderer:
	var ground := TerrainRenderer.new()
	ground.terrain = Terrain.from_dict(map, JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))["terrain"])
	# The shader's grain is made for this size. The camera makes it larger in the game too.
	ground.tile_render_size = 32.0
	ground.scale = Vector2.ONE * tile_px / ground.tile_render_size
	ground.position.y = from_top
	ground.cover_rect = Rect2(-64.0, -128.0, ground.pixel_size().x + 128.0, 600.0)
	var look := {}
	for name: String in ["sky_colour", "soil_colour", "soil_deep_colour", "open_colour", "open_deep_colour", "rim_colour", "rock_colour", "rock_edge_colour",
			"spoil_colour", "rim_width", "grain_strength", "clump_strength"]:
		look[name] = _look.get(name)
	ground.set_look(look)
	return ground


# An ant of this length, with the middle of it over this place on the ground. Without an edge it
# is all white.
func _ant(length: float, place: Vector2, edge: float) -> LargeAnt:
	var ant := LargeAnt.new()
	ant.edge = edge
	ant.colour = _look.ant_colour if edge > 0.0 else Color.WHITE
	ant.edge_colour = _look.possessed_colour
	ant.food = _finer_food if edge > 0.0 else null
	ant.length_px = length * FINER
	ant.position = (place - Vector2(length * ANT_MIDDLE, 0.0)) * FINER
	return ant


# An ant from the side like those in the game, but drawn finer, because here it is as large as a
# thumb. It has a berry in its jaws. All of it is in lengths of its body: how far ahead of its
# middle, and how high above the ground.
class LargeAnt:
	extends Node2D

	const HEAD := Vector2(0.375, 0.315)
	const THORAX := Vector2(0.115, 0.29)
	const WAIST := Vector2(-0.055, 0.265)
	const ABDOMEN := Vector2(-0.285, 0.3)
	# Hip, knee, ankle and foot of each leg, the far ones first.
	const FAR_LEGS: Array[Array] = [
		[Vector2(0.2, 0.25), Vector2(0.27, 0.4), Vector2(0.345, 0.13), Vector2(0.4, 0.012)],
		[Vector2(0.12, 0.24), Vector2(0.02, 0.385), Vector2(-0.06, 0.12), Vector2(-0.12, 0.012)],
		[Vector2(0.05, 0.25), Vector2(-0.085, 0.41), Vector2(-0.185, 0.13), Vector2(-0.255, 0.012)],
	]
	const NEAR_LEGS: Array[Array] = [
		[Vector2(0.2, 0.23), Vector2(0.325, 0.345), Vector2(0.43, 0.1), Vector2(0.51, 0.0)],
		[Vector2(0.12, 0.22), Vector2(0.11, 0.37), Vector2(0.09, 0.12), Vector2(0.06, 0.0)],
		[Vector2(0.04, 0.23), Vector2(-0.12, 0.375), Vector2(-0.285, 0.11), Vector2(-0.4, 0.0)],
	]
	const LEG_WIDTHS: Array[float] = [0.026, 0.021, 0.014, 0.011]
	const FEELERS: Array[Array] = [
		[Vector2(0.4, 0.385), Vector2(0.435, 0.53), Vector2(0.505, 0.575), Vector2(0.585, 0.575)],
		[Vector2(0.43, 0.375), Vector2(0.5, 0.5), Vector2(0.58, 0.52), Vector2(0.665, 0.485)],
	]
	const FEELER_WIDTHS: Array[float] = [0.014, 0.0125, 0.0125, 0.015]
	const JAWS: Array[Array] = [
		[Vector2(0.44, 0.3), Vector2(0.5, 0.315), Vector2(0.545, 0.29)], [Vector2(0.44, 0.27), Vector2(0.49, 0.225), Vector2(0.54, 0.215)]]
	const JAW_WIDTHS: Array[float] = [0.026, 0.02, 0.008]
	const CRUMB := Vector2(0.575, 0.25)
	const CRUMB_RADIUS := 0.088
	# How much lighter than the rest its back is, its far legs are, and the thin line that the
	# near ones stand out from its body by.
	const SHINE := 0.42
	const FAR := 0.1
	const LINE := 0.24
	const LINE_WIDTH := 0.0035
	# How much of its picture a berry fills.
	const BERRY_FILLS := 0.74

	var edge: float
	var colour: Color
	var edge_colour: Color
	# All kinds of it (FoodPictures), or null: then the crumb is as plain as the ant.
	var food: Texture2D
	var length_px: float

	func _draw() -> void:
		if edge > 0.0:
			_draw_ant(edge, edge_colour, edge_colour)
		_draw_ant(0.0, colour, colour.lightened(FAR))
		if edge > 0.0:
			_shade()
			for leg in NEAR_LEGS:
				_limb(leg, LEG_WIDTHS, LINE_WIDTH, colour.lightened(LINE))
			for leg in NEAR_LEGS:
				_limb(leg, LEG_WIDTHS, 0.0, colour)

	# All of it, with this much added all round.
	func _draw_ant(more: float, body: Color, far: Color) -> void:
		for leg in FAR_LEGS:
			_limb(leg, LEG_WIDTHS, more, far)
		_limb(FEELERS[0], FEELER_WIDTHS, more, far)
		_oval(ABDOMEN, Vector2(0.215, 0.138), 0.1, more, body)
		_oval(WAIST, Vector2(0.045, 0.05), 0.0, more, body)
		_oval(THORAX, Vector2(0.17, 0.082), 0.08, more, body)
		_oval(HEAD, Vector2(0.105, 0.09), -0.25, more, body)
		if food == null or more > 0.0:
			_oval(CRUMB, Vector2.ONE * CRUMB_RADIUS, 0.0, more, body)
		else:
			# A berry: it is as round as its outline.
			var cell := FoodPictures.region(Crumb.Kind.BERRY, 1)
			var half := Vector2.ONE * CRUMB_RADIUS / BERRY_FILLS * length_px
			draw_texture_rect_region(food, Rect2(_at(CRUMB) - half, half * 2.0), Rect2(cell.position * FINER, cell.size * FINER))
		for jaw in JAWS:
			_limb(jaw, JAW_WIDTHS, more, body)
		_limb(FEELERS[1], FEELER_WIDTHS, more, body)
		for leg in NEAR_LEGS:
			_limb(leg, LEG_WIDTHS, more, body)

	# Light from above on whatever is round, rings on its abdomen, and an eye.
	func _shade() -> void:
		for part: Array in [[ABDOMEN, Vector2(0.215, 0.138), 0.1], [THORAX, Vector2(0.17, 0.082), 0.08], [HEAD, Vector2(0.105, 0.09), -0.25]]:
			for i in range(14):
				var share := 0.66 - i * 0.042
				_oval(part[0] + Vector2(0.0, part[1].y * 0.36), part[1] * Vector2(share * 1.12, share * 0.7), part[2], 0.0, Color(colour.lightened(SHINE), 0.05))
		for ring: float in [-0.5, -0.02, 0.45]:
			var line: Array = []
			for i in range(9):
				var across := (i / 8.0 * 2.0 - 1.0) * 0.86
				var bulge := sqrt(1.0 - across * across) * 0.2 * signf(ring - 0.1)
				line.append(ABDOMEN + (Vector2(ring + bulge * 0.6, across * sqrt(1.0 - ring * ring)) * Vector2(0.215, 0.138)).rotated(0.1))
			_limb(line, [0.0045], 0.0, Color(colour.lightened(SHINE), 0.8))
		_oval(HEAD + Vector2(0.03, 0.022), Vector2(0.02, 0.024), 0.0, 0.0, colour.lightened(0.55))

	# In pixels, with the height upwards.
	func _at(place: Vector2) -> Vector2:
		return Vector2(place.x, -place.y) * length_px

	func _oval(middle: Vector2, radii: Vector2, turned: float, more: float, of_colour: Color) -> void:
		var outline := PackedVector2Array()
		for i in range(72):
			var out := Vector2.from_angle(TAU * i / 72.0)
			outline.append(_at(middle + (out * (radii + Vector2.ONE * more)).rotated(turned)))
		draw_colored_polygon(outline, of_colour)

	# A bent line that gets thinner on its way, by round dabs so close that nobody sees them.
	func _limb(points: Array, widths: Array[float], more: float, of_colour: Color) -> void:
		var last := points.size() - 1
		for i in range(last):
			for k in range(41):
				var share := k / 40.0
				var place: Vector2 = points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], share)
				var width := lerpf(widths[mini(i, widths.size() - 1)], widths[mini(i + 1, widths.size() - 1)], share)
				draw_circle(_at(place), (width + more) * length_px, of_colour)


# --- Pictures -----------------------------------------------------------------------------------

func _viewport(size: Vector2i, is_transparent: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size * FINER
	viewport.transparent_bg = is_transparent
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	return viewport


func _picture(viewport: SubViewport, size: Vector2i) -> Image:
	var image := viewport.get_texture().get_image()
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return image


# As an app's icon has them where nothing else cuts it to shape.
func _round_corners(image: Image) -> void:
	var size := image.get_width()
	var radius := size * 0.2
	for y in range(size):
		for x in range(size):
			var inside := Vector2(clampf(x, radius, size - 1 - radius), clampf(y, radius, size - 1 - radius))
			var over := inside.distance_to(Vector2(x, y)) - radius
			if over > -1.0:
				var colour := image.get_pixel(x, y)
				colour.a *= clampf(-over, 0.0, 1.0)
				image.set_pixel(x, y, colour)


func _wait(count: int) -> void:
	for i in range(count):
		await process_frame
