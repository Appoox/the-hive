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
# An egg is smooth and hardly bent. A larva has rings.
const EGG_THICKNESS := 0.62
const RINGS := 4
const POINTS := 14
# How far it wriggles, as a share of its bend, and how often, in wriggles a second.
const WRIGGLE := 0.4
const WRIGGLES_PER_SECOND := 0.45
# A hungry larva gets paler and thinner (DESIGN.md §11.2): by up to this much when it starves.
const STARVED_THINNER := 0.45
# One that is waiting for something to eat, though not starving yet, begs: it wriggles so much
# more, and faster.
const BEGS := 1.0
const BEGS_FASTER := 2.5
# A pupa is an ant already, pale, with its legs drawn up, and it lies still. It gets almost as brown
# as an ant is that has just come out: by this share. Its body on a scale on which half its length is 1,
# its head to the right: the middle and the radii of its hind part, its middle and its head. Its
# legs, each as three points. And its eye.
const PUPA_DARKENS := 0.75
const PUPA_BODY: Array[Rect2] = [Rect2(-0.5, 0.02, 0.47, 0.36), Rect2(0.13, -0.05, 0.3, 0.23), Rect2(0.64, 0.05, 0.31, 0.27)]
const PUPA_LEGS: Array[Vector2] = [Vector2(0.28, 0.12), Vector2(0.42, 0.36), Vector2(0.0, 0.42), Vector2(0.14, 0.13), Vector2(0.2, 0.4),
	Vector2(-0.24, 0.42), Vector2(0.02, 0.12), Vector2(-0.06, 0.42), Vector2(-0.46, 0.4)]
const PUPA_EYE := Vector2(0.72, -0.02)
# Seeds in the ground: one for so many crumbs, half its length and half its width, how far apart
# they lie, in tiles, and how much of the colour of the soil they have while they are buried.
const CRUMBS_PER_SEED := 1.6
const SEED_SIZE := Vector2(0.155, 0.095)
const SEEDS_APART := 0.13
const SEEDS_BURIED := 0.34
const CRUMB_RADIUS := 0.105
# A crumb that somebody lets go of falls so much faster every second, in tiles a second.
const FALLS := 26.0
const EDGE_SHADE := 0.32
# A larva that has just been fed has a piece of a crumb at its mouth, or a drop: so large, in tiles.
# That comes there from the jaws of its nurse in so many seconds, and then it nibbles at it for so
# long.
const PIECE_RADIUS := 0.075
const DROP_RADIUS := 0.055
const HANDED_OVER_IN := 0.25
const NIBBLES_FOR := 2.2
const BITES := 5


# What a larva has just been given: where from, in tiles, and how long ago, in seconds.
class Meal:
	var from: Vector2
	var is_drop: bool  # from the crop of its nurse, and not a piece of a crumb
	var is_meat: bool
	var since := 0.0

	func _init(nurse: Vector2, is_from_crop: bool, is_of_meat: bool) -> void:
		from = nurse
		is_drop = is_from_crop
		is_meat = is_of_meat

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
var scene_sim: SceneSim
# The queen, in the nest: a larva that she lays comes out of her as she shows it.
var queen_renderer: QueenRenderer
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var crumb_colour := Color.WHITE
var meat_colour := Color.WHITE
var drop_colour := Color.WHITE  # of food that goes from mouth to mouth
var larva_colour := Color.WHITE
var ant_colour := Color.BLACK
var young_colour := Color.WHITE
var seed_colour := Color.WHITE
var soil_colour := Color.BLACK

var _seconds := 0.0
# Crumbs that are still falling: where to (x, y) and from how high above (z), in tiles, and for how
# long so far, in seconds (w).
var _falls: Array[Vector4] = []
var _meals: Dictionary[int, Meal] = {}  # by the id of the larva


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Larvae wriggle all the time, so they are drawn anew in every frame. There are never many.
func _process(delta: float) -> void:
	_seconds += delta * minf(driver.speed, 1.0)  # In a pause they hold still too.
	for i in range(_falls.size()):
		_falls[i].w += delta * driver.speed
	_falls = _falls.filter(func(fall: Vector4) -> bool: return fall.z > FALLS * fall.w * fall.w / 2.0)
	for id: int in _meals.keys():
		_meals[id].since += delta * driver.speed
		if _meals[id].since > HANDED_OVER_IN + NIBBLES_FOR:
			_meals.erase(id)
	queue_redraw()


