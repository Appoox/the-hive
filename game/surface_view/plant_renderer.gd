# game/surface_view/plant_renderer.gd
# Draws the plants on the surface (Plants, DESIGN.md §10.8, §11.3): their leaves over the ants, and their stems and shadows on the ground
# under them. Around the player's ant one sees through the leaves.
#
# While that climbs one the view leans over (Leaning). Then whatever is further away is drawn first, the leaves before the ant are drawn over
# it, and plants that stand in front of the one that it is on fade. Those beyond the horizon stand on that, and are lost in the haze.
class_name PlantRenderer
extends Node2D

const PLANT_SHADER := preload("res://game/surface_view/plant.gdshader")
const EVERYWHERE := Rect2(-1e5, -1e5, 2e5, 2e5)
# So that it does not have to be drawn again all the time a plant grows in so many steps. In between it is only made larger.
const STEPS := 20.0
const YEAR_STEPS := 16.0
# And a notch in its stem gets deeper in so many.
const NOTCH_STEPS := 16.0
# Whatever is this far outside the picture is not looked at, in tiles.
const BEYOND := 5.0
# How far around the player's ant one sees through leaves, in tiles, and how fast that comes and goes, in seconds.
const CLEAR := 1.75
const CLEARS_IN := 0.25
# No leaf is drawn further than this from where its plant stands, in tiles.
const REACHES := 24.0
# How far the wind moves a leaf that is a tile high, in tiles.
const SWAYS := 0.014
# The most that a leaf can be up, as the shader has it, in tiles.
const HIGHEST := 6.0
# A leaf is before the ant if it is so much nearer, in tiles. And it is told so finely how near the ant is.
const BEFORE_ANT := 0.12
const NEARNESS_STEP := 0.15
# How far around an ant up on a plant one sees through the leaves before it, in tiles, and how well, as a share of what it is on the ground.
const CLEAR_UP := 0.62
const CLEARS_UP := 0.62
# A piece that is no longer than this from above, half of it, in tiles, goes straight up.
const UPRIGHT := 0.01
# How little is left of a plant that stands in front, and how high it has to stand in the way for that, in tiles.
const FADES_TO := 0.1
const STANDS_IN_WAY := 0.7
# All of a picture, by its corners. Whatever is beyond a notch is marked by places so much further to the right (plant.gdshader).
const WHOLE: PackedVector2Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
const UPPER := Vector2(2.0, 0.0)
# How much of a cut end is seen to be fresh, in tiles, and in which colour.
const CUT_SEEN := 0.05
const FRESH_EDGE := Color(0.86, 0.95, 0.62)
# How wide a slit in a leaf is, and the light edge beside it, as shares of how large the half-moon is going to be, and how dark one sees through it.
const SLIT := 0.05
const SLIT_EDGE := 0.13
const THROUGH_SLIT := Color(0.03, 0.06, 0.02)
# How far a plant trembles when somebody bites into its stem, in radians, how fast, and how long that lasts, in seconds.
const TREMBLES := 0.022
const TREMBLES_FAST := 46.0
const TREMBLES_FOR := 0.35
# From how far the view has leaned over on the leaves are drawn in that order, and how many plants at most go over to it in one frame.
const TURNS_AT := 0.35
const TURN_AT_ONCE := 3
# How far beyond the horizon one still sees anything, in tiles of the picture.
const FURTHEST := 4.2

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var ant_length := 0.75
# What lies under the ants. The view puts it there.
var ground := Node2D.new()
# And the leaves that are nearer than an ant up on a plant. The view puts it over those ants.
var front := Node2D.new()
# The slit that the player's ant is cutting into a leaf. The view puts it over the plants and below the ants that are up on them.
var slit := Node2D.new()
# How the view leans over now, or null. Set by the view.
var leaning: Leaning

var _leaves := ShaderMaterial.new()
var _fruit := ShaderMaterial.new()
var _shade := ShaderMaterial.new()
var _before := ShaderMaterial.new()
var _slit_skin := ShaderMaterial.new()
var _has_slit := false
# Those four again for each plant that leans over at a notch or falls (Cutting), because each does so in its own way, by the id of the plant.
var _leaning: Dictionary[int, Leans] = {}
# Whether they are drawn in the order for a view that leans over.
var _was_leaning := false
var _drawn: Dictionary[int, Drawn] = {}
var _changes := -1
var _between := Vector2(-1e9, 1e9)
var _seconds := 0.0
var _clear := 0.0
var _next := 0
# The plants with aphids, by their ids.
var _with_bugs: Dictionary[int, bool] = {}


