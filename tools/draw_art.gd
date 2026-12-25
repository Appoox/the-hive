# tools/draw_art.gd
# Draws the game's icon and its splash screen (DESIGN.md §15.5) and writes them to art/: an ant
# with a crumb in a chamber, in the game's own ground and colours. Run it again when those have
# changed, and then let the editor import the pictures.
#
#   "$GODOT" --path . -s res://tools/draw_art.gd
#
# It needs a screen, because the same shader draws the ground as in the game. Nothing in the
# game uses it.
extends SceneTree

const VIEW := "res://game/nest_view/nest_view.tscn"
const TUNING_PATH := "res://data/tuning.json"
const OUT := "res://art/"
# How wide the splash is for its height: as the widest phones are. What a screen is too narrow
# for is cut off at the sides, so what matters is in the middle.
const SPLASH_SIZE := Vector2i(2400, 1080)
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
# How far down a picture the ground begins, and where the ant stands in it, as shares of the
# height: for the icon and for the splash.
const ICON_LEVELS := Vector2(0.235, 0.625)
const SPLASH_LEVELS := Vector2(0.125, 0.7)
# How long the ant is in the splash, as a share of its height.
const SPLASH_ANT := 0.52
# How thick the edge around the ant is, in lengths of its body: thick in the icon, which is
# small on a screen.
const ICON_EDGE := 0.036
const SPLASH_EDGE := 0.015
# Everything is drawn larger than it is needed, and made smaller then: that is smoother.
const FINER := 3

var _look: Node


func _initialize() -> void:
	_draw_all()


func _draw_all() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_look = load(VIEW).instantiate()  # Only for its colours.
	await _draw_splash()
	await _draw_icon()
	_look.free()
	quit()


# --- The splash screen ----------------------------------------------------------------------------

# The ant is at home: a store of crumbs behind it, and larvae ahead of it.
func _draw_splash() -> void:
	var ant_length := SPLASH_SIZE.y * SPLASH_ANT
	var tile := ant_length / ANT_TILES
	var middle := SPLASH_SIZE.x / tile / 2.0
	var floor_y := SPLASH_SIZE.y * (SPLASH_LEVELS.y - SPLASH_LEVELS.x) / tile
	var viewport := _viewport(SPLASH_SIZE, false)
	var opens_at := middle - 1.75
	var ground := _ground({"width_tiles": ceili(middle * 2.0), "height_tiles": 8,
		"chambers": [{"centre_x": middle + 0.15, "floor_y": floor_y, "width": 10.8, "height": 2.35}],
		"tunnels": [{"width": 1.35, "points": [[opens_at + 0.2, -2.0], [opens_at, 0.2], [opens_at - 0.3, floor_y - 1.6]]}],
		"rocks": [{"centre": [middle + 5.35, 0.95], "radius": [0.5, 0.38]}, {"centre": [middle - 5.3, 4.3], "radius": [0.75, 0.5]},
			{"centre": [middle + 3.2, 4.55], "radius": [0.42, 0.3]}]}, tile * FINER, SPLASH_LEVELS.x * SPLASH_SIZE.y * FINER)
	var entrance := Entrance.new(0, opens_at)
	entrance.heap_reach = 1.9
	ground.entrances = [entrance]
	viewport.add_child(ground)
	ground.rebuild()
	var things := Things.new()
	things.crumb_colour = _look.crumb_colour
	things.larva_colour = _look.larva_colour
	things.tile = tile * FINER
	things.position = Vector2(SPLASH_SIZE.x * 0.5, SPLASH_SIZE.y * SPLASH_LEVELS.y) * FINER
	viewport.add_child(things)
	viewport.add_child(_ant(ant_length, Vector2(SPLASH_SIZE.x * 0.5, SPLASH_SIZE.y * SPLASH_LEVELS.y), SPLASH_EDGE))
	await _wait(6)
	var picture := _picture(viewport, SPLASH_SIZE)
	picture.convert(Image.FORMAT_RGB8)
	picture.save_png(OUT + "splash.png")
	viewport.queue_free()


# --- The icon --------------------------------------------------------------------------------------

func _draw_icon() -> void:
	var ant_length := SURE * ANT_SHARE / ANT_SPAN
	var tile := ant_length / ANT_TILES
	var stands_at := Vector2(0.5, ICON_LEVELS.y) * LAYER
	# The layer behind the ant: a chamber, with a shaft to the sky.
	var middle := LAYER / tile / 2.0
	var floor_y := LAYER * (ICON_LEVELS.y - ICON_LEVELS.x) / tile
	var behind := _viewport(Vector2i(LAYER, LAYER), false)
	var ground := _ground({"width_tiles": ceili(middle * 2.0), "height_tiles": 8,
		"chambers": [{"centre_x": middle, "floor_y": floor_y, "width": 6.3, "height": 2.15}],
		"tunnels": [{"width": 1.25, "points": [[middle - 0.75, -2.0], [middle - 0.7, 0.2], [middle - 0.95, 1.5]]}]},
		tile * FINER, ICON_LEVELS.x * LAYER * FINER)
	behind.add_child(ground)
	ground.rebuild()
	# The ant, alone, and once more in plain white, for phones that colour all icons alike.
	var front := _viewport(Vector2i(LAYER, LAYER), true)
	front.add_child(_ant(ant_length, stands_at, ICON_EDGE))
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
	ant.crumb_colour = _look.crumb_colour if edge > 0.0 else Color.WHITE
	ant.length_px = length * FINER
	ant.position = (place - Vector2(length * ANT_MIDDLE, 0.0)) * FINER
	return ant


