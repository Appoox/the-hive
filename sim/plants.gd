# sim/plants.gd
# The plants on the surface (DESIGN.md §10.8), decided by cards on 26 December 2026.
#
# A seed that lies outside for a while in spring or summer takes root, whoever has dropped it. Ants lose one now and then on the way
# home, as real harvester ants do, and the player can plant one anywhere. Seeds that have sprouted in a store grow on the waste heap.
#
# A plant grows as fast as its light lets it. Where they stand close together they take each other's, so each stays smaller, and the
# smallest die in the end. There is no limit to how many there can be: a thick patch thins out by itself, as in nature.
#
# Once a year, in autumn, they drop their seeds, one after the other. How many there are is up to chance, and on rich ground there are more
# (Soil). Then grass and sunflowers die, and bushes lose their leaves. What nobody has fetched lies under the snow (Snow), and some of
# that grows in spring.
class_name Plants
extends RefCounted

# The keys this class reads from the "plants" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["widest", "grows_in", "withers_in"]
# What WorldState leaves out, because it is worked out again.
const NOT_KEPT: Array[String] = ["_stems_noted", "_is_stem_near"]
const ZERO_OR_MORE: Array[String] = ["wild", "roots_in", "carries", "seeds_differ", "rich_ground", "enriches", "survives_winter", "dies_below", "loses"]
# Every plant has its turn once in so many seconds, and so has whatever lies on the ground.
const LOOKS_EVERY := 1.0
# From this size on, as a share, it carries seeds.
const CARRIES_FROM := 0.35
# They are ripe when this much of summer has gone by, and they fall in the course of so many seconds of autumn.
const RIPE_AT := 0.45
const FALLS_IN := 480.0
# So long it takes for leaves to come or go, and for a plant to wither, in seconds.
const LEAVES_IN := 50.0
const WITHERS := 40.0
# Bushes without leaves take nobody's light.
const SHADES_FROM := 0.3
# What light lets a plant grow to: with this much it gets as large as it can.
const FULL_LIGHT := 0.8
# How far seeds fall from the stem, as a share of how far its leaves reach.
const FALLS_WITHIN := 0.95
# Nothing takes root this close to the edge of the map, to the rim of an entrance, to a stone, or to another stem, in tiles.
const FROM_EDGE := 1.5
const FROM_ENTRANCE := 1.3
const FROM_STONE := 0.3
const FROM_STEM := 0.45
# Where the wild ones stand at the beginning: at least so far from the first entrance, and from each other. Which kinds there are, one
# after the other, and how large each is in its first spring: bushes stand there already.
const WILD_FROM := 19.0
const WILD_APART := 9.0
const WILD_KINDS: Array[Crumb.Kind] = [Crumb.Kind.BERRY, Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.NUT, Crumb.Kind.GRASS_SEED, Crumb.Kind.BERRY, Crumb.Kind.SUNFLOWER_SEED]
const WILD_BUSH := Vector2(0.7, 1.0)
const WILD_SEEDLING := Vector2(0.1, 0.22)
const TRIES := 60
# What is left of the food that comes from nowhere, once so many plants of a kind carry seeds: half of it.
const HALF_OF_IT := 3.0
# An ant is this wide, from its middle to its side, in tiles.
const HALF_ANT := 0.3
# A seed that an ant loses falls somewhere in this part of its way home, as shares of that.
const LOST_AT := Vector2(0.1, 0.85)
# In spring so many seeds of a place where food has lain all winter grow beside it.
const WILD_SPROUTS := 2

# How many wild ones there are at the beginning, and how wide the widest of all gets, in tiles.
var wild := 0.0
var widest := 1.0
# After how many seconds on the ground a seed takes root. In how many a plant is as large as it gets, with all the light there is.
var roots_in := 0.0
var grows_in := 1.0
# How many seeds a large one carries on poor ground, on average, by how much that differs from one plant to the next and from year to year,
# as a share, and how many times as many there are on the richest ground.
var carries := 0.0
var seeds_differ := 0.0
var rich_ground := 1.0
# How much richer a piece of waste makes the ground where it is dropped, from 0 to 1.
var enriches := 0.0
# How many of the seeds that have lain under the snow come up in spring, as a share. The others have been eaten, or have rotted.
var survives_winter := 0.0
# With less light than this, as a share, for so many seconds a plant begins to die.
var dies_below := 0.0
var withers_in := 1.0
# How likely an ant is to lose its seed on the way home.
var loses := 0.0

# All of them, the oldest first, and the ground that they stand in.
var all: Array[Plant] = []
var soil: Soil
# Goes up whenever one has come or gone, so that whoever draws them can tell.
var changes := 0

