# sim/surface_sim.gd
# The surface: open ground above the nest, seen from above (DESIGN.md §10.1), with
# holes that lead into the nest, food lying on it here and there, and stones and twigs
# in the way.
#
# Not to be confused with Surface, the outline ants crawl on in the nest. Out here
# there is nothing to crawl along: an ant walks wherever it likes (Movement.walk), only
# not over a stone or a twig.
class_name SurfaceSim
extends SceneSim

# The keys this class reads from the "surface" section of data/tuning.json: those
# that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["width_tiles", "height_tiles", "food_source_count", "food_respawn_interval",
	"food_smell_reach", "food_smell_near", "wind_turn_interval", "earth_steepness", "stone_radius_min", "stone_radius_max", "twig_length_min", "twig_length_max", "twig_radius"]
const ZERO_OR_MORE: Array[String] = ["food_per_source", "food_per_source_far", "food_distance_min", "food_smell_widening",
	"wind_turn_deg", "stone_count", "twig_count"]
const WHOLE: Array[String] = ["width_tiles", "height_tiles", "food_source_count", "food_per_source", "food_per_source_far",
	"stone_count", "twig_count"]
# What a surface is built with and keeps.
const FIXED: Array[String] = ["width_tiles", "height_tiles", "food_source_count", "stone_count", "stone_radius_min",
	"stone_radius_max", "twig_count", "twig_length_min", "twig_length_max", "twig_radius"]
# What WorldState leaves out besides. It is told anew on every tick (Rivals).
const NOT_KEPT_OF_THEIRS: Array[String] = ["others_entrances", "friends", "friends_entrances"]
# What the Land keeps for this surface. Until v0.11 a surface had all of it itself, so a colony that was kept then has it here (WorldState).
const KEPT_BY_LAND: Array[String] = [
	"size", "obstacles", "earth", "sources", "drops", "snippets", "snippet_changes", "insects", "has_kinds", "wind", "puddles", "_puddles_for",
	"puddle_level", "puddle_pace", "pace", "is_winter", "pulls", "regrowth", "_wind_goal", "_wind_left", "_obstacle_near", "obstacle_changes", "roof_changes", "_twigs",
	"wounds", "wounds_opened", "herds", "hunters", "strays", "trunks", "crown", "falls_near", "shade", "leaves_far", "litter", "plants", "fewer"]
# Food lies at least this far from the edge, in tiles, so that it is never half
# hidden there.
const EDGE_MARGIN := 3.0
# Where the entrance is on land without a nest: so far away that nobody ever gets there.
const NOWHERE := Vector2(-1000.0, -1000.0)
# An entrance that would open below a stone or a twig opens so far beside it, in tiles. Around a nest in the middle there are none in the way.
const HOLE_TO_OBSTACLE := 1.0
# Hollows: how far the smallest and the largest reach, in tiles, and what their places come from besides the seed.
const PUDDLE_REACH := Vector2(0.7, 2.3)
const PUDDLE_SEED := 4711
const TREE_SEED := 3301
# How often to look for a better place for food before making do with the last.
const MOST_TRIES := 100
# Stones and twigs lie at least this far from each other, in tiles, so that ants always
# get through between two of them, and never have to do with more than one at a time.
const OBSTACLE_GAP := 3.6
# An ant is told of an obstacle if the middle of its tile is no further than this from the
# edge. That is less than half the gap, so no tile is that close to two of them.
const OBSTACLE_NEAR := 1.7
# They keep this far from the first entrance, and from the line on which any other may
# open one day (put_on_the_ground).
const OBSTACLE_TO_ENTRANCE := 7.0
const OBSTACLE_TO_OPENINGS := 2.5
# And food keeps this far from them, so that none of it lies underneath.
const FOOD_TO_OBSTACLE := 1.5
# Where another colony has its nest nothing to eat lies at first within so many tiles.
const FOOD_TO_NEW_NEST := 8.0
# Earth that is dropped on one of them ends up so far beside it.
const EARTH_TO_OBSTACLE := 0.2
# How wide the strip is that the wind carries a smell in, where it begins, to either side, in
# tiles.
const SMELL_HALF_WIDTH := 0.8
# How fast the wind goes round when it turns, in radians a second.
const WIND_TURN_RATE := 0.07
# A stone is at most this much longer than it is wide, as a share of its width. And twigs
# are thicker or thinner than twig_radius by up to this share.
const STONE_STRETCH := 0.45
const TWIG_SPREAD := 0.25


# One place where food lies: crumbs, close together.
class FoodSource:
	var position := Vector2.ZERO
	var crumbs := 0
	var kind := Crumb.Kind.GRASS_SEED
	# How many there were when it was full.
	var full := 0
	# Whether it lies under the snow (Snow). Then nobody gets at it, and nobody smells it from afar.
	var is_buried := false
	# Whether these are the seeds of a plant, that winter has covered (Plants). Then nothing else grows in their place.
	var is_plants := false
	# Whether this drop is the sap of a plant that has been cut (Cutting). Then there is no other one when it is empty.
	var is_sap := false

	static func under(place: Vector2, of: Crumb.Kind, count: int) -> FoodSource:
		var source := FoodSource.new()
		source.position = place
		source.kind = of
		source.crumbs = count
		source.full = count
		source.is_plants = true
		return source


# The ground itself, and all that is on it and belongs to nobody. A rival colony has the same one.
var land := Land.new()
var size: Vector2:
	get: return land.size
	set(to): land.size = to
# Where the first entrance of the nest is: in the middle, unless a young queen has chosen another place (Founding). As long as nobody lives here it is
# nowhere, and so are all the others.
var nest_at := Vector2.ZERO
var is_wild := false
var obstacles: Array[Obstacle]:
	get: return land.obstacles
	set(to): land.obstacles = to
# What has been carried out of the nest, where it lies.
var earth: EarthField:
	get: return land.earth
	set(to): land.earth = to
var sources: Array[FoodSource]:
	get: return land.sources
	set(to): land.sources = to
