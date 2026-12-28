# sim/seasons.gd
# The year (DESIGN.md §10.6). A season is one day with its night, and each is different. In spring it rains often.
# Summer is dry and full of insects. In autumn there is more to gather than ever, above all what keeps. And in
# winter snow lies on everything: nothing grows, nobody goes out, no worm comes, and the colony lives on what it
# has stored.
class_name Seasons
extends RefCounted

enum Season { SPRING, SUMMER, AUTUMN, WINTER }

# The keys this class reads from the "seasons" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["days", "winter_speed"]
const ZERO_OR_MORE: Array[String] = ["begins_in", "spring_rain", "summer_rain", "autumn_rain", "winter_snow", "spring_growth", "summer_insects", "autumn_growth",
	"winter_hunger", "cold_drains", "winter_growth", "winter_ages"]
# How much of a season goes by while it turns into the next one.
const GOES_OVER := 0.12
# How long a day is if there is no day and night, in seconds.
const DAY := 600.0
# How long it takes until snow lies everywhere, and until it has melted, in seconds. And how much that is like
# rain while it melts.
const SNOWS_IN := 45.0
const MELTS_IN := 70.0
const MELT := 0.3
# Every so many seconds another crumb of what lies outside is gone under the snow.
const COVERED_EVERY := 4.0
# How much likelier each kind of food (Crumb.Kind) is to be what grows, for every season.
const GROWS: Array[Array] = [
	[1.4, 0.3, 0.2, 0.3, 0.4, 1.0],
	[1.2, 1.0, 0.3, 2.2, 0.4, 1.0],
	[0.8, 1.6, 2.4, 0.7, 1.8, 0.8],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0]]

# Whether there are any seasons at all: without the section it is always as it used to be.
var is_on := false
# How far the year has got, from 0 at the beginning of spring to 4 at the next. And how much snow lies, from 0 to
# 1.
var year := 0.0
var snow := 0.0

# How many days a season lasts, and which one a new colony begins in, as a number from 0 for spring.
var days := 1.0
var begins_in := 0.0
# How often it rains or snows in each, as a share of the usual.
var spring_rain := 1.0
var summer_rain := 1.0
var autumn_rain := 1.0
var winter_snow := 1.0
# How fast food grows back in spring and in autumn, and insects and drops come in summer, as shares of the usual.
var spring_growth := 1.0
var summer_insects := 1.0
var autumn_growth := 1.0
# How fast ants get hungry in winter, at home and outside in the snow, and how fast they walk there, as shares of
# the usual.
var winter_hunger := 1.0
var cold_drains := 1.0
var winter_speed := 1.0
# How fast the brood grows in winter, and gets hungry, and how fast ants grow old, as shares of the usual.
var winter_growth := 1.0
var winter_ages := 1.0

# How long a day is now, in seconds.
var day_length := DAY
# How many seasons have been skipped, for trying things out.
var skipped := 0
# If there is no day and night: how many days have gone by.
var _clock := 0.0
var _covered := 0.0


# Reads and checks the "seasons" tuning section. Returns null after push_error if anything is missing or out of
# range.
static func from_dict(season_tuning: Dictionary) -> Seasons:
	if not is_tuning_valid(season_tuning):
		return null
	var seasons := Seasons.new()
	seasons.retune(season_tuning)
	seasons.year = seasons.begins_in
	return seasons


static func is_tuning_valid(season_tuning: Dictionary) -> bool:
	return season_tuning.is_empty() or TuningCheck.passes("Seasons", season_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(season_tuning: Dictionary) -> void:
	is_on = not season_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(season_tuning[key]))


# One tick of `dt` seconds. The seasons change at sunrise.
func update(world: World, dt: float) -> void:
	if not is_on:
		return
	_clock += dt / DAY
	var gone := world.daytime.days + world.daytime.hour if world.daytime.length > 0.0 else _clock
	day_length = world.daytime.length if world.daytime.length > 0.0 else DAY
	year = fposmod(begins_in + skipped + gone / days, 4.0)
	var is_cold := is_winter()
	snow = move_toward(snow, 1.0 if is_cold else 0.0, dt / (SNOWS_IN if is_cold else MELTS_IN))
	world.surface.pace = lerpf(1.0, winter_speed, snow)
	world.surface.is_winter = is_cold
	for kind in range(world.surface.pulls.size()):
		var pull := 0.0
		for season in range(4):
			pull += share(season) * float(GROWS[season][kind])
		world.surface.pulls[kind] = pull
	if is_cold and not world.is_guest:
		_cover(world, dt)


# Goes on to the next season at once, at the same time of its day.
func skip() -> void:
	skipped += 1


# How much of this season there is now, from 0 to 1. While one turns into the next both have a share, and all
# four together are always 1.
func share(season: int) -> float:
	var off := absf(fposmod(year - season - 0.5 + 2.0, 4.0) - 2.0)
	return 1.0 - smoothstep(0.5 - GOES_OVER / 2.0, 0.5 + GOES_OVER / 2.0, off)


# The one that it is now.
func current() -> Season:
	return floori(year) as Season


func is_winter() -> bool:
	return is_on and share(Season.WINTER) > 0.5


# How far winter keeps everybody at home, from 0 to 1.
func cold() -> float:
	return share(Season.WINTER) if is_on else 0.0


# In spring and in summer young queens fly.
func is_warm() -> bool:
	return not is_on or share(Season.SPRING) + share(Season.SUMMER) > 0.5


# How often it rains or snows now, as a share of the usual.
func rain() -> float:
	return _mix(spring_rain, summer_rain, autumn_rain, winter_snow)


# How fast food grows back, and how fast insects and drops come, as shares of the usual.
func growth() -> float:
	return _mix(spring_growth, 1.0, autumn_growth, 0.0)


func insects() -> float:
	return _mix(1.0, summer_insects, 1.0, 0.0)


# How fast an ant gets hungry, as a share of the usual, at home and outside.
func hunger(is_outside: bool) -> float:
	return lerpf(1.0, cold_drains if is_outside else winter_hunger, cold())


# How fast the brood gets on, and how fast ants grow old, as shares of the usual.
func brood_pace() -> float:
	return lerpf(1.0, winter_growth, cold())


func ages() -> float:
	return lerpf(1.0, winter_ages, cold())


# For how much longer it is this season, in seconds.
func left() -> float:
	return (floorf(year) + 1.0 - year) * days * day_length


# How much water comes from the snow, as a share of what a hard rain brings.
func melt() -> float:
	return MELT if is_on and snow > 0.0 and not is_winter() else 0.0


func _mix(spring: float, summer: float, autumn: float, winter: float) -> float:
	if not is_on:
		return 1.0
	return share(Season.SPRING) * spring + share(Season.SUMMER) * summer + share(Season.AUTUMN) * autumn + share(Season.WINTER) * winter


# What still lies outside disappears under the snow, crumb by crumb. Berries, mushrooms and bread rot there, and sweet drops
# are gone.
func _cover(world: World, dt: float) -> void:
	_covered += dt
	if _covered < COVERED_EVERY:
		return
	_covered = 0.0
	for source in world.surface.sources + world.surface.drops:
		# What keeps is still there in spring, and can be dug out (Snow).
		if not world.snow().is_on or Crumb.is_fresh(source.kind) or source in world.surface.drops:
			source.crumbs = maxi(source.crumbs - 1, 0)
	if snow >= 1.0:
		for insect: Insect in world.surface.insects.duplicate():
			# Not one that somebody is just dragging home.
			if not world.surface.ants.any(func(ant: Ant) -> bool: return ant.insect_id == insect.id):
				world.surface.insects.erase(insect)
				break
