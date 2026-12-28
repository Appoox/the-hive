# game/thief_renderer.gd
# Draws the thief ants (DESIGN.md §9.1): their gallery through the ground, as far as they have dug
# it, and the tiny ants themselves, seen from the side as all ants in the nest are.
class_name ThiefRenderer
extends Node2D

# How wide the gallery is, and the dark edge round it, in tiles. Ahead of where they dig a few lumps
# of earth come loose, so large and so far around, in tiles.
const GALLERY_WIDTH := 0.27
const EDGE_WIDTH := 0.05
const LUMPS := 4
const LUMP_RADIUS := 0.055
const LUMPS_AROUND := 0.22
# How long one of them is, as a share of one of your ants.
const SMALLER := 0.42

# Set by the owning view before this enters the tree.
var driver: WorldDriver
# The colony whose scene it is: not the player's own in the nest of the rivals.
var world: World
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# How long one of your ants is, in tiles.
var ant_length := 0.0
var colour := Color.WHITE
var gallery_colour := Color.WHITE
var edge_colour := Color.BLACK
var soil_colour := Color.WHITE

# Where each of them was before the last tick, in tiles, and how far it has walked. By the thief.
var _before: Dictionary[Thieves.Thief, Vector2] = {}
var _now: Dictionary[Thieves.Thief, Vector2] = {}
var _walked: Dictionary[Thieves.Thief, float] = {}
var _shape := AntShape.new()
var _brood := BroodPictures.new()
var _seconds := 0.0
var _was_there := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	driver.ticked.connect(_look)


func _look() -> void:
	_before = _now
	_now = {}
	for thief in world.thieves().thieves:
		if thief.comes_in > 0.0:
			continue
		_now[thief] = thief.body.position
		_walked[thief] = _walked.get(thief, 0.0) + thief.body.position.distance_to(_before.get(thief, thief.body.position))
	for thief: Thieves.Thief in _walked.keys():
		if not _now.has(thief):
			_walked.erase(thief)


func _process(delta: float) -> void:
	_seconds += delta * minf(driver.speed, 1.0)
	var is_there := not world.thieves().gallery.is_empty()
	if is_there or _was_there:
		queue_redraw()
	_was_there = is_there


func _draw() -> void:
	var thieves := world.thieves()
	if thieves.gallery.is_empty():
		return
	_draw_gallery(thieves)
	var zoom := get_canvas_transform().get_scale().x
	_shape.length_tiles = ant_length * SMALLER
	_shape.length_px = ant_length * SMALLER * tile_render_size * zoom
	if _shape.length_px <= 0.0:
		return
	_shape.begin_frame()
	for thief: Thieves.Thief in _now:
		var place: Vector2 = _before.get(thief, _now[thief]).lerp(_now[thief], driver.blend())
		var normal := thief.body.display_normal
		draw_set_transform(place * tile_render_size, normal.angle() + PI / 2.0, Vector2.ONE / zoom)
		var frame := floori(fposmod(_walked.get(thief, 0.0) / (AntShape.CYCLE * SMALLER), 1.0) * AntShape.frames_in(AntShape.Pose.WALK))
		var look := AntShape.look(false, false, AntShape.Pose.WALK, frame, thief.body.heading if thief.body.heading <= PI else TAU - thief.body.heading)
		draw_mesh(_shape.mesh(look), null, Transform2D.IDENTITY, colour)
		if thief.larva != null and thief.is_leaving:
			var held := _shape.held_at(look)
			var its := BroodPictures.Look.of(thief.larva, world.colony, world.rearing().share_of(thief.larva))
			var half := its.half * tile_render_size * zoom
			_brood.add(its, held, Vector2(-half if held.x < 0.0 else half, 0.0), Vector2(0.0, half), 0.0, 0.0, false)
			_brood.put(self)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# As far as it has been dug.
func _draw_gallery(thieves: Thieves) -> void:
	var line := PackedVector2Array([thieves.gallery[0] * tile_render_size])
	var left := thieves.dug
	var end := thieves.gallery[0]
	for i in range(1, thieves.gallery.size()):
		var length := thieves.gallery[i].distance_to(thieves.gallery[i - 1])
		end = thieves.gallery[i - 1].lerp(thieves.gallery[i], minf(left / maxf(length, 0.001), 1.0)) if not thieves.is_open else thieves.gallery[i]
		line.append(end * tile_render_size)
		left -= length
		if left <= 0.0 and not thieves.is_open:
			break
	if line[0].distance_to(line[-1]) < 1.0:
		return
	draw_polyline(line, edge_colour, (GALLERY_WIDTH + EDGE_WIDTH * 2.0) * tile_render_size, true)
	draw_circle(end * tile_render_size, (GALLERY_WIDTH / 2.0 + EDGE_WIDTH) * tile_render_size, edge_colour, true, -1.0, true)
	draw_polyline(line, gallery_colour, GALLERY_WIDTH * tile_render_size, true)
	draw_circle(end * tile_render_size, GALLERY_WIDTH / 2.0 * tile_render_size, gallery_colour, true, -1.0, true)
	if thieves.is_open:
		return
	for i in range(LUMPS):
		var share := fposmod(_seconds * 1.3 + i / float(LUMPS), 1.0)
		var way := Vector2.from_angle(i * 2.4 + floorf(_seconds * 1.3 + i / float(LUMPS)) * 1.9)
		draw_circle((end + way * LUMPS_AROUND * share) * tile_render_size, LUMP_RADIUS * tile_render_size, Color(soil_colour, 1.0 - share), true, -1.0, true)
