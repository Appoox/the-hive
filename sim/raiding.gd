# sim/raiding.gd
# How the rivals come to you (DESIGN.md §9.2). Everything that they do there your ants can do to them as well, but nobody has to lead them.
#
# THEIR SCOUT COMES FIRST, once a day. She walks about on your hill and counts the ants that she meets there, and for each of them she reckons with some more at home. That is all that they know of you. So a lot of ants on
# the hill at that moment keep them away, however many there really are, and an empty hill draws them. Honey ants of two colonies show each other at the border how many they are, and only a much weaker one is
# raided (https://doi.org/10.1126/science.192.4242.912). Whoever drives the scout off or kills her has peace for that day.
#
# WHETHER THEY COME goes by what they lack as well: those who have all they need are careful, hungry ones go for your stores, those with few larvae for yours, and those that you have robbed want it back. And there are moments
# when you are weak: while the worm is in your nest, after you have lost many, or while many of yours are at theirs. Then a scout sets out at once, and they dare more.
#
# THE RAID. When she is home again the others gather around her on their hill, for whoever comes by to see. They walk behind her (Leading), wait before your hole until all of them are there, as Megaponera does, and go in: for larvae,
# which grow up with them, for food, and their soldiers for the queen.
#
# On some mornings one of them comes and fills your hole with earth instead (Plugging).
class_name Raiding
extends RefCounted

# The keys this class reads from the "raiding" section of data/tuning.json. Without it they never come.
const ABOVE_ZERO: Array[String] = ["raids_from", "raid_share", "counts_for", "counts_as", "soldier_seen_as", "scared_after", "gathers_for", "stays_for", "gives_up_at", "if_nothing_lacks", "at_moment", "for_revenge", "seen_from"]
const ZERO_OR_MORE: Array[String] = ["from_day", "bites_queen_for", "fills_from", "fills_chance", "food_low", "brood_low"]
# What they are doing now.
enum Stage { NOTHING, SCOUT_GOES, SCOUT_COUNTS, SCOUT_RETURNS, GATHERS, MARCHES, RAIDS, FILL_GOES, FILLS }
# What they come for: nothing in particular, food, larvae, or what you have taken from them.
enum Want { NOTHING, FOOD, BROOD, REVENGE }
# Between which hours of the day a scout sets out, and when one that fills the hole does. A day begins at sunrise.
const SCOUTS_BETWEEN := Vector2(0.12, 0.55)
const FILLS_AT := 0.02
# It takes so many ants for that at least.
const LEAST := 9
const LEAST_IN_RAID := 4
# The scout counts within so many tiles of the hole, sees an ant from so close, and walks about so far from the hole, in tiles.
const COUNTS_WITHIN := 7.0
const SEES_FROM := 4.5
const WALKS_ABOUT := Vector2(3.2, 6.5)
const TRIES := 4
# One that is left with less than this share of what an ant can take has had enough.
const HURT := 0.75
# One more joins her so often, in seconds. They walk round and round their hole meanwhile, so far from it, in tiles, and at this share of their speed.
const JOINS_EVERY := 2.0
const ROUND := 3.1
const ROUND_SPEED := 0.45
# Before your hole they wait for each other, so far from it, until they are this close together, but for no longer than this.
const WAITS_BEFORE := 9.0
const TOGETHER := 4.5
const WAITS := 9.0
# In your nest she stays with the brood for so long at most, and at the store, all in seconds. And gives up if there is no way for so long.
const AT_BROOD := 20.0
const AT_STORE := 14.0
const PATIENCE := 14.0
# When fewer than this share of them are left they go.
const TOO_FEW := 0.34
# How long they think of you as weak after that is over, in seconds. You are weak when there are fewer than this share of what there were in the last minutes, or so many of yours are at their nest.
const MOMENT := 90.0
const FORGETS := 240.0
const LOST_SHARE := 0.7
const MANY_AWAY := 4
# So many larvae or crumbs that you have taken make them want it back. They forget one of them in so many seconds.
const GRUDGE := 2.0
# How often somebody of yours may notice them, in seconds, how many times as far away one may have got that runs from them, and how many there have to be besides her for a raid that one can see.
const LOOKS_EVERY := 0.5
const RAN_FROM := 2.5
const FEW := 3
const FORGIVES := 150.0

