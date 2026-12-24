# game/ant_renderer.gd
# Draws the ants of one scene (DESIGN.md §15 item 10, §11.3): a near-black
# silhouette, rigid, turned to the surface it stands on and flipped to the way
# it faces. Each frame blends between the last two ticks, so ants move
# smoothly at any frame rate (§3.1).
#
# In the nest ants are seen from the side, on the surface from above. The two have a
# silhouette each.
#
# One node draws every ant of its scene, rather than a node per ant: ants are
# data (CLAUDE.md hard rule 6), and a colony of 80 is 80 small drawings, not 80
# nodes. Each silhouette is made once for the size it has on screen, as one mesh
# (Silhouette), and then drawn wherever an ant is. Ants out of view are not drawn.
class_name AntRenderer
extends Node2D

# The silhouette, in body lengths. The ant faces +x and stands on the surface,
# with height measured away from the ground. This is the placeholder drawing
# (DESIGN.md §11.3: coloured shapes, no final art), standing in for a sprite,
# so its numbers are shape rather than tuning. The ant's size and colour are
# exports on the nest view.
#
# Body parts as ellipses: [centre x, centre height, half length, half height].
# Each tapers at its ends, so the body pinches where two meet: at the neck, and
# at the narrow waist that makes an ant read as an ant.
const BODY_PARTS: Array[Array] = [
	[0.37, 0.31, 0.10, 0.085],   # head
	[0.10, 0.29, 0.17, 0.075],   # thorax
	[-0.07, 0.28, 0.04, 0.035],  # waist
	[-0.27, 0.31, 0.21, 0.13],   # abdomen
]
# Legs as [hip x, hip height, knee x, knee height, foot x, tripod]; feet are on
# the ground. The knees rise above the body, so the legs read as bent legs
# rather than sticks under it. Three on the near side, then three on the far
# side, lower and set apart from the near ones, so all six show in silhouette.
#
# Tripod is 0 or 1: an ant walks on two alternating tripods, front and hind of
# one side with the middle of the other. In each of the two leg frames, one
# tripod's feet reach forward and the other's back (DESIGN.md §11.3).
const LEGS: Array[Array] = [
	[0.20, 0.24, 0.34, 0.42, 0.50, 0],    # near front
	[0.11, 0.24, 0.06, 0.42, 0.02, 1],    # near middle
	[0.02, 0.24, -0.16, 0.42, -0.40, 0],  # near hind
	[0.18, 0.24, 0.29, 0.38, 0.45, 1],    # far front
	[0.09, 0.24, 0.12, 0.38, 0.07, 0],    # far middle
	[0.00, 0.24, -0.21, 0.38, -0.45, 1],  # far hind
]
# How far a foot moves between the two leg frames, in body lengths. Knees move
# half as far.
const STEP_SHIFT := 0.06
# Antennae as [base x, base height, elbow x, elbow height, tip x, tip height]:
# bent at the elbow, as an ant's are.
const ANTENNAE: Array[Array] = [
	[0.43, 0.36, 0.49, 0.51, 0.64, 0.47],
	[0.41, 0.37, 0.45, 0.50, 0.60, 0.49],
]
# The crumb an ant carries, held out in front of its head: [centre x, centre
# height, radius].
const CRUMB: Array[float] = [0.54, 0.30, 0.13]
# A larva that it carries: how long and how thick it is there when it is grown, both as
# halves. A younger one is smaller.
const LARVA_LOAD := Vector2(0.4, 0.2)
const SMALLEST_LARVA_LOAD := 0.45
# The same ant seen from above, facing +x: body parts as [centre x, half length, half
# width], all of them on its middle line.
const BODY_PARTS_FROM_ABOVE: Array[Array] = [
	[0.37, 0.10, 0.095],   # head
	[0.12, 0.17, 0.06],    # thorax
	[-0.06, 0.04, 0.03],   # waist
	[-0.28, 0.21, 0.125],  # abdomen
]
# Legs as [hip x, hip y, knee x, knee y, foot x, foot y, tripod], those of one side.
# The other side's are the same mirrored, with the tripods the other way round.
const LEGS_FROM_ABOVE: Array[Array] = [
	[0.20, 0.04, 0.31, 0.21, 0.47, 0.32, 0],    # front
	[0.12, 0.05, 0.12, 0.27, 0.06, 0.43, 1],    # middle
	[0.04, 0.04, -0.11, 0.23, -0.36, 0.38, 0],  # hind
]
# One antenna as [base x, base y, elbow x, elbow y, tip x, tip y].
const ANTENNA_FROM_ABOVE: Array[float] = [0.44, 0.04, 0.53, 0.16, 0.68, 0.13]
# Leg and antenna thickness, in body lengths.
const LEG_WIDTH := 0.035
const ANTENNA_WIDTH := 0.025
# The thinnest line drawn, in pixels, so legs stay visible on a small ant.
const MIN_LINE_PX := 1.0
# The bob is drawn in this many steps, too small to see. There is a silhouette for each.
const LIFT_STEPS := 6
# Points round each body part: enough to look round at the sizes drawn.
const ELLIPSE_POINTS := 20
# The player's ant is marked in a colour that nothing else has (DESIGN.md §7.4): an
# edge all round it, so wide in body lengths but never less than so many pixels, and,
# if it is drawn too small for that to be seen, a ring of this many pixels.
const MARK_WIDTH := 0.035
const MIN_MARK_PX := 2.5
const RING_BELOW_PX := 45.0
const RING_RADIUS_PX := 26.0
const RING_WIDTH_PX := 4.0
# On the surface a notch beside that edge points home, to the nearest entrance: ants keep
# track of where their nest lies (DESIGN.md §7.4). Where it starts and ends, from the
# ant's middle, how far its back is dented, and half its width, in body lengths. It is
# beyond the feet and whatever the ant carries, so that nothing hides it, and much
# longer than it is wide, so that there is no doubt which way it points.
const NOTCH_FROM := 0.72
const NOTCH_TO := 1.08
const NOTCH_DENT := 0.1
const NOTCH_HALF_WIDTH := 0.115
# It is for when that entrance is out of sight. It fades in while that goes this far off
# the screen, in tiles.
const NOTCH_FADE := 1.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SceneSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The ant's length in tiles, and its colour: the owning view's exports.
var body_length: float = 0.0
var colour := Color.BLACK
var crumb_colour := Color.WHITE
var spoil_colour := Color.WHITE
var larva_colour := Color.WHITE
var mark_colour := Color.WHITE
# The leg flicker and the bob, also the owning view's exports: tiles crawled
# per leg frame, the bob's full height in tiles, and the speed in tiles per
# second at which the bob reaches it. A stride of 0 turns both off.
var leg_flicker_stride: float = 0.0
var bob_height: float = 0.0
var bob_full_speed: float = 1.0
# The speed a digging ant's legs and body move at, on the spot: the same
# flicker and bob as crawling at this many tiles per second. Another export.
var dig_work_speed: float = 0.0

