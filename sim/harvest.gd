# sim/harvest.gd
# Workers that cut leaves for the garden (DESIGN.md §8.11), as real leaf-cutters do: up the stem and out onto a leaf (Climbing), a half-moon out of its edge (Cutting), and home with that along the ground.
# While they cut they drink the sap that comes out, and that is what most of them live on.
#
# It goes as with any other food. Now and then somebody who is looking for some begins at a plant by herself. Whoever brings a piece home lays a trail, and those who follow that go up the same plant.
# So a piece that the player has brought home sends many others there. A plant that has lost much of its strength is left alone: only the player can cut one to death.
class_name Harvest
extends RefCounted

# The keys this class reads from the "harvest" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["cuts_in", "sees_leaves_from"]
const ZERO_OR_MORE: Array[String] = ["cutters", "per_plant", "goes_out", "begins", "sap_share", "leaves_be"]
# How often it is looked for somebody who could go up, and after how long one gives up, both in seconds. An ant runs past a plant in about one.
const LOOKS_EVERY := 0.25
const PATIENCE := 80.0
# A plant counts as begun for so long after the last piece has been cut off it, and nobody goes up one where there was no room for another cut for so long, in seconds.
const BEGUN_FOR := 240.0
const BARE_FOR := 60.0
# So many places on a leaf are looked at, from here to there along its blade, as shares.
const PLACES := 5
const FROM := 0.2
const TO := 0.8
# And a narrow one is cut across here.
const ACROSS_AT := 0.4
# A leaf that has lost this share of what there was is no good any more.
const WITHERED := 0.35
# Pieces that lie about are picked up from so far away, in tiles, unless they have wilted.
const PICKS_UP := 1.0
# Leaf-cutters do nothing about their roof and their hill while the garden lacks more than this, as a share.
const URGENT := 0.6

# How many workers cut leaves at a time, how many of them on one plant, and from how far away they see one, in tiles.
var cutters := 0.0
var per_plant := 0.0
var sees_leaves_from := 1.0
# How likely an idle worker is to go out for leaves by herself after a rest, when there are hardly any in the garden. The fewer it lacks the less likely.
var goes_out := 0.0
# How likely one who looks for food is to begin at a plant that she comes by, for every second that she is near it.
var begins := 0.0
# In how many seconds one cuts out a half-moon, and how much of a full crop she drinks meanwhile, as a share.
var cuts_in := 1.0
var sap_share := 0.0
# A plant that has less strength in its root than this is left alone.
var leaves_be := 0.0
var is_on := false

# Which plants have been begun, by their ids, and for how much longer that counts. And where there was no room for another cut. In seconds.
var _begun: Dictionary[int, float] = {}
var _bare: Dictionary[int, float] = {}
var _until_look := LOOKS_EVERY
var _call := 0.0
var _is_urgent := false


# Reads and checks the "harvest" tuning section. Without one nobody but the player cuts leaves. Returns null after push_error if anything is missing or out of range.
static func from_dict(harvest_tuning: Dictionary) -> Harvest:
	if not is_tuning_valid(harvest_tuning):
		return null
	var harvest := Harvest.new()
	harvest.retune(harvest_tuning)
	return harvest


