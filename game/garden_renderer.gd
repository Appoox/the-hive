# game/garden_renderer.gd
# Draws the gardens in a nest (Garden, DESIGN.md §8.10, §11.3): tufts of white fungus beside each other on clumps of chewed leaves, pieces of leaves that are not chewed yet on top of them, and grey patches
# of mould. The more of it there is the higher it stands, and ants walk over it (height_at).
#
# The sim says how much there is of each, and only once in half a second. Here it gets there little by little.
class_name GardenRenderer
extends Node2D

# In tiles: how high a tuft stands with next to nothing on it and with all that it can hold, and half its width then. The same for the clump below it, by how many leaves that is.
const HIGH := Vector2(0.15, 0.74)
const HALF_WIDE := Vector2(0.26, 0.51)
const CLUMP_HIGH := Vector2(0.08, 0.27)
const CLUMP_HALF_WIDE := 0.44
# Every other tuft stands a little further back, in tiles, and is as much darker.
const FURTHER_BACK := 0.05
const DARKER := 0.07
# No two are of the same size, by up to this share.
const DIFFERS := 0.14
# A patch of mould is half as wide as this when it begins and when it is all over a tuft, in tiles.
const PATCH := Vector2(0.13, 0.47)
const PATCH_SHOWS := Vector2(0.55, 1.0)
# How much more there is to be seen in a second, as a share of all, and how much less.
const GROWS := 0.35
const SHRINKS := 1.6
# An ant sinks into it a little: it stands so high on it, as a share of how high it is. And so far to both sides of a tuft it goes up, in tiles.
const CARRIES := 0.7
const SLOPES := Vector2(0.12, 0.62)
# A leaf lies on top: so much smaller than an ant carries it, how much it leans at most, in radians, and what is left of its size when it is nearly chewed.
const LEAF_SMALLER := 0.8
const SINKS := 0.03
const LEANS := 0.7
const CHEWED_TO := 0.3
const CHEWED_COLOUR := Color(0.45, 0.5, 0.3)


# What there is to be seen of a tuft now: how full it is, how much lies under it and how mouldy it is, all from 0 to 1.
class Shown:
	var fungus := 0.0
	var pulp := 0.0
	var mould := 0.0

	func is_at(goal: Vector3) -> bool:
		return absf(fungus - goal.x) < 0.002 and absf(pulp - goal.y) < 0.002 and absf(mould - goal.z) < 0.002


# Set by the owning view before this enters the tree.
var driver: WorldDriver
var world: World
var scene_sim: NestSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0

var _shown: Dictionary[Garden.Tuft, Shown] = {}
var _is_first := true
var _drawn_leaves := -1.0
# Leaves have a skin of their own (SnippetRenderer), so something else draws them.
var _leaves := Node2D.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_leaves.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_leaves.material = SnippetRenderer.skin(tile_render_size)
	_leaves.draw.connect(_draw_leaves)
	add_child(_leaves)


func _process(delta: float) -> void:
	var is_changed := false
	var there: Dictionary[Garden.Tuft, Shown] = {}
	var garden := world.garden()
	var leaves := 0.0
	for plot in scene_sim.plots:
		for tuft in plot.tufts:
			var goal := Vector3(clampf(tuft.fungus / garden.tuft_holds, 0.0, 1.0), clampf(tuft.pulp / garden.pulp_most, 0.0, 1.0), tuft.mould * (1.0 - 0.5 * tuft.loosened))
			var shown: Shown = _shown.get(tuft)
			if shown == null:
				shown = Shown.new()
				is_changed = true
				if _is_first:
					shown.fungus = goal.x
					shown.pulp = goal.y
					shown.mould = goal.z
			there[tuft] = shown
			if shown.is_at(goal):
				continue
			is_changed = true
			var step := delta * maxf(driver.speed, 1.0)
			shown.fungus = move_toward(shown.fungus, goal.x, step * (GROWS if goal.x > shown.fungus else SHRINKS))
			shown.pulp = move_toward(shown.pulp, goal.y, step * (GROWS if goal.y > shown.pulp else SHRINKS))
			shown.mould = move_toward(shown.mould, goal.z, step * (GROWS if goal.z > shown.mould else SHRINKS))
		for leaf in plot.leaves:
			leaves += 7.0 + leaf.chewed * 3.0 + leaf.place.x * 0.01
	is_changed = is_changed or there.size() != _shown.size()
	_shown = there
	_is_first = false
	if is_changed:
		queue_redraw()
	if is_changed or leaves != _drawn_leaves:
		_drawn_leaves = leaves
		_leaves.queue_redraw()


# How high an ant stands on the garden at this place on a floor, in tiles.
func height_at(place: Vector2) -> float:
	var high := 0.0
	for plot in scene_sim.plots:
		if absf(plot.place.y - place.y) > 1.5 or plot.tufts.is_empty() or place.x < plot.tufts[0].place.x - SLOPES.y or place.x > plot.tufts[-1].place.x + SLOPES.y:
			continue
		for tuft in plot.tufts:
			var off := absf(tuft.place.x - place.x)
			if off < SLOPES.y and _shown.has(tuft):
				# Whoever stands on a higher step of the floor beside it is as much closer to its top.
				high = maxf(high, _top_of(tuft, _shown[tuft]) * CARRIES * (1.0 - smoothstep(SLOPES.x, SLOPES.y, off)) - maxf(tuft.place.y - place.y, 0.0))
	return high


# How far above the floor a tuft ends, in tiles.
func _top_of(tuft: Garden.Tuft, shown: Shown) -> float:
	return maxf(_clump_high(shown), _fungus_high(tuft, shown) if shown.fungus > 0.0 else 0.0)