# Where there is something sweet to drink, and the dead insects that lie about (Foods).
var drops: Array[FoodSource]:
	get: return land.drops
	set(to): land.drops = to
# Pieces of plants that have been cut off and lie about (Cutting), the oldest first, and how often that has changed.
var snippets: Array[Cutting.Snippet]:
	get: return land.snippets
	set(to): land.snippets = to
var snippet_changes: int:
	get: return land.snippet_changes
	set(to): land.snippet_changes = to
var insects: Array[Insect]:
	get: return land.insects
	set(to): land.insects = to
# Whether the workers look for meat now, and with how much in its crop an ant still wants to drink.
# Foods says so. What they have no use for does not draw them.
var is_meat_wanted := true
var thirsty_below := 0.0
# Where leaves have been cut lately and there are more to be had for the garden: ants smell that (Harvest).
var cut_leaves := PackedVector2Array()
# Whether nothing else draws them than what is sweet: leaf-cutters have no use for seeds, meat or the dead (Garden).
var wants_only_sweet := false
# Whether the food that grows here is of different kinds (Crumb). Foods sees to that.
var has_kinds: bool:
	get: return land.has_kinds
	set(to): land.has_kinds = to
# How far the wind carries the smell of a source, in tiles, by how much it gets wider on
# every tile of the way, to either side, and how far it can be smelled all round, wherever
# the wind goes.
var food_smell_reach: float
var food_smell_widening: float
var food_smell_near: float
# Where the wind blows to, in radians clockwise from the right.
var wind: float:
	get: return land.wind
	set(to): land.wind = to
# The holes of the other colony on this land, if there is one (Rivals). It is their very list.
var others_entrances: Array[Entrance] = []
# The same ground as the other nests of this colony have it, with the ants that live there and are outside now. And all the holes of those (Kin).
var friends: Array[SurfaceSim] = []
var friends_entrances: Array[Entrance] = []
# How long it takes to push through what lies over a hole (Roof), and how long a tick is, both in seconds. And goes up whenever a roof has changed.
var pushes_through := 0.0
var seconds_a_tick := 0.05
var roof_changes: int:
	get: return land.roof_changes
	set(to): land.roof_changes = to
# How long the next empty source has been growing back, in seconds.
# Hollows in which water stands after a rain: where, and how far each reaches when it is full (z), in tiles. How full
# they are, from 0 to 1, and how fast one walks through them, as a share (Weather).
var puddles: Array[Vector3]:
	get: return land.puddles
	set(to): land.puddles = to
var _puddles_for: int:
	get: return land.puddles_for
	set(to): land.puddles_for = to
var puddle_level: float:
	get: return land.puddle_level
	set(to): land.puddle_level = to
var puddle_pace: float:
	get: return land.puddle_pace
	set(to): land.puddle_pace = to
# How fast one walks on it now, as a share of the usual, and how much likelier each kind of food is to be what grows
# next (Seasons).
var pace: float:
	get: return land.pace
	set(to): land.pace = to
var is_winter: bool:
	get: return land.is_winter
	set(to): land.is_winter = to
var pulls: PackedFloat32Array:
	get: return land.pulls
	set(to): land.pulls = to
var regrowth: float:
	get: return land.regrowth
	set(to): land.regrowth = to

var _food_per_source: int
var _food_per_source_far: int
var _food_respawn_interval: float
var _food_distance_min: float
var _wind_turn_interval: float
var _wind_turn: float
# Where the wind is turning to, and how long until it turns again, in seconds.
var _wind_goal: float:
	get: return land.wind_goal
	set(to): land.wind_goal = to
var _wind_left: float:
	get: return land.wind_left
	set(to): land.wind_left = to
# The values of FIXED it was built with.
var _built_with := {}
# For each tile, indexed y * width + x, which of the obstacles is near it, or -1.
var _obstacle_near: PackedInt32Array:
	get: return land.obstacle_near
	set(to): land.obstacle_near = to
# Goes up whenever one has come or gone, or got thinner, so that whoever draws them can tell. And how large new twigs
# are, from the tuning.
var obstacle_changes: int:
	get: return land.obstacle_changes
	set(to): land.obstacle_changes = to
var _twigs: Dictionary:
	get: return land.twigs
	set(to): land.twigs = to
# Where the bark of the pine is hurt, and resin comes out (Resin), and how many such wounds there have been so far.
var wounds: Array[Resin.Wound]:
	get: return land.wounds
	set(to): land.wounds = to
var wounds_opened: int:
	get: return land.wounds_opened
	set(to): land.wounds_opened = to
# The aphids on its plants, those who have come to eat them, and those that crawl over the ground to a plant (Aphids).
var herds: Array[Aphids.Herd]:
	get: return land.herds
	set(to): land.herds = to
var hunters: Array[Aphids.Hunter]:
	get: return land.hunters
	set(to): land.hunters = to
var strays: Array[Aphids.Stray]:
	get: return land.strays
	set(to): land.strays = to
# The trees at the edge of the map, or none, and what the "trees" section of data/tuning.json says about them: how far from the bark their
# leaves reach, in tiles, how much of what may come from a tree lies under one, as a share, and how much of the light they take there.
var trunks: Array[Trunk]:
	get: return land.trunks
	set(to): land.trunks = to
var crown: float:
	get: return land.crown
	set(to): land.crown = to
var falls_near: float:
	get: return land.falls_near
	set(to): land.falls_near = to
var shade: float:
	get: return land.shade
	set(to): land.shade = to
# How many leaves fall far from the oak, as a share of the usual.
var leaves_far: float:
	get: return land.leaves_far
	set(to): land.leaves_far = to
# Leaves and small sticks, or null if there are none in this game (Litter).
var litter: Litter:
	get: return land.litter
	set(to): land.litter = to
# The plants that stand here, or null if there are none in this game. And how much more seldom each kind of food comes from nowhere
# because of them, as a share of the usual, by Crumb.Kind.
var plants: Plants:
	get: return land.plants
	set(to): land.plants = to
