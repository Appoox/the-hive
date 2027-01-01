# sim/brawl.gd
# What happens when ants of two colonies meet (DESIGN.md §9.2), outside and in the nest of one of them (Visits). They behave as black garden ants do: whoever smells a stranger close by attacks it and calls the nestmates who are near, and
# the nest sends nobody (https://difusion.ulb.ac.be/vufind/Record/ULB-DIPOT:oai:dipot.ulb.ac.be:2013/127955/TOC). So it counts who has more friends there. Whoever is too weak runs.
#
# Whoever bites has hold of the other. That one can hardly walk any more, and has to tear itself loose, tug by tug. Then the one that had hold of it stands there for a moment and does nothing.
#
# Both colonies go by the same rules, and so does the ant that a thumb steers, but for one thing: when that one bites, runs or tugs is up to the thumb.
class_name Brawl
extends RefCounted

# How often everybody looks whether there is a stranger, in seconds.
const LOOKS_EVERY := 0.2
# From how close they bite, how far the other one has to get away at once for them to lose hold of it, how far away one gives up, and within what distance one counts friends and strangers, in tiles. The player's ant reaches a little further, or one would have to aim.
const BITES_FROM := 0.95
const LOSES_HOLD_FROM := 1.8
const YOU_REACH := 1.25
const GIVES_UP := 5.0
const COUNTS_WITHIN := 4.5
# How long one runs, in seconds, and how much faster than it walks.
const RUNS_FOR := 3.0
const RUNS_FASTER := 1.25
# An ant that wants to run and is held tugs so often, in seconds.
const TUGS_EVERY := 0.3
# One that runs before anybody has bitten it loses this share of the ground that one loses after a fight. And from this much scent on a worker is on a trail.
const JUST_RUNS := 0.35
const ON_TRAIL := 0.2
# No two bite alike: by up to this share harder or softer.
const BITES_DIFFER := 0.25
# IN A NEST. How often the way to the strangers is worked out again, in seconds, and how far off along that way whoever lives there gives them up, in tiles.
const WAYS_EVERY := 0.4
const GIVES_UP_INSIDE := 9.0
# From how close one bites the queen, in tiles. And several that have hold of the same ant cling to it so far apart.
const REACHES_QUEEN := 1.5
# From so many strangers in the nest on whoever notices them raises the alarm.
const ALARMS_FROM := 3
# Below this share of all that it can take an ant drops what it is carrying off.
const LETS_GO_BELOW := 0.8
const CLINGS_APART := 0.28

# From how far off one smells that an ant is a stranger, and from how far nestmates hear that somebody fights, in tiles.
var smelled_from := 0.0
var calls_from := 0.0
# How much a bite hurts, in a second. An ant can take as much as a soldier can from the worm (Raids.soldier_health).
var worker_bite := 0.0
var soldier_bite := 0.0
# How many workers a soldier counts for, how much bolder an ant is that is nearer to its own nest than to the other, or shyer, and how many friends there have to be for every stranger, with all that
# counted.
var soldier_counts := 1.0
var bolder_at_home := 1.0
var brawls_from := 0.0
# From which share of all it can take down one runs from a stronger lot, and how long it takes to get over all of it, in seconds.
var runs_below := 0.0
var heals_in := 1.0
# How fast an ant still is while one stranger has hold of it, as a share, how many tugs it takes to get rid of that one, and for how long it does nothing then, in seconds.
var held_speed := 1.0
var tugs_to_free := 1.0
var dazed_for := 0.0
# How much a queen can take.
var queen_lasts := 1.0
# How much stronger the strangers in its nest may be than those who are near for an ant to go for them.
var dares_inside := 1.0
# Whose ground it is where they meet, or null (Rivals).
var border: Border
# How many have died in brawls so far, of the first colony and of the second.
var lost := PackedInt32Array([0, 0])

var _until_look := 0.0
var _until_way := 0.0


func take(own: Dictionary) -> void:
	smelled_from = float(own["smelled_from"])
	calls_from = float(own["calls_from"])
	worker_bite = float(own["worker_bite"])
	soldier_bite = float(own["soldier_bite"])
	soldier_counts = float(own["soldier_counts"])
	bolder_at_home = float(own["bolder_at_home"])
	brawls_from = float(own["brawls_from"])
	runs_below = float(own["runs_below"])
	heals_in = float(own["heals_in"])
	held_speed = float(own["held_speed"])
	tugs_to_free = float(own["tugs_to_free"])
	dazed_for = float(own["dazed_for"])
	queen_lasts = float(own["queen_lasts"])
	dares_inside = float(own["dares_inside"])


