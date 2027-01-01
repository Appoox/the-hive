# sim/world.gd
# The whole simulation: every scene, the one seeded RNG, the event list and the
# fixed tick (DESIGN.md §2.5, §3, §15 item 7).
#
# game/ builds one World, calls tick() once per physics tick at tick_hz
# (DESIGN.md §3.1), and drains the events afterwards (CLAUDE.md hard rule 2).
# That is the whole interface: the sim never calls out, so it runs the same
# headless in sim_tests/ as in the game.
#
# In it a whole colony lives in the nest and forages on the surface. One of its workers
# is the player's (§7.4): each tick's TickInput steers it, or says that the player is
# away. Then it lives as the others do, and the colony is left to itself (§12).
class_name World
extends RefCounted

# The keys this class reads from the "sim" section of data/tuning.json.
const SIM_KEYS: Array[String] = ["tick_hz", "default_seed"]
# What WorldState leaves out: whoever shows the world has been told of these.
const NOT_KEPT: Array[String] = ["_events", "_heard", "abroad", "leaving", "plugging", "commuting", "yours_elsewhere", "you_live_in", "worm_is_with"]
# The places a nest map must have, each as [x, y] in tiles. Ants are put on the surface
# nearest the point.
const PLACES: Array[String] = ["ant_start", "entrance", "granary", "nursery", "queen"]
# How long an ant stands at the heap to lay its crumb down, in seconds, before it goes off again.
const LAYS_DOWN_FOR := 0.4
# How much of their lives the first ants have behind them, the youngest and the oldest, as shares.
# A new entrance that is no further than this from where a worm has opened the ground is the worm's, in tiles.
const HOLE_IS_THERE := 1.5
# If a hole falls in it is told of at places no closer to each other than this, in tiles.
const TOLD_APART := 1.5
const FIRST_AGES := Vector2(0.05, 0.25)
# Ants of other colonies have ids from here on down. -1 is nobody.
const FIRST_STRANGER := -2
# And those of a colony that lives on the land of this one, from here on up, so that no two ants on it have the same.
const FIRST_OF_GUESTS := 1_000_000
# The other nests of the first colony begin with this one's multiples, in the order in which they have been founded (Kin). So nobody has the same id twice, and an ant keeps its own when it moves.
const FIRST_OF_KIN := 100_000

# How many tugs of the thumb wait at most until they count (Brawl).
const MOST_TUGS_DUE := 6
# Once in so many ticks it is counted how many workers and soldiers there are (Colony.count_castes).
const COUNTS_EVERY := 20

# Ticks per second, and the seconds one tick advances. Every rate in the sim is
# per second and multiplied by tick_seconds, so this is the only place the tick
# rate enters the simulation. game/ must call tick() at exactly tick_hz
# (DESIGN.md §2.6); it reads tick_hz from here to check that.
var tick_hz: int
var tick_seconds: float
# How many ticks of the usual length the next one stands for. In a nest where nobody looks it is 2 (Kin), so that such a nest costs only half as much. Whatever does
# something on every so-and-so-manieth tick asks is_every(), and not tick_count itself.
var stride := 1:
	set(ticks):
		stride = ticks
		tick_seconds = stride / float(tick_hz)
# The seed this world started from, for the debug display (DESIGN.md §3.2).
var world_seed: int
# Ticks run so far. With the seed it names a moment: "seed 8471, tick 3300".
var tick_count := 0
# Every scene, at the index of its SceneId. Each step of the tick runs across them in
# this order.
var scenes: Array[SceneSim] = []
# The same two by name.
var nest: NestSim
var surface: SurfaceSim
# Whether this colony lives on the land of another World (Rivals). That one lets everything outside grow and wither then, and this one only has its own ants there.
var is_guest := false
# Whether it is another nest of that very colony, and no rival, and which one, counted from 1 (Kin). Its ants use the same trails outside. As long as only a hole has been dug for it, and nobody lives here yet, it is
# unsettled.
var is_kin := false
var nest_number := 0
var is_unsettled := false
# How many ticks this one is ahead of the others, because its last one stood for more than one (stride).
var ahead := 0
# The ants of this colony that are in the nest of the other one on this land. It is their very list of visitors (Rivals). And visitors here that have just got to an entrance and want to get out.
var abroad: Array[Ant] = []
# How ants fill the holes of the other colony on this land with earth, or null if there is none (Rivals).
var plugging: Plugging
# Where the ants go that are on their way to another nest of this colony, or null if there can be no other (Kin). An ant of this one that wants to begin another nest where it stands: its id, or -1. And the
# player's ant, if that lives in another nest of this colony now.
var commuting: Commuting
var wants_nest := -1
var yours_elsewhere: Ant
# And that nest, or null if the player's ant lives in this one.
var you_live_in: World
# The other nest of this colony that the worm of this land is after now, or null. Outside everybody of the colony deals with it.
var worm_is_with: World
# How long it takes to break the ground open for another nest on foot, in seconds.
var breaks_in := 5.0
var leaving: Array[Ant] = []
# The worker that is the player's, or -1 while there is none alive.
var possessed_id := -1
# Whom the player was before the queen, as an id, or -1: the way back from her leads there.
var left_for_queen := -1
# The colony: its food, its brood and what the queen does.
var colony: Colony
# What time of the day it is.
var daytime: Daytime
# From how many ants on the queen raises young queens, and how many she still is to (Kin). How many
# have flown off and have no nest of their own yet, and in a family from before v0.14 on which side of the ground that of the other nest lies.
var queens_from := 0
var queens_wanted := 0
var flown := 0
var kin_side := 1
# How many have died on their flight, or before they had a nest, and how many of those Kin has taken note of.
var queens_lost := 0
var queens_lost_noted := 0
# The colony raises none before this day, as days since it began.
var queens_from_day := 0.0
# What will be told about it when it is over.
var chronicle := Chronicle.new()
# What is in this game. That stays as it is until the end.
var choice := Choice.new()
# If a young queen is still to found a nest here: how far she has got. Then there is no colony yet, and no worm and no thieves come. Else null.
var founding: Founding
# Once there is one, the rest of the first brood of the queen who has founded it, as long as there is any or she still has something of her own to give. Else null.
var first_brood: Founding

var _movement: Movement
var _foraging: Foraging
var _hauling: Hauling
var _digging: Digging
var _brood: Brood
var _handling: Handling
var _alarm: Alarm
var _raids: Raids
var _defence: Defence
var _messenger: Messenger
var _nursing: Nursing
var _thieves: Thieves
var _swarming: Swarming
var _eating: Eating
var _foods: Foods
var _weather: Weather
var _shower: Shower
var _swimming: Swimming
var _hoarding: Hoarding
var _rearing: Rearing
var _fat: Fat
var _rest := Rest.new()
var _seasons: Seasons
var _frost: Frost
var _snow: Snow
var _wintering := Wintering.new()
var _waste: Waste
var _paving: Paving
var _clay: Clay
var _walling: Walling
var _resin: Resin
var _climbing: Climbing
var _sharing: Sharing
var _cutting: Cutting
var _nectar: Nectar
var _aphids: Aphids
var _roof: Roof
var _garden := Garden.new()
var _harvest := Harvest.new()
var _leading: Leading
var _closing: Closing
# Private, so nothing in game/ can draw from it and change the run
# (CLAUDE.md hard rule 3). Its state is readable through rng_state().
var _rng: Rng
var _events: Array[SimEvent] = []
# Of so many of those the chronicle has heard.
var _heard := 0
var _next_ant_id := 0
var _next_stranger_id := FIRST_STRANGER


