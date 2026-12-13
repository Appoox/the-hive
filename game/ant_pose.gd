# game/ant_pose.gd
# Where an ant is drawn and which way it is turned: the part of an Ant that
# renderers read, copied out so the pose from before the latest tick can be
# kept and blended from (DESIGN.md §3.1). Presentation only; the sim never
# sees it.
class_name AntPose
extends RefCounted

# On the surface outline, in tiles.
var position := Vector2.ZERO
# The drawn body's normal, out of the ground. This is Ant.display_normal, which
# already swings round corners over corner_ease (DESIGN.md §6.1).
var normal := Vector2(0, -1)
# Ant.facing(): +1 or -1 when settled, passing through 0 while turning round.
var facing := 1.0


static func of(ant: Ant) -> AntPose:
	var pose := AntPose.new()
	pose.position = ant.position
	pose.normal = ant.display_normal
	pose.facing = ant.facing()
	return pose


# The pose `weight` of the way from this one to `next`: 0 is this pose, 1 is
# `next`. The normal turns the short way round, so a body that swung past
# straight down between two ticks does not spin the long way.
func blended_to(next: AntPose, weight: float) -> AntPose:
	var pose := AntPose.new()
	pose.position = position.lerp(next.position, weight)
	pose.normal = Vector2.from_angle(lerp_angle(normal.angle(), next.normal.angle(), weight))
	pose.facing = lerpf(facing, next.facing, weight)
	return pose