# One tick of `dt` seconds. `ours` are all nests of the first colony (Kin), who fight side by side outside, and `two` is the other colony. The two take turns in being first.
func update(ours: Array[World], two: World, dt: float) -> void:
	_until_look -= dt
	var looks := _until_look <= 0.0
	if looks:
		_until_look += LOOKS_EVERY
	_until_way -= dt
	var ways := _until_way <= 0.0
	if ways:
		_until_way += WAYS_EVERY
	var theirs: Array[World] = [two]
	var first: Array[World] = ours + theirs if floori(ours[0].tick_count / float(ours[0].stride)) % 2 == 0 else theirs + ours
	for world in first:
		_begin(world.surface.ants, dt)
	for world in first:
		_go_on(world, dt, looks)
	for world in first:
		_let_them_drop(world.surface.ants, world, theirs if world != two else ours)
	for world in first:
		_end(world.surface.ants, world)
	for host in first:
		# Bites on a queen heal as those on any ant do, so what counts is how many bite her at once.
		host.nest.queen.health = minf(host.nest.queen.health + dt / heals_in, 1.0)
		if host.nest.visitors.is_empty() and not host.nest.is_disturbed:
			continue
		_begin(host.nest.ants, dt)
		_begin(host.nest.visitors, dt)
		_go_on_inside(host, dt, looks, ways)
		_let_them_drop(host.nest.visitors, two if host != two else ours[0], [host])
		_end(host.nest.ants, host)
		_end(host.nest.visitors, host)
		host.nest.is_disturbed = not host.nest.visitors.is_empty() or host.nest.ants.any(func(ant: Ant) -> bool: return ant.state == Ant.State.BRAWLING)
	for one in ours:
		_take_away_dead(one, 0)
	_take_away_dead(two, 1)


func _begin(ants: Array[Ant], dt: float) -> void:
	for ant in ants:
		ant.holders = 0
		ant.dazed_left = maxf(ant.dazed_left - dt, 0.0)


# Whoever is bitten hard enough lets go of what it is carrying off, and runs. A larva that it drops outside goes home with those who have bitten it, to the nearest of their nests. Only a thumb holds on.
func _let_them_drop(ants: Array[Ant], own: World, others: Array[World]) -> void:
	for ant in ants:
		if ant.holders == 0 or ant.is_steered or ant.carried == Ant.Carried.NOTHING or ant.health > own.raids().soldier_health * LETS_GO_BELOW:
			continue
		var larva := ant.larva if ant.carried == Ant.Carried.LARVA else null
		var other := others[0] if ant.is_abroad else nearest_of(others, ant.position)
		if larva != null:
			own.brood().let_go(ant)
			larva.place = other.nest.floor_below(ant.position + ant.normal * 0.2) if ant.is_abroad else ant.position
			if not ant.is_abroad:
				own.colony.larvae.erase(larva)
				other.colony.adopt(larva)
		else:
			(other.nest if ant.is_abroad else own.scenes[ant.scene_id]).let_fall(ant)
		if not ant.is_abroad:
			_start_to_run(ant, ant)


# Which of these nests has the nearest hole.
static func nearest_of(nests: Array[World], place: Vector2) -> World:
	var nearest := nests[0]
	for one in nests if nests.size() > 1 else [] as Array[World]:
		if one.surface.nearest_entrance(place).place.distance_to(place) < nearest.surface.nearest_entrance(place).place.distance_to(place):
			nearest = one
	return nearest


# How fast each of them is on the next tick, and whether the player's has just been caught.
func _end(ants: Array[Ant], world: World) -> void:
	for ant in ants:
		ant.held_share = held_speed / ant.holders if ant.holders > 0 else 1.0
		if ant.is_steered and ant.holders > 0 and not ant.was_held:
			world.report(SimEvent.Type.ANT_HELD, ant.scene_id, ant.position, ant.id)
		ant.was_held = ant.holders > 0