# Builds a world from the parsed nest map and the whole parsed tuning.json.
# sim/ never reads files (CLAUDE.md hard rule 1), so game/ or a test parses
# them and passes them in; this never reads the "presentation" and "input" sections.
# Returns null after push_error if anything is missing or malformed.
#
# `whats_in` is what the player has chosen to be in this game. Without it that is everything.
#
# With a `host` this is another colony on the land of that one, and `lives_at` is where its first entrance is there (Rivals). With a `kin_number` it is another nest of the very same colony (Kin).
static func from_dict(nest_map: Dictionary, tuning: Dictionary, whats_in: Choice = null, host: World = null, lives_at := Vector2.ZERO, first_id := 0, kin_number := 0) -> World:
	if whats_in != null:
		tuning = whats_in.applied_to(tuning)
	for key in PLACES:
		if not _has_place(nest_map, key):
			return null
	var sim_tuning: Dictionary = tuning.get("sim", {})
	if not _is_sim_tuning_valid(sim_tuning):
		return null
	var world := World.new()
	if whats_in != null:
		world.choice = whats_in
	world.tick_hz = int(sim_tuning["tick_hz"])
	world.tick_seconds = 1.0 / world.tick_hz
	world.world_seed = int(sim_tuning["default_seed"])
	world._rng = Rng.new(world.world_seed)
	world.is_guest = host != null
	world.is_kin = kin_number > 0
	world.nest_number = kin_number
	if world.is_kin:
		world._next_ant_id = kin_number * FIRST_OF_KIN
	elif world.is_guest:
		world._next_ant_id = maxi(first_id, FIRST_OF_GUESTS)
	var queens_id := world._next_ant_id + Queen.IDS_FROM

	# Each of these reports what is wrong with its own part.
	var terrain_tuning: Dictionary = tuning.get("terrain", {})
	var pheromone_tuning: Dictionary = tuning.get("pheromone", {})
	var terrain := Terrain.from_dict(nest_map, terrain_tuning)
	if terrain == null:
		return null
	world._movement = Movement.from_dict(tuning.get("movement", {}), terrain_tuning)
	if world._movement == null:
		return null
	world._foraging = Foraging.from_dict(tuning.get("foraging", {}), pheromone_tuning)
	if world._foraging == null:
		return null
	world._hauling = Hauling.from_dict(tuning.get("nestwork", {}), terrain_tuning)
	if world._hauling == null:
		return null
	world._digging = Digging.from_dict(tuning["nestwork"])
	if world._digging == null:
		return null
	world._handling = Handling.from_dict(tuning.get("foraging", {}))
	if world._handling == null:
		return null
	world._brood = Brood.new()
	world._nursing = Nursing.new()
	world._swarming = Swarming.from_dict(tuning.get("flight", {}))
	world._alarm = Alarm.from_dict(pheromone_tuning)
	world._raids = Raids.from_dict(tuning.get("worm", {}), tuning.get("combat", {}))
	if world._raids != null:
		world._raids.comes = world.choice.has(Choice.Of.WORM)
	world._defence = Defence.from_dict(tuning.get("combat", {})) if world._raids != null else null
	world._messenger = Messenger.from_dict(tuning.get("combat", {})) if world._defence != null else null
	world._closing = Closing.from_dict(tuning["nestwork"])
	if world._alarm == null or world._messenger == null or world._closing == null or world._swarming == null \
			or not Founding.is_tuning_valid(tuning.get("founding", {})):
		return null
	world.colony = Colony.from_dict(tuning.get("colony", {}))
	if world.colony == null:
		return null
	world.daytime = Daytime.from_dict(tuning.get("day", {}))
	world._thieves = Thieves.from_dict(tuning.get("thieves", {}))
	world._eating = Eating.from_dict(tuning.get("eating", {}))
	world._foods = Foods.from_dict(tuning.get("foods", {}))
	world._weather = Weather.from_dict(tuning.get("weather", {}))
	world._shower = Shower.from_dict(tuning.get("shower", {}))
	world._swimming = Swimming.from_dict(tuning.get("swimming", {}))
	world._hoarding = Hoarding.from_dict(tuning.get("hoarding", {}))
	world._rearing = Rearing.from_dict(tuning.get("rearing", {}))
	world._fat = Fat.from_dict(tuning.get("fat", {}))
	world._seasons = Seasons.from_dict(tuning.get("seasons", {}))
	world._frost = Frost.from_dict(tuning.get("frost", {}))
	world._snow = Snow.from_dict(tuning.get("snow", {}))
	world._waste = Waste.from_dict(tuning.get("waste", {}))
	world._paving = Paving.from_dict(tuning.get("paving", {}))
	world._clay = Clay.from_dict(tuning.get("clay", {}))
	world._walling = Walling.from_dict(tuning.get("walling", {}))
	world._resin = Resin.from_dict(tuning.get("resin", {}))
	world._climbing = Climbing.from_dict(tuning.get("climbing", {}))
	world._sharing = Sharing.from_dict(tuning.get("foods", {}))
	world._cutting = Cutting.from_dict(tuning.get("cutting", {}))
	world._nectar = Nectar.from_dict(tuning.get("nectar", {}))
	world._aphids = Aphids.from_dict(tuning.get("aphids", {}))
	world._roof = Roof.from_dict(tuning.get("roof", {}))
	world._garden = Garden.from_dict(world._garden_section(tuning))
	world._harvest = Harvest.from_dict(tuning.get("harvest", {}))
	world._leading = Leading.from_dict(tuning.get("leading", {}))
	if world._leading == null or world.daytime == null or world._thieves == null or world._eating == null or world._foods == null or world._weather == null or world._shower == null or world._swimming == null or world._hoarding == null or world._rearing == null or world._fat == null \
			or world._seasons == null or world._frost == null or world._snow == null or world._waste == null or world._walling == null or world._paving == null or world._clay == null or world._resin == null or world._climbing == null or world._sharing == null or world._cutting == null or world._nectar == null or world._aphids == null or world._roof == null or world._garden == null or world._harvest == null:
		return null

	world.nest = NestSim.new(terrain)
	world.nest.granary = _place(nest_map, "granary")
	world.nest.stores.append(NestSim.Store.new(world.nest.granary))
	world.nest.nursery = _place(nest_map, "nursery")
	world.nest.queen = Queen.from_dict(tuning.get("queen", {}), _place(nest_map, "queen"), world.nest)
	if world.nest.queen == null:
		return null
	world.nest.queen.ant_id = queens_id
	world.nest.layout = Digging.layout_of(nest_map)
	# The one that the map names is the first.
	if world.nest.open_entrance(_place(nest_map, "entrance").x) == null:
		push_error("World: the nest is closed at its entrance. A tunnel has to reach the top of the map there.")
		return null
	world.nest.look_for_entrances()
	for pocket in nest_map.get("pockets", []):
		var middle: Array = pocket["points"][floori(pocket["points"].size() / 2.0)]
		world.nest.note_pocket(Vector2(float(middle[0]), float(middle[1])))
	for find: Dictionary in nest_map.get("seeds", []):
		world.nest.buried.append(Remains.new(Remains.Of.SEEDS, world.nest.buried.size(), Vector2(float(find["place"][0]), float(find["place"][1])),
			int(find["crumbs"]), INF))
		world.nest.buried[-1].kind = Crumb.KEPT[(world.nest.buried.size() * 3) % Crumb.KEPT.size()]
	world.breaks_in = float(tuning.get("founding", {}).get("breaks_in", world.breaks_in))
	world._tell_how_to_eat()
	world._garden.lay_out(world.nest, _place(nest_map, "garden") if nest_map.has("garden") else Vector2.INF)
	if world.nest.lives_on_fungus and not world.nest.plots.is_empty():
		# There are no seeds to store. So this is where everybody goes who comes home.
		world.nest.granary = world.nest.plots[0].place - Vector2(0.0, 0.4)
		world.nest.stores[0].place = world.nest.granary
	world.nest.queen.reserve = world.nest.queen.lasts
	world.nest.build_ways(world._movement)
	if world.is_guest:
		world.surface = SurfaceSim.on_land_of(host.surface, lives_at, tuning.get("surface", {}), world.nest.entrances)
	else:
		world.surface = SurfaceSim.from_dict(tuning.get("surface", {}), world.nest.entrances, world._rng)
	if world.surface == null or not Litter.is_tuning_valid(tuning.get("litter", {})) or not Plants.is_tuning_valid(tuning.get("plants", {})) \
			or not SurfaceSim.are_trees_valid(tuning.get("trees", {})):
		return null
	world.surface.wants_only_sweet = world.nest.lives_on_fungus
	world._take_trees(tuning)
	world._take_litter(tuning, true)
	world._take_plants(tuning)
	if not world.is_guest:
		world._paving.strew(world.surface, world.world_seed)
		world._resin.hurt(world.surface, world.world_seed)
	world._clay.lay_down(world.nest.terrain, world.world_seed)
	world.chronicle.first_ground = terrain.materials_snapshot()
	world.nest.chronicle = world.chronicle
	world.nest.notes_worms = true
	# What was dug for the nest before the game begins lies around its entrance, or around both.
	# It lies as if ants had carried it out load by load, by a chance of its own.
	var chance := Rng.new(int(tuning["sim"]["default_seed"]))
	for entrance in world.nest.entrances:
		world._hauling.heap_up(entrance, world.nest.open_area() / world.nest.entrances.size())
	for entrance in world.nest.entrances if lives_at != SurfaceSim.NOWHERE else ([] as Array[Entrance]):
		world._hauling.strew(entrance, world.surface, chance)
	world.nest.frost = world._frost
	world.scenes = [world.nest, world.surface]
	world.nest.forage_scent = PheromoneField.from_dict(
		Vector2i(terrain.width_tiles(), terrain.height_tiles()), terrain.open_tiles, pheromone_tuning, PheromoneField.Kind.FORAGE_IN_NEST)
	world.surface.forage_scent = PheromoneField.from_dict(Vector2i(world.surface.size), PackedByteArray(), pheromone_tuning)
	world.nest.alarm_scent = PheromoneField.from_dict(Vector2i(terrain.width_tiles(), terrain.height_tiles()), terrain.open_tiles,
		pheromone_tuning, PheromoneField.Kind.ALARM_IN_NEST)
	world.surface.alarm_scent = PheromoneField.from_dict(Vector2i(world.surface.size), PackedByteArray(), pheromone_tuning,
		PheromoneField.Kind.ALARM_OUTSIDE)
	world.nest.worm_scent = PheromoneField.from_dict(Vector2i(terrain.width_tiles(), terrain.height_tiles()), terrain.open_tiles,
		pheromone_tuning, PheromoneField.Kind.WORM_IN_NEST)
	world.surface.worm_scent = PheromoneField.from_dict(Vector2i(world.surface.size), PackedByteArray(), pheromone_tuning,
		PheromoneField.Kind.WORM_OUTSIDE)
	if world.nest.forage_scent == null or world.surface.forage_scent == null:
		return null
	if world.is_kin:
		# Outside it is one colony, and so there is one scent of each kind.
		world.surface.forage_scent = host.surface.forage_scent
		world.surface.alarm_scent = host.surface.alarm_scent
		world.surface.worm_scent = host.surface.worm_scent

	world.nest.share_out(world.colony.food)
	world.colony.spread_ages()
	world._brood.settle(world.colony, world.nest)

	# The first ants are split between the castes exactly, so that chance cannot
	# start a colony off without workers: at the ratio of those that are born later, unless the
	# tuning says how many soldiers there are. Those born later are drawn one by one. The
	# first worker is the player's and starts where the map says. The others are around
	# the granary, where they will come across a trail, and the soldiers with the brood.
	var ant_count := int(tuning["colony"]["starting_ants"])
	var worker_count := ant_count - int(tuning["colony"].get("starting_soldiers", roundi(ant_count * world.colony.soldier_ratio)))
	# Leaf-cutters have tiny ones besides, who look after the garden: as many as are their share of all who work.
	var gardener_count := roundi(worker_count * world.colony.gardener_ratio / maxf(1.0 - world.colony.gardener_ratio, 0.1))
	for i in range(ant_count + gardener_count):
		var place := world.nest.granary if i < worker_count or i >= ant_count else world.nest.nursery
		if i == 0 and worker_count > 0:
			place = _place(nest_map, "ant_start")
		var caste := Ant.Caste.WORKER if i < worker_count else Ant.Caste.SOLDIER if i < ant_count else Ant.Caste.GARDENER
		var ant := world._add_colony_ant(caste, place)
		if ant.life > 0.0:
			ant.age = ant.life * world._rng.float_between(FIRST_AGES.x, FIRST_AGES.y)
	if not world.is_guest:
		world.surface.start_wind(world._rng)
	world._foods.lay_out(world, world._rng)
	return world


# Land where nobody lives, for a young queen to found a nest on (Founding). `nest_map` is one without a nest (NestPlan.draw_up_wild), and `tuning` that of the
# nest that there will be. Returns null after push_error if anything is missing or malformed.
static func wild(nest_map: Dictionary, tuning: Dictionary, whats_in: Choice = null, host: World = null, kin_number := 0) -> World:
	var how := Founding.from_dict(tuning.get("founding", {}))
	var world := from_dict(nest_map, tuning, whats_in, host, SurfaceSim.NOWHERE if host != null else Vector2.ZERO, 0, kin_number) if how != null else null
	if world == null:
		return null
	world.founding = how
	how.worm_in = float(tuning["worm"]["first_arrival"])
	for scene in world.scenes:
		scene.ants.clear()
	world.possessed_id = -1
	world.nest.plots.clear()
	how.has_bit = world._garden.is_on
	world.colony.larvae.clear()
	world.colony.food = 0.0
	world.colony.meat = 0.0
	world.nest.share_out(0.0)
	world.nest.larders.clear()
	world.colony.is_queen_dead = true  # There is none here yet.
	world._raids.comes = false
	world.surface.is_wild = true
	if host == null:
		world.surface.earth = EarthField.bare(world.surface.size, float(tuning["surface"]["earth_steepness"]))
	for entrance in world.nest.entrances:
		entrance.heap = 0.0
		entrance.heap_reach = 0.0
		entrance.is_fallen_in = true
		world.surface.put_on_the_ground(entrance)
	return world


