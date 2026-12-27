# sim/shower.gd
# What rain does to the ants that are outside (DESIGN.md §10.5). They run home, faster than usual, and some let go of what they have in their jaws, as leaf-cutting
# ants do. The player's ant goes on, but it gets wet, and slower the wetter it is, until it is under leaves or in the nest, where it dries.
class_name Shower
extends RefCounted

# The keys this class reads from the "shower" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["hurries", "wet_in", "wet_pace", "dry_in"]
const ZERO_OR_MORE: Array[String] = ["drops_load"]
# From so hard a rain on they run.
const FROM := 0.15
# Whoever is as hungry as this goes on looking for food.
const TOO_HUNGRY := 0.6
# Rain does not get through the crown of a tree where there is so much of it above, nor through the leaves of a plant that is grown so far, as far out from its stem
# as this share of what they reach.
const UNDER_CROWN := 0.3
const LEAFY := 0.35
const UNDER_LEAVES := 0.7

# Whether rain does anything to them at all: not without the section.
var is_on := false
# How much faster they run home, and how many let go of their food, as a share.
var hurries := 1.0
var drops_load := 0.0
# In how many seconds of hard rain the player's ant is soaked, how fast it still walks then, as a share, and after how many seconds it is dry again.
var wet_in := 1.0
var wet_pace := 1.0
var dry_in := 1.0

var _is_pouring := false


# Reads and checks the "shower" tuning section. Without one rain does nothing to anybody. Returns null after push_error if anything is missing or out of range.
static func from_dict(shower_tuning: Dictionary) -> Shower:
	if not is_tuning_valid(shower_tuning):
		return null
	var shower := Shower.new()
	shower.retune(shower_tuning)
	return shower


static func is_tuning_valid(shower_tuning: Dictionary) -> bool:
	return shower_tuning.is_empty() or TuningCheck.passes("Shower", shower_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. {} switches it off.
func retune(shower_tuning: Dictionary) -> void:
	is_on = not shower_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(shower_tuning[key]))


# One tick of `dt` seconds, before anybody walks.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on:
		return
	var pours := world.weather().pours() if not world.seasons().is_winter() else 0.0
	var has_begun := pours >= FROM and not _is_pouring
	_is_pouring = pours >= FROM
	for ant in world.surface.ants:
		if ant.is_steered:
			continue
		ant.rushes = hurries if _is_pouring else 1.0
		if not _is_pouring or ant.plant_id >= 0 or ant.altitude > 0.0 or ant.meal_left > 0.0:
			continue
		# Only at the beginning: whoever still has it then holds on to it.
		if has_begun and ant.has_food() and ant.state == Ant.State.RETURNING and rng.next_float() < drops_load:
			world.surface.let_fall(ant)
			ant.fled_rain = true
		if ant.state == Ant.State.FORAGING and ant.hunger() < TOO_HUNGRY:
			ant.state = Ant.State.RETURNING
			ant.fled_rain = true
	var yours := world.find_ant(world.possessed_id)
	if yours != null:
		_get_wet(yours, world, pours, dt)


# The player's ant. Whoever the player has just let go of is dry at once, because nobody looks at that one any more.
func _get_wet(ant: Ant, world: World, pours: float, dt: float) -> void:
	if pours >= FROM and ant.scene_id == SceneSim.SceneId.SURFACE and ant.altitude <= 0.0 and not is_sheltered(ant, world.surface):
		ant.wet = minf(ant.wet + pours * dt / wet_in, 1.0)
	else:
		ant.wet = maxf(ant.wet - dt / dry_in, 0.0)
	ant.rushes = lerpf(1.0, wet_pace, ant.wet) if ant.scene_id == SceneSim.SceneId.SURFACE else 1.0


# Whether there is anything over an ant that keeps the rain off.
func is_sheltered(ant: Ant, surface: SurfaceSim) -> bool:
	if ant.plant_id >= 0:
		return true
	if surface.trunks.any(func(trunk: Trunk) -> bool: return trunk.cover(ant.position, surface.crown) >= UNDER_CROWN):
		return true
	return surface.plants != null and surface.plants.all.any(func(plant: Plant) -> bool:
		return plant.grown >= LEAFY and ant.position.distance_to(plant.place) <= surface.plants.reach(plant) * UNDER_LEAVES)
