# sim/messenger.gd
# The ant that fetches you (DESIGN.md §7.6). When there is alarm in the nest and the player's ant
# is somewhere outside, one worker runs out to it, and then ahead of it on the way home. If the
# other falls behind it waits, as the leader does when two real ants go in tandem.
#
# One that has seen the scout of the rivals on your hill, or that they are gathering for a raid (Raiding), comes too, by itself, and into the nest as well if you are there. Then it runs ahead of you to your hill.
#
# When it is close enough it drums on the ground, as carpenter ants do when there is danger (https://link.springer.com/article/10.1007/BF00299196), and the other feels that. From then on the player knows where the danger is, until it is over: an arrow
# beside the ant points there (AntRenderer).
#
# If the player's ant lives in another nest of the colony now (Kin) one runs over there, and drums at the hole if the other is inside. So the news take as long as an ant takes for the way.
class_name Messenger
extends RefCounted

# What there is to tell, from bad to worse: nothing, that a scout of the rivals walks about on your hill, that there is alarm at home, or that a whole troop of them gathers or is on its way.
enum News { NOTHING, SCOUT, ALARM, TROOP }

# The keys this class reads from the "combat" section of data/tuning.json: those that must be
# above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["messenger_speed", "messenger_felt_from"]
const ZERO_OR_MORE: Array[String] = ["messenger_rest"]
# Nobody runs out for one that is no further than this from an entrance, in tiles.
const CLOSE_TO_HOME := 9.0
# It has found the other when it is so close, in tiles. On the way home it keeps so far ahead,
# and turns back when the other is further behind than that.
const MEETS_WITHIN := 1.3
const KEEPS_AHEAD := 3.0
# So close to the hole of another nest she drums there, in tiles.
const AT_THEIR_HOLE := 1.6
const TURNS_BACK_FROM := 6.0
# After it has met the other it leads for no longer than this, in seconds.
const LEADS_FOR := 25.0
# With so many strangers in the nest the alarm there is about them.
const A_TROOP := 3

# How much faster than usual it runs, how long after one has set out the next one may with the same news, in
# seconds, and from how far the other feels it drumming, in tiles.
var speed: float
var rest: float
var felt_from := 0.0

# Who is on the way, or -1. Whether the player's ant has felt it drumming, and whether it has found that one.
var ant_id := -1
var has_drummed := false
var has_met := false
# What the last one that set out had to tell, and if that was about strangers, where it has seen them.
var news := News.NOTHING
var seen_at := Vector2.INF
# What the player has been told that is not over yet, and if that is about strangers, where they are now and in which scene.
var told := News.NOTHING
var danger_at := Vector2.INF
var danger_in := SceneSim.SceneId.SURFACE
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
	felt_from = float(combat_tuning["messenger_felt_from"])


# Whether what the one on the way has to tell is about ants of the other colony.
func is_about_strangers() -> bool:
	return news == News.SCOUT or news == News.TROOP


# DESIGN.md §3.3 step 6, after Defence has had its say: an ant that sees the worm runs from it,
# whatever it was on its way to do.
func update(world: World, dt: float) -> void:
	_rest_left = maxf(_rest_left - dt, 0.0)
	var yours := world.yours()
	if told == News.ALARM and (not world.nest.is_alarmed or yours == null or _is_in_here(yours, world)):
		told = News.NOTHING  # It is over, or the player has got there.
	if _is_wanted(yours, world):
		_send(world)
		return
	var ant := world.find_ant(ant_id) if ant_id >= 0 else null
	if ant == null or ant.state != Ant.State.CALLING:
		ant_id = -1
		return
	if is_about_strangers() and yours != null and yours != ant:
		_tell_of_strangers(ant, yours, world, dt)
		return
	if yours == null or yours == ant or _is_in_here(yours, world) \
			or (ant.scene_id == SceneSim.SceneId.NEST and not world.nest.is_alarmed):
		# There is nobody to fetch any more, or no need to. Once it is outside it does not know that
		# all is quiet again at home.
		_let_go(ant)
		return
	if ant.scene_id == SceneSim.SceneId.NEST:
		if world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt, speed):
			_go_out(ant, yours, world)
		return
	_run(ant, yours, world, dt)


