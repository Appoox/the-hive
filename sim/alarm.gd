# sim/alarm.gd
# Alarm scent (DESIGN.md §5, §15.4): who raises it and how strongly, how it gets from one
# scene into the other, and which ants it rouses. What they do then is up to Defence.
#
# Every ant that meets the worm raises it, weakly, and so does one that is killed. The
# player raises it with a button, about five times as strongly. Either way the ant lays it
# for a few seconds wherever it goes, and less and less of it. So the scent is strongest
# where the ant was when it began, and that is where the worm is. Whoever follows it uphill
# gets there.
#
# Scent alone does not get far through a nest. So ants that smell alarm pass it on: each lays
# a little of it itself, once, on its way to the brood or to the fight. That is how alarm
# runs through a real nest too. They only do so while it is fresh. Otherwise they would go on
# alarming each other for ever.
class_name Alarm
extends RefCounted

# The keys this class reads from the "pheromone" section of data/tuning.json: those that
# must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["alarm_lay_time", "alarm_threshold"]
const ZERO_OR_MORE: Array[String] = ["player_alarm_strength", "ant_alarm_strength", "death_alarm_burst", "entrance_transfer_rate"]
# How often it is looked whether there is alarm in the nest, and where it comes from, in
# seconds.
const LOOK_INTERVAL := 0.5
# The way there is only worked out anew when that place has moved by so many tiles.
const MOVED := 1.5
# Alarm is fresh for so long after somebody has raised it, in seconds. An ant that passes it
# on lays it for this share of the time that one does who raises it.
const FRESH := 8.0
const PASSED_ON := 0.5
# How far below the top of an entrance the scent passes from one scene into the other, in
# tiles.
const LINK_DEPTH := 0.5

# How long an ant lays alarm once it has begun, in seconds, and how much a second it lays at
# first: the player's, and any other.
var lay_time: float
var player_strength: float
var ant_strength: float
# How much there is at once where an ant is killed.
var death_burst: float
# How much alarm an ant has to smell to react to it.
var threshold: float
# The share of the alarm on either side of an entrance that goes over to the other on every
# tick.
var transfer: float

var _until_look := 0.0
# How much longer the alarm is fresh, in seconds, and how long ago any was raised in the nest
# itself.
var _fresh_left := 0.0
var _raised_inside_ago := INF
# Where nest.way_to_alarm leads.
var _way_leads_to := Vector2.INF


# Reads and checks what it needs of the "pheromone" tuning section. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(pheromone_tuning: Dictionary) -> Alarm:
	if not TuningCheck.passes("Alarm", pheromone_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	# At more than a half, more would go over than makes both sides alike.
	if float(pheromone_tuning["entrance_transfer_rate"]) > 0.5:
		push_error("Alarm: entrance_transfer_rate must be at most 0.5, got %s." % float(pheromone_tuning["entrance_transfer_rate"]))
		return null
	var alarm := Alarm.new()
	alarm.lay_time = float(pheromone_tuning["alarm_lay_time"])
	alarm.player_strength = float(pheromone_tuning["player_alarm_strength"])
	alarm.ant_strength = float(pheromone_tuning["ant_alarm_strength"])
	alarm.death_burst = float(pheromone_tuning["death_alarm_burst"])
	alarm.threshold = float(pheromone_tuning["alarm_threshold"])
	alarm.transfer = float(pheromone_tuning["entrance_transfer_rate"])
	return alarm


# An ant raises the alarm: it begins to lay it, or begins again.
func raise(ant: Ant, world: World) -> void:
	ant.alarm_left = lay_time
	_note(world, world.scenes[ant.scene_id], world.scenes[ant.scene_id].nose_place(ant))


# An ant that has smelled alarm passes it on, once.
func pass_on(ant: Ant) -> void:
	if _fresh_left > 0.0 and not ant.has_passed_on:
		ant.has_passed_on = true
		ant.alarm_left = maxf(ant.alarm_left, lay_time * PASSED_ON)


# Remembers where there is something to be alarmed about. In the nest that is where soldiers
# go.
func _note(world: World, scene: SceneSim, place: Vector2) -> void:
	_fresh_left = FRESH
	if scene == world.nest:
		_raised_inside_ago = 0.0
		world.nest.alarm_place = place
		world.nest.alarm_entrance = null


# An ant has come in that is still laying alarm: what it was alarmed by is outside. That only
# counts if there is nothing in the nest itself.
func hear_from_outside(nest: NestSim, entrance: Entrance) -> void:
	if _raised_inside_ago > FRESH:
		nest.alarm_place = Vector2(entrance.x, LINK_DEPTH)
		nest.alarm_entrance = entrance


# Every ant that is laying alarm lays some for `dt` seconds, where it is now. The colony
# remembers how much there has been (Colony.hear_alarm).
func lay(world: World, dt: float) -> void:
	for scene in world.scenes:
		for ant in scene.ants:
			if ant.alarm_left <= 0.0:
				continue
			var amount := (player_strength if ant.is_steered else ant_strength) * ant.alarm_left / lay_time * dt
			scene.alarm_scent.lay(scene.nose_place(ant), amount)
			world.colony.hear_alarm(amount)
			ant.alarm_left = maxf(ant.alarm_left - dt, 0.0)


# An ant has been killed here.
func burst(world: World, scene: SceneSim, place: Vector2) -> void:
	_note(world, scene, place)
	scene.alarm_scent.lay(place, death_burst)
	world.colony.hear_alarm(death_burst)


# Whether an ant smells enough alarm where it is to react to it.
func rouses(ant: Ant, scene: SceneSim) -> bool:
	return not scene.alarm_scent.is_empty and scene.alarm_scent.at(scene.nose_place(ant)) >= threshold


# DESIGN.md §3.3 step 2, §5.4: alarm gets through every entrance, both ways, until there is
# as much on the one side as on the other. That is why the hole glows when there is alarm in
# the nest.
func pass_through(nest: NestSim, surface: SurfaceSim) -> void:
	if nest.alarm_scent.is_empty and surface.alarm_scent.is_empty:
		return
	for entrance in nest.entrances:
		nest.alarm_scent.share_with(surface.alarm_scent, Vector2(entrance.x, LINK_DEPTH), entrance.place, transfer)


# Now and then looks whether there is alarm in the nest, and finds the way to where it comes
# from.
func look(nest: NestSim, surface: SurfaceSim, movement: Movement, dt: float) -> void:
	_fresh_left = maxf(_fresh_left - dt, 0.0)
	_raised_inside_ago += dt
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look = LOOK_INTERVAL
	nest.is_alarmed = nest.alarm_scent.strongest().z >= threshold
	if not nest.is_alarmed:
		nest.way_to_alarm = null
		nest.alarm_entrance = null
		return
	# Alarm that comes in by itself, without any ant, comes from outside too.
	for entrance in nest.entrances:
		if nest.alarm_entrance == null and surface.alarm_scent.at(entrance.place) >= maxf(threshold, nest.alarm_scent.at(Vector2(entrance.x, LINK_DEPTH))):
			hear_from_outside(nest, entrance)
	if nest.way_to_alarm == null or nest.alarm_place.distance_to(_way_leads_to) > MOVED:
		_way_leads_to = nest.alarm_place
		nest.way_to_alarm = nest.way_to(nest.alarm_place, movement)
