# game/brood_renderer.gd
# Draws what lies about in one scene, in the nest or outside (DESIGN.md §8.2, §15.4): the
# larvae, in their beds or wherever somebody has put them down, and single crumbs that were
# dropped on the way. One that an ant carries is drawn with the ant (AntRenderer).
class_name BroodRenderer
extends Node2D

# How far it wriggles, in radians that its head goes up and down, and how often, in wriggles a second.
const WRIGGLE := 0.13
const WRIGGLES_PER_SECOND := 0.45
# One that is waiting for something to eat, though not starving yet, begs: it holds its head up so much higher, in radians, and wriggles so much more, and faster.
# Real larvae do that too (REAL_ANTS.md).
const BEGS_HIGHER := 0.45
const BEGS := 1.0
const BEGS_FASTER := 2.5
# Outside one sees them from above, lying any way round: each is turned by so much from the one before, in radians.
const TURNED_BY := 2.4
# When the nursery is full some lie on others. In the rules they lie so high above the floor at least, in tiles. Here such a one lies on whichever is below it, no
# further to the side than this, and sinks in a little, as a share of the height of that one. If there is none any more it goes down to the floor, so many tiles
# in a second.
const UPPER_ROW := 0.1
const LIES_ON := 0.34
const SINKS_IN := 0.12
const GOES_DOWN := 1.6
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
# One that the player gives whole pieces of meat (Rearing) swells: that takes so long from nothing to all that makes a queen of it, in seconds. When it has got enough a
# ring of light goes out from it, so far, in tiles, and for so many seconds.
const SWELLS_IN := 4.0
const RING_REACHES := Vector2(0.4, 1.5)
const RING_LASTS := 1.4
const RING_WIDTH := 0.07
# The pupa of a queen has buds where her wings will be: where they grow, measured as half her length ahead of her middle and down from there, which way they go, how
# long they are and how wide.
const WING_BUD := Vector2(0.36, -0.1)
const BUD_GOES := Vector2(-0.98, 0.2)
const BUD_LENGTH := 0.6
const BUD_WIDTH := 0.17
# They have the colour of the pupa, a little lighter: when it is new, and when the ant is about to come out.
const BUD_COLOURS: Array[Color] = [Color("f6ecd6"), Color("c98a4c")]
const BUD_POINTS := 9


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
var soil_colour := Color.BLACK

var _seconds := 0.0
# Crumbs that are still falling: where to (x, y) and from how high above (z), in tiles, and for how
# long so far, in seconds (w).
var _falls: Array[Vector4] = []
var _meals: Dictionary[int, Meal] = {}  # by the id of the larva
var _pictures := BroodPictures.new()
# Where the mouths of those are that have just been fed, in pixels, by their ids.
var _mouths: Dictionary[int, Vector2] = {}
# Where the floor is below each of them (z), in tiles, and where it lay when that was looked up (x, y). And at which height it is drawn. By their ids.
var _floors: Dictionary[int, Vector3] = {}
var _heights: Dictionary[int, float] = {}
var _since_drawn := 0.0
# How far each of them has swollen, by their ids, if the player has given it whole pieces of meat. The wing buds that are to be drawn, as [middle, ahead, down], in
# pixels, and how far through its last stage the pupa is. And the rings of light: where, in tiles, and for how long each has been there, in seconds.
var _swollen: Dictionary[int, float] = {}
var _buds: Array[Array] = []
var _rings: Array[Vector3] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Larvae wriggle all the time, so they are drawn anew in every frame. There are never many.
func _process(delta: float) -> void:
	_seconds += delta * minf(driver.speed, 1.0)  # In a pause they hold still too.
	_since_drawn += delta * driver.speed
	for i in range(_falls.size()):
		_falls[i].w += delta * driver.speed
	_falls = _falls.filter(func(fall: Vector4) -> bool: return fall.z > FALLS * fall.w * fall.w / 2.0)
	for id: int in _meals.keys():
		_meals[id].since += delta * driver.speed
		if _meals[id].since > HANDED_OVER_IN + NIBBLES_FOR:
			_meals.erase(id)
	for i in range(_rings.size()):
		_rings[i].z += delta * driver.speed
	_rings = _rings.filter(func(ring: Vector3) -> bool: return ring.z < RING_LASTS)
	queue_redraw()


