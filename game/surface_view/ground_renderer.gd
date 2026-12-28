# game/surface_view/ground_renderer.gd
# Draws the surface's ground, seen from above, and the entrances in it (DESIGN.md
# §10.1, §10.3, §11.3), using game/surface_view/ground.gdshader.
class_name GroundRenderer
extends Node2D

const GROUND_SHADER := preload("res://game/surface_view/ground.gdshader")
# The shader has room for this many entrances. Any more would still be there, unseen.
const MOST_ENTRANCES := 16
# When something breaks through: from how many places around it earth is thrown, and how far, in tiles.
const BURSTS := 7
const BURST_REACH := 1.3
const MOST_PUDDLES := 16
# How many clods a load falls to for every tile that it spreads.
const CLODS := 26.0

# Set by the owning view before this enters the tree.
var scene_sim: SurfaceSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The area to paint, in this node's local pixels. The owning view makes it larger
# than the map, so that there is ground beyond the map's edges too.
var cover_rect := Rect2()
var load_colour := Color.WHITE

var _material := ShaderMaterial.new()
# The entrances as they are drawn now, as the shader takes them.
var _drawn: Array[Vector3] = []
var _full := PackedFloat32Array()
# The heights of the earth, one texel for every cell of theirs. And whether some has been moved since
# they were taken.
var _earth: ImageTexture
var _has_earth_moved := true
# The grass on it, and for which of its changes that is. How full the puddles are drawn, and for how long.
var _grass: ImageTexture
var _grass_shows := -1
var _puddles_show := 0.0
# The same for the leaves.
var _leaves: ImageTexture
var _leaves_show := 0
# And how rich the ground is.
var _soil: ImageTexture
var _soil_shows := -1
var _puddle_seconds := 0.0
# The loads that are just being dropped.
var _loads := MovingEarth.new()
var _over := Node2D.new()


func _init() -> void:
	_material.shader = GROUND_SHADER
	material = _material


func _ready() -> void:
	_loads.falls = 0.0
	_loads.is_ground = func(_place: Vector2) -> bool: return false
	_loads.soil_colour = load_colour
	_over.draw.connect(func() -> void:
		_loads.draw(_over, tile_render_size, false)
		_loads.draw(_over, tile_render_size, true))
	add_child(_over)


# Rain has washed some of it off.
func earth_has_moved() -> void:
	_has_earth_moved = true


# Somebody has dropped a load here, in tiles, that spreads so far.
func show_drop(place: Vector2, reach: float) -> void:
	_has_earth_moved = true
	_loads.spill(place, reach, roundi(CLODS * reach))


# Something large breaks through the ground here (Raids): earth flies all around.
func show_burst(place: Vector2) -> void:
	_has_earth_moved = true
	for i in range(BURSTS):
		_loads.spill(place + Vector2.from_angle(i * TAU / BURSTS) * BURST_REACH * 0.5, BURST_REACH, roundi(CLODS))


func _process(delta: float) -> void:
	if not _loads.is_still():
		_loads.move(delta)
		_over.queue_redraw()
	_take_grass()
	_take_leaves()
	_take_soil()
	_take_puddles(delta)
	# An entrance may have been opened or dug wider.
	var now: Array[Vector3] = []
	var full := PackedFloat32Array()
	for entrance: Entrance in scene_sim.land.holes.slice(0, MOST_ENTRANCES):
		if not entrance.is_fallen_in:
			# One that is falling in gets narrower.
			now.append(Vector3(entrance.place.x, entrance.place.y, entrance.radius * (1.0 - 0.45 * snappedf(entrance.fallen, 0.05))) * tile_render_size)
			full.append(snappedf(entrance.filled, 0.02))
	if _has_earth_moved or now != _drawn:
		_take_heights()
	if full != _full:
		_full = full
		var all := full.duplicate()
		all.resize(MOST_ENTRANCES)
		_material.set_shader_parameter("filled_up", all)
	if now == _drawn:
		return
	_drawn = now
	_material.set_shader_parameter("entrance_count", _drawn.size())
	# The shader's list always has the same length.
	var filled := _drawn.duplicate()
	filled.resize(MOST_ENTRANCES)
	_material.set_shader_parameter("entrances", filled)


