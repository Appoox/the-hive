# sim/worm.gd
# One worm, as data (DESIGN.md §9, §15.4): where it is, how strong, and what it is doing.
# What it does and when it comes is up to Raids.
#
# Its head gets about as an ant does, along the outline of the nest and across open ground,
# so Movement takes it along. The rest of its body follows wherever the head has been.
class_name Worm
extends RefCounted

enum State {
	COMING,   # Across the surface, to the nest.
	HUNTING,  # In the nest, looking for something to eat, or on its way there.
	EATING,
	LEAVING,  # Out of the nest, and off to the edge of the map.
	SINKING,  # Into the ground there.
	DEAD,
	DIGGING,  # Through the ground, or through a tunnel that has been closed.
	SEARCHING,  # Above the nest, for a place where the earth is loose enough to dig in.
}
# What it is after.
#
# Larvae that lie in the nest come first. CARRIED is for when workers have all of them in their
# jaws: then it follows them to where they are taken. CLOSED is a tunnel that somebody has closed:
# there is something behind it.
enum Prey { NONE, LARVA, CARRIED, STORE, QUEEN, CLOSED }

# How long it is and how thick, from its middle to its side, when it is as small and when it
# is as large as they come, in tiles. A tunnel is 1.25 tiles wide.
const LENGTH := Vector2(4.0, 8.0)
const RADIUS := Vector2(0.27, 0.46)
# How far apart the places are kept that its head has been at, in tiles.
const POINT_EVERY := 0.2
# Larva.carrier_id of a larva that a worm has in its mouth: no ant has this id.
const IN_ITS_MOUTH := -2
# Hunger only makes it weaker from this share on of the time that it can go without food.
const WEAK_FROM := 0.35

var id: int
var state := State.COMING
var health: float
var full_health: float
var length: float
var radius: float
# What Movement moves. Its position is where the head touches the ground: for where the head
# itself is, see mouth().
var head := Ant.new(-1)

# How much it has eaten, and how much it wants, in larvae.
var eaten := 0.0
var meal := 0.0
var prey := Prey.NONE
# Whether it has followed the larvae that are carried away as far as it could, and caught none
# there.
var has_lost_them := false
var larva: Colony.Larva
# How long it still takes over its mouthful, and until it can snap at another ant, in
# seconds. How often it has bitten the queen, and how much longer it waits in the nest when
# there is nothing it can get at.
var swallowing := 0.0
var bite_rest := 0.0
var queen_bites := 0
var patience := 0.0
# How long it has been without food, and how long it can live without any, both in seconds. Where the
# latter is 0 it never starves.
var without_food := 0.0
var lasts := 0.0
# The entrance that it goes in by, and out by again: its id, or -1 as long as it has none in
# mind. And whether it has come across a trail.
var entrance_id := -1
var is_on_trail := false
# Whether soldiers are at it, how many, and how many it takes to hold it fast. Fewer only slow
# it down.
var is_fighting := false
var biters := 0
var holds_against := 1
# The stem of a plant that has come down on it (Cutting) holds it for so many more seconds.
var pinned_for := 0.0
var pinned_by: Obstacle
# How much of it has gone into the ground, in tiles, and how long it has been dead. What is left
# of it then, and for how long that has been fading away, in seconds.
var sunk := 0.0
var dead_for := 0.0
var remains: Remains
var faded_for := 0.0
# Whether it is large enough to dig through the ground, and whether it means to come in that way. Then it looks for loose
# earth above the nest: for how long already, in seconds, and where it looks next, on the surface, in tiles.
var can_dig := false
var digs_in := false
var searched := 0.0
var looks_at := Vector2.INF
# Whether it digs its way up and out again.
var is_digging_out := false
# While it digs: where to, where its last bite was, both in tiles, and on which side it goes past a
# rock, 1 or -1. And the closed tunnel that it digs through, or null if it is out in the ground.
var goal := Vector2.ZERO
var dug_at := Vector2.INF
var detour := 1
# For how many seconds the coated wall in front of it has held it up so far (Clay), and how many such walls it has got through already.
var held_up := 0.0
var walls := 0
var closed: Closing.Plug
# How fast it gets through that, in tiles a second.
var pace := 0.0

# Where its head has been, the latest last, in tiles, and in which scene that was.
var path := PackedVector2Array()
var path_scenes := PackedByteArray()


