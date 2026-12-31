# sim/defence.gd
# What ants do when there is a worm, or alarm (DESIGN.md §7.2, §15.4). An ant that sees the
# worm raises the alarm, and so does one that comes across its scent. Soldiers go to where it
# was raised and bite whatever is there. If that is outside they wait for the worm inside the
# entrance. Workers cannot fight, ever: those that see the worm run from it, and those that
# smell alarm in the nest take a larva and carry it away.
#
# The worm's scent keeps soldiers off. Real blind snakes give off something that keeps ants
# away, so that nobody harms them in the nest. So soldiers only dare to bite where there is a lot
# of alarm. It gets there by itself when enough ants have met the worm, but that takes time. The
# player raises it at once.
#
# Where to: out by an entrance that the worm is not using, and if there is none, to the
# chamber that is furthest from the worm. They come back when the alarm has faded.
class_name Defence
extends RefCounted

# What WorldState leaves out. It is looked for again within a second.
const NOT_KEPT: Array[String] = ["way_to_refuge"]
# The keys this class reads from the "combat" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["roused_time", "soldier_heal_time"]
const ZERO_OR_MORE: Array[String] = ["dares_from"]
# How often it is looked where the larvae would be safe, in seconds.
const LOOK_INTERVAL := 1.0
# An ant that carries a larva outside waits this far from the entrance, in tiles.
const WAITS_FROM := Vector2(3.0, 6.0)
# A soldier on the surface sniffs in so many directions, this far around, after so many tiles.
const SNIFFS := 12
const SNIFF_DISTANCE := 2.0
const SNIFF_EVERY := 0.7
# A soldier sees a thief ant from so much further away than the worm would have to be. While it runs
# after one it is not idle, for a little longer than a tick, in seconds.
const SEES_THIEVES := 1.6
const CHASE_TICK := 0.1
# How far from the end of an entrance they wait for a worm that is still outside, in tiles.
const GUARDS_FROM := Vector2(0.8, 2.6)
# A soldier that does not dare to bite keeps this far away from the worm, in tiles: it gives way
# when that comes closer, and goes after it when it gets away.
const KEEPS_OFF := Vector2(1.5, 2.3)
# From how much further away than it can see the worm an ant stops running from it outside.
const FAR_ENOUGH := 1.6

# How long an ant goes on with what the alarm made it do after there is none left where it
# is, in seconds. And how long a soldier takes to get over all that it can take, in seconds.
var roused_time: float
var heal_time: float
# How much alarm there has to be where a soldier is for it to dare to bite the worm.
var dares_from: float
# Where the larvae are taken: out by this entrance, or if that is null, the way to a place in
# the nest. Both null if there is nowhere to go.
var refuge_entrance: Entrance
var way_to_refuge: DistanceField

var _until_look := 0.0