# How a plant leans over at a notch.
class Leans:
	var leaves: ShaderMaterial
	var fruit: ShaderMaterial
	var shade: ShaderMaterial
	var before: ShaderMaterial
	# How far it did on the last tick but one, and on the last, in radians. And how long ago somebody has bitten into it, in seconds.
	var was := 0.0
	var is_now := 0.0
	var since_bite := INF

	func all() -> Array[ShaderMaterial]:
		return [leaves, fruit, shade, before]


# One plant, as it is drawn now.
class Drawn:
	extends Node2D

	var plant: Plant
	var tile: float
	var shape := PlantShape.new()
	var fruit := Node2D.new()
	var sweet := Node2D.new()  # Its drops of nectar.
	# The aphids on it, and who has come to eat them, or null.
	var bugs := Node2D.new()
	var herd: HerdShape
	var below := Node2D.new()
	# What it is drawn as, so that one can tell whether anything has changed, and how large it was for that.
	var look := []
	var size := 1.0
	# Its leaves as squares for the shader, each turned the way it lies, or as whatever is left of them. Its shadow is made of the same. Which corners
	# each piece has is in `of_piece`, three for every triangle.
	var corners := PackedVector2Array()
	var colours := PackedColorArray()
	var places := PackedVector2Array()
	var order := PackedInt32Array()
	var of_piece: Array[PackedInt32Array] = []
	# While the view leans over: how near each piece is to whoever looks on (x), and which it is (y), from the furthest to the nearest. In what
	# order they are drawn by that, apart from those that are before an ant that is up there, and which those are.
	var by_nearness := PackedVector2Array()
	var leaned := PackedInt32Array()
	var leaned_before := PackedInt32Array()
	var before := Node2D.new()
	var is_leaned := false
	# Which limb the ant is on, on which side of that, how near it is, and whether the view had leaned over, when that was worked out.
	var leaned_for := []

	func _draw() -> void:
		_draw_leaves(self, leaned if is_leaned else order)

	func _draw_below() -> void:
		_draw_leaves(below, order)

	func _draw_before() -> void:
		if is_leaned:
			_draw_leaves(before, leaned_before)

	func _draw_leaves(on: Node2D, which: PackedInt32Array) -> void:
		if not which.is_empty():
			RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), which, corners, colours, places, PackedInt32Array(), PackedFloat32Array(), PlantPictures.PICTURE.get_rid())

	func put_together() -> void:
		corners.clear()
		colours.clear()
		places.clear()
		order.clear()
		of_piece.clear()
		by_nearness.clear()
		for piece in shape.pieces:
			var tint := piece.tint
			if PlantPictures.LEAVES_ARE_PAINTED and piece.part not in PlantPictures.BLOSSOMS:
				# It is as green as it is painted, and this only makes it younger, older or drier than that.
				tint = tint / PlantShape.GREEN[plant.species]
			var first := corners.size()
			if piece.is_whole():
				_add_corners(piece, WHOLE, tint)
				of_piece.append(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
			else:
				_add_what_is_left(piece, tint)
				of_piece.append(PackedInt32Array(range(first, corners.size())))
			order.append_array(of_piece[-1])

	# Draws strips over a piece, each in a colour of its own, onto something else.
	func add_strips(piece: PlantShape.Piece, strips: Array[PackedVector2Array], tints: Array[Color], on: RID) -> void:
		var strip := Drawn.new()
		strip.tile = tile
		strip.size = size
		for i in range(strips.size()):
			strip._add_corners(piece, strips[i], tints[i])
		for i in range(strip.places.size()):
			if strip.places[i].x > UPPER.x * 0.75:
				strip.places[i] -= UPPER  # That leaf leans over a little, and the slit does not.
		RenderingServer.canvas_item_add_triangle_array(on, PackedInt32Array(range(strip.corners.size())), strip.corners, strip.colours, strip.places, PackedInt32Array(), PackedFloat32Array(),
			PlantPictures.PICTURE.get_rid())
		strip.free()

	# Corners of a piece, by where they are in its picture.
	func _add_corners(piece: PlantShape.Piece, where: PackedVector2Array, tint: Color) -> void:
		var whole := PlantPictures.PICTURE.get_size()
		var along := Vector2.from_angle(piece.turn) * piece.half.x
		var across := Vector2.from_angle(piece.turn + PI / 2.0) * piece.half.y
		var region := PlantPictures.region(piece.part, piece.number)
		var aside := UPPER if piece.is_upper else Vector2.ZERO
		for there in where:
			var corner := there * 2.0 - Vector2.ONE
			corners.append((piece.place + along * corner.x + across * corner.y) * size * tile)
			places.append((region.position + region.size * there) / whole + aside)
			colours.append(Color(tint, lerpf(piece.high.x, piece.high.y, there.x) * size / HIGHEST))

	# Of a leaf without what somebody has cut out of it, or of a stem with a notch. The fresh edges are lighter.
	func _add_what_is_left(piece: PlantShape.Piece, tint: Color) -> void:
		var aspect := piece.half.y / maxf(piece.half.x, 0.001)
		var species := plant.species
		var edge := func(along: float) -> float: return Limbs.edge_of_leaf(species, along)
		var is_upright := piece.half.x < UPRIGHT
		var long := piece.high.y - piece.high.x if is_upright else piece.half.x * 2.0
		if is_upright:
			aspect = piece.half.y * 2.0 / maxf(long, 0.01)
		var left := CutShapes.left_of(piece.from, piece.to, piece.moons, aspect, edge)
		if piece.notch.y > 0.0 and piece.notch.y < 1.0:
			var shapes := CutShapes.without([PackedVector2Array([Vector2(piece.from, 0.0), Vector2(piece.to, 0.0), Vector2(piece.to, 1.0), Vector2(piece.from, 1.0)])],
				CutShapes.notch(piece.notch.x, piece.notch.y, piece.notch.z, aspect, long))
			left = CutShapes.triangles(shapes)
		_add_corners(piece, left, tint)
		var fresh := tint.lerp(FRESH_EDGE, 0.7)
		for moon: Vector3 in piece.moons:
			_add_corners(piece, CutShapes.along_arc(moon, aspect, edge.call(moon.x), 1.0, 1.0 + CutShapes.RIM), fresh)
		if piece.to < 1.0 and not piece.is_upper and piece.notch.y <= 0.0:
			_add_corners(piece, CutShapes.across(piece.to, CUT_SEEN / maxf(long, 0.1)), fresh)

	# Puts its pieces in order from the furthest to the nearest. Those that are nearer than this ant, if there is one on it, or that it hangs
	# below, are kept apart. As long as one still looks at them from above, what is higher is nearer.
	func lean(ant: Ant = null, is_from_above := false) -> void:
		var in_order := by_nearness
		if is_from_above:
			in_order = PackedVector2Array()
			for i in range(shape.pieces.size()):
				in_order.append(Vector2((shape.pieces[i].high.x + shape.pieces[i].high.y) / 2.0, i))
		elif by_nearness.is_empty():
			for i in range(shape.pieces.size()):
				var piece := shape.pieces[i]
				by_nearness.append(Vector2(Leaning.nearness(Vector3(piece.place.x, piece.place.y, (piece.high.x + piece.high.y) / 2.0)), i))
			by_nearness.sort()
			in_order = by_nearness
		leaned.clear()
		leaned_before.clear()
		var ant_is := INF
		var hangs_below := false
		if ant != null:
			ant_is = ant.perch.z if is_from_above else Leaning.nearness(ant.perch)
			# From above one looks onto the upper side of a leaf, so whoever is on the lower one is behind it.
			hangs_below = ant.limb_side < 0 and Leaning.nearness(ant.perch_up * ant.limb_side) > 0.0
		for one in in_order:
			var is_before := one.x * size > ant_is + BEFORE_ANT
			if ant != null:
				var piece := shape.pieces[int(one.y)]
				if piece.limb == ant.limb:
					is_before = hangs_below
				elif piece.half.x < UPRIGHT and not is_from_above:
					# Something that goes straight up is before the ant if it is so where the ant is.
					is_before = piece.place.y * size > ant.perch.y + BEFORE_ANT
			(leaned_before if is_before else leaned).append_array(of_piece[int(one.y)])

	func _draw_fruit() -> void:
		_draw_round(fruit, shape.fruits, FoodPictures.PICTURE)

	func _draw_sweet() -> void:
		if is_leaned or plant.species != Plant.Species.SUNFLOWER:  # From above the blossom hides them.
			_draw_round(sweet, shape.drops, DropTexture.get_texture())

	# Whatever is round and hangs on it, out of this picture.
	func _draw_round(on: Node2D, all: Array[PlantShape.Fruit], picture: Texture2D) -> void:
		var is_food := picture == FoodPictures.PICTURE
		var whole := picture.get_size()
		var its_corners := PackedVector2Array()
		var its_colours := PackedColorArray()
		var its_places := PackedVector2Array()
		var its_order := PackedInt32Array()
		for one in all:
			var region := FoodPictures.region(one.kind, one.number) if is_food else Rect2(Vector2.ZERO, whole)
			var half := one.size * (FoodPictures.LARGER[one.kind] if is_food else 1.0)
			var first := its_corners.size()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				# A seed is always as large as any other.
				var off := (corner * half).rotated(one.number * 1.7 if is_food else 0.0) * tile
				its_corners.append(one.place * size * tile + off)
				its_places.append((region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5))) / whole + (UPPER if one.is_upper else Vector2.ZERO))
				its_colours.append(Color(off.y, 0.0, 0.0, one.high * size / HIGHEST))
			its_order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		if not its_order.is_empty():
			RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), its_order, its_corners, its_colours, its_places, PackedInt32Array(), PackedFloat32Array(), picture.get_rid())


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	front.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slit.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slit.material = _slit_skin
	slit.draw.connect(_draw_slit)
	# It is seen further up than it lies here, so where it lies does not say whether it is in the picture.
	RenderingServer.canvas_item_set_custom_rect(slit.get_canvas_item(), true, EVERYWHERE)
	_before.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	for skin: ShaderMaterial in [_leaves, _fruit, _shade, _before, _slit_skin]:
		skin.shader = PLANT_SHADER
		skin.set_shader_parameter("tile_px", tile_render_size)
	_fruit.set_shader_parameter("is_fruit", true)
	_leaves.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	_shade.set_shader_parameter("is_shadow", true)
	ground.draw.connect(_draw_stems)
	driver.ticked.connect(_on_ticked)


