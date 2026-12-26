# game/resin_renderer.gd
# Draws the resin (Resin, DESIGN.md §4.9): on the surface how it runs down the bark of the pine, and in the nest what hangs from the ceiling
# above the stores. And in both what somebody has let go of. On the pine one sees what has hurt it, too.
class_name ResinRenderer
extends Node2D

# How large a drop is, from the middle to the side, in tiles, and how far up the bark it has run down.
const RADIUS := 0.24
const RUNS_FROM := 1.5
# How large the stub of a broken branch is, and the place where beetles have been at it, from the middle to the side.
const STUB := 0.62
const BORED := 0.62
# What these look like is in a picture that tools/draw_art.gd has drawn: a stub above beetle holes, on the left for resin that runs down the
# map, and on the right for resin that runs up.
const WOUNDS := preload("res://game/pictures/wounds.png")
const WOUND_CELL := 256
const LYING := 0.15
const HANGING := 0.21
# How much of its tip is stuck to the ceiling, for every tile of its radius.
const STUCK := 0.45
# Where they hang above a store, in tiles to the side of its middle, one after the other. And how far down from there it looks for the ceiling.
const ABOVE_STORE: Array[float] = [-0.55, 0.6, -1.2, 1.25]
const CEILING_STEP := 0.05
const CEILING_FURTHEST := 3.0
# It is drawn anew so often, in seconds.
const EVERY := 0.25

# Set by the owning view before this enters the tree.
var scene_sim: SceneSim
var tile_render_size: float = 0.0

var _wait := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		queue_redraw()


func _draw() -> void:
	for lump in scene_sim.lumps:
		ResinShape.draw(self, (lump - Vector2(0.0, LYING * 0.7 if scene_sim is NestSim else 0.0)) * tile_render_size, LYING * tile_render_size, Vector2.DOWN)
	if scene_sim is NestSim:
		for store in (scene_sim as NestSim).stores:
			for i in range(mini(store.resin.size(), ABOVE_STORE.size())):
				var hangs := _ceiling_above(store.place + Vector2(ABOVE_STORE[i], 0.0))
				if hangs != Vector2.INF:
					var below := ResinShape.size_of(HANGING, store.resin[i]) * (ResinShape.TIP - STUCK)
					ResinShape.draw(self, (hangs + Vector2(0.0, below)) * tile_render_size, HANGING * tile_render_size, Vector2.DOWN, store.resin[i])
		return
	var surface := scene_sim as SurfaceSim
	for trunk in surface.trunks:
		if trunk.kind != Trunk.Kind.PINE:
			continue
		for wound in surface.wounds:
			var down := (wound.place - trunk.middle).normalized()
			var from := (wound.place - down * RUNS_FROM) * tile_render_size
			# When it has closed one still sees for a while where it has been.
			var seen := clampf(1.0 + wound.left / Resin.SCAR_LASTS, 0.0, 1.0) if not wound.is_open() else 1.0
			_draw_wound(wound, from, down, seen)
			# It comes out at the lower edge.
			ResinShape.draw_run(self, from + down * STUB * 0.6 * tile_render_size, wound.place * tile_render_size, RADIUS * tile_render_size, not wound.is_open(), seen)
			if wound.drop > 0.05:
				ResinShape.draw(self, wound.place * tile_render_size, RADIUS * sqrt(wound.drop) * tile_render_size, down)


func _draw_wound(wound: Resin.Wound, from: Vector2, down: Vector2, seen: float) -> void:
	var flows := 1.0 if down.y >= 0.0 else -1.0
	var half := Vector2.ONE * (STUB if wound.by == Resin.By.BRANCH else BORED) * tile_render_size * (0.9 + 0.05 * (wound.number % 5))
	draw_set_transform(from, down.angle() - flows * PI / 2.0)
	draw_texture_rect_region(WOUNDS, Rect2(-half, half * 2.0), Rect2(0 if flows > 0.0 else WOUND_CELL, 0 if wound.by == Resin.By.BRANCH else WOUND_CELL, WOUND_CELL, WOUND_CELL),
		Color(1.0, 1.0, 1.0, seen))
	draw_set_transform_matrix(Transform2D.IDENTITY)


# Where the ceiling is above a place, or Vector2.INF if there is none near.
func _ceiling_above(place: Vector2) -> Vector2:
	var terrain := (scene_sim as NestSim).terrain
	var up := 0.0
	while up < CEILING_FURTHEST:
		up += CEILING_STEP
		if terrain.is_solid(terrain.cell_at(place - Vector2(0.0, up))):
			return place - Vector2(0.0, up - CEILING_STEP) if up > CEILING_STEP * 2.0 else Vector2.INF
	return Vector2.INF