# A unit circle, built once and scaled into each body part.
static var _circle := _unit_circle()
# How far each ant has crawled and how fast, as drawn, by ant id, with digging
# counted as crawling on the spot. Presentation state only: it drives the leg
# flicker and the bob, never the sim.
var _gaits: Dictionary[int, Gait] = {}
# This frame's ants, worked out in _process and drawn in _draw.
var _drawn: Array[DrawnAnt] = []
# The silhouettes made so far, and the length in pixels they were made for. By scene, leg
# frame, step of the bob, and whether it is the fatter one that shows as an edge.
var _meshes: Dictionary[Vector4i, ArrayMesh] = {}
var _notch: ArrayMesh
var _meshes_length_px := 0.0


class Gait:
	var last_position: Vector2
	var distance := 0.0  # tiles crawled
	var speed := 0.0     # tiles per second

	func _init(start: Vector2) -> void:
		last_position = start


class DrawnAnt:
	var pose: AntPose
	var leg_frame: int  # 0 or 1
	var lift: float     # the bob, in tiles
	var carried: Ant.Carried
	var larva_size := 0.0  # of the larva it carries, as a share of a grown one
	var is_marked: bool  # the player's

	func _init(ant_pose: AntPose, frame: int, lift_tiles: float, in_its_jaws: Ant.Carried, is_possessed: bool) -> void:
		pose = ant_pose
		leg_frame = frame
		lift = lift_tiles
		carried = in_its_jaws
		is_marked = is_possessed


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.


