# sim/patrol.gd
# Ants of yours that keep an eye on the rivals (DESIGN.md §9.2). By day two of them are on a round, one well behind the other: once around your hill, out to the border and along it, on to where one can see the hill of the others, and back on the other
# side. They notice more than those who look for food. Whoever has seen their scout on your hill, or a troop of them anywhere, runs to you (Raiding, Messenger).
#
# Harvester ants have such patrollers: they are the first who come out in the morning, walk around the ground where the colony looks for food, and return to the nest (https://pmc.ncbi.nlm.nih.gov/articles/PMC3071749).
#
# On the way home from there each looks out for food as well, takes some along and leaves a trail, because a small colony feels it when two workers are missing at the food. And if there are too few workers a soldier goes: those bring no food home anyway. So a poor
# colony gets warned too, and that one needs it most.
#
# They do not fight. They keep clear of strangers, and one that has been bitten all the same runs, and somebody else goes on the next round.
class_name Patrol
extends RefCounted

# The keys this class reads from the "patrol" section of data/tuning.json. Without it nobody goes on patrol.
const ABOVE_ZERO: Array[String] = ["workers_each", "soldiers_each", "lookout", "sees_from"]
const ZERO_OR_MORE: Array[String] = ["ants", "apart"]
const WHOLE: Array[String] = ["ants"]
# THE ROUND. So far from the hole she goes around your hill, in tiles, by so many places. To so far to the side of the straight way she goes out to the border, in radians.
const HILL := 4.5
const AROUND_HILL := 5
const TO_THE_SIDE := 0.5
# She looks at each hole of the others from so far to the side of the straight way, in radians, and if another one is in the way there from further round, up to here.
const AROUND_THEIRS := 0.3
const MOST_AROUND := 2.0
# How close she has to get to each of these places, and how far apart one looks for the border, in tiles.
const GETS_THERE := 0.8
const BORDER_STEP := 1.5
# At the lookout she stands still and looks, for so long, in seconds.
const LOOKS_FOR := 3.0
# She keeps so far away from any stranger, in tiles: they smell her from close by only. How much more she minds that than her way, right beside one.
const KEEPS_CLEAR := 5.0
const MINDS_THEM := 2.6
# This close to home she is one of the others again, in tiles.
const HOME_AGAIN := 6.0
# Whoever is hungrier than that does not go, and one on her way comes home.
const TOO_HUNGRY := 0.4
const COMES_HOME_FROM := 0.7
# How often one on her way home smells about for food, in ticks.
const SNIFFS_EVERY := 10
# If there is no way out for so long she gives up, in seconds.
const PATIENCE := 10.0
# From how much darkness on nobody goes.
const TOO_DARK := 0.5


# One ant and her round.
class Round:
	var ant_id := -1
	# The places that she walks to, one after the other, which is next, and at which of them she stands still for a moment.
	var stops := PackedVector2Array()
	var next := 0
	var looks_at := PackedInt32Array()
	# How long she has stood there, and how long there has been no way out of the nest, in seconds.
	var stood_for := 0.0
	var stuck_for := 0.0


# How many are out at once at most, and how many workers the colony has to have for every one of those that is out, and how many soldiers for every soldier. How long after one the next sets out at the earliest, in seconds.
var ants := 0.0
var workers_each := 1.0
var soldiers_each := 1.0
var apart := 0.0
# How far from the hill of the others they turn round, and from how far they notice strangers, in tiles.
var lookout := 1.0
var sees_from := 1.0
var is_on := false
# The nest of yours that they come from: the one that is nearest to the others, but as long as any are on their round the one that has sent them (Rivals).
var from_nest := 0

var rounds: Array[Round] = []
# How many have set out so far. Every second one goes the other way round.
var set_out := 0
var _until_next := 0.0


static func is_tuning_valid(own: Dictionary) -> bool:
	return own.is_empty() or TuningCheck.passes("Patrol", own, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


func retune(own: Dictionary) -> void:
	is_on = not own.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(own[key]))


