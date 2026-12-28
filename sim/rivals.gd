# sim/rivals.gd
# Another colony on the same land (DESIGN.md §15.10). It has a nest of its own far out, ants, a queen and trails, and lives as yours does: it is a World as well, on the
# Land of yours. Its ants are black too, and only smell wrong. What happens when ants of both meet is in Brawl.
#
# How strong it is is up to chance: what its ants bring home is worth more or less to it. So one rival colony stays small, and another grows faster than yours.
#
# For two there has to be more room. So the land is wider in such a game, with as much on every piece of it as otherwise, and your nest is not in the middle.
class_name Rivals
extends RefCounted

# The keys this class reads from the "rivals" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["land_wider", "distance", "yields_least", "yields_most", "smelled_from", "calls_from", "worker_bite", "soldier_bite", "soldier_counts", "bolder_at_home", "heals_in",
	"held_speed", "tugs_to_free", "queen_lasts"]
const ZERO_OR_MORE: Array[String] = ["keeps_off", "runs_below", "brawls_from", "dazed_for"]
# Their seed comes from that of your colony, by this.
const NEXT_SEED := 313_007
# What there is more of on wider land: the section, the key, and whether it is a whole number.
const MORE_OF: Array[Array] = [["surface", "food_source_count"], ["surface", "stone_count"], ["surface", "twig_count"], ["plants", "wild"], ["plants", "wild_flowers"], ["litter", "sticks"], ["paving", "pebbles"],
	["aphids", "wild"], ["weather", "puddles"], ["foods", "drop_count"], ["foods", "insect_count"]]
# And what comes back sooner, because two colonies live on it.
const SOONER: Array[Array] = [["surface", "food_respawn_interval"], ["foods", "drop_interval"], ["foods", "insect_interval"]]
# What they leave alone.
const WITHOUT: Array[String] = ["thieves", "aphids", "resin", "kin"]
# How far up or down from the middle of the land their nest may be, as a share of its height, how clear of roots, in tiles, and how often to look for such a place.
const OFF_THE_MIDDLE := 0.16
const CLEAR_OF_ROOTS := 6.0
const MOST_TRIES := 60

# Their colony.
var world: World
var brawl := Brawl.new()
var visits := Visits.new()
# How well they do: 0 is the weakest that a rival colony can be, and 1 the strongest. What they bring home is worth more or less to them by that.
var luck := 0.5
var yields_least := 1.0
var yields_most := 1.0