func _is_wanted(yours: Ant, world: World) -> bool:
	return world.nest.is_alarmed and yours != null and yours.is_steered and is_worth_telling(_what_alarms(world)) and not _is_in_here(yours, world) \
		and (yours.scene_id == SceneSim.SceneId.NEST or yours.position.distance_to(world.surface.nearest_entrance(yours.position).place) > CLOSE_TO_HOME)


# Whether the player's ant is in this very nest now, and not outside or in another one of the colony.
static func _is_in_here(yours: Ant, world: World) -> bool:
	return yours.scene_id == SceneSim.SceneId.NEST and world.you_live_in == null


# Where one that is outside finds the player's ant: right there, or at the hole of the nest that it is in.
static func _meets_at(ant: Ant, yours: Ant, world: World) -> Vector2:
	if yours.scene_id == SceneSim.SceneId.SURFACE:
		return yours.position
	return (world if world.you_live_in == null else world.you_live_in).surface.nearest_entrance(ant.position).place


# What there is alarm at home about.
static func _what_alarms(world: World) -> News:
	return News.TROOP if world.nest.visitors.size() >= A_TROOP else News.ALARM


# Whether the player does not know this yet, and nobody is on the way with news that are just as bad. The same news again have to wait for a while.
func is_worth_telling(what: News) -> bool:
	return what > told and (what > news or (ant_id < 0 and _rest_left <= 0.0))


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
	best.entrance_id = nest.nearest_entrance(best).id
	_set_out(best, _what_alarms(world), world)
	seen_at = world.surface.entrance_of(best).place


# This ant has seen strangers there, their scout or a whole troop, and sets out to tell the player, unless there is nothing new in that, or the player's ant is close enough to see them itself. Returns whether it does.
func tell(ant: Ant, place: Vector2, world: World, what := News.SCOUT) -> bool:
	var yours := world.yours()
	if not is_worth_telling(what) or yours == null or not yours.is_steered or yours.altitude > 0.0 or (yours.scene_id == SceneSim.SceneId.SURFACE and yours.position.distance_to(place) < CLOSE_TO_HOME):
		return false
	_set_out(ant, what, world)
	ant.insect_id = -1
	ant.foe_id = -1
	ant.runs_for = 0.0
	seen_at = place
	return true


# This one is on the way from now on, and whoever was that with less bad news goes back to its own business.
func _set_out(ant: Ant, what: News, world: World) -> void:
	var before := world.find_ant(ant_id) if ant_id >= 0 else null
	if before != null and before != ant and before.state == Ant.State.CALLING:
		_let_go(before)
	ant.state = Ant.State.CALLING
	ant_id = ant.id
	has_drummed = false
	has_met = false
	news = what
	_told_for = 0.0
	_rest_left = rest


# Out of the hole on the side where the other is.
func _go_out(ant: Ant, yours: Ant, world: World) -> void:
	world.go_out(ant)
	if yours.scene_id == SceneSim.SceneId.SURFACE:
		world.surface.place_at_entrance(ant, world.surface.entrance_of(ant).place.angle_to_point(yours.position))


func _let_go(ant: Ant) -> void:
	ant.state = Ant.State.RETURNING if ant.scene_id == SceneSim.SceneId.SURFACE else Ant.State.IDLE
	ant.stride_left = 0.0
	ant_id = -1


# On its way to the other it drums, and has told its news as soon as that one can feel it. Then it comes right up to it.
func _come_closer(ant: Ant, yours: Ant, world: World) -> void:
	var gap := ant.position.distance_to(yours.position) if ant.scene_id == yours.scene_id else INF
	if world.you_live_in != null and yours.scene_id == SceneSim.SceneId.NEST:
		# In another nest. She drums at the hole there, and that is felt inside.
		gap = 0.0 if ant.scene_id == SceneSim.SceneId.SURFACE and ant.position.distance_to(_meets_at(ant, yours, world)) <= AT_THEIR_HOLE else INF
	has_met = has_met or gap <= MEETS_WITHIN
	if has_drummed or gap > felt_from:
		return
	has_drummed = true
	told = maxi(told, news) as News
	danger_at = seen_at
	danger_in = SceneSim.SceneId.SURFACE
	world.report(SimEvent.Type.POSSESSED_ANT_CALLED, ant.scene_id, ant.position, ant.id)


# What the strangers do now, and where. What the player has been told of them is over as soon as they do something else (Raiding).
func strangers_are(now: News, place: Vector2, scene_id: SceneSim.SceneId) -> void:
	if told != News.SCOUT and told != News.TROOP:
		return
	if now != told:
		told = News.NOTHING
		return
	danger_at = place
	danger_in = scene_id