var fewer: PackedFloat32Array:
	get: return land.fewer
	set(to): land.fewer = to


# Builds the surface from the "surface" tuning section, with the first of the nest's
# entrances in the middle, stones and twigs lying about, and every source full. Returns
# null after push_error if anything is missing or out of range.
static func from_dict(surface_tuning: Dictionary, nest_entrances: Array[Entrance], rng: Rng) -> SurfaceSim:
	if not is_tuning_valid(surface_tuning):
		return null
	var surface := SurfaceSim.new(SceneId.SURFACE)
	surface.size = Vector2(float(surface_tuning["width_tiles"]), float(surface_tuning["height_tiles"]))
	surface.nest_at = surface.size * Vector2(float(surface_tuning.get("nest_share", 0.5)), 0.5)
	surface.entrances = nest_entrances
	surface.earth = EarthField.bare(surface.size, float(surface_tuning["earth_steepness"]))
	for entrance in nest_entrances:
		surface.put_on_the_ground(entrance)
	for key in FIXED:
		surface._built_with[key] = float(surface_tuning[key])
	surface._strew(surface_tuning, rng)
	surface._take(surface_tuning)
	for i in range(int(surface_tuning["food_source_count"])):
		surface.sources.append(FoodSource.new())
		surface._grow(surface.sources[i], rng)
	return surface


