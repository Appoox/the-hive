# game/surface_view/plant_renderer.gd
# Draws the plants on the surface (Plants, DESIGN.md §10.8, §11.3): their leaves over the ants, and their stems and shadows on the ground
# under them. Around the player's ant one sees through the leaves.
#
# While that climbs one the view leans over (Leaning). Then whatever is further away is drawn first, the leaves before the ant are drawn over
# it, and plants that stand in front of the one that it is on fade. Those beyond the horizon stand on that, and are lost in the haze.
class_name PlantRenderer
extends Node2D

const PLANT_SHADER := preload("res://game/surface_view/plant.gdshader")
# So that it does not have to be drawn again all the time a plant grows in so many steps. In between it is only made larger.
const STEPS := 20.0
const YEAR_STEPS := 16.0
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
# How the view leans over now, or null. Set by the view.
var leaning: Leaning

var _leaves := ShaderMaterial.new()
var _fruit := ShaderMaterial.new()
var _shade := ShaderMaterial.new()
var _before := ShaderMaterial.new()
# Whether they are drawn in the order for a view that leans over.
var _was_leaning := false
var _drawn: Dictionary[int, Drawn] = {}
var _changes := -1
var _between := Vector2(-1e9, 1e9)
var _seconds := 0.0
var _clear := 0.0
var _next := 0


# One plant, as it is drawn now.
class Drawn:
	extends Node2D

	var plant: Plant
	var tile: float
	var shape := PlantShape.new()
	var fruit := Node2D.new()
	var below := Node2D.new()
	# What it is drawn as, so that one can tell whether anything has changed, and how large it was for that.
	var look := []
	var size := 1.0
	# Its leaves as squares for the shader, each turned the way it lies. Its shadow is made of the same.
	var corners := PackedVector2Array()
	var colours := PackedColorArray()
	var places := PackedVector2Array()
	var order := PackedInt32Array()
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
		by_nearness.clear()
		var whole := PlantPictures.PICTURE.get_size()
		for piece in shape.pieces:
			var along := Vector2.from_angle(piece.turn) * piece.half.x
			var across := Vector2.from_angle(piece.turn + PI / 2.0) * piece.half.y
			var region := PlantPictures.region(piece.part, piece.number)
			var tint := piece.tint
			if PlantPictures.LEAVES_ARE_PAINTED and piece.part not in PlantPictures.BLOSSOMS:
				# It is as green as it is painted, and this only makes it younger, older or drier than that.
				tint = tint / PlantShape.GREEN[plant.species]
			var first := corners.size()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				corners.append((piece.place + along * corner.x + across * corner.y) * size * tile)
				places.append((region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5))) / whole)
				colours.append(Color(tint, (piece.high.x if corner.x < 0.0 else piece.high.y) * size / HIGHEST))
			order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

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
			var first := int(one.y) * 4
			var is_before := one.x * size > ant_is + BEFORE_ANT
			if ant != null:
				var piece := shape.pieces[int(one.y)]
				if piece.limb == ant.limb:
					is_before = hangs_below
				elif piece.half.x < UPRIGHT and not is_from_above:
					# Something that goes straight up is before the ant if it is so where the ant is.
					is_before = piece.place.y * size > ant.perch.y + BEFORE_ANT
			(leaned_before if is_before else leaned).append_array([first, first + 1, first + 2, first, first + 2, first + 3])

	func _draw_fruit() -> void:
		var whole := FoodPictures.PICTURE.get_size()
		var its_corners := PackedVector2Array()
		var its_colours := PackedColorArray()
		var its_places := PackedVector2Array()
		var its_order := PackedInt32Array()
		for one in shape.fruits:
			var region := FoodPictures.region(one.kind, one.number)
			var half := one.size * FoodPictures.LARGER[one.kind]
			var first := its_corners.size()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				# A seed is always as large as any other.
				var off := (corner * half).rotated(one.number * 1.7) * tile
				its_corners.append(one.place * size * tile + off)
				its_places.append((region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5))) / whole)
				its_colours.append(Color(off.y, 0.0, 0.0, one.high * size / HIGHEST))
			its_order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		if not its_order.is_empty():
			RenderingServer.canvas_item_add_triangle_array(fruit.get_canvas_item(), its_order, its_corners, its_colours, its_places, PackedInt32Array(), PackedFloat32Array(), FoodPictures.PICTURE.get_rid())


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	front.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_before.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	for skin: ShaderMaterial in [_leaves, _fruit, _shade, _before]:
		skin.shader = PLANT_SHADER
		skin.set_shader_parameter("tile_px", tile_render_size)
	_fruit.set_shader_parameter("is_fruit", true)
	_leaves.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	_shade.set_shader_parameter("is_shadow", true)
	ground.draw.connect(_draw_stems)