# How many times as many as you they have to be for a raid, as far as they know, and what share of them come along.
var raids_from := 1.0
var raid_share := 0.0
# How long the scout counts, in seconds, how many ants she reckons with for each that she meets, and for how many a soldier counts.
var counts_for := 0.0
var counts_as := 1.0
var soldier_seen_as := 1.0
# How long they gather, and how long they stay in your nest at most, in seconds.
var gathers_for := 0.0
var stays_for := 0.0
# How long they stay with your queen in all, in seconds, and what share of those who set out has to have fallen for the others to go home.
var bites_queen_for := 0.0
var gives_up_at := 1.0
# How much more or less they dare: raids_from is multiplied by these if they have all they need, if you are weak at that moment, and if you have robbed them.
var if_nothing_lacks := 1.0
var at_moment := 1.0
var for_revenge := 1.0
# They are hungry with fewer crumbs than this for each of them, and have too few larvae with fewer than this for each.
var food_low := 0.0
var brood_low := 0.0
# From which day on they come, how many times as many they have to be to fill your hole, and how likely that is on a morning.
var from_day := 0.0
var fills_from := 1.0
var fills_chance := 0.0
# How often she has to be chased away until she gives up.
var scared_after := 1.0
# From how close an ant of yours notices them, in tiles.
var seen_from := 0.0
var is_on := false

var stage := Stage.NOTHING
# Which of your nests they have to do with: the one that is nearest to them, but once they have begun the one that it began with (World.nest_number, Rivals).
var against := 0
# The scout, who leads the others later on, or the one that fills the hole: an ant's id, or -1. And what they come for.
var scout_id := -1
var want := Want.NOTHING
# How many raids there have been, how many scouts have been driven off or killed, how many have got home, and with how many of yours she reckoned last.
var raids := 0
var scouts_lost := 0
var scouts_home := 0
var reckoned := 0.0
# How much of theirs you have taken that they have not forgotten, and for how much longer they think that you are weak, in seconds.
var grudge := 0.0
var weak_for := 0.0

var _day := -1
var _scouts_at := INF
var _fills_at := INF
var _moment_day := -1
var _most := 0.0
var _robbed := 0
# Which of yours she has met, by their ids, and how much they count for.
var _met := PackedInt32Array()
var _seen := 0.0
# How often she has been chased away so far.
var _scares := 0
# How long she has been at what she does now, where she is walking to, and how many set out with her.
var _for := 0.0
var _goal := Vector2.INF
var _set_out := 0
# How many ants they were when they went into your nest.
var _were := 0
var _until_next := 0.0
var _until_look := 0.0
var _stuck_for := 0.0
var _at_brood := 0.0
var _at_queen := 0.0
var _at_store := 0.0
var _queen_at := Vector2.INF


static func is_tuning_valid(own: Dictionary) -> bool:
	return own.is_empty() or TuningCheck.passes("Raiding", own, ABOVE_ZERO, ZERO_OR_MORE, [])


func retune(own: Dictionary) -> void:
	is_on = not own.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(own[key]))


# One tick of `dt` seconds. `robbed` is how many larvae and crumbs of theirs you have carried off so far.
#
# `patrol` are those of yours who keep an eye on them, or null, and `all` are all of your nests if there are several. `yours` is the one that they have to do with.
func update(yours: World, theirs: World, plugging: Plugging, robbed: int, chance: Rng, dt: float, patrol: Patrol = null, all: Array[World] = []) -> void:
	if not is_on:
		return
	_watch(yours, robbed, dt)
	if stage == Stage.NOTHING:
		_look_at_clock(yours, theirs, chance)
		return
	var scout := Leading.find(scout_id, theirs)
	if scout == null and (stage == Stage.MARCHES or stage == Stage.RAIDS) and theirs.leading().leader_id == scout_id:
		scout = _next_in_front(theirs)
	if scout == null:
		scouts_lost += 1 if stage < Stage.GATHERS else 0
		_call_off(theirs)
		return
	_for += dt
	if scout.state == Ant.State.BRAWLING:
		return
	if scout.state != Ant.State.ERRAND:
		# The fight is over, or she has got away. A scout comes back and goes on, but not for ever, and not if she has been bitten.
		if stage < Stage.GATHERS or stage > Stage.RAIDS:
			_scares += 1
			if _scares >= scared_after or scout.health < theirs.raids().soldier_health * HURT:
				scouts_lost += 1
				scout.state = Ant.State.ERRAND
				_call_off(theirs)
				return
		scout.state = Ant.State.ERRAND
	_look_if_noticed(scout, yours, theirs, patrol, all if not all.is_empty() else [yours] as Array[World], dt)
	match stage:
		Stage.SCOUT_GOES, Stage.SCOUT_COUNTS:
			_scout(scout, yours, theirs, patrol, chance, dt)
		Stage.SCOUT_RETURNS:
			_return(scout, yours, theirs, dt)
		Stage.GATHERS:
			_gather(scout, theirs, dt)
		Stage.MARCHES:
			_march(scout, yours, theirs, dt)
		Stage.RAIDS:
			_raid(scout, yours, theirs, dt)
		Stage.FILL_GOES, Stage.FILLS:
			_fill(scout, yours, theirs, plugging, dt)


