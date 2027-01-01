# sim/rivals.gd
# Another colony on the same land (DESIGN.md §15.10). It has a nest of its own far out, ants, a queen and trails, and lives as yours does: it is a World as well, on the
# Land of yours. Its ants are black too, and only smell wrong. What happens when ants of both meet is in Brawl.
#
# How strong it is is up to chance: what its ants bring home is worth more or less to it. So one rival colony stays small, and another grows faster than yours.
#
# When their queen is dead their colony dies out. In the next summer, when young queens fly, one lands there and begins anew, with nobody but herself.
#
# For two there has to be more room. So the land is wider in such a game, with as much on every piece of it as otherwise, and your nest is not in the middle.
class_name Rivals
extends RefCounted

# The keys this class reads from the "rivals" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["land_wider", "distance", "yields_least", "yields_most", "smelled_from", "calls_from", "worker_bite", "soldier_bite", "soldier_counts", "bolder_at_home", "heals_in",
	"held_speed", "tugs_to_free", "queen_lasts", "dares_inside", "worms_sooner", "settles_in", "settles_without_seasons", "fill_time", "fill_slides_in", "fill_holds"]
const ZERO_OR_MORE: Array[String] = ["runs_below", "brawls_from", "dazed_for", "trails_smell", "fill_by_tile"]
# Their seed comes from that of your colony, by this.
const NEXT_SEED := 313_007
# What there is more of on wider land: the section, the key, and whether it is a whole number.
const MORE_OF: Array[Array] = [["surface", "food_source_count"], ["surface", "stone_count"], ["surface", "twig_count"], ["plants", "wild"], ["plants", "wild_flowers"], ["litter", "sticks"], ["paving", "pebbles"],
	["aphids", "wild"], ["weather", "puddles"], ["foods", "drop_count"], ["foods", "insect_count"]]
# And what comes back sooner, because two colonies live on it.
const SOONER: Array[Array] = [["surface", "food_respawn_interval"], ["foods", "drop_interval"], ["foods", "insect_interval"]]
# And the worm, which has two nests to go to.
const WORM_SOONER: Array[String] = ["spawn_interval", "spawn_interval_min"]
# The section of data/tuning.json with what a young queen begins with who settles there later, once her first workers are out. Its values take the place of those in the sections of the same name.
const SETTLERS_START := "settlers_start"
# So far from their hill and from the new one the player has to be for that, in tiles: nobody sees them come.
const OUT_OF_SIGHT := 34.0
# What WorldState leaves out: whoever takes a family up again hands it the tuning (retune()).
const NOT_KEPT: Array[String] = ["_tuning"]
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
var plugging := Plugging.new()
var raiding := Raiding.new()
var patrol := Patrol.new()
var border := Border.new()
# How well they do: 0 is the weakest that a rival colony can be, and 1 the strongest. What they bring home is worth more or less to them by that.
var luck := 0.5
var yields_least := 1.0
var yields_most := 1.0
# How much of the scent of trails smells as much to the worm as one ant.
var trails_smell := 0.0

# How many colonies have lived there so far, and how long it takes until the next one is there, in seconds, or below 0 as long as nobody is on the way.
var generation := 1
var settled_in := -1.0

# What is up to chance between the two.
var _chance: Rng
# The numbers for this land, those that settle() and retune() were given.
var _tuning := {}
var _season := -1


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
	for key in WORM_SOONER:
		value.call("worm", key, float((tuning.get("worm", {}) as Dictionary).get(key, 0.0)) * float(own["worms_sooner"]))
	value.call("surface", "width_tiles", roundf(float(tuning["surface"]["width_tiles"]) * wider))
	# Your nest is as far from the edge as otherwise, on the side where the land of a daughter would be (Kin).
	var share := 0.5 / wider
	wide["surface"]["nest_share"] = share if Kin.side_of(int(tuning["sim"]["default_seed"])) < 0 else 1.0 - share
	return wide


