# game/ant_shape.gd
# The shape of an ant and how it moves (DESIGN.md §11.3, §15.4), as meshes for AntRenderer to
# draw: walking, standing, digging and turning round, from the side and from above.
#
# An ant is told in space: how far ahead each point is, how high, and how far to the side. So
# it can be drawn from any side, and an ant that turns round in the nest is seen from the
# front on its way instead of flipping over like a sheet of paper. This is a placeholder
# (coloured shapes, no final art), so its numbers are shape and not tuning.
#
# All of it is in body lengths, with the ant facing +x and its feet at height 0. A mesh is
# made when it is first needed, for the size that ants have on screen, and kept.
class_name AntShape
extends RefCounted

# What an ant is doing, as far as it can be seen.
enum Pose { WALK, REST, DIG }

# Body parts: how far ahead its middle is, how high, and half its length, height and width.
# Each tapers at its ends, so the body pinches where two meet: at the neck, and at the narrow
# waist that makes an ant read as an ant.
const HEAD: Array[float] = [0.37, 0.31, 0.10, 0.085, 0.095]
const BODY: Array[Array] = [
	[0.11, 0.29, 0.17, 0.075, 0.06],    # thorax
	[-0.065, 0.28, 0.04, 0.035, 0.03],  # waist
	[-0.275, 0.31, 0.21, 0.13, 0.125],  # abdomen
]
# A soldier is a little longer, and its head and jaws are much larger, as those of real ones
# are. So it can be told from a worker, and is seen to be the one that bites.
const SOLDIER_HEAD: Array[float] = [0.40, 0.33, 0.155, 0.13, 0.15]
const SOLDIER_LENGTH := 1.12
const SOLDIER_JAWS := 1.6
const SOLDIER_JAWS_AHEAD := 0.07
# LEAF-CUTTERS (Choice.Ants) have a head like a heart, with a round lobe to each side of the back of it, longer legs, a rather small hind part behind a waist with two knots, and spines that stand up from
# them: three pairs on the thorax, and one at the back of the head. The lobes are parts with a sixth number: how far to the side they are.
const CUTTER_BODY: Array[Array] = [
	[0.12, 0.295, 0.15, 0.07, 0.06],
	[-0.045, 0.285, 0.035, 0.04, 0.033],
	[-0.105, 0.29, 0.035, 0.046, 0.042],
	[-0.26, 0.315, 0.155, 0.12, 0.115],
]
const CUTTER_HEAD: Array[float] = [0.365, 0.32, 0.105, 0.1, 0.12]
const CUTTER_LOBE: Array[float] = [0.292, 0.362, 0.072, 0.066, 0.062, 0.062]
const CUTTER_SOLDIER_HEAD: Array[float] = [0.415, 0.345, 0.16, 0.15, 0.185]
const CUTTER_SOLDIER_LOBE: Array[float] = [0.3, 0.42, 0.115, 0.105, 0.1, 0.095]
const CUTTER_LEGS: Array[Array] = [
	[Vector3(0.21, 0.245, 0.04), Vector3(0.375, 0.455, 0.23), Vector3(0.535, 0.0, 0.36)],
	[Vector3(0.12, 0.245, 0.05), Vector3(0.07, 0.475, 0.3), Vector3(0.02, 0.0, 0.48)],
	[Vector3(0.03, 0.245, 0.04), Vector3(-0.19, 0.455, 0.255), Vector3(-0.465, 0.0, 0.42)],
]
# A YOUNG QUEEN has the body that QueenRenderer draws in the nest while she is still slender, so she looks the same outside as below the ground (see _queen_body). Her feet stand further to the side than they
# seem to from there, by so much, or from above one would hardly see her legs. Until v0.14.3 she was a large worker outside, and another ant as soon as she was in her hole.
const QUEEN_FEET_ASIDE := 1.55
# How light her parts are in their middle and at their edge, as shares of the colour that she has.
const QUEEN_LIGHT := Vector2(1.12, 0.62)
# From their root to their tip.
const SPINES: Array[Array] = [
	[Vector3(0.22, 0.345, 0.03), Vector3(0.272, 0.46, 0.066)],
	[Vector3(0.115, 0.355, 0.032), Vector3(0.1, 0.485, 0.072)],
	[Vector3(0.005, 0.33, 0.03), Vector3(-0.078, 0.455, 0.068)],
	[Vector3(0.275, 0.41, 0.055), Vector3(0.235, 0.49, 0.09)],
]
const SPINE_WIDTH := 0.021
# How light their parts are in their middle and at their edge, and their legs and whatever else is thin, as shares of the colour that they have. The middle of what is lit lies a little higher.
const CUTTER_LIGHT := Vector2(1.18, 0.66)
const CUTTER_HIND_LIGHT := Vector2(1.0, 0.5)
const CUTTER_THIN_LIGHT := 0.66
const LIT_HIGHER := 0.3
# One side's legs, front, middle and hind: hip, knee and foot as (ahead, height, to the side).
# The knees rise above the body, so the legs read as bent legs rather than sticks under it.
const LEGS: Array[Array] = [
	[Vector3(0.20, 0.24, 0.04), Vector3(0.345, 0.41, 0.21), Vector3(0.48, 0.0, 0.32)],
	[Vector3(0.115, 0.24, 0.05), Vector3(0.07, 0.42, 0.27), Vector3(0.03, 0.0, 0.43)],
	[Vector3(0.03, 0.24, 0.04), Vector3(-0.165, 0.41, 0.23), Vector3(-0.4, 0.0, 0.38)],
]
# One feeler, bent at the elbow as an ant's are, and how far its tip swings.
const FEELER: Array[Vector3] = [Vector3(0.43, 0.36, 0.035), Vector3(0.505, 0.505, 0.12), Vector3(0.64, 0.475, 0.115)]
const FEELER_SWING := 0.05
# One half of its jaws, from the head to the tip, and how far they open.
const JAW: Array[Vector3] = [Vector3(0.45, 0.285, 0.03), Vector3(0.51, 0.27, 0.05), Vector3(0.545, 0.262, 0.012)]
const JAW_OPEN := 0.05
# How high the middle is of what it carries in them.
const HELD_HEIGHT := 0.3
# From the side it is seen a little askew, so that the legs on the far side show beside the
# near ones, and a little shorter.
const OBLIQUE := 0.17
const FAR_IS_LOWER := 0.12
# How far to the side a foot is drawn in on its way forward, as a share.
const LIFTED_IN := 0.12

