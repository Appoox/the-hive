# game/surface_view/footing.gd
# How an ant stands on the surface where that goes up and down (DESIGN.md §11.3). On a stone or a
# twig (Obstacle) it tilts, comes closer to whoever looks on, and throws its shadow on whatever is
# below it. The surface is seen from straight above, so these three are all that shows a height.
#
# Points of an ant are told in its own space, as in AntShape: how far ahead, how high, and how far to
# the side.
class_name Footing
extends RefCounted

# Where an ant feels the ground under it, from its middle, in body lengths: so far ahead and behind,
# and so far to either side.
const FEET_AHEAD := 0.4
const FEET_ASIDE := 0.3
# How high its body is over the ground, in body lengths.
const BODY_HEIGHT := 0.3
# How much larger it is drawn for every tile that it is higher up, as a share.
const LARGER := 0.13
# An ant that is tilted by less than this, in radians, is drawn as on level ground.
const LEVEL := 0.01
# In how many steps it is looked for where its shadow falls.
const SHADOW_STEPS := 14

# How high the ground is under its middle, in tiles, and how far its front and its right side are
# up, in radians.
var height := 0.0
var pitch := 0.0
var roll := 0.0
# Where the shadow of its body falls, from right below that, in tiles: ahead, and to the side.
var shadow := Vector2.ZERO


# How an ant of this length, in tiles, stands at this place on the surface, facing this way.
static func on(surface: SurfaceSim, place: Vector2, bearing: float, body_length: float) -> Footing:
	var footing := Footing.new()
	var ground := surface.obstacle_near(place)
	if ground != null:
		var ahead := Vector2.from_angle(bearing) * body_length
		var aside := ahead.orthogonal() * -1.0
		footing.height = ground.height_at(place)
		footing.pitch = atan2(ground.height_at(place + ahead * FEET_AHEAD) - ground.height_at(place - ahead * FEET_AHEAD),
			2.0 * FEET_AHEAD * body_length)
		footing.roll = atan2(ground.height_at(place + aside * FEET_ASIDE) - ground.height_at(place - aside * FEET_ASIDE),
			2.0 * FEET_ASIDE * body_length)
	footing.shadow = shadow_of(place, footing.height + BODY_HEIGHT * body_length, ground).rotated(-bearing)
	return footing


# How far off the shadow falls of something that is this high up, in tiles: it goes down with the
# light until it meets the stone, or the ground. `ground` is the stone or twig that is near, or null.
static func shadow_of(place: Vector2, high: float, ground: Obstacle) -> Vector2:
	if ground != null:
		var above := high - ground.height_at(place)
		for i in range(1, SHADOW_STEPS + 1):
			var down := high * i / SHADOW_STEPS
			var left := high - down - ground.height_at(place + ObstacleRenderer.SHADOW_FALL * down)
			if left <= 0.0:
				# Between this step and the one before.
				return ObstacleRenderer.SHADOW_FALL * high * (i - 1 + above / maxf(above - left, 1e-6)) / SHADOW_STEPS
			above = left
	return ObstacleRenderer.SHADOW_FALL * high


func is_level() -> bool:
	return absf(pitch) < LEVEL and absf(roll) < LEVEL


# How much larger it is drawn than on the ground.
func larger() -> float:
	return larger_at(height)


# The same for anything that is so high up, in tiles.
static func larger_at(high: float) -> float:
	return 1.0 + LARGER * high


# Where a point of the ant is seen: ahead, and to the side. Whatever is high up on a body that is
# tilted lies back from its feet.
func seen(point: Vector3) -> Vector2:
	return Vector2(point.x * cos(pitch) - point.y * sin(pitch), point.z * cos(roll) - point.y * sin(roll)) * larger()


# The same for all of its body, which is about equally high everywhere, so that it can be drawn in
# one go. `length` is that of the ant in whatever the body is measured in. Its parts are as thick as
# they are high, so tilting it to the side does not make them any narrower.
func of_body(length: float) -> Transform2D:
	return Transform2D(Vector2(cos(pitch), 0.0) * larger(), Vector2(0.0, larger()), seen(Vector3(0.0, BODY_HEIGHT * length, 0.0)))
