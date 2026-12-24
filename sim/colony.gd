# sim/colony.gd
# The colony as a whole (DESIGN.md §8): its food store, who eats from it, the
# brood, and the queen's laying.
#
# The ants themselves are not here but wherever they are, in the nest or outside.
# World knows them all and passes them in.
class_name Colony
extends RefCounted

# The keys this class reads from the "colony" section of data/tuning.json: those
# that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["starting_ants", "egg_interval", "intake_time", "intake_trusted", "food_per_larva",
	"larva_maturation_time", "larva_starve_time", "food_upkeep_per_ant", "ant_starve_time_min", "ant_starve_time_max"]
const ZERO_OR_MORE: Array[String] = ["starting_larvae", "starting_food", "soldier_ratio_default", "food_per_crumb"]
const WHOLE: Array[String] = ["starting_ants", "starting_larvae"]


# One larva. It lies in the nursery and does nothing but eat and grow.
class Larva:
	var id: int
	# Seconds it has grown: an ant at larva_maturation_time.
	var growth := 0.0
	# Seconds it has gone without food: dead at larva_starve_time.
	var hunger := 0.0

	func _init(larva_id: int) -> void:
		id = larva_id


# The food in the granary. It arrives in crumbs and is one pool from then on.
var food := 0.0
# The food that has been coming in lately, per second: an average over about the
# last intake_time seconds, in which what came in longer ago counts for less.
var intake := 0.0
# The brood, oldest first.
var larvae: Array[Larva] = []
# How near the queen is to laying the next larva, from 0 to 1.
var next_larva := 0.0
# The share of new ants that become soldiers.
var soldier_ratio := 0.0
# Set once no ant is left, and for good (DESIGN.md §8.5).
var is_dead := false

var _egg_interval: float
var _intake_time: float
var _intake_trusted: float
var _food_per_larva: float
var _larva_maturation_time: float
var _larva_starve_time: float
var _food_upkeep_per_ant: float
var _ant_starve_time_min: float
var _ant_starve_time_max: float
var _food_per_crumb: float
var _next_larva_id := 0