# A young queen comes flying in over the edge of this wild land, and a new game begins with her (Kin.begin_alone). She has mated already.
func let_queen_fly_in() -> Ant:
	var queen := colony.new_ant(_take_ant_id(), Ant.Caste.WINGED, _rng)
	queen.health = _raids.soldier_health
	queen.mated = 1.0
	queen.entrance_id = nest.entrances[0].id
	queen.altitude = Swarming.HIGH
	queen.air_speed = _swarming.flies_at
	# From the edge that is further from the rivals (Rivals._place_for_nest).
	var is_from_right := surface.nest_at.x > surface.size.x / 2.0
	queen.position = Vector2(surface.size.x - Kin.COMES_OUT_AT if is_from_right else Kin.COMES_OUT_AT, surface.size.y / 2.0)
	queen.bearing = PI if is_from_right else 0.0
	queen.wanted_bearing = queen.bearing
	surface.add_ant(queen)
	possessed_id = queen.id
	founding.queen_id = queen.id
	_swarming.bird_in = _swarming.bird_every
	return queen


# The young queen breaks the ground open where she stands. From now on that is where the entrance is, and she goes in.
func break_ground(queen: Ant) -> void:
	var entrance := nest.entrances[0]
	surface.is_wild = false
	surface.nest_at = founding.broken_at if founding != null and founding.is_at_loose_ground(queen) else queen.position
	entrance.is_fallen_in = false
	surface.put_on_the_ground(entrance)
	var depth := 0.0
	while depth < Founding.FIRST_HOLE:
		var centre := Vector2(entrance.x, depth)
		nest.terrain.hollow_out(centre, Founding.HOLE_RADIUS)
		report(SimEvent.Type.TILE_DUG, nest.id, centre, queen.id)
		depth += Founding.HOLE_STEP
	nest.look_for_entrances()
	nest.build_ways(_movement)
	_hauling.throw_out(entrance, Founding.FIRST_HOLE * Founding.HOLE_RADIUS * 2.0, surface)
	report(SimEvent.Type.GROUND_BROKEN, surface.id, entrance.place, queen.id)
	queen.entrance_id = entrance.id
	come_in(queen)


# The first worker of a young queen comes out of its pupa (Founding). From now on this is a colony like any other, in just the nest that she has dug, and nothing appears in it out of nowhere.
# If the player steers her that goes on, and there is somebody else to go on as.
func begin_colony(grown: Colony.Larva) -> void:
	var how := founding
	founding = null
	first_brood = how
	colony.is_queen_dead = false
	var her := nest.queen
	her.reserve = her.lasts * maxf(how.body_left / how.queen_body, Founding.STARTS_AT_LEAST)
	her.health = maxf(how.health, 0.1)
	her.time_left = 0.0
	# Her chamber is the floor that the brood lies on.
	var at := nest.floor_below(grown.place - Vector2(0.0, 0.2))
	var ends := nest.floor_ends(at, NestSim.RAMP)
	nest.layout = _digging.layout_around(nest.terrain, nest.entrances[0].x, ends, at.y)
	# The store is at the end that is further from the shaft, and she has her own place at the other. The brood lies where she has laid it.
	var far := -1.0 if nest.layout.chambers[0].side < 0 else 1.0
	nest.granary = Vector2(ends.x + 0.6 if far < 0.0 else ends.y - 0.6, at.y - 0.4)
	her.home = Vector2(clampf(ends.y - 0.7 if far < 0.0 else ends.x + 0.7, ends.x, ends.y), at.y)
	var middle := 0.0
	var laid := colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.is_at_home())
	for larva: Colony.Larva in laid:
		middle += larva.place.x / laid.size()
	nest.nursery = Vector2(clampf(middle, ends.x + 0.5, ends.y - 0.5), at.y - 0.4)
	if nest.lives_on_fungus and not nest.plots.is_empty():
		nest.granary = nest.plots[0].place - Vector2(0.0, 0.4)
	nest.stores = [NestSim.Store.new(nest.granary)] as Array[NestSim.Store]
	nest.larders.clear()
	nest.share_out(0.0)
	nest.build_ways(_movement)
	for i in range(colony.larvae.size()):
		colony.larvae[i].bed = i  # Nobody has to carry them anywhere.
	chronicle.first_ground = nest.terrain.materials_snapshot()
	_raids.comes = choice.has(Choice.Of.WORM) and not is_guest  # The host of the land knows when the next one is due.
	_raids.next_in = how.worm_in
	report(SimEvent.Type.NEST_FOUNDED, surface.id, surface.entrances[0].place)
	let_first_hatch(grown, how)


# One of those that a queen has raised alone comes out of its pupa. It is smaller than others if it has gone hungry, and lives a shorter life.
func let_first_hatch(larva: Colony.Larva, how: Founding) -> void:
	colony.larvae.erase(larva)
	# Among leaf-cutters some of the first are tiny ones.
	colony.count_castes(living_ants())
	var is_tiny := colony.gardener_ratio > 0.0 and colony.gardeners < colony.workers
	var worker := _add_colony_ant(Ant.Caste.GARDENER if is_tiny else Ant.Caste.WORKER, larva.place)
	worker.build *= how.build_after(larva.went_without)
	worker.life *= worker.build
	report(SimEvent.Type.ANT_BORN, nest.id, worker.position, worker.id)


# What WorldState has left out, after it has given this world back: whatever can be worked out
# from the rest, and lists that two of them share. Ants may choose another way now and then
# than they would have without the break, because all the ways are fresh.
func take_up_again() -> void:
	surface.entrances = nest.entrances
	for entrance in nest.entrances if not surface.is_wild or not is_kin else ([] as Array[Entrance]):
		if not entrance in surface.land.holes:
			surface.land.holes.append(entrance)  # From before there was a list of them.
	if surface.nest_at == Vector2.ZERO:
		surface.nest_at = surface.size / 2.0  # From when that was the only place for a nest.
	if _eating == null:
		_eating = Eating.new()  # A colony that was kept before ants ate for themselves.
	if _foods == null:
		_foods = Foods.new()  # Or before there were three kinds of food.
	nest.forage_scent.kind = PheromoneField.Kind.FORAGE_IN_NEST  # In a colony that was kept before v0.11 it faded as slowly as outside.
	for field: PheromoneField in [nest.forage_scent, nest.alarm_scent, nest.worm_scent]:
		field.spread_in(nest.terrain.open_tiles)
	if not nest.notes_worms:
		nest.recall_worms(chronicle)
	nest.put_dirt_in_order()
	if nest.queen.ant_id < 0:
		# A colony from before the player could steer her.
		nest.queen.ant_id = floori(_next_ant_id / float(FIRST_OF_GUESTS)) * FIRST_OF_GUESTS + Queen.IDS_FROM
		nest.queen.filled_out = 1.0
		if founding != null:
			for larva in colony.larvae:
				larva.is_first = true
			for ant: Ant in nest.ants.duplicate():
				if ant.id == founding.queen_id:
					nest.ants.erase(ant)
					nest.queen.begin_with(ant)
	nest.build_ways(_movement)
	# The net of the walls begins anew, and holds only what some way leads to. Whoever is shut in elsewhere, such as a queen in her first chamber, has to know where
	# loose dirt is, too. Until v0.14 she went through that as if there were none.
	var all: Array[Ant] = nest.ants.duplicate()
	if nest.queen.walker != null and not nest.queen.walker in all:
		all.append(nest.queen.walker)
	for ant in all:
		if ant.is_on_surface() and ant.segment_index < Surface.segments_in(nest.terrain, ant.square).size():
			OutlineGraph.of(nest.terrain, _movement.step_across_reach).include(nest.terrain, ant.square, ant.segment_index)


# Whether the "sim" section holds what this class reads from it. Reports what is
# wrong.
static func _is_sim_tuning_valid(sim_tuning: Dictionary) -> bool:
	for key in SIM_KEYS:
		if not sim_tuning.has(key):
			push_error("World: sim tuning is missing \"%s\"." % key)
			return false
	# JSON numbers arrive as floats, so whole numbers are checked for rather
	# than an int type.
	var hz := float(sim_tuning["tick_hz"])
	if hz < 1.0 or hz != floorf(hz):
		push_error("World: tick_hz must be a whole number of at least 1, got %s." % hz)
		return false
	var seed_number := float(sim_tuning["default_seed"])
	if seed_number != floorf(seed_number):
		push_error("World: default_seed must be a whole number, got %s." % seed_number)
		return false
	return true