var _next_id := 0
var _turn := 0
var _turns_due := 0.0
var _until_look := LOOKS_EVERY
var _was_growing := true
var _has_snowed := false
# For which plants the stems have been noted, and on which tiles there is one close by.
var _stems_noted := -1
var _is_stem_near := PackedByteArray()
var _width := 0
var _tiles := 0


# Reads and checks the "plants" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(plants_tuning: Dictionary) -> Plants:
	if not is_tuning_valid(plants_tuning):
		return null
	var plants := Plants.new()
	plants.retune(plants_tuning)
	return plants


static func is_tuning_valid(plants_tuning: Dictionary) -> bool:
	return plants_tuning.is_empty() or TuningCheck.passes("Plants", plants_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. Those that stand there stay as they are.
func retune(plants_tuning: Dictionary) -> void:
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		set(key, float(plants_tuning[key]))


# The wild ones, always the same on the same ground: they come from its seed.
func lay_out(surface: SurfaceSim, seed_number: int, year: float) -> void:
	_width = int(surface.size.x)
	_tiles = _width * int(surface.size.y)
	soil = Soil.of(surface.size, seed_number)
	var chance := Rng.new(seed_number + 1613)
	for i in range(roundi(wild)):
		for turn in range(TRIES):
			var place := Vector2(chance.float_between(4.0, surface.size.x - 4.0), chance.float_between(4.0, surface.size.y - 4.0))
			if place.distance_to(surface.entrances[0].place) < WILD_FROM or not is_ground(place, surface) \
					or all.any(func(other: Plant) -> bool: return other.place.distance_to(place) < WILD_APART):
				continue
			var plant := add(WILD_KINDS[i % WILD_KINDS.size()], place)
			var sizes := WILD_BUSH if plant.is_bush() else WILD_SEEDLING
			# A colony from before there were plants may be in any season.
			plant.grown = minf(chance.float_between(sizes.x, sizes.y) + (0.0 if plant.is_bush() else minf(year, 2.0) * 0.4), 1.0)
			break


func add(kind: Crumb.Kind, place: Vector2) -> Plant:
	var plant := Plant.new(_next_id, kind, place)
	_next_id += 1
	all.append(plant)
	changes += 1
	return plant


# How far the leaves of a plant reach, in tiles.
func reach(plant: Plant) -> float:
	return widest / 2.0 * Plant.WIDTHS[plant.kind] * plant.grown


# --- One tick --------------------------------------------------------------------------------------

func update(world: World, dt: float, rng: Rng) -> void:
	var is_growing := _is_growing(world)
	if is_growing and not _was_growing:
		_wake(world, rng)
	_was_growing = is_growing
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		_look_at_ground(world, is_growing)
	_turns_due += all.size() * dt / LOOKS_EVERY
	while _turns_due >= 1.0 and not all.is_empty():
		_turns_due -= 1.0
		_turn = _turn % all.size()
		var plant := all[_turn]
		_live(plant, world, is_growing, rng)
		if plant in all:
			_turn += 1


# In spring and in summer. Without seasons always.
func _is_growing(world: World) -> bool:
	return not world.seasons().is_on or world.seasons().share(Seasons.Season.SPRING) + world.seasons().share(Seasons.Season.SUMMER) > 0.5


# One of them has its turn.
func _live(plant: Plant, world: World, is_growing: bool, rng: Rng) -> void:
	var seasons := world.seasons()
	plant.rich = soil.at(plant.place)
	plant.light = light_of(plant)
	if plant.is_dying:
		plant.withered += LOOKS_EVERY / WITHERS
		if plant.withered >= 1.0:
			_remove(plant)
		return
	if is_growing:
		# In spring everything begins anew, and without seasons as soon as the last seed has fallen.
		plant.has_carried = plant.has_carried and (seasons.year > 1.0 if seasons.is_on else plant.seeds > 0)
		if plant.grown < minf(plant.light / FULL_LIGHT, 1.0):
			plant.grown = minf(plant.grown + plant.light * LOOKS_EVERY / grows_in, 1.0)
		plant.dark_for = plant.dark_for + LOOKS_EVERY if plant.light < dies_below else maxf(plant.dark_for - LOOKS_EVERY, 0.0)
		if plant.dark_for >= withers_in or _is_undermined(plant, world.surface):
			plant.is_dying = true
	var is_cold := seasons.is_on and seasons.share(Seasons.Season.WINTER) > 0.4
	if plant.is_bush():
		plant.leaves = move_toward(plant.leaves, 0.0 if is_cold else 1.0, LOOKS_EVERY / LEAVES_IN)
	elif is_cold:
		# It stands there dry until the snow is gone.
		plant.withered = minf(plant.withered + LOOKS_EVERY / WITHERS, 1.0)
	_carry(plant, seasons, rng)
	if plant.seeds > 0 and (is_cold or not seasons.is_on or seasons.share(Seasons.Season.AUTUMN) > 0.5):
		_let_fall(plant, world.surface, is_cold, rng)
	plant.fallen = _fallen_around(plant, world.surface)


# Late in summer it has got its seeds, more of them the larger it is and the richer its ground. Without seasons when it is full-grown.
func _carry(plant: Plant, seasons: Seasons, rng: Rng) -> void:
	if plant.has_carried or plant.grown < CARRIES_FROM:
		return
	if (seasons.year < 1.0 + RIPE_AT or seasons.year >= 3.0) if seasons.is_on else plant.grown < 1.0:
		return
	plant.has_carried = true
	plant.full = roundi(carries * lerpf(1.0, rich_ground, plant.rich) * plant.grown * rng.float_between(1.0 - seeds_differ, 1.0 + seeds_differ))
	plant.seeds = plant.full


# In autumn its seeds fall, one by one, and the last of them when winter comes.
func _let_fall(plant: Plant, surface: SurfaceSim, is_cold: bool, rng: Rng) -> void:
	plant._falls_due += plant.full * LOOKS_EVERY / FALLS_IN if not is_cold else float(plant.seeds)
	while plant._falls_due >= 1.0 and plant.seeds > 0:
		plant._falls_due -= 1.0
		drop_seed(plant, surface, rng)


# One of its seeds falls down, somewhere under its leaves. Returns where it lies.
func drop_seed(plant: Plant, surface: SurfaceSim, rng: Rng) -> Vector2:
	plant.seeds -= 1
	var out := maxf(sqrt(rng.next_float()) * reach(plant) * FALLS_WITHIN, plant.stem() + 0.25)
	var place := (plant.place + Vector2.from_angle(rng.float_between(-PI, PI)) * out).clamp(Vector2.ONE, surface.size - Vector2.ONE)
	surface.drop_crumb(place, plant.kind)
	return place


# How much light gets to a plant, from 0 to 1. Whoever stands close by and is larger takes most of it where their leaves overlap, and two
# that are alike take half of it from each other.
func light_of(plant: Plant) -> float:
	var own := reach(plant)
	var light := 1.0
	for other in all:
		if other == plant or other.leaves < SHADES_FROM or other.withered > 0.5:
			continue
		var its := reach(other)
		var overlap := own + its - plant.place.distance_to(other.place)
		if overlap <= 0.0:
			continue
		light *= 1.0 - clampf(overlap / (2.0 * own), 0.0, 1.0) * its * its / (own * own + its * its)
	return light


func _fallen_around(plant: Plant, surface: SurfaceSim) -> int:
	var count := 0
	var within := reach(plant) + 0.5
	for i in range(surface.loose_crumbs.size()):
		if surface.loose_crumbs[i].distance_squared_to(plant.place) <= within * within:
			count += 1
	return count


# Whether an entrance has opened right where it stands.
func _is_undermined(plant: Plant, surface: SurfaceSim) -> bool:
	return surface.entrances.any(func(entrance: Entrance) -> bool: return not entrance.is_fallen_in and entrance.place.distance_to(plant.place) < entrance.radius + plant.stem())


func _remove(plant: Plant) -> void:
	all.erase(plant)
	changes += 1


# --- Seeds on the ground ---------------------------------------------------------------------------

# Seeds that have lain there for long enough take root, and so do sprouts on the waste heap.
func _look_at_ground(world: World, is_growing: bool) -> void:
	var surface := world.surface
	surface.age_loose_crumbs(LOOKS_EVERY)
	_tell_what_grows_less(surface)
	if world.seasons().is_on and world.seasons().snow >= 1.0:
		_lie_under_snow(surface)
	surface.sources = surface.sources.filter(func(source: SurfaceSim.FoodSource) -> bool: return source.crumbs > 0 or not source.is_plants)
	if not is_growing:
		return
	for i in range(surface.loose_crumbs.size() - 1, -1, -1):
		var place := surface.loose_crumbs[i]
		if surface.loose_ages[i] >= roots_in and Plant.grows_from(surface.loose_kinds[i]) and is_ground(place, surface):
			add(surface.take_loose_crumb(i), place)
	for i in range(surface.waste.size() - 1, -1, -1):
		var piece := surface.waste[i]
		if piece.of == Waste.Of.SPROUT and piece.carrier_id < 0 and piece.age >= roots_in and is_ground(piece.place, surface):
			surface.waste.remove_at(i)
			add(piece.kind, piece.place)


# Whether something can take root at this place.
func is_ground(place: Vector2, surface: SurfaceSim) -> bool:
	if not Rect2(Vector2.ZERO, surface.size).grow(-FROM_EDGE).has_point(place):
		return false
	var obstacle := surface.obstacle_near(place)
	return (obstacle == null or obstacle.distance_to(place) >= FROM_STONE) \
		and surface.entrances.all(func(entrance: Entrance) -> bool: return entrance.is_fallen_in or entrance.place.distance_to(place) >= entrance.radius + FROM_ENTRANCE) \
		and all.all(func(plant: Plant) -> bool: return plant.place.distance_to(place) >= FROM_STEM + plant.stem())


# What has fallen from a plant and lies there when everything is white is under the snow, in one place for each plant. So it can be dug
# out like whatever else lay there in autumn (Snow). Berries do not keep.
func _lie_under_snow(surface: SurfaceSim) -> void:
	if _has_snowed:
		return
	_has_snowed = true
	for plant in all:
		var count := 0
		for i in range(surface.loose_crumbs.size() - 1, -1, -1):
			if surface.loose_crumbs[i].distance_to(plant.place) <= reach(plant) + 0.5 and surface.loose_kinds[i] == plant.kind:
				surface.take_loose_crumb(i)
				count += 1
		if count > 0 and not Crumb.is_fresh(plant.kind):
			surface.sources.append(SurfaceSim.FoodSource.under(plant.place + Vector2(0.0, plant.stem() + 0.4), plant.kind, count))


# It is spring. What is still there from last year begins to grow, grass and sunflowers from the year before fall over, and
# bushes are a year older.
func _wake(world: World, rng: Rng) -> void:
	var surface := world.surface
	_has_snowed = false
	for plant: Plant in all.duplicate():
		if plant.is_bush():
			plant.winters += 1
			plant.has_carried = false
		elif plant.withered > 0.5:
			_remove(plant)
			if surface.litter != null:
				surface.litter.let_stalk_fall(plant.place, plant.height(), plant.id)
	for source: SurfaceSim.FoodSource in surface.sources.duplicate():
		if source.crumbs <= 0 or not Plant.grows_from(source.kind) or Crumb.is_fresh(source.kind):
			continue
		for i in range(source.crumbs if source.is_plants else mini(WILD_SPROUTS, source.crumbs)):
			source.crumbs -= 1
			if source.is_plants and rng.next_float() >= survives_winter:
				continue
			surface.drop_crumb((source.position + Vector2.from_angle(rng.float_between(-PI, PI)) * sqrt(rng.next_float()) * 2.0).clamp(Vector2.ONE, surface.size - Vector2.ONE), source.kind)
		if source.is_plants:
			surface.sources.erase(source)


# The more plants of a kind carry seeds the less of it comes from anywhere else.
func _tell_what_grows_less(surface: SurfaceSim) -> void:
	for kind in range(Plant.WIDTHS.size()):
		var carriers := 0
		for plant in all:
			carriers += 1 if plant.kind == kind and plant.grown >= CARRIES_FROM else 0
		surface.fewer[kind] = HALF_OF_IT / (HALF_OF_IT + carriers)


# --- Ants and plants -------------------------------------------------------------------------------

# Somebody has dropped a piece of waste here.
func enrich(place: Vector2) -> void:
	soil.enrich(place, enriches)


# An ant has taken up a crumb: how far it gets with it until it loses it, in tiles, or INF if it does not.
func loses_after(kind: int, way: float, rng: Rng) -> float:
	if loses <= 0.0 or not Plant.grows_from(kind) or rng.next_float() >= loses:
		return INF
	return way * rng.float_between(LOST_AT.x, LOST_AT.y)


# Nobody walks through a stem: this place, or if one is there the nearest beside it.
func beside_stems(place: Vector2) -> Vector2:
	if all.is_empty():
		return place
	if _stems_noted != changes:
		_note_stems()
	var tile := floori(place.y) * _width + floori(place.x)
	if tile < 0 or tile >= _is_stem_near.size() or _is_stem_near[tile] == 0:
		return place
	for plant in all:
		var gap := plant.stem()
		if gap <= 0.0:
			continue
		var off := place - plant.place
		gap += HALF_ANT
		if off.length_squared() < gap * gap:
			place = plant.place + (off.normalized() if off != Vector2.ZERO else Vector2.RIGHT) * gap
	return place


func _note_stems() -> void:
	_stems_noted = changes
	_is_stem_near.resize(_tiles)
	_is_stem_near.fill(0)
	for plant in all:
		var middle := Vector2i(plant.place.floor())
		for y in range(middle.y - 1, middle.y + 2):
			for x in range(middle.x - 1, middle.x + 2):
				var tile := y * _width + x
				if x >= 0 and x < _width and tile >= 0 and tile < _is_stem_near.size():
					_is_stem_near[tile] = 1
