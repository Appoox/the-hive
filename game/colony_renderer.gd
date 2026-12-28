# game/colony_renderer.gd
# Draws the food in every store (DESIGN.md §8.1), heaped up in crumbs, and how a crumb gets there
# and away again. The brood is drawn by BroodRenderer and the queen by QueenRenderer.
#
# The sim knows how much there is, not where each crumb lies. That is made up here, so it
# must never be read as something the sim said.
class_name ColonyRenderer
extends Node2D

# Shapes in tiles, placeholders like the ant's (DESIGN.md §11.3). Each crumb lies in the gap
# between two of the row below. The heap is as steep as one of loose things is: every row ends
# one crumb further in than the one below.
const CRUMB_RADIUS := 0.105
# A piece of meat is a little larger, so that they lie close.
const MEAT_LARGER := 1.2
const CRUMB_SPACING := 0.21
const CRUMB_ROW_HEIGHT := 0.18
# No crumb lies quite where it should, by up to so much, in tiles.
const LIES_ASKEW := Vector2(0.022, 0.012)
# How much darker some crumbs are than others, so that the heap is not one blot.
const CRUMB_SHADES: Array[float] = [0.0, 0.12, 0.24]
# Fresh food looks fresh for this share of the time until it has gone bad. The heap is drawn again once in
# so many seconds for that.
const LOOKS_FRESH := 0.35
const AGES_EVERY := 1.5
# Seeds are thin, so they are drawn larger on the heap, by this. Otherwise there would be holes between them,
# and it would look as if they floated. The others touch each other as they are. For each kind (Crumb.Kind).
const LIES_CLOSER: Array[float] = [1.42, 1.3, 1.12, 1.1, 1.0, 1.05, 1.3, 1.05, 1.1, 1.35, 1.15]
# How long a crumb is on its way from the jaws of an ant to its place on the heap, in seconds: so
# much, and so much more for every tile. It goes up a little first, by so many tiles and by this
# share of the way. Into the jaws it goes faster, by this.
const LAID_IN := 0.3
const LONGER_PER_TILE := 0.1
const RISES := 0.16
const RISES_PER_TILE := 0.16
const TAKEN_FASTER := 1.5


# One crumb between the jaws of an ant and the heap.
class Flight:
	var store: int
	var index: int   # its place on the heap
	var jaws: Vector2  # in tiles
	var is_out: bool
	var kind: int  # Crumb.Kind
	var share := 0.0

	func _init(in_store: int, which: int, at: Vector2, is_taken: bool, of: int) -> void:
		store = in_store
		index = which
		jaws = at
		is_out = is_taken
		kind = of


# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
var scene_sim: NestSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The owning view's export.
var meat_colour := Color.WHITE

var _looks_again_in := 0.0
var _flatness := 1.0  # of the nest, when the heaps were drawn (FoodPictures)

# How many crumbs are drawn now in each store.
var _crumbs := PackedInt32Array()
# Where the crumbs of each store lie, in the order in which they are laid there, in tiles, and what
# that was worked out for: Terrain.changes().
var _places: Array[PackedVector2Array] = []
var _places_for := -1
var _flights: Array[Flight] = []
# Drawn by itself, so that the heap need not be drawn again in every frame.
var _flying := Node2D.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_flying.draw.connect(_draw_flying)
	add_child(_flying)


# An ant has just laid a crumb of this kind down at a store, or taken one from there. `at` is where its
# jaws are, in tiles.
func show_crumb(at: Vector2, is_taken: bool, kind: int) -> void:
	_show(at, is_taken, scene_sim.stores.find(scene_sim.store_near(at)), kind)


# The same with a piece of meat, at a larder.
func show_piece(at: Vector2, is_taken: bool) -> void:
	var nearest := -1
	for i in range(scene_sim.larders.size()):
		if nearest < 0 or scene_sim.larders[i].place.distance_to(at) < scene_sim.larders[nearest].place.distance_to(at):
			nearest = i
	if nearest >= 0:
		_show(at, is_taken, scene_sim.stores.size() + nearest, 0)


# All the heaps there are: those of crumbs, and after them those of meat.
func _heaps() -> Array[NestSim.Store]:
	return scene_sim.stores + scene_sim.larders


func _show(at: Vector2, is_taken: bool, store: int, kind: int) -> void:
	var count := world.colony.crumbs_in(_heaps()[store].food)
	# The last one that is there, or the one that has just gone. If several come at once, each has a
	# place of its own.
	var index := count if is_taken else count - 1
	while not is_taken and _flights.any(func(flight: Flight) -> bool: return flight.store == store and flight.index == index and not flight.is_out):
		index -= 1
	if index >= 0 and driver.speed <= WorldDriver.FASTEST_BLENDED:
		_flights.append(Flight.new(store, index, at, is_taken, kind))
		queue_redraw()


# Drawn again only when it would look different. The heap is a few hundred shapes,
# and it stays the same for seconds at a time.
func _process(delta: float) -> void:
	var crumbs := PackedInt32Array()
	for store in _heaps():
		crumbs.append(world.colony.crumbs_in(store.food))
	if crumbs != _crumbs or _places_for != scene_sim.terrain.changes():
		_crumbs = crumbs
		_look_for_places()
		queue_redraw()
	# What is fresh gets old meanwhile.
	_looks_again_in -= delta * driver.speed
	if _looks_again_in <= 0.0:
		_looks_again_in = AGES_EVERY
		queue_redraw()
	# A crumb that is drawn while the view tips over is as tall as it would be from there.
	var flatness := FoodPictures.flatness_of(self)
	if flatness != _flatness:
		_flatness = flatness
		queue_redraw()
	if _flights.is_empty():
		return
	for flight in _flights:
		var gap := flight.jaws.distance_to(_place_of(flight))
		flight.share += delta * driver.speed / (LAID_IN + LONGER_PER_TILE * gap) * (TAKEN_FASTER if flight.is_out else 1.0)
	if _flights.any(func(flight: Flight) -> bool: return flight.share >= 1.0):
		_flights = _flights.filter(func(flight: Flight) -> bool: return flight.share < 1.0)
		queue_redraw()
	_flying.queue_redraw()