# Advances the whole simulation by one tick, in the fixed order of DESIGN.md
# §3.3. Changing the order changes behaviour, so the steps not built yet are
# listed where they will go.
func tick(input: TickInput) -> void:
	_apply_input(input)
	# 1. Decay and diffuse the pheromone fields, in both scenes.
	for scene in scenes if not is_kin else ([nest] as Array[SceneSim]):
		scene.forage_scent.update(tick_seconds)
		scene.alarm_scent.update(tick_seconds)
		scene.worm_scent.update(tick_seconds)
	# 2. Transfer pheromone across entrance links. Only alarm: ants look for food by the
	#    trails in one scene at a time.
	_alarm.pass_through(nest, surface)
	_alarm.look(nest, surface, _movement, tick_seconds)
	# 3. Update terrain. The player closes a tunnel as the input is read, before step 1, and
	#    digging happens in step 6, as NestSim.update_ants explains.
	# 4. Rebuild the distance fields if terrain changed. A shaft that has been dug up
	#    through the top of the ground comes out on the surface from here on.
	for entrance in nest.update_ways(_movement):
		surface.put_on_the_ground(entrance)
		entrance.is_worms = absf(entrance.x - _raids.hole_at) <= HOLE_IS_THERE
		entrance.made_by_worm = entrance.is_worms
		_raids.hole_at = INF if entrance.is_worms else _raids.hole_at
		_closing.look_at_new_hole(entrance, self)
	surface.keep_holes_clear()
	for place in nest.let_pieces_fall(dig_bite_radius() * 0.5):
		report(SimEvent.Type.TILE_DUG, nest.id, place)
	daytime.update(tick_seconds)
	if input.send_season:
		_seasons.skip()
	_seasons.update(self, tick_seconds)
	if input.send_rain:
		_weather.begin(self, _rng)
	_weather.update(self, tick_seconds, _rng)
	_shower.update(self, tick_seconds, _rng)
	_swimming.update(self, tick_seconds)
	_movement.in_water_share = _weather.in_water
	_frost.update(self, tick_seconds)
	_movement.stiff_share = _frost.stiff_speed if _frost.is_on else 1.0
	_movement.burden_share = _snow.burden_speed
	nest.outings = lerpf(1.0, daytime.outings_at_night, daytime.darkness()) * _weather.outings() * (1.0 - _seasons.cold())
	nest.is_winter = _seasons.is_winter()
	# 5. Update the worm, if there is one, or how long it is until the next.
	if input.send_worm:
		_raids.send(self, _rng)
	if founding == null and not is_unsettled:
		_raids.update(self, tick_seconds, _rng)
		_thieves.update(self, tick_seconds, _rng)
	# 6. Update ants, in id order within each scene, and what they feed on. Those that
	#    alarm or the worm concerns come first, then those that carry larvae.
	_defence.update(self, tick_seconds)
	_messenger.update(self, tick_seconds)
	if commuting != null:
		commuting.go_on(self, tick_seconds)
	_brood.update(self, tick_seconds)
	_wintering.update(self, tick_seconds)
	_nursing.update(self, tick_seconds)
	_hoarding.update(self, tick_seconds)
	if input.send_queen and _swarming.can_send(self):
		_send_young_queen()
	_swarming.update(self, tick_seconds, _rng)
	if founding != null:
		founding.update(self, tick_seconds, _rng)
	elif first_brood != null and not first_brood.go_on_raising(self, tick_seconds):
		first_brood = null
	if nest.queen.is_led():
		nest.queen.be_led(self, tick_seconds)
	_fat.update(self)
	_eating.update(self, tick_seconds)
	_foods.update(self, tick_seconds, _rng)
	_garden.update(self, tick_seconds, _rng)
	colony.bits = _garden.to_spare
	_sharing.update(self, tick_seconds)
	_waste.update(self, tick_seconds, _rng)
	_paving.update(self, tick_seconds, _rng)
	_roof.update(self, tick_seconds)
	_clay.update(self, tick_seconds)
	_walling.update(self, tick_seconds)
	_closing.update(self, tick_seconds)
	_resin.update(self, tick_seconds, _rng)
	nest.let_things_fall(tick_seconds)
	nest.wither(tick_seconds)
	if not is_guest:
		surface.wither(tick_seconds)
	for ant in nest.update_ants(_movement, _foraging, _hauling, _digging, tick_seconds, _rng, _events, _closing):
		_arrive(ant)
	if not is_guest:
		surface.regrow(tick_seconds * _seasons.growth(), _rng)
		surface.blow(tick_seconds, _rng)
		if surface.litter != null:
			surface.litter.update(self, tick_seconds, _rng)
		if surface.plants != null:
			surface.plants.update(self, tick_seconds, _rng)
	for ant in surface.update_ants(_movement, _foraging, _hauling, tick_seconds, _rng, _events):
		come_in(ant)
	_leading.update(self, tick_seconds)
	_harvest.update(self, tick_seconds, _rng)
	_climbing.update(self, tick_seconds, _rng)
	_cutting.update(self, tick_seconds)
	_nectar.update(self, tick_seconds)
	_aphids.update(self, tick_seconds, _rng)
	_snow.update(self, tick_seconds)
	_alarm.lay(self, tick_seconds)
	# 7. Update colony. A dead one stays as it was: nothing hatches from its brood.
	if not colony.is_dead and founding == null and not is_unsettled:
		if not colony.is_queen_dead and not nest.queen.is_led():
			nest.queen.update(self, tick_seconds, _rng)
		_update_colony()
	# 8. Check fail conditions. Without its queen a colony lives on for a while, but there will
	#    be no more larvae. It is over when the last ant is gone.
	_tell_chronicle()
	if not colony.is_dead and founding == null and not is_unsettled:
		var ant_count := living_ants().size()
		chronicle.live(tick_seconds, ant_count)
		colony.is_dead = ant_count == 0
	# 9. Emit events. Nothing to do: every step appends to _events as it goes,
	#    and game/ drains them between ticks with drain_events().
	tick_count += stride


# Whether something is due now that is done once in so many ticks of the usual length.
func is_every(ticks: int) -> bool:
	return tick_count % ticks < stride


# How long so many ticks of the usual length are, in seconds.
func seconds_in(ticks: int) -> float:
	return ticks / float(tick_hz)


# Takes new values from a whole parsed tuning.json, for the debug tuning overlay
# (DESIGN.md §12). Call it between ticks: they are in force from the next one.
# They are checked as from_dict() checks them, and taken all together or, after
# push_error, not at all. Returns which.
#
# What the world was built from stays as it is: the tick rate, the seed and the
# terrain grid. A change to one of those takes a new world, and is refused here
# rather than quietly ignored.
#
# From then on the run is no longer its seed and inputs alone (DESIGN.md §3.2).
func retune(tuning: Dictionary) -> bool:
	tuning = choice.applied_to(tuning)
	var sim_tuning: Dictionary = tuning.get("sim", {})
	if float(sim_tuning.get("tick_hz", tick_hz)) != tick_hz \
			or float(sim_tuning.get("default_seed", world_seed)) != world_seed:
		push_error("World: tick_hz and default_seed cannot change while the world runs.")
		return false
	var terrain_tuning: Dictionary = tuning.get("terrain", {})
	var new_movement := Movement.from_dict(tuning.get("movement", {}), terrain_tuning)
	if new_movement == null:
		return false  # Movement has already reported why.
	var new_foraging := Foraging.from_dict(tuning.get("foraging", {}), tuning.get("pheromone", {}))
	var new_hauling := Hauling.from_dict(tuning.get("nestwork", {}), terrain_tuning)
	var new_digging := Digging.from_dict(tuning.get("nestwork", {})) if new_hauling != null else null
	var new_handling := Handling.from_dict(tuning.get("foraging", {})) if new_foraging != null else null
	var new_alarm := Alarm.from_dict(tuning.get("pheromone", {})) if new_handling != null else null
	var new_defence := Defence.from_dict(tuning.get("combat", {})) if new_alarm != null else null
	var new_messenger := Messenger.from_dict(tuning["combat"]) if new_defence != null else null
	var new_closing := Closing.from_dict(tuning["nestwork"]) if new_digging != null else null
	if new_messenger == null or new_closing == null or not Daytime.is_tuning_valid(tuning.get("day", {})) \
			or not Thieves.is_tuning_valid(tuning.get("thieves", {})) or not Swarming.is_tuning_valid(tuning.get("flight", {})) or not Founding.is_tuning_valid(tuning.get("founding", {})) or not Eating.is_tuning_valid(tuning.get("eating", {})) or not Foods.is_tuning_valid(tuning.get("foods", {})) or not Weather.is_tuning_valid(tuning.get("weather", {})) or not Shower.is_tuning_valid(tuning.get("shower", {})) or not Swimming.is_tuning_valid(tuning.get("swimming", {})) or not Hoarding.is_tuning_valid(tuning.get("hoarding", {})) or not Rearing.is_tuning_valid(tuning.get("rearing", {})) or not Fat.is_tuning_valid(tuning.get("fat", {})) or not Seasons.is_tuning_valid(tuning.get("seasons", {})) or not Litter.is_tuning_valid(tuning.get("litter", {})) or not Plants.is_tuning_valid(tuning.get("plants", {})) or not SurfaceSim.are_trees_valid(tuning.get("trees", {})) \
			or not Frost.is_tuning_valid(tuning.get("frost", {})) or not Snow.is_tuning_valid(tuning.get("snow", {})) or not Waste.is_tuning_valid(tuning.get("waste", {})) or not Paving.is_tuning_valid(tuning.get("paving", {})) or not Clay.is_tuning_valid(tuning.get("clay", {})) or not Resin.is_tuning_valid(tuning.get("resin", {})) or not Climbing.is_tuning_valid(tuning.get("climbing", {})) or not Sharing.is_tuning_valid(tuning.get("foods", {})) or not Cutting.is_tuning_valid(tuning.get("cutting", {})) or not Nectar.is_tuning_valid(tuning.get("nectar", {})) or not Aphids.is_tuning_valid(tuning.get("aphids", {})) or not Roof.is_tuning_valid(tuning.get("roof", {})) or not Garden.is_tuning_valid(tuning.get("garden", {})) or not Harvest.is_tuning_valid(tuning.get("harvest", {})) or not Leading.is_tuning_valid(tuning.get("leading", {})) or not Raids.is_tuning_valid(tuning.get("worm", {}), tuning["combat"]) \
			or not Queen.is_tuning_valid(tuning.get("queen", {})) or not (Colony.is_tuning_valid(tuning.get("colony", {})) \
			and PheromoneField.is_tuning_valid(tuning["pheromone"]) and surface.accepts(tuning.get("surface", {}))):
		return false  # They have already reported why.
	# The last that can refuse, and the first to take anything.
	if not nest.terrain.retune(terrain_tuning):
		return false  # Terrain has already reported why.
	# How far ants step across, and what that costs them, is part of every way.
	var are_ways_outdated := new_movement.step_across_reach != _movement.step_across_reach \
			or new_movement.step_cost() != _movement.step_cost()
	_movement = new_movement
	_foraging = new_foraging
	_hauling = new_hauling
	_digging = new_digging
	_handling = new_handling
	_alarm = new_alarm
	_closing = new_closing
	_defence.roused_time = new_defence.roused_time
	_defence.heal_time = new_defence.heal_time
	_defence.dares_from = new_defence.dares_from
	_raids.retune(tuning["worm"], tuning["combat"])
	_messenger.retune(tuning["combat"])
	breaks_in = float(tuning.get("founding", {}).get("breaks_in", breaks_in))
	daytime.retune(tuning.get("day", {}))
	_thieves.retune(tuning.get("thieves", {}))
	_swarming.retune(tuning.get("flight", {}))
	if founding != null:
		founding.retune(tuning.get("founding", {}))
	_eating.retune(tuning.get("eating", {}))
	var had_foods := _foods.is_on
	_foods.retune(tuning.get("foods", {}))
	if not had_foods and _foods.is_on:
		# A colony from before there were three kinds gets what a new one begins with.
		_foods.lay_out(self, _rng)
	if _weather == null:
		# This colony was kept before there was any weather.
		_weather = Weather.from_dict(tuning.get("weather", {}))
	_weather.retune(tuning.get("weather", {}))
	if _shower == null:
		_shower = Shower.new()
	_shower.retune(tuning.get("shower", {}))
	if _swimming == null:
		_swimming = Swimming.new()
	_swimming.retune(tuning.get("swimming", {}))
	if _hoarding == null:
		_hoarding = Hoarding.new()
	_hoarding.retune(tuning.get("hoarding", {}))
	if _rearing == null:
		_rearing = Rearing.new()
	_rearing.retune(tuning.get("rearing", {}))
	if _fat == null:
		_fat = Fat.new()
	_fat.retune(tuning.get("fat", {}))
	if _rest == null:
		_rest = Rest.new()
	if _seasons == null:
		_seasons = Seasons.from_dict(tuning.get("seasons", {}))
	_seasons.retune(tuning.get("seasons", {}))
	if _frost == null:
		_frost = Frost.new()
		_snow = Snow.new()
		_wintering = Wintering.new()
	_frost.retune(tuning.get("frost", {}))
	_snow.retune(tuning.get("snow", {}))
	nest.frost = _frost
	if _waste == null:
		_waste = Waste.new()
	_waste.retune(tuning.get("waste", {}))
	if _paving == null:
		_paving = Paving.new()
	var had_stones := _paving.is_on
	_paving.retune(tuning.get("paving", {}))
	if not had_stones and not is_guest:
		_paving.strew(surface, world_seed)
	if _walling == null:
		_walling = Walling.new()
	_walling.retune(tuning.get("walling", {}))
	if _clay == null:
		_clay = Clay.new()
	_clay.retune(tuning.get("clay", {}))
	_clay.lay_down(nest.terrain, world_seed)
	if _resin == null:
		_resin = Resin.new()
	_resin.retune(tuning.get("resin", {}))
	if not is_guest:
		_resin.hurt(surface, world_seed)
	if _climbing == null:
		_climbing = Climbing.new()
	_climbing.retune(tuning.get("climbing", {}))
	if _sharing == null:
		_sharing = Sharing.new()
	_sharing.retune(tuning.get("foods", {}))
	if _cutting == null:
		_cutting = Cutting.new()
	_cutting.retune(tuning.get("cutting", {}))
	if _nectar == null:
		_nectar = Nectar.new()
	_nectar.retune(tuning.get("nectar", {}))
	if _aphids == null:
		_aphids = Aphids.new()
	_aphids.retune(tuning.get("aphids", {}))
	if _roof == null:
		_roof = Roof.new()
	_roof.retune(tuning.get("roof", {}))
	_harvest.retune(tuning.get("harvest", {}))
	var had_garden := _garden.is_on
	_garden.retune(_garden_section(tuning))
	if not had_garden and _garden.is_on and founding == null:
		_garden.lay_out(nest)  # A colony from before there were any gets a small one.
	if _leading == null:
		_leading = Leading.new()
	_leading.retune(tuning.get("leading", {}))
	_take_trees(tuning)
	_take_litter(tuning, surface.litter == null)
	_take_plants(tuning)
	colony.retune(tuning["colony"])
	nest.queen.retune(tuning["queen"])
	_tell_how_to_eat()
	var had_no_heaps := surface.earth == null
	surface.retune(tuning["surface"])
	if had_no_heaps:
		# This colony was kept before earth had a height.
		var chance := Rng.new(int(tuning["sim"]["default_seed"]))
		for entrance in nest.entrances:
			_hauling.strew(entrance, surface, chance)
	for scene in scenes:
		scene.forage_scent.retune(tuning["pheromone"])
		scene.alarm_scent.retune(tuning["pheromone"])
		scene.worm_scent.retune(tuning["pheromone"])
	if are_ways_outdated:
		nest.build_ways(_movement)
	return true


