# sim/raids.gd
# When a worm comes, and what it does (DESIGN.md §9, §15.4).
#
# It comes out of the ground at the edge of the map and makes for the nest. Once it crosses
# a trail it follows that home, as real wormsnakes do: so the trail that ants lay for each
# other leads the worm too, and it goes in by the entrance that most of them use. In the
# nest it goes for the brood, then for the store, and for the queen last. When it has eaten
# its fill it leaves the way it came. Soldiers can drive it off before that, or kill it.
#
# Later on some of them come through the ground. They follow a trail like the others, nose about above the nest until they
# find loose earth, and dig down from there to the larvae. And the big ones that get away dig straight up and out. Their
# tunnels stay, and so there are more ways into the nest. Any of them digs through a tunnel that has been closed, if the
# brood is behind it: that only holds it up.
#
# The first few are small, and after them they come in all sizes, the larger the more ants there are. There is never more
# than one.
class_name Raids
extends RefCounted

# The keys this class reads from the "worm" and the "combat" sections of data/tuning.json:
# those that must be above 0, and those that may be 0 too.
const WORM_ABOVE_ZERO: Array[String] = ["spawn_interval", "spawn_interval_min", "spawn_interval_decay", "health_first", "health_most",
	"move_speed", "nest_speed_mult", "meal", "crumbs_per_bite", "crumbs_fill", "bite_time", "bite_reach", "dig_speed", "through_time", "hungry_vigour"]
const WORM_ZERO_OR_MORE: Array[String] = ["first_arrival", "first_few", "weakest", "health_per_ant", "damage_per_second", "retreat_health_pct", "ant_fill", "snap_rest", "patience",
	"smell_reach", "scent_strength", "digs_from", "digs_chance", "searches_for", "crumbs_most", "starve_time", "comes_back_after"]
const COMBAT_ABOVE_ZERO: Array[String] = ["soldier_health", "soldier_attack_range", "soldier_holds", "worm_sight"]
const COMBAT_ZERO_OR_MORE: Array[String] = ["soldier_damage_per_second", "worm_felt"]
# Out on the surface it chooses its way anew after so many tiles. It sniffs this far ahead,
# at so many angles to either side of the way to the entrance, this far apart in degrees.
const STRIDE := 1.0
const SNIFF_DISTANCE := 2.0
const SNIFFS := 3
const SNIFF_STEP_DEG := 22.0
# As much forage scent as this is a trail to it. And how much it makes of no scent at all,
# next to that (Foraging does the same for ants).
const TRAIL := 0.3
const SCENT_FLOOR := 0.2
# How far around an entrance it goes by to tell how much is carried in there, in tiles.
const AROUND_ENTRANCE := 1.5
# It snaps at workers that come this close to it, as a share of how far it reaches for what it
# is after.
const SNAPS_WITHIN := 0.75
# Where there is nothing that it can get at it noses about along the walls, this much slower.
const SEARCHES_AT := 0.6
# It takes so many bites to kill the queen.
const QUEEN_BITES := 6
# The way to it, for ants, is worked out again after so many ticks.
const WAY_TICKS := 10
# It comes out of the ground this far from the edge of the map, in tiles, and goes back in
# there.
const EDGE := 0.6
# How long a dead one takes to fade away once it has been carried off, in seconds.
const FADES_FOR := 3.0
# At so many places along its body ants get at it then.
const PARTS := 9
# At so many places along its body it is looked whether a stem lies on it: so close together that none fits in between.
const LIES_UNDER := 28
# HUNGER. A worm that has eaten less than this, in larvae, comes back. It never starves down there, but
# has at least so many seconds left when it is up again, and one that has starved has less on it, by
# so much, as a share.
const COMES_BACK_BELOW := 1.0
const LAST_STEPS := 18.0
const STARVED_LESS := 0.35
# DIGGING. It takes a bite so many tiles after the last, and one that is so much wider than it is
# itself, to each side.
const BITE_EVERY := 0.5
const WIDER := 0.24
# How fast it can turn in the ground, in radians a second. It feels for rock this far ahead, in
# steps of so many tiles, and tries ways this many degrees apart to get past.
const GROUND_TURN_RATE := 0.9
const FEELS_AHEAD := 2.4
const FEELS_EVERY := 0.6
const DETOUR_STEP_DEG := 20.0
const DETOURS := 7
# LOOKING FOR LOOSE EARTH. It begins this close to the entrance that it was making for, looks no further than so far to
# either side of the brood, and at so many places before it gives up on loose ones for this time. It keeps away from the
# sides of the nest's map, and from holes that there are already. In tiles.
const SEARCHES_FROM := 8.0
const SEARCHES_AROUND := 9.0
const PLACES_TRIED := 8
const SIDE_MARGIN := 3.0
const BESIDE_HOLE := 0.7
const ARRIVES := 0.4
# It does not dig in sooner than after so many seconds of that. A heap counts as loose from this height on, in tiles, and
# ground from this much rain on (Weather.wet).
const SEARCHES_LEAST := 9.0
const LOOSE_FROM := 0.1
const WET_FROM := 0.35
# It comes out of the ground as soon as it is no further than this from the middle of the nursery, in tiles of crawling.
const COMES_OUT_WITHIN := 9.0
# Where it breaks through the top it tears the earth that is heaped up there, so far around, in tiles.
const TEARS_AROUND := 3.2
# On its way out it digs so much faster, because nothing keeps it any more.
const OUT_FASTER := 1.5
# The wind carries its smell off from so many places along its body, and ants notice that where
# there is at least so much of it, as SurfaceSim.smell_from has it.
const SMELLS_FROM := 3
const NOTICED := 0.1

# Whether there are worms in this game at all (Choice).
var comes := true
# If another colony lives on the same land it is up to Rivals to which of the two each worm goes. Then none sets out from here by itself. And whether it is with the others now.
var asks_where := false
var is_elsewhere := false
var worm: Worm
# Seconds until the next one comes, while there is none. And how many have come so far.
var next_in: float
var visits := 0
# A worm that found nothing to eat, while it is in the ground: it will come back. Null if there is
# none. And how often one has come back.
var hungry: Worm
var returns := 0
# Where a worm has opened the ground last, in the nest, in tiles from the left, or INF. World takes note of it.
var hole_at := INF

var sight: float
var felt: float
var attack_range: float
var soldier_health: float

var _tuning := {}
var _combat := {}
var _ticks_until_way := 0
# How far one sees outside at this time of day, as a share.
var _light := 1.0
# From where the wind carries its smell off now, in tiles, on the surface.
var _smells_from := PackedVector2Array()


