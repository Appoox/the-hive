# game/ant_renderer.gd
# Draws the ants of one scene (DESIGN.md §15 item 10, §11.3): a near-black
# silhouette, rigid, turned to the surface it stands on and flipped to the way
# it faces. Each frame blends between the last two ticks, so ants move
# smoothly at any frame rate (§3.1).
#
# One node draws every ant of its scene, rather than a node per ant: ants are
# data (CLAUDE.md hard rule 6), and a colony of 80 is 80 small drawings, not 80
# nodes.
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
# Legs as [hip x, hip height, knee x, knee height, foot x]; feet are on the
# ground. The knees rise above the body, so the legs read as bent legs rather
# than sticks under it. Three on the near side, then three on the far side,
# lower and set apart from the near ones, so all six show in silhouette.
const LEGS: Array[Array] = [
	[0.20, 0.24, 0.34, 0.42, 0.50],    # near front
	[0.11, 0.24, 0.06, 0.42, 0.02],    # near middle
	[0.02, 0.24, -0.16, 0.42, -0.40],  # near hind
	[0.18, 0.24, 0.30, 0.38, 0.40],    # far front
	[0.09, 0.24, 0.12, 0.38, 0.14],    # far middle
	[0.00, 0.24, -0.20, 0.38, -0.48],  # far hind
]
# Antennae as [base x, base height, elbow x, elbow height, tip x, tip height]:
# bent at the elbow, as an ant's are.
const ANTENNAE: Array[Array] = [
	[0.43, 0.36, 0.49, 0.51, 0.64, 0.47],
	[0.41, 0.37, 0.45, 0.50, 0.60, 0.49],
]
# Leg and antenna thickness, in body lengths.
const LEG_WIDTH := 0.035
const ANTENNA_WIDTH := 0.025
# The thinnest line drawn, in pixels, so legs stay visible on a small ant.
const MIN_LINE_PX := 1.0
# Points round each body part: enough to look round at the sizes drawn.
const ELLIPSE_POINTS := 20

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SceneSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# The ant's length in tiles, and its colour: the owning view's exports.
var body_length: float = 0.0
var colour := Color.BLACK

# A unit circle, built once and scaled into each body part.
var _circle := PackedVector2Array()


func _init() -> void:
	for i in range(ELLIPSE_POINTS):
		_circle.append(Vector2.from_angle(TAU * i / ELLIPSE_POINTS))


# Ants move every tick and are blended every frame, so the drawing is out of
# date every frame.
func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if scene_sim == null:
		return
	var length_px := body_length * tile_render_size
	if length_px <= 0.0:
		return
	var fraction := Engine.get_physics_interpolation_fraction()
	for ant in scene_sim.ants:
		_draw_ant(_blended_pose(ant, fraction), length_px)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# The ant as drawn this frame: blended from its pose just before the latest
# tick to its pose now, by how far this frame is through the next tick. The
# drawing runs one tick behind the sim in exchange for smooth motion at any
# frame rate (DESIGN.md §3.1).
func _blended_pose(ant: Ant, fraction: float) -> AntPose:
	var current := AntPose.of(ant)
	var previous := driver.previous_pose(ant.id)
	if previous == null:
		return current
	return previous.blended_to(current, fraction)


func _draw_ant(pose: AntPose, length_px: float) -> void:
	# Local space has the ant's feet at the origin, +x the way along the
	# surface it faces and -y away from the ground (screen y grows downward),
	# in pixels. Turning screen-up onto the normal makes +x the outline's own
	# direction, because the outline keeps the ground on its right
	# (sim/surface.gd). An x scale of `facing` then flips the drawing to face
	# the other way, squashing it through zero width while the ant turns round.
	#
	# Shapes are scaled to pixels here, not by the transform, because
	# antialiased lines feather by about a pixel of their own local space: a
	# transform scaled up to body size would blur every edge.
	draw_set_transform(pose.position * tile_render_size, pose.normal.angle() + PI / 2.0, Vector2(pose.facing, 1.0))
	var leg_width := maxf(LEG_WIDTH * length_px, MIN_LINE_PX)
	var antenna_width := maxf(ANTENNA_WIDTH * length_px, MIN_LINE_PX)
	for leg in LEGS:
		var leg_points := PackedVector2Array([
			_point(leg[0], leg[1], length_px),
			_point(leg[2], leg[3], length_px),
			_point(leg[4], 0.0, length_px),
		])
		draw_polyline(leg_points, colour, leg_width, true)
	for antenna in ANTENNAE:
		var antenna_points := PackedVector2Array([
			_point(antenna[0], antenna[1], length_px),
			_point(antenna[2], antenna[3], length_px),
			_point(antenna[4], antenna[5], length_px),
		])
		draw_polyline(antenna_points, colour, antenna_width, true)
	for part in BODY_PARTS:
		var outline := _ellipse(_point(part[0], part[1], length_px), Vector2(part[2], part[3]) * length_px)
		draw_colored_polygon(outline, colour)
		# Filled polygons are not antialiased. A hairline antialiased edge on
		# top stops small, turning shapes from shimmering.
		outline.append(outline[0])
		draw_polyline(outline, colour, MIN_LINE_PX, true)


# A point of the silhouette, from body lengths to local pixels.
func _point(x: float, height: float, length_px: float) -> Vector2:
	return Vector2(x, -height) * length_px


func _ellipse(centre: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for unit in _circle:
		points.append(centre + unit * radii)
	return points