# Every event since the last drain, oldest first; the list is then empty.
# game/ calls this once per frame (CLAUDE.md hard rule 2). Between two drains
# there may be no ticks or several, since frames and ticks run at different
# rates.
func drain_events() -> Array[SimEvent]:
	_tell_chronicle()
	var drained := _events
	_events = []
	_heard = 0
	return drained


# The chronicle hears of everything that has happened since it was told last. That may have been between two ticks of this colony, if another one lives on its land (Rivals).
func _tell_chronicle() -> void:
	if not colony.is_dead and founding == null:
		for i in range(_heard, _events.size()):
			chronicle.hear(_events[i])
	_heard = _events.size()


# The ant with this id in any scene, or null if there is none.
func find_ant(ant_id: int) -> Ant:
	for scene in scenes:
		var ant := scene.find_ant(ant_id)
		if ant != null:
			return ant
	# The player may steer one here that is only on a visit.
	for ant in nest.visitors:
		if ant.id == ant_id:
			return ant
	# Or the queen, who has a place of her own.
	var her := nest.queen.walker
	return her if her != null and her.id == ant_id else null


# Every ant of this colony alive: those in the nest, in id order, then those on the surface, and those that are in the nest of the other colony.
func living_ants() -> Array[Ant]:
	var ants: Array[Ant] = []
	for scene in scenes:
		ants.append_array(scene.ants)
	ants.append_array(abroad)
	return ants


# Where the RNG's sequence has got to, for saving a run and for the
# determinism test. Reading it draws nothing.
func rng_state() -> int:
	return _rng.state()


# The radius of the largest bite that anybody digs, in tiles. A TILE_DUG event says only
# where the bite was centred (DESIGN.md §2.1); every cell it opened lies within this
# distance of that point, so game/ can redraw that patch of ground and no more.
#
# The same goes for loose dirt that is taken up or put down.
func dig_bite_radius() -> float:
	return maxf(maxf(_movement.dig_bite_radius, _digging.largest_bite()), _closing.plug_radius + Closing.OPENED_WIDER)


# The same for a TILE_COLLAPSED event, where a tunnel has been closed. That can be a wide one, and
# loose dirt may have gone from around it.
func plug_reach() -> float:
	return maxf(_closing.tunnel_width_most / 2.0 + Closing.WIDER, _closing.dirt_reach) + _closing.plug_radius


# How many ants the nest has room for as it is now (DESIGN.md §8.3).
func room() -> int:
	return _digging.room_for(nest)


# What the button for taking up and putting down does now, for whoever shows it.
func deed() -> Handling.Deed:
	var ant := find_ant(possessed_id)
	return _handling.deed_for(ant, self) if ant != null else Handling.Deed.NONE


# One tick with the button held by a worker that stands where there is room for another nest of its colony. The rest of it is up to Kin.
func break_ground_on_foot(ant: Ant) -> void:
	if ant.move_intent != Vector2.ZERO:
		return
	ant.closing_time += tick_seconds
	ant.digging = true
	if ant.closing_time >= takes_to_break_on_foot(ant.position):
		ant.closing_time = 0.0
		wants_nest = ant.id


# Rich ground is softer than poor ground, and wet ground than dry, as for a young queen (Founding).
func takes_to_break_on_foot(place: Vector2) -> float:
	return breaks_in * (1.0 - 0.5 * (surface.plants.soil.at(place) if surface.plants != null else 0.0)) * maxf(lerpf(1.0, _weather.softens, _weather.wet), 0.1)


# Whether this is a rival colony on the land of another one, and not another nest of the same.
func is_rival() -> bool:
	return is_guest and not is_kin


# How far the player's ant has got with closing a tunnel, from 0 to 1.
func closing_share() -> float:
	var ant := find_ant(possessed_id)
	if ant != null and ant.scene_id == surface.id and ant.caste == Ant.Caste.WORKER and deed() == Handling.Deed.BREAK_GROUND:
		return clampf(ant.closing_time / takes_to_break_on_foot(ant.position), 0.0, 1.0)
	if ant != null and founding != null:
		return (founding.broken if ant.is_wingless and founding.is_at_loose_ground(ant) else 0.0) if ant.scene_id == surface.id \
			else (founding.share_closed() if deed() == Handling.Deed.CLOSE_TUNNEL and nest.plugs.is_empty() else 0.0)
	if ant != null and ant == nest.queen.walker:
		return 0.0
	if ant != null and ant.scene_id == surface.id and not ant.is_abroad and Plugging.hole_for(ant, self) != null:
		return Plugging.hole_for(ant, self).filled
	if ant != null and _leading.has_leader(ant) and deed() == Handling.Deed.SEND_HOME:
		return clampf(ant.closing_time / _closing.close_time, 0.0, 1.0)
	if ant != null and ant.scene_id == surface.id and not ant.is_abroad:
		return 0.0
	return _closing.share_done(ant, self) if ant != null else 0.0


# How ants move and how larvae are carried, for the other rules (Brood, Defence, Handling).
func movement() -> Movement:
	return _movement


# The ants that walk behind the player's, or behind a scout of the rivals.
func leading() -> Leading:
	return _leading


func brood() -> Brood:
	return _brood


func alarm() -> Alarm:
	return _alarm


# The worm of this land comes here now, to this colony, and not to the one whose raids `others` are (Rivals). Or if those are its own it is simply sent.
func take_worm(others: Raids, place: Vector2) -> void:
	if others == _raids:
		_raids.send(self, _rng, place)
	else:
		_raids.take_over(others, self, _rng, place)


# What this nest does out there it does on the ground of the first nest of its colony (Kin): the snow with the tracks in it is the same, and so are the plants that are just falling over.
func share_ground(of: World) -> void:
	_snow = of._snow
	_cutting.falls = of._cutting.falls


# The worm as far as it matters to an ant in this scene: outside that may be the one that is after another nest of the same colony (Kin).
func raids_for(scene_id: SceneSim.SceneId) -> Raids:
	return _raids if worm_is_with == null or scene_id == SceneSim.SceneId.NEST else worm_is_with._raids


# The player's ant, wherever it lives, or null: it may be in another nest of this colony now.
func yours() -> Ant:
	if you_live_in != null:
		return yours_elsewhere
	return find_ant(possessed_id) if possessed_id >= 0 else null


func raids() -> Raids:
	return _raids


func defence() -> Defence:
	return _defence


func weather() -> Weather:
	return _weather


func shower() -> Shower:
	return _shower


func swimming() -> Swimming:
	return _swimming


func hoarding() -> Hoarding:
	return _hoarding


func rearing() -> Rearing:
	return _rearing


func fat() -> Fat:
	return _fat


func rest() -> Rest:
	return _rest


func wintering() -> Wintering:
	return _wintering


func seasons() -> Seasons:
	return _seasons


func frost() -> Frost:
	return _frost


func snow() -> Snow:
	return _snow


func waste() -> Waste:
	return _waste


func paving() -> Paving:
	return _paving


# Building walls, and filling places up.
func walling() -> Walling:
	return _walling


func clay() -> Clay:
	return _clay


func resin() -> Resin:
	return _resin


func climbing() -> Climbing:
	return _climbing


func sharing() -> Sharing:
	return _sharing


func cutting() -> Cutting:
	return _cutting


func nectar() -> Nectar:
	return _nectar


func aphids() -> Aphids:
	return _aphids


func roof() -> Roof:
	return _roof


# Whoever raises the first brood of a queen who has founded this nest herself, alone or among her first workers, or null.
func founder() -> Founding:
	return founding if founding != null else first_brood


# Whether the queen can lay here now that the player steers: one of the eggs that she has for what she has been fed.
func can_queen_lay(her: Ant) -> bool:
	return nest.queen.eggs > 0 and nest.queen.doing == Queen.Doing.MOVING and her.is_on_surface() and her.normal.y < -0.7 and not her.is_on_its_way() \
		and not nest.terrain.is_under_water(nest.queen.place) and Founding.place_for_egg(her.position, her.along(), self) != Vector2.INF