# `share` is how large it is among worms, from 0 to 1.
func _init(worm_id: int, strength: float, share: float) -> void:
	id = worm_id
	health = strength
	full_health = strength
	length = lerpf(LENGTH.x, LENGTH.y, share)
	radius = lerpf(RADIUS.x, RADIUS.y, share)


# Where the middle of its head is, in tiles.
func mouth() -> Vector2:
	return head.position + (head.display_normal * radius if head.scene_id == SceneSim.SceneId.NEST and state != State.DIGGING else Vector2.ZERO)


# How weak it is with hunger, from 0 to 1.
func weakness() -> float:
	return clampf((without_food / lasts - WEAK_FROM) / (1.0 - WEAK_FROM), 0.0, 1.0) if lasts > 0.0 else 0.0


# It has been in the ground and comes back up, as hungry as it was and with the wounds that it had.
func come_back() -> void:
	state = State.COMING
	sunk = 0.0
	path.clear()
	path_scenes.clear()
	eaten = 0.0
	prey = Prey.NONE
	larva = null
	has_lost_them = false
	swallowing = 0.0
	bite_rest = 0.0
	entrance_id = -1
	is_on_trail = false
	digs_in = false
	searched = 0.0
	looks_at = Vector2.INF
	is_digging_out = false
	closed = null
	head.stride_left = 0.0


# Whether it is there to be afraid of.
func is_alive() -> bool:
	return state != State.DEAD


# Whether it is on its way in through the ground, where nobody in the nest can see it or get at it. On its way out its tail
# is still among them.
func is_in_ground() -> bool:
	return state == State.DIGGING and closed == null and not is_digging_out


# Notes down where the head has got to, and forgets what is further back than its tail.
func drag_body() -> void:
	var place := mouth()
	var last := path.size() - 1
	# The last point is always where the head is now. It stays behind once the next one is far
	# enough on.
	if last >= 1 and path_scenes[last - 1] == head.scene_id and path[last - 1].distance_to(place) < POINT_EVERY and path_scenes[last] == head.scene_id:
		path[last] = place
	else:
		path.append(place)
		path_scenes.append(head.scene_id)
	var behind := 0.0
	for i in range(path.size() - 1, 0, -1):
		if path_scenes[i] == path_scenes[i - 1]:
			behind += path[i].distance_to(path[i - 1])
		if behind > length + POINT_EVERY and i > 1:
			path = path.slice(i - 1)
			path_scenes = path_scenes.slice(i - 1)
			return


# Its body in one scene as `count` places from the head to the tail, evenly apart, in tiles.
# Fewer if part of it is in the other scene, or in the ground. Each has the number of the
# place in z, so that whoever draws it can tell how thick it is there.
func body(scene_id: int, count: int) -> PackedVector3Array:
	var places := PackedVector3Array()
	if path.is_empty():
		return places
	var step := length / (count - 1)
	var next := ceili(sunk / step)
	var from_head := sunk  # What has gone into the ground came first.
	for i in range(path.size() - 1, -1, -1):
		var here := path[i]
		var before := path[i - 1] if i > 0 else here
		var gap := here.distance_to(before) if i > 0 and path_scenes[i] == path_scenes[i - 1] else 0.0
		while next < count and next * step <= from_head + gap + 1e-6:
			if path_scenes[i] == scene_id:
				var place := here if gap <= 0.0 else here.lerp(before, clampf((next * step - from_head) / gap, 0.0, 1.0))
				places.append(Vector3(place.x, place.y, next))
			next += 1
			if gap <= 0.0:
				break
		from_head += gap
		if next >= count:
			break
	return places


# How far a place is from the nearest part of its body in this scene, in tiles, measured to
# its middle line. INF if none of it is there.
func distance_to(place: Vector2, scene_id: int) -> float:
	var nearest := INF
	if not path_scenes.is_empty() and head.scene_id == scene_id and place.distance_to(mouth()) > length + 6.0:
		return INF  # All of it is close to its head.
	for i in range(path.size()):
		if path_scenes[i] == scene_id:
			nearest = minf(nearest, path[i].distance_squared_to(place))
	return sqrt(nearest)


# The place on it that is nearest to somewhere in this scene, or its mouth if none of it is
# there.
func nearest_part(place: Vector2, scene_id: int) -> Vector2:
	var nearest := mouth()
	var gap := INF
	for i in range(path.size()):
		if path_scenes[i] == scene_id and path[i].distance_squared_to(place) < gap:
			gap = path[i].distance_squared_to(place)
			nearest = path[i]
	return nearest