# WALKING. An ant steps with three legs at a time, front and hind of one side with the middle
# one of the other, while the other three stand still. The ground that it covers with one
# step of each, in tiles; the share of that during which a foot is on the ground; and how
# high it is lifted on its way forward. While a foot is on the ground it moves back under
# the body just as fast as the body moves on, so it stays where it is.
const CYCLE := 0.56
const ON_THE_GROUND := 0.56
const LIFT := 0.1
const WALK_FRAMES := 24
# How far the body rises between two steps.
const BOB := 0.022
# STANDING. The feet of the two threes are this far apart, and its feelers go round once in
# so many frames.
const STANCE := 0.05
const REST_FRAMES := 12
# DIGGING. It leans into the ground, by one of so many angles, bites, and rakes what has come
# loose back under its body with its front feet, one after the other.
const DIG_FRAMES := 12
const LEANS := 3
const LEAST_LEAN := 0.12
const MOST_LEAN := 0.6
# With its thorax so low its knees do not stand up as high over it as they would: only this
# high above the hip.
const LOW_KNEE := 0.13
# It turns round in this many steps, from facing one way to facing the other, and rolls over
# in this many, from upside down to upright. On the way there are fewer frames of its walk.
const YAWS := 8
const ROLLS := 6
const FRAMES_WHILE_TURNING := 4