# She lays where the player has led her. That is where the brood is to lie (Brood.keep_there).
func let_queen_lay(her: Ant) -> void:
	var alone := founder()
	if alone != null and alone.can_lay(her, self):
		alone.lay_egg(her, self)
		return
	if not can_queen_lay(her):
		return
	var laid := colony.add_larva()
	laid.place = Founding.place_for_egg(her.position, her.along(), self)
	laid.is_royal = _is_queen_due(living_ants())
	nest.queen.eggs -= 1
	nest.queen.lay(laid.id)
	_brood.keep_there(laid, self)
	report(SimEvent.Type.LARVA_LAID, nest.id, laid.place, laid.id)


# How much food all ants have in their crops together, in crumbs.
func crumbs_in_crops() -> int:
	var food := 0.0
	for ant in living_ants():
		food += ant.crop
	return roundi(food / colony.food_per_crumb())


func eating() -> Eating:
	return _eating


func foods() -> Foods:
	return _foods


# What the crumb is of that the player's ant has in its jaws, or would take up with this deed.
func crumb_kind_here(deed_now: Handling.Deed) -> Crumb.Kind:
	var ant := find_ant(possessed_id)
	if ant == null:
		return Crumb.Kind.GRASS_SEED
	return _handling.kind_here(ant, self) if deed_now == Handling.Deed.TAKE_FOOD else ant.load_kind


func foraging() -> Foraging:
	return _foraging


func garden() -> Garden:
	return _garden


func harvest() -> Harvest:
	return _harvest


func handling() -> Handling:
	return _handling


# From how close ants take food that lies outside, in tiles.
func food_reach() -> float:
	return _foraging.food_reach


func thieves() -> Thieves:
	return _thieves


func nursing() -> Nursing:
	return _nursing


func swarming() -> Swarming:
	return _swarming


func messenger() -> Messenger:
	return _messenger


func closing() -> Closing:
	return _closing


func hauling() -> Hauling:
	return _hauling


# The worm has killed this ant. Whoever is near smells it.
#
# Nothing is left of one that it has swallowed.
func kill(ant: Ant, is_eaten := false) -> void:
	if ant.is_abroad:
		ant.health = 0.0  # Rivals sees to it.
		return
	var scene := scenes[ant.scene_id]
	_alarm.burst(self, scene, scene.nose_place(ant))
	_die(ant, is_eaten)


# An ant has brought a crumb to the store.
func store_crumb(ant: Ant) -> void:
	nest.share_out(colony.food)
	var before := colony.food
	var store := nest.store_near(ant.position)
	store.tidy(colony.crumbs_in(store.food))
	colony.store_crumb()
	store.food += colony.food - before
	store.lay(ant.load_kind)
	report(SimEvent.Type.FOOD_DEPOSITED, SceneSim.SceneId.NEST, ant.position, ant.id)


# Movement reads intent from the ant itself (sim/ant.gd), so the tick's input
# is written onto the player's ant before anything moves.
func _apply_input(input: TickInput) -> void:
	var ant := find_ant(possessed_id)
	if ant == null and possessed_id == nest.queen.ant_id and not colony.is_queen_dead and not input.is_away:
		ant = nest.queen.begin_to_be_led(self)  # The player has only been away.
	if ant == null:
		return
	if input.is_away:
		if ant.is_steered:
			ant.digs_by_strokes = false
			if ant == nest.queen.walker:
				ant.is_steered = false
				ant.move_intent = Vector2.ZERO
				ant.dig_intent = false
				if founding == null:
					nest.queen.leave(self)
			else:
				_foraging.take_over(ant)
		return
	if not ant.is_steered:
		ant.is_steered = true
		_eating.take_in_hand(ant)
		# Whatever it was doing, somebody else may do now.
		ant.state = Ant.State.IDLE
		if ant.carried != Ant.Carried.LARVA:
			_brood.let_go(ant)
	# While it chews at a leaf the thumb only rubs.
	ant.move_intent = _held_on(ant, input.move) if ant.chews_for <= 0.0 else Vector2.ZERO
	# In the garden strokes pull out mould, if there is any.
	var is_weeding := input.dig and _garden.is_weeding(ant, nest)
	if is_weeding and input.strokes > 0:
		_garden.pull(ant, input.strokes, self)
	# Soldiers do not dig, and a queen only does in a nest that she has founded herself, until the player leaves her for the first time.
	ant.dig_intent = input.dig and not is_weeding and (ant.caste == Ant.Caste.WORKER or (ant.is_wingless and (founding != null or nest.queen.is_founder)))
	ant.dig_aim = input.aim
	ant.digs_by_strokes = input.strokes != TickInput.STEADILY
	ant.strokes_due = mini(ant.strokes_due + input.strokes, Movement.MOST_STROKES_DUE) if ant.digs_by_strokes and ant.dig_intent else 0
	ant.tugs_due = mini(ant.tugs_due + input.tugs, MOST_TUGS_DUE)
	_cutting.go_round(ant, input.arc)
	_handling.act(ant, input.act, self)
	if input.go_on:
		go_on_as(_handling.other_to_go_on_as(ant, self))
		return  # Whatever else the thumb says is for the next one, from the next tick on.
	if input.fly and _swarming.offered(self) != null:
		go_on_as(_swarming.offered(self))
		return
	if input.alarm and not ant.is_abroad:
		_alarm.raise(ant, self)


# What a drag means to an ant that has just been taken into the nest. On the surface
# the thumb pointed toward the entrance, and that can be any way at all; in the nest
# the same drag might lead straight out again. So until the thumb turns or lifts, it
# means what it meant: go on in.
func _held_on(ant: Ant, drag: Vector2) -> Vector2:
	if ant.drag_in == Vector2.ZERO:
		return drag
	if drag == Vector2.ZERO or absf(ant.drag_in.angle_to(drag)) > _movement.still_held:
		ant.drag_in = Vector2.ZERO
		return drag
	return ant.along() * drag.length()


# Puts an ant into the nest, on the surface nearest `place`. There always is one: a nest
# that is open at its entrance has walls there.
func _enter_nest(ant: Ant, place: Vector2) -> void:
	_movement.place(ant, nest.terrain, place)
	if founding != null and ant.id == founding.queen_id:
		# She is the queen here, even if nobody else lives here yet.
		ant.scene_id = nest.id
		nest.queen.begin_with(ant)
		return
	nest.add_ant(ant)


# Adds an ant to the colony, at `place` in the nest, and returns it. It is idle:
# soldiers have nothing to do yet but eat, and a worker finds itself something to do
# (Foraging), unless the player has none.
func _add_colony_ant(caste: Ant.Caste, place: Vector2) -> Ant:
	var ant := colony.new_ant(_take_ant_id(), caste, _rng)
	ant.health = _raids.soldier_health
	_enter_nest(ant, place)
	if possessed_id < 0 and caste == Ant.Caste.WORKER and not is_rival():
		possessed_id = ant.id
	return ant


# A young queen comes out on the hill at once, whatever the weather, for trying things out (tools/colony_overlay.gd).
func _send_young_queen() -> void:
	var entrance := nest.entrances[0]
	var queen := _add_colony_ant(Ant.Caste.WINGED, nest.granary)
	queen.entrance_id = entrance.id
	go_out(queen)
	_swarming.waits = _swarming.waits_for


# What an ant does where it has got to (NestSim.update_ants). At an entrance it goes
# out. At the granary it puts down what it has brought and goes straight off again,
# because where that was there will be more; one that has brought nothing stays. The
# player's ant goes wherever the player takes it next.
func _arrive(ant: Ant) -> void:
	var entrance := nest.entrance_at(ant)
	if ant.is_abroad:
		ant.entrance_id = entrance.id
		leaving.append(ant)  # It is up to Rivals where it comes out.
		return
	if entrance != null:
		ant.entrance_id = entrance.id
		go_out(ant)
	elif ant.has_drunk:
		# There is nothing to put down. The others get it from mouth to mouth (Eating).
		_foods.come_home(ant, colony)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
	elif ant.carried == Ant.Carried.FOOD:
		if Nursing.goes_on_to_queen(ant, nest):
			return
		ant.carried = Ant.Carried.NOTHING
		store_crumb(ant)
		if _eating.is_on:
			ant.busy_left = LAYS_DOWN_FOR
		ant.state = Ant.State.FORAGING
		if ant.moves_store:
			# It has only been to another store.
			ant.moves_store = false
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
		elif nest.outings < 1.0 and _rng.next_float() >= nest.outings:
			ant.state = Ant.State.IDLE  # It is getting dark.
			ant.stride_left = 0.0
	elif _foods.is_on and ant.search_left > 0.0:
		# It has not looked in vain, but has helped to bring something home, or came home to eat.
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
	else:
		_foraging.settle(ant, _rng)


# Takes an ant out of the nest and onto the surface, by its entrance. The player's comes
# out on the side that the thumb points to.
func go_out(ant: Ant) -> void:
	nest.ants.erase(ant)
	if ant == nest.queen.walker:
		nest.queen.walker = null
	nest.entrance_of(ant).passages += 1
	_movement.leave(ant)
	ant.drag_in = Vector2.ZERO
	if ant.is_steered:
		surface.place_at_entrance(ant, ant.move_intent.angle())
	elif ant.state == Ant.State.HAULING_SPOIL:
		_hauling.set_out(ant, surface, _rng, _weather.gaps_at(ant.entrance_id))
	elif ant.state >= Ant.State.CARRYING_BROOD:
		surface.place_at_entrance(ant, _rng.float_between(-PI, PI))
	else:
		_foraging.set_out(ant, surface, _rng)
	surface.add_ant(ant)


# This entrance falls in (NestSim.cave_in), because it is a worm's and nobody has used it for a while (Weather), or because it leads nowhere any more (Closing). Returns whether it could.
func let_hole_fall_in(entrance: Entrance, leads_nowhere := false) -> bool:
	var cells := nest.cave_in(entrance, leads_nowhere)
	if not entrance.is_fallen_in:
		return false
	# Whoever draws it does so anew around each of these places only. A shaft that leans, or that was a wide one, is more than one.
	var places: Array[float] = [entrance.x]
	for cell in cells:
		var x := nest.terrain.cell_centre(cell).x
		if places.all(func(other: float) -> bool: return absf(other - x) > TOLD_APART):
			places.append(x)
	for x in places:
		report(SimEvent.Type.TILE_COLLAPSED, nest.id, Vector2(x, NestSim.FALLS_IN_TO / 2.0))
	go_by_another(entrance)
	return true


