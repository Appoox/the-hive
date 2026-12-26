# game/surface_view/fall_renderer.gd
# Seeds, nuts and berries on their way down from a plant (Climbing, DESIGN.md §10.10): ripe ones that fall by themselves, and those that an ant
# up there lets go of. The sim has them on the ground at once, so BroodRenderer leaves out whatever is still in the air.
class_name FallRenderer
extends Node2D

# How fast they fall, in tiles per second squared.
const FALLS := 26.0
# From above something looks so much larger for every tile that it is higher up, as a share.
const NEARER := 0.13
# How dark their shadow on the ground is right before they are there.
const SHADOW := 0.32


# One of them: where it is going to lie, in tiles, from how high up it comes, and for how long it has been falling, in seconds.
class Fall:
	var place: Vector2
	var high: float
	var kind: int
	var since := 0.0

	func _init(there: Vector2, from: float, of: int) -> void:
		place = there
		high = from
		kind = of

	# How far above the ground it still is, in tiles.
	func above() -> float:
		return high - FALLS * since * since / 2.0


# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
# How the view leans over now, or null. Set by the view.
var leaning: Leaning

var _falls: Array[Fall] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# The crumb that lies here has only just come loose, so many tiles up.
func show_fall(place: Vector2, high: float) -> void:
	var index := scene_sim.loose_crumbs.rfind(place)
	if index >= 0 and driver.speed <= WorldDriver.FASTEST_BLENDED:
		_falls.append(Fall.new(place, high, scene_sim.loose_kinds[index] if index < scene_sim.loose_kinds.size() else 0))
		queue_redraw()


func is_falling(crumb: Vector2) -> bool:
	return _falls.any(func(fall: Fall) -> bool: return fall.place == crumb)


func _process(delta: float) -> void:
	if _falls.is_empty():
		return
	for fall in _falls:
		fall.since += delta * driver.speed
	_falls = _falls.filter(func(fall: Fall) -> bool: return fall.above() > 0.0)
	queue_redraw()


func _draw() -> void:
	for fall in _falls:
		var above := fall.above()
		var radius := BroodRenderer.CRUMB_RADIUS * tile_render_size
		var at := fall.place
		if leaning != null:
			at.y -= above * cos(leaning.angle()) / leaning.squash(scene_sim.id)
		FoodPictures.draw(self, fall.kind, hash(fall.place), fall.place * tile_render_size, radius, Color(0.0, 0.0, 0.0, SHADOW * clampf(1.0 - above / 5.0, 0.2, 1.0)))
		FoodPictures.draw(self, fall.kind, hash(fall.place), at * tile_render_size, radius * (1.0 + NEARER * above * (1.0 if leaning == null else 0.0)))