# Leg, feeler and jaw thickness, in body lengths, and the thinnest line drawn, in pixels, so
# that legs stay visible on a small ant.
const LEG_WIDTH := 0.036
const FEELER_WIDTH := 0.024
const JAW_WIDTH := 0.028
const MIN_LINE_PX := 1.0
# Points round each body part: enough to look round at the sizes drawn.
const ELLIPSE_POINTS := 20
# So many meshes are made in one frame at most, or the picture would stick when a whole colony
# sets off. Beyond that an ant is drawn in its plainest pose for a moment.
const MOST_NEW := 4
# In a key, that it is without its legs, and that it is a leaf-cutter.
const WITHOUT_LEGS := 4
const CUTTER := 8
# And a young queen.
const QUEEN := 16

# How an ant lies to someone who looks on from anywhere, between the side and above: while the view tips over
# (Tipping). At either end of that it looks just like its mesh.
class Seen:
	# Where one body length ahead, up and to its right is seen, in pixels, and how much nearer to whoever looks
	# on that is, in body lengths.
	var ahead := Vector2.ZERO
	var up := Vector2.ZERO
	var aside := Vector2.ZERO
	var nearer := Vector3.ZERO
	# From the side it is seen a little askew (OBLIQUE, FAR_IS_LOWER): which way, and how much of that is left.
	var askew := Vector2.ZERO
	var from_side := 0.0

	# Where this point of the ant is seen, from its middle on the ground, in pixels.
	func at(point: Vector3) -> Vector2:
		var near := nearer.dot(point)
		return ahead * point.x + up * point.y * (1.0 + minf(near, 0.0) * FAR_IS_LOWER * from_side) + aside * point.z + askew * near * OBLIQUE * from_side

	# A part of its body, which is an ellipsoid, and so an ellipse from anywhere: as a transform from a circle
	# with a radius of 1. The part's own length lies along x in that, as nearly as it can.
	func part(of: Array, bob: float) -> Transform2D:
		var axes: Array[Vector2] = [ahead * float(of[2]), up * float(of[3]), aside * float(of[4])]
		var along := axes[0].normalized() if axes[0].length() > 0.1 * axes[1].length() else Vector2.RIGHT
		var across := along.orthogonal() * -1.0
		# What it measures along and across, and how much the one goes with the other.
		var long := 0.0
		var wide := 0.0
		var both := 0.0
		for axis in axes:
			long += axis.dot(along) * axis.dot(along)
			wide += axis.dot(across) * axis.dot(across)
			both += axis.dot(along) * axis.dot(across)
		var reach := sqrt(maxf(long, 1e-6))
		return Transform2D(along * reach + across * both / reach, across * sqrt(maxf(wide - both * both / (reach * reach), 1e-6)), at(Vector3(of[0], float(of[1]) + bob, AntShape.aside_of(of))))


# A worker's length on screen, in pixels, and in tiles. A new size drops every mesh, because
# they are made for one size.
var length_px := 0.0:
	set(new_length):
		if new_length != length_px:
			length_px = new_length
			_meshes.clear()
var length_tiles := 0.75

static var _circle := _unit_circle()
var _meshes: Dictionary[Vector4i, ArrayMesh] = {}
# What a young queen is made of, once it has been worked out.
static var _queens_body: Array[Array] = []
static var _queens_legs: Array[Array] = []
var _made := 0


