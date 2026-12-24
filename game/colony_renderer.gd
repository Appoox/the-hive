# game/colony_renderer.gd
# Draws what a colony has in its nest besides ants (DESIGN.md §8.1, §8.2): the
# food in the granary, heaped up in crumbs, and the brood in the nursery.
#
# The sim knows how much there is of both, not where each crumb and each larva
# lies. That is made up here, so it must never be read as something the sim said.
class_name ColonyRenderer
extends Node2D

# Shapes in tiles, placeholders like the ant's (DESIGN.md §11.3). Crumbs lie in
# rows, each with this many fewer than the one below, so that they make a heap.
const CRUMB_RADIUS := 0.105
const CRUMB_SPACING := 0.21
const CRUMB_ROW_HEIGHT := 0.18
const CRUMBS_FEWER_PER_ROW := 2
# The most crumbs drawn: as many as the hand-made granary has room for. The heap
# stops growing there, however much more the colony has.
const MOST_CRUMBS := 210
# How much darker some crumbs are than others, so that the heap is not one blot.
const CRUMB_SHADES: Array[float] = [0.0, 0.12, 0.24]
# Half a larva's length when it has just been laid and when it is grown, and how
# high it is for its length.
const SMALLEST_LARVA := 0.2
const LARGEST_LARVA := 0.4
const LARVA_FLATNESS := 0.55
# Larvae lie side by side, this many to a row, and only when that is full on top
# of each other.
const LARVA_SPACING := 0.8
const LARVAE_PER_ROW := 14
const LARVA_ROW_HEIGHT := 0.35
# A larva is drawn growing in this many steps, too small to see.
const GROWTH_STEPS := 50.0

# Set by the owning view before this enters the tree.
var world: World
var scene_sim: SceneSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The owning view's exports.
var crumb_colour := Color.WHITE
var larva_colour := Color.WHITE

# What is drawn now: how many crumbs, and each larva's place and how many steps it
# has grown.
var _crumbs := 0
var _brood: Array[Vector2i] = []
# Where each larva lies, by its id, counted from the middle of the nursery outward.
# It stays there while it grows and others come and go.
var _places: Dictionary[int, int] = {}


# Drawn again only when it would look different. The heap is a few hundred shapes,
# and it stays the same for seconds at a time.
func _process(_delta: float) -> void:
	var colony := world.colony
	var crumbs := mini(colony.crumbs_stored(), MOST_CRUMBS)
	_give_places(colony.larvae)
	var brood: Array[Vector2i] = []
	for larva in colony.larvae:
		brood.append(Vector2i(_places[larva.id], roundi(colony.growth_share(larva) * GROWTH_STEPS)))
	if crumbs != _crumbs or brood != _brood:
		_crumbs = crumbs
		_brood = brood
		queue_redraw()


# Gives each new larva the free place nearest the middle, and takes back those of
# larvae that are gone.
func _give_places(larvae: Array[Colony.Larva]) -> void:
	var places: Dictionary[int, int] = {}
	for larva in larvae:
		if _places.has(larva.id):
			places[larva.id] = _places[larva.id]
	for larva in larvae:
		if places.has(larva.id):
			continue
		var free := 0
		while places.values().has(free):
			free += 1
		places[larva.id] = free
	_places = places


func _draw() -> void:
	_draw_store(_floor_below(scene_sim.granary))
	_draw_brood(_floor_below(scene_sim.nursery))


func _draw_store(middle: Vector2) -> void:
	var left := _crumbs
	# The longest row that makes a full heap of so many crumbs: n + (n - 2) + ...
	# is about n * n / 4.
	var in_row := ceili(sqrt(2.0 * CRUMBS_FEWER_PER_ROW * left))
	var row := 0
	while left > 0:
		in_row = clampi(in_row, 1, left)
		for i in range(in_row):
			var place := middle + Vector2((i - (in_row - 1) * 0.5) * CRUMB_SPACING, -CRUMB_RADIUS - row * CRUMB_ROW_HEIGHT)
			# Mixed as if by chance, but always the same: presentation draws nothing at
			# random (CLAUDE.md hard rule 3 keeps chance to the sim).
			var shade := CRUMB_SHADES[hash(Vector2i(i, row)) % CRUMB_SHADES.size()]
			draw_circle(place * tile_render_size, CRUMB_RADIUS * tile_render_size, crumb_colour.darkened(shade), true, -1.0, true)
		left -= in_row
		in_row -= CRUMBS_FEWER_PER_ROW
		row += 1


# The places in a row are left and right of the middle by turns: 1, 1, 2, 2 and so
# on away from it. The middle itself is left free, because that is where new ants
# stand.
func _draw_brood(middle: Vector2) -> void:
	for larva in _brood:
		var in_row := larva.x % LARVAE_PER_ROW
		var row := floori(float(larva.x) / LARVAE_PER_ROW)
		var away := floori(in_row / 2.0) + 1
		var length := lerpf(SMALLEST_LARVA, LARGEST_LARVA, larva.y / GROWTH_STEPS)
		var at := middle + Vector2((away if in_row % 2 == 1 else -away) * LARVA_SPACING,
			-length * LARVA_FLATNESS - row * LARVA_ROW_HEIGHT)
		draw_set_transform(at * tile_render_size, 0.0, Vector2(1.0, LARVA_FLATNESS))
		draw_circle(Vector2.ZERO, length * tile_render_size, larva_colour, true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# The ground straight below a place, to within a small part of a cell.
func _floor_below(place: Vector2) -> Vector2:
	var step := 0.2 / scene_sim.terrain.cells_per_tile
	while not scene_sim.terrain.is_solid(scene_sim.terrain.cell_at(place)):
		place.y += step
	return place