# Reads and checks the "worm" and "combat" tuning sections. Returns null after push_error if
# anything is missing or out of range.
static func from_dict(worm_tuning: Dictionary, combat_tuning: Dictionary) -> Raids:
	if not is_tuning_valid(worm_tuning, combat_tuning):
		return null
	var raids := Raids.new()
	raids.next_in = float(worm_tuning["first_arrival"])
	raids.retune(worm_tuning, combat_tuning)
	return raids


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(worm_tuning: Dictionary, combat_tuning: Dictionary) -> bool:
	if not (TuningCheck.passes("Raids", worm_tuning, WORM_ABOVE_ZERO, WORM_ZERO_OR_MORE, []) \
			and TuningCheck.passes("Raids", combat_tuning, COMBAT_ABOVE_ZERO, COMBAT_ZERO_OR_MORE, [])):
		return false
	if float(worm_tuning["weakest"]) > 1.0:
		push_error("Raids: weakest must be at most 1, got %s." % float(worm_tuning["weakest"]))
		return false
	if float(worm_tuning["hungry_vigour"]) > 1.0:
		push_error("Raids: hungry_vigour must be at most 1, got %s." % float(worm_tuning["hungry_vigour"]))
		return false
	if float(worm_tuning["retreat_health_pct"]) >= 1.0:
		push_error("Raids: retreat_health_pct must be under 1, got %s." % float(worm_tuning["retreat_health_pct"]))
		return false
	return true


# Takes new values between ticks (World.retune). A worm that is there already stays as strong
# as it is, and one that is on its way comes when it was going to.
func retune(worm_tuning: Dictionary, combat_tuning: Dictionary) -> void:
	_tuning = worm_tuning.duplicate()
	_combat = combat_tuning.duplicate()
	sight = float(combat_tuning["worm_sight"])
	felt = float(combat_tuning["worm_felt"])
	attack_range = float(combat_tuning["soldier_attack_range"])
	soldier_health = float(combat_tuning["soldier_health"])
	for one: Worm in [worm, hungry]:
		if one != null:
			one.lasts = float(worm_tuning["starve_time"])


# Whether an ant at this place notices the worm: whether any part of it is close enough.
func is_seen_from(place: Vector2, scene_id: SceneSim.SceneId) -> bool:
	return is_about() and not (worm.is_in_ground() and scene_id == SceneSim.SceneId.NEST) \
		and worm.distance_to(place, scene_id) <= (sight if scene_id == SceneSim.SceneId.NEST else sight * _light)


# Whether there is one that is alive.
func is_about() -> bool:
	return worm != null and worm.is_alive()


# Whether an ant at this place in the nest feels it dig: the ground trembles.
func is_felt_from(place: Vector2) -> bool:
	return worm != null and worm.is_in_ground() and worm.mouth().distance_to(place) <= felt


# Whether a soldier is close enough to bite it.
func is_in_bite(ant: Ant) -> bool:
	return is_about() and not (worm.is_in_ground() and ant.scene_id == SceneSim.SceneId.NEST) and worm.distance_to(ant.position, ant.scene_id) <= attack_range


# How long a mouthful takes it when nobody holds it back, in seconds.
func bite_time() -> float:
	return float(_tuning["bite_time"])


# How far the wind carries its smell, in tiles.
func smell_reach() -> float:
	return float(_tuning["smell_reach"])


# Whether the wind carries its smell to this place on the surface. So whoever is downwind of it
# notices it from far away, and upwind nobody does until they see it.
func is_smelled_from(place: Vector2, surface: SurfaceSim) -> bool:
	var reach := smell_reach()
	for origin in _smells_from:
		if origin.distance_squared_to(place) < reach * reach and surface.smell_from(origin, place, reach, 0.0) >= NOTICED:
			return true
	return false


# Tells the scent of this worm in this scene from that of any other, or in the other scene. An
# ant remembers it (Ant.smelled_worm).
func scent_number(scene_id: SceneSim.SceneId) -> int:
	return (visits + returns) * 2 + scene_id


# Its scent stays where it is and where it has been, for a while (PheromoneField). And the wind
# carries it off its body.
func _smell(world: World, dt: float) -> void:
	_smells_from.clear()
	if worm == null or not worm.is_alive():
		return
	if worm.state != Worm.State.SINKING and not worm.is_in_ground():
		world.scenes[worm.head.scene_id].worm_scent.lay(worm.mouth(), float(_tuning["scent_strength"]) * dt)
	for place in worm.body(SceneSim.SceneId.SURFACE, SMELLS_FROM):
		_smells_from.append(Vector2(place.x, place.y))


# How far soldiers hold it back now, from not at all, 0, to 1, when it cannot move any more.
func _held_share() -> float:
	return clampf(float(worm.biters) / maxi(worm.holds_against, 1), 0.0, 1.0)


# How much the worm hurts a soldier in a second. A small one does not bite as hard as a big
# one.
func _bite_strength() -> float:
	return float(_tuning["damage_per_second"]) * sqrt(worm.full_health / float(_tuning["health_most"])) * _vigour()


# How strong it still is with all its hunger, as a share.
func _vigour() -> float:
	return lerpf(1.0, float(_tuning["hungry_vigour"]), worm.weakness())


# Lets the next worm come now, if there is none. A hungry one that is in the ground comes first. It comes out of the ground at `place`, or if that is not given somewhere on the edge.
func send(world: World, rng: Rng, place := Vector2.INF) -> void:
	if worm != null or not comes:
		return
	if place == Vector2.INF:
		place = somewhere_on_edge(world.surface.size, rng)
	if hungry != null:
		worm = hungry
		hungry = null
		returns += 1
		worm.come_back()
		# It does not die where nobody sees it.
		worm.without_food = minf(worm.without_food, maxf(worm.lasts - LAST_STEPS, 0.0))
		_come_up(world, place)
		return
	var strength := _strength_of_next(world.living_ants().size(), rng)
	worm = Worm.new(visits, strength, strength / float(_tuning["health_most"]))
	worm.meal = float(_tuning["meal"])
	worm.holds_against = ceili(strength / float(_combat["soldier_holds"]))
	worm.lasts = float(_tuning["starve_time"])
	visits += 1
	worm.can_dig = visits >= int(_tuning["digs_from"])
	worm.digs_in = worm.can_dig and rng.next_float() < float(_tuning["digs_chance"])
	_come_up(world, place)


# Whether one is due, and somebody has to say to which of the two colonies it goes.
func is_to_be_sent() -> bool:
	return comes and asks_where and worm == null and not is_elsewhere and next_in <= 0.0


