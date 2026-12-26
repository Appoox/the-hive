# game/surface_view/plant_renderer.gd
# Draws the plants on the surface (Plants, DESIGN.md §10.8, §11.3): their leaves over the ants, and their stems and shadows on the ground
# under them. Around the player's ant one sees through the leaves.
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
# How far the wind moves a leaf that is a tile high, in tiles.
const SWAYS := 0.014
# The most that a leaf can be up, as the shader has it, in tiles.
const HIGHEST := 6.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var ant_length := 0.75
# What lies under the ants. The view puts it there.
var ground := Node2D.new()

var _leaves := ShaderMaterial.new()
var _fruit := ShaderMaterial.new()
var _shade := ShaderMaterial.new()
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

	func _draw() -> void:
		_draw_leaves(self)

	func _draw_below() -> void:
		_draw_leaves(below)

	func _draw_leaves(on: Node2D) -> void:
		if not order.is_empty():
			RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), order, corners, colours, places, PackedInt32Array(), PackedFloat32Array(), PlantPictures.PICTURE.get_rid())

	func put_together() -> void:
		corners.clear()
		colours.clear()
		places.clear()
		order.clear()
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
				its_corners.append((one.place * size + (corner * half).rotated(one.number * 1.7)) * tile)
				its_places.append((region.position + region.size * (corner * 0.5 + Vector2(0.5, 0.5))) / whole)
				its_colours.append(Color(one.tint, one.high * size / HIGHEST))
			its_order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		if not its_order.is_empty():
			RenderingServer.canvas_item_add_triangle_array(fruit.get_canvas_item(), its_order, its_corners, its_colours, its_places, PackedInt32Array(), PackedFloat32Array(), FoodPictures.PICTURE.get_rid())


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for skin: ShaderMaterial in [_leaves, _fruit, _shade]:
		skin.shader = PLANT_SHADER
		skin.set_shader_parameter("tile_px", tile_render_size)
	_fruit.set_shader_parameter("is_fruit", true)
	_leaves.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	_shade.set_shader_parameter("is_shadow", true)
	ground.draw.connect(_draw_stems)


# How the view has tipped (Tipping.relief).
func set_look(relief: Dictionary) -> void:
	for skin: ShaderMaterial in [_leaves, _fruit]:
		skin.set_shader_parameter("slant", relief["slant"])
	_between = relief["between"]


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
	for skin: ShaderMaterial in [_leaves, _fruit, _shade]:
		skin.set_shader_parameter("seconds", _seconds)
		skin.set_shader_parameter("wind", wind)
	var view := (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(BEYOND * tile_render_size)
	var year := driver.world.seasons().year if driver.world.seasons().is_on else 1.5
	for i in range(plants.all.size()):
		var plant := plants.all[i]
		var drawn := _drawn[plant.id]
		var at := plant.place * tile_render_size
		drawn.visible = view.has_point(get_global_transform() * at) and at.y >= _between.x and at.y <= _between.y
		drawn.below.visible = drawn.visible
		# Not all of them on every frame. One that has just come into the picture must be right at once.
		if drawn.visible and (drawn.look.is_empty() or i % 6 == _next):
			_look_at(drawn, year, plants)
	_next = (_next + 1) % 6


# Around the player's ant one sees through the leaves, but only if it is here.
func _clear_around_ant(delta: float) -> void:
	var ant := driver.world.find_ant(driver.world.possessed_id)
	var is_here := ant != null and ant.scene_id == scene_sim.id and not driver.input.is_away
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
		drawn.queue_redraw()
		drawn.fruit.queue_redraw()
		drawn.below.queue_redraw()
	var scaled := plant.grown / drawn.size
	drawn.scale = Vector2.ONE * scaled
	drawn.below.scale = drawn.scale


# Which plants there are now. The tallest are drawn last, over the others.
func _take_up(plants: Plants) -> void:
	var there := {}
	for plant in plants.all:
		there[plant.id] = true
		if not _drawn.has(plant.id):
			_drawn[plant.id] = _new_one(plant)
	_take_away(_drawn.keys().filter(func(id: int) -> bool: return not there.has(id)))
	var order := plants.all.duplicate()
	order.sort_custom(func(a: Plant, b: Plant) -> bool: return a.height() < b.height() or (a.height() == b.height() and a.id < b.id))
	for plant: Plant in order:
		move_child(_drawn[plant.id], -1)
	ground.queue_redraw()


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
	ground.add_child(drawn.below)
	add_child(drawn)
	return drawn


func _take_away(ids: Array) -> void:
	for id: int in ids:
		_drawn[id].below.queue_free()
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