# Which mesh an ant needs, as a key. `frame` counts within its pose. `yaw` is how far it has
# turned round, from 0 for facing +x to PI for facing the other way; `roll` how far it is from
# standing upright, up to PI for upside down; and `lean`, from 0 to 1, how steeply it digs.
static func look(is_from_above: bool, is_soldier: bool, pose: Pose, frame: int, yaw := 0.0, roll := 0.0, lean := 0.0, is_cutter := false, is_queen := false) -> Vector3i:
	var yaw_step := 0 if is_from_above else roundi(yaw / PI * YAWS)
	var roll_step := 0 if is_from_above else roundi(roll / PI * ROLLS)
	var lean_step := roundi(lean * (LEANS - 1)) if pose == Pose.DIG else 0
	if roll_step > 0:
		# In the air it holds its legs still, and only faces one way or the other.
		pose = Pose.REST
		frame = 0
		yaw_step = YAWS if yaw_step * 2 > YAWS else 0
		lean_step = 0
	elif yaw_step > 0 and yaw_step < YAWS:
		@warning_ignore("integer_division")
		var skipped := frames_in(pose) / FRAMES_WHILE_TURNING
		@warning_ignore("integer_division")
		frame = frame / skipped * skipped
	return Vector3i((1 if is_from_above else 0) + (2 if is_soldier else 0) + (QUEEN if is_queen else CUTTER if is_cutter else 0), pose * 100 + frame, (yaw_step * LEANS + lean_step) * (ROLLS + 1) + roll_step)


# The same look, but without its legs. On a slope those are drawn one by one (AntRenderer).
static func without_legs(of_look: Vector3i) -> Vector3i:
	return Vector3i(of_look.x | WITHOUT_LEGS, of_look.y, of_look.z)


static func frames_in(pose: Pose) -> int:
	match pose:
		Pose.WALK:
			return WALK_FRAMES
		Pose.REST:
			return REST_FRAMES
	return DIG_FRAMES


# A new frame begins.
func begin_frame() -> void:
	_made = 0


# The mesh for a look. `edge_px` is added all round, for the edge that marks the player's ant.
func mesh(of_look: Vector3i, edge_px := 0.0) -> ArrayMesh:
	var key := Vector4i(of_look.x, of_look.y, of_look.z, 1 if edge_px > 0.0 else 0)
	var found: ArrayMesh = _meshes.get(key)
	if found != null:
		return found
	if _made >= MOST_NEW:
		var view := _view(of_look)
		var plain := look(of_look.x & 1 == 1, of_look.x & 2 == 2, Pose.REST, 0, 0.0 if view.x * 2.0 <= PI else PI, 0.0, 0.0, of_look.x & CUTTER != 0)
		plain.x |= of_look.x & (WITHOUT_LEGS | QUEEN)
		found = _meshes.get(Vector4i(plain.x, plain.y, plain.z, key.w))
		if found != null:
			return found
	_made += 1
	var shape := Silhouette.new()
	_build(shape, of_look, edge_px)
	_meshes[key] = shape.to_mesh()
	return _meshes[key]


# Where it holds what it carries, in pixels, in the same space as its mesh.
func held_at(of_look: Vector3i) -> Vector2:
	return _seen(_held(of_look), of_look, _view(of_look))


# Where any point of it is, in the same space: ahead, height, and to the side, in body lengths.
func place_of(point: Vector3, of_look: Vector3i) -> Vector2:
	return _seen(point, of_look, _view(of_look))


# The same in space, in pixels: ahead, height, and to the side.
func held_in_space(of_look: Vector3i) -> Vector3:
	return _held(of_look) * _scale(of_look)


func _held(of_look: Vector3i) -> Vector3:
	return Vector3(JAW[2].x + (SOLDIER_JAWS_AHEAD if of_look.x & 2 == 2 else 0.0), HELD_HEIGHT + _bob(of_look), 0.0)


# Its legs, each as hip, knee and foot, in space, in pixels.
func legs(of_look: Vector3i) -> Array[PackedVector3Array]:
	var all: Array[PackedVector3Array] = []
	var bob := Vector3(0.0, _bob(of_look), 0.0)
	@warning_ignore("integer_division")
	var pose := of_look.y / 100 as Pose
	for side: float in [1.0, -1.0]:
		for i in range(LEGS.size()):
			var leg := _leg(i, side, pose, of_look.y % 100, _legs_of(of_look))
			all.append(PackedVector3Array([(leg[0] + bob) * _scale(of_look), (leg[1] + bob * 0.5) * _scale(of_look), leg[2] * _scale(of_look)]))
	return all