# The worm of this land comes here this time, and not to the colony of `others`. It is the same one, with all that it has been through.
func take_over(others: Raids, world: World, rng: Rng, place: Vector2) -> void:
	hungry = others.hungry
	visits = others.visits
	returns = others.returns
	others.hungry = null
	comes = true
	send(world, rng, place)
	comes = false
	others.is_elsewhere = worm != null


# It has gone or is dead. From now on it is up to the others again when the next one is due.
func give_back(others: Raids) -> void:
	others.hungry = hungry
	others.visits = visits
	others.returns = returns
	others.next_in = next_in
	others.is_elsewhere = false
	hungry = null


# Nobody knows beforehand how strong it is: snakes come in all sizes. The first few are weak, and none of them is stronger than health_first. After that
# any strength is as likely as any other, from health_first up to a limit that goes by how many ants live here. A large colony is worth it for a large snake,
# and it is found sooner. So a small one can recover, and a large one is never safe.
func _strength_of_next(ants: int, rng: Rng) -> float:
	var first := float(_tuning["health_first"])
	if visits < int(_tuning["first_few"]):
		return first * rng.float_between(float(_tuning["weakest"]), 1.0)
	return rng.float_between(first, clampf(ants * float(_tuning["health_per_ant"]), first, maxf(float(_tuning["health_most"]), first)))


# Any place on the edge of the land is as likely as any other.
static func somewhere_on_edge(size: Vector2, rng: Rng) -> Vector2:
	var along := rng.float_between(0.0, 2.0 * (size.x + size.y))
	var place := Vector2(along, EDGE)
	if along > size.x * 2.0 + size.y:
		place = Vector2(EDGE, along - size.x * 2.0 - size.y)
	elif along > size.x * 2.0:
		place = Vector2(size.x - EDGE, along - size.x * 2.0)
	elif along > size.x:
		place = Vector2(along - size.x, size.y - EDGE)
	return place


# It comes out of the ground there.
func _come_up(world: World, place: Vector2) -> void:
	var size := world.surface.size
	var head := worm.head
	head.scene_id = SceneSim.SceneId.SURFACE
	head.position = world.surface.beside_trunks(place.clamp(Vector2.ONE * EDGE, size - Vector2.ONE * EDGE))
	head.bearing = (size / 2.0 - head.position).angle()
	head.wanted_bearing = head.bearing
	worm.drag_body()
	world.report(SimEvent.Type.WORM_SPAWNED, head.scene_id, head.position, worm.id)


# DESIGN.md §3.3 step 5.
func update(world: World, dt: float, rng: Rng) -> void:
	_light = lerpf(1.0, world.daytime.sight_at_night, world.daytime.darkness())
	_go_on(world, dt, rng)
	_smell(world, dt)


func _go_on(world: World, dt: float, rng: Rng) -> void:
	if worm == null and (not comes or is_elsewhere):
		return
	if worm == null:
		# The first one comes when it is due, by day or by night, and so does a hungry one.
		# And in winter none does.
		next_in -= dt * (world.daytime.pace_of_worms() if visits > 0 and hungry == null else 1.0) * (1.0 - world.seasons().cold())
		if next_in <= 0.0 and not asks_where:
			send(world, rng)
		return
	if worm.state == Worm.State.DEAD:
		# It lies there until it has been carried off or has withered, or the next one is due.
		worm.dead_for += dt
		next_in -= dt
		if worm.remains == null or worm.remains.crumbs <= 0 or worm.remains.left_for <= 0.0 or next_in <= FADES_FOR:
			worm.faded_for += dt
		if worm.faded_for >= FADES_FOR:
			world.scenes[worm.head.scene_id].remains.erase(worm.remains)
			worm = null
		return
	_fight(world, dt)
	if worm.state == Worm.State.DEAD:
		return
	worm.without_food += dt
	if worm.lasts > 0.0 and worm.without_food >= worm.lasts and worm.state != Worm.State.SINKING:
		_die(world)
		return
	worm.bite_rest = maxf(worm.bite_rest - dt, 0.0)
	_snap(world)
	if worm.pinned_for > 0.0:
		# Under the stem of a plant it can snap at whoever comes close, and that is all.
		worm.pinned_for -= dt
		if worm.pinned_for <= 0.0:
			worm.pinned_by = null
		_show_way(world)
		return
	# Soldiers that hang on to it hold it back, and enough of them hold it fast. If there are
	# too few it goes on to where it was going, only more slowly, and eats what it finds there.
	if worm.state != Worm.State.LEAVING and worm.state != Worm.State.SINKING:
		dt *= 1.0 - _held_share()
	if worm.state == Worm.State.LEAVING or worm.state == Worm.State.SINKING:
		_drop(world)
	if worm.swallowing > 0.0:
		worm.swallowing -= dt
		if worm.swallowing <= 0.0 and worm.state == Worm.State.EATING:
			_swallow(world)
	else:
		match worm.state:
			Worm.State.COMING:
				_come(world, dt, rng)
			Worm.State.SEARCHING:
				_search(world, dt, rng)
			Worm.State.HUNTING:
				_hunt(world, dt)
			Worm.State.LEAVING:
				_leave(world, dt)
			Worm.State.DIGGING:
				_dig(world, dt)
			Worm.State.SINKING:
				worm.sunk += _speed() * dt
				if worm.sunk >= worm.length:
					world.report(SimEvent.Type.WORM_LEFT, worm.head.scene_id, worm.head.position, worm.id)
					_forget(world)
					return
	if worm.state != Worm.State.SINKING:
		worm.drag_body()
	_show_way(world)


# The stem of a plant has come down here (Cutting). If the worm lies under it, that costs it so much health and holds it down for so long, in
# seconds. Returns whether it does.
func crush(stem: Obstacle, harm: float, holds: float, world: World) -> bool:
	if worm == null or not worm.is_alive() or worm.is_in_ground() or harm + holds <= 0.0:
		return false
	for part in worm.body(SceneSim.SceneId.SURFACE, LIES_UNDER):
		var place := Vector2(part.x, part.y)
		if stem.distance_to(place) <= worm.radius:
			worm.health -= harm
			worm.pinned_for = maxf(worm.pinned_for, holds)
			worm.pinned_by = stem
			world.report(SimEvent.Type.WORM_CRUSHED, SceneSim.SceneId.SURFACE, place, worm.id)
			return true
	return false


# --- Out on the surface -------------------------------------------------------------------

# In the nest it is slower: it has to squeeze through the tunnels.
func _speed() -> float:
	return float(_tuning["move_speed"]) * (float(_tuning["nest_speed_mult"]) if worm.head.scene_id == SceneSim.SceneId.NEST else 1.0) * _vigour()


