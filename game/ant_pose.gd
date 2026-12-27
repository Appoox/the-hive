# game/ant_pose.gd
# Where an ant is drawn and which way it is turned: the part of an Ant that
# renderers read, copied out so the pose from before the latest tick can be
# kept and blended from (DESIGN.md §3.1). Presentation only; the sim never
# sees it.
class_name AntPose
extends RefCounted

# Which scene it is in, and where, in tiles: in the nest on the outline, or on the way
# across a gap in it.
var scene_id := SceneSim.SceneId.NEST
var position := Vector2.ZERO
# The drawn body's normal, out of the ground. This is Ant.display_normal, which
# already swings round corners over corner_ease (DESIGN.md §6.1).
var normal := Vector2(0, -1)
# Ant.facing(): +1 or -1 when settled, passing through 0 while turning round.
var facing := 1.0
# Ant.height(): 1 when settled. An ant on its way to a surface that faces its own
# rolls over, from -1 through 0.
var height := 1.0
# Ant.bearing: on the surface, which is seen from above, this is all there is to tell
# about which way it is turned.
var bearing := 0.0
# If it is up on a plant (Climbing): how high, in tiles, and which way is ahead and up for it, in space.
var is_up := false
var high := 0.0
var ahead := Vector3.RIGHT
var up := Vector3(0.0, 0.0, 1.0)
# How high up in the air it is, in tiles (Swarming).
var altitude := 0.0


static func of(ant: Ant) -> AntPose:
	var pose := AntPose.new()
	pose.scene_id = ant.scene_id
	pose.position = ant.position
	pose.normal = ant.display_normal
	pose.facing = ant.facing()
	pose.height = ant.height()
	pose.bearing = ant.bearing
	pose.altitude = ant.altitude
	if ant.plant_id >= 0:
		pose.is_up = true
		pose.high = ant.perch.z
		pose.ahead = ant.perch_ahead
		pose.up = ant.perch_up
	return pose


# The pose `weight` of the way from this one to `next`: 0 is this pose, 1 is
# `next`. The normal turns the short way round, so a body that swung past
# straight down between two ticks does not spin the long way.
func blended_to(next: AntPose, weight: float) -> AntPose:
	# As an ant sets off to roll over, the sim starts to tell its pose from the
	# surface it is making for (Movement._set_off). The normal, facing and height
	# all change sign, which looks just the same. This pose has to be told that way
	# too, or the blend between them would spin the ant round.
	var told := -1.0 if height * next.height < 0.0 and normal.dot(next.normal) < 0.0 else 1.0
	var pose := AntPose.new()
	pose.scene_id = next.scene_id
	pose.position = position.lerp(next.position, weight)
	pose.normal = Vector2.from_angle(lerp_angle((normal * told).angle(), next.normal.angle(), weight))
	pose.facing = lerpf(facing * told, next.facing, weight)
	pose.height = lerpf(height * told, next.height, weight)
	pose.bearing = lerp_angle(bearing, next.bearing, weight)
	pose.is_up = next.is_up
	pose.high = lerpf(high, next.high, weight)
	pose.altitude = lerpf(altitude, next.altitude, weight)
	pose.ahead = next.ahead
	pose.up = next.up
	if is_up and next.is_up and (ahead.dot(next.ahead) < 0.9999 or up.dot(next.up) < 0.9999):
		var from := Basis(ahead, up, ahead.cross(up)).orthonormalized().get_rotation_quaternion()
		var turned := Basis(from.slerp(Basis(next.ahead, next.up, next.ahead.cross(next.up)).orthonormalized().get_rotation_quaternion(), weight))
		pose.ahead = turned.x
		pose.up = turned.y
	return pose