# A larva has been fed, from the crop of its nurse or with a piece of a crumb. `from` is where she has
# her jaws, in tiles.
func show_meal(larva_id: int, from: Vector2, is_from_crop: bool, is_meat := false) -> void:
	_meals[larva_id] = Meal.new(from, is_from_crop, is_meat)


# An ant has let go of a crumb: `from` is where its jaws are, in tiles. The sim has it on the floor
# at once.
func show_drop(from: Vector2) -> void:
	if scene_sim.loose_crumbs.is_empty() or scene_sim.id != SceneSim.SceneId.NEST:
		return
	var to := scene_sim.loose_crumbs[-1]
	_falls.append(Vector4(to.x, to.y, to.y - from.y, 0.0))


# How far above the ground a crumb still is that lies here in the end, in tiles.
func _above(crumb: Vector2) -> float:
	for fall in _falls:
		if absf(fall.x - crumb.x) < 0.01 and absf(fall.y - crumb.y) < 0.01:
			return maxf(fall.z - FALLS * fall.w * fall.w / 2.0, 0.0)
	return 0.0


func _draw() -> void:
	if scene_sim is NestSim:
		for find: Remains in (scene_sim as NestSim).buried:
			_draw_seeds(find, SEEDS_BURIED)
	for body in scene_sim.remains:
		if body.of == Remains.Of.SEEDS:
			_draw_seeds(body, 0.0)
	for crumb in scene_sim.loose_crumbs:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect((crumb - _lift(CRUMB_RADIUS) - Vector2(0.0, _above(crumb))) * tile_render_size, CRUMB_RADIUS * tile_render_size),
			false, crumb_colour)
	for piece in scene_sim.loose_meat:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect((piece - _lift(CRUMB_RADIUS)) * tile_render_size, CRUMB_RADIUS * 1.3 * tile_render_size), false, meat_colour)
	for larva in world.colony.larvae:
		if larva.scene_id == scene_sim.id and not larva.is_carried:
			var out := queen_renderer.birth_share(larva.id) if queen_renderer != null else 1.0
			if out > 0.0:
				_draw_larva(larva, out)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# A handful of seeds, laid out as they are in the head of a sunflower, so that they lie close.
func _draw_seeds(find: Remains, soiled: float) -> void:
	for i in range(ceili(find.crumbs / CRUMBS_PER_SEED)):
		var place := find.position + Vector2.from_angle(i * 2.39996 + find.subject_id) * SEEDS_APART * sqrt(i)
		draw_set_transform(place * tile_render_size, i * 1.7 + find.subject_id, Vector2.ONE * tile_render_size)
		var outline := AntShape.ellipse(Vector2.ZERO, SEED_SIZE)
		var tint := seed_colour.darkened(0.12 * (i % 3)).lerp(soil_colour, soiled)
		draw_colored_polygon(outline, tint)
		outline.append(outline[0])
		draw_polyline(outline, tint.darkened(0.4), 0.022, true)
		draw_line(Vector2(-SEED_SIZE.x * 0.6, 0.0), Vector2(SEED_SIZE.x * 0.7, 0.0), tint.lightened(0.25), 0.02, true)


# How much higher the middle of something this thick is drawn than where it lies. In the nest
# that is on the ground, seen from the side.
func _lift(half_height: float) -> Vector2:
	return Vector2(0.0, half_height) if scene_sim.id == SceneSim.SceneId.NEST else Vector2.ZERO