# --- Whether they come ----------------------------------------------------------------------------------

# What they notice of you without a scout: that you have robbed them, that the worm is in your nest, that many of yours are gone, or here with them.
func _watch(yours: World, robbed: int, dt: float) -> void:
	grudge = maxf(grudge - dt / FORGIVES, 0.0) + (robbed - _robbed)
	_robbed = robbed
	var there := yours.living_ants().size()
	_most = maxf(_most - _most * dt / FORGETS, there)
	var worm := yours.raids().worm
	if (yours.raids().is_about() and worm.head.scene_id == SceneSim.SceneId.NEST) or there < _most * LOST_SHARE or yours.abroad.size() >= MANY_AWAY:
		weak_for = MOMENT
	else:
		weak_for = maxf(weak_for - dt, 0.0)


# Once a day, by day, if it does not rain and is not winter. And once more if you are weak.
func _look_at_clock(yours: World, theirs: World, chance: Rng) -> void:
	if yours.daytime.days != _day:
		_day = yours.daytime.days
		_scouts_at = chance.float_between(SCOUTS_BETWEEN.x, SCOUTS_BETWEEN.y)
		_fills_at = FILLS_AT if chance.next_float() < fills_chance else INF
	if _day < from_day or theirs.living_ants().size() < LEAST or theirs.colony.is_queen_dead or yours.weather().rain > 0.0 or yours.seasons().cold() > 0.0:
		return
	if yours.daytime.hour >= _fills_at and yours.daytime.hour < SCOUTS_BETWEEN.x:
		_fills_at = INF
		if theirs.living_ants().size() >= yours.living_ants().size() * fills_from:
			_send_out(theirs, Stage.FILL_GOES)
	elif weak_for > 0.0 and _moment_day != _day and yours.daytime.darkness() < 0.5:
		_moment_day = _day
		_send_out(theirs, Stage.SCOUT_GOES)
	elif yours.daytime.hour >= _scouts_at and yours.daytime.hour < SCOUTS_BETWEEN.y + 0.1:
		_scouts_at = INF
		_send_out(theirs, Stage.SCOUT_GOES)


# They have to do with another nest of yours from now on. How many you were at the last one says nothing about this one.
func turn_against(nest_number: int) -> void:
	if against != nest_number:
		against = nest_number
		_most = 0.0
		weak_for = 0.0


# That nest of yours is gone, so whatever they were at there is over.
func call_off(theirs: World) -> void:
	if stage != Stage.NOTHING:
		_call_off(theirs)


# At once, whatever the clock says, for trying it out (tools/colony_overlay.gd): their scout, or a raid whatever she has seen.
func hurry(theirs: World, is_raid: bool) -> void:
	if stage >= Stage.GATHERS and stage <= Stage.RAIDS:
		return
	_call_off(theirs)
	want = want_of(theirs)
	_until_next = JOINS_EVERY
	_send_out(theirs, Stage.GATHERS if is_raid else Stage.SCOUT_GOES)


func want_of(theirs: World) -> Want:
	var ants := theirs.living_ants().size()
	if grudge >= GRUDGE:
		return Want.REVENGE
	if not theirs.nest.lives_on_fungus and theirs.colony.crumbs_stored() < ants * food_low:
		return Want.FOOD
	return Want.BROOD if theirs.colony.larvae.size() < ants * brood_low else Want.NOTHING


