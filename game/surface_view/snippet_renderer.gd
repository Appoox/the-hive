# game/surface_view/snippet_renderer.gd
# Draws the pieces of plants that have been cut off (Cutting, DESIGN.md §10.11): those that lie on the surface, and those that are still on
# their way down there, turning like any leaf that falls.
class_name SnippetRenderer
extends Node2D

# How fast a leaf comes down, in tiles a second, how far it swings to and fro on the way, in tiles, and how often it does in a second.
const FALLS := 3.4
const SWINGS := 0.35
const SWINGS_PER_SECOND := 1.5
const TURNS := 1.1
# How high one that lies is above its shadow, in tiles.
const LIES_HIGH := 0.1


# One that is on its way down: from how high, in tiles, and for how long it has been, in seconds.
class Falling:
	var snippet: Cutting.Snippet
	var high := 0.0
	var since := 0.0

	func above() -> float:
		return maxf(high - FALLS * since, 0.0)


# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
# Those that are in the air. The view puts this over the plants.
var air := Node2D.new()

var _lying := Node2D.new()
var _falling: Array[Falling] = []
var _shows := -1
var _until_look := 0.0


func _ready() -> void:
	for node: Node2D in [self, _lying, air]:
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		node.material = skin(tile_render_size)
	(material as ShaderMaterial).set_shader_parameter("is_shadow", true)
	add_child(_lying)
	_lying.draw.connect(_draw_lying)
	air.draw.connect(_draw_air)
	RenderingServer.canvas_item_set_custom_rect(air.get_canvas_item(), true, PlantRenderer.EVERYWHERE)


# What pieces of plants are drawn with, wherever that is.
static func skin(tile_px: float) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = PlantRenderer.PLANT_SHADER
	made.set_shader_parameter("tile_px", tile_px)
	made.set_shader_parameter("leaves_are_painted", PlantPictures.LEAVES_ARE_PAINTED)
	return made


# How the view has tipped (Tipping.relief).
func set_look(relief: Dictionary) -> void:
	for node: Node2D in [_lying, air]:
		(node.material as ShaderMaterial).set_shader_parameter("slant", relief["slant"])


# The piece that lies here has only just come off, so many tiles up.
func show_fall(place: Vector2, high: float) -> void:
	if driver.speed > WorldDriver.FASTEST_BLENDED:
		return
	for i in range(scene_sim.snippets.size() - 1, -1, -1):
		if scene_sim.snippets[i].place == place:
			var one := Falling.new()
			one.snippet = scene_sim.snippets[i]
			one.high = high
			_falling.append(one)
			_shows = -1
			return


func _process(delta: float) -> void:
	_until_look -= delta
	if not _falling.is_empty():
		for one in _falling:
			one.since += delta * driver.speed
		var before := _falling.size()
		_falling = _falling.filter(func(one: Falling) -> bool: return one.above() > 0.0 and one.snippet in scene_sim.snippets)
		if _falling.size() != before:
			_shows = -1
		air.queue_redraw()
	# They wilt slowly, so now and then is enough.
	if scene_sim.snippet_changes != _shows or (_until_look <= 0.0 and not scene_sim.snippets.is_empty()):
		_shows = scene_sim.snippet_changes
		_until_look = 4.0
		queue_redraw()
		_lying.queue_redraw()


func _wilted(snippet: Cutting.Snippet) -> float:
	return snippet.age / driver.world.cutting().wilts_in


# How much of one that is dry by now, or that snow covers, is still to be seen, from 0 to 1.
func _shown(snippet: Cutting.Snippet) -> float:
	return (1.0 - smoothstep(1.7, 2.0, _wilted(snippet))) * (1.0 - smoothstep(0.15, 0.8, driver.world.seasons().snow))


func _draw() -> void:
	_add(get_canvas_item(), LIES_HIGH)


func _draw_lying() -> void:
	_add(_lying.get_canvas_item(), 0.0)


func _add(item: RID, high: float) -> void:
	var corners := PackedVector2Array()
	var places := PackedVector2Array()
	var colours := PackedColorArray()
	for snippet in scene_sim.snippets:
		if _shown(snippet) > 0.02 and not _falling.any(func(one: Falling) -> bool: return one.snippet == snippet):
			var there := Transform2D(snippet.bearing, Vector2.ONE * _shown(snippet), 0.0, snippet.place)
			add_piece(SnippetShape.of(snippet, _wilted(snippet)), there, tile_render_size, high, corners, places, colours)
	put(item, corners, places, colours)


func _draw_air() -> void:
	var corners := PackedVector2Array()
	var places := PackedVector2Array()
	var colours := PackedColorArray()
	for one in _falling:
		var phase := one.since * SWINGS_PER_SECOND * TAU
		var near := minf(one.above(), 1.0)
		var there := Transform2D(one.snippet.bearing + TURNS * sin(phase * 0.6) * near, Vector2(1.0, 0.45 + 0.55 * absf(cos(phase))).lerp(Vector2.ONE, 1.0 - near), 0.0,
			one.snippet.place + Vector2(sin(phase) * SWINGS * near, 0.0))
		add_piece(SnippetShape.of(one.snippet), there, tile_render_size, one.above(), corners, places, colours)
	put(air.get_canvas_item(), corners, places, colours)


# Adds one to these lists: where it is, in tiles, and how high above the ground.
static func add_piece(shape: SnippetShape, there: Transform2D, tile_px: float, high: float, corners: PackedVector2Array, places: PackedVector2Array, colours: PackedColorArray) -> void:
	for i in range(shape.corners.size()):
		corners.append(there * shape.corners[i] * tile_px)
		colours.append(Color(shape.colours[i], high / PlantRenderer.HIGHEST))
	places.append_array(shape.places)


static func put(item: RID, corners: PackedVector2Array, places: PackedVector2Array, colours: PackedColorArray) -> void:
	if not corners.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item, PackedInt32Array(range(corners.size())), corners, colours, places, PackedInt32Array(), PackedFloat32Array(), PlantPictures.PICTURE.get_rid())