# Everybody from one nest who is outside.
func _go_on(own: World, dt: float, looks: bool) -> void:
	var strangers := own.surface.others
	for ant in own.surface.ants:
		if ant.altitude > 0.0 or ant.plant_id >= 0:
			continue
		if ant.state != Ant.State.BRAWLING and ant.holders == 0:
			ant.health = minf(ant.health + own.raids().soldier_health / heals_in * dt, own.raids().soldier_health)
		if ant.is_steered:
			_obey(ant, own, strangers, dt)
			continue
		if ant.state != Ant.State.BRAWLING and looks and not strangers.is_empty():
			_look_around(ant, own)
		if ant.state != Ant.State.BRAWLING:
			continue
		if ant.dazed_left > 0.0:
			ant.is_biting = false
			continue
		var foe := _foe_of(ant, strangers)
		if ant.runs_for > 0.0:
			_run(ant, foe, own, strangers, dt)
		elif foe == null or foe.position.distance_to(ant.position) > GIVES_UP:
			_find_another(ant, own, strangers)
		else:
			_fight(ant, foe, own, dt)


static func can_be_bitten(ant: Ant) -> bool:
	return ant.altitude <= 0.0 and ant.plant_id < 0 and ant.health > 0.0


# Whether an ant does something about a stranger that it smells.
func _look_around(ant: Ant, own: World) -> void:
	if ant.state == Ant.State.CALLING or ant.state > Ant.State.PULLING and not ant.state in [Ant.State.ATTACKING, Ant.State.PAVING, Ant.State.ROOFING, Ant.State.TIDYING, Ant.State.FOLLOWING]:
		return  # It has something more important to do.
	var foe := SpatialIndex.nearest_of(own.surface.others, ant.position, smelled_from, can_be_bitten)
	if foe == null:
		_keep_off(ant, own)
		return
	if ant.carried != Ant.Carried.NOTHING or not dares(ant, own):
		_start_to_run(ant, foe)  # With its jaws full it cannot bite.
		return
	_attack(ant, foe)
	for friend in SpatialIndex.all_near(own.surface.ants_of_colony(), ant.position, calls_from):
		if friend != ant and (friend.state <= Ant.State.HAULING_SPOIL or friend.state == Ant.State.FOLLOWING) and friend.carried == Ant.Carried.NOTHING and not friend.is_steered and can_be_bitten(friend):
			_attack(friend, foe)


# Whether an ant would take on the strangers around it, by how many friends it has there.
func dares(ant: Ant, own: World) -> bool:
	var strangers := _strength_near(ant.position, own.surface.others)
	if strangers <= 0.0:
		return true
	# At home it is bolder, and on their ground that much shyer. Right on the border it is neither.
	var ours := border.at(ant.position) * (-1.0 if own.is_rival() else 1.0) if border != null else 0.0
	return _strength_near(ant.position, own.surface.ants_of_colony()) * pow(bolder_at_home, ours) >= strangers * brawls_from


func _strength_near(place: Vector2, ants: Array[Ant]) -> float:
	var strength := 0.0
	for ant in SpatialIndex.all_near(ants, place, COUNTS_WITHIN):
		if can_be_bitten(ant):
			strength += soldier_counts if ant.caste == Ant.Caste.SOLDIER else 1.0
	return strength


func _attack(ant: Ant, foe: Ant) -> void:
	ant.insect_id = -1
	ant.state = Ant.State.BRAWLING
	ant.foe_id = foe.id
	ant.runs_for = 0.0


func _start_to_run(ant: Ant, foe: Ant) -> void:
	if border != null and ant.scene_id == SceneSim.SceneId.SURFACE:
		# Whoever gives way loses ground, and more of it after a real fight.
		border.win(ant.position, ant.id >= World.FIRST_OF_GUESTS, 1.0 if ant.was_held else JUST_RUNS)
	ant.insect_id = -1
	ant.state = Ant.State.BRAWLING
	ant.foe_id = foe.id
	ant.runs_for = RUNS_FOR
	ant.is_biting = false


func _fight(ant: Ant, foe: Ant, own: World, dt: float) -> void:
	var gap := foe.position.distance_to(ant.position)
	ant.wanted_bearing = (foe.position - ant.position).angle()
	ant.is_biting = gap <= (LOSES_HOLD_FROM if ant.is_biting else BITES_FROM)
	if ant.is_biting:
		# It is dragged along rather than let go.
		ant.position = foe.position - Vector2.from_angle(ant.wanted_bearing) * minf(gap, BITES_FROM)
		ant.bearing = rotate_toward(ant.bearing, ant.wanted_bearing, own.movement().turn_rate * dt)
		_bite(ant, foe, dt)
	else:
		_walk(ant, own, dt)
	if ant.health < own.raids().soldier_health * runs_below and not dares(ant, own):
		_start_to_run(ant, foe)