# Whether they dare to come, if this is how many ants of yours they reckon with.
func dares(theirs: World, count: float) -> bool:
	var needed := raids_from
	if want == Want.NOTHING:
		needed *= if_nothing_lacks
	elif want == Want.REVENGE:
		needed *= for_revenge
	if weak_for > 0.0:
		needed *= at_moment
	return theirs.living_ants().size() >= count * needed


func _send_out(theirs: World, to_do: Stage) -> void:
	var entrance := theirs.nest.entrances[0]
	var scout := SpatialIndex.nearest_of(theirs.nest.ants, Vector2(entrance.x, 0.0), INF, func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER and ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING \
		and ant.hunger() < 0.5)
	if scout == null:
		return
	scout.state = Ant.State.ERRAND
	scout_id = scout.id
	_met.clear()
	_seen = 0.0
	_scares = 0
	_enter(to_do)


func _enter(next: Stage) -> void:
	stage = next
	_for = 0.0
	_goal = Vector2.INF
	_stuck_for = 0.0


# Nothing comes of it, or it is over. The next scout sets out on another day.
func _call_off(theirs: World) -> void:
	var scout := Leading.find(scout_id, theirs)
	if theirs.leading().leader_id == scout_id and scout_id >= 0:
		theirs.leading().disband(theirs)
	if scout != null and scout.state == Ant.State.ERRAND and not scout.is_abroad:
		theirs.foraging().take_over(scout)
		if scout.scene_id == SceneSim.SceneId.SURFACE:
			scout.state = Ant.State.RETURNING
	scout_id = -1
	_enter(Stage.NOTHING)


# Your hole that is nearest to them, or null if all are closed.
static func hole_of(yours: World, theirs: World) -> Entrance:
	var from := theirs.surface.entrances[0].place
	var nearest: Entrance = null
	for entrance in yours.nest.entrances:
		if not entrance.is_fallen_in and entrance.filled < 1.0 and (nearest == null or entrance.place.distance_to(from) < nearest.place.distance_to(from)):
			nearest = entrance
	return nearest


# --- The scout --------------------------------------------------------------------------------------------

# Out of their own nest. Returns whether she is outside.
func _get_out(scout: Ant, theirs: World, dt: float) -> bool:
	if scout.scene_id == SceneSim.SceneId.SURFACE:
		return true
	var nest := theirs.nest
	var entrance := nest.nearest_entrance(scout)
	_stuck_for = _stuck_for + dt if nest.distance_to(entrance, scout) == INF else 0.0
	if _stuck_for > PATIENCE:
		_call_off(theirs)
	elif theirs.movement().follow(scout, nest.terrain, entrance.way, dt) and nest.entrance_at(scout) != null:
		scout.entrance_id = nest.entrance_at(scout).id
		theirs.go_out(scout)
	return false


# She walks about on your hill until she has counted for long enough. Those on patrol do not count: they come by whether there are many others or none, so they say nothing about how many you are.
func _scout(scout: Ant, yours: World, theirs: World, patrol: Patrol, chance: Rng, dt: float) -> void:
	if not _get_out(scout, theirs, dt):
		return
	var hole := hole_of(yours, theirs)
	if hole == null:
		_met.clear()
		_enter(Stage.SCOUT_RETURNS)
		return
	if stage == Stage.SCOUT_GOES:
		if Leading.walk_to(scout, hole.place, COUNTS_WITHIN, 1.0, theirs, dt):
			_enter(Stage.SCOUT_COUNTS)
		return
	if _goal == Vector2.INF or Leading.walk_to(scout, _goal, 0.4, 0.7, theirs, dt):
		# On around the hole, wherever there is most room between her and the next ant.
		var most := -1.0
		for i in range(TRIES):
			var place := hole.place + Vector2.from_angle((scout.position - hole.place).angle() + chance.float_between(0.4, 1.7)) * chance.float_between(WALKS_ABOUT.x, WALKS_ABOUT.y)
			var next := SpatialIndex.nearest_of(yours.surface.ants, place, INF, func(ant: Ant) -> bool: return ant.altitude <= 0.0)
			var room := next.position.distance_to(place) if next != null else INF
			if room > most:
				most = room
				_goal = place
	for ant in SpatialIndex.all_near(yours.surface.ants, scout.position, SEES_FROM):
		if ant.altitude <= 0.0 and not ant.id in _met and (patrol == null or not patrol.has(ant)):
			_met.append(ant.id)
			_seen += soldier_seen_as if ant.caste == Ant.Caste.SOLDIER else 1.0
	if _for >= counts_for:
		reckoned = _seen * counts_as
		_enter(Stage.SCOUT_RETURNS)