# Whoever is out and has come by this entrance goes home by another.
func go_by_another(entrance: Entrance) -> void:
	for ant in surface.ants:
		if ant.entrance_id != entrance.id:
			continue
		ant.entrance_id = surface.nearest_entrance(ant.position).id
		if ant.state == Ant.State.FORAGING and not ant.is_steered and (ant.has_food() or ant.has_drunk or not ant.forages()):
			ant.state = Ant.State.RETURNING  # It has only come out because its way home was closed.


# Takes an ant from the surface into the nest: over the rim of its entrance on the side
# it came from, facing down.
func come_in(ant: Ant) -> void:
	surface.ants.erase(ant)
	if surface.litter != null and surface.litter.is_dragging(ant):
		surface.litter.let_go(ant)
	if ant.carried == Ant.Carried.APHID:
		# In the dark it finds nothing to drink. It is food for the larvae then.
		ant.carried = Ant.Carried.MEAT
		ant.is_load_aphid = true
	var entrance := nest.entrance_of(ant)
	entrance.passages += 1
	_enter_nest(ant, nest.rim_toward(entrance, ant.position.x - entrance.place.x))
	_movement.face_in(ant, nest.terrain)
	if ant.alarm_left > 0.0:
		_alarm.hear_from_outside(nest, entrance)
	if ant.is_steered:
		ant.drag_in = ant.move_intent
	elif ant.state == Ant.State.HAULING_SPOIL:
		_hauling.go_on(ant, nest, _foraging.stride)


# DESIGN.md §3.3 step 7: the queen lays, everyone eats, larvae grow up, and
# whoever has gone without food for too long dies.
func _update_colony() -> void:
	var ants := living_ants()
	if is_every(COUNTS_EVERY):
		colony.count_castes(ants)
		nest.has_gardeners = colony.gardeners > 0
	nest.is_crowded = ants.size() + colony.larvae.size() >= room()
	nest.needs_room = ants.size() + colony.larvae.size() >= _digging.room_to_come(nest)
	nest.is_nursery_full = colony.larvae.size() >= Brood.room_in(nest)
	var has_room := not nest.is_crowded and not nest.is_nursery_full and not nest.terrain.is_under_water(nest.queen.place)
	var laid := _lay_for_food(ants, has_room) if _eating.is_on else colony.lay(tick_seconds, ants.size(), has_room and nest.queen.can_lay())
	if laid != null:
		nest.queen.lay(laid.id)
		laid.is_royal = _is_queen_due(ants)
		laid.place = Brood.birth_place(nest)
		report(SimEvent.Type.LARVA_LAID, SceneSim.SceneId.NEST, laid.place, laid.id)
	colony.brood_pace = _seasons.brood_pace()
	colony.feed(ants, tick_seconds, _eating.is_on, _seasons.hunger(false), _seasons.hunger(true))
	nest.share_out(colony.food)
	for larva in colony.take_grown():
		report(SimEvent.Type.LARVA_MATURED, SceneSim.SceneId.NEST, larva.place, larva.id)
		var ant := _add_colony_ant(Ant.Caste.WINGED if larva.is_royal else colony.next_caste(_rng), larva.place)
		_rearing.let_be_born(larva, ant)
		report(SimEvent.Type.ANT_BORN, SceneSim.SceneId.NEST, ant.position, ant.id)
	for larva in colony.take_starved():
		var carrier := find_ant(larva.carrier_id) if larva.is_carried else null
		if carrier != null:
			_brood.let_go(carrier)
		report(SimEvent.Type.LARVA_DIED, larva.scene_id, larva.place, larva.id)
	for larva in _brood.take_drowned(self, tick_seconds):
		report(SimEvent.Type.LARVA_DROWNED, larva.scene_id, larva.place, larva.id)
	for larva in _frost.take_frozen(self, tick_seconds):
		var bearer := find_ant(larva.carrier_id) if larva.is_carried else null
		if bearer != null:
			_brood.let_go(bearer)
		report(SimEvent.Type.LARVA_FROZE, larva.scene_id, larva.place, larva.id)
	for ant in ants:
		ant.age += tick_seconds * _seasons.ages()
		# The player's ant lives on for as long as the player is at it, and nobody drops a larva.
		var is_too_old := ant.life > 0.0 and ant.age >= ant.life and not ant.is_steered and ant.carried != Ant.Carried.LARVA
		if ant.reserve <= 0.0 or is_too_old:
			_die(ant)


# The queen lays for what she has eaten, and gets hungry. She is due a crumb when so much food comes
# in that it can feed more ants, and there is room for them, and in any case long before she
# starves. Returns the larva that she lays, or null.
func _lay_for_food(ants: Array[Ant], has_room: bool) -> Colony.Larva:
	var queen := nest.queen
	if _foods.is_on:
		var in_reach := colony.food + (_garden.to_spare * colony.food_per_crumb() if nest.lives_on_fungus else 0.0)
		for ant in ants:
			in_reach += ant.crop
		colony.reckon_eggs_by_hunger(tick_seconds, ants, in_reach, queen.eggs_per_crumb, 1.0 - _seasons.cold())
	else:
		colony.reckon_eggs(tick_seconds, ants.size(), queen.eggs_per_crumb)
	nest.is_queen_due = false
	nest.is_queen_hungry = false
	if colony.is_queen_dead:
		return null
	queen.reserve -= tick_seconds * _seasons.hunger(false)
	if not choice.has(Choice.Of.HUNGRY_QUEEN):
		queen.reserve = maxf(queen.reserve, tick_seconds)  # She is as hungry as she can be, and lives on.
	if queen.reserve <= 0.0:
		lose_queen()
		return null
	nest.is_queen_hungry = queen.crumbs == 0 and queen.hunger() >= _eating.queen_due_from
	# What there is of meat goes to the larvae first.
	var is_enough := not _foods.is_on or colony.meat + _garden.to_spare * colony.food_per_crumb() >= colony.food_per_crumb() * (1.0 + nest.wards.size() * 0.5)
	nest.is_queen_due = nest.is_queen_hungry \
		or (queen.crumbs == 0 and queen.eggs == 0 and has_room and is_enough and colony.next_larva >= queen.eggs_per_crumb)
	if queen.eggs == 0 or not has_room or not queen.can_lay():
		return null
	queen.eggs -= 1
	return colony.add_larva()


# The "garden" section, for those who grow one. Rivals only do if they are leaf-cutters (Rivals).
func _garden_section(tuning: Dictionary) -> Dictionary:
	return tuning.get("garden", {}) if not is_guest or is_kin or choice.ants == Choice.Ants.LEAF_CUTTERS else {}


# What the nest and the queen have to know of how ants eat.
func _tell_how_to_eat() -> void:
	nest.garden = _garden
	nest.lives_on_fungus = _garden.is_on and choice.ants == Choice.Ants.LEAF_CUTTERS
	colony.lives_on_fungus = nest.lives_on_fungus
	_foraging.takes_food = not nest.lives_on_fungus
	_foraging.cuts_leaves = _garden.is_on
	if surface != null:
		surface.wants_only_sweet = nest.lives_on_fungus
	nest.crumb_size = colony.food_per_crumb() if _eating.is_on else 0.0
	_eating.fresh_fills = _foods.fresh_fills if _foods.is_on else 1.0
	_eating.fat = _fat
	nest.queen.eggs_per_crumb = _eating.eggs_per_crumb if _eating.is_on else 0
	if _foods.is_on:
		nest.queen.eggs_per_crumb = _foods.eggs_per_piece
	colony.meat_per_larva = _foods.meat_per_larva if _foods.is_on else 0.0
	_foraging.has_meat = _foods.is_on
	_foraging.calls_for_help = _foods.calls_for_help if _foods.is_on else 1.0
	if _eating.is_on:
		nest.queen.lasts = _eating.queen_starve_time


# Without a section of its own there are no trees in this game. A colony from before there were any gets them.
func _take_trees(tuning: Dictionary) -> void:
	if is_guest:
		return
	var trees_tuning: Dictionary = tuning.get("trees", {})
	if trees_tuning.is_empty():
		surface.trunks.clear()
	else:
		surface.plant_trees(trees_tuning, world_seed, _rng)


# Leaves and sticks, for a new colony or one from before there were any.
func _take_litter(tuning: Dictionary, is_new: bool) -> void:
	if is_guest:
		return
	var litter_tuning: Dictionary = tuning.get("litter", {})
	surface.remember_twigs(tuning.get("surface", {}))
	if is_new:
		surface.litter = Litter.from_dict(litter_tuning, surface.size)
		if surface.litter != null:
			surface.litter.strew(surface, world_seed)
	elif not litter_tuning.is_empty():
		surface.litter.retune(litter_tuning)


# Without a section of its own there are none in this game. A colony from before there were any gets the wild ones.
func _take_plants(tuning: Dictionary) -> void:
	var plants_tuning: Dictionary = tuning.get("plants", {})
	if is_guest:
		pass  # They are there already.
	elif plants_tuning.is_empty():
		surface.plants = null
	elif surface.plants == null:
		surface.plants = Plants.from_dict(plants_tuning)
		surface.plants.lay_out(surface, world_seed, _seasons.year if _seasons != null and _seasons.is_on else 0.0)
	else:
		surface.plants.retune(plants_tuning)
	_eating.violet_fills = surface.plants.violet_fills if surface.plants != null else 1.0


# Whether the next egg is one for a queen: the colony is large enough, and there are not as many
# young queens yet as there are to be. Since v0.11 the player raises them (Rearing), and with `queens_from` at 0 nobody else does.
func _is_queen_due(ants: Array[Ant]) -> bool:
	if queens_wanted <= 0 or queens_from <= 0 or ants.size() < queens_from or daytime.days + daytime.hour < queens_from_day:
		return false
	return young_queens() < queens_wanted


# How many young queens there are: in the brood, with wings already, and those that have flown off.
func young_queens() -> int:
	return colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.is_royal).size() \
		+ living_ants().filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WINGED).size() + flown


# --- To the other nest and back (Kin) ---------------------------------------------------------------

# The player's ant leaves this ground for good. Returns the larva that it takes along, or null.
func let_leave(ant: Ant) -> Colony.Larva:
	var larva := ant.larva if ant.carried == Ant.Carried.LARVA else null
	if larva != null:
		colony.larvae.erase(larva)
	elif ant.larva != null:
		_brood.let_go(ant)  # It was only going to fetch that one.
	surface.ants.erase(ant)
	if ant.id == possessed_id:
		possessed_id = -1
	return larva


# An ant from another nest of this colony has just got to a hole of this one, and lives here from now on (Kin). What it has in its jaws comes with it.
func take_in(ant: Ant, entrance: Entrance, larva: Colony.Larva, is_yours: bool) -> void:
	ant.entrance_id = entrance.id
	ant.smelled_worm = -1
	surface.add_ant(ant)
	if larva != null:
		colony.adopt(larva)
		larva.carrier_id = ant.id
	if is_yours:
		possessed_id = ant.id
	come_in(ant)
	if larva != null:
		larva.scene_id = nest.id