func _draw() -> void:
	for i in range(_crumbs.size()):
		for index in range(mini(_crumbs[i], _places[i].size())):
			if not _flights.any(func(flight: Flight) -> bool: return flight.store == i and flight.index == index and not flight.is_out):
				if i >= scene_sim.stores.size():
					_draw_piece(self, _places[i][index], index)
				else:
					var store := scene_sim.stores[i]
					var is_known := index < store.kinds.size()
					_draw_crumb(self, _places[i][index], index, store.kinds[index] if is_known else Crumb.kept(index) as int, _how_bad(store.ages[index] if is_known else 0.0))


func _draw_flying() -> void:
	for flight in _flights:
		var place := _place_of(flight)
		var share := 1.0 - flight.share if flight.is_out else flight.share
		var rises := RISES + RISES_PER_TILE * flight.jaws.distance_to(place)
		# It is laid there, not thrown: it sets off gently and comes to rest gently.
		var at := flight.jaws.lerp(place, smoothstep(0.0, 1.0, share)) - Vector2(0.0, sin(share * PI) * rises)
		if flight.store >= scene_sim.stores.size():
			_draw_piece(_flying, at, flight.index)
		else:
			_draw_crumb(_flying, at, flight.index, flight.kind, 0.0)


# Mixed as if by chance, but always the same: presentation draws nothing at random (CLAUDE.md hard
# rule 3 keeps chance to the sim).
func _draw_crumb(canvas: CanvasItem, place: Vector2, index: int, kind: int, bad: float) -> void:
	FoodPictures.draw(canvas, kind, hash(index), place * tile_render_size, CRUMB_RADIUS * LIES_CLOSER[kind] * tile_render_size,
		Color.WHITE.darkened(CRUMB_SHADES[hash(index * 5) % CRUMB_SHADES.size()]), bad)


func _draw_piece(canvas: CanvasItem, place: Vector2, index: int) -> void:
	canvas.draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(place * tile_render_size, CRUMB_RADIUS * MEAT_LARGER * tile_render_size),
		false, meat_colour.darkened(CRUMB_SHADES[hash(index) % CRUMB_SHADES.size()]))


# How far a crumb that has been lying there for so long has gone bad, from 0 to 1.
func _how_bad(age: float) -> float:
	var lasts := world.foods().fresh_lasts
	return smoothstep(LOOKS_FRESH, 1.0, age / lasts) if lasts > 0.0 else 0.0


# Where a crumb that is on its way lies on the heap. If the heap has no room for it that is on top.
func _place_of(flight: Flight) -> Vector2:
	if flight.store >= _places.size() or _places[flight.store].is_empty():
		return flight.jaws
	return _places[flight.store][mini(flight.index, _places[flight.store].size() - 1)]


# --- Where the crumbs lie ----------------------------------------------------

func _look_for_places() -> void:
	_places_for = scene_sim.terrain.changes()
	_places.clear()
	for store in _heaps():
		_places.append(_heap_on(scene_sim.floor_below(store.place)))


# The places of a heap around this one on the floor, in the order in which they are filled. It
# grows as a real one does: each crumb comes to lie on others or beside them on the floor, always
# as low as it can, and those that are there already stay where they are. When there is no room
# to the sides any more it stops growing, however much more the colony has.
func _heap_on(middle: Vector2) -> PackedVector2Array:
	var most_rows := maxi(floori((_height_above(middle) - 2.0 * CRUMB_RADIUS) / CRUMB_ROW_HEIGHT) + 1, 1)
	var most_aside := scene_sim.floor_beside(middle) / CRUMB_SPACING
	var slots: Array[Vector3] = []
	for row in range(most_rows):
		var aside := 0.5 if row % 2 == 1 else 0.0
		while aside + row <= maxf(most_aside, 0.5):
			# First how large the heap has to be for a crumb to lie here, and then where that is.
			for side: float in ([1.0, -1.0] if aside > 0.0 else [1.0]):
				slots.append(Vector3(aside + row, row, aside * side))
			aside += 1.0
	slots.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.x < b.x or (a.x == b.x and (a.y < b.y or (a.y == b.y and a.z < b.z))))
	var places := PackedVector2Array()
	for i in range(slots.size()):
		var askew := Vector2(hash(i * 3) % 100 / 50.0 - 1.0, -(hash(i * 7) % 100) / 100.0) * LIES_ASKEW
		places.append(middle + Vector2(slots[i].z * CRUMB_SPACING, -CRUMB_RADIUS - slots[i].y * CRUMB_ROW_HEIGHT) + askew)
	return places


# --- The room there is -------------------------------------------------------

# How high the open space above a place on the floor is, in tiles. Below a shaft that is open at the top it ends where the sky begins.
func _height_above(place: Vector2) -> float:
	var top := place - Vector2(0.0, _step() * 2.0)
	while top.y > 0.0 and not _is_solid(top):
		top.y -= _step()
	return place.y - top.y


func _is_solid(place: Vector2) -> bool:
	return scene_sim.terrain.is_solid(scene_sim.terrain.cell_at(place))


func _step() -> float:
	return 0.2 / scene_sim.terrain.cells_per_tile