# Home with what she knows.
func _return(scout: Ant, yours: World, theirs: World, dt: float) -> void:
	if scout.scene_id == SceneSim.SceneId.NEST:
		scouts_home += 1
		want = want_of(theirs)
		if hole_of(yours, theirs) != null and dares(theirs, reckoned):
			_until_next = JOINS_EVERY
			_enter(Stage.GATHERS)
		else:
			_call_off(theirs)
		return
	Leading.walk_to(scout, theirs.surface.nearest_entrance(scout.position).place, 0.0, 1.0, theirs, dt)
	if theirs.surface.is_going_in(scout):
		theirs.come_in(scout)


# An ant of yours that sees her on your hill, or the others with her anywhere, comes and tells you (Messenger). Close to your nest it raises the alarm as well, if they are many.
func _look_if_noticed(scout: Ant, yours: World, theirs: World, patrol: Patrol, all: Array[World], dt: float) -> void:
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look = LOOKS_EVERY
	if scout.scene_id != SceneSim.SceneId.SURFACE or stage == Stage.SCOUT_RETURNS or stage >= Stage.RAIDS:
		return
	var is_scout := stage == Stage.SCOUT_GOES or stage == Stage.SCOUT_COUNTS
	var troop: Array[Ant] = [scout]
	if not is_scout:
		troop.append_array(theirs.leading().row.filter(func(ant: Ant) -> bool: return ant.scene_id == SceneSim.SceneId.SURFACE and ant.position.distance_to(scout.position) < TOGETHER * 2.0))
		if troop.size() <= FEW:
			return
	var home := yours.surface.nearest_entrance(scout.position).place.distance_to(scout.position)
	if is_scout and home > COUNTS_WITHIN + 1.0:
		return
	var sees_from := seen_from if is_scout else seen_from * 2.0
	# One that is running from her has seen her too, however far it has got meanwhile.
	var sees_her := func(ant: Ant) -> bool:
		var is_running := ant.state == Ant.State.BRAWLING and ant.runs_for > 0.0 and not ant.was_held
		return ant.caste == Ant.Caste.WORKER and not ant.is_steered and ant.altitude <= 0.0 and ant.plant_id < 0 and ant.carried != Ant.Carried.LARVA and ant.state != Ant.State.FOLLOWING \
			and (is_running or (ant.state != Ant.State.BRAWLING and ant.position.distance_to(scout.position) <= sees_from))
	# It may live in any of your nests. The news are the same.
	var witness: Ant = null
	var whose := yours
	for one in all:
		var next := SpatialIndex.nearest_of(one.surface.ants, scout.position, sees_from * RAN_FROM, sees_her)
		if next != null and (witness == null or next.position.distance_to(scout.position) < witness.position.distance_to(scout.position)):
			witness = next
			whose = one
	# Those on patrol notice more than others.
	var tells := witness
	for one in all if tells == null and patrol != null else [] as Array[World]:
		tells = patrol.who_sees(troop, 1 if is_scout else FEW, one)
		if tells != null:
			whose = one
			break
	if tells != null:
		whose.messenger().tell(tells, scout.position, whose, Messenger.News.SCOUT if is_scout else Messenger.News.TROOP)
	if witness != null and not is_scout and home < WAITS_BEFORE + TOGETHER and witness.alarm_left <= 0.0:
		whose.alarm().raise(witness, whose)