# Works out each ant's pose, leg frame and bob for this frame. Ants move every
# tick and are blended every frame, so the drawing is out of date every frame.
#
# Distance and speed are measured on the drawn, blended position, which moves
# evenly from frame to frame, rather than on the sim's, which jumps once a
# tick.
func _process(delta: float) -> void:
	_drawn.clear()
	if scene_sim == null:
		return
	var marked: DrawnAnt = null
	# Rebuilt each frame, so an ant that has gone leaves nothing behind.
	var gaits: Dictionary[int, Gait] = {}
	for ant in scene_sim.ants:
		var pose := driver.drawn_pose(ant)
		var gait: Gait = _gaits.get(ant.id)
		if gait == null:
			gait = Gait.new(pose.position)
		var moved := gait.last_position.distance_to(pose.position)
		if ant.digging:
			moved = maxf(moved, dig_work_speed * delta)
		gait.distance += moved
		gait.speed = moved / delta if delta > 0.0 else 0.0
		gait.last_position = pose.position
		gaits[ant.id] = gait
		var drawn := DrawnAnt.new(pose, _leg_frame(gait), _lift(gait), ant.carried,
			ant.id == driver.world.possessed_id)
		if ant.carried == Ant.Carried.LARVA:
			drawn.larva_size = lerpf(SMALLEST_LARVA_LOAD, 1.0, driver.world.colony.growth_share(ant.larva))
		if drawn.is_marked:
			marked = drawn
		else:
			_drawn.append(drawn)
	# Over all the others, so that no crowd hides it.
	if marked != null:
		_drawn.append(marked)
	_gaits = gaits
	queue_redraw()


func _draw() -> void:
	# How much the camera magnifies this drawing. Silhouettes are made at the size
	# they have on screen, then scaled back down by this when they are drawn.
	var zoom := get_canvas_transform().get_scale().x
	var length_px := body_length * tile_render_size * zoom
	if length_px <= 0.0:
		return
	if length_px != _meshes_length_px:
		_meshes.clear()
		_notch = null
		_meshes_length_px = length_px
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	view = Rect2(view.position / tile_render_size, view.size / tile_render_size)
	for drawn in _drawn:
		if not view.grow(body_length).has_point(drawn.pose.position):
			continue
		_place(drawn.pose, zoom)
		if drawn.is_marked:
			# First the same shape a little fatter, which shows all round it.
			draw_mesh(_mesh(drawn, true), null, Transform2D.IDENTITY, mark_colour)
			if length_px < RING_BELOW_PX:
				draw_arc(Vector2.ZERO, RING_RADIUS_PX, 0.0, TAU, ELLIPSE_POINTS * 2, mark_colour, RING_WIDTH_PX, true)
		draw_mesh(_mesh(drawn, false), null, Transform2D.IDENTITY, colour)
		if drawn.carried != Ant.Carried.NOTHING:
			_draw_load(drawn, length_px)
		if drawn.is_marked and drawn.pose.scene_id == SceneSim.SceneId.SURFACE:
			_draw_notch(drawn.pose, view, zoom)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# Local space has the ant's feet at the origin and +x the way it faces, in pixels.
#
# In the nest -y is away from the ground (screen y grows downward). Turning screen-up
# onto the normal makes +x the outline's own direction, because the outline keeps the
# ground on its right (sim/surface.gd). An x scale of `facing` then flips the drawing
# to face the other way, squashing it through zero width while the ant turns round. A
# y scale of `height` does the same for an ant that rolls over on its way to a
# surface that faces its own.
#
# On the surface, seen from above, there is no ground to stand on: the ant is only
# turned the way it goes.
#
# Shapes are in pixels and not scaled up by the transform, because their edges fade out
# over a pixel of their own local space: a transform scaled up to body size would blur
# every edge. The camera's zoom is such a scale too, so it is divided out here and is
# in the shapes' size instead.
func _place(pose: AntPose, zoom: float) -> void:
	if pose.scene_id == SceneSim.SceneId.NEST:
		draw_set_transform(pose.position * tile_render_size, pose.normal.angle() + PI / 2.0, Vector2(pose.facing, pose.height) / zoom)
	else:
		draw_set_transform(pose.position * tile_render_size, pose.bearing, Vector2.ONE / zoom)