# How the view has tipped (Tipping.relief), and while it leans over what there is beyond the horizon (Leaning.distance).
func set_look(relief: Dictionary) -> void:
	for skin: ShaderMaterial in [_leaves, _fruit, _before, _shade]:
		if skin != _shade:
			skin.set_shader_parameter("slant", relief["slant"])
		skin.set_shader_parameter("horizon", relief.get("horizon", -1e9))
		skin.set_shader_parameter("haze_colour", relief.get("haze", Color(0.0, 0.0, 0.0, 0.0)))
		skin.set_shader_parameter("furthest", FURTHEST * tile_render_size)
	_fruit.set_shader_parameter("flatness", relief.get("flatness", 1.0))
	_between = Vector2(-1e9, relief["between"].y) if relief.has("horizon") else relief["between"]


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
	for skin: ShaderMaterial in [_leaves, _fruit, _shade, _before]:
		skin.set_shader_parameter("seconds", _seconds)
		skin.set_shader_parameter("wind", wind)
	var is_leaned := leaning != null and leaning.leaned() > TURNS_AT
	if is_leaned != _was_leaning:
		_was_leaning = is_leaned
		_put_in_order(plants)
	var may_turn := TURN_AT_ONCE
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


# Around the player's ant one sees through the leaves, but only if it is here.
func _clear_around_ant(delta: float) -> void:
	var ant := driver.world.find_ant(driver.world.possessed_id)
	var is_here := ant != null and ant.scene_id == scene_sim.id and not driver.input.is_away
	if leaning != null and ant != null:
		# Only the leaves before it, and it is seen as high up as it is.
		var pose := driver.drawn_pose(ant)
		_before.set_shader_parameter("clear_share", CLEARS_UP)
		_before.set_shader_parameter("clear_px", CLEAR_UP * tile_render_size)
		_before.set_shader_parameter("clear_at", leaning.seen(leaning.in_space(scene_sim.id, pose.position, pose.high)) * tile_render_size)
		is_here = false
	_clear = move_toward(_clear, 1.0 if is_here else 0.0, delta / CLEARS_IN)
	for skin: ShaderMaterial in [_leaves, _fruit]:
		skin.set_shader_parameter("clear_share", _clear)
		if is_here:
			skin.set_shader_parameter("clear_at", get_global_transform() * (driver.drawn_pose(ant).position * tile_render_size))
			skin.set_shader_parameter("clear_px", CLEAR * tile_render_size)


# Draws one again if it has changed enough for anybody to see.
func _look_at(drawn: Drawn, year: float, plants: Plants) -> void:
	var plant := drawn.plant
	var look := [ceili(plant.grown * STEPS), roundi(year * YEAR_STEPS), plant.seeds, roundi(plant.leaves * 12.0), roundi(plant.withered * 8.0), plants.widest]
	if look != drawn.look:
		drawn.look = look
		drawn.size = maxf(ceilf(plant.grown * STEPS) / STEPS, 0.02)
		drawn.shape.build(plant, year, plants.widest / 2.0)
		drawn.put_together()
		if drawn.is_leaned:
			drawn.lean()
			drawn.leaned_for = []
		_draw_again(drawn)
		drawn.fruit.queue_redraw()
		drawn.below.queue_redraw()
	var scaled := plant.grown / drawn.size
	drawn.scale = Vector2.ONE * scaled
	drawn.below.scale = drawn.scale
	drawn.before.scale = drawn.scale


func _draw_again(drawn: Drawn) -> void:
	drawn.queue_redraw()
	drawn.before.queue_redraw()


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
	for part: Node2D in [drawn, drawn.fruit, drawn.before]:
		RenderingServer.canvas_item_set_custom_rect(part.get_canvas_item(), true, Rect2(-Vector2.ONE * REACHES * tile_render_size, Vector2.ONE * REACHES * 2.0 * tile_render_size))
	return drawn


func _take_away(ids: Array) -> void:
	for id: int in ids:
		_drawn[id].below.queue_free()
		_drawn[id].before.queue_free()
		_drawn[id].queue_free()
		_drawn.erase(id)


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
		ground.draw_circle(at - Vector2(0.2, 0.25) * stem, stem * 0.55, colour.lightened(0.12), true, -1.0, true)