# Whoever has been told of them knows where they are now, until it is over (Messenger). `messenger` is that of any of your nests, and `yours` the nest that they have to do with.
func keep_told(messenger: Messenger, yours: World, theirs: World) -> void:
	var first := Leading.find(scout_id, theirs) if scout_id >= 0 else null
	var now := Messenger.News.NOTHING
	if first != null and (stage == Stage.SCOUT_GOES or stage == Stage.SCOUT_COUNTS):
		now = Messenger.News.SCOUT
	elif first != null and stage >= Stage.GATHERS and stage <= Stage.RAIDS:
		now = Messenger.News.TROOP
	if now == Messenger.News.NOTHING:
		messenger.strangers_are(now, Vector2.INF, SceneSim.SceneId.SURFACE)
	elif first.is_abroad and messenger == yours.messenger():
		messenger.strangers_are(now, first.position, SceneSim.SceneId.NEST)
	elif first.is_abroad:
		messenger.strangers_are(now, yours.nest.entrances[first.entrance_id].place, SceneSim.SceneId.SURFACE)
	else:
		# While she is still in her own nest that is where they will come out.
		messenger.strangers_are(now, first.position if first.scene_id == SceneSim.SceneId.SURFACE else theirs.surface.entrances[0].place, SceneSim.SceneId.SURFACE)


# --- The raid -----------------------------------------------------------------------------------------------

# One after the other joins her, soldiers and workers by turns, as long as there are any who have nothing to do. She walks round and round their hole, and the others behind her.
func _gather(scout: Ant, theirs: World, dt: float) -> void:
	var leading := theirs.leading()
	_until_next -= dt
	if _until_next <= 0.0 and leading.row.size() < wanted(theirs):
		_until_next = JOINS_EVERY
		var caste := Ant.Caste.SOLDIER if leading.row.size() % 2 == 0 else Ant.Caste.WORKER
		var next := _who_joins(scout, theirs, func(ant: Ant) -> bool: return ant.caste == caste)
		if next == null:
			next = _who_joins(scout, theirs, func(_ant: Ant) -> bool: return true)
		if next != null:
			leading.take_along(next, scout)
	if not _get_out(scout, theirs, dt):
		return
	var hole := theirs.surface.nearest_entrance(scout.position)
	var turn := (scout.position - hole.place).angle() + 0.5
	Leading.walk_to(scout, hole.place + Vector2.from_angle(turn) * ROUND, 0.1, ROUND_SPEED, theirs, dt)
	if _for >= gathers_for:
		if leading.row.size() < LEAST_IN_RAID - 1:
			_call_off(theirs)
			return
		_set_out = leading.row.size()
		_enter(Stage.MARCHES)


# The first has fallen. The one that was right behind her goes on in front, and the others behind that one.
func _next_in_front(theirs: World) -> Ant:
	var leading := theirs.leading()
	for ant: Ant in leading.row.duplicate():
		if ant.health > 0.0 and ant.carried == Ant.Carried.NOTHING and (stage != Stage.RAIDS or ant.is_abroad):
			leading.pass_to(ant)
			theirs.brood().let_go(ant)
			ant.state = Ant.State.ERRAND
			scout_id = ant.id
			return ant
	return null


func _who_joins(scout: Ant, theirs: World, is_right: Callable) -> Ant:
	return SpatialIndex.nearest_of(theirs.nest.ants, scout.position, INF, func(ant: Ant) -> bool: return ant != scout and theirs.leading().can_come(ant) and is_right.call(ant))


func wanted(theirs: World) -> int:
	return maxi(roundi(theirs.living_ants().size() * raid_share), LEAST_IN_RAID)


# Over to you. Before your hole they wait until all of them are there, and then they go in.
func _march(scout: Ant, yours: World, theirs: World, dt: float) -> void:
	if scout.is_abroad:
		raids += 1
		_were = theirs.living_ants().size()
		_at_brood = 0.0
		_at_queen = 0.0
		_at_store = 0.0 if _has_use_for_food(yours, theirs) else AT_STORE
		_queen_at = Vector2.INF
		_enter(Stage.RAIDS)
		return
	if not _get_out(scout, theirs, dt):
		return
	var row := theirs.leading().row
	var hole := hole_of(yours, theirs)
	if hole == null or row.size() < _set_out * TOO_FEW:
		_call_off(theirs)
		return
	if not scout.wants_in:
		if not Leading.walk_to(scout, hole.place, WAITS_BEFORE, 1.0, theirs, dt):
			_until_next = WAITS
			return
		_until_next -= dt
		if _until_next > 0.0 and not row.all(func(ant: Ant) -> bool: return ant.scene_id == SceneSim.SceneId.SURFACE and ant.position.distance_to(scout.position) < TOGETHER):
			return
		scout.wants_in = true
	Leading.walk_to(scout, hole.place, 0.0, 1.0, theirs, dt)