# The legs switch frame every leg_flicker_stride tiles crawled, so they
# flicker faster the faster the ant goes, and hold still when it stops, unless
# it is digging.
func _leg_frame(gait: Gait) -> int:
	if leg_flicker_stride <= 0.0:
		return 0
	return posmod(floori(gait.distance / leg_flicker_stride), 2)


# The body rises and settles once per leg frame, low as the feet switch and
# highest between, so the bob keeps time with the legs. Its height scales
# with speed (DESIGN.md §11.3), so a slow crawl barely bobs and a standing ant
# not at all, unless it is digging.
func _lift(gait: Gait) -> float:
	if leg_flicker_stride <= 0.0 or bob_full_speed <= 0.0:
		return 0.0
	var step := fposmod(gait.distance, leg_flicker_stride) / leg_flicker_stride
	var speed_share := clampf(gait.speed / bob_full_speed, 0.0, 1.0)
	return bob_height * speed_share * sin(PI * step)


# The silhouette of an ant as it is drawn now, or, with `is_edge`, the fatter one behind
# it that marks the player's.
func _mesh(drawn: DrawnAnt, is_edge: bool) -> ArrayMesh:
	var is_from_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE
	var lift_step := roundi(drawn.lift / bob_height * LIFT_STEPS) if bob_height > 0.0 and not is_from_above else 0
	var key := Vector4i(drawn.pose.scene_id, drawn.leg_frame, lift_step, 1 if is_edge else 0)
	if not _meshes.has(key):
		var edge := maxf(MARK_WIDTH * _meshes_length_px, MIN_MARK_PX) if is_edge else 0.0
		var shape := Silhouette.new()
		if is_from_above:
			_shape_from_above(shape, drawn.leg_frame, edge, _meshes_length_px)
		else:
			_shape_from_the_side(shape, drawn.leg_frame, bob_height * lift_step / LIFT_STEPS / body_length, edge)
		_meshes[key] = shape.to_mesh()
	return _meshes[key]


# `lift` is the bob, in body lengths. Everything above the ground rises with it; the
# feet stay planted, so the legs stretch. `edge` pixels are added all round.
func _shape_from_the_side(shape: Silhouette, leg_frame: int, lift: float, edge: float) -> void:
	var length_px := _meshes_length_px
	for leg in LEGS:
		# In each leg frame one tripod reaches forward and the other back.
		var reach: float = STEP_SHIFT if leg[5] == leg_frame else -STEP_SHIFT
		shape.add_line(PackedVector2Array([_point(leg[0], leg[1] + lift, length_px),
			_point(leg[2] + reach * 0.5, leg[3] + lift, length_px), _point(leg[4] + reach, 0.0, length_px)]),
			_line_width(LEG_WIDTH, edge, length_px))
	for antenna in ANTENNAE:
		shape.add_line(PackedVector2Array([_point(antenna[0], antenna[1] + lift, length_px),
			_point(antenna[2], antenna[3] + lift, length_px), _point(antenna[4], antenna[5] + lift, length_px)]),
			_line_width(ANTENNA_WIDTH, edge, length_px))
	for part in BODY_PARTS:
		var centre := _point(part[0], part[1] + lift, length_px)
		shape.add_shape(ellipse(centre, Vector2(part[2], part[3]) * length_px + Vector2(edge, edge)), centre)


# An ant seen from above, standing still, as a sign: white, and `length_px` long.
static func sign_from_above(length_px: float) -> ArrayMesh:
	var shape := Silhouette.new()
	_shape_from_above(shape, 0, 0.0, length_px)
	return shape.to_mesh()


