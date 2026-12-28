# sim/messenger.gd
# The ant that fetches you (DESIGN.md §7.6). When there is alarm in the nest and the player's ant
# is somewhere outside, one worker runs out to it, and then ahead of it on the way home. If the
# other falls behind it waits, as the leader does when two real ants go in tandem.
#
# One that has seen the scout of the rivals on your hill, or that they are gathering for a raid (Raiding), comes too, by itself, and into the nest as well if you are there. Then it runs ahead of you to your hill.
class_name Messenger
extends RefCounted

# The keys this class reads from the "combat" section of data/tuning.json: those that must be
# above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["messenger_speed"]
const ZERO_OR_MORE: Array[String] = ["messenger_rest"]
# Nobody runs out for one that is no further than this from an entrance, in tiles.
const CLOSE_TO_HOME := 9.0
# It has found the other when it is so close, in tiles. On the way home it keeps so far ahead,
# and turns back when the other is further behind than that.
const MEETS_WITHIN := 1.3
const KEEPS_AHEAD := 3.0
const TURNS_BACK_FROM := 6.0
# After it has met the other it leads for no longer than this, in seconds.
const LEADS_FOR := 25.0

# How much faster than usual it runs, and how long after one has set out the next one may, in
# seconds.
var speed: float
var rest: float

# Who is on the way, or -1. Whether it has found the player's ant.
var ant_id := -1
var has_met := false
# Whether it comes because of strangers, and where it has seen them.
var is_about_strangers := false
var seen_at := Vector2.INF
var _rest_left := 0.0
var _told_for := 0.0


# Reads and checks what it needs of the "combat" tuning section. Returns null after push_error if
# anything is missing or out of range.
static func from_dict(combat_tuning: Dictionary) -> Messenger:
	if not TuningCheck.passes("Messenger", combat_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	var messenger := Messenger.new()
	messenger.retune(combat_tuning)
	return messenger


func retune(combat_tuning: Dictionary) -> void:
	speed = float(combat_tuning["messenger_speed"])
	rest = float(combat_tuning["messenger_rest"])


# DESIGN.md §3.3 step 6, after Defence has had its say: an ant that sees the worm runs from it,
# whatever it was on its way to do.
func update(world: World, dt: float) -> void:
	_rest_left = maxf(_rest_left - dt, 0.0)
	var yours := world.find_ant(world.possessed_id)
	var ant := world.find_ant(ant_id) if ant_id >= 0 else null
	if ant == null or ant.state != Ant.State.CALLING:
		ant_id = -1
		if _is_wanted(yours, world):
			_send(world)
		return
	if is_about_strangers and yours != null and yours != ant:
		_tell_of_strangers(ant, yours, world, dt)
		return
	if yours == null or yours == ant or yours.scene_id != SceneSim.SceneId.SURFACE \
			or (ant.scene_id == SceneSim.SceneId.NEST and not world.nest.is_alarmed):
		# There is nobody to fetch any more, or no need to. Once it is outside it does not know that
		# all is quiet again at home.
		ant.state = Ant.State.RETURNING if ant.scene_id == SceneSim.SceneId.SURFACE else Ant.State.IDLE
		ant.stride_left = 0.0
		ant_id = -1
		return
	if ant.scene_id == SceneSim.SceneId.NEST:
		if world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt, speed):
			world.go_out(ant)
		return
	_run(ant, yours, world, dt)


func _is_wanted(yours: Ant, world: World) -> bool:
	return _rest_left <= 0.0 and world.nest.is_alarmed and yours != null and yours.is_steered \
		and yours.scene_id == SceneSim.SceneId.SURFACE \
		and yours.position.distance_to(world.surface.nearest_entrance(yours.position).place) > CLOSE_TO_HOME


# The worker with the shortest way out that has nothing in its jaws runs.
func _send(world: World) -> void:
	var nest := world.nest
	var best: Ant = null
	var shortest := INF
	for ant in nest.ants:
		if ant.caste != Ant.Caste.WORKER or ant.carried != Ant.Carried.NOTHING or ant.larva != null or not ant.is_on_surface() \
				or ant.state == Ant.State.FLEEING:
			continue
		var entrance := nest.nearest_entrance(ant)
		if nest.distance_to(entrance, ant) < shortest:
			shortest = nest.distance_to(entrance, ant)
			best = ant
	if best == null:
		return
	best.state = Ant.State.CALLING
	best.entrance_id = nest.nearest_entrance(best).id
	ant_id = best.id
	has_met = false
	is_about_strangers = false
	_rest_left = rest