# How the view has tipped (Tipping.relief), and while it leans over what there is beyond the horizon (Leaning.distance).
func set_look(relief: Dictionary) -> void:
	for skin in _all_skins():
		if not skin.get_shader_parameter("is_shadow"):
			skin.set_shader_parameter("slant", relief["slant"])
		skin.set_shader_parameter("horizon", relief.get("horizon", -1e9))
		skin.set_shader_parameter("haze_colour", relief.get("haze", Color(0.0, 0.0, 0.0, 0.0)))
		skin.set_shader_parameter("furthest", FURTHEST * tile_render_size)
		if skin.get_shader_parameter("is_fruit"):
			skin.set_shader_parameter("flatness", relief.get("flatness", 1.0))
	_between = Vector2(-1e9, relief["between"].y) if relief.has("horizon") else relief["between"]


# Somebody has bitten into the stem of this plant.
func tremble(plant_id: int) -> void:
	if _leaning.has(plant_id):
		_leaning[plant_id].since_bite = 0.0


func _all_skins() -> Array[ShaderMaterial]:
	var skins: Array[ShaderMaterial] = [_leaves, _fruit, _shade, _before, _slit_skin]
	for leans: Leans in _leaning.values():
		skins.append_array(leans.all())
	return skins


# How far each plant with a notch leans over on this frame.
func _lean_over(delta: float) -> void:
	for id: int in _leaning:
		var leans := _leaning[id]
		var drawn: Drawn = _drawn.get(id)
		if drawn == null or not drawn.visible:
			continue
		leans.since_bite += delta * minf(driver.speed, 1.0)
		var plant := drawn.plant
		var tipped: Vector4 = plant.tipped.get(drawn.shape.hinged, Vector4(0.0, 1.0, 0.0, 0.0))
		var angle := lerpf(leans.was, leans.is_now, driver.blend())
		if leans.since_bite < TREMBLES_FOR:
			angle += TREMBLES * (1.0 - leans.since_bite / TREMBLES_FOR) * sin(leans.since_bite * TREMBLES_FAST)
		for skin in leans.all():
			skin.set_shader_parameter("tips_to", Vector2(tipped.y, tipped.z))
			skin.set_shader_parameter("tipped", angle)
			skin.set_shader_parameter("hinge", drawn.shape.hinge * drawn.size)