# A worker of the player's has broken the ground open far from every other nest (Kin). Nobody lives here until some of the brood lies here, and there is no queen.
func begin_on_foot(ant: Ant) -> void:
	founding = null
	is_unsettled = true
	break_ground(ant)
	# There is no queen, but whoever works out ways through the nest goes by where she would be.
	nest.queen.home = nest.floor_below(Vector2(nest.entrances[0].x, 1.0))
	nest.queen.place = nest.queen.home


# There is some of the brood here now, on this floor. So workers move in (Commuting), and it is a nest like any other, only that it has no queen.
func settle_on_foot() -> void:
	is_unsettled = false
	var at := nest.floor_below(colony.larvae[-1].place - Vector2(0.0, 0.2))
	var ends := nest.floor_ends(at, NestSim.RAMP)
	nest.layout = _digging.layout_around(nest.terrain, nest.entrances[0].x, ends, at.y)
	nest.nursery = Vector2((ends.x + ends.y) / 2.0, at.y - 0.4)
	nest.is_nursery_yours = false
	nest.granary = Vector2(ends.x + 0.6 if nest.layout.chambers[0].side < 0 else ends.y - 0.6, at.y - 0.4)
	nest.stores = [NestSim.Store.new(nest.granary)] as Array[NestSim.Store]
	nest.larders.clear()
	if colony.meat > 0.0:
		_foods.larder_of(nest).food = colony.meat  # Somebody has brought some already.
	nest.share_out(0.0)
	nest.queen.home = at
	nest.queen.place = at
	nest.build_ways(_movement)
	chronicle.first_ground = nest.terrain.materials_snapshot()
	report(SimEvent.Type.NEST_FOUNDED, surface.id, surface.entrances[0].place)


# An ant from the other nest comes over the edge, and the player with it. It is one of this colony
# from now on.
func welcome(ant: Ant, place: Vector2, larva: Colony.Larva) -> void:
	ant.id = _take_ant_id()
	ant.entrance_id = surface.nearest_entrance(place).id
	ant.smelled_worm = -1
	ant.alarm_left = 0.0
	ant.position = place
	if ant.burden != null:
		ant.burden.id = _take_ant_id()
	surface.add_ant(ant)
	possessed_id = ant.id
	if larva != null:
		colony.adopt(larva)
		larva.carrier_id = ant.id


# The queen has died, of hunger, by a worm or by strangers. If the player has steered her the next ant is the one to go on as.
func lose_queen() -> void:
	var her := nest.queen
	var was_led := her.is_led()
	colony.lose_queen()
	report(SimEvent.Type.QUEEN_DIED, SceneSim.SceneId.NEST, her.place)
	if was_led:
		var dead := her.walker
		her.walker = null
		go_on_after(dead)
	her.walker = null


# A bird has caught the young queen, or strangers have killed her. Nothing is left of her.
func lose_young_queen(queen: Ant) -> void:
	_die(queen, true)


# The id of the next ant that is none of this colony.
func take_stranger_id() -> int:
	_next_stranger_id -= 1
	return _next_stranger_id + 1


# The player goes on here as whoever is nearest to the entrance.
func take_anybody() -> void:
	var entrance := nest.entrances[0]
	for caste: Ant.Caste in [Ant.Caste.WORKER, Ant.Caste.SOLDIER, Ant.Caste.GARDENER]:
		var next := SpatialIndex.nearest(nest.ants, caste, Vector2(entrance.x, 0.0))
		if next == null:
			next = SpatialIndex.nearest(surface.ants, caste, entrance.place)
		if next != null:
			possessed_id = next.id
			return


# Takes an ant that has died out of the world. A crumb or a load of spoil is lost with it. A
# larva lies where it was. What is left of the ant itself is food (Remains).
func _die(ant: Ant, is_eaten := false) -> void:
	if ant.is_abroad:
		ant.health = 0.0  # Rivals sees to it.
		return
	_brood.let_go(ant)
	_snow.let_go(ant, self)
	_waste.let_go(ant, self)
	_paving.let_go(ant, self)
	_resin.let_go(ant, self)
	scenes[ant.scene_id].ants.erase(ant)
	if ant == nest.queen.walker:
		nest.queen.walker = null
	if ant.caste == Ant.Caste.WINGED and ant.mated >= 1.0:
		queens_lost += 1  # She had set out already, so the next one flies only in another year (Kin).
	if colony.crumbs_per_dead_ant > 0 and not is_eaten and not _waste.is_meat_short(colony):
		_waste.add_dead(ant, scenes[ant.scene_id], nest)
	elif colony.crumbs_per_dead_ant > 0 and not is_eaten:
		var is_in_nest := ant.scene_id == SceneSim.SceneId.NEST
		var body := Remains.new(Remains.Of.WORKER if ant.caste == Ant.Caste.WORKER or ant.caste == Ant.Caste.GARDENER else Remains.Of.SOLDIER, ant.id,
			ant.position + ant.normal * 0.2 if is_in_nest else ant.position, colony.crumbs_per_dead_ant, colony.remains_last)
		body.falls = NestSim.JUST_FALLING if is_in_nest else 0.0  # It drops off the wall.
		body.bearing = ant.bearing
		body.facing_sign = ant.facing_sign if ant.facing_sign != 0 else 1
		scenes[ant.scene_id].remains.append(body)
		if is_in_nest:
			nest.way_to_remains = null
	report(SimEvent.Type.ANT_DIED, ant.scene_id, ant.position, ant.id)
	go_on_after(ant)


# If this was the player's ant, the player goes on as another at once: it has died, or it cannot move any more (Snow).
func go_on_after(ant: Ant) -> void:
	if ant.id == possessed_id:
		report(SimEvent.Type.POSSESSED_ANT_DIED, ant.scene_id, ant.position, ant.id)
		_possess_another(ant)


# A stiff ant has got warm again and goes on living (Snow). Outside it goes home.
func wake(ant: Ant, scene: SceneSim) -> void:
	if scene == nest:
		_enter_nest(ant, ant.position)
	else:
		surface.add_ant(ant)
	_foraging.take_over(ant)
	if scene != nest:
		ant.state = Ant.State.RETURNING
	report(SimEvent.Type.ANT_WOKE_UP, scene.id, ant.position, ant.id)
	if possessed_id < 0:
		possessed_id = ant.id


# One that has been stiff for too long is dead. It lies there like any other.
func bury(ant: Ant, scene: SceneSim) -> void:
	scene.ants.append(ant)
	_die(ant)


# The ant that the player could go on as now, or null (Handling).
func other_to_go_on_as() -> Ant:
	var ant := find_ant(possessed_id)
	return _handling.other_to_go_on_as(ant, self) if ant != null else null


# The player goes on as another ant, which is near the one it was so far (Handling). That one
# lives on by itself.
func go_on_as(other: Ant) -> void:
	var before := find_ant(possessed_id)
	if other == null or before == null or other == before:
		return
	before.is_biting = false
	before.was_acting = false
	if before == nest.queen.walker:
		if before.carried == Ant.Carried.SPOIL:
			nest.put_dirt(NestSim.nose_of(before), before.load_cells, before.load_clay)
			before.carried = Ant.Carried.NOTHING
		before.is_steered = false
		nest.queen.leave(self)
	else:
		_foraging.take_over(before)
	if other.id == nest.queen.ant_id:
		left_for_queen = before.id
		other = nest.queen.begin_to_be_led(self)
	possessed_id = other.id
	_leading.hand_over(before, other)
	# The button is still held.
	other.was_acting = true
	report(SimEvent.Type.POSSESSED_ANT_CHANGED, other.scene_id, other.position, other.id)


# The player's ant has died, and the player goes on at once as the nearest worker
# (DESIGN.md §7.4): one in the same scene if there is any, or else the nearest in the
# other to the entrance that the dead one used last. With none left at all, the next one
# born will do.
#
# If the worm has killed it, the nearest is likely to be next. So those that see the worm
# are only taken when there are no others.
func _possess_another(dead: Ant) -> void:
	var companion := _leading.next_after(dead) if _leading.has_leader(dead) else null
	if companion != null:
		# One of those that have come along goes on, and the others behind it.
		possessed_id = companion.id
		_leading.pass_to(companion)
		return
	var others := living_ants().filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER and not ant.is_abroad \
		and not _raids.is_seen_from(ant.position, ant.scene_id))
	if not others.is_empty():
		var here := others.filter(func(ant: Ant) -> bool: return ant.scene_id == dead.scene_id)
		if not here.is_empty():
			possessed_id = SpatialIndex.nearest(here, Ant.Caste.WORKER, dead.position).id
			return
		var by := nest.entrance_of(dead)
		possessed_id = SpatialIndex.nearest(others, Ant.Caste.WORKER,
			Vector2(by.x, 0.0) if dead.scene_id == SceneSim.SceneId.SURFACE else by.place).id
		return
	var next := SpatialIndex.nearest(scenes[dead.scene_id].ants, Ant.Caste.WORKER, dead.position)
	if next == null:
		var entrance := nest.entrance_of(dead)
		if dead.scene_id == SceneSim.SceneId.SURFACE:
			next = SpatialIndex.nearest(nest.ants, Ant.Caste.WORKER, Vector2(entrance.x, 0.0))
		else:
			next = SpatialIndex.nearest(surface.ants, Ant.Caste.WORKER, entrance.place)
	if next == null:
		# There are only soldiers left.
		next = SpatialIndex.nearest(living_ants(), Ant.Caste.SOLDIER, dead.position)
	if next == null:
		next = SpatialIndex.nearest(living_ants(), Ant.Caste.GARDENER, dead.position)
	possessed_id = next.id if next != null else -1


# What another colony on the same land has just done, for whoever shows this one (Kin).
func pass_on(event: SimEvent) -> void:
	_events.append(event)


func report(type: SimEvent.Type, scene_id: SceneSim.SceneId, position: Vector2, subject_id := -1) -> void:
	_events.append(SimEvent.new(type, scene_id, position, subject_id))


# Ids are handed out in sequence and never reused, so id order is the order
# ants came into the world.
# The next ant that is born here gets this one.
func next_ant_id() -> int:
	return _next_ant_id


func _take_ant_id() -> int:
	var ant_id := _next_ant_id
	_next_ant_id += 1
	return ant_id


# Whether the nest map has this place. Reports it if not.
static func _has_place(nest_map: Dictionary, key: String) -> bool:
	var place = nest_map.get(key)
	if place is Array and place.size() == 2 and _is_number(place[0]) and _is_number(place[1]):
		return true
	push_error("World: the nest map needs \"%s\" as [x, y] in tiles." % key)
	return false


static func _place(nest_map: Dictionary, key: String) -> Vector2:
	return Vector2(float(nest_map[key][0]), float(nest_map[key][1]))


static func _is_number(value) -> bool:
	return value is float or value is int