# They settle on the land of `host`, on the same day and with as many ants. `tuning` is that of the host. Null if anything is wrong with it: that has been reported.
static func settle(host: World, tuning: Dictionary, is_small := false) -> Rivals:
	var own: Dictionary = tuning.get("rivals", {})
	if own.is_empty() or not is_tuning_valid(own) or not Raiding.is_tuning_valid(tuning.get("raiding", {})) or not Patrol.is_tuning_valid(tuning.get("patrol", {})) or not Border.is_tuning_valid(tuning.get("border", {})):
		return null
	var chance := Rng.new(host.world_seed + NEXT_SEED)
	var rivals := Rivals.new()
	# Mostly somewhere in between.
	rivals.luck = (chance.next_float() + chance.next_float()) / 2.0
	var theirs := _tuning_of(tuning, host.world_seed)
	var whats_in := _choice_of(host, chance)
	rivals.world = World.from_dict(NestPlan.draw_up(host.world_seed + NEXT_SEED, is_small, theirs["nest_plan"], whats_in.ants == Choice.Ants.LEAF_CUTTERS), theirs, whats_in, host, _place_for_nest(host, float(own["distance"]), chance))
	if rivals.world == null:
		return null
	rivals._tuning = tuning
	rivals._take(own)
	rivals._chance = chance
	rivals.world.raids().comes = false
	rivals.introduce([host])
	return rivals


# Each colony knows which ants of the other are where its own are. `yours` are all nests of your colony on this land (Kin). As long as there is only one each has the very lists of the other, and otherwise those are put together
# anew whenever anybody may have gone in or out.
func introduce(yours: Array[World]) -> void:
	for one in yours:
		one.surface.others = world.surface.ants
		one.surface.others_entrances = world.nest.entrances
		one.nest.others = one.nest.visitors
		one.plugging = plugging
		one.abroad = world.nest.visitors
	world.nest.others = world.nest.visitors
	world.plugging = plugging
	if yours.size() == 1:
		world.surface.others = yours[0].surface.ants
		world.surface.others_entrances = yours[0].nest.entrances
		world.abroad = yours[0].nest.visitors
		return
	var ants: Array[Ant] = []
	var holes: Array[Entrance] = []
	var away: Array[Ant] = []
	for one in yours:
		ants.append_array(one.surface.ants)
		if not one.surface.is_wild:
			holes.append_array(one.nest.entrances)
		away.append_array(one.nest.visitors)
		var own: Array[Ant] = []
		for ant in world.nest.visitors:
			if ant.guest_of == one.nest_number:
				own.append(ant)
		one.abroad = own
	world.surface.others = ants
	world.surface.others_entrances = holes
	world.abroad = away


# Whether the player's ant is in their nest now.
func is_player_there(yours: World) -> bool:
	return world.nest.visitors.any(func(ant: Ant) -> bool: return ant.id == yours.possessed_id)


# Takes new values between ticks, for both (Kin). Returns whether they were taken.
func retune(tuning: Dictionary) -> bool:
	var own: Dictionary = tuning.get("rivals", {})
	if own.is_empty() or not is_tuning_valid(own) or not Raiding.is_tuning_valid(tuning.get("raiding", {})) or not Patrol.is_tuning_valid(tuning.get("patrol", {})) or not Border.is_tuning_valid(tuning.get("border", {})) or not world.retune(_tuning_of(tuning, world.world_seed - NEXT_SEED)):
		return false
	_tuning = tuning
	_take(own)
	if _chance == null:
		_chance = Rng.new(world.world_seed + 1)  # Until v0.11.4 the worm only ever came to you.
	return true


func _take(own: Dictionary) -> void:
	brawl.take(own)
	plugging.take(own)
	raiding.retune(_tuning.get("raiding", {}))
	patrol.retune(_tuning.get("patrol", {}))
	border.retune(_tuning.get("border", {}))
	brawl.border = border
	yields_least = float(own["yields_least"])
	yields_most = float(own["yields_most"])
	trails_smell = float(own["trails_smell"])
	world.colony.yields = lerpf(yields_least, yields_most, luck)