func _on_ticked() -> void:
	for id: int in _leaning:
		var leans := _leaning[id]
		var drawn: Drawn = _drawn.get(id)
		leans.was = leans.is_now
		leans.is_now = drawn.plant.tipped.get(drawn.shape.hinged, Vector4.ZERO).w if drawn != null else 0.0
	for id: int in _with_bugs:
		if _drawn.has(id) and _drawn[id].herd != null:
			_drawn[id].herd.ticked(_hunters_on(id))


# Gives a plant materials of its own while it has a notch, and takes them away again.
func _dress(drawn: Drawn) -> void:
	var id := drawn.plant.id
	if (drawn.shape.hinged >= 0) == _leaning.has(id):
		return
	if _leaning.has(id):
		_leaning.erase(id)
		drawn.material = _leaves
		drawn.fruit.material = _fruit
		drawn.sweet.material = _fruit
		drawn.bugs.material = _fruit
		drawn.below.material = _shade
		drawn.before.material = _before
		return
	var leans := Leans.new()
	leans.leaves = _leaves.duplicate()
	leans.fruit = _fruit.duplicate()
	leans.shade = _shade.duplicate()
	leans.before = _before.duplicate()
	leans.is_now = drawn.plant.tipped.get(drawn.shape.hinged, Vector4.ZERO).w
	leans.was = leans.is_now
	_leaning[id] = leans
	drawn.material = leans.leaves
	drawn.fruit.material = leans.fruit
	drawn.sweet.material = leans.fruit
	drawn.bugs.material = leans.fruit
	drawn.below.material = leans.shade
	drawn.before.material = leans.before