# Builds a colony from the "colony" tuning section, with its first brood and food
# but no ants yet: World places those. Returns null after push_error if anything
# is missing or out of range.
static func from_dict(colony_tuning: Dictionary) -> Colony:
	if not is_tuning_valid(colony_tuning):
		return null
	var colony := Colony.new()
	colony.retune(colony_tuning)
	colony.food = float(colony_tuning["starting_food"])
	for i in range(int(colony_tuning["starting_larvae"])):
		colony._add_larva()
	return colony


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(colony_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("Colony", colony_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	if float(colony_tuning["ant_starve_time_max"]) < float(colony_tuning["ant_starve_time_min"]):
		push_error("Colony: ant_starve_time_max must not be below ant_starve_time_min.")
		return false
	if float(colony_tuning["intake_trusted"]) > 1.0:
		push_error("Colony: intake_trusted must be at most 1, got %s." % float(colony_tuning["intake_trusted"]))
		return false
	if float(colony_tuning["soldier_ratio_default"]) > 1.0:
		push_error("Colony: soldier_ratio_default must be at most 1, got %s." % float(colony_tuning["soldier_ratio_default"]))
		return false
	return true


# Takes new values between ticks (World.retune). What the colony started with
# stays as it was, and so does what each living ant can go without food. Refuses,
# after push_error and changing nothing, values that from_dict() would refuse.
# Returns whether the values were taken.
func retune(colony_tuning: Dictionary) -> bool:
	if not is_tuning_valid(colony_tuning):
		return false
	_egg_interval = float(colony_tuning["egg_interval"])
	_intake_time = float(colony_tuning["intake_time"])
	_intake_trusted = float(colony_tuning["intake_trusted"])
	_food_per_larva = float(colony_tuning["food_per_larva"])
	_larva_maturation_time = float(colony_tuning["larva_maturation_time"])
	_larva_starve_time = float(colony_tuning["larva_starve_time"])
	_food_upkeep_per_ant = float(colony_tuning["food_upkeep_per_ant"])
	_ant_starve_time_min = float(colony_tuning["ant_starve_time_min"])
	_ant_starve_time_max = float(colony_tuning["ant_starve_time_max"])
	_food_per_crumb = float(colony_tuning["food_per_crumb"])
	soldier_ratio = float(colony_tuning["soldier_ratio_default"])
	return true


# A new ant of this caste, its reserve full. How long that lasts it is its own for
# life, drawn from `rng`: in a shortage the leanest ants die first, and the colony
# shrinks to what its food supports. If all lasted equally long they would all die
# at once.
func new_ant(ant_id: int, caste: Ant.Caste, rng: Rng) -> Ant:
	var ant := Ant.new(ant_id)
	ant.caste = caste
	ant.full_reserve = rng.float_between(_ant_starve_time_min, _ant_starve_time_max)
	ant.reserve = ant.full_reserve
	return ant


# The caste of the next ant, by chance, at the ratio as it is now (DESIGN.md §7.2).
func next_caste(rng: Rng) -> Ant.Caste:
	return Ant.Caste.SOLDIER if rng.next_float() < soldier_ratio else Ant.Caste.WORKER


func store_crumb() -> void:
	food += _food_per_crumb
	intake += _food_per_crumb / _intake_time


# How many crumbs the store amounts to, the last of them perhaps only in part: once
# there, food is one pool and not eaten by the crumb. For showing it (game/).
func crumbs_stored() -> int:
	return ceili(food / _food_per_crumb) if _food_per_crumb > 0.0 else 0


# How far a larva has grown, from 0 when it is laid to 1 when it becomes an ant.
func growth_share(larva: Larva) -> float:
	return clampf(larva.growth / _larva_maturation_time, 0.0, 1.0)


# The queen's laying (DESIGN.md §8.3). What comes in beyond what the ants eat is
# what there is to raise larvae on, so that is how fast she lays, up to one larva
# every egg_interval seconds. If the store then holds less than one larva needs, she
# waits until it holds enough, and lays at once.
#
# She goes by what comes in and not by what is in the store. A full store says
# nothing about how many ants the colony can feed for good: it would go on growing
# on what it has stored, and starve once that is gone.
#
# Nor does she count on all that comes in, only on intake_trusted of it. Food comes in
# bursts, a lot while a source lasts and then little until the next is found. Counting
# on the bursts she would raise more ants than the lean times feed. What she does not
# count on goes into the store, and that is what the lean times are lived on.
#
# And if there is no room for another ant in the nest she waits until there is.
func lay(dt: float, ant_count: int, has_room := true) -> void:
	intake *= exp(-dt / _intake_time)
	# Each larva counts as the ant it will be. Without that the queen would only
	# notice them once they have grown up, and by then have laid too many.
	var left_over := intake * _intake_trusted - (ant_count + larvae.size()) * _food_upkeep_per_ant
	next_larva += clampf(left_over / _food_per_larva, 0.0, 1.0 / _egg_interval) * dt
	if next_larva >= 1.0 and food >= _food_per_larva and has_room:
		next_larva = 0.0
		_add_larva()


# One tick of eating. Every ant lives on its reserve and refills it from the
# store, wherever it is, outside too. If only the ants at home ate, the soldiers,
# who are always there, would get to every crumb first, and in a shortage the
# workers would starve and leave a colony of soldiers. The larvae get what the
# ants leave.
func feed(ants: Array[Ant], dt: float) -> void:
	for ant in ants:
		ant.reserve -= dt
	_feed_ants(ants)
	_feed_larvae(dt)


# Takes the larvae that are ready to be ants out of the brood, and returns them.
func take_grown() -> Array[Larva]:
	var grown: Array[Larva] = []
	for larva in larvae:
		if larva.growth >= _larva_maturation_time:
			grown.append(larva)
	for larva in grown:
		larvae.erase(larva)
	return grown


# Takes the larvae that have starved out of the brood, and returns them.
func take_starved() -> Array[Larva]:
	var starved: Array[Larva] = []
	for larva in larvae:
		if larva.hunger >= _larva_starve_time:
			starved.append(larva)
	for larva in starved:
		larvae.erase(larva)
	return starved


# Fills every ant's reserve if there is food enough. If not, all of it is shared
# out evenly, and an ant that needs less than an even share leaves the rest to the
# others.
func _feed_ants(ants: Array[Ant]) -> void:
	var hungry := ants
	while food > 0.0 and not hungry.is_empty():
		var share := food / hungry.size()
		var still_hungry: Array[Ant] = []
		for ant in hungry:
			var need := (ant.full_reserve - ant.reserve) * _food_upkeep_per_ant
			if need <= share:
				ant.reserve = ant.full_reserve
				food -= need
			else:
				ant.reserve += share / _food_upkeep_per_ant
				food -= share
				still_hungry.append(ant)
		if still_hungry.size() == hungry.size():
			food = 0.0  # Everyone took a full share, so that was all of it.
		hungry = still_hungry
	food = maxf(food, 0.0)  # Rounding can leave it a hair below.


# A larva eats food_per_larva while it grows up, a little of it every tick, and
# grows only as far as it is fed. If there is too little for all, they share it
# evenly.
func _feed_larvae(dt: float) -> void:
	if larvae.is_empty():
		return
	var ration := _food_per_larva / _larva_maturation_time * dt
	var fed := clampf(food / (ration * larvae.size()), 0.0, 1.0)
	food = maxf(food - ration * fed * larvae.size(), 0.0)
	for larva in larvae:
		larva.growth += dt * fed
		# Eating its fill makes up for going hungry as fast as that went.
		larva.hunger = maxf(larva.hunger + (dt * (1.0 - fed) if fed < 1.0 else -dt), 0.0)


func _add_larva() -> void:
	larvae.append(Larva.new(_next_larva_id))
	_next_larva_id += 1