# One tick of `dt` seconds. `from_day` is the day on which the scouts of the others begin to come.
func update(yours: World, theirs: World, border: Border, from_day: float, dt: float) -> void:
	if not is_on:
		return
	_until_next = maxf(_until_next - dt, 0.0)
	var is_time := yours.daytime.days >= from_day and not theirs.colony.is_dead and is_weather_for_it(yours)
	for one: Round in rounds.duplicate():
		var ant := yours.find_ant(one.ant_id)
		if ant == null or ant.state != Ant.State.ERRAND or ant.is_steered:
			# She has died or been bitten, runs to you with news, or you go on as her.
			rounds.erase(one)
		elif ant.scene_id == SceneSim.SceneId.NEST:
			if not is_time or not _get_out(one, ant, yours, theirs, border, dt):
				_let_go(one, ant, yours)
		elif not is_time or ant.hunger() >= COMES_HOME_FROM or not _go_on(one, ant, yours, theirs, dt):
			_let_go(one, ant, yours)
		elif _has_smelled_food(one, ant, yours, border):
			# She has seen what she went for. From here on she is a scout like any other.
			_let_go(one, ant, yours, true)
	if is_time and _until_next <= 0.0 and rounds.size() < ants:
		_send(yours)  # While the worm is at home, too. That is a moment that the others like to use.


# Whether the colony can do without one more of this caste. With empty stores every worker has to look for food.
func can_spare(caste: Ant.Caste, yours: World) -> bool:
	if caste == Ant.Caste.WORKER and yours.nest.crumbs_to_spare <= 0:
		return false
	var there := yours.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == caste)
	return there.size() >= (there.filter(has).size() + 1) * (workers_each if caste == Ant.Caste.WORKER else soldiers_each)


# By day, when it does not rain, and not in winter.
static func is_weather_for_it(yours: World) -> bool:
	return yours.daytime.darkness() < TOO_DARK and yours.weather().rain <= 0.0 and yours.seasons().cold() <= 0.0


# Whether this ant is on patrol now.
func has(ant: Ant) -> bool:
	return rounds.any(func(one: Round) -> bool: return one.ant_id == ant.id)


# Whoever of them is outside and sees one of these strangers, or so many of them, or null. The closest one, if there are several.
func who_sees(strangers: Array[Ant], at_least: int, yours: World) -> Ant:
	if rounds.is_empty() or strangers.is_empty():
		return null
	return SpatialIndex.nearest_of(yours.surface.ants, strangers[0].position, INF, func(ant: Ant) -> bool:
		return has(ant) and strangers.filter(func(one: Ant) -> bool: return one.position.distance_to(ant.position) <= sees_from).size() >= at_least)


func _send(yours: World) -> void:
	var next: Ant = null
	for caste: Ant.Caste in [Ant.Caste.WORKER, Ant.Caste.SOLDIER]:
		if next == null and can_spare(caste, yours):
			next = _oldest_idle(caste, yours)
	if next == null:
		return
	next.state = Ant.State.ERRAND
	next.stride_left = 0.0
	var one := Round.new()
	one.ant_id = next.id
	rounds.append(one)
	set_out += 1
	_until_next = apart


# The oldest of those that have nothing to do. Outside is where ants die, and the young ones are still needed at home.
func _oldest_idle(caste: Ant.Caste, yours: World) -> Ant:
	var oldest: Ant = null
	for ant in yours.nest.ants:
		if ant.caste == caste and ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING and not ant.is_steered and ant.is_on_surface() and ant.busy_left <= 0.0 and ant.hunger() < TOO_HUNGRY \
				and (oldest == null or ant.age > oldest.age):
			oldest = ant
	return oldest


# Out of the nest by the nearest hole. Returns whether there is any way.
func _get_out(one: Round, ant: Ant, yours: World, theirs: World, border: Border, dt: float) -> bool:
	var nest := yours.nest
	var entrance := nest.nearest_entrance(ant)
	one.stuck_for = one.stuck_for + dt if nest.distance_to(entrance, ant) == INF else 0.0
	if yours.movement().follow(ant, nest.terrain, entrance.way, dt) and nest.entrance_at(ant) != null:
		ant.entrance_id = nest.entrance_at(ant).id
		yours.go_out(ant)
		var hill := Raiding.hole_of(yours, theirs)
		_plan(one, hill.place if hill != null else yours.surface.entrance_of(ant).place, theirs.surface, border)
	return one.stuck_for <= PATIENCE