func _bite(ant: Ant, foe: Ant, dt: float) -> void:
	foe.holders += 1
	var hard := soldier_bite if ant.caste == Ant.Caste.SOLDIER else worker_bite
	foe.health -= hard * (1.0 + BITES_DIFFER * sin(ant.id * 2.39 + foe.id)) * dt
	if not foe.is_steered and not foe.is_abroad and (foe.state <= Ant.State.PULLING or foe.state == Ant.State.FOLLOWING) and foe.carried == Ant.Carried.NOTHING:
		_attack(foe, ant)  # Whoever is bitten bites back.
	elif not foe.is_steered and not foe.is_abroad and foe.state == Ant.State.ERRAND and foe.carried == Ant.Carried.NOTHING:
		_start_to_run(foe, ant)  # A scout has something better to do.


# It tugs so many times. The first that has hold of it loses that at last, and stands there for a moment.
func tug(ant: Ant, times: float, strangers: Array[Ant]) -> void:
	for one in strangers:
		if times <= 0.0:
			return
		if one.is_biting and one.foe_id == ant.id:
			var needed := (1.0 - one.loosened) * tugs_to_free
			one.loosened += minf(times, needed) / tugs_to_free
			times -= needed
			if one.loosened >= 1.0 - 1e-6:  # Six sixths are not quite one.
				one.loosened = 0.0
				one.is_biting = false
				one.dazed_left = dazed_for


# Away from it, but rather toward home.
func _run(ant: Ant, foe: Ant, own: World, strangers: Array[Ant], dt: float) -> void:
	ant.is_biting = false
	ant.runs_for -= dt
	if ant.was_held:
		tug(ant, dt / TUGS_EVERY, strangers)
	var home := (own.surface.nearest_entrance(ant.position).place - ant.position).normalized()
	var away := (ant.position - foe.position).normalized() if foe != null else home
	ant.wanted_bearing = (away + home * 0.6 if away.dot(home) > -0.6 else away).angle()
	_walk(ant, own, dt, RUNS_FASTER)
	if ant.runs_for <= 0.0:
		_calm_down(ant, own)


func _find_another(ant: Ant, own: World, strangers: Array[Ant]) -> void:
	var next := SpatialIndex.nearest_of(strangers, ant.position, COUNTS_WITHIN, can_be_bitten)
	if next == null:
		_calm_down(ant, own)
	else:
		ant.foe_id = next.id
		ant.loosened = 0.0


func _calm_down(ant: Ant, own: World) -> void:
	ant.foe_id = -1
	ant.runs_for = 0.0
	ant.loosened = 0.0
	ant.is_biting = false
	if own.leading().has(ant):
		ant.state = Ant.State.FOLLOWING  # Back into the row.
		return
	own.foraging().take_over(ant)


func _walk(ant: Ant, own: World, dt: float, share := 1.0) -> void:
	own.movement().walk(ant, share, dt, own.surface)
	ant.position = own.surface.beside_trunks(ant.position.clamp(Vector2.ZERO, own.surface.size), ant.bearing)


# The ant that a thumb steers. With the button it bites whatever stranger is in reach (Handling), and with strokes it tears itself loose.
func _obey(ant: Ant, own: World, strangers: Array[Ant], dt: float) -> void:
	if ant.tugs_due > 0:
		if ant.was_held:
			tug(ant, ant.tugs_due, strangers)
			own.report(SimEvent.Type.ANT_TUGGED, ant.scene_id, ant.position, ant.id)
		ant.tugs_due = 0
	var foe := stranger_in_reach(ant, strangers) if ant.bites_strangers else null
	ant.foe_id = foe.id if foe != null else -1
	if foe == null:
		return
	ant.is_biting = true
	ant.wanted_bearing = (foe.position - ant.position).angle()
	ant.bearing = rotate_toward(ant.bearing, ant.wanted_bearing, own.movement().turn_rate * dt)
	_bite(ant, foe, dt)


# The stranger that the player's ant could bite where it stands, or null.
static func stranger_in_reach(ant: Ant, strangers: Array[Ant]) -> Ant:
	if not can_be_bitten(ant) or ant.carried != Ant.Carried.NOTHING:
		return null
	return SpatialIndex.nearest_of(strangers, ant.position, YOU_REACH, can_be_bitten)