# What is in the game for them, which is the same as for you but for what they live on. In a game with leaf-cutters it is up to chance whether they are leaf-cutters too, and in any other they live on seeds and
# insects.
static func _choice_of(host: World, chance: Rng) -> Choice:
	var theirs := Choice.without(host.choice.left_out)
	theirs.ants = Choice.Ants.LEAF_CUTTERS if host.choice.ants == Choice.Ants.LEAF_CUTTERS and chance.next_float() < 0.5 else Choice.Ants.HARVESTERS
	return theirs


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
	# On land where nobody lives yet it goes by where a nest would be.
	var mine := surface.nest_at if surface.is_wild else surface.entrances[0].place
	var way := 1.0 if mine.x < surface.size.x / 2.0 else -1.0
	var place := Vector2.ZERO
	for i in range(MOST_TRIES):
		var y := surface.size.y * (0.5 + chance.float_between(-OFF_THE_MIDDLE, OFF_THE_MIDDLE))
		place = Vector2(clampf(mine.x + way * (distance + chance.float_between(-4.0, 4.0)), SurfaceSim.EDGE_MARGIN * 4.0, surface.size.x - SurfaceSim.EDGE_MARGIN * 4.0), y)
		if surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(place, CLEAR_OF_ROOTS)):
			break
	return place


# One tick of theirs, after yours has had its own, and then what happens between both. `yours` are all of your nests, and `home` is the one that the player's ant lives in. While that is in their nest `input` is for theirs.
func tick(yours: Array[World], home: World, input: TickInput) -> void:
	introduce(yours)
	world.weather().follow(yours[0].weather())  # It is the same sky.
	if not is_player_there(home):
		# None of them is the player's. Until v0.14 their first worker was, and when she came along on a raid the player went on as her (Visits).
		world.possessed_id = -1
	var told := input if is_player_there(home) else TickInput.away()
	told.send_season = input.send_season
	world.tick(told)
	if is_player_there(home):
		var before := Leading.find(home.possessed_id, home)
		var after := Leading.find(world.possessed_id, home)
		if before != after and before != null and after != null:
			home.leading().hand_over(before, after)
		home.possessed_id = world.possessed_id  # The player may go on as another one that has come along.
	var last := yours[-1]
	for one in yours:
		visits.update(one, world, 0, brawl, one == last)
	for one in yours:
		visits.update(world, one, 1, brawl)
	introduce(yours)
	border.update(yours, world, world.tick_seconds)
	brawl.update(yours, world, world.tick_seconds)
	for one in yours:
		one.leading().go_on_abroad(one, world, brawl, world.tick_seconds)
		world.leading().go_on_abroad(world, one, brawl, world.tick_seconds)
	for one in yours:
		plugging.update(one, world.tick_seconds)
	plugging.update(world, world.tick_seconds)
	# Those that somebody lives in. A young queen alone and a hole that has only been begun are of no interest to them.
	var lived_in: Array[World] = []
	for one in yours:
		if one.founding == null and not one.is_unsettled:
			lived_in.append(one)
	if lived_in.is_empty():
		return  # There is nobody yet whom they could look for (Kin.begin_alone).
	if input.send_scout or input.send_raid:
		raiding.hurry(world, input.send_raid)
	if patrol.rounds.is_empty() or _with_number(patrol.from_nest, lived_in) == null:
		patrol.from_nest = _nearest_of(lived_in).nest_number
	patrol.update(_with_number(patrol.from_nest, lived_in), world, border, raiding.from_day if raiding.is_on else INF, world.tick_seconds)
	if _with_number(raiding.against, lived_in) == null:
		raiding.call_off(world)
	if raiding.stage == Raiding.Stage.NOTHING:
		raiding.turn_against(_nearest_of(lived_in).nest_number)
	var against := _with_number(raiding.against, lived_in)
	raiding.update(against, world, plugging, visits.taken[0], _chance, world.tick_seconds, patrol, lived_in)
	for one in lived_in:
		raiding.keep_told(one.messenger(), against, world)
	_look_for_settlers(yours, home)