func _clump_high(shown: Shown) -> float:
	return lerpf(CLUMP_HIGH.x, CLUMP_HIGH.y, shown.pulp) if shown.pulp > 0.0 or shown.fungus > 0.0 else 0.0


func _fungus_high(tuft: Garden.Tuft, shown: Shown) -> float:
	return lerpf(HIGH.x, HIGH.y, pow(shown.fungus, 0.7)) * (1.0 + DIFFERS * _own(tuft, 1))


# Something about a tuft that is its own, from -1 to 1, and always the same.
static func _own(tuft: Garden.Tuft, which: int) -> float:
	return (hash(Vector2i(tuft.number + 50, which)) % 2001) / 1000.0 - 1.0


func _draw() -> void:
	for plot in scene_sim.plots:
		# First all that lies under it, then the tufts further back, and then those in front.
		for tuft in plot.tufts:
			_draw_clump(tuft, _shown.get(tuft))
		for row in range(2):
			for tuft in plot.tufts:
				if posmod(tuft.number, 2) != row:
					_draw_tuft(tuft, _shown.get(tuft), row == 0)


func _draw_clump(tuft: Garden.Tuft, shown: Shown) -> void:
	if shown == null:
		return
	var high := _clump_high(shown)
	if high <= 0.0:
		return
	var foot := (tuft.place + Vector2(0.0, 0.03)) * tile_render_size
	GardenPictures.stand(self, GardenPictures.Cell.PULP + posmod(tuft.number * 3, GardenPictures.DIFFERENT), foot, Vector2(CLUMP_HALF_WIDE, high / GardenPictures.PULP_HIGH) * tile_render_size)


func _draw_tuft(tuft: Garden.Tuft, shown: Shown, is_back: bool) -> void:
	if shown == null:
		return
	var foot := (tuft.place + Vector2(0.05 * _own(tuft, 2), 0.03 - (FURTHER_BACK if is_back else 0.0))) * tile_render_size
	var shade := Color.WHITE.darkened(DARKER if is_back else 0.0)
	var high := _fungus_high(tuft, shown)
	if shown.fungus > 0.005:
		var comes := smoothstep(0.0, 0.08, shown.fungus)
		if shown.fungus < 0.4:
			# It begins with thin threads that creep over the leaves.
			GardenPictures.stand(self, GardenPictures.Cell.THREADS, foot, Vector2(0.42, 0.3) * tile_render_size, Color(shade, (1.0 - shown.fungus / 0.4) * comes))
		var half := Vector2(lerpf(HALF_WIDE.x, HALF_WIDE.y, sqrt(shown.fungus)) * (1.0 + DIFFERS * _own(tuft, 3)), high / GardenPictures.FUNGUS_HIGH) * tile_render_size
		GardenPictures.stand(self, GardenPictures.Cell.FUNGUS + posmod(tuft.number, GardenPictures.DIFFERENT), foot, half, Color(shade, comes))
	if shown.mould > 0.005:
		var middle := foot - Vector2(0.06 * _own(tuft, 4), _top_of(tuft, shown) * lerpf(0.55, 0.45, shown.mould)) * tile_render_size
		var wide := lerpf(PATCH.x, PATCH.y, shown.mould)
		GardenPictures.draw(self, GardenPictures.Cell.MOULD + posmod(tuft.number * 5, GardenPictures.DIFFERENT), middle, Vector2(wide, minf(wide, maxf(high, 0.3) * 0.62)) * tile_render_size,
			Color(shade, lerpf(PATCH_SHOWS.x, PATCH_SHOWS.y, minf(shown.mould * 3.0, 1.0)) * smoothstep(0.0, 0.05, shown.mould)))


# The pieces of leaves that somebody has laid there.
func _draw_leaves() -> void:
	var corners := PackedVector2Array()
	var places := PackedVector2Array()
	var colours := PackedColorArray()
	for plot in scene_sim.plots:
		var on: Dictionary[Garden.Tuft, int] = {}
		for leaf in plot.leaves:
			if leaf.snippet == null:
				continue
			var below: int = on.get(leaf.tuft, 0)  # So many lie on this tuft already.
			on[leaf.tuft] = below + 1
			var shape := SnippetShape.of(leaf.snippet)
			var size := LEAF_SMALLER * lerpf(1.0, CHEWED_TO, leaf.chewed)
			var shown: Shown = _shown.get(leaf.tuft)
			var high := (_top_of(leaf.tuft, shown) if shown != null else 0.0) + 0.06 + below * 0.1
			var turned := LEANS * sin(leaf.snippet.number * 2.1 + leaf.snippet.moon.x * 9.0 + leaf.tuft.number)
			# A half-moon lies on its straight side.
			var upright := -signf(leaf.snippet.moon.y) if leaf.snippet.is_half_moon else 1.0
			var there := Transform2D(turned, Vector2(size, size * 0.8 * upright), 0.0, leaf.place - Vector2(0.0, high))
			# At the ends of a garden it lies on the floor, and not in it.
			var lowest := -INF
			for corner in shape.corners:
				lowest = maxf(lowest, (there * corner).y)
			there.origin.y -= maxf(lowest - leaf.tuft.place.y - SINKS, 0.0)
			var from := colours.size()
			SnippetRenderer.add_piece(shape, there, tile_render_size, 0.0, corners, places, colours)
			for i in range(from, colours.size()):
				var plain := colours[i]
				colours[i] = Color(plain.lerp(plain * CHEWED_COLOUR, leaf.chewed), plain.a)
	SnippetRenderer.put(_leaves.get_canvas_item(), corners, places, colours)