# `out` is how much of it is out of the queen, from 0 to 1: she is drawn over it.
func _draw_larva(larva: Colony.Larva, out: float) -> void:
	var stage := world.colony.stage_of(larva)
	var is_egg := stage == Colony.Stage.EGG
	var hunger := world.colony.hunger_share(larva)
	var length := lerpf(SMALLEST, LARGEST, world.colony.size_share(larva))
	if stage == Colony.Stage.PUPA:
		_draw_pupa(larva, length)
		return
	var thick := (EGG_THICKNESS if is_egg else THICKNESS) * (1.0 - STARVED_THINNER * hunger)
	var begs := 1.0 if world.colony.is_due(larva, 0.0) else 0.0
	# Each has a rhythm of its own, and starving ones lie still.
	var wriggle := sin((_seconds * WRIGGLES_PER_SECOND * (1.0 + BEGS_FASTER * begs) + larva.id * 0.37) * TAU) * WRIGGLE * (1.0 + BEGS * begs) * (1.0 - hunger)
	var bend := 0.0 if is_egg else BEND * (1.0 + wriggle)
	var place := larva.place - _lift(length * thick * 0.95)
	if out < 1.0:
		place = queen_renderer.birth_place().lerp(place, out)
	draw_set_transform(place * tile_render_size, 0.0, Vector2.ONE * length * tile_render_size)
	var outline := shape(thick, bend, 0.0 if is_egg else TAPER)
	var colour := larva_colour.lerp(Color(0.72, 0.7, 0.68), hunger)
	draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	draw_polyline(outline, colour.darkened(EDGE_SHADE), 0.05, true)
	if is_egg:
		return
	if larva.id in _meals:
		_draw_piece(_meals[larva.id], place, Vector2(0.98, _bent(0.98, bend) - 0.12) * length, length)
	for ring in range(1, RINGS + 1):
		var along := lerpf(-0.75, 0.7, ring / (RINGS + 1.0))
		var half := thick * sqrt(1.0 - along * along) * (1.0 - TAPER * maxf(along, 0.0)) * 0.9
		var middle := Vector2(along, _bent(along, bend))
		draw_line(middle - Vector2(0.03, half), middle + Vector2(0.03, half), colour.darkened(EDGE_SHADE * 0.55), 0.04, true)


# The piece of a crumb that a larva nibbles at. `mouth` is where that is from its middle, in tiles.
func _draw_piece(meal: Meal, place: Vector2, mouth: Vector2, length: float) -> void:
	var there := smoothstep(0.0, 1.0, meal.since / HANDED_OVER_IN)
	var left := 1.0 - floorf(maxf(meal.since - HANDED_OVER_IN, 0.0) / NIBBLES_FOR * BITES) / BITES
	var at := (meal.from - place).lerp(mouth, there)
	var radius := DROP_RADIUS if meal.is_drop else PIECE_RADIUS
	if meal.is_meat:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(at / length, radius * 1.15 * sqrt(left) / length), false, meat_colour)
	else:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(at / length, radius * sqrt(left) / length), false, drop_colour if meal.is_drop else crumb_colour)


# A pupa lies on its side. The older it is, the more it has the colour of an ant.
func _draw_pupa(larva: Colony.Larva, length: float) -> void:
	var hunger := world.colony.hunger_share(larva)
	var tint := larva_colour.lerp(young_colour, PUPA_DARKENS * world.colony.pupa_share(larva) ** 1.5).lerp(Color(0.72, 0.7, 0.68), hunger)
	var edge := tint.darkened(EDGE_SHADE)
	draw_set_transform((larva.place - _lift(length * 0.4)) * tile_render_size, 0.0, Vector2.ONE * length * tile_render_size)
	for part in PUPA_BODY:
		var outline := AntShape.ellipse(part.position, part.size)
		draw_colored_polygon(outline, tint)
		outline.append(outline[0])
		draw_polyline(outline, edge, 0.05, true)
	for i in range(0, PUPA_LEGS.size(), 3):
		draw_polyline(PackedVector2Array([PUPA_LEGS[i], PUPA_LEGS[i + 1], PUPA_LEGS[i + 2]]), edge, 0.06, true)
	draw_circle(PUPA_EYE, 0.06, larva_colour.lerp(ant_colour, minf(world.colony.pupa_share(larva) * 2.0, 1.0)), true, -1.0, true)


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