# What lies in the chamber in the splash: a heap of crumbs and three larvae, drawn finer than in
# the game. Places are in tiles, from the middle of the floor.
class Things:
	extends Node2D

	const CRUMB := 0.3
	const CRUMBS: Array[Vector2] = [Vector2(-4.35, 0), Vector2(-3.78, 0), Vector2(-3.2, 0), Vector2(-4.06, 1), Vector2(-3.5, 1), Vector2(-3.77, 2)]
	# Where the middle of each larva is, how large it is, and how far it is turned.
	const LARVAE: Array[Array] = [[Vector2(4.04, -0.81), 0.78, 0.1], [Vector2(3.42, -0.42), 1.0, 0.0], [Vector2(4.62, -0.31), 0.9, 3.2]]
	# A larva is a soft grub, bent like a bow: how strongly and how far round it goes, in tiles and
	# in angles to both sides, and how thick it is at its tail, in the middle and at its head.
	const BOW := 0.62
	const ROUND := 0.72
	const THICK := Vector3(0.2, 0.27, 0.13)
	const DABS := 60
	const RINGS := 8

	var crumb_colour: Color
	var larva_colour: Color
	var tile: float

	func _draw() -> void:
		for i in range(CRUMBS.size()):
			var middle := Vector2(CRUMBS[i].x, -CRUMB - CRUMBS[i].y * CRUMB * 1.68) * tile
			var colour := crumb_colour.darkened([0.12, 0.03, 0.15, 0.06, 0.0, 0.02][i])
			draw_circle(middle, CRUMB * tile, colour.darkened(0.42))
			draw_circle(middle, CRUMB * tile * 0.94, colour)
			for k in range(8):
				draw_circle(middle + Vector2(-0.3, -0.34) * CRUMB * tile, CRUMB * tile * (0.52 - k * 0.06), Color(colour.lightened(0.55), 0.13))
		for larva in LARVAE:
			_draw_larva(larva[0], larva[1], larva[2])

	# Out of round dabs, each a little further along its back.
	func _draw_larva(place: Vector2, size: float, turned: float) -> void:
		draw_set_transform(place * tile, turned, Vector2.ONE * size * tile)
		for i in range(DABS + 1):
			draw_circle(_back(i / float(DABS)), _thick(i / float(DABS)) + 0.018, larva_colour.darkened(0.5))
		# From its sides to its back it gets lighter.
		for light in range(6):
			for i in range(DABS + 1):
				var along := i / float(DABS)
				draw_circle(_back(along) + Vector2(0.0, -0.05 * light).rotated(-turned) * _thick(along) * 1.6, _thick(along) * (1.0 - light * 0.13),
					larva_colour.darkened(0.1 - 0.02 * light))
		for ring in range(1, RINGS + 1):
			var along := lerpf(0.02, 0.93, ring / (RINGS + 1.0))
			var out := (_back(along) - Vector2(0.0, BOW)).normalized()
			var line := PackedVector2Array()
			for i in range(13):
				var across := (i / 6.0 - 1.0) * 0.94
				line.append(_back(along) + out * across * _thick(along) + out.orthogonal() * (across * across - 1.0) * 0.045)
			draw_polyline(line, Color(larva_colour.darkened(0.36), 0.7), 0.014, true)
		draw_circle(_back(1.03), _thick(1.0) * 0.52, Color(0.78, 0.61, 0.4))
		draw_set_transform_matrix(Transform2D.IDENTITY)

	# Along the middle of it, from its tail at 0 to its head at 1.
	func _back(along: float) -> Vector2:
		var angle := lerpf(-ROUND, ROUND, along)
		return Vector2(sin(angle), 1.0 - cos(angle)) * BOW

	func _thick(along: float) -> float:
		return lerpf(THICK.x, THICK.y, sin(minf(along / 0.45, 1.0) * PI / 2.0)) if along < 0.45 else lerpf(THICK.y, THICK.z, smoothstep(0.45, 1.0, along))


# An ant from the side like those in the game, but drawn finer, because here it is as large as a
# thumb. It has a crumb in its jaws. All of it is in lengths of its body: how far ahead of its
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

	var edge: float
	var colour: Color
	var edge_colour: Color
	var crumb_colour: Color
	var length_px: float

	func _draw() -> void:
		if edge > 0.0:
			_draw_ant(edge, edge_colour, edge_colour, edge_colour)
		_draw_ant(0.0, colour, colour.lightened(FAR), crumb_colour)
		if edge > 0.0:
			_shade()
			for leg in NEAR_LEGS:
				_limb(leg, LEG_WIDTHS, LINE_WIDTH, colour.lightened(LINE))
			for leg in NEAR_LEGS:
				_limb(leg, LEG_WIDTHS, 0.0, colour)

	# All of it, with this much added all round.
	func _draw_ant(more: float, body: Color, far: Color, crumb: Color) -> void:
		for leg in FAR_LEGS:
			_limb(leg, LEG_WIDTHS, more, far)
		_limb(FEELERS[0], FEELER_WIDTHS, more, far)
		_oval(ABDOMEN, Vector2(0.215, 0.138), 0.1, more, body)
		_oval(WAIST, Vector2(0.045, 0.05), 0.0, more, body)
		_oval(THORAX, Vector2(0.17, 0.082), 0.08, more, body)
		_oval(HEAD, Vector2(0.105, 0.09), -0.25, more, body)
		_oval(CRUMB, Vector2.ONE * CRUMB_RADIUS, 0.0, more, crumb)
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
		_oval(CRUMB + Vector2(-0.018, 0.026), Vector2(0.045, 0.035), 0.4, 0.0, crumb_colour.lightened(0.35))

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