# Which places she comes by. `home` is the hole of yours that is nearest to the others: their scout comes there.
func _plan(one: Round, home: Vector2, theirs: SurfaceSim, border: Border) -> void:
	var there := theirs.nearest_entrance(home).place
	var way := home.direction_to(there)
	var side := 1.0 if set_out % 2 == 0 else -1.0
	one.stops.clear()
	for i in range(AROUND_HILL):
		one.stops.append(home + way.rotated(side * TAU * i / AROUND_HILL) * HILL)
	for share: float in [1.0, 0.45]:
		one.stops.append(_on_border(home, way.rotated(side * TO_THE_SIDE * share), there, border))
	for place in _lookouts(home, way, theirs, side):
		one.looks_at.append(one.stops.size())
		one.stops.append(place)
	for share: float in [-0.45, -1.0]:
		one.stops.append(_on_border(home, way.rotated(side * TO_THE_SIDE * share), there, border))
	one.stops.append(home)
	for i in range(one.stops.size()):
		one.stops[i] = one.stops[i].clamp(Vector2.ONE * SurfaceSim.EDGE_MARGIN, theirs.size - Vector2.ONE * SurfaceSim.EDGE_MARGIN)


# From where she looks at the holes of the others, in the order in which she comes by. That is as far from each as `lookout` says, and no closer to any other. If there is only one she looks at it from both sides.
func _lookouts(home: Vector2, way: Vector2, theirs: SurfaceSim, side: float) -> Array[Vector2]:
	var holes := theirs.entrances.filter(func(entrance: Entrance) -> bool: return not entrance.is_fallen_in)
	var places: Array[Vector2] = []
	for hole: Entrance in holes:
		var back := hole.place.direction_to(home) * lookout
		var turn := AROUND_THEIRS
		while turn < MOST_AROUND and holes.any(func(other: Entrance) -> bool: return other.place.distance_to(hole.place + back.rotated(-side * turn)) < lookout - 1.0):
			turn += AROUND_THEIRS
		places.append(hole.place + back.rotated(-side * turn))
		if holes.size() == 1:
			places.append(hole.place + back.rotated(side * AROUND_THEIRS))
	places.sort_custom(func(one: Vector2, other: Vector2) -> bool: return side * way.cross(one - home) > side * way.cross(other - home))
	return places


# Where the ground stops being yours on the way out, or halfway if there is no border.
static func _on_border(home: Vector2, way: Vector2, there: Vector2, border: Border) -> Vector2:
	var far := home.distance_to(there) / 2.0
	if border == null or not border.is_on or border.ground.is_empty():
		return home + way * far
	var off := HILL
	while off < far * 1.6 and border.at(home + way * off) > 0.0:
		off += BORDER_STEP
	return home + way * off


# From one place to the next, and around whoever of the others is in the way. Returns whether there is another.
func _go_on(one: Round, ant: Ant, yours: World, theirs: World, dt: float) -> bool:
	if one.next >= one.stops.size() or (one.next == one.stops.size() - 1 and ant.position.distance_to(one.stops[-1]) <= HOME_AGAIN):
		return false
	var goal := one.stops[one.next]
	var stranger := SpatialIndex.nearest_of(theirs.surface.ants, ant.position, KEEPS_CLEAR, Brawl.can_be_bitten)
	if stranger != null and ant.position.distance_to(goal) > GETS_THERE:
		var away := ant.position - stranger.position
		var share := 1.0 - away.length() / KEEPS_CLEAR
		goal = ant.position + (ant.position.direction_to(goal) + away.normalized() * share * MINDS_THEM).normalized() * KEEPS_CLEAR
	if not Leading.walk_to(ant, goal, GETS_THERE, 1.0, yours, dt):
		return true
	# With one of them right beside her she does not wait at the lookout.
	if one.next in one.looks_at and one.stood_for < LOOKS_FOR and stranger == null:
		one.stood_for += dt
		return true
	one.stood_for = 0.0
	one.next += 1
	return true


# Whether one who is through with looking at the others, and back on your ground, smells anything that is worth taking home.
func _has_smelled_food(one: Round, ant: Ant, yours: World, border: Border) -> bool:
	if ant.caste != Ant.Caste.WORKER or one.looks_at.is_empty() or one.next <= one.looks_at[-1] or not yours.is_every(SNIFFS_EVERY):
		return false
	if border != null and border.at(ant.position) < 0.0:
		return false
	return yours.surface.smelliest_near(ant.position, ant) != Vector2.INF


# She is one of the others again. If she is outside she goes home, or looks for the food that she smells.
func _let_go(one: Round, ant: Ant, yours: World, looks_for_food := false) -> void:
	rounds.erase(one)
	yours.foraging().take_over(ant)
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		ant.state = Ant.State.FORAGING if looks_for_food else Ant.State.RETURNING
		ant.is_scouting = looks_for_food