# Workers do not like to go where it smells of the others: black garden ants avoid the footprints of other colonies.
func _keep_off(ant: Ant, own: World) -> void:
	if ant.state != Ant.State.FORAGING:
		return
	if border == null:
		return
	var way := border.turns_to(ant, not own.is_rival(), not ant.is_scouting and own.surface.forage_scent.at(ant.position) > ON_TRAIL, own.surface.entrance_of(ant).place)
	if way < INF:
		ant.wanted_bearing = way
		ant.stride_left = maxf(ant.stride_left, 2.0)


func _foe_of(ant: Ant, strangers: Array[Ant]) -> Ant:
	for one in strangers:
		if one.id == ant.foe_id:
			return one if can_be_bitten(one) else null
	return null


# Visitors that have died are up to Visits.
func _take_away_dead(own: World, which: int) -> void:
	var are_inside := own.nest.is_disturbed
	for ant: Ant in (own.surface.ants + own.nest.ants if are_inside else own.surface.ants).filter(func(one: Ant) -> bool: return one.health <= 0.0):
		lost[which] += 0 if ant.was_eaten else 1
		if border != null and ant.scene_id == SceneSim.SceneId.SURFACE and not ant.was_eaten:
			border.win(ant.position, own.is_rival())
		own.kill(ant, ant.was_eaten)


# --- In a nest ----------------------------------------------------------------------------------------

# Everybody in the nest of `host`, where some of the other colony are on a visit. Those who live there go after a stranger along the walls, and those who are on a visit fight back.
func _go_on_inside(host: World, dt: float, looks: bool, ways: bool) -> void:
	var nest := host.nest
	var visitors := nest.visitors
	if visitors.is_empty():
		nest.way_to_visitors = null
	elif ways and nest.ants.any(func(ant: Ant) -> bool: return ant.state == Ant.State.BRAWLING):
		var places := PackedVector2Array()
		for ant in visitors:
			places.append(ant.position)
		nest.way_to_visitors = DistanceField.to_any(nest.terrain, places, host.movement().step_across_reach, host.movement().step_cost())
	for ant in nest.ants:
		if ant.is_steered:
			_obey(ant, host, visitors, dt)
			continue
		if ant.state != Ant.State.BRAWLING:
			ant.health = minf(ant.health + host.raids().soldier_health / heals_in * dt, host.raids().soldier_health)
			if looks and not visitors.is_empty():
				_look_around_inside(ant, host)
		if ant.state == Ant.State.BRAWLING:
			_chase(ant, host, dt)
	for ant in visitors:
		host.movement().keep_hold(ant, nest.terrain)
		if ant.is_steered:
			_obey(ant, host, nest.ants, dt)
			if ant.bites_strangers and ant.foe_id < 0:
				bite_queen(ant, host, dt)
		elif ant.dazed_left <= 0.0:
			_fight_back(ant, host, dt)


# Whether nothing but air is between two ants in a nest.
static func is_in_sight(one: Ant, other: Ant, terrain: Terrain) -> bool:
	var from := NestSim.nose_of(one)
	var to := NestSim.nose_of(other)
	return from.distance_to(to) < 0.05 or Surface.first_hit(terrain, from, from.direction_to(to), from.distance_to(to)).is_empty()


# Whoever lives there and smells a stranger goes for it, and calls the others who are near. With its jaws full an ant has other things to do, and so has one that is after the worm.
func _look_around_inside(ant: Ant, host: World) -> void:
	if not _is_free(ant, host) or is_badly_hurt(ant, host):
		return
	var nest := host.nest
	var foe := SpatialIndex.nearest_of(nest.visitors, ant.position, smelled_from, func(one: Ant) -> bool: return can_be_bitten(one) and is_in_sight(ant, one, nest.terrain))
	if foe == null:
		return
	if _strength_near(ant.position, nest.ants) * dares_inside < _strength_near(ant.position, nest.visitors):
		_start_to_run(ant, foe)
		return
	_attack(ant, foe)
	for friend in SpatialIndex.all_near(nest.ants, ant.position, calls_from):
		if friend != ant and not friend.is_steered and _is_free(friend, host) and not is_badly_hurt(friend, host):
			_attack(friend, foe)
	if nest.visitors.size() >= ALARMS_FROM and not nest.is_alarmed:
		host.alarm().raise(ant, host)  # That is more than a single thief.


# Whether an ant has been bitten so often that it would rather live.
func is_badly_hurt(ant: Ant, own: World) -> bool:
	return ant.health < own.raids().soldier_health * runs_below