# A larva has been fed, from the crop of its nurse or with a piece of a crumb. `from` is where she has
# her jaws, in tiles.
func show_meal(larva_id: int, from: Vector2, is_from_crop: bool, is_meat: bool, kind: int) -> void:
	_meals[larva_id] = Meal.new(from, is_from_crop, is_meat, kind)


# The player has given a larva all the meat that it needs to become a queen. It lies there, in tiles.
func show_royal(at: Vector2) -> void:
	var middle := at - _lift(BroodPictures.LARGEST * BroodPictures.ROYAL_LARGER * BroodPictures.THICKNESS)
	_rings.append(Vector3(middle.x, middle.y, 0.0))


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
	_mouths.clear()
	if _floors.size() > world.colony.larvae.size() * 2 + 20:
		_floors.clear()  # Of many that are ants by now.
		_heights.clear()
	for larva in _larvae():
		if larva.scene_id == scene_sim.id and not larva.is_carried:
			var out := queen_renderer.birth_share(larva.id) if queen_renderer != null else 1.0
			if out > 0.0:
				_lay_out(larva, out)
	_since_drawn = 0.0
	_pictures.put(self)
	for bud in _buds:
		var ahead: Vector2 = bud[1]
		var down: Vector2 = bud[2]
		_draw_bud(bud[0] + ahead * WING_BUD.x + down * WING_BUD.y, (ahead * BUD_GOES.x + down * BUD_GOES.y) * BUD_LENGTH, BUD_COLOURS[0].lerp(BUD_COLOURS[1], bud[3]))
	_buds.clear()
	for id: int in _mouths:
		_draw_piece(_meals[id], _mouths[id])
	for ring in _rings:
		var gone := ring.z / RING_LASTS
		draw_arc(Vector2(ring.x, ring.y) * tile_render_size, lerpf(RING_REACHES.x, RING_REACHES.y, 1.0 - pow(1.0 - gone, 2.0)) * tile_render_size, 0.0, TAU, 40,
			Color(drop_colour, 0.8 * (1.0 - gone)), RING_WIDTH * tile_render_size, true)


# Whose brood may lie here. Outside that is the one of all nests of the colony (Kin).
func _larvae() -> Array[Colony.Larva]:
	if scene_sim.id == SceneSim.SceneId.NEST or driver.kin.here != 0 or driver.kin.nests.is_empty():
		return world.colony.larvae
	var all: Array[Colony.Larva] = []
	for one in driver.kin.all_here():
		all.append_array(one.colony.larvae)
	return all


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
func _lay_out(larva: Colony.Larva, out: float) -> void:
	var look := BroodPictures.Look.of(larva, world.colony, _swollen_to(larva))
	var begs := 1.0 if world.colony.is_due(larva, 0.0) else 0.0
	# Each has a rhythm of its own, and starving ones lie still. So do those that are stiff with cold.
	var lively := 1.0 - maxf(look.hunger, look.frost)
	var rhythm := (_seconds * WRIGGLES_PER_SECOND * (1.0 + BEGS_FASTER * begs) + larva.id * 0.37) * TAU
	var lifts := (sin(rhythm) * WRIGGLE * (1.0 + BEGS * begs) + BEGS_HIGHER * begs) * lively
	var is_from_side := scene_sim.id == SceneSim.SceneId.NEST
	var place := larva.place
	if is_from_side and larva.afloat:
		place.y += WaterRenderer.bobs(place.x, _seconds)
	elif is_from_side and out >= 1.0:
		place.y = _height_of(larva)
	if out < 1.0:
		place = queen_renderer.birth_place().lerp(place - _lift(look.half * look.thickness()), out)
	# Not all of them look the same way.
	var ahead := Vector2(1.0 if larva.id % 2 == 0 else -1.0, 0.0) if is_from_side else Vector2.from_angle(larva.id * TURNED_BY)
	var down := Vector2.DOWN if is_from_side else ahead.orthogonal() * -1.0
	var half := look.half * tile_render_size
	var mouth := _pictures.add(look, place * tile_render_size, ahead * half, down * half, lifts, rhythm * lively, is_from_side and out >= 1.0)
	if larva.id in _meals:
		_mouths[larva.id] = mouth
	if larva.is_royal and look.stage == Colony.Stage.PUPA:
		_buds.append([place * tile_render_size - (down * half * look.thickness() if is_from_side and out >= 1.0 else Vector2.ZERO), ahead * half, down * half, look.pupa_share])


