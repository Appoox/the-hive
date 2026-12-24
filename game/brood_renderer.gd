# game/brood_renderer.gd
# Draws what lies about in one scene, in the nest or outside (DESIGN.md §8.2, §15.4): the
# larvae, in their beds or wherever somebody has put them down, and single crumbs that were
# dropped on the way. One that an ant carries is drawn with the ant (AntRenderer).
class_name BroodRenderer
extends Node2D

# Half a larva's length in tiles, when it has just been laid and when it is grown.
const SMALLEST := 0.17
const LARGEST := 0.4
# Its shape, as a share of that: how thick it is, how far it is bent like a comma, and how
# much thinner its head end is than the other.
const THICKNESS := 0.5
const BEND := 0.34
const TAPER := 0.45
# One that has just been laid is still as smooth as an egg. From this much of its growth on
# it is a larva with rings.
const EGG_UNTIL := 0.12
const RINGS := 4
const POINTS := 14
# How far it wriggles, as a share of its bend, and how often, in wriggles a second.
const WRIGGLE := 0.4
const WRIGGLES_PER_SECOND := 0.45
# A hungry larva gets paler and thinner (DESIGN.md §11.2): by up to this much when it starves.
const STARVED_THINNER := 0.45
const CRUMB_RADIUS := 0.105
const EDGE_SHADE := 0.32

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
var scene_sim: SceneSim
# The queen, in the nest: a larva that she lays comes out of her as she shows it.
var queen_renderer: QueenRenderer
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var crumb_colour := Color.WHITE
var larva_colour := Color.WHITE

var _seconds := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Larvae wriggle all the time, so they are drawn anew in every frame. There are never many.
func _process(delta: float) -> void:
	_seconds += delta * minf(driver.speed, 1.0)  # In a pause they hold still too.
	queue_redraw()


func _draw() -> void:
	for crumb in scene_sim.loose_crumbs:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect((crumb - _lift(CRUMB_RADIUS)) * tile_render_size, CRUMB_RADIUS * tile_render_size),
			false, crumb_colour)
	for larva in world.colony.larvae:
		if larva.scene_id == scene_sim.id and not larva.is_carried:
			var out := queen_renderer.birth_share(larva.id) if queen_renderer != null else 1.0
			if out > 0.0:
				_draw_larva(larva, out)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# How much higher the middle of something this thick is drawn than where it lies. In the nest
# that is on the ground, seen from the side.
func _lift(half_height: float) -> Vector2:
	return Vector2(0.0, half_height) if scene_sim.id == SceneSim.SceneId.NEST else Vector2.ZERO


# `out` is how much of it is out of the queen, from 0 to 1: she is drawn over it.
func _draw_larva(larva: Colony.Larva, out: float) -> void:
	var growth := world.colony.growth_share(larva)
	var hunger := world.colony.hunger_share(larva)
	var length := lerpf(SMALLEST, LARGEST, growth)
	var thick := THICKNESS * (1.0 - STARVED_THINNER * hunger)
	# Each has a rhythm of its own, and starving ones lie still.
	var wriggle := sin((_seconds * WRIGGLES_PER_SECOND + larva.id * 0.37) * TAU) * WRIGGLE * (1.0 - hunger)
	var bend := 0.0 if growth < EGG_UNTIL else BEND * (1.0 + wriggle)
	var place := larva.place - _lift(length * thick * 0.95)
	if out < 1.0:
		place = queen_renderer.birth_place().lerp(place, out)
	draw_set_transform(place * tile_render_size, 0.0, Vector2.ONE * length * tile_render_size)
	var outline := shape(thick, bend, 0.0 if growth < EGG_UNTIL else TAPER)
	var colour := larva_colour.lerp(Color(0.72, 0.7, 0.68), hunger)
	draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	draw_polyline(outline, colour.darkened(EDGE_SHADE), 0.05, true)
	if growth < EGG_UNTIL:
		return
	for ring in range(1, RINGS + 1):
		var along := lerpf(-0.75, 0.7, ring / (RINGS + 1.0))
		var half := thick * sqrt(1.0 - along * along) * (1.0 - TAPER * maxf(along, 0.0)) * 0.9
		var middle := Vector2(along, _bent(along, bend))
		draw_line(middle - Vector2(0.03, half), middle + Vector2(0.03, half), colour.darkened(EDGE_SHADE * 0.55), 0.04, true)


# A larva's outline on a scale on which half its length is 1, its head to the right.
static func shape(thick: float, bend: float, taper: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(POINTS * 2):
		var way := Vector2.from_angle(TAU * i / (POINTS * 2.0))
		points.append(Vector2(way.x, way.y * thick * (1.0 - taper * maxf(way.x, 0.0)) + _bent(way.x, bend)))
	return points


# How far the middle line of its body lies below the straight line at this place along it.
static func _bent(along: float, bend: float) -> float:
	return bend * (along * along - 0.35)