static func _is_free(ant: Ant, host: World) -> bool:
	return ant.carried == Ant.Carried.NOTHING and (ant.state <= Ant.State.DIGGING or ant.state == Ant.State.HAULING_SPOIL or (ant.state == Ant.State.ATTACKING and not host.raids().is_about()))


# After the stranger, along whatever leads there, until it has hold of it. It gives up if that has got too far away.
func _chase(ant: Ant, host: World, dt: float) -> void:
	var nest := host.nest
	host.movement().keep_hold(ant, nest.terrain)
	if ant.dazed_left > 0.0:
		ant.is_biting = false
		return
	var way := nest.way_to_visitors
	var is_lost := way == null or not ant.is_on_surface() or way.distance_from(ant.square, ant.segment_index) > GIVES_UP_INSIDE
	if ant.runs_for > 0.0:
		ant.is_biting = false
		ant.runs_for -= dt
		if ant.was_held:
			tug(ant, dt / TUGS_EVERY, nest.visitors)
		if ant.runs_for <= 0.0 or is_lost:
			_calm_down(ant, host)
		else:
			host.movement().flee(ant, nest.terrain, way, dt)
		return
	if is_badly_hurt(ant, host):
		# It has had enough, and gets away if it can.
		ant.is_biting = false
		ant.runs_for = RUNS_FOR
		return
	var foe := _foe_of(ant, nest.visitors)
	if foe == null or (foe.position.distance_to(ant.position) > smelled_from * 2.0 and not ant.is_biting):
		foe = SpatialIndex.nearest_of(nest.visitors, ant.position, INF, can_be_bitten)
		ant.foe_id = foe.id if foe != null else -1
		ant.loosened = 0.0
	if foe == null or (is_lost and way != null and ant.is_on_surface()):
		_calm_down(ant, host)
		return
	var gap := ant.position.distance_to(foe.position)
	ant.is_biting = gap <= LOSES_HOLD_FROM if ant.is_biting else gap <= BITES_FROM and is_in_sight(ant, foe, nest.terrain)
	if ant.is_biting:
		_cling(ant, foe, host)
		_bite(ant, foe, dt)
	elif way != null:
		host.movement().follow(ant, nest.terrain, way, dt)


# It is dragged along by whoever it has hold of, on whatever that one walks on.
func _cling(ant: Ant, foe: Ant, host: World) -> void:
	if not foe.is_on_surface() or foe.crossing:
		return
	var there := {"square": foe.square, "index": foe.segment_index, "point": foe.position}
	var off := BITES_FROM * 0.85 + CLINGS_APART * maxi(foe.holders - 1, 0)
	var ahead := Surface.along(host.nest.terrain, there, off, true)
	var behind := Surface.along(host.nest.terrain, there, off, false)
	var is_ahead: bool = not ahead.is_empty() and (behind.is_empty() or ahead["point"].distance_to(ant.position) <= behind["point"].distance_to(ant.position))
	if ahead.is_empty() and behind.is_empty():
		return
	host.movement().take_place(ant, host.nest.terrain, ahead if is_ahead else behind, not is_ahead)


# A visitor that nobody steers bites whoever attacks and is closest, or tears itself loose. It lets those be who only live there, and those that run.
func _fight_back(ant: Ant, host: World, dt: float) -> void:
	var foe := SpatialIndex.nearest_of(host.nest.ants, ant.position, BITES_FROM, func(one: Ant) -> bool: return can_be_bitten(one) and (one.is_steered or (one.state == Ant.State.BRAWLING and one.runs_for <= 0.0)))
	ant.is_biting = foe != null and ant.carried == Ant.Carried.NOTHING
	ant.foe_id = foe.id if foe != null else -1
	if ant.is_biting:
		_bite(ant, foe, dt)
	elif ant.was_held:
		tug(ant, dt / TUGS_EVERY, host.nest.ants)


# A queen can take more than any other ant, and does not fight back.
func bite_queen(ant: Ant, host: World, dt: float) -> void:
	var queen := host.nest.queen
	if not can_bite_queen(ant, host):
		return
	ant.is_biting = true
	queen.health -= (soldier_bite if ant.caste == Ant.Caste.SOLDIER else worker_bite) / queen_lasts * dt
	if queen.health <= 0.0:
		host.lose_queen()


static func can_bite_queen(ant: Ant, host: World) -> bool:
	return ant.is_abroad and ant.carried == Ant.Carried.NOTHING and not host.colony.is_queen_dead and host.nest.queen.place.distance_to(ant.position) <= REACHES_QUEEN
