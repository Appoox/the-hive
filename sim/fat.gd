# sim/fat.gd
# What ants live on in winter (DESIGN.md §10.6). In autumn they eat more than they need, and their bellies get round. In winter they sit close together and live on that, as
# real ants do. One that has not put on enough has to go to a store as at any other time, and dies if there is nothing left in any.
class_name Fat
extends RefCounted

# The keys this class reads from the "fat" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["fat_crumbs"]
const ZERO_OR_MORE: Array[String] = ["stay_in_store"]
# They do not all come to the store at once: the first when autumn begins, and the last when so much of it has gone by, as a share. Whose turn it is goes by their ids, and
# this puts two that have come out one after the other far apart.
const TAKES := 0.7
const TURNS := 0.618034
# One that has room for less than this, in food, has enough.
const ENOUGH := 1.0

# How much food an ant can put on, in crumbs, and how many crumbs have to stay in the stores for each ant, for those who are hungry.
var fat_crumbs := 1.0
var stay_in_store := 0.0
var is_on := false
# How far autumn has got, from 0 to 1, or -1 at any other time of the year.
var autumn := -1.0


# Reads and checks the "fat" tuning section. Without one ants eat only when they are hungry. Returns null after push_error if anything is missing or out of range.
static func from_dict(fat_tuning: Dictionary) -> Fat:
	if not is_tuning_valid(fat_tuning):
		return null
	var fat := Fat.new()
	fat.retune(fat_tuning)
	return fat


static func is_tuning_valid(fat_tuning: Dictionary) -> bool:
	return fat_tuning.is_empty() or TuningCheck.passes("Fat", fat_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. {} switches it off.
func retune(fat_tuning: Dictionary) -> void:
	is_on = not fat_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(fat_tuning[key]))


# One tick, before anybody eats.
func update(world: World) -> void:
	var seasons := world.seasons()
	autumn = seasons.year - Seasons.Season.AUTUMN if is_on and seasons.is_on and seasons.current() == Seasons.Season.AUTUMN else -1.0
	# In autumn nobody uses it up, and afterwards it goes first.
	world.colony.lives_on_fat = is_on and autumn < 0.0


# How much more food an ant could put on now, or 0 if it is not the time for that.
func room(ant: Ant, colony: Colony) -> float:
	return maxf(fat_crumbs * colony.food_per_crumb() - ant.fat, 0.0) if autumn >= 0.0 else 0.0


# Whether it is an ant's turn to eat although it is not hungry. The player's ant eats whenever it stands at food.
func wants(ant: Ant, colony: Colony) -> bool:
	return room(ant, colony) >= ENOUGH and (ant.is_steered or autumn >= fposmod(ant.id * TURNS, 1.0) * TAKES)


# The same, and there is enough in the stores that those who are hungry get something too.
func wants_from_store(ant: Ant, world: World) -> bool:
	return wants(ant, world.colony) and world.nest.crumbs_to_spare > stay_in_store * world.nest.ants.size()


# How much of what they can put on all of them have together, from 0 to 1.
func share_of(ants: Array[Ant], colony: Colony) -> float:
	var there := 0.0
	for ant in ants:
		there += share(ant, colony)
	return there / ants.size() if not ants.is_empty() else 0.0


# How round an ant is, from 0 to 1.
func share(ant: Ant, colony: Colony) -> float:
	return clampf(ant.fat / (fat_crumbs * colony.food_per_crumb()), 0.0, 1.0) if is_on else 0.0