# Reads and checks what it needs of the "combat" tuning section. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(combat_tuning: Dictionary) -> Defence:
	if not TuningCheck.passes("Defence", combat_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	var defence := Defence.new()
	defence.roused_time = float(combat_tuning["roused_time"])
	defence.heal_time = float(combat_tuning["soldier_heal_time"])
	defence.dares_from = float(combat_tuning["dares_from"])
	return defence


# DESIGN.md §3.3 step 6, for the ants that alarm or the worm concerns, in id order: first
# those in the nest, and then those outside. Those that go about their own business
# afterwards do so in the scenes' own update_ants().
func update(world: World, dt: float) -> void:
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOK_INTERVAL
		_look_for_refuge(world)
	# Copies, because an ant may go to the other scene or be killed.
	for ant: Ant in world.nest.ants.duplicate():
		if not ant.is_steered:
			_defend_nest(ant, world, dt)
		elif ant.caste == Ant.Caste.SOLDIER and not ant.is_biting:
			_heal(ant, world, dt)
	for ant: Ant in world.surface.ants.duplicate():
		if not ant.is_steered:
			_defend_outside(ant, world, dt)


# --- The worm's scent -----------------------------------------------------------------------

# Whether an ant comes across the scent of the worm now, and has not in this scene before:
# where that is or has been, or outside where the wind carries it.
func _comes_across_scent(ant: Ant, scene: SceneSim, world: World) -> bool:
	var raids := world.raids_for(scene.id)
	var number := raids.scent_number(scene.id)
	if ant.smelled_worm == number:
		return false
	if (scene.worm_scent.is_empty or scene.worm_scent.at(scene.nose_place(ant)) < world.alarm().threshold) \
			and not (scene == world.surface and raids.is_smelled_from(ant.position, world.surface)):
		return false
	ant.smelled_worm = number
	return true


# Whether a soldier dares to bite. Once it does it goes on, until there is nothing left to be
# alarmed about.
func _dares(ant: Ant, scene: SceneSim) -> bool:
	ant.is_daring = ant.is_daring or dares_from <= 0.0 or scene.alarm_scent.at(scene.nose_place(ant)) >= dares_from
	return ant.is_daring


# --- In the nest ----------------------------------------------------------------------------

func _defend_nest(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var sees := world.raids().is_seen_from(ant.position, nest.id)
	var smells := world.alarm().rouses(ant, nest)
	if _comes_across_scent(ant, nest, world):
		world.alarm().raise(ant, world)
		smells = true  # Its own alarm, if there is no other.
	if world.raids().is_felt_from(ant.position):
		# The ground trembles: a worm is digging its way here. There is nothing to run from or to bite
		# yet, but soldiers come, and the brood is brought away.
		world.alarm().raise(ant, world)
		smells = true
	if sees:
		world.alarm().raise(ant, world)
	if sees or smells:
		ant.roused_left = roused_time
		world.alarm().pass_on(ant)
	else:
		ant.roused_left = maxf(ant.roused_left - dt, 0.0)
		ant.has_passed_on = ant.has_passed_on and ant.roused_left > 0.0
	if ant.caste == Ant.Caste.SOLDIER:
		if ant.state == Ant.State.CARRYING_BROOD and ant.carried == Ant.Carried.LARVA:
			return  # It helps out (Colony.count_castes), and brings that to safety first, as a worker does.
		if ant.state == Ant.State.EATING and not sees and ant.hunger() >= Eating.EATS_IN_ALARM_FROM:
			return  # With an empty stomach it would soon be no help to anybody.
		if sees or smells:
			_leave_work(ant, nest, world)
			ant.state = Ant.State.ATTACKING
		if ant.state == Ant.State.ATTACKING:
			_attack_in_nest(ant, sees, world, dt)
		elif not _chases_thief(ant, world, dt):
			_heal(ant, world, dt)
		return
	if ant.state == Ant.State.CARRYING_BROOD:
		return  # Brood takes it wherever is safe.
	if sees and ant.state != Ant.State.FLEEING:
		ant.state = Ant.State.FLEEING
	if ant.state == Ant.State.FLEEING:
		_flee_in_nest(ant, world, dt)
		return
	if smells:
		_stay_in(ant)


# A soldier that has helped out (Colony.count_castes) lets go of whatever that was about, before it fights.
func _leave_work(ant: Ant, scene: SceneSim, world: World) -> void:
	if ant.state == Ant.State.ATTACKING:
		return
	if ant.larva != null:
		world.brood().let_go(ant)
	if ant.carried == Ant.Carried.SPOIL:
		# If she put it down it could be in everybody's way now.
		ant.carried = Ant.Carried.NOTHING
		ant.load_cells = 0
	elif ant.carried == Ant.Carried.FUNGUS:
		world.garden().put_back(1.0, world.nest)
		ant.carried = Ant.Carried.NOTHING
	scene.let_fall(ant)


# A soldier that sees a thief on the same floor goes for it. Returns whether it does.
func _chases_thief(ant: Ant, world: World, dt: float) -> bool:
	if world.thieves().thieves.is_empty() or ant.normal.y > -0.7:
		return false
	var thief := world.thieves().nearest(ant.position, world.raids().sight * SEES_THIEVES)
	if thief == null or absf(thief.body.position.y - ant.position.y) > 0.4:
		return false
	ant.rest_left = CHASE_TICK  # It does nothing else meanwhile.
	world.brood().go_to(ant, thief.body.position, world, dt)
	return true


func _heal(ant: Ant, world: World, dt: float) -> void:
	ant.health = minf(ant.health + world.raids().soldier_health / heal_time * dt, world.raids().soldier_health)


# A soldier goes where the alarm comes from. If the worm is there it bites it. If the alarm
# comes from outside it goes out.
func _attack_in_nest(ant: Ant, sees: bool, world: World, dt: float) -> void:
	var nest := world.nest
	var movement := world.movement()
	ant.is_biting = false
	if ant.roused_left <= 0.0:
		_calm_down(ant)
		return
	if sees:
		var gap := world.raids().worm.distance_to(ant.position, nest.id)
		if not _dares(ant, nest):
			_keep_off(ant, gap, world, dt)
		elif gap <= world.raids().attack_range:
			ant.is_biting = true
			movement.amble(ant, nest.terrain, 0.0, dt)
		elif nest.way_to_worm != null:
			movement.follow(ant, nest.terrain, nest.way_to_worm, dt)
		else:
			movement.amble(ant, nest.terrain, 0.0, dt)
		return
	if nest.way_to_alarm == null:
		movement.amble(ant, nest.terrain, 0.0, dt)
		return
	if nest.alarm_entrance != null:
		_guard(ant, nest.alarm_entrance, world, dt)
		return
	movement.follow(ant, nest.terrain, nest.way_to_alarm, dt)


# A soldier that does not dare to bite stays near the worm, but out of its way.
func _keep_off(ant: Ant, gap: float, world: World, dt: float) -> void:
	var nest := world.nest
	if nest.way_to_worm != null and gap < KEEPS_OFF.x:
		world.movement().flee(ant, nest.terrain, nest.way_to_worm, dt)
	elif nest.way_to_worm != null and gap > KEEPS_OFF.y:
		world.movement().follow(ant, nest.terrain, nest.way_to_worm, dt)
	else:
		world.movement().amble(ant, nest.terrain, 0.0, dt)


# The alarm comes from outside, so soldiers wait for the worm just inside the entrance. If they
# went out they would meet it one by one, because the last of them has a much longer way than
# the first. Here all of them are at it as soon as it puts its head in.
func _guard(ant: Ant, entrance: Entrance, world: World, dt: float) -> void:
	ant.entrance_id = entrance.id
	var nest := world.nest
	if ant.is_on_surface() and entrance.way.distance_from(ant.square, ant.segment_index) <= lerpf(GUARDS_FROM.x, GUARDS_FROM.y, (ant.id % 4) / 3.0):
		world.movement().amble(ant, nest.terrain, 0.0, dt)
	else:
		world.movement().follow(ant, nest.terrain, entrance.way, dt)


# A worker runs from the worm, along whatever it is on, and out of the nest if that is where
# it leads.
func _flee_in_nest(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.carried == Ant.Carried.SPOIL:
		ant.carried = Ant.Carried.NOTHING  # It is loose soil, and lost among the rest.
	if ant.roused_left <= 0.0 or nest.way_to_worm == null:
		_calm_down(ant)
		return
	world.movement().flee(ant, nest.terrain, nest.way_to_worm, dt)
	var entrance := nest.entrance_at(ant)
	if entrance != null and world.movement().is_at_end(ant, nest.terrain):
		ant.entrance_id = entrance.id
		world.go_out(ant)


# A worker that smells alarm leaves whatever it was doing, and does not go out.
func _stay_in(ant: Ant) -> void:
	ant.discouraged_left = maxf(ant.discouraged_left, roused_time)
	if ant.state == Ant.State.FORAGING or ant.state == Ant.State.DIGGING \
			or (ant.state == Ant.State.HAULING_SPOIL and ant.carried == Ant.Carried.NOTHING):
		ant.state = Ant.State.IDLE


# There is nothing left to be afraid of here.
func _calm_down(ant: Ant) -> void:
	ant.is_biting = false
	ant.is_daring = false
	ant.stride_left = 0.0
	ant.rest_left = 0.0
	if ant.scene_id == SceneSim.SceneId.SURFACE or ant.has_food():
		ant.state = Ant.State.RETURNING
	else:
		ant.state = Ant.State.IDLE


# --- Outside --------------------------------------------------------------------------------

func _defend_outside(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	var raids := world.raids_for(surface.id)
	var sees := raids.is_seen_from(ant.position, surface.id)
	if _comes_across_scent(ant, surface, world):
		world.alarm().raise(ant, world)
		# On the wind it means that the worm itself is near. Whoever is looking for food goes home
		# and brings the news. Where the worm has only been they go on.
		if ant.state == Ant.State.FORAGING and raids.is_smelled_from(ant.position, surface):
			ant.state = Ant.State.RETURNING
	if sees:
		world.alarm().raise(ant, world)
		ant.roused_left = roused_time
	if ant.caste == Ant.Caste.SOLDIER:
		if ant.state == Ant.State.CARRYING_BROOD and ant.carried == Ant.Carried.LARVA:
			return
		if sees:
			_leave_work(ant, surface, world)
			ant.state = Ant.State.ATTACKING
		if ant.state == Ant.State.ATTACKING:
			_attack_outside(ant, sees, world, dt)
		return
	if ant.state == Ant.State.CARRYING_BROOD:
		return
	if sees:
		ant.state = Ant.State.FLEEING
		if ant.carried == Ant.Carried.SPOIL:
			ant.carried = Ant.Carried.NOTHING  # As in the nest: it is loose soil, and lost among the rest.
			ant.load_cells = 0
	if ant.state == Ant.State.FLEEING:
		_flee_outside(ant, sees, world, dt)


# A soldier follows alarm uphill, and bites the worm when it has got there.
func _attack_outside(ant: Ant, sees: bool, world: World, dt: float) -> void:
	var surface := world.surface
	var raids := world.raids_for(surface.id)
	ant.is_biting = false
	if sees:
		var worm := raids.worm
		var gap := worm.distance_to(ant.position, surface.id)
		ant.wanted_bearing = (worm.nearest_part(ant.position, surface.id) - ant.position).angle()
		if not _dares(ant, surface):
			if gap < KEEPS_OFF.x:
				ant.wanted_bearing += PI
			elif gap <= KEEPS_OFF.y:
				ant.bearing = rotate_toward(ant.bearing, ant.wanted_bearing, world.movement().turn_rate * dt)
				return
		elif gap <= raids.attack_range:
			ant.is_biting = true
			ant.bearing = rotate_toward(ant.bearing, ant.wanted_bearing, world.movement().turn_rate * dt)
			return
	elif world.alarm().rouses(ant, surface):
		ant.roused_left = roused_time
		if ant.stride_left <= 0.0:
			ant.stride_left = SNIFF_EVERY
			ant.wanted_bearing = _uphill(surface.alarm_scent, ant)
	else:
		ant.roused_left -= dt
		if ant.roused_left <= 0.0:
			_calm_down(ant)
			return
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = ant.position.clamp(Vector2.ZERO, surface.size)


# The direction in which there is the most alarm around an ant, or the way it faces if there
# is nowhere more than where it is.
static func _uphill(scent: PheromoneField, ant: Ant) -> float:
	var best := ant.bearing
	var strongest := scent.at(ant.position)
	for i in range(SNIFFS):
		var bearing := ant.bearing + TAU * i / SNIFFS
		var there := scent.at(ant.position + Vector2.from_angle(bearing) * SNIFF_DISTANCE)
		if there > strongest:
			strongest = there
			best = bearing
	return wrapf(best, -PI, PI)


# A worker runs from the worm, but rather toward home than away from it. When it is far
# enough it goes home, and has something to tell.
func _flee_outside(ant: Ant, sees: bool, world: World, dt: float) -> void:
	var surface := world.surface
	var raids := world.raids_for(surface.id)
	var worm := raids.worm
	if not sees:
		ant.roused_left -= dt
	if worm == null or ant.roused_left <= 0.0 or worm.distance_to(ant.position, surface.id) > raids.sight * FAR_ENOUGH:
		_calm_down(ant)
		return
	var away := (ant.position - worm.nearest_part(ant.position, surface.id)).normalized()
	var home := (surface.entrance_of(ant).place - ant.position).normalized()
	ant.wanted_bearing = (away + home * 0.5 if away.dot(home) > -0.5 else away).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = ant.position.clamp(Vector2.ZERO, surface.size)
	if surface.is_going_in(ant):
		world.come_in(ant)


# --- Where larvae are safe ------------------------------------------------------------------

# Finds out where the larvae would be safe now. While there is no alarm nobody asks.
func _look_for_refuge(world: World) -> void:
	var nest := world.nest
	if not nest.is_alarmed:
		refuge_entrance = null
		way_to_refuge = null
		return
	var nursery := Surface.nearest(nest.terrain, nest.floor_below(nest.nursery))
	var worms := _entrance_of_worm(world)  # Null if it has come through the ground.
	# Out by another entrance than the worm's: the nearest that there is a way to.
	refuge_entrance = null
	var shortest := INF
	for entrance in nest.entrances:
		var way := entrance.way.distance_from(nursery["square"], nursery["index"])
		if entrance != worms and way < shortest and not _is_behind_worm(entrance.way, nursery, way, nest, world):
			shortest = way
			refuge_entrance = entrance
	if refuge_entrance != null:
		way_to_refuge = null
		return
	# Or else the far end of the chamber that is furthest from it, but not where it is going
	# to look for food anyway.
	var furthest := 0.0
	var best := Vector2.ZERO
	if nest.layout != null:
		for chamber in nest.layout.chambers:
			var place := Vector2(chamber.far_end - chamber.side, chamber.floor_y - 0.2)
			var from := chamber.from_x
			if _is_in_chamber(nest.nursery, from, chamber) or nest.stores.any(func(store: NestSim.Store) -> bool: return _is_in_chamber(store.place, from, chamber)):
				continue
			var there := Surface.nearest(nest.terrain, place)
			var from_it := worms.way if worms != null else nest.way_to_worm
			if from_it == null:
				break
			var way := from_it.distance_from(there["square"], there["index"])
			if way < INF and way > furthest:
				furthest = way
				best = place
	way_to_refuge = nest.way_to_place(best, world.movement()) if furthest > 0.0 else null
	if way_to_refuge != null and _is_behind_worm(way_to_refuge, nursery,
			way_to_refuge.distance_from(nursery["square"], nursery["index"]), nest, world):
		way_to_refuge = null


# The entrance that the worm goes in by, as far as anybody can tell: its own, or if there is
# none the one that is nearest to where the alarm is strongest.
func _entrance_of_worm(world: World) -> Entrance:
	var nest := world.nest
	var worm := world.raids().worm
	if world.raids().is_about() and worm.entrance_id >= 0:
		return nest.entrances[worm.entrance_id]
	if world.raids().is_about() and worm.head.scene_id == SceneSim.SceneId.NEST:
		return null  # It has come through the ground.
	var nearest: Entrance = null
	for entrance in nest.entrances:
		if not entrance.is_fallen_in and (nearest == null or absf(entrance.x - nest.alarm_place.x) < absf(nearest.x - nest.alarm_place.x)):
			nearest = entrance
	return nearest if nearest != null else nest.entrances[0]


# Whether the way from a place to where `field` leads, `way` tiles long, goes past the worm.
func _is_behind_worm(field: DistanceField, from: Dictionary, way: float, nest: NestSim, world: World) -> bool:
	var worm := world.raids().worm
	if worm == null or nest.way_to_worm == null or worm.head.scene_id != nest.id or not worm.is_alive():
		return false
	var to_worm := nest.way_to_worm.distance_from(from["square"], from["index"])
	# While it reaches across a gap it is on no piece of the outline.
	var head := Surface.nearest(nest.terrain, worm.head.position)
	var from_worm := field.distance_from(head["square"], head["index"])
	return to_worm < INF and from_worm < INF and to_worm + from_worm <= way + worm.length


static func _is_in_chamber(place: Vector2, from: float, chamber: Digging.Chamber) -> bool:
	return absf(place.y - chamber.floor_y) < 2.0 and (place.x - from) * chamber.side > 0.0 \
		and (chamber.far_end - place.x) * chamber.side > -1.0


# --- Carrying them there ---------------------------------------------------------------------

# Whether the larvae should be anywhere but in the nursery now.
func is_unsafe(world: World) -> bool:
	return world.nest.is_alarmed or (world.raids().is_about() and not world.raids().worm.is_in_ground() \
		and world.raids().worm.head.scene_id == SceneSim.SceneId.NEST)


# One tick in the life of an ant that takes a larva to safety in the nest, or keeps it there.
func bring_to_safety(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var sees := world.raids().is_seen_from(ant.position, nest.id)
	if sees:
		world.alarm().raise(ant, world)
		if nest.way_to_worm != null:
			world.movement().flee(ant, nest.terrain, nest.way_to_worm, dt)
			var rim := nest.entrance_at(ant)
			if rim != null and world.movement().is_at_end(ant, nest.terrain):
				ant.entrance_id = rim.id
				world.go_out(ant)
		return
	if refuge_entrance != null:
		ant.entrance_id = refuge_entrance.id
		if world.movement().follow(ant, nest.terrain, refuge_entrance.way, dt):
			world.go_out(ant)
	elif way_to_refuge != null:
		world.movement().follow(ant, nest.terrain, way_to_refuge, dt)
	else:
		world.movement().amble(ant, nest.terrain, 0.0, dt)


# The same outside: it waits a little way from its entrance until all is quiet in the nest.
# Returns whether it can go back in.
func wait_outside(ant: Ant, world: World, dt: float) -> bool:
	var surface := world.surface
	var worm := world.raids_for(surface.id).worm
	var sees := world.raids_for(surface.id).is_seen_from(ant.position, surface.id)
	if sees:
		world.alarm().raise(ant, world)
		ant.wanted_bearing = (ant.position - worm.nearest_part(ant.position, surface.id)).angle()
	elif not is_unsafe(world):
		return true
	else:
		var from_home := ant.position - surface.entrance_of(ant).place
		if from_home.length() >= lerpf(WAITS_FROM.x, WAITS_FROM.y, (ant.id % 5) / 4.0):
			return false  # It stands there and waits.
		ant.wanted_bearing = from_home.angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = ant.position.clamp(Vector2.ZERO, surface.size)
	return false
