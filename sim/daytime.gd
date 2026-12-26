# sim/daytime.gd
# Day and night (DESIGN.md §10.4). At night few ants go out, and those that are out see less far.
# The worm is about more than by day, as real blind snakes are.
class_name Daytime
extends RefCounted

# The keys this class reads from the "day" section of data/tuning.json: those that must be above
# 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["length", "worms_at_night"]
const ZERO_OR_MORE: Array[String] = ["night_share", "begins_at", "outings_at_night", "sight_at_night"]
# How long it takes to get dark, and light again, from the middle of it to either end, as a share
# of a whole day.
const TWILIGHT := 0.05

# How far the day has got, from 0 at sunrise to 1 at the next.
var hour := 0.0
# How many times the sun has risen since the beginning.
var days := 0

# How long a day is with its night, in seconds, or 0 if it never gets dark. And how much of it is
# night, as a share.
var length := 0.0
var night_share := 0.0
# How many ants go out in the dark, and how far they see there, as shares of what they do by day.
# And how many times as likely a worm is to come.
var outings_at_night := 1.0
var sight_at_night := 1.0
var worms_at_night := 1.0


# Reads and checks the "day" tuning section. Returns null after push_error if anything is missing
# or out of range. Without a section it is always day.
static func from_dict(day_tuning: Dictionary) -> Daytime:
	if not is_tuning_valid(day_tuning):
		return null
	var daytime := Daytime.new()
	daytime.retune(day_tuning)
	if not day_tuning.is_empty():
		daytime.hour = fposmod(float(day_tuning["begins_at"]), 1.0)
	return daytime


static func is_tuning_valid(day_tuning: Dictionary) -> bool:
	if day_tuning.is_empty():
		return true
	if not TuningCheck.passes("Daytime", day_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return false
	if float(day_tuning["night_share"]) > 0.8:
		push_error("Daytime: night_share must be at most 0.8, got %s." % float(day_tuning["night_share"]))
		return false
	return true


# Takes new values between ticks. What time it is stays as it is.
func retune(day_tuning: Dictionary) -> void:
	if day_tuning.is_empty():
		return
	length = float(day_tuning["length"])
	night_share = float(day_tuning["night_share"])
	outings_at_night = float(day_tuning["outings_at_night"])
	sight_at_night = float(day_tuning["sight_at_night"])
	worms_at_night = float(day_tuning["worms_at_night"])


func update(dt: float) -> void:
	if length > 0.0:
		hour += dt / length
		if hour >= 1.0:
			hour -= 1.0
			days += 1


# How dark it is outside, from 0 by day to 1 at night.
func darkness() -> float:
	if length <= 0.0 or night_share <= 0.0:
		return 0.0
	var sunset := 1.0 - night_share
	return smoothstep(sunset - TWILIGHT, sunset + TWILIGHT, hour) * (1.0 - smoothstep(1.0 - TWILIGHT, 1.0 + TWILIGHT, hour)) \
		+ (1.0 - smoothstep(-TWILIGHT, TWILIGHT, hour))


# How far the sun has got across the sky, or at night the moon, from 0 to 1.
func way_across() -> float:
	var sunset := 1.0 - night_share
	return hour / sunset if hour < sunset else (hour - sunset) / maxf(night_share, 0.01)


func is_night() -> bool:
	return length > 0.0 and hour >= 1.0 - night_share


# How fast the time until the next worm goes by. On average over a day that is as fast as ever.
func pace_of_worms() -> float:
	return lerpf(1.0, worms_at_night, darkness()) / (1.0 + night_share * (worms_at_night - 1.0))