# Where its hind part is and how large, as a transform from a circle with a radius of 1, in pixels: what
# an ant has drunk shines through there.
func hind_part(of_look: Vector3i) -> Transform2D:
	var view := _view(of_look)
	var part: Array = _body(of_look)[-1]
	var ellipse_there := _seen_ellipse(part, of_look, view, Vector3(0.0, _bob(of_look), 0.0), 0.0)
	return Transform2D(ellipse_there[2], ellipse_there[1], 0.0, ellipse_there[0])


# Draws an ant as it is seen from anywhere, with an edge of this width added all round. There are no meshes for
# that, because it looks different in every frame.
func draw_from(canvas: CanvasItem, of_look: Vector3i, seen: Seen, tint: Color, edge_px := 0.0) -> void:
	for line: Array in _lines(of_look, 0.0):
		var points := PackedVector2Array()
		for point: Vector3 in line[0]:
			points.append(seen.at(point))
		canvas.draw_polyline(points, tint, _width(line[1], edge_px), true)
		# Round ends and knees.
		for point in points:
			canvas.draw_circle(point, _width(line[1], edge_px) / 2.0, tint)
	for part: Array in _parts(of_look):
		var there := seen.part(part, _bob(of_look))
		var outline := PackedVector2Array()
		for unit in _circle:
			outline.append(there * unit + (there.basis_xform(unit).normalized() * edge_px if edge_px > 0.0 else Vector2.ZERO))
		canvas.draw_colored_polygon(outline, tint)
		outline.append(outline[0])
		canvas.draw_polyline(outline, tint, 1.0, true)


# Its hind part as seen from there, like hind_part().
func hind_part_from(of_look: Vector3i, seen: Seen) -> Transform2D:
	return seen.part(_body(of_look)[-1], _bob(of_look))


# How many pixels one of its body lengths is: a soldier is larger.
func size_of(of_look: Vector3i) -> float:
	return _scale(of_look)


# How thick a leg is, in pixels, with an edge of this width all round.
func leg_width(edge_px := 0.0) -> float:
	return _width(LEG_WIDTH, edge_px)


# A worker or a soldier seen from above, standing still, as a sign: white, and `length` pixels long.
static func sign_from_above(length: float, is_soldier := false, is_cutter := false) -> ArrayMesh:
	var shape := AntShape.new()
	shape.length_px = length
	return shape.mesh(look(true, is_soldier, Pose.REST, 0, 0.0, 0.0, 0.0, is_cutter))