# A surface for another colony that lives on the same land, with the first entrance of its nest at `place`. Whatever is in the way there makes room. Returns null after
# push_error if anything is missing or out of range.
static func on_land_of(host: SurfaceSim, place: Vector2, surface_tuning: Dictionary, nest_entrances: Array[Entrance]) -> SurfaceSim:
	if not is_tuning_valid(surface_tuning):
		return null
	var surface := SurfaceSim.new(SceneId.SURFACE)
	surface.land = host.land
	surface.lying = host.lying
	surface.nest_at = place
	surface.entrances = nest_entrances
	host.obstacles = host.obstacles.filter(func(obstacle: Obstacle) -> bool: return obstacle.distance_to(place) >= OBSTACLE_TO_ENTRANCE)
	host._note_all_tiles()
	for source: FoodSource in host.sources + host.drops:
		if source.crumbs > 0 and source.position.distance_to(place) < FOOD_TO_NEW_NEST:
			source.crumbs = 0  # It comes again somewhere else.
	for entrance in nest_entrances:
		surface.put_on_the_ground(entrance)
	surface._built_with = host._built_with
	surface._take(surface_tuning)
	return surface


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(surface_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("SurfaceSim", surface_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	var furthest := Vector2(float(surface_tuning["width_tiles"]), float(surface_tuning["height_tiles"])) / 2.0 \
		- Vector2(EDGE_MARGIN, EDGE_MARGIN)
	# In the corners there is room for food a little beyond this, but hardly any.
	if float(surface_tuning["food_distance_min"]) > maxf(furthest.x, furthest.y):
		push_error("SurfaceSim: food_distance_min leaves no room for food on ground of this size.")
		return false
	for keys in [["stone_radius_min", "stone_radius_max"], ["twig_length_min", "twig_length_max"]]:
		if float(surface_tuning[keys[0]]) > float(surface_tuning[keys[1]]):
			push_error("SurfaceSim: %s must not be above %s." % keys)
			return false
	return true


# Whether retune() would take these values: those from_dict() would, on ground of
# the same size, with as many sources and the same things in the way. Reports what is
# wrong.
func accepts(surface_tuning: Dictionary) -> bool:
	if not is_tuning_valid(surface_tuning):
		return false
	for key in FIXED:
		if float(surface_tuning[key]) != _built_with[key]:
			push_error("SurfaceSim: %s cannot change while the world runs." % key)
			return false
	return true


# Takes new values between ticks (World.retune). Food that is already there stays
# as it is. Refuses, changing nothing, what accepts() refuses. Returns whether the
# values were taken.
func retune(surface_tuning: Dictionary) -> bool:
	if not accepts(surface_tuning):
		return false
	if earth == null:
		earth = EarthField.bare(size, float(surface_tuning["earth_steepness"]))  # Kept before earth had a height.
	_take(surface_tuning)
	return true


# Food grows back one empty source at a time: every food_respawn_interval seconds
# one of them is full again, however many are empty, and somewhere else. So that
# interval alone caps what the surface yields, whatever the number of ants looking.
func regrow(dt: float, rng: Rng) -> void:
	for source in sources:
		if source.crumbs == 0 and not source.is_plants:
			regrowth += dt
			if regrowth >= _food_respawn_interval:
				regrowth = 0.0
				_grow(source, rng)
			return


func crumbs_left() -> int:
	var crumbs := 0
	for source in sources:
		crumbs += source.crumbs
	return crumbs


# The nearest source within `reach` tiles that has any food left, or null.
func food_near(place: Vector2, reach: float) -> FoodSource:
	var nearest: FoodSource = null
	for source in sources:
		var distance := place.distance_to(source.position)
		if source.crumbs > 0 and not source.is_buried and distance <= reach:
			nearest = source
			reach = distance
	return nearest


# The nearest drop within `reach` tiles that has any left in it, or null.
func drop_near(place: Vector2, reach: float) -> FoodSource:
	var nearest: FoodSource = null
	for drop in drops:
		var distance := place.distance_to(drop.position)
		if drop.crumbs > 0 and distance <= reach:
			nearest = drop
			reach = distance
	return nearest


# The nearest insect whose edge is within `reach` tiles, or null.
func insect_near(place: Vector2, reach: float) -> Insect:
	var nearest: Insect = null
	for insect in insects:
		var distance := insect.distance_to(place)
		if insect.pieces > 0 and distance <= reach:
			nearest = insect
			reach = distance
	return nearest


# How strongly a source smells at a place, from 0 to 1.
#
# This is no pheromone. No ant lays it, and it neither spreads nor fades: it is there
# for as long as the food is.
func smell_of(source: FoodSource, place: Vector2) -> float:
	return food_smell_at(source.position, place)


# The same for anything that smells as food does, wherever it lies.
func food_smell_at(origin: Vector2, place: Vector2) -> float:
	return smell_from(origin, place, food_smell_reach, food_smell_near)


# And for an insect. That smells all round its edge, and not only round its middle.
func insect_smell_at(insect: Insect, place: Vector2) -> float:
	return maxf(food_smell_at(insect.position, place), 1.0 - maxf(insect.distance_to(place), 0.0) / food_smell_near if food_smell_near > 0.0 else 0.0)


# How strongly something smells at a place, from 0 to 1. The wind carries its smell off in a
# strip that gets wider and weaker, down to nothing after `reach` tiles. Upwind it can only be
# smelled from within `near` tiles.
func smell_from(origin: Vector2, place: Vector2, reach: float, near: float) -> float:
	var away := place - origin
	var close_by := maxf(1.0 - away.length() / near, 0.0) if near > 0.0 else 0.0
	var way := Vector2.from_angle(wind)
	var along := away.dot(way)
	if along <= 0.0 or along >= reach:
		return close_by
	var across := away.cross(way) / (SMELL_HALF_WIDTH + along * food_smell_widening)
	return maxf(close_by, (1.0 - along / reach) * maxf(1.0 - across * across, 0.0))


# The source that smells strongest at a place, or null if there is nothing to smell.
func food_smelled(place: Vector2) -> FoodSource:
	var found: FoodSource = null
	var strongest := 0.0
	for source in sources:
		if source.crumbs > 0 and not source.is_buried and smell_of(source, place) > strongest:
			strongest = smell_of(source, place)
			found = source
	return found


# Where the food lies that smells strongest at a place: a source, or something that has died.
# Vector2.INF if there is nothing to smell. With an ant it is only what that one has any use for.
func smelliest_near(place: Vector2, ant: Ant = null) -> Vector2:
	var source := food_smelled(place) if ant == null or not wants_only_sweet else null
	var found := source.position if source != null else Vector2.INF
	var strongest := smell_of(source, place) if source != null else 0.0
	for body in remains if ant == null or not wants_only_sweet else []:
		if body.crumbs > 0 and food_smell_at(body.position, place) > strongest:
			strongest = food_smell_at(body.position, place)
			found = body.position
	for drop in drops if ant == null or ant.crop < thirsty_below else []:
		if drop.crumbs > 0 and food_smell_at(drop.position, place) > strongest:
			strongest = food_smell_at(drop.position, place)
			found = drop.position
	for herd in herds if ant == null or ant.crop < thirsty_below else []:
		# Aphids' drops smell as well, if there are enough of them.
		var plant := plants.find(herd.plant_id) if herd.ready >= Aphids.DROPS_TO_FILL and plants != null else null
		if plant != null and food_smell_at(plant.place, place) > strongest:
			strongest = food_smell_at(plant.place, place)
			found = plant.place
	for leaves in cut_leaves if ant != null else PackedVector2Array():
		if food_smell_at(leaves, place) > strongest:
			strongest = food_smell_at(leaves, place)
			found = leaves
	for insect in insects if ant == null or is_meat_wanted else []:
		if insect.pieces > 0 and insect_smell_at(insect, place) > strongest:
			strongest = insect_smell_at(insect, place)
			found = insect.position
	if plants != null and (ant == null or not wants_only_sweet):
		# So do the seeds that have fallen from them. There can be hundreds, and nearly all are too far away or upwind: those are out at once.
		var crumbs := lying.crumbs
		var way := Vector2.from_angle(wind)
		var near_squared := food_smell_near * food_smell_near
		for i in range(crumbs.size()):
			var away := place - crumbs[i]
			var along := away.dot(way)
			if (along <= 0.0 or along >= food_smell_reach or absf(away.cross(way)) >= SMELL_HALF_WIDTH + along * food_smell_widening) and away.length_squared() >= near_squared:
				continue
			if not is_left_alone(i) and food_smell_at(crumbs[i], place) > strongest:
				strongest = food_smell_at(crumbs[i], place)
				found = crumbs[i]
	return found


# Whether the workers leave this one alone, by its number in loose_crumbs: the player has just put it down, perhaps to plant it.
func is_left_alone(index: int) -> bool:
	return plants != null and index < loose_yours.size() and loose_yours[index] == 1 and loose_ages[index] < plants.roots_in + 2.0


# The nearest crumb that lies about within `reach` tiles for a worker to take: its place in loose_crumbs, or -1.
func crumb_for_worker(place: Vector2, reach: float) -> int:
	var crumbs := lying.crumbs
	var found := -1
	for number in lying.where_crumbs_lie.numbers_near(crumbs, place, reach):
		if crumbs[number].distance_to(place) <= reach and not is_left_alone(number):
			reach = crumbs[number].distance_to(place)
			found = number
	return found


# Lets the wind blow from somewhere, by chance.
func start_wind(rng: Rng) -> void:
	wind = rng.float_between(-PI, PI)
	_wind_goal = wind
	_wind_left = _wind_turn_interval * rng.float_between(0.5, 1.5)


# The wind turns now and then, and so food that nobody could smell comes into reach, and
# other food drops out of it. It goes round slowly: ants, and the player, can follow.
func blow(dt: float, rng: Rng) -> void:
	_wind_left -= dt
	if _wind_left <= 0.0:
		_wind_left = _wind_turn_interval * rng.float_between(0.5, 1.5)
		_wind_goal = wrapf(wind + rng.float_between(-_wind_turn, _wind_turn), -PI, PI)
	wind = wrapf(rotate_toward(wind, _wind_goal, WIND_TURN_RATE * dt), -PI, PI)


# DESIGN.md §3.3 step 6: moves every ant in id order, the one the player steers by the
# thumb and any other as it chooses. Returns the ants that have walked into the
# entrance, to be taken into the nest by World.
func update_ants(movement: Movement, foraging: Foraging, hauling: Hauling, dt: float, rng: Rng, events: Array[SimEvent]) -> Array[Ant]:
	var home: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered and (ant.state >= Ant.State.CARRYING_BROOD or ant.busy_left > 0.0):
			continue  # Those are up to Brood and Defence, or are eating.
		if ant.plant_id >= 0:
			continue  # It is up on a plant (Climbing).
		if ant.altitude > 0.0:
			continue  # She is in the air (Swarming).
		var before := ant.position
		if litter != null and litter.is_dragging(ant) and not ant.is_steered:
			litter.drag(ant, self, movement, dt)
			ant.position = ant.position.clamp(Vector2.ZERO, size)
			continue
		if ant.is_steered:
			var strength := minf(ant.move_intent.length(), 1.0) if ant.insect_id < 0 else 0.0
			if strength > 0.0:
				ant.wanted_bearing = ant.move_intent.angle()
				movement.walk(ant, strength, dt, self)
		elif ant.state == Ant.State.HAULING_SPOIL:
			hauling.choose_way(ant, self)
			movement.walk(ant, 1.0, dt, self)
			if hauling.is_far_enough(ant, self):
				hauling.drop(ant, self)
				events.append(SimEvent.new(SimEvent.Type.SPOIL_DROPPED, id, ant.position, ant.id))
		else:
			foraging.choose_way(ant, self, dt, rng)
			movement.walk(ant, 1.0, dt, self)
		ant.position = beside_trunks(ant.position.clamp(Vector2.ZERO, size), ant.bearing)
		if plants != null:
			ant.position = plants.beside_stems(ant.position, ant.bearing)
		foraging.lay_trail(ant, self, ant.position, ant.position.distance_to(before))
		var had_food := ant.carried == Ant.Carried.FOOD
		foraging.pick_up(ant, self)
		if plants != null and ant.carried == Ant.Carried.FOOD and not ant.is_steered:
			if not had_food:
				ant.loses_after = plants.loses_after(ant.load_kind, ant.position.distance_to(entrance_of(ant).place), rng)
			elif ant.loses_after < INF:
				ant.loses_after -= ant.position.distance_to(before)
				if ant.loses_after <= 0.0:
					ant.loses_after = INF
					let_fall(ant)  # It does not even notice, and goes on home.
		if litter != null:
			litter.tread(ant, ant.position.distance_to(before), rng)
		if ant.position != before and is_going_in(ant):
			home.append(ant)
	return home


# The stone or twig that is close to this place, or null. There is never more than one.
func obstacle_near(place: Vector2) -> Obstacle:
	var tile := Vector2i(place.floor())
	if obstacles.is_empty() or tile.x < 0 or tile.y < 0 or tile.x >= int(size.x) or tile.y >= int(size.y):
		return null
	var index := _obstacle_near[tile.y * int(size.x) + tile.x]
	return obstacles[index] if index >= 0 else null


# There are always the same hollows on the same ground: they come from its seed. They lie away from the line on which
# entrances open, and from stones and twigs.
func lay_out_puddles(count: int, seed_number: int) -> void:
	if puddles.size() == count or _puddles_for == count:
		return
	_puddles_for = count
	puddles.clear()
	var chance := Rng.new(seed_number + PUDDLE_SEED)
	for i in range(count):
		for turn in range(MOST_TRIES):
			var reach := lerpf(PUDDLE_REACH.x, PUDDLE_REACH.y, chance.next_float())
			var place := Vector2(chance.float_between(EDGE_MARGIN + reach, size.x - EDGE_MARGIN - reach), chance.float_between(EDGE_MARGIN + reach, size.y - EDGE_MARGIN - reach))
			if absf(place.y - size.y / 2.0) < reach + OBSTACLE_TO_OPENINGS + 1.0 or trunks.any(func(trunk: Trunk) -> bool: return not trunk.is_clear(place, reach)) or obstacles.any(func(obstacle: Obstacle) -> bool: return obstacle.distance_to(place) < reach + 0.3) \
					or puddles.any(func(other: Vector3) -> bool: return Vector2(other.x, other.y).distance_to(place) < reach + other.z + 1.0):
				continue
			puddles.append(Vector3(place.x, place.y, reach))
			break


# How far a puddle that reaches so far when it is full reaches now.
func puddle_reach(full: float) -> float:
	return full * sqrt(puddle_level) if puddle_level > 0.05 else 0.0


# How fast one walks at this place now, as a share of the usual.
func pace_at(place: Vector2) -> float:
	if puddle_level > 0.05 and puddle_pace < 1.0:
		for puddle in puddles:
			var off := place - Vector2(puddle.x, puddle.y)
			if absf(off.x) < puddle.z and off.length() < puddle_reach(puddle.z):
				return pace * puddle_pace * (litter.pace_at(place) if litter != null else 1.0)
	return pace * (litter.pace_at(place) if litter != null else 1.0)


# A twig has rotted away.
func take_away(obstacle: Obstacle) -> void:
	obstacles.erase(obstacle)
	_note_all_tiles()


# Another one has fallen, if there are fewer than at the beginning. Mostly it lies under a tree.
func let_twig_fall(rng: Rng) -> void:
	var twigs := 0
	for obstacle in obstacles:
		twigs += 1 if obstacle.kind == Obstacle.Kind.TWIG else 0
	if twigs >= int(_twigs["twig_count"]):
		return
	_lay_twig(rng)
	_note_all_tiles()


# The stem of a plant that has fallen lies there from here to there, so thick from the middle to the side.
func lay_stem(from: Vector2, to: Vector2, half_width: float, is_wood: bool) -> Obstacle:
	var stem := Obstacle.new(Obstacle.Kind.TWIG, from, to, half_width)
	stem.is_green = not is_wood
	obstacles.append(stem)
	_note_all_tiles()
	return stem


func _note_all_tiles() -> void:
	_obstacle_near.fill(-1)
	for index in range(obstacles.size()):
		_note_tiles(index)
	obstacle_changes += 1


# How high the ground is at a place, in tiles: on a stone or a twig, or on a heap of earth.
func height_at(place: Vector2) -> float:
	var obstacle := obstacle_near(place)
	var high := maxf(obstacle.height_at(place), earth.height_at(place)) if obstacle != null else earth.height_at(place)
	for trunk in trunks:
		high = maxf(high, trunk.height_at(place))
	return high


# How steeply it goes up for an ant at this place that walks `way`, in tiles up for every tile
# ahead. Below 0 it goes down.
func rise(place: Vector2, way: Vector2) -> float:
	for trunk in trunks:
		if trunk.is_near(place) and trunk.height_at(place) >= earth.height_at(place):
			return trunk.rise(place, way)
	var obstacle := obstacle_near(place)
	if obstacle != null and obstacle.distance_to(place) <= Obstacle.FEET_APART / 2.0 and obstacle.height_at(place) >= earth.height_at(place):
		return obstacle.rise(place, way)
	return earth.rise(place, way)


# Whether the ground around a place is level, so that nobody there has to look any closer.
func is_level_near(place: Vector2) -> bool:
	return obstacle_near(place) == null and not earth.is_any_near(place) and not trunks.any(func(trunk: Trunk) -> bool: return trunk.is_near(place))


# Pours so many cubic tiles of earth out at a place. Off a stone it slides, and lies beside it.
func pour(place: Vector2, amount: float, clay_share := 0.0) -> void:
	var obstacle := obstacle_near(place)
	if obstacle != null:
		place = obstacle.beside(place, EARTH_TO_OBSTACLE)
	earth.pour(place.clamp(Vector2.ZERO, size), amount, land.holes, clay_share)


# Where a hole has opened, or got wider, no earth stays.
func keep_holes_clear() -> void:
	for entrance in entrances:
		if entrance.radius > entrance.cleared and not entrance.is_fallen_in:
			entrance.cleared = entrance.radius
			earth.keep_clear(entrance)


# Says where on the surface an entrance comes out. The nest is a slice through the ground
# from left to right, and the first entrance is in the middle of the surface. So any
# other is as far left or right of that as it is in the nest (DESIGN.md §10.3).
#
# A nest that a young queen has founded may lie anywhere, and then something may be in the way of the others.
func put_on_the_ground(entrance: Entrance) -> void:
	if not entrance in land.holes:
		land.holes.append(entrance)
	if is_wild:
		entrance.place = NOWHERE
		return
	var edge := Vector2(EDGE_MARGIN, EDGE_MARGIN)
	entrance.place = (nest_at + Vector2(entrance.x - entrances[0].x, 0.0)).clamp(edge, size - edge)
	var obstacle := obstacle_near(entrance.place)
	if obstacle != null and obstacle.distance_to(entrance.place) < HOLE_TO_OBSTACLE:
		entrance.place = obstacle.beside(entrance.place, HOLE_TO_OBSTACLE).clamp(edge, size - edge)


# The entrance nearest to a place, as the crow flies. The first of all if every one has fallen in.
func nearest_entrance(place: Vector2) -> Entrance:
	var nearest: Entrance = null
	for entrance in entrances:
		if not entrance.is_fallen_in and (nearest == null or entrance.place.distance_to(place) < nearest.place.distance_to(place)):
			nearest = entrance
	return nearest if nearest != null else entrances[0]


# Puts an ant at the edge of the entrance it has come out of, facing away from it this
# way.
func place_at_entrance(ant: Ant, bearing: float) -> void:
	ant.bearing = bearing
	ant.wanted_bearing = bearing
	ant.position = entrance_of(ant).place + Vector2.from_angle(bearing) * entrance_of(ant).radius


# Whether an ant is on its way down a hole and not on its way out of it. If so, that is
# its entrance from then on. One that looks for food and walks over an entrance goes in
# too, and comes out again. That is what happens to those that follow a trail the wrong
# way.
#
# Where needles have been pulled over the hole it has to push through first, and stays where it is meanwhile.
func is_going_in(ant: Ant) -> bool:
	for entrance in entrances:
		var to_middle := entrance.place - ant.position
		if not entrance.is_fallen_in and to_middle.length() <= entrance.radius and Vector2.from_angle(ant.bearing).dot(to_middle) > 0.0:
			if entrance.lid >= Roof.COVERED and ant.pushes_for < pushes_through:
				if ant.pushes_for <= 0.0:
					ant.pushes_at = ant.position
				ant.pushes_for += seconds_a_tick
				ant.position = ant.pushes_at
				return false
			ant.pushes_for = 0.0
			ant.entrance_id = entrance.id
			return true
	if ant.pushes_for > 0.0 and not others_entrances.any(func(entrance: Entrance) -> bool: return entrance.place.distance_to(ant.position) <= entrance.radius):
		ant.pushes_for = 0.0
	return false


# Everybody of this colony who is outside, whichever of its nests they live in.
func ants_of_colony() -> Array[Ant]:
	if friends.is_empty():
		return ants
	var all: Array[Ant] = ants.duplicate()
	for other in friends:
		all.append_array(other.ants)
	return all


# What all nests of this colony have carried out, each onto a heap of its own.
func waste_of_colony() -> Array[Waste.Piece]:
	if friends.is_empty():
		return waste
	var all: Array[Waste.Piece] = waste.duplicate()
	for other in friends:
		all.append_array(other.waste)
	return all


# The hole of another nest of its own colony that an ant is on its way down, or null. It is up to Kin what comes of that.
func going_in_at_friends(ant: Ant) -> Entrance:
	for entrance in friends_entrances:
		var to_middle := entrance.place - ant.position
		if not entrance.is_fallen_in and to_middle.length() <= entrance.radius and Vector2.from_angle(ant.bearing).dot(to_middle) > 0.0:
			return entrance
	return null


# The same for a hole of the other colony on this land. It is up to Rivals what comes of that.
func is_going_in_there(ant: Ant, holes := others_entrances) -> bool:
	for entrance in holes:
		var to_middle := entrance.place - ant.position
		if entrance.is_fallen_in or to_middle.length() > entrance.radius or Vector2.from_angle(ant.bearing).dot(to_middle) <= 0.0:
			continue
		if entrance.lid >= Roof.COVERED and ant.pushes_for < pushes_through:
			ant.pushes_at = ant.position if ant.pushes_for <= 0.0 else ant.pushes_at
			ant.pushes_for += seconds_a_tick
			ant.position = ant.pushes_at
			return false
		ant.pushes_for = 0.0
		ant.goes_into = entrance.id
		return true
	return false


# Fills a source, somewhere by chance: anywhere but close to the first entrance. Close to
# one that the player has dug it may lie.
func _grow(source: FoodSource, rng: Rng) -> void:
	source.position = place_for_food(rng)
	source.crumbs = _crumbs_at(source.position)
	source.full = source.crumbs
	if has_kinds:
		var likelier := pulls.duplicate()
		for kind in range(likelier.size()):
			likelier[kind] *= fewer[kind]
		source.kind = Crumb.pick(farness(source.position), rng, likelier)
		_let_fall_from_tree(source, rng)


# Nuts that come from nowhere fall from the oak, if there is one: those are acorns, and lie under it. Mushrooms mostly stand under a tree too.
func _let_fall_from_tree(source: FoodSource, rng: Rng) -> void:
	if trunks.is_empty() or (source.kind != Crumb.Kind.NUT and (source.kind != Crumb.Kind.MUSHROOM or rng.next_float() >= falls_near)):
		return
	var place := under_tree(rng, Trunk.Kind.OAK if source.kind == Crumb.Kind.NUT else -1, FOOD_TO_OBSTACLE)
	if place == Vector2.INF:
		return
	source.kind = Crumb.Kind.ACORN if source.kind == Crumb.Kind.NUT else source.kind
	source.position = place
	source.crumbs = _crumbs_at(place)
	source.full = source.crumbs


# Somewhere by chance where food can lie: not close to the first entrance, nor to a stone.
func place_for_food(rng: Rng) -> Vector2:
	var place := Vector2.ZERO
	for i in range(MOST_TRIES):
		place = _somewhere(rng)
		if place.distance_to(entrances[0].place) >= _food_distance_min and _is_clear(place):
			break
	# If all of them were bad it lies beside a stone at least, and not underneath.
	for obstacle in obstacles:
		place = obstacle.beside(place, FOOD_TO_OBSTACLE)
	return place


# How many crumbs a source has that lies here. The further from the first entrance, the
# more: food_per_source at food_distance_min, and food_per_source_far in the corners.
func _crumbs_at(place: Vector2) -> int:
	return roundi(lerpf(_food_per_source, _food_per_source_far, farness(place)))


# How far out a place is: from 0, as near to the first entrance as food ever lies, to 1 in the
# corners.
func farness(place: Vector2) -> float:
	var furthest := (size / 2.0 - Vector2(EDGE_MARGIN, EDGE_MARGIN)).length()
	var beyond := place.distance_to(entrances[0].place) - _food_distance_min
	return clampf(beyond / maxf(furthest - _food_distance_min, 1.0), 0.0, 1.0)


func _is_clear(place: Vector2) -> bool:
	for obstacle in obstacles:
		if obstacle.distance_to(place) < FOOD_TO_OBSTACLE:
			return false
	return trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(place, FOOD_TO_OBSTACLE))


# Any place that is not close to the edge of the map.
func _somewhere(rng: Rng) -> Vector2:
	return Vector2(rng.float_between(EDGE_MARGIN, size.x - EDGE_MARGIN), rng.float_between(EDGE_MARGIN, size.y - EDGE_MARGIN))


# --- Trees --------------------------------------------------------------------------

# The two trees, always the same on the same ground: they come from its seed. The oak stands in the north or in the south, and the pine at
# the other edge. They were there first, so whatever lies where they stand makes room.
func plant_trees(trees_tuning: Dictionary, seed_number: int, rng: Rng) -> void:
	crown = float(trees_tuning["crown"])
	falls_near = float(trees_tuning["falls_near"])
	shade = float(trees_tuning["shade"])
	leaves_far = float(trees_tuning["leaves_far"])
	if not trunks.is_empty():
		return
	var chance := Rng.new(seed_number + TREE_SEED)
	var is_north := chance.next_float() < 0.5
	trunks.append(Trunk.grow(Trunk.Kind.OAK, size, is_north, float(trees_tuning["sticks_out"]), chance))
	trunks.append(Trunk.grow(Trunk.Kind.PINE, size, not is_north, float(trees_tuning["sticks_out"]), chance))
	obstacles = obstacles.filter(func(obstacle: Obstacle) -> bool: return _is_clear_of_trees(obstacle))
	_note_all_tiles()
	for source: FoodSource in sources + drops:
		if source.crumbs > 0 and not _is_clear(source.position):
			source.position = place_for_food(rng)
	for insect in insects:
		if not _is_clear(insect.position):
			insect.position = place_for_food(rng)


static func are_trees_valid(trees_tuning: Dictionary) -> bool:
	return trees_tuning.is_empty() or TuningCheck.passes("Trees", trees_tuning, ["sticks_out", "crown"], ["falls_near", "shade", "leaves_far"], [])


# This place, or if that is up the bark of a tree the nearest beside it. Whoever is on its way to `bearing` goes along the bark.
func beside_trunks(place: Vector2, bearing := INF) -> Vector2:
	for trunk in trunks:
		if trunk.distance_to(place) < Trunk.HALF_ANT:
			return trunk.beside(place, bearing).clamp(Vector2.ZERO, size)
	return place


# Somewhere by chance under a tree of this kind, or under any, with nothing in the way within `gap` tiles. Vector2.INF if there is none.
func under_tree(rng: Rng, of: int, gap: float) -> Vector2:
	var there := trunks.filter(func(trunk: Trunk) -> bool: return of < 0 or trunk.kind == of)
	if there.is_empty():
		return Vector2.INF
	for i in range(MOST_TRIES):
		var place: Vector2 = there[rng.int_between(0, there.size() - 1)].under_crown(crown, size, EDGE_MARGIN, gap, rng)
		if place != Vector2.INF and place.distance_to(entrances[0].place) >= _food_distance_min and _is_clear(place):
			return place
	return Vector2.INF


# How much light gets to a place, from 0 to 1: the trees take some of it.
func light_at(place: Vector2) -> float:
	var light := 1.0
	for trunk in trunks:
		light *= 1.0 - shade * trunk.cover(place, crown)
	return light


# Whether there is a root of a tree at this place, or its bark.
func has_root_at(place: Vector2) -> bool:
	return trunks.any(func(trunk: Trunk) -> bool: return trunk.height_at(place) > 0.0)


# A stone or a twig may lie beside the roots, but not on them.
func _is_clear_of_trees(obstacle: Obstacle) -> bool:
	var count := maxi(ceili(obstacle.from.distance_to(obstacle.to)), 1)
	for trunk in trunks:
		for i in range(count + 1):
			if not trunk.is_clear(obstacle.from.lerp(obstacle.to, i / float(count)), obstacle.radius + OBSTACLE_GAP * 0.5):
				return false
	return true


# --- Stones and twigs ---------------------------------------------------------------

# Lays stones and twigs about, by chance. The long ones first, while there is room for
# them. One that finds no place is left out.
func _strew(surface_tuning: Dictionary, rng: Rng) -> void:
	remember_twigs(surface_tuning)
	for i in range(int(surface_tuning["twig_count"])):
		_lay_twig(rng)
	var smallest := float(surface_tuning["stone_radius_min"])
	var times_as_large := float(surface_tuning["stone_radius_max"]) / smallest
	for i in range(int(surface_tuning["stone_count"])):
		_lay_down(Obstacle.Kind.STONE, rng, func() -> Vector2:
			# For every large one there are many small ones.
			var radius := smallest * pow(times_as_large, rng.next_float())
			return Vector2(radius * 2.0 * STONE_STRETCH * rng.next_float(), radius))
	_obstacle_near.resize(int(size.x) * int(size.y))
	_obstacle_near.fill(-1)
	for index in range(obstacles.size()):
		_note_tiles(index)


# How many twigs there are at the beginning, and how large: new ones are like them.
func remember_twigs(surface_tuning: Dictionary) -> void:
	for key: String in ["twig_count", "twig_length_min", "twig_length_max", "twig_radius"]:
		_twigs[key] = float(surface_tuning.get(key, 0.0))


func _lay_twig(rng: Rng) -> void:
	_lay_down(Obstacle.Kind.TWIG, rng, func() -> Vector2: return Vector2(
		rng.float_between(_twigs["twig_length_min"], _twigs["twig_length_max"]),
		_twigs["twig_radius"] * rng.float_between(1.0 - TWIG_SPREAD, 1.0 + TWIG_SPREAD)))


# Lays one obstacle down where there is room for it. measure() says how long its line is
# (x) and what its radius is (y).
func _lay_down(kind: Obstacle.Kind, rng: Rng, measure: Callable) -> void:
	var measures: Vector2 = measure.call()
	for i in range(MOST_TRIES):
		var middle := _somewhere(rng)
		if kind == Obstacle.Kind.TWIG and not trunks.is_empty() and rng.next_float() < falls_near:
			var under := under_tree(rng, -1, 0.0)
			middle = under if under != Vector2.INF else middle
		var half := Vector2.from_angle(rng.float_between(-PI, PI)) * measures.x / 2.0
		var obstacle := Obstacle.new(kind, middle - half, middle + half, measures.y)
		if _has_room(obstacle):
			obstacles.append(obstacle)
			return


func _has_room(obstacle: Obstacle) -> bool:
	# All of it is on the map, and ants get past it there.
	var ground := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN - obstacle.radius)
	if not (ground.has_point(obstacle.from) and ground.has_point(obstacle.to)):
		return false
	# Neither end is close to the line on which entrances open, and both are on one side.
	var line := size.y / 2.0
	if minf(absf(obstacle.from.y - line), absf(obstacle.to.y - line)) < obstacle.radius + OBSTACLE_TO_OPENINGS \
			or (obstacle.from.y > line) != (obstacle.to.y > line):
		return false
	if obstacle.distance_to(entrances[0].place) < OBSTACLE_TO_ENTRANCE:
		return false
	for other in obstacles:
		if not obstacle.is_clear_of(other, OBSTACLE_GAP):
			return false
	return _is_clear_of_trees(obstacle)


