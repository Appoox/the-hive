# game/colony_renderer.gd
# Draws the food in every store (DESIGN.md §8.1), heaped up in crumbs. The brood is drawn
# by BroodRenderer and the queen by QueenRenderer.
#
# The sim knows how much there is, not where each crumb lies. That is made up here, so it
# must never be read as something the sim said.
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

# Set by the owning view before this enters the tree.
var world: World
var scene_sim: NestSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The owning view's export.
var crumb_colour := Color.WHITE

# How many crumbs are drawn now in each store.
var _crumbs := PackedInt32Array()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# Drawn again only when it would look different. The heap is a few hundred shapes,
# and it stays the same for seconds at a time.
func _process(_delta: float) -> void:
	var crumbs := PackedInt32Array()
	for store in scene_sim.stores:
		crumbs.append(world.colony.crumbs_in(store.food))
	if crumbs != _crumbs:
		_crumbs = crumbs
		queue_redraw()


func _draw() -> void:
	for i in range(_crumbs.size()):
		_draw_store(scene_sim.floor_below(scene_sim.stores[i].place), _crumbs[i])


func _draw_store(middle: Vector2, crumbs: int) -> void:
	var most_rows := maxi(floori((_height_above(middle) - 2.0 * CRUMB_RADIUS) / CRUMB_ROW_HEIGHT) + 1, 1)
	var most_in_row := maxi(floori(2.0 * scene_sim.floor_beside(middle) / CRUMB_SPACING), 1)
	# The longest row of a full heap of so many crumbs, n + (n - 2) + ... being about
	# n * n / 4, or of one that is cut off at the highest row there is room for.
	var in_row := ceili(sqrt(2.0 * CRUMBS_FEWER_PER_ROW * crumbs))
	in_row = maxi(in_row, ceili(float(crumbs) / most_rows + CRUMBS_FEWER_PER_ROW * (most_rows - 1) / 2.0))
	# Once there is no room for a longer row the heap stops growing, however much
	# more the colony has.
	in_row = mini(in_row, most_in_row)
	var left := crumbs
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


# --- The room there is -------------------------------------------------------

# How high the open space above a place on the floor is, in tiles.
func _height_above(place: Vector2) -> float:
	var top := place - Vector2(0.0, _step() * 2.0)
	while not _is_solid(top):
		top.y -= _step()
	return place.y - top.y


func _is_solid(place: Vector2) -> bool:
	return scene_sim.terrain.is_solid(scene_sim.terrain.cell_at(place))


func _step() -> float:
	return 0.2 / scene_sim.terrain.cells_per_tile
