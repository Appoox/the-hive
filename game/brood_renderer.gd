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
# Seeds in the ground: one for so many crumbs, how large, how far apart they lie, in tiles, and how much of
# the colour of the soil they have while they are buried.
const CRUMBS_PER_SEED := 1.6
const SEED_RADIUS := 0.115
const SEEDS_APART := 0.13
const SEEDS_BURIED := 0.34
const CRUMB_RADIUS := 0.105
# A crumb that somebody lets go of falls so much faster every second, in tiles a second.
const FALLS := 26.0
const EDGE_SHADE := 0.32
# Aphids' eggs: one picture for so many of them, and where each of those lies, in tiles beside the middle of the heap and above the floor.
const EGGS_IN_PICTURE := 3.0
const HEAPED: Array[Vector2] = [Vector2(-0.12, 0.08), Vector2(0.12, 0.08), Vector2(0.0, 0.2), Vector2(-0.33, 0.07), Vector2(0.33, 0.07), Vector2(-0.21, 0.2), Vector2(0.22, 0.2), Vector2(0.02, 0.32)]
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
	var kind: int  # Crumb.Kind, if it is neither
	var since := 0.0

	func _init(nurse: Vector2, is_from_crop: bool, is_of_meat: bool, of: int) -> void:
		from = nurse
		is_drop = is_from_crop
		is_meat = is_of_meat
		kind = of

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
var scene_sim: SceneSim
# The queen, in the nest: a larva that she lays comes out of her as she shows it.
var queen_renderer: QueenRenderer
# Outside, what draws seeds while they fall from a plant.
var fall_renderer: FallRenderer
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
var meat_colour := Color.WHITE
var drop_colour := Color.WHITE  # of food that goes from mouth to mouth
var larva_colour := Color.WHITE
var ant_colour := Color.BLACK
var young_colour := Color.WHITE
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
func show_meal(larva_id: int, from: Vector2, is_from_crop: bool, is_meat: bool, kind: int) -> void:
	_meals[larva_id] = Meal.new(from, is_from_crop, is_meat, kind)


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
	for i in range(scene_sim.loose_crumbs.size()):
		var crumb := scene_sim.loose_crumbs[i]
		if fall_renderer != null and fall_renderer.is_falling(crumb):
			continue
		FoodPictures.draw(self, scene_sim.loose_kinds[i] if i < scene_sim.loose_kinds.size() else 0, hash(crumb),
			(crumb - _lift(CRUMB_RADIUS) - Vector2(0.0, _above(crumb))) * tile_render_size, CRUMB_RADIUS * tile_render_size)
	for piece in scene_sim.loose_meat:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect((piece - _lift(CRUMB_RADIUS)) * tile_render_size, CRUMB_RADIUS * 1.3 * tile_render_size), false, meat_colour)
	_draw_aphids()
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
		FoodPictures.draw(self, find.kind, i + find.subject_id, place * tile_render_size, SEED_RADIUS * tile_render_size,
			Color.WHITE.darkened(0.1 * (i % 3)).lerp(soil_colour, soiled))


# Aphids' eggs that ants keep beside their larvae, and the young ones that have hatched there. And outside those that crawl over the ground (Aphids).
func _draw_aphids() -> void:
	if scene_sim is SurfaceSim:
		var surface := scene_sim as SurfaceSim
		for stray in surface.strays:
			var plant := surface.plants.find(stray.plant_id) if surface.plants != null else null
			AphidPictures.draw(self, AphidPictures.in_colour(AphidPictures.Cell.ABOVE, stray.is_dark), stray.place * tile_render_size, AphidPictures.APHID * tile_render_size, plant.place - stray.place if plant != null else Vector2.RIGHT)
		return
	for heap: Aphids.Heap in (scene_sim as NestSim).egg_heaps:
		for i in range(ceili(heap.eggs / EGGS_IN_PICTURE)):
			var lies := HEAPED[mini(i, HEAPED.size() - 1)]
			var place := heap.place + Vector2(lies.x, 0.0) - _lift(lies.y)
			AphidPictures.draw(self, (AphidPictures.Cell.EGGS + i % 2) as AphidPictures.Cell, place * tile_render_size, AphidPictures.EGGS * tile_render_size, Vector2.from_angle(i * 1.9))
		for i in range(heap.young):
			var place := heap.place + Vector2((i - (heap.young - 1) / 2.0) * 0.17, 0.0) - _lift(AphidPictures.APHID * AphidPictures.FEET + 0.1 * (i % 2))
			AphidPictures.draw(self, AphidPictures.in_colour(AphidPictures.Cell.SIDE, heap.is_dark), place * tile_render_size, AphidPictures.APHID * 0.8 * tile_render_size, Vector2.RIGHT if i % 2 == 0 else Vector2.LEFT, i % 2 == 1)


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
	elif meal.is_drop:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(at / length, radius * sqrt(left) / length), false, drop_colour)
	else:
		FoodPictures.draw(self, meal.kind, 0, at / length, radius * sqrt(left) / length)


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