# Your nest that is nearest to theirs, and where somebody still lives if there is any.
func _nearest_of(yours: Array[World]) -> World:
	var from := world.surface.entrances[0].place
	var nearest: World = null
	var closest := INF
	for one in yours if yours.size() > 1 else [] as Array[World]:
		var far := one.surface.nearest_entrance(from).place.distance_to(from)
		if not one.colony.is_dead and far < closest:
			closest = far
			nearest = one
	return nearest if nearest != null else yours[0]


static func _with_number(number: int, yours: Array[World]) -> World:
	for one in yours:
		if one.nest_number == number:
			return one
	return null


# --- Others who settle there ------------------------------------------------------------------------

# Whoever has got rid of their queen has peace until the next summer. The last ants of the old colony are gone by then.
func _look_for_settlers(yours: Array[World], home: World) -> void:
	var seasons := yours[0].seasons()
	var season := int(seasons.current()) if seasons.is_on else -1
	var summer_begins := season == Seasons.Season.SUMMER and _season >= 0 and _season != season
	_season = season
	if not world.colony.is_queen_dead and not world.colony.is_dead:
		settled_in = -1.0
		return
	if settled_in < 0.0:
		if season < 0:
			settled_in = float(_tuning.get("rivals", {}).get("settles_without_seasons", INF))
		elif summer_begins:
			settled_in = float(_tuning.get("rivals", {}).get("settles_in", INF))
		return
	settled_in = maxf(settled_in - world.tick_seconds, 0.0)
	if settled_in <= 0.0 and not is_player_there(home):
		_settle_anew(yours, home)


# She has shut herself in and raised her first workers, and they open the nest now. It is another one than the old, close to it.
func _settle_anew(all: Array[World], home: World) -> void:
	var yours := all[0]
	var player := home.find_ant(home.possessed_id)
	var place := _place_for_nest(yours, float(_tuning["rivals"]["distance"]), _chance)
	if all.any(func(one: World) -> bool: return not one.surface.is_wild and one.surface.nearest_entrance(place).place.distance_to(place) < Founding.FROM_OTHERS):
		return  # Not that close to a nest of yours. She looks for another place on the next tick.
	if player != null and player.scene_id == SceneSim.SceneId.SURFACE and minf(player.position.distance_to(place), player.position.distance_to(world.surface.entrances[0].place)) < OUT_OF_SIGHT:
		return  # Later. Somebody would see it.
	var theirs := _tuning_of(_tuning, yours.world_seed + NEXT_SEED * generation)
	for section: String in _tuning.get(SETTLERS_START, {}):
		if _tuning[SETTLERS_START][section] is Dictionary and theirs.has(section):
			theirs[section] = (theirs[section] as Dictionary).merged(_tuning[SETTLERS_START][section], true)
	var whats_in := _choice_of(yours, _chance)
	var settlers := World.from_dict(NestPlan.draw_up(int(theirs["sim"]["default_seed"]), true, theirs["nest_plan"], whats_in.ants == Choice.Ants.LEAF_CUTTERS), theirs, whats_in, yours, place, world.next_ant_id())
	if settlers == null:
		settled_in = INF  # It has been reported.
		return
	generation += 1
	luck = (_chance.next_float() + _chance.next_float()) / 2.0
	settlers.daytime.hour = yours.daytime.hour
	settlers.daytime.days = yours.daytime.days
	settlers.seasons().snow = yours.seasons().snow
	settlers.seasons().skipped = yours.seasons().skipped
	settlers.raids().comes = false
	if world.raids().is_about():
		world.raids().give_back(yours.raids())
	for ant in world.surface.ants:
		for insect in yours.surface.insects:
			if insect.id == ant.insect_id:
				insect.holders = maxi(insect.holders - 1, 0)
	world = settlers
	raiding = Raiding.new()
	settled_in = -1.0
	_take(_tuning["rivals"])
	introduce(all)