static func is_tuning_valid(harvest_tuning: Dictionary) -> bool:
	return harvest_tuning.is_empty() or TuningCheck.passes("Harvest", harvest_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(harvest_tuning: Dictionary) -> void:
	is_on = not harvest_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(harvest_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	world.nest.calls_for_leaves = 0.0
	world.nest.has_urgent_work = false
	if not is_on or not world.garden().is_on or world.surface.plants == null or not world.climbing().is_on:
		return
	world.nest.calls_for_leaves = _call
	world.nest.has_urgent_work = _is_urgent
	if not world.surface.snippets.is_empty():
		_pick_up(world)
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look += LOOKS_EVERY
	var lack := _lack(world)
	_call = goes_out * lack * lack
	_is_urgent = world.nest.lives_on_fungus and lack > URGENT
	_tell_where(world)
	for noted: Dictionary[int, float] in [_begun, _bare]:
		for id: int in noted.keys():
			noted[id] -= LOOKS_EVERY
			if noted[id] <= 0.0:
				noted.erase(id)
	if not world.surface.is_winter:
		_send(world, rng)


# How much the gardens lack leaves, from 0 to 1.
static func _lack(world: World) -> float:
	var lack := 0.0
	for plot in world.nest.plots:
		if plot.is_tended:
			lack = maxf(lack, 1.0 - world.garden().fullness(plot))
	return lack


# Ants smell leaves that have just been cut, as long as they need some.
func _tell_where(world: World) -> void:
	var surface := world.surface
	surface.cut_leaves.clear()
	if surface.is_winter or world.garden().leaves_wanted(world.nest) <= 0:
		return
	for plant in surface.plants.all:
		if is_begun(plant) and has_leaves(plant):
			surface.cut_leaves.append(plant.place)


# A piece has been cut off this one. That tells others where to go.
func note(plant: Plant) -> void:
	_begun[plant.id] = BEGUN_FOR


func is_begun(plant: Plant) -> bool:
	return _begun.has(plant.id)


# Whether there is anything on it for them, as far as one can see from below.
func has_leaves(plant: Plant) -> bool:
	return Climbing.carries(plant) and not plant.is_dying and plant.leaves > 1.0 - WITHERED and plant.withered < WITHERED and plant.root > leaves_be and not _bare.has(plant.id)


# --- Who goes ---------------------------------------------------------------------------------------------

func _send(world: World, rng: Rng) -> void:
	var surface := world.surface
	var wanted := world.garden().leaves_wanted(world.nest)
	# Those who are at it, on each plant, and those who are on their way home with a piece.
	var at_it := 0
	var on: Dictionary[int, int] = {}
	for ant in surface.ants:
		if ant.state == Ant.State.CLIMBING and ant.errand == Climbing.Errand.LEAF:
			at_it += 1
			on[ant.climbs_for] = int(on.get(ant.climbs_for, 0)) + 1
		wanted -= 1 if ant.carried == Ant.Carried.SNIPPET and not ant.is_steered or (ant.state == Ant.State.CLIMBING and ant.errand == Climbing.Errand.LEAF) else 0
	var pours := world.weather().pours() > 0.0
	for ant in surface.ants:
		if wanted <= 0:
			return
		if ant.is_steered or ant.state != Ant.State.FORAGING or ant.carried != Ant.Carried.NOTHING or ant.caste != Ant.Caste.WORKER or ant.busy_left > 0.0:
			continue
		if at_it >= roundi(cutters) or pours:
			return
		var plant := _plant_for(ant, on, surface, rng)
		if plant == null:
			continue
		world.climbing().send(ant, plant, Climbing.Errand.LEAF)
		ant.work_left = PATIENCE
		on[plant.id] = int(on.get(plant.id, 0)) + 1
		at_it += 1
		wanted -= 1


# Whoever looks for food and comes by a piece that somebody has let fall takes that home.
func _pick_up(world: World) -> void:
	var surface := world.surface
	for ant in surface.ants:
		if ant.is_steered or ant.state != Ant.State.FORAGING or ant.carried != Ant.Carried.NOTHING or ant.caste != Ant.Caste.WORKER or ant.busy_left > 0.0:
			continue
		var piece := world.cutting().piece_near(surface, ant.position, PICKS_UP)
		if piece == null or piece.age >= world.cutting().wilts_in or piece.part != Limbs.Part.LEAF or world.garden().leaves_wanted(world.nest) <= 0:
			continue
		world.cutting().take(ant, surface, PICKS_UP)
		ant.state = Ant.State.RETURNING
		ant.is_scouting = false


# Which plant she goes up now, or null. One who follows a trail goes to those that have been begun. If she comes by another one she may begin there, and so may a scout.
func _plant_for(ant: Ant, on: Dictionary[int, int], surface: SurfaceSim, rng: Rng) -> Plant:
	var found: Plant = null
	var nearest := INF
	var is_new := true
	for plant: Plant in surface.plants.near(ant.position, sees_leaves_from):
		var off := plant.place.distance_to(ant.position)
		if off > sees_leaves_from + plant.stem() or not has_leaves(plant) or int(on.get(plant.id, 0)) >= roundi(per_plant):
			continue
		var is_known := is_begun(plant) and not ant.is_scouting
		if (is_known and is_new) or (is_known != is_new and off < nearest):
			is_new = not is_known
			nearest = off
			found = plant
	if found != null and is_new and rng.next_float() >= begins * LOOKS_EVERY:
		return null
	return found


# Whether it is still worth going up there (Climbing).
func is_worth_it(plant: Plant) -> bool:
	return is_on and has_leaves(plant)


# --- Up on the plant -----------------------------------------------------------------------------------------

# Looks for a leaf with room for another cut. If there is none she comes down again.
func choose_leaf(ant: Ant, limbs: Limbs, plant: Plant, world: World, rng: Rng) -> void:
	ant.climbs_to = -1
	ant.seed_wanted = -1
	var leaves := limbs.of_part(Limbs.Part.LEAF)
	if not leaves.is_empty():
		var first := rng.int_between(0, leaves.size() - 1)
		for i in range(leaves.size()):
			var leaf: Limbs.Limb = leaves[(first + i) % leaves.size()]
			var along := _where_to_cut(leaf, plant, world, rng)
			if along >= 0.0:
				ant.climbs_to = leaf.id
				ant.climbs_along = along
				ant.seed_wanted = 0
				return
	_bare[plant.id] = BARE_FOR


# How far along a leaf there is room for a half-moon, as a share of its length, or -1. One that is too narrow for that, as a blade of grass is, she cuts right across, once.
func _where_to_cut(leaf: Limbs.Limb, plant: Plant, world: World, rng: Rng) -> float:
	if leaf.left < 1.0 and not leaf.is_new:
		return -1.0
	var from := leaf.blade_from()
	if world.cutting().is_narrow(plant, leaf):
		return from + ACROSS_AT * (1.0 - from) if leaf.left >= 1.0 else -1.0
	var first := rng.int_between(0, PLACES - 1)
	for i in range(PLACES):
		var at := lerpf(FROM, TO, ((first + i) % PLACES) / (PLACES - 1.0))
		if world.cutting().has_room_at(plant, leaf, at):
			return from + at * (1.0 - from)
	return -1.0


# One tick of somebody who has come for a leaf. Returns whether she goes on with that. When she has got her piece, or there is nothing for her, she climbs down again by herself (Climbing).
func goes_on(ant: Ant, limbs: Limbs, plant: Plant, speed: float, dt: float, world: World) -> bool:
	if ant.carried != Ant.Carried.NOTHING or ant.climbs_to < 0 or ant.work_left <= 0.0:
		return false
	var leaf := limbs.find(ant.climbs_to)
	if leaf == null or leaf.part != Limbs.Part.LEAF:
		return false
	if not ant.is_slicing:
		if not world.climbing().goes_toward(ant, limbs, plant, ant.climbs_to, ant.climbs_along, speed * dt):
			return true
		if leaf.left < 1.0 or not (world.cutting().is_narrow(plant, leaf) or world.cutting().has_room_at(plant, leaf, (ant.climbs_along - leaf.blade_from()) / (1.0 - leaf.blade_from()))):
			return false  # Somebody else has been quicker.
		ant.limb_at = ant.climbs_along
		ant.limb_side = 1
	# She turns round on her hind legs, as the player's does by the thumb.
	world.cutting().go_round(ant, Cutting.HALF_ROUND / cuts_in * dt * (1.0 if ant.id % 2 == 0 else -1.0))
	if not world.cutting().slices(ant, limbs, plant, dt, world):
		return false
	if ant.carried == Ant.Carried.SNIPPET:
		drink_sap(ant, world)
		ant.is_scouting = false
		return false
	return true


# What comes out of the leaf while she cuts is sweet.
func drink_sap(ant: Ant, world: World) -> void:
	if sap_share > 0.0 and world.foods().is_on:
		world.foods().sip(ant, world.colony, sap_share)
