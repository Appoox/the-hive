# game/colony_renderer.gd
# Draws what a colony has in its nest besides ants (DESIGN.md §8.1, §8.2): the
# food in the granary, heaped up in crumbs, and the brood in the nursery. The queen
# is drawn by QueenRenderer.
#
# The sim knows how much there is of both, not where each crumb and each larva
# lies. That is made up here, so it must never be read as something the sim said.
class_name ColonyRenderer
extends Node2D

# Shapes in tiles, placeholders like the ant's (DESIGN.md §11.3). Crumbs lie in
# rows, each with this many fewer than the one below, so that they make a heap. It
# grows wider once it is as high as the chamber.
const CRUMB_RADIUS := 0.105
const CRUMB_SPACING := 0.21
const CRUMB_ROW_HEIGHT := 0.18
const CRUMBS_FEWER_PER_ROW := 2
# How much darker some crumbs are than others, so that the heap is not one blot.
const CRUMB_SHADES: Array[float] = [0.0, 0.12, 0.24]
# Half a larva's length when it has just been laid and when it is grown, and how
# high it is for its length.
const SMALLEST_LARVA := 0.2
const LARGEST_LARVA := 0.4
const LARVA_FLATNESS := 0.55
# Larvae lie side by side as far as the floor goes, and only when that is full on
# top of each other.
const LARVA_SPACING := 0.8
const LARVA_ROW_HEIGHT := 0.35
# A larva is drawn growing in this many steps, too small to see.
const GROWTH_STEPS := 50.0

# Set by the owning view before this enters the tree.
var world: World
var scene_sim: NestSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# How much room the queen takes up, in tiles: nothing else lies there.
var queen_length := 0.0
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


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Drawn again only when it would look different. The heap is a few hundred shapes,
# and it stays the same for seconds at a time.
func _process(_delta: float) -> void:
	var colony := world.colony
	var crumbs := colony.crumbs_stored()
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
	_draw_store(floor_below(scene_sim.granary))
	_draw_brood(floor_below(scene_sim.nursery))


func _draw_store(middle: Vector2) -> void:
	var most_rows := maxi(floori((_height_above(middle) - 2.0 * CRUMB_RADIUS) / CRUMB_ROW_HEIGHT) + 1, 1)
	var most_in_row := maxi(floori(2.0 * _floor_beside(middle) / CRUMB_SPACING), 1)
	# The longest row of a full heap of so many crumbs, n + (n - 2) + ... being about
	# n * n / 4, or of one that is cut off at the highest row there is room for.
	var in_row := ceili(sqrt(2.0 * CRUMBS_FEWER_PER_ROW * _crumbs))
	in_row = maxi(in_row, ceili(float(_crumbs) / most_rows + CRUMBS_FEWER_PER_ROW * (most_rows - 1) / 2.0))
	# Once there is no room for a longer row the heap stops growing, however much
	# more the colony has.
	in_row = mini(in_row, most_in_row)
	var left := _crumbs
	for row in range(most_rows):
		in_row = mini(in_row, left)
		for i in range(in_row):
			var place := middle + Vector2((i - (in_row - 1) * 0.5) * CRUMB_SPACING, -CRUMB_RADIUS - row * CRUMB_ROW_HEIGHT)
			# Mixed as if by chance, but always the same: presentation draws nothing at
			# random (CLAUDE.md hard rule 3 keeps chance to the sim).
			var shade := CRUMB_SHADES[hash(Vector2i(i, row)) % CRUMB_SHADES.size()]
			draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(place * tile_render_size, CRUMB_RADIUS * tile_render_size),
				false, crumb_colour.darkened(shade))
		left -= in_row
		in_row -= CRUMBS_FEWER_PER_ROW
		if left <= 0 or in_row <= 0:
			return


# The places in a row are left and right of the middle by turns: 1, 1, 2, 2 and so
# on away from it. The middle itself is left free, because that is where new ants
# stand.
func _draw_brood(middle: Vector2) -> void:
	var room := minf(_floor_beside(middle), absf(scene_sim.queen.x - middle.x) - (queen_length + LARGEST_LARVA) / 2.0)
	var per_row := maxi(2 * floori(room / LARVA_SPACING), 2)
	for larva in _brood:
		var in_row := larva.x % per_row
		var row := floori(float(larva.x) / per_row)
		var away := floori(in_row / 2.0) + 1
		var length := lerpf(SMALLEST_LARVA, LARGEST_LARVA, larva.y / GROWTH_STEPS)
		var at := middle + Vector2((away if in_row % 2 == 1 else -away) * LARVA_SPACING,
			-length * LARVA_FLATNESS - row * LARVA_ROW_HEIGHT)
		draw_set_transform(at * tile_render_size, 0.0, Vector2(1.0, LARVA_FLATNESS))
		draw_circle(Vector2.ZERO, length * tile_render_size, larva_colour, true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# --- The room there is -------------------------------------------------------

# The ground straight below a place, to within a small part of a cell.
func floor_below(place: Vector2) -> Vector2:
	while not _is_solid(place):
		place.y += _step()
	return place


# How high the open space above a place on the floor is, in tiles.
func _height_above(place: Vector2) -> float:
	var top := place - Vector2(0.0, _step() * 2.0)
	while not _is_solid(top):
		top.y -= _step()
	return place.y - top.y


# How far the floor goes on to both sides of a place on it, in tiles, before it
# ends at a wall or a hole on either.
func _floor_beside(place: Vector2) -> float:
	var over := Vector2(0.0, -CRUMB_RADIUS)
	var under := Vector2(0.0, _step() * 2.0)
	var far := 0.0
	for side: float in [-1.0, 1.0]:
		var away := 0.0
		while not _is_solid(place + over + Vector2(side * away, 0.0)) and _is_solid(place + under + Vector2(side * away, 0.0)):
			away += _step()
		far = away if side < 0.0 else minf(far, away)
	return far


func _is_solid(place: Vector2) -> bool:
	return scene_sim.terrain.is_solid(scene_sim.terrain.cell_at(place))


func _step() -> float:
	return 0.2 / scene_sim.terrain.cells_per_tile