# How far grass has grown over the earth, and where that is clay, whenever either has changed.
func _take_grass() -> void:
	var earth := scene_sim.earth
	if earth.grass_changes == _grass_shows or earth.grass.is_empty():
		return
	_grass_shows = earth.grass_changes
	# The second channel is how much of what lies on top is clay.
	var shares := PackedByteArray()
	shares.resize(earth.grass.size() * 2)
	for i in range(earth.grass.size()):
		shares[i * 2] = roundi(clampf(earth.grass[i], 0.0, 1.0) * 255.0)
		shares[i * 2 + 1] = roundi(clampf(earth.clay[i], 0.0, 1.0) * 255.0) if i < earth.clay.size() else 0
	var image := Image.create_from_data(int(scene_sim.size.x), int(scene_sim.size.y), false, Image.FORMAT_RG8, shares)
	if _grass == null:
		_grass = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("grass", _grass)
	else:
		_grass.update(image)


# How many leaves lie on every tile.
func _take_soil() -> void:
	if scene_sim.plants == null:
		if _soil != null:
			_soil = null
			_soil_shows = -1
			_material.set_shader_parameter("has_richness", false)
		return
	var soil := scene_sim.plants.soil
	if soil.changes == _soil_shows:
		return
	_soil_shows = soil.changes
	var image := Image.create_from_data(int(scene_sim.size.x), int(scene_sim.size.y), false, Image.FORMAT_RF, soil.richness.to_byte_array())
	image.convert(Image.FORMAT_R8)
	if _soil == null:
		_soil = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("richness", _soil)
		_material.set_shader_parameter("has_richness", true)
	else:
		_soil.update(image)


func _take_leaves() -> void:
	var litter := scene_sim.litter
	if litter == null or litter.leaf_changes == _leaves_show:
		return
	_leaves_show = litter.leaf_changes
	var image := Image.create_from_data(int(scene_sim.size.x), int(scene_sim.size.y), false, Image.FORMAT_RF, litter.leaves.to_byte_array())
	image.convert(Image.FORMAT_R8)
	if _leaves == null:
		_leaves = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("leaves", _leaves)
		_material.set_shader_parameter("has_leaves", true)
	else:
		_leaves.update(image)


# Where somebody has dug in the snow, from Snow.pits.
func take_pits(pits: PackedVector3Array) -> void:
	var shown := PackedVector3Array()
	for pit in pits.slice(0, Snow.MOST_PITS):
		shown.append(pit * tile_render_size)
	_material.set_shader_parameter("pit_count", shown.size())
	shown.resize(Snow.MOST_PITS)
	_material.set_shader_parameter("pits", shown)


# How large the puddles are now.
func _take_puddles(delta: float) -> void:
	if scene_sim.puddle_level > 0.05:
		_puddle_seconds += delta
	if scene_sim.puddle_level == _puddles_show and scene_sim.puddle_level <= 0.05:
		return
	_puddles_show = scene_sim.puddle_level
	var shown: Array[Vector4] = []
	for i in range(mini(scene_sim.puddles.size(), MOST_PUDDLES)):
		var puddle := scene_sim.puddles[i]
		if scene_sim.puddle_reach(puddle.z) > 0.0:
			shown.append(Vector4(puddle.x, puddle.y, scene_sim.puddle_reach(puddle.z), 0.0) * tile_render_size + Vector4(0.0, 0.0, 0.0, i * 7.3))
	_material.set_shader_parameter("puddle_count", shown.size())
	shown.resize(MOST_PUDDLES)
	_material.set_shader_parameter("puddles", shown)
	_material.set_shader_parameter("puddle_seconds", _puddle_seconds)
	_material.set_shader_parameter("frozen", 1.0 if scene_sim.is_winter else 0.0)


func _take_heights() -> void:
	_has_earth_moved = false
	var earth := scene_sim.earth
	var image := Image.create_from_data(earth.width, earth.height, false, Image.FORMAT_RF, earth.heights.to_byte_array())
	image.convert(Image.FORMAT_RH)  # Not every phone can blend between texels of whole floats.
	if _earth == null:
		_earth = ImageTexture.create_from_image(image)
		_material.set_shader_parameter("earth", _earth)
		_material.set_shader_parameter("ground_size_px", pixel_size())
		_material.set_shader_parameter("tile_px", tile_render_size)
	else:
		_earth.update(image)


# The map's size in pixels, so the owning view can place it.
func pixel_size() -> Vector2:
	return scene_sim.size * tile_render_size


# Colours and look values for the shader, keyed by uniform name.
func set_look(look: Dictionary) -> void:
	for uniform_name in look:
		_material.set_shader_parameter(uniform_name, look[uniform_name])


# One quad over the whole cover rect; the shader does the drawing.
func _draw() -> void:
	draw_rect(cover_rect, Color.WHITE)