# The outline of a body part. The queen is made of these too (QueenRenderer).
static func ellipse(centre: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for unit in _circle:
		points.append(centre + unit * radii)
	return points


# --- Building one ---------------------------------------------------------------------------

func _build(shape: Silhouette, of_look: Vector3i, edge: float) -> void:
	var view := _view(of_look)
	# A black one is black all over. Of a brown one one sees that it is round.
	var is_lit := of_look.x & (CUTTER | QUEEN) != 0 and edge <= 0.0
	for line: Array in _lines(of_look, view.z):
		var points := PackedVector2Array()
		for point: Vector3 in line[0]:
			points.append(_seen_upright(point, of_look, view))
		shape.add_line(points, _width(line[1], edge), CUTTER_THIN_LIGHT if is_lit else 1.0)
	var parts := _parts(of_look)
	for i in range(parts.size()):
		_add_part(shape, parts[i], of_look, view, Vector3(0.0, _bob(of_look), 0.0), edge, Vector2.ONE if not is_lit else QUEEN_LIGHT if of_look.x & QUEEN != 0 else CUTTER_HIND_LIGHT if i == CUTTER_BODY.size() - 1 else CUTTER_LIGHT)


# The parts of its body, the hind part last, and then its head.
static func _body(of_look: Vector3i) -> Array[Array]:
	if of_look.x & QUEEN != 0:
		return _queen_body()
	return CUTTER_BODY if of_look.x & CUTTER != 0 else BODY


# That of a young queen, out of the same numbers as in the nest. She is so much narrower there than one who has filled out, and a little longer for that.
static func _queen_body() -> Array[Array]:
	if _queens_body.is_empty():
		var hind := QueenRenderer.ABDOMEN
		var slender := QueenRenderer.SLENDER
		_queens_body = [QueenRenderer.THORAX, QueenRenderer.WAIST,
			[hind[0], hind[1], hind[2] * (1.0 - (slender - 1.0) * QueenRenderer.SHORTER), hind[3] * slender, hind[4] * slender]]
	return _queens_body


# The hips, knees and feet of whoever has this look.
static func _legs_of(of_look: Vector3i) -> Array[Array]:
	if of_look.x & QUEEN == 0:
		return CUTTER_LEGS if of_look.x & CUTTER != 0 else LEGS
	if _queens_legs.is_empty():
		for leg: Array in QueenRenderer.LEGS:
			var foot := Vector3(leg[1].x, 0.0, leg[1].z * QUEEN_FEET_ASIDE)
			_queens_legs.append([leg[0], QueenRenderer.knee(leg[0], foot), foot])
	return _queens_legs


static func _parts(of_look: Vector3i) -> Array:
	var is_soldier := of_look.x & 2 == 2
	if of_look.x & QUEEN != 0:
		return _queen_body() + [QueenRenderer.HEAD]
	if of_look.x & CUTTER == 0:
		return BODY + [SOLDIER_HEAD if is_soldier else HEAD]
	var lobe: Array = CUTTER_SOLDIER_LOBE if is_soldier else CUTTER_LOBE
	var other := lobe.duplicate()
	other[5] = -float(lobe[5])
	return CUTTER_BODY + [other, lobe, CUTTER_SOLDIER_HEAD if is_soldier else CUTTER_HEAD]


# How far to the side of its middle a part is.
static func aside_of(part: Array) -> float:
	return part[5] if part.size() > 5 else 0.0


# Its legs, feelers and jaws, where they are in space when it leans into the ground by so much. Each is a line
# through three points, and how thick that is, in body lengths.
func _lines(of_look: Vector3i, lean: float) -> Array[Array]:
	var is_soldier := of_look.x & 2 == 2
	@warning_ignore("integer_division")
	var pose := of_look.y / 100 as Pose
	var frame := of_look.y % 100
	var bob := Vector3(0.0, _bob(of_look), 0.0)
	var jaws := SOLDIER_JAWS if is_soldier else 1.0
	var is_cutter := of_look.x & CUTTER != 0
	var lines: Array[Array] = []
	for side: float in [1.0, -1.0]:
		for spine: Array in SPINES if is_cutter else [] as Array[Array]:
			var points := PackedVector3Array()
			for point: Vector3 in spine:
				# Those on its head go with that.
				var with_head := Vector3(0.02, 0.055, 0.03) if is_soldier and spine == SPINES[-1] else Vector3.ZERO
				points.append(_leaned(Vector3(point.x + with_head.x, point.y + with_head.y, (point.z + with_head.z) * side) + bob, lean))
			lines.append([points, SPINE_WIDTH])
		for i in range(LEGS.size() if of_look.x & WITHOUT_LEGS == 0 else 0):
			var leg := _leg(i, side, pose, frame, _legs_of(of_look))
			# The body rises and leans, and the feet stay on the ground.
			var hip := _leaned(leg[0] + bob, lean)
			var knee := leg[1] + bob * 0.5
			if lean != 0.0:
				knee.y = maxf(lerpf(knee.y, hip.y + LOW_KNEE, lean / MOST_LEAN), leg[2].y + 0.05)
			lines.append([PackedVector3Array([hip, knee, leg[2]]), LEG_WIDTH])
		var feeler := PackedVector3Array()
		var jaw := PackedVector3Array()
		for k in range(3):
			var tip := FEELER[k]
			if is_soldier:
				tip += Vector3(0.03, 0.03, 0.03)  # On a head that is larger.
			feeler.append(_leaned(Vector3(tip.x, tip.y, tip.z * side) + _feeler_swing(k, side, pose, frame) + bob, lean))
			var bite := JAW[0] + (JAW[k] - JAW[0]) * jaws
			if is_soldier:
				bite.x += SOLDIER_JAWS_AHEAD
			bite.z += _gape(pose, frame) * jaws * k * 0.5
			jaw.append(_leaned(Vector3(bite.x, bite.y, bite.z * side) + bob, lean))
		lines.append([feeler, FEELER_WIDTH])
		lines.append([jaw, JAW_WIDTH * jaws])
	return lines


# One part of the body: an ellipsoid, and so an ellipse from any side.
func _add_part(shape: Silhouette, part: Array, of_look: Vector3i, view: Vector3, bob: Vector3, edge: float, light := Vector2.ONE) -> void:
	var seen := _seen_ellipse(part, of_look, view, bob, edge)
	var outline := PackedVector2Array()
	for unit in _circle:
		outline.append(seen[0] + (unit * seen[1] as Vector2).rotated(seen[2]))
	# The light comes from above and a little from the left.
	var lit: Vector2 = seen[0] if light == Vector2.ONE else seen[0] + Vector2(-0.12, 0.0 if of_look.x & 1 == 1 else -LIT_HIGHER) * minf(seen[1].x, seen[1].y)
	shape.add_shape(outline, lit, light)


# Its middle, half its length and height, and how far it is tilted, in pixels and radians.
func _seen_ellipse(part: Array, of_look: Vector3i, view: Vector3, bob: Vector3, edge: float) -> Array:
	var centre := _seen(Vector3(part[0], part[1], aside_of(part)) + bob, of_look, view)
	var half_length: float = part[2]
	var half_height: float = part[3]
	var half_width: float = part[4]
	var half: Vector2
	if of_look.x & 1 == 1:
		half = Vector2(half_length, half_width)
	else:
		half = Vector2(Vector2(half_length * cos(view.x), half_width * sin(view.x)).length(),
			Vector2(half_height * cos(view.y), half_width * sin(view.y)).length())
	half = half * _scale(of_look) + Vector2(edge, edge)
	return [centre, half, 0.0 if of_look.x & 1 == 1 else view.z * cos(view.x)]


# A leg as hip, knee and foot, where it is in this frame of what the ant does.
func _leg(i: int, side: float, pose: Pose, frame: int, standing: Array[Array]) -> Array[Vector3]:
	var leg: Array[Vector3] = []
	for point: Vector3 in standing[i]:
		leg.append(Vector3(point.x, point.y, point.z * side))
	# Which of the two threes it belongs to.
	var is_second := (i % 2 == 0) != (side > 0.0)
	var ahead := STANCE if is_second else -STANCE
	var up := 0.0
	if pose == Pose.WALK:
		var step := fposmod(frame / float(WALK_FRAMES) + (0.5 if is_second else 0.0), 1.0)
		var reach := CYCLE * ON_THE_GROUND / length_tiles
		if step < ON_THE_GROUND:
			ahead = reach * (0.5 - step / ON_THE_GROUND)
		else:
			var swung := (step - ON_THE_GROUND) / (1.0 - ON_THE_GROUND)
			ahead = reach * (smoothstep(0.0, 1.0, swung) - 0.5)
			up = LIFT * sin(PI * swung)
	elif pose == Pose.DIG and i == 0:
		# From in front of its jaws back under its body along the ground, and forward again
		# through the air.
		var rake := fposmod(frame / float(DIG_FRAMES) + (0.5 if side < 0.0 else 0.0), 1.0)
		if rake < 0.5:
			ahead = lerpf(0.16, -0.26, smoothstep(0.0, 1.0, rake * 2.0))
		else:
			ahead = lerpf(-0.26, 0.16, smoothstep(0.0, 1.0, rake * 2.0 - 1.0))
			up = 0.13 * sin(PI * (rake * 2.0 - 1.0))
		leg[2].z *= 0.6
	leg[1] += Vector3(ahead * 0.45, up * 0.5, 0.0)
	leg[2] += Vector3(ahead, up, 0.0)
	leg[2].z *= 1.0 - LIFTED_IN * up / LIFT
	return leg


# How far a point of a feeler, from its base to its tip, is from where it is at rest.
func _feeler_swing(k: int, side: float, pose: Pose, frame: int) -> Vector3:
	var share := k * k * 0.25
	var turn := TAU * frame / frames_in(pose) + (0.0 if side > 0.0 else 2.1)
	var swing := FEELER_SWING * share * (1.0 if pose == Pose.REST else 0.6)
	return Vector3(sin(turn) * swing * 0.6, cos(turn) * swing, sin(turn + 0.8) * swing * side)


# How far its jaws are open. They bite twice while its feet go round once.
func _gape(pose: Pose, frame: int) -> float:
	return JAW_OPEN * (0.25 + absf(sin(TAU * frame / DIG_FRAMES))) if pose == Pose.DIG else JAW_OPEN * 0.25


func _bob(of_look: Vector3i) -> float:
	return absf(sin(TAU * (of_look.y % 100) / WALK_FRAMES)) * BOB if of_look.y < 100 else 0.0


# --- Where it is seen -----------------------------------------------------------------------

# How a look is turned, as (yaw, roll, lean) in radians.
static func _view(of_look: Vector3i) -> Vector3:
	@warning_ignore("integer_division")
	var way := of_look.z / (ROLLS + 1)
	@warning_ignore("integer_division")
	var pose := of_look.y / 100
	@warning_ignore("integer_division")
	return Vector3(PI * (way / LEANS) / YAWS, PI * (of_look.z % (ROLLS + 1)) / ROLLS,
		lerpf(LEAST_LEAN, MOST_LEAN, (way % LEANS) / float(LEANS - 1)) if pose == Pose.DIG else 0.0)


# Where a point of its body is when that leans into the ground, about its hind legs.
static func _leaned(point: Vector3, lean: float) -> Vector3:
	if lean == 0.0:
		return point
	var from := Vector2(point.x + 0.3, point.y - 0.2)
	return Vector3(-0.3 + from.x * cos(lean) + from.y * sin(lean), 0.2 - from.x * sin(lean) + from.y * cos(lean), point.z)


# And where that is seen, in pixels.
func _seen(point: Vector3, of_look: Vector3i, view: Vector3) -> Vector2:
	return _seen_upright(_leaned(point, view.z), of_look, view)


# The same for a point that does not lean with the body, such as a foot.
func _seen_upright(point: Vector3, of_look: Vector3i, view: Vector3) -> Vector2:
	if of_look.x & 1 == 1:
		return Vector2(point.x, point.z) * _scale(of_look)
	var height := point.y * cos(view.y) - point.z * sin(view.y)
	var side := point.y * sin(view.y) + point.z * cos(view.y)
	# It turns toward whoever looks on, so that its face is seen on the way.
	var ahead := point.x * cos(view.x) - side * sin(view.x)
	var nearer := side * cos(view.x) + point.x * sin(view.x)
	return Vector2(ahead + nearer * OBLIQUE, -height * (1.0 + minf(nearer, 0.0) * FAR_IS_LOWER)) * _scale(of_look)


# How many pixels a body length is.
func _scale(of_look: Vector3i) -> float:
	return length_px * (SOLDIER_LENGTH if of_look.x & 2 == 2 else 1.0)


func _width(in_body_lengths: float, edge: float) -> float:
	return maxf(in_body_lengths * length_px, MIN_LINE_PX) + edge * 2.0


static func _unit_circle() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(ELLIPSE_POINTS):
		points.append(Vector2.from_angle(TAU * i / ELLIPSE_POINTS))
	return points