static func _shape_from_above(shape: Silhouette, leg_frame: int, edge: float, length_px: float) -> void:
	for side: float in [1.0, -1.0]:
		var across := Vector2(1.0, side) * length_px
		for leg in LEGS_FROM_ABOVE:
			var tripod: int = leg[6] if side > 0.0 else 1 - leg[6]
			var reach: float = STEP_SHIFT if tripod == leg_frame else -STEP_SHIFT
			shape.add_line(PackedVector2Array([Vector2(leg[0], leg[1]) * across, Vector2(leg[2] + reach * 0.5, leg[3]) * across,
				Vector2(leg[4] + reach, leg[5]) * across]), _line_width(LEG_WIDTH, edge, length_px))
		var antenna := ANTENNA_FROM_ABOVE
		shape.add_line(PackedVector2Array([Vector2(antenna[0], antenna[1]) * across, Vector2(antenna[2], antenna[3]) * across,
			Vector2(antenna[4], antenna[5]) * across]), _line_width(ANTENNA_WIDTH, edge, length_px))
	for part in BODY_PARTS_FROM_ABOVE:
		var centre := Vector2(part[0], 0.0) * length_px
		shape.add_shape(ellipse(centre, Vector2(part[1], part[2]) * length_px + Vector2(edge, edge)), centre)


static func _line_width(in_body_lengths: float, edge: float, length_px: float) -> float:
	return maxf(in_body_lengths * length_px, MIN_LINE_PX) + edge * 2.0


# Points from an ant on the surface to the nearest entrance, unless that is on the
# screen. `view` is what is, in tiles.
func _draw_notch(pose: AntPose, view: Rect2, zoom: float) -> void:
	var home := (scene_sim as SurfaceSim).nearest_entrance(pose.position).place
	var out_of_sight := home.distance_to(home.clamp(view.position, view.end))
	if out_of_sight <= 0.0:
		return
	if _notch == null:
		var from := NOTCH_FROM * _meshes_length_px
		var to := NOTCH_TO * _meshes_length_px
		var half_width := NOTCH_HALF_WIDTH * _meshes_length_px
		var dent := from + NOTCH_DENT * _meshes_length_px
		var arrowhead := PackedVector2Array([Vector2(from, -half_width), Vector2(to, 0.0), Vector2(from, half_width), Vector2(dent, 0.0)])
		var shape := Silhouette.new()
		shape.add_shape(arrowhead, Vector2(lerpf(dent, to, 0.2), 0.0))
		_notch = shape.to_mesh()
	draw_set_transform(pose.position * tile_render_size, (home - pose.position).angle(), Vector2.ONE / zoom)
	draw_mesh(_notch, null, Transform2D.IDENTITY, Color(mark_colour, minf(out_of_sight / NOTCH_FADE, 1.0)))


# What it has in its jaws, a crumb or a lump of spoil: in front of the head, with an edge
# too if the ant has one.
func _draw_load(drawn: DrawnAnt, length_px: float) -> void:
	var is_from_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE
	var centre := _point(CRUMB[0], 0.0 if is_from_above else CRUMB[1] + drawn.lift / body_length, length_px)
	var radius := CRUMB[2] * length_px
	if drawn.carried == Ant.Carried.LARVA:
		# Held by its middle, across the way the ant goes as seen from above.
		var half := (LARVA_LOAD if not is_from_above else Vector2(LARVA_LOAD.y, LARVA_LOAD.x)) * drawn.larva_size * length_px
		var edge := Vector2.ONE * maxf(MARK_WIDTH * length_px, MIN_MARK_PX)
		if drawn.is_marked:
			draw_texture_rect(CrumbTexture.get_texture(), Rect2(centre - half - edge, (half + edge) * 2.0), false, mark_colour)
		draw_texture_rect(CrumbTexture.get_texture(), Rect2(centre - half, half * 2.0), false, larva_colour)
		return
	if drawn.is_marked:
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(centre, radius + maxf(MARK_WIDTH * length_px, MIN_MARK_PX)), false, mark_colour)
	draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(centre, radius), false,
		crumb_colour if drawn.carried == Ant.Carried.FOOD else spoil_colour)


# A point of the silhouette, from body lengths to local pixels.
func _point(x: float, height: float, length_px: float) -> Vector2:
	return Vector2(x, -height) * length_px


# The outline of a body part. The queen is made of these too (QueenRenderer).
static func ellipse(centre: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for unit in _circle:
		points.append(centre + unit * radii)
	return points


static func _unit_circle() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(ELLIPSE_POINTS):
		points.append(Vector2.from_angle(TAU * i / ELLIPSE_POINTS))
	return points