# This ant has seen strangers there, and sets out to tell the player, unless somebody is on the way already, or the player's ant is close enough to see them itself.
func tell(ant: Ant, place: Vector2, world: World) -> void:
	var yours := world.find_ant(world.possessed_id)
	if ant_id >= 0 or _rest_left > 0.0 or yours == null or not yours.is_steered or yours.altitude > 0.0 or (yours.scene_id == SceneSim.SceneId.SURFACE and yours.position.distance_to(place) < CLOSE_TO_HOME):
		return
	ant.state = Ant.State.CALLING
	ant.insect_id = -1
	ant.foe_id = -1
	ant.runs_for = 0.0
	ant_id = ant.id
	has_met = false
	is_about_strangers = true
	seen_at = place
	_rest_left = rest


# To the player's ant, wherever that is, and then ahead of it to your hill, or to where the strangers are if that is there.
func _tell_of_strangers(ant: Ant, yours: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var surface := world.surface
	_told_for = _told_for + dt if has_met else 0.0
	if _told_for > LEADS_FOR:
		_told_for = 0.0
		ant.state = Ant.State.RETURNING if ant.scene_id == SceneSim.SceneId.SURFACE else Ant.State.IDLE
		ant.stride_left = 0.0
		ant_id = -1
		return
	var is_near := ant.scene_id == yours.scene_id and ant.position.distance_to(yours.position) <= MEETS_WITHIN
	if is_near and not has_met:
		has_met = true
		world.report(SimEvent.Type.POSSESSED_ANT_CALLED, ant.scene_id, ant.position, ant.id)
	if ant.scene_id == SceneSim.SceneId.NEST:
		if yours.scene_id == SceneSim.SceneId.NEST and not has_met:
			world.movement().follow(ant, nest.terrain, nest.way_to_place(yours.position.snapped(Vector2.ONE), world.movement()), dt, speed)
		elif yours.scene_id == SceneSim.SceneId.NEST and ant.position.distance_to(yours.position) > KEEPS_AHEAD:
			world.movement().amble(ant, nest.terrain, 0.0, dt)  # It waits.
		else:
			var entrance := nest.nearest_entrance(ant)
			ant.entrance_id = entrance.id
			if world.movement().follow(ant, nest.terrain, entrance.way, dt, speed) and nest.entrance_at(ant) != null:
				world.go_out(ant)
		return
	var home := surface.nearest_entrance(ant.position)
	var goal := yours.position
	if yours.scene_id == SceneSim.SceneId.NEST:
		if has_met:
			return  # It is out already, and waits for the other.
		goal = home.place
	elif has_met:
		var near_home := surface.nearest_entrance(seen_at).place
		goal = seen_at if seen_at.distance_to(near_home) <= CLOSE_TO_HOME else home.place + (home.place - yours.position).normalized() * -4.0
		if ant.position.distance_to(yours.position) > KEEPS_AHEAD or ant.position.distance_to(goal) < MEETS_WITHIN:
			ant.bearing = rotate_toward(ant.bearing, (yours.position - ant.position).angle(), world.movement().turn_rate * dt)
			return
	Leading.walk_to(ant, goal, 0.0, speed, world, dt)
	if yours.scene_id == SceneSim.SceneId.NEST and surface.is_going_in(ant):
		world.come_in(ant)


# Out on the surface: to the player's ant first, and then home ahead of it.
func _run(ant: Ant, yours: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	var gap := ant.position.distance_to(yours.position)
	if gap <= MEETS_WITHIN and not has_met:
		has_met = true
		world.report(SimEvent.Type.POSSESSED_ANT_CALLED, surface.id, ant.position, ant.id)
	var home := surface.nearest_entrance(yours.position)
	var goal := yours.position
	if has_met and gap < TURNS_BACK_FROM:
		goal = home.place
	ant.wanted_bearing = (goal - ant.position).angle()
	# On the way home it does not get ahead further than the other can see.
	var share := speed if not has_met or gap < KEEPS_AHEAD or gap >= TURNS_BACK_FROM else 0.0
	if share > 0.0:
		world.movement().walk(ant, share, dt, surface)
	else:
		ant.bearing = rotate_toward(ant.bearing, (yours.position - ant.position).angle(), world.movement().turn_rate * dt)
	ant.position = ant.position.clamp(Vector2.ZERO, surface.size)
	if surface.is_going_in(ant):
		world.come_in(ant)
		ant.state = Ant.State.IDLE
