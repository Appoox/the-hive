# sim/brawl.gd
# What happens outside when ants of two colonies meet (DESIGN.md §15.10). They behave as black garden ants do: whoever smells a stranger close by attacks it and calls the nestmates who are near, and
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
# No two bite alike: by up to this share harder or softer.
const BITES_DIFFER := 0.25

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
# How close workers get to the nest of the others before they turn round, in tiles.
var keeps_off := 0.0
# How many have died in brawls so far, of the first colony and of the second.
var lost := PackedInt32Array([0, 0])

var _until_look := 0.0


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
	keeps_off = float(own["keeps_off"])


# One tick of `dt` seconds. The two take turns in being first.
func update(one: World, two: World, dt: float) -> void:
	_until_look -= dt
	var looks := _until_look <= 0.0
	if looks:
		_until_look += LOOKS_EVERY
	for world: World in [one, two]:
		for ant in world.surface.ants:
			ant.holders = 0
			ant.dazed_left = maxf(ant.dazed_left - dt, 0.0)
	var first := [one, two] if one.tick_count % 2 == 0 else [two, one]
	_go_on(first[0], first[1], dt, looks)
	_go_on(first[1], first[0], dt, looks)
	for world: World in [one, two]:
		for ant in world.surface.ants:
			# How fast it is on the next tick, and whether it has just been caught.
			ant.held_share = held_speed / ant.holders if ant.holders > 0 else 1.0
			if ant.is_steered and ant.holders > 0 and not ant.was_held:
				world.report(SimEvent.Type.ANT_HELD, ant.scene_id, ant.position, ant.id)
			ant.was_held = ant.holders > 0
	_take_away_dead(one, 0)
	_take_away_dead(two, 1)


# Everybody of one colony who is outside.
func _go_on(own: World, other: World, dt: float, looks: bool) -> void:
	var strangers := other.surface.ants
	for ant in own.surface.ants:
		if ant.altitude > 0.0 or ant.plant_id >= 0:
			continue
		if ant.state != Ant.State.BRAWLING and ant.holders == 0:
			ant.health = minf(ant.health + own.raids().soldier_health / heals_in * dt, own.raids().soldier_health)
		if ant.is_steered:
			_obey(ant, own, strangers, dt)
			continue
		if ant.state != Ant.State.BRAWLING and looks and not strangers.is_empty():
			_look_around(ant, own, other)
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
			_fight(ant, foe, own, other, dt)


static func can_be_bitten(ant: Ant) -> bool:
	return ant.altitude <= 0.0 and ant.plant_id < 0 and ant.health > 0.0


# Whether an ant does something about a stranger that it smells.
func _look_around(ant: Ant, own: World, other: World) -> void:
	if ant.state > Ant.State.PULLING and not ant.state in [Ant.State.ATTACKING, Ant.State.PAVING, Ant.State.ROOFING, Ant.State.TIDYING]:
		return  # It has something more important to do.
	var foe := SpatialIndex.nearest_of(other.surface.ants, ant.position, smelled_from, can_be_bitten)
	if foe == null:
		_keep_off(ant, other)
		return
	if ant.carried != Ant.Carried.NOTHING or not dares(ant, own, other):
		_start_to_run(ant, foe)  # With its jaws full it cannot bite.
		return
	_attack(ant, foe)
	for friend in SpatialIndex.all_near(own.surface.ants, ant.position, calls_from):
		if friend != ant and friend.state <= Ant.State.HAULING_SPOIL and friend.carried == Ant.Carried.NOTHING and not friend.is_steered and can_be_bitten(friend):
			_attack(friend, foe)


# Whether an ant would take on the strangers around it, by how many friends it has there.
func dares(ant: Ant, own: World, other: World) -> bool:
	var strangers := _strength_near(ant.position, other.surface.ants)
	if strangers <= 0.0:
		return true
	var is_near_home := ant.position.distance_to(own.surface.nearest_entrance(ant.position).place) <= ant.position.distance_to(other.surface.nearest_entrance(ant.position).place)
	return _strength_near(ant.position, own.surface.ants) * (bolder_at_home if is_near_home else 1.0 / bolder_at_home) >= strangers * brawls_from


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
	ant.insect_id = -1
	ant.state = Ant.State.BRAWLING
	ant.foe_id = foe.id
	ant.runs_for = RUNS_FOR
	ant.is_biting = false


func _fight(ant: Ant, foe: Ant, own: World, other: World, dt: float) -> void:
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
	if ant.health < own.raids().soldier_health * runs_below and not dares(ant, own, other):
		_start_to_run(ant, foe)


func _bite(ant: Ant, foe: Ant, dt: float) -> void:
	foe.holders += 1
	var hard := soldier_bite if ant.caste == Ant.Caste.SOLDIER else worker_bite
	foe.health -= hard * (1.0 + BITES_DIFFER * sin(ant.id * 2.39 + foe.id)) * dt
	if not foe.is_steered and foe.state <= Ant.State.PULLING and foe.carried == Ant.Carried.NOTHING:
		_attack(foe, ant)  # Whoever is bitten bites back.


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
	own.foraging().take_over(ant)


func _walk(ant: Ant, own: World, dt: float, share := 1.0) -> void:
	own.movement().walk(ant, share * ant.held_share, dt, own.surface)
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
func _keep_off(ant: Ant, other: World) -> void:
	if ant.state != Ant.State.FORAGING:
		return
	var off := ant.position - other.surface.nearest_entrance(ant.position).place
	if off.length() < keeps_off and Vector2.from_angle(ant.wanted_bearing).dot(off) < 0.0:
		ant.wanted_bearing = off.angle()
		ant.stride_left = maxf(ant.stride_left, 2.0)


func _foe_of(ant: Ant, strangers: Array[Ant]) -> Ant:
	for one in strangers:
		if one.id == ant.foe_id:
			return one if can_be_bitten(one) else null
	return null


func _take_away_dead(own: World, which: int) -> void:
	for ant: Ant in own.surface.ants.filter(func(one: Ant) -> bool: return one.health <= 0.0):
		lost[which] += 1
		own.kill(ant)