# Whether `rivals_tuning` can be used. Reports what is wrong with it. Without a section of its own there are none.
static func is_tuning_valid(rivals_tuning: Dictionary) -> bool:
	return rivals_tuning.is_empty() or TuningCheck.passes("Rivals", rivals_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# The numbers for land on which two colonies live, or `tuning` itself if there is only one. What was passed in stays as it is.
static func widened(tuning: Dictionary) -> Dictionary:
	var own: Dictionary = tuning.get("rivals", {})
	if own.is_empty() or not is_tuning_valid(own):
		return tuning
	var wider := float(own["land_wider"])
	var wide := tuning.duplicate()
	var changed := {}
	var value := func(section: String, key: String, to: float) -> void:
		if not wide.has(section) or not (wide[section] as Dictionary).has(key):
			return
		if not changed.has(section):
			changed[section] = true
			wide[section] = (wide[section] as Dictionary).duplicate()
		wide[section][key] = to
	for more in MORE_OF:
		value.call(more[0], more[1], roundf(float((tuning.get(more[0], {}) as Dictionary).get(more[1], 0.0)) * wider))
	for sooner in SOONER:
		value.call(sooner[0], sooner[1], float((tuning.get(sooner[0], {}) as Dictionary).get(sooner[1], 0.0)) / 2.0)
	value.call("surface", "width_tiles", roundf(float(tuning["surface"]["width_tiles"]) * wider))
	# Your nest is as far from the edge as otherwise, on the side where the land of a daughter would be (Kin).
	var share := 0.5 / wider
	wide["surface"]["nest_share"] = share if Kin.side_of(int(tuning["sim"]["default_seed"])) < 0 else 1.0 - share
	return wide


# They settle on the land of `host`, on the same day and with as many ants. `tuning` is that of the host. Null if anything is wrong with it: that has been reported.
static func settle(host: World, tuning: Dictionary, is_small := false) -> Rivals:
	var own: Dictionary = tuning.get("rivals", {})
	if own.is_empty() or not is_tuning_valid(own):
		return null
	var chance := Rng.new(host.world_seed + NEXT_SEED)
	var rivals := Rivals.new()
	# Mostly somewhere in between.
	rivals.luck = (chance.next_float() + chance.next_float()) / 2.0
	var theirs := _tuning_of(tuning, host.world_seed)
	rivals.world = World.from_dict(NestPlan.draw_up(host.world_seed + NEXT_SEED, is_small, theirs["nest_plan"]), theirs, host.choice, host, _place_for_nest(host, float(own["distance"]), chance))
	if rivals.world == null:
		return null
	rivals._take(own)
	rivals.world.raids().comes = false
	rivals.introduce(host)
	return rivals


# Each colony knows which ants of the other are where its own are.
func introduce(yours: World) -> void:
	for pair: Array in [[yours, world], [world, yours]]:
		var own: World = pair[0]
		var other: World = pair[1]
		own.surface.others = other.surface.ants
		own.surface.others_entrances = other.nest.entrances
		own.nest.others = own.nest.visitors
		own.abroad = other.nest.visitors


# Whether the player's ant is in their nest now.
func is_player_there(yours: World) -> bool:
	return world.nest.visitors.any(func(ant: Ant) -> bool: return ant.id == yours.possessed_id)


# Takes new values between ticks, for both (Kin). Returns whether they were taken.
func retune(tuning: Dictionary) -> bool:
	var own: Dictionary = tuning.get("rivals", {})
	if own.is_empty() or not is_tuning_valid(own) or not world.retune(_tuning_of(tuning, world.world_seed - NEXT_SEED)):
		return false
	_take(own)
	return true


func _take(own: Dictionary) -> void:
	brawl.take(own)
	yields_least = float(own["yields_least"])
	yields_most = float(own["yields_most"])
	world.colony.yields = lerpf(yields_least, yields_most, luck)


static func _tuning_of(tuning: Dictionary, host_seed: int) -> Dictionary:
	var theirs := tuning.duplicate()
	for section in WITHOUT:
		theirs.erase(section)
	theirs["sim"] = (tuning["sim"] as Dictionary).duplicate()
	theirs["sim"]["default_seed"] = host_seed + NEXT_SEED
	return theirs


# As far away as the tuning says, on the side where there is more land, and not on the roots of a tree.
static func _place_for_nest(host: World, distance: float, chance: Rng) -> Vector2:
	var surface := host.surface
	var mine := surface.entrances[0].place
	var way := 1.0 if mine.x < surface.size.x / 2.0 else -1.0
	var place := Vector2.ZERO
	for i in range(MOST_TRIES):
		var y := surface.size.y * (0.5 + chance.float_between(-OFF_THE_MIDDLE, OFF_THE_MIDDLE))
		place = Vector2(clampf(mine.x + way * (distance + chance.float_between(-4.0, 4.0)), SurfaceSim.EDGE_MARGIN * 4.0, surface.size.x - SurfaceSim.EDGE_MARGIN * 4.0), y)
		if surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(place, CLEAR_OF_ROOTS)):
			break
	return place


# One tick of theirs, after yours has had its own, and then what happens between both. While the player's ant is in their nest `input` is for theirs.
func tick(yours: World, input: TickInput) -> void:
	world.weather().follow(yours.weather())  # It is the same sky.
	var told := input if is_player_there(yours) else TickInput.away()
	told.send_season = input.send_season
	world.tick(told)
	if is_player_there(yours):
		yours.possessed_id = world.possessed_id  # The player may go on as another one that has come along.
	visits.update(yours, world, 0, brawl)
	visits.update(world, yours, 1, brawl)
	brawl.update(yours, world, world.tick_seconds)
