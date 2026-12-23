# sim/outside.gd
# Stands in for the surface until that is built (v0.4): how much food there is out
# there, and which ants are out looking for it (DESIGN.md §8.1).
#
# An ant that goes out is gone for a while and comes back with a crumb, if there
# are any left. Where it goes and what it meets there is what the surface will
# add. How long that takes, and how fast food grows back, is all the colony's
# economy sees of it, and that much is here.
class_name Outside
extends RefCounted

# The keys this class reads from the "surface" section of data/tuning.json: those
# that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["food_source_count", "food_respawn_interval"]
const ZERO_OR_MORE: Array[String] = ["food_per_source", "time_outside_min", "time_outside_max"]
const WHOLE: Array[String] = ["food_source_count", "food_per_source"]


# One ant that is out there, and how long until it is back.
class Trip:
	var ant: Ant
	var seconds_left: float

	func _init(who: Ant, seconds: float) -> void:
		ant = who
		seconds_left = seconds


# The crumbs left at each food source.
var sources: Array[int] = []
# Every ant out there, in the order they left.
var trips: Array[Trip] = []
# How long the next empty source has been growing back, in seconds.
var regrowth := 0.0

var _food_per_source: int
var _food_respawn_interval: float
# How long an ant is out there: from the shortest to the longest, in seconds.
var _time_outside_min: float
var _time_outside_max: float


# Builds the outside from the "surface" tuning section, every source full.
# Returns null after push_error if anything is missing or out of range.
static func from_dict(surface_tuning: Dictionary) -> Outside:
	if not is_tuning_valid(surface_tuning):
		return null
	var outside := Outside.new()
	outside._take(surface_tuning)
	for i in range(int(surface_tuning["food_source_count"])):
		outside.sources.append(outside._food_per_source)
	return outside


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(surface_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("Outside", surface_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	if float(surface_tuning["time_outside_max"]) < float(surface_tuning["time_outside_min"]):
		push_error("Outside: time_outside_max must not be below time_outside_min.")
		return false
	return true


# Whether retune() would take these values: those from_dict() would, but with as
# many sources as there are. They are places, not a rate. Reports what is wrong.
func accepts(surface_tuning: Dictionary) -> bool:
	if not is_tuning_valid(surface_tuning):
		return false
	if int(surface_tuning["food_source_count"]) != sources.size():
		push_error("Outside: food_source_count cannot change while the world runs.")
		return false
	return true


# Takes new values between ticks (World.retune). Ants already out come back when
# they were going to. Refuses, changing nothing, what accepts() refuses. Returns
# whether the values were taken.
func retune(surface_tuning: Dictionary) -> bool:
	if not accepts(surface_tuning):
		return false
	_take(surface_tuning)
	return true


# Sends an ant out. It is back after a time drawn from `rng`.
func send(ant: Ant, rng: Rng) -> void:
	trips.append(Trip.new(ant, rng.float_between(_time_outside_min, _time_outside_max)))


# One tick of `dt` seconds. Returns the ants that come back on it, in the order
# they left, each carrying a crumb if it found one.
func update(dt: float, rng: Rng) -> Array[Ant]:
	_regrow(dt)
	var back: Array[Ant] = []
	var still_out: Array[Trip] = []
	for trip in trips:
		trip.seconds_left -= dt
		if trip.seconds_left > 0.0:
			still_out.append(trip)
			continue
		if _take_crumb(rng):
			trip.ant.carried = Ant.Carried.FOOD
		back.append(trip.ant)
	trips = still_out
	return back


# Takes away an ant that will not be coming back. Returns whether it was out there
# at all.
func lose(ant: Ant) -> bool:
	for i in range(trips.size()):
		if trips[i].ant == ant:
			trips.remove_at(i)
			return true
	return false


func crumbs_left() -> int:
	var crumbs := 0
	for source in sources:
		crumbs += source
	return crumbs


# Food grows back one empty source at a time: every food_respawn_interval seconds
# one of them is full again, however many are empty. So that interval alone caps
# what the outside yields, whatever the number of ants looking.
func _regrow(dt: float) -> void:
	var empty := sources.find(0)
	if empty < 0:
		return
	regrowth += dt
	if regrowth >= _food_respawn_interval:
		regrowth = 0.0
		sources[empty] = _food_per_source


# Takes a crumb from one of the sources that have any. Which one an ant comes
# across is chance. Returns whether there was one to take.
func _take_crumb(rng: Rng) -> bool:
	var stocked: Array[int] = []
	for i in range(sources.size()):
		if sources[i] > 0:
			stocked.append(i)
	if stocked.is_empty():
		return false
	sources[stocked[rng.int_between(0, stocked.size() - 1)]] -= 1
	return true


func _take(surface_tuning: Dictionary) -> void:
	_food_per_source = int(surface_tuning["food_per_source"])
	_food_respawn_interval = float(surface_tuning["food_respawn_interval"])
	_time_outside_min = float(surface_tuning["time_outside_min"])
	_time_outside_max = float(surface_tuning["time_outside_max"])