# Notes down which tiles are near one of the obstacles.
func _note_tiles(index: int) -> void:
	var obstacle := obstacles[index]
	var reach := obstacle.radius + OBSTACLE_NEAR
	var area := Rect2(obstacle.from, Vector2.ZERO).expand(obstacle.to).grow(reach)
	for y in range(maxi(floori(area.position.y), 0), mini(ceili(area.end.y), int(size.y))):
		for x in range(maxi(floori(area.position.x), 0), mini(ceili(area.end.x), int(size.x))):
			if obstacle.distance_to(Vector2(x + 0.5, y + 0.5)) <= OBSTACLE_NEAR:
				_obstacle_near[y * int(size.x) + x] = index


func _take(surface_tuning: Dictionary) -> void:
	earth.steepness = float(surface_tuning["earth_steepness"])
	_food_per_source = int(surface_tuning["food_per_source"])
	_food_per_source_far = int(surface_tuning["food_per_source_far"])
	_food_respawn_interval = float(surface_tuning["food_respawn_interval"])
	_food_distance_min = float(surface_tuning["food_distance_min"])
	food_smell_reach = float(surface_tuning["food_smell_reach"])
	food_smell_widening = float(surface_tuning["food_smell_widening"])
	food_smell_near = float(surface_tuning["food_smell_near"])
	_wind_turn_interval = float(surface_tuning["wind_turn_interval"])
	_wind_turn = deg_to_rad(float(surface_tuning["wind_turn_deg"]))