# How fast it goes, as a share of how fast an ant crawls. Movement has only that one speed.
func _share(world: World) -> float:
	return _speed() / maxf(world.movement().crawl_speed, 0.01)


func _come(world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	var head := worm.head
	if worm.entrance_id < 0:
		worm.entrance_id = surface.nearest_entrance(head.position).id
	if head.stride_left <= 0.0:
		head.stride_left = STRIDE
		if not worm.is_on_trail and surface.forage_scent.at(head.position) >= TRAIL:
			worm.is_on_trail = true
			worm.entrance_id = _entrance_by_scent(surface, head.position, rng)
		head.wanted_bearing = _way_by_scent(surface, head.position, surface.entrances[worm.entrance_id].place)
	world.movement().walk(head, _share(world), dt, surface)
	var entrance := surface.entrances[worm.entrance_id]
	if worm.digs_in and head.position.distance_to(entrance.place) <= SEARCHES_FROM:
		worm.state = Worm.State.SEARCHING
		return
	if head.position.distance_to(entrance.place) <= entrance.radius:
		_go_in(world, entrance)


# Which entrance the trails around here lead to: the nearer it is and the more is carried in
# there, the likelier.
func _entrance_by_scent(surface: SurfaceSim, place: Vector2, rng: Rng) -> int:
	var pulls: Array[float] = []
	for entrance in surface.entrances:
		if entrance.is_fallen_in:
			pulls.append(0.0)
			continue
		var traffic := 0.0
		for i in range(8):
			traffic += surface.forage_scent.at(entrance.place + Vector2.from_angle(TAU * i / 8.0) * (entrance.radius + AROUND_ENTRANCE))
		pulls.append(pow((SCENT_FLOOR + traffic) / maxf(place.distance_to(entrance.place), 1.0), 2.0))
	return surface.entrances[rng.pick(pulls)].id


# Which way it goes to get to this place: straight there where it smells nothing, and
# wherever else the scent is strongest, as long as that is more or less the way there.
func _way_by_scent(surface: SurfaceSim, place: Vector2, goal: Vector2) -> float:
	var straight := (goal - place).angle()
	var best := straight
	var strongest := -1.0
	for i in range(SNIFFS * 2 + 1):
		var turn := deg_to_rad(SNIFF_STEP_DEG) * (ceili(i / 2.0) * (1 if i % 2 == 1 else -1))
		var scent := (SCENT_FLOOR + surface.forage_scent.at(place + Vector2.from_angle(straight + turn) * SNIFF_DISTANCE)) * cos(turn * 0.8)
		if scent > strongest:
			strongest = scent
			best = straight + turn
	return best


func _go_in(world: World, entrance: Entrance) -> void:
	var head := worm.head
	var side := head.position.x - entrance.place.x
	world.movement().place(head, world.nest.terrain, world.nest.rim_toward(entrance, side))
	world.movement().face_in(head, world.nest.terrain)
	head.scene_id = SceneSim.SceneId.NEST
	worm.state = Worm.State.HUNTING
	worm.prey = Worm.Prey.NONE
	worm.patience = float(_tuning["patience"])
	_ticks_until_way = 0


# --- In the nest --------------------------------------------------------------------------

func _hunt(world: World, dt: float) -> void:
	var nest := world.nest
	if nest.way_to_worm == null:
		return  # It is worked out at the end of this step.
	if not _is_prey_there(world):
		_choose_prey(world)
	if worm.prey == Worm.Prey.NONE:
		# Nothing that it can get at, because there is nothing or the way is closed. It looks for a
		# way through for a while before it gives up.
		worm.patience -= dt
		world.movement().amble(worm.head, nest.terrain, _share(world) * SEARCHES_AT, dt)
		if worm.patience <= 0.0:
			worm.state = Worm.State.LEAVING
		return
	# Whoever it comes past with a larva in its jaws loses it.
	var in_reach := _carried_larva_in_reach(world)
	if in_reach != null:
		worm.prey = Worm.Prey.LARVA
		worm.larva = in_reach
		_begin_to_eat(world)
		return
	if worm.prey == Worm.Prey.CARRIED:
		# To where they are taken, or if there is nowhere to take them, to where they were.
		var refuge := world.defence().way_to_refuge
		if world.movement().follow(worm.head, nest.terrain, refuge if refuge != null else nest.way_to_brood, dt, _share(world)):
			worm.has_lost_them = true
			worm.prey = Worm.Prey.NONE
		return
	if worm.prey == Worm.Prey.QUEEN:
		_hunt_queen(world, dt)
		return
	if worm.prey == Worm.Prey.CLOSED:
		var end := _end_in_reach(world, worm.closed)
		if world.movement().follow(worm.head, nest.terrain, nest.way_to_place(end, world.movement()), dt, _share(world)):
			_begin_to_dig(world, end)
		return
	var place := _prey_place(world)
	if worm.mouth().distance_to(place) <= float(_tuning["bite_reach"]):
		_begin_to_eat(world)
		return
	var way := nest.way_to_place(place, world.movement())
	if world.movement().follow(worm.head, nest.terrain, way, dt, _share(world)):
		_begin_to_eat(world)


# The queen gets away from it, so it has to go after her. It bites whatever part of her it
# reaches first. The way to her is only worked out anew when she has come to another tile,
# because that takes a while: from anywhere on that tile it can reach her.
func _hunt_queen(world: World, dt: float) -> void:
	var queen := world.nest.queen
	var reach := float(_tuning["bite_reach"])
	if queen.distance_to(worm.mouth()) <= reach:
		_begin_to_eat(world)
		return
	var way := world.nest.way_to_place(Vector2(floorf(queen.place.x) + 0.5, queen.place.y), world.movement())
	if world.movement().follow(worm.head, world.nest.terrain, way, dt, _share(world)) and queen.distance_to(worm.mouth()) <= reach + 0.5:
		_begin_to_eat(world)


# It has got to what it was after. A larva it takes in its mouth, out of the jaws of an ant if
# need be. From then on nobody can take it away, but it drops it if it is driven off.
func _begin_to_eat(world: World) -> void:
	worm.state = Worm.State.EATING
	worm.swallowing = bite_time()
	if worm.prey != Worm.Prey.LARVA:
		return
	var carrier := world.find_ant(worm.larva.carrier_id)
	if carrier != null:
		world.brood().let_go(carrier)
		if carrier.state == Ant.State.CARRYING_BROOD:
			carrier.state = Ant.State.FLEEING
	worm.larva.is_carried = true
	worm.larva.carrier_id = Worm.IN_ITS_MOUTH
	worm.larva.bed = -1
	worm.larva.place = worm.mouth()


# The larva in its mouth falls out, where it is now, and lives.
func _drop(world: World) -> void:
	if worm.larva == null:
		return
	if worm.larva.carrier_id == Worm.IN_ITS_MOUTH:
		worm.larva.is_carried = false
		worm.larva.carrier_id = -1
		worm.larva.scene_id = worm.head.scene_id
		worm.larva.place = world.nest.floor_below(worm.mouth()) if worm.head.scene_id == SceneSim.SceneId.NEST else worm.mouth()
	worm.larva = null


# The nearest larva that a worker has in its jaws within reach of its mouth, or null.
func _carried_larva_in_reach(world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	var reach := float(_tuning["bite_reach"])
	for larva in world.colony.larvae:
		if larva.is_carried and larva.scene_id == SceneSim.SceneId.NEST and larva.place.distance_to(worm.mouth()) <= reach:
			reach = larva.place.distance_to(worm.mouth())
			found = larva
	return found


# What it is after may have been carried away, or eaten up, since it chose it. Or the player has
# closed the way there: then it goes for something else.
func _is_prey_there(world: World) -> bool:
	match worm.prey:
		Worm.Prey.LARVA:
			return worm.larva in world.colony.larvae and (worm.larva.carrier_id == Worm.IN_ITS_MOUTH \
				or (worm.larva.is_at_home() and _way_there(world, worm.larva.place) < INF))
		Worm.Prey.CARRIED:
			return _nearest_larva(world) == null and _can_follow_brood(world)
		Worm.Prey.STORE:
			# Brood comes first, if any has been brought back.
			return _is_store_in_reach(world) and _nearest_larva(world) == null
		Worm.Prey.QUEEN:
			return _is_queen_in_reach(world) and _nearest_larva(world) == null
		Worm.Prey.CLOSED:
			return worm.closed in world.nest.plugs and _end_in_reach(world, worm.closed) != Vector2.INF and _nearest_larva(world) == null
	return false


func _choose_prey(world: World) -> void:
	worm.larva = _nearest_larva(world)
	if worm.larva != null:
		worm.prey = Worm.Prey.LARVA
	elif _can_follow_brood(world):
		worm.prey = Worm.Prey.CARRIED
	elif _find_closed(world) and world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_at_home()):
		worm.prey = Worm.Prey.CLOSED  # The brood is somewhere behind there.
	elif _is_store_in_reach(world):
		worm.prey = Worm.Prey.STORE
	elif _is_queen_in_reach(world):
		worm.prey = Worm.Prey.QUEEN
	elif worm.closed != null and (world.colony.has_crumb() or not world.colony.is_queen_dead):
		worm.prey = Worm.Prey.CLOSED
	else:
		worm.prey = Worm.Prey.NONE


# Looks for the nearest closed tunnel that it can get at from one side only: there is something
# behind that. Returns whether there is any.
func _find_closed(world: World) -> bool:
	worm.closed = null
	var shortest := INF
	for plug in world.nest.plugs:
		var end := _end_in_reach(world, plug)
		if end != Vector2.INF and _way_there(world, end) < shortest:
			shortest = _way_there(world, end)
			worm.closed = plug
	return worm.closed != null


# The side of a closed tunnel where it can get to, or Vector2.INF if that is neither of them or
# both.
func _end_in_reach(world: World, plug: Closing.Plug) -> Vector2:
	var is_first := _way_there(world, plug.ends[0]) < INF
	var is_second := _way_there(world, plug.ends[1]) < INF
	return Vector2.INF if is_first == is_second else plug.ends[0 if is_first else 1]


func _is_store_in_reach(world: World) -> bool:
	return _nearest_store(world) != null


# The store with a crumb in it that it has the shortest way to, or null.
func _nearest_store(world: World) -> NestSim.Store:
	var found: NestSim.Store = null
	var shortest := INF
	for store in world.nest.stores:
		if world.colony.is_a_crumb(store.food):
			var way := _way_there(world, store.place)
			if way < shortest:
				shortest = way
				found = store
	return found


func _is_queen_in_reach(world: World) -> bool:
	return not world.colony.is_queen_dead and _way_there(world, world.nest.queen.place) < INF


# Whether workers have larvae in their jaws somewhere in the nest where it can get to, and it
# has not looked there yet. What the player does with one it does not know.
func _can_follow_brood(world: World) -> bool:
	return not worm.has_lost_them and world.nest.ants.any(func(ant: Ant) -> bool:
		return ant.carried == Ant.Carried.LARVA and not ant.is_steered and _way_there(world, ant.position) < INF)


# The larva lying in the nest that it has the shortest way to, or null.
func _nearest_larva(world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	var shortest := INF
	for larva in world.colony.larvae:
		if not larva.is_at_home():
			continue
		var way := _way_there(world, larva.place)
		if way < shortest:
			shortest = way
			found = larva
	return found


# How far it is from the worm to a place in the nest, in tiles of crawling. INF if there is
# no way.
func _way_there(world: World, place: Vector2) -> float:
	var nearest := Surface.nearest(world.nest.terrain, place)
	return world.nest.way_to_worm.distance_from(nearest["square"], nearest["index"])


func _prey_place(world: World) -> Vector2:
	match worm.prey:
		Worm.Prey.LARVA:
			return worm.larva.place
		Worm.Prey.STORE:
			var store := _nearest_store(world)
			return world.nest.floor_below(store.place if store != null else world.nest.granary)
	return world.nest.queen.place


# It has finished its mouthful.
func _swallow(world: World) -> void:
	worm.state = Worm.State.HUNTING
	if not _is_prey_there(world):
		return
	worm.without_food = 0.0
	match worm.prey:
		Worm.Prey.LARVA:
			world.colony.larvae.erase(worm.larva)
			world.report(SimEvent.Type.LARVA_DIED, SceneSim.SceneId.NEST, worm.larva.place, worm.larva.id)
			worm.larva = null
			worm.prey = Worm.Prey.NONE
			worm.eaten += 1.0
		Worm.Prey.STORE:
			world.colony.lose_crumbs(float(_tuning["crumbs_per_bite"]), world.nest.store_near(worm.mouth()))
			worm.eaten += float(_tuning["crumbs_fill"])
		Worm.Prey.QUEEN:
			worm.queen_bites += 1
			if worm.queen_bites >= QUEEN_BITES:
				world.lose_queen()
				worm.eaten = worm.meal
	if worm.eaten >= worm.meal:
		worm.state = Worm.State.LEAVING


# --- Teeth ---------------------------------------------------------------------------------

# A worker that comes too close to its head is eaten, the player's at once (DESIGN.md §9).
# It fills the worm much less than a larva does, or it would be content with whoever came by
# first.
func _snap(world: World) -> void:
	if worm.bite_rest > 0.0 or worm.state == Worm.State.SINKING or worm.state == Worm.State.DIGGING:
		return
	var scene := world.scenes[worm.head.scene_id]
	var ours := world.surface.ants_of_colony() if scene == world.surface else scene.ants
	# One that is up on a plant is out of its reach.
	var caught := SpatialIndex.nearest_of(ours if scene.others.is_empty() else ours + scene.others, worm.mouth(), INF,
		func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER and ant.plant_id < 0 and not ant.was_eaten)
	if caught == null or caught.position.distance_to(worm.mouth()) > float(_tuning["bite_reach"]) * SNAPS_WITHIN:
		return
	if not caught in scene.ants:
		# One of the other colony on this land, which takes it away (Brawl, Visits), or from another nest of the same one (Kin).
		caught.was_eaten = true
		caught.health = 0.0
	else:
		world.kill(caught, true)
	worm.without_food = 0.0
	worm.eaten += float(_tuning["ant_fill"])
	worm.bite_rest = float(_tuning["snap_rest"])
	if worm.eaten >= worm.meal and worm.state != Worm.State.EATING:
		worm.state = Worm.State.LEAVING


# Every soldier that is biting it hurts it, and it hurts the one that is nearest to its head.
func _fight(world: World, dt: float) -> void:
	worm.biters = 0
	var victim: Ant = null
	for scene in world.scenes:
		for ant in scene.ants if scene == world.nest else world.surface.ants_of_colony():
			if not ant.is_biting or not is_in_bite(ant):
				continue  # It may have hold of a stranger just as well (Brawl).
			worm.biters += 1
			worm.health -= float(_combat["soldier_damage_per_second"]) * dt
			if victim == null or ant.position.distance_to(worm.mouth()) < victim.position.distance_to(worm.mouth()):
				victim = ant
	worm.is_fighting = worm.biters > 0
	if victim != null:
		victim.health -= _bite_strength() * dt
		if victim.health <= 0.0 and victim in world.scenes[victim.scene_id].ants:
			world.kill(victim)  # One from another nest of this colony is up to that one (Kin).
	if worm.health <= 0.0:
		_die(world)
	elif worm.health < worm.full_health * float(_tuning["retreat_health_pct"]) and worm.state != Worm.State.SINKING:
		if worm.is_digging_out:
			return
		if worm.state == Worm.State.DIGGING:
			_back_out(world)
		worm.state = Worm.State.LEAVING


# Soldiers have killed it, or it has starved. It lies there, and is food.
func _die(world: World) -> void:
	_drop(world)
	if worm.state == Worm.State.DIGGING:
		_back_out(world)
	worm.state = Worm.State.DEAD
	world.nest.way_to_worm = null
	worm.remains = Remains.new(Remains.Of.WORM, worm.id, _where_it_lies(world), crumbs_of(worm), world.colony.remains_last)
	for place in worm.body(worm.head.scene_id, PARTS):
		worm.remains.parts.append(Vector2(place.x, place.y))
	world.scenes[worm.head.scene_id].remains.append(worm.remains)
	world.nest.way_to_remains = null
	_wait_for_next()
	world.report(SimEvent.Type.WORM_DIED, worm.head.scene_id, worm.mouth(), worm.id)


# How much food there is on one that has died. A small one is thinner as well as shorter, and so is
# one that has gone hungry.
func crumbs_of(dead: Worm) -> int:
	return roundi(float(_tuning["crumbs_most"]) * sqrt(dead.full_health / float(_tuning["health_most"])) * (1.0 - STARVED_LESS * dead.weakness()))


# Where ants get at it when it is dead.
func _where_it_lies(world: World) -> Vector2:
	return worm.head.position if worm.head.scene_id == SceneSim.SceneId.SURFACE else world.nest.floor_below(worm.mouth())


# --- Through the ground ----------------------------------------------------------------------

# A big one that means to dig has come close to the nest. It noses about above it for a place where the earth is loose: a
# real blind snake cannot do more than push through that. If it finds none it goes in by the entrance like any other.
func _search(world: World, dt: float, rng: Rng) -> void:
	var surface := world.surface
	var head := worm.head
	worm.searched += dt
	var is_there := worm.looks_at != Vector2.INF and head.position.distance_to(worm.looks_at) <= ARRIVES
	if is_there and worm.searched >= SEARCHES_LEAST and is_loose(worm.looks_at, world):
		_dig_in(world)
		return
	if worm.searched >= float(_tuning["searches_for"]):
		worm.digs_in = false
		worm.state = Worm.State.COMING
		head.stride_left = 0.0
		return
	if is_there or worm.looks_at == Vector2.INF:
		worm.looks_at = _next_place(world, rng)
	head.wanted_bearing = (worm.looks_at - head.position).angle()
	world.movement().walk(head, _share(world) * SEARCHES_AT, dt, surface)


# Where it looks next: at first anywhere above the nest, and later on where the earth is loose, if that is so anywhere.
func _next_place(world: World, rng: Rng) -> Vector2:
	var surface := world.surface
	var nest := world.nest
	var line := surface.entrances[0].place
	var width := nest.terrain.size_in_tiles().x
	var place := line
	for i in range(PLACES_TRIED):
		var nest_x := clampf(nest.nursery.x + rng.float_between(-1.0, 1.0) * SEARCHES_AROUND, SIDE_MARGIN, width - SIDE_MARGIN)
		place = Vector2(line.x + nest_x - nest.entrances[0].x, line.y)
		if worm.searched < SEARCHES_LEAST * 0.6 or is_loose(place, world):
			break
	return place


# Whether the earth is loose at this place on the surface: a heap that no grass has grown over holds, or any ground that rain
# has soaked. And whether there is room for a hole.
func is_loose(place: Vector2, world: World) -> bool:
	var surface := world.surface
	if surface.earth.stones_at(place) >= 0.5:
		return false  # Ants have laid small stones there (Paving), and not even rain makes that soft.
	if surface.earth.is_roofed(place):
		return false  # Nor does it get at the earth below a roof (Roof).
	var is_heaped := surface.earth.height_at(place) >= LOOSE_FROM and surface.earth.grass_at(place) < 0.5
	if not is_heaped and world.weather().wet < WET_FROM:
		return false
	var nest_x := place.x - surface.entrances[0].place.x + world.nest.entrances[0].x
	return surface.obstacle_near(place) == null and not surface.has_root_at(place) \
		and surface.entrances.all(func(entrance: Entrance) -> bool: return entrance.place.distance_to(place) > entrance.radius + worm.radius + BESIDE_HOLE) \
		and _is_way_free(world.nest.terrain, Vector2(nest_x, 0.5), PI / 2.0)


# It digs in right where it is, down to the larvae. That opens the ground, and the hole stays.
func _dig_in(world: World) -> void:
	var head := worm.head
	var nest_x := head.position.x - world.surface.entrances[0].place.x + world.nest.entrances[0].x
	worm.state = Worm.State.DIGGING
	worm.closed = null
	worm.goal = world.nest.nursery
	worm.dug_at = Vector2.INF
	worm.entrance_id = -1  # None of the others is any help for finding it.
	head.scene_id = SceneSim.SceneId.NEST
	head.position = Vector2(nest_x, 0.0)
	head.bearing = PI / 2.0
	world.surface.earth.tear(_on_surface(nest_x, world), TEARS_AROUND)
	world.report(SimEvent.Type.WORM_BROKE_GROUND, SceneSim.SceneId.SURFACE, _on_surface(nest_x, world), worm.id)
	_bite_ground(world)


# Where a place at the top of the nest is on the surface.
func _on_surface(nest_x: float, world: World) -> Vector2:
	return world.surface.entrances[0].place + Vector2(nest_x - world.nest.entrances[0].x, 0.0)


# A big one that gets away digs straight up from where it is, instead of going back through the tunnels. So it leaves another
# hole. Its tail is still in the nest for a while, and soldiers can hang on to that.
func _begin_to_dig_out(world: World) -> void:
	var head := worm.head
	var mouth := worm.mouth()
	if head.is_on_surface() or head.crossing:
		world.movement().leave(head)
	head.position = mouth
	head.bearing = -PI / 2.0
	worm.goal = Vector2(mouth.x, -2.0)
	worm.closed = null
	worm.dug_at = Vector2.INF
	worm.is_digging_out = true
	worm.state = Worm.State.DIGGING


# It is out in the open, and off to the edge of the map.
func _break_out(world: World) -> void:
	var head := worm.head
	head.position.y = 0.0
	_bite_ground(world)
	worm.is_digging_out = false
	worm.state = Worm.State.LEAVING
	worm.entrance_id = -1
	head.scene_id = SceneSim.SceneId.SURFACE
	head.position = _on_surface(hole_at, world)
	head.bearing = (_nearest_edge(head.position, world.surface) - head.position).angle()
	head.wanted_bearing = head.bearing
	world.nest.way_to_worm = null
	world.surface.earth.tear(head.position, TEARS_AROUND)
	world.report(SimEvent.Type.WORM_BROKE_GROUND, SceneSim.SceneId.SURFACE, head.position, worm.id)


# It has got to a tunnel that somebody has closed, and begins to dig, from here to the other
# side.
func _begin_to_dig(world: World, end: Vector2) -> void:
	var head := worm.head
	worm.goal = worm.closed.ends[1] if end == worm.closed.ends[0] else worm.closed.ends[0]
	var mouth := worm.mouth()
	world.movement().leave(head)
	head.position = mouth
	head.bearing = (worm.goal - mouth).angle()
	worm.pace = mouth.distance_to(worm.goal) / float(_tuning["through_time"])
	worm.state = Worm.State.DIGGING
	worm.dug_at = Vector2.INF


# One tick of digging. Through the ground it goes on until it has come out in the nest somewhere,
# and through a closed tunnel until it is out on the other side.
func _dig(world: World, dt: float) -> void:
	var nest := world.nest
	var head := worm.head
	var speed := digs_at()
	head.wanted_bearing = _way_through_ground(nest.terrain, head.position, worm.goal)
	head.bearing = rotate_toward(head.bearing, head.wanted_bearing, GROUND_TURN_RATE * dt)
	# A wall that ants have coated with clay does not give way at once.
	if worm.closed == null and not worm.is_digging_out:
		var takes := world.clay().holds_worm(nest.terrain, head.position, head.bearing, worm.radius, worm.walls)
		if takes > 0.0:
			worm.held_up += dt
			if worm.held_up < takes:
				return
			world.clay().break_wall(nest.terrain, head.position, head.bearing, worm.radius)
			worm.walls += 1
		worm.held_up = 0.0
	head.position += Vector2.from_angle(head.bearing) * speed * dt
	if worm.is_digging_out and head.position.y <= 0.1:
		_break_out(world)
		return
	if worm.dug_at.distance_to(head.position) >= BITE_EVERY:
		worm.dug_at = head.position
		_bite_ground(world)
		return  # The ways through the nest are worked out anew before the next tick.
	if worm.is_digging_out:
		return  # It crosses whatever chambers there are above it.
	if head.position.distance_to(worm.goal) <= maxf(speed * dt, 0.05) or (worm.closed == null and _is_out_in_nest(nest)):
		_bite_ground(world)
		_come_out(world)


# How fast it digs where nothing hinders it, in tiles a second.
func digs_at() -> float:
	if worm != null and worm.closed != null:
		return worm.pace
	return float(_tuning["dig_speed"]) * (OUT_FASTER if worm != null and worm.is_digging_out else 1.0)


func _bite_ground(world: World) -> void:
	var nest := world.nest
	if worm.head.position.y <= worm.radius + WIDER * 2.0:
		hole_at = worm.head.position.x  # This one opens the ground.
	var opened := nest.terrain.apply_bite(worm.head.position, worm.radius + WIDER, INF)
	# It presses the earth into the walls. So its tunnel is free, and it stays.
	nest.terrain.clear_spoil(opened)
	if worm.closed == null:
		nest.note_worms_bite(worm.head.position, worm.radius + WIDER, opened.size())
	if nest.chronicle != null:
		nest.chronicle.note_bite(opened, nest.terrain.width)
	world.report(SimEvent.Type.WORM_DUG, nest.id, worm.head.position, worm.id)


# Whether there is a way from its tunnel to the brood, and a short one. On its way down it crosses other tunnels, and digs on
# below them.
func _is_out_in_nest(nest: NestSim) -> bool:
	var wall := Surface.nearest(nest.terrain, worm.head.position)
	if wall.is_empty() or wall["point"].distance_to(worm.head.position) > worm.radius + WIDER * 2.0:
		return false
	return nest.way_to_brood.distance_from(wall["square"], wall["index"]) <= COMES_OUT_WITHIN


func _come_out(world: World) -> void:
	if worm.closed != null:
		world.nest.plugs.erase(worm.closed)
		# Somebody may have been about to open it.
		world.nest.bites = world.nest.bites.filter(func(bite: Digging.Bite) -> bool: return bite.plug != worm.closed)
		world.nest.way_to_bite = null
	_back_out(world)
	worm.state = Worm.State.HUNTING
	worm.prey = Worm.Prey.NONE
	worm.patience = float(_tuning["patience"])


# Puts it on the wall of the tunnel that it has dug so far.
func _back_out(world: World) -> void:
	worm.closed = null
	worm.is_digging_out = false
	worm.dug_at = Vector2.INF
	world.movement().place(worm.head, world.nest.terrain, worm.head.position)
	world.nest.way_to_worm = null
	_ticks_until_way = 0


# Which way it digs to get somewhere: straight there, or past a rock. It goes on on the side that
# it has chosen, or it would turn to and fro in front of a large one.
func _way_through_ground(terrain: Terrain, from: Vector2, to: Vector2) -> float:
	var straight := (to - from).angle()
	if _is_way_free(terrain, from, straight):
		return straight
	for side: int in [worm.detour, -worm.detour]:
		for i in range(1, DETOURS + 1):
			var way := straight + side * i * deg_to_rad(DETOUR_STEP_DEG)
			if _is_way_free(terrain, from, way):
				worm.detour = side
				return way
	return straight


# Whether there is no rock this way, and the map does not end there.
func _is_way_free(terrain: Terrain, from: Vector2, way: float) -> bool:
	var size := terrain.size_in_tiles()
	var ahead := Vector2.from_angle(way)
	var beside := ahead.orthogonal() * (worm.radius + WIDER)
	var step := FEELS_EVERY
	while step <= FEELS_AHEAD:
		for aside: Vector2 in [Vector2.ZERO, beside, -beside]:
			var place := from + ahead * step + aside
			if place.y > size.y - 1.0 or place.x < 0.2 or place.x > size.x - 0.2 \
					or terrain.material_at(terrain.cell_at(place)) == Terrain.TileMaterial.ROCK:
				return false
		step += FEELS_EVERY
	return true


# --- Away again ----------------------------------------------------------------------------

func _leave(world: World, dt: float) -> void:
	var head := worm.head
	worm.swallowing = 0.0
	if head.scene_id == SceneSim.SceneId.NEST and worm.can_dig:
		_begin_to_dig_out(world)
		return
	if head.scene_id == SceneSim.SceneId.NEST:
		# While it reaches across a gap there is no telling how far it is to anywhere.
		var entrance := _way_out(world) if head.is_on_surface() or worm.entrance_id < 0 else world.nest.entrances[worm.entrance_id]
		if entrance == null:
			# The player has shut it in. It gets hungry again after a while.
			worm.patience = float(_tuning["patience"])
			worm.eaten = 0.0
			worm.state = Worm.State.HUNTING
			return
		worm.entrance_id = entrance.id
		if world.movement().follow(head, world.nest.terrain, entrance.way, dt, _share(world)):
			_go_out(world, entrance)
		return
	var edge := _nearest_edge(head.position, world.surface)
	head.wanted_bearing = (edge - head.position).angle()
	world.movement().walk(head, _share(world), dt, world.surface)
	head.position = world.surface.beside_trunks(head.position, head.bearing)
	if head.position.distance_to(edge) <= EDGE:
		worm.state = Worm.State.SINKING


# The entrance it leaves by: its own, or if that is closed the nearest that is not. Null if
# there is none.
func _way_out(world: World) -> Entrance:
	var head := worm.head
	var nest := world.nest
	if worm.entrance_id >= 0 and nest.distance_to(nest.entrances[worm.entrance_id], head) < INF:
		return nest.entrances[worm.entrance_id]
	var nearest := nest.nearest_entrance(head)
	return nearest if nest.distance_to(nearest, head) < INF else null


func _go_out(world: World, entrance: Entrance) -> void:
	var head := worm.head
	world.movement().leave(head)
	head.scene_id = SceneSim.SceneId.SURFACE
	head.bearing = (_nearest_edge(entrance.place, world.surface) - entrance.place).angle()
	head.wanted_bearing = head.bearing
	head.position = entrance.place + Vector2.from_angle(head.bearing) * entrance.radius
	world.nest.way_to_worm = null


# Straight ahead, to whichever side is nearest and has no tree in the way there.
static func _nearest_edge(place: Vector2, surface: SurfaceSim) -> Vector2:
	var size := surface.size
	var edges: Array[Vector2] = [Vector2(EDGE, place.y), Vector2(size.x - EDGE, place.y), Vector2(place.x, EDGE), Vector2(place.x, size.y - EDGE)]
	var nearest := edges[0]
	for edge in edges:
		if edge.distance_to(place) < nearest.distance_to(place) and surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.distance_to(edge) > EDGE):
			nearest = edge
	return nearest


# The worm is gone. The next one comes after a while, a shorter one each time. But one that has found
# next to nothing comes back, and sooner.
func _forget(world: World) -> void:
	hole_at = INF
	var comes_back := float(_tuning["comes_back_after"])
	if comes_back > 0.0 and worm.eaten < COMES_BACK_BELOW and worm.health >= worm.full_health * float(_tuning["retreat_health_pct"]):
		hungry = worm
		next_in = comes_back
	else:
		_wait_for_next()
	worm = null
	world.nest.way_to_worm = null


func _wait_for_next() -> void:
	next_in = maxf(float(_tuning["spawn_interval"]) * pow(float(_tuning["spawn_interval_decay"]), visits), float(_tuning["spawn_interval_min"]))


# Finds the way to its head, for the soldiers, for those that flee from it, and for itself.
func _show_way(world: World) -> void:
	if worm.state == Worm.State.DIGGING and worm.closed != null:
		# Those on its own side can still get at its body.
		_ticks_until_way -= 1
		if _ticks_until_way <= 0:
			_ticks_until_way = WAY_TICKS
			world.nest.way_to_worm = world.nest.way_to(worm.closed.ends[0 if worm.goal == worm.closed.ends[1] else 1], world.movement())
		return
	if worm.head.scene_id != SceneSim.SceneId.NEST or not worm.head.is_on_surface():
		return
	_ticks_until_way -= 1
	if _ticks_until_way <= 0 or world.nest.way_to_worm == null:
		_ticks_until_way = WAY_TICKS
		world.nest.way_to_worm = world.nest.way_to(worm.head.position, world.movement())