func _process(delta: float) -> void:
	var plants := scene_sim.plants
	if plants == null:
		if not _drawn.is_empty():
			_take_away(_drawn.keys())
		return
	if plants.changes != _changes:
		_changes = plants.changes
		_take_up(plants)
	if plants.all.is_empty():
		return
	_seconds += delta * driver.speed if driver.speed <= 1 else delta
	_clear_around_ant(delta)
	var wind := Vector2.from_angle(scene_sim.wind) * SWAYS * (1.0 + 1.5 * driver.world.weather().pours())
	for skin in _all_skins():
		skin.set_shader_parameter("seconds", _seconds)
		skin.set_shader_parameter("wind", wind)
	var is_leaned := leaning != null and leaning.leaned() > TURNS_AT
	if is_leaned != _was_leaning:
		_was_leaning = is_leaned
		_put_in_order(plants)
	var may_turn := TURN_AT_ONCE
	_look_for_bugs()
	var view := (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(BEYOND * tile_render_size)
	var year := driver.world.seasons().year if driver.world.seasons().is_on else 1.5
	for i in range(plants.all.size()):
		var plant := plants.all[i]
		var drawn := _drawn[plant.id]
		var at := plant.place * tile_render_size
		drawn.visible = view.has_point(get_global_transform() * at) and at.y >= _between.x and at.y <= _between.y
		drawn.below.visible = drawn.visible
		drawn.before.visible = drawn.visible
		drawn.modulate.a = 1.0 if leaning == null else _shows_through(plant)
		# Not all of them on every frame. One that has just come into the picture must be right at once.
		if drawn.visible and (drawn.look.is_empty() or i % 6 == _next):
			_look_at(drawn, year, plants)
		if not drawn.visible:
			continue
		if drawn.herd != null:
			drawn.herd.go_on(delta * minf(driver.speed, 1.0))
			drawn.bugs.queue_redraw()
		var climber := _climber_on(plant) if leaning != null else null
		if climber != null:
			_lean_for(drawn, climber)
		elif drawn.is_leaned != is_leaned and may_turn > 0:
			may_turn -= 1
			drawn.is_leaned = is_leaned
			drawn.leaned_for = []
			if is_leaned:
				drawn.lean()
			_draw_again(drawn)
	_next = (_next + 1) % 6
	_lean_over(delta)
	var slicer := driver.world.find_ant(driver.world.possessed_id)
	var is_slicing := slicer != null and slicer.is_slicing
	if is_slicing or _has_slit:
		_has_slit = is_slicing
		if is_slicing and _drawn.has(slicer.plant_id):
			# The shader goes by where a plant stands (plant.gdshader).
			slit.transform = _drawn[slicer.plant_id].transform
		slit.queue_redraw()


# On which plants there are aphids now, or somebody who eats them.
func _look_for_bugs() -> void:
	if scene_sim.herds.is_empty() and scene_sim.hunters.is_empty() and _with_bugs.is_empty():
		return
	var there: Dictionary[int, bool] = {}
	for herd in scene_sim.herds:
		there[herd.plant_id] = true
	for hunter in scene_sim.hunters:
		there[hunter.plant_id] = true
	for id: int in _with_bugs:
		if not there.has(id) and _drawn.has(id):
			_drawn[id].herd = null
			_drawn[id].bugs.queue_redraw()
	for id: int in there:
		if _drawn.has(id) and _drawn[id].herd == null:
			_drawn[id].herd = HerdShape.new()
			_drawn[id].herd.ticked(_hunters_on(id))
	_with_bugs = there


func _hunters_on(plant_id: int) -> Array[Aphids.Hunter]:
	return scene_sim.hunters.filter(func(hunter: Aphids.Hunter) -> bool: return hunter.plant_id == plant_id)


func _draw_bugs(drawn: Drawn) -> void:
	if drawn.herd == null:
		return
	var herd := Aphids.herd_on(drawn.plant.id, scene_sim)
	var limbs := drawn.shape.limbs
	var limb := limbs.find(herd.limb) if herd != null else null
	var ids := PackedInt32Array()
	var hinged := drawn.shape.hinged
	if hinged >= 0 and limb != null:
		var tipped: Vector4 = drawn.plant.tipped.get(hinged, Vector4.ZERO)
		for one in limbs.beyond(hinged, tipped.x):
			ids.append(one.id)
	var is_upper := func(place: Vector3) -> bool: return not ids.is_empty() and herd.limb in ids and (herd.limb != hinged or place.z > drawn.shape.hinge.z * drawn.size)
	drawn.herd.draw_on(drawn.bugs.get_canvas_item(), herd, _hunters_on(drawn.plant.id), limb, drawn.size, tile_render_size, not drawn.is_leaned, driver.blend(), is_upper)


# An ant has tapped one of the aphids where it is.
func tap(ant: Ant) -> void:
	var drawn: Drawn = _drawn.get(ant.plant_id)
	var herd := Aphids.herd_on(ant.plant_id, scene_sim)
	var limb := drawn.shape.limbs.find(herd.limb) if drawn != null and herd != null else null
	if limb != null and drawn.herd != null:
		drawn.herd.tap(ant.perch + ant.perch_ahead * ant_length * 0.6, herd, limb, drawn.size)


# How far the player's ant has got through a leaf: from where its hind feet are round to where its jaws are now.
func _draw_slit() -> void:
	var ant := driver.world.find_ant(driver.world.possessed_id)
	if ant == null or not ant.is_slicing or not _drawn.has(ant.plant_id):
		return
	var drawn := _drawn[ant.plant_id]
	var found := drawn.shape.pieces.filter(func(one: PlantShape.Piece) -> bool: return one.limb == ant.limb)
	var limb := driver.world.climbing().limbs_of(drawn.plant, driver.world).find(ant.limb)
	if found.is_empty() or limb == null:
		return
	var piece: PlantShape.Piece = found[0]
	var aspect := piece.half.y / maxf(piece.half.x, 0.001)
	var from := limb.blade_from()
	var at := (ant.slice_at - from) / (1.0 - from)
	var gone := clampf(ant.sliced / Cutting.HALF_ROUND, 0.0, 1.0)
	# From back along the leaf to ahead, or the other way round.
	var begins := 0.0 if ant.slice_way > 0.0 else 1.0 - gone
	var ends := gone if ant.slice_way > 0.0 else 1.0
	var strips: Array[PackedVector2Array] = []
	if ant.slice_side != 0:
		var species := drawn.plant.species
		var moon := Vector3(at, ant.slice_side, driver.world.cutting().moon_size(species, at, limb.length() * (1.0 - from) * drawn.plant.grown))
		var edge := Limbs.edge_of_leaf(species, at)
		strips = [CutShapes.along_arc(moon, aspect, edge, 1.0 - SLIT_EDGE, 1.0 + SLIT_EDGE, begins, ends), CutShapes.along_arc(moon, aspect, edge, 1.0 - SLIT, 1.0 + SLIT, begins, ends)]
	else:
		var long := 0.03 / maxf(piece.half.x, 0.05)
		strips = [CutShapes.across(at + long, long * 2.0, begins, ends), CutShapes.across(at + long * 0.4, long * 0.8, begins, ends)]
	drawn.add_strips(piece, strips, [piece.tint.lerp(FRESH_EDGE, 0.7), THROUGH_SLIT], slit.get_canvas_item())


# Around the player's ant one sees through the leaves, but only if it is here.
func _clear_around_ant(delta: float) -> void:
	var ant := driver.world.find_ant(driver.world.possessed_id)
	var is_here := ant != null and ant.scene_id == scene_sim.id and not driver.input.is_away
	if leaning != null and ant != null:
		# Only the leaves before it, and it is seen as high up as it is.
		var pose := driver.drawn_pose(ant)
		var befores: Array[ShaderMaterial] = [_before]
		for leans: Leans in _leaning.values():
			befores.append(leans.before)
		for skin in befores:
			skin.set_shader_parameter("clear_share", CLEARS_UP)
			skin.set_shader_parameter("clear_px", CLEAR_UP * tile_render_size)
			skin.set_shader_parameter("clear_at", leaning.seen(leaning.in_space(scene_sim.id, pose.position, pose.high)) * tile_render_size)
		is_here = false
	_clear = move_toward(_clear, 1.0 if is_here else 0.0, delta / CLEARS_IN)
	var over: Array[ShaderMaterial] = [_leaves, _fruit]
	for leans: Leans in _leaning.values():
		over.append_array([leans.leaves, leans.fruit])
	for skin in over:
		skin.set_shader_parameter("clear_share", _clear)
		if is_here:
			skin.set_shader_parameter("clear_at", get_global_transform() * (driver.drawn_pose(ant).position * tile_render_size))
			skin.set_shader_parameter("clear_px", CLEAR * tile_render_size)


# Draws one again if it has changed enough for anybody to see.
func _look_at(drawn: Drawn, year: float, plants: Plants) -> void:
	var plant := drawn.plant
	var look := [ceili(plant.grown * STEPS), roundi(year * YEAR_STEPS), plant.seeds, roundi(plant.leaves * 12.0), roundi(plant.limpness() * 8.0), plants.widest]
	for ripe in plant.nectar:
		look.append(ceili(ripe * PlantShape.NECTAR_STEPS))
	if plant.cuts > 0:
		look.append_array([plant.cut.hash(), plant.bites.hash(), plant.tipped.keys()])
		for limb: int in plant.notches:
			look.append_array([limb, ceili(plant.notches[limb].y * NOTCH_STEPS)])
	if look != drawn.look:
		drawn.look = look
		drawn.size = maxf(ceilf(plant.grown * STEPS) / STEPS, 0.02)
		drawn.shape.build(plant, year, plants.widest / 2.0)
		drawn.put_together()
		_dress(drawn)
		ground.queue_redraw()
		if drawn.is_leaned:
			drawn.lean()
			drawn.leaned_for = []
		_draw_again(drawn)
		drawn.fruit.queue_redraw()
		drawn.sweet.queue_redraw()
		drawn.below.queue_redraw()
	var scaled := plant.grown / drawn.size
	drawn.scale = Vector2.ONE * scaled
	drawn.below.scale = drawn.scale
	drawn.before.scale = drawn.scale


func _draw_again(drawn: Drawn) -> void:
	drawn.queue_redraw()
	drawn.before.queue_redraw()
	drawn.sweet.queue_redraw()


# The plant that the ant is on: the leaves that are nearer than that are drawn over it.
func _lean_for(drawn: Drawn, ant: Ant) -> void:
	var near := Leaning.nearness(ant.perch) if _was_leaning else ant.perch.z
	var now := [ant.limb, ant.limb_side, floori(near / NEARNESS_STEP), _was_leaning]
	if drawn.is_leaned and now == drawn.leaned_for:
		return
	drawn.is_leaned = true
	drawn.leaned_for = now
	drawn.lean(ant, not _was_leaning)
	_draw_again(drawn)


# The player's ant, if it is up on this one.
func _climber_on(plant: Plant) -> Ant:
	var ant := driver.world.find_ant(driver.world.possessed_id)
	return ant if ant != null and ant.plant_id == plant.id else null


# How much one sees of a plant while the view leans over: less of one that stands in front of the one that is climbed.
func _shows_through(plant: Plant) -> float:
	var nearer := plant.place.y - leaning.line_y
	if nearer < 0.3:
		return 1.0
	var in_way := plant.height() * cos(leaning.angle()) - nearer * sin(leaning.angle())
	return lerpf(1.0, FADES_TO, clampf(in_way / STANDS_IN_WAY, 0.0, 1.0) * leaning.leaned())


# Which plants there are now. The tallest are drawn last, over the others.
func _take_up(plants: Plants) -> void:
	var there := {}
	for plant in plants.all:
		there[plant.id] = true
		if not _drawn.has(plant.id):
			_drawn[plant.id] = _new_one(plant)
	_take_away(_drawn.keys().filter(func(id: int) -> bool: return not there.has(id)))
	_put_in_order(plants)
	ground.queue_redraw()


# From above the tallest are over the others, and when the view leans over those that stand further south.
func _put_in_order(plants: Plants) -> void:
	var order := plants.all.duplicate()
	if _was_leaning:
		order.sort_custom(func(a: Plant, b: Plant) -> bool: return a.place.y < b.place.y or (a.place.y == b.place.y and a.id < b.id))
	else:
		order.sort_custom(func(a: Plant, b: Plant) -> bool: return a.height() < b.height() or (a.height() == b.height() and a.id < b.id))
	for plant: Plant in order:
		if _drawn.has(plant.id):
			move_child(_drawn[plant.id], -1)


func _new_one(plant: Plant) -> Drawn:
	var drawn := Drawn.new()
	drawn.plant = plant
	drawn.tile = tile_render_size
	drawn.position = plant.place * tile_render_size
	drawn.material = _leaves
	drawn.fruit.material = _fruit
	drawn.fruit.draw.connect(drawn._draw_fruit)
	drawn.add_child(drawn.fruit)
	drawn.sweet.material = _fruit
	drawn.sweet.draw.connect(drawn._draw_sweet)
	drawn.add_child(drawn.sweet)
	drawn.bugs.material = _fruit
	drawn.bugs.draw.connect(_draw_bugs.bind(drawn))
	drawn.add_child(drawn.bugs)
	drawn.below.material = _shade
	drawn.below.position = drawn.position
	drawn.below.draw.connect(drawn._draw_below)
	drawn.before.material = _before
	drawn.before.position = drawn.position
	drawn.before.draw.connect(drawn._draw_before)
	front.add_child(drawn.before)
	ground.add_child(drawn.below)
	add_child(drawn)
	# From the side its leaves are seen much higher up than they lie here. Whether it is in the picture at all is up to _process.
	for part: Node2D in [drawn, drawn.fruit, drawn.sweet, drawn.bugs, drawn.before]:
		RenderingServer.canvas_item_set_custom_rect(part.get_canvas_item(), true, Rect2(-Vector2.ONE * REACHES * tile_render_size, Vector2.ONE * REACHES * 2.0 * tile_render_size))
	return drawn


func _take_away(ids: Array) -> void:
	for id: int in ids:
		_drawn[id].below.queue_free()
		_drawn[id].before.queue_free()
		_drawn[id].queue_free()
		_drawn.erase(id)
		_leaning.erase(id)


# Where each comes out of the ground: that is what ants walk around.
func _draw_stems() -> void:
	if scene_sim.plants == null:
		return
	for plant in scene_sim.plants.all:
		var stem := Plant.STEMS[plant.species] * plant.grown * tile_render_size
		if stem <= 0.0:
			continue
		var at := plant.place * tile_render_size
		var colour := PlantShape.WOOD if plant.species in [Plant.Species.HAZEL, Plant.Species.BLUEBERRY, Plant.Species.RASPBERRY] else PlantShape.GREEN[plant.species]
		ground.draw_circle(at, stem * 1.35, Color(0.0, 0.0, 0.0, 0.3), true, -1.0, true)
		ground.draw_circle(at, stem, colour.darkened(0.2), true, -1.0, true)
		if plant.cut.has(0) and leaning == null:
			# From above one sees where it has been cut through.
			ground.draw_circle(at, stem * 0.86, colour.lerp(FRESH_EDGE, 0.75), true, -1.0, true)
			ground.draw_circle(at, stem * 0.5, colour.lerp(FRESH_EDGE, 0.5), false, stem * 0.12, true)
			continue
		ground.draw_circle(at - Vector2(0.2, 0.25) * stem, stem * 0.55, colour.lightened(0.12), true, -1.0, true)