# Where the player's ant has to go to get to what it has been told of: a place in the scene that it is in, or INF if there is nothing.
func points_to(world: World) -> Vector2:
	var yours := world.yours()
	if told == News.NOTHING or yours == null:
		return Vector2.INF
	if told != News.ALARM and danger_in == yours.scene_id and (danger_in == SceneSim.SceneId.SURFACE or _is_in_here(yours, world)):
		return danger_at
	# It is in the other one, and one gets there by the nearest entrance.
	if yours.scene_id == SceneSim.SceneId.SURFACE:
		return world.surface.nearest_entrance(yours.position).place
	return Vector2((world if world.you_live_in == null else world.you_live_in).nest.nearest_entrance(yours).x, 0.0)


# To the player's ant, wherever that is, and then ahead of it to your hill, or to where the strangers are if that is there.
func _tell_of_strangers(ant: Ant, yours: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var surface := world.surface
	_told_for = _told_for + dt if has_met else 0.0
	if _told_for > LEADS_FOR:
		_let_go(ant)
		return
	_come_closer(ant, yours, world)
	if ant.scene_id == SceneSim.SceneId.NEST:
		if _is_in_here(yours, world) and not has_met:
			world.movement().follow(ant, nest.terrain, nest.way_to_place(yours.position.snapped(Vector2.ONE), world.movement()), dt, speed)
		elif _is_in_here(yours, world) and ant.position.distance_to(yours.position) > KEEPS_AHEAD:
			world.movement().amble(ant, nest.terrain, 0.0, dt)  # It waits.
		else:
			var entrance := nest.nearest_entrance(ant)
			ant.entrance_id = entrance.id
			if world.movement().follow(ant, nest.terrain, entrance.way, dt, speed) and nest.entrance_at(ant) != null:
				_go_out(ant, yours, world)
		return
	var home := surface.nearest_entrance(ant.position)
	var goal := yours.position
	if yours.scene_id == SceneSim.SceneId.NEST:
		if has_met:
			return  # It is out already, and waits for the other.
		goal = _meets_at(ant, yours, world)
	elif has_met:
		var near_home := surface.nearest_entrance(seen_at).place
		goal = seen_at if seen_at.distance_to(near_home) <= CLOSE_TO_HOME else home.place + (home.place - yours.position).normalized() * -4.0
		if ant.position.distance_to(yours.position) > KEEPS_AHEAD or ant.position.distance_to(goal) < MEETS_WITHIN:
			ant.bearing = rotate_toward(ant.bearing, (yours.position - ant.position).angle(), world.movement().turn_rate * dt)
			return
	Leading.walk_to(ant, goal, 0.0, speed, world, dt)
	if _is_in_here(yours, world) and surface.is_going_in(ant):
		world.come_in(ant)


# Out on the surface: to the player's ant first, and then home ahead of it.
func _run(ant: Ant, yours: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	_come_closer(ant, yours, world)
	if yours.scene_id == SceneSim.SceneId.NEST and has_met:
		# She waits at the hole of the other nest until that one comes out, but not for ever.
		_told_for += dt
		if _told_for > LEADS_FOR:
			_let_go(ant)
		return
	var there := _meets_at(ant, yours, world)
	var gap := ant.position.distance_to(there)
	var home := surface.nearest_entrance(there)
	var goal := there
	if has_met and gap < TURNS_BACK_FROM:
		goal = home.place
	ant.wanted_bearing = (goal - ant.position).angle()
	# On the way home it does not get ahead further than the other can see.
	var share := speed if not has_met or gap < KEEPS_AHEAD or gap >= TURNS_BACK_FROM else 0.0
	if share > 0.0:
		world.movement().walk(ant, share, dt, surface)
	else:
		ant.bearing = rotate_toward(ant.bearing, (there - ant.position).angle(), world.movement().turn_rate * dt)
	ant.position = ant.position.clamp(Vector2.ZERO, surface.size)
	# Home again, with the other behind it. On its way to that one it minds no hole, or it would be gone in the first one that lies in its way: a second entrance, or what a worm has dug.
	if has_met and surface.is_going_in(ant):
		world.come_in(ant)
		ant.state = Ant.State.IDLE