# One bud of a wing, from where it grows and as far as it goes, in pixels. It gets wider towards its round end.
func _draw_bud(from: Vector2, goes: Vector2, colour: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(BUD_POINTS * 2):
		var share := i / float(BUD_POINTS) if i <= BUD_POINTS else 2.0 - i / float(BUD_POINTS)
		outline.append(from + goes * share + goes.orthogonal() * (1.0 if i <= BUD_POINTS else -1.0) * (BUD_WIDTH / BUD_LENGTH) * sqrt(share) * sqrt(maxf(1.0 - pow(share, 4.0), 0.0)))
	draw_colored_polygon(outline, colour)
	outline.append(outline[0])
	draw_polyline(outline, colour.darkened(0.4), maxf(goes.length() * 0.05, 0.5), true)


# How much of what makes a queen of it one sees on it by now, from 0 to 1. It swells little by little.
func _swollen_to(larva: Colony.Larva) -> float:
	if larva.pieces == 0:
		return 1.0 if larva.is_royal else 0.0
	var goal := world.rearing().share_of(larva)
	_swollen[larva.id] = move_toward(_swollen.get(larva.id, goal - 1.0 / world.rearing().pieces), goal, _since_drawn / SWELLS_IN)
	return _swollen[larva.id]


# At which height one of them lies, seen from the side: where the rules have it if that is on the floor, or on top of another one, and nowhere in the air.
func _height_of(larva: Colony.Larva) -> float:
	var known: Vector3 = _floors.get(larva.id, Vector3.INF)
	if known.x != larva.place.x or known.y != larva.place.y:
		known = Vector3(larva.place.x, larva.place.y, (scene_sim as NestSim).floor_below(larva.place).y)
		_floors[larva.id] = known
		_heights[larva.id] = larva.place.y
	if known.z - larva.place.y < UPPER_ROW:
		return larva.place.y
	var goal := known.z
	for other in world.colony.larvae:
		if other == larva or other.is_carried or other.scene_id != scene_sim.id or absf(other.place.x - larva.place.x) > LIES_ON or other.place.y < larva.place.y + UPPER_ROW:
			continue
		var its := BroodPictures.Look.of(other, world.colony)
		goal = minf(goal, other.place.y - its.half * its.thickness() * 2.0 * (1.0 - SINKS_IN))
	_heights[larva.id] = move_toward(_heights[larva.id], goal, GOES_DOWN * _since_drawn)
	return _heights[larva.id]


# The piece of a crumb that a larva nibbles at, at its mouth.
func _draw_piece(meal: Meal, mouth: Vector2) -> void:
	var there := smoothstep(0.0, 1.0, meal.since / HANDED_OVER_IN)
	var left := 1.0 - floorf(maxf(meal.since - HANDED_OVER_IN, 0.0) / NIBBLES_FOR * BITES) / BITES
	var at := (meal.from * tile_render_size).lerp(mouth, there)
	var radius := (DROP_RADIUS if meal.is_drop else PIECE_RADIUS) * tile_render_size * sqrt(left)
	if meal.is_meat:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(at, radius * 1.15), false, meat_colour)
	elif meal.is_drop:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(at, radius), false, drop_colour)
	else:
		FoodPictures.draw(self, meal.kind, 0, at, radius)