# In your nest: to the brood, to the queen if there are soldiers with her, and to the food, or to that first if they are hungry. Then out again.
func _raid(scout: Ant, yours: World, theirs: World, dt: float) -> void:
	if not scout.is_abroad:
		_call_off(theirs)  # They are on their way home, each with what it has.
		return
	var leading := theirs.leading()
	var nest := yours.nest
	var is_for_food := want == Want.FOOD and _at_store < AT_STORE
	var is_at_end := _at_brood >= AT_BROOD and _at_queen >= bites_queen_for and _at_store >= AT_STORE
	leading.takes_food = (is_for_food or (_at_brood >= AT_BROOD and _at_queen >= bites_queen_for)) and _has_use_for_food(yours, theirs)
	if is_at_end or _for > stays_for or leading.row.size() < _set_out * TOO_FEW * 0.5 or _were - theirs.living_ants().size() >= maxf(_set_out * gives_up_at, 2.0) or _stuck_for > PATIENCE:
		_leave(scout, yours, theirs, dt)
		return
	var way: DistanceField
	if is_for_food or (_at_brood >= AT_BROOD and _at_queen >= bites_queen_for):
		way = nest.way_to_food
	elif _at_brood < AT_BROOD:
		way = nest.way_to_brood
	else:
		if yours.colony.is_queen_dead or not leading.row.any(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER):
			_at_queen = bites_queen_for
			return
		# She strolls. The way to her is only worked out again when she has got far enough for it.
		_queen_at = nest.queen.place if _queen_at == Vector2.INF or _queen_at.distance_to(nest.queen.place) > leading.fights_from * 0.6 else _queen_at
		way = nest.way_to_place(_queen_at, yours.movement())
	var far := way.distance_from(scout.square, scout.segment_index) if way != null and scout.is_on_surface() else INF
	_stuck_for = _stuck_for + dt if far == INF else 0.0
	if far > 1.5 and far < INF:
		yours.movement().follow(scout, nest.terrain, way, dt)
		return
	yours.movement().amble(scout, nest.terrain, 0.0, dt)
	if far == INF:
		return
	if way == nest.way_to_food:
		_at_store += dt if yours.colony.crumbs_stored() > 0 else AT_STORE
	elif way == nest.way_to_brood:
		var is_any_left := yours.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.scene_id == nest.id and not larva.is_carried and larva.place.distance_to(scout.position) < leading.grabs_from * 1.5)
		_at_brood += dt if is_any_left else dt * 5.0
	else:
		_at_queen += dt


# Leaf-cutters have no use for what is in your stores, and nobody takes anything out of your garden: only mould can do harm there (Garden).
static func _has_use_for_food(yours: World, theirs: World) -> bool:
	return not yours.nest.lives_on_fungus and not theirs.nest.lives_on_fungus


# Out by the nearest hole. The others get out by themselves, each with what it has.
func _leave(scout: Ant, yours: World, theirs: World, dt: float) -> void:
	theirs.leading().disband(theirs)
	if want == Want.REVENGE:
		grudge = 0.0
	var nest := yours.nest
	var entrance := nest.nearest_entrance(scout)
	if yours.movement().follow(scout, nest.terrain, entrance.way, dt) and nest.entrance_at(scout) != null:
		scout.entrance_id = nest.entrance_at(scout).id
		yours.leaving.append(scout)


# One of them scrapes earth into your hole until it is closed.
func _fill(scout: Ant, yours: World, theirs: World, plugging: Plugging, dt: float) -> void:
	if not _get_out(scout, theirs, dt):
		return
	var hole := hole_of(yours, theirs)
	if hole == null or _for > PATIENCE * 6.0:
		_call_off(theirs)
		return
	if Leading.walk_to(scout, hole.place, hole.radius + Plugging.REACHES * 0.7, 1.0, theirs, dt):
		stage = Stage.FILLS
		scout.digging = true
		plugging.scrape(hole, dt)
