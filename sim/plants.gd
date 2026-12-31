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
# (Soil). In winter some species die, and the others lose their leaves. What nobody has fetched lies under the snow (Snow), and some of that
# grows in spring.
#
# Some are only flowers. Their seeds fly with the wind, and insects come to them, so there is more meat to be found around them (Foods). And
# of the seeds of violets ants only eat a small sweet piece, and throw them on the waste heap, where new ones grow.
class_name Plants
extends RefCounted

# The keys this class reads from the "plants" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["widest", "grows_in", "withers_in", "violet_fills"]
# What WorldState leaves out, because it is worked out again.
const NOT_KEPT: Array[String] = ["_neighbours", "_noted", "_is_stem_near"]
const ZERO_OR_MORE: Array[String] = ["wild", "wild_flowers", "close_by", "young_ones", "draws_insects", "roots_in", "carries", "seeds_differ", "rich_ground", "enriches", "survives_winter", "dies_below", "loses"]
# Every plant has its turn once in so many seconds, and so has whatever lies on the ground.
const LOOKS_EVERY := 1.0
# Without seasons what it carries has all fallen after so many seconds.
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
# No stem is thicker than this, from its middle to its side, in tiles.
const THICKEST := 0.5
# Where the wild ones stand at the beginning: at least so far from the first entrance, and from each other. There is one of each species that
# carries something, one after the other. How large each is in its first spring: those that live for years stand there already.
const WILD_FROM := 19.0
const WILD_APART := 9.0
const WILD: Array[Plant.Species] = [Plant.Species.BLUEBERRY, Plant.Species.SUNFLOWER, Plant.Species.HAZEL, Plant.Species.STRAWBERRY, Plant.Species.WHEAT,
	Plant.Species.RASPBERRY, Plant.Species.GRASS]
const WILD_OLD := Vector2(0.7, 1.0)
const WILD_SEEDLING := Vector2(0.1, 0.22)
# Flowers stand in patches of so many of one species, no further from the middle of theirs than this, in tiles. They may be closer to the nest.
const PATCH := 5
const PATCH_REACH := 3.4
const FLOWERS_FROM := 8.0
const PATCHES: Array[Plant.Species] = [Plant.Species.DAISY, Plant.Species.VIOLET, Plant.Species.POPPY, Plant.Species.CLOVER, Plant.Species.DANDELION]
# In a game with leaf-cutters some more stand close by (Harvest): so far from the nest, in tiles, and so far apart, and of these species.
const CLOSE_BY := Vector2(6.0, 15.0)
const CLOSE_APART := 3.4
const FOR_LEAVES: Array[Plant.Species] = [Plant.Species.DANDELION, Plant.Species.STRAWBERRY, Plant.Species.CLOVER, Plant.Species.RASPBERRY, Plant.Species.POPPY, Plant.Species.VIOLET]
# The seeds of flowers fly so far, in tiles, and those of dandelions much further. A flower that lives on dies after so many winters.
const FLIES := Vector2(1.5, 9.0)
const DANDELIONS_FLY := Vector2(6.0, 40.0)
const FLOWERS_LAST := 3
# Those that die in winter need more seeds to be there again, by so many times.
const ANNUALS_NEED := 4
# A runner comes up so far from the plant, as shares of how far its leaves reach.
const RUNS := Vector2(0.9, 1.6)
# With so many flowers in bloom insects come half as often again as they can at the most.
const HALF_OF_INSECTS := 8.0
const BESIDE_FLOWER := Vector2(0.6, 2.4)
const TRIES := 60
# A plant has got over what aphids have taken out of it after so many seconds.
const SUCKED_FOR := 300.0
# How large a square is of the grid that knows who stands near whom, in tiles.
const SQUARE := 3.0
# What is left of the food that comes from nowhere, once so many plants of a kind carry seeds: half of it.
const HALF_OF_IT := 3.0
# An ant is this wide, from its middle to its side, in tiles.
const HALF_ANT := 0.3
# How high up a seed hung that falls by itself, as a share of how high the plant is.
const FALLS_FROM := 0.75
# A seed that an ant loses falls somewhere in this part of its way home, as shares of that.
const LOST_AT := Vector2(0.1, 0.85)
# In spring so many seeds of a place where food has lain all winter grow beside it.
const WILD_SPROUTS := 2

# How many wild ones there are at the beginning that carry something, and how many flowers. And how wide the widest of all gets, in tiles.
var wild := 0.0
var wild_flowers := 0.0
var close_by := 0.0
var widest := 1.0
# How many young ones each flower has in spring, on average, and each bush that has runners. How much more often insects come at the most because of flowers, as a
# share, and how many times as much food as in a crumb there is on the seed of a violet.
var young_ones := 0.0
var draws_insects := 0.0
var violet_fills := 1.0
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
# Who stands where, how many of them have been noted there, and on which tiles there is, or was, a stem close by.
var _neighbours: SpatialIndex
var _noted := 0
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


# The wild ones, always the same on the same ground: they come from its seed. A colony from before there were plants may be in any season.
func lay_out(surface: SurfaceSim, seed_number: int, year: float) -> void:
	_width = int(surface.size.x)
	_tiles = _width * int(surface.size.y)
	soil = Soil.of(surface.size, seed_number)
	var chance := Rng.new(seed_number + 1613)
	for i in range(roundi(wild)):
		var place := _find_place(surface, chance, WILD_FROM, WILD_APART)
		if place != Vector2.INF:
			_settle(add(WILD[i % WILD.size()], place), chance, year)
	for i in range(roundi(wild_flowers)):
		var species := PATCHES[floori(i / float(PATCH)) % PATCHES.size()]
		var place := Vector2.INF
		if i % PATCH == 0 or all.is_empty() or all[-1].species != species:
			place = _find_place(surface, chance, FLOWERS_FROM, WILD_APART * 0.6)
		else:
			var middle := all[-1 - (i % PATCH - 1)].place
			for turn in range(TRIES):
				var there := middle + Vector2.from_angle(chance.float_between(-PI, PI)) * chance.float_between(1.0, PATCH_REACH)
				if is_ground(there, surface) and all.all(func(other: Plant) -> bool: return other.place.distance_to(there) >= 0.9):
					place = there
					break
		if place != Vector2.INF:
			_settle(add(species, place), chance, year)
	for i in range(roundi(close_by)):
		for turn in range(TRIES):
			var place := surface.entrances[0].place + Vector2.from_angle(chance.float_between(-PI, PI)) * chance.float_between(CLOSE_BY.x, CLOSE_BY.y)
			if is_ground(place, surface) and all.all(func(other: Plant) -> bool: return other.place.distance_to(place) >= CLOSE_APART):
				_settle(add(FOR_LEAVES[i % FOR_LEAVES.size()], place), chance, year)
				all[-1].grown = maxf(all[-1].grown, 0.6)
				break


func _find_place(surface: SurfaceSim, chance: Rng, from: float, apart: float) -> Vector2:
	for turn in range(TRIES):
		var place := Vector2(chance.float_between(4.0, surface.size.x - 4.0), chance.float_between(4.0, surface.size.y - 4.0))
		if place.distance_to(surface.entrances[0].place) >= from and is_ground(place, surface) \
				and all.all(func(other: Plant) -> bool: return other.place.distance_to(place) >= apart):
			return place
	return Vector2.INF


func _settle(plant: Plant, chance: Rng, year: float) -> void:
	var sizes := WILD_OLD if plant.lives_on() else WILD_SEEDLING
	plant.grown = minf(chance.float_between(sizes.x, sizes.y) + (0.0 if plant.lives_on() else minf(year, 2.0) * 0.4), 1.0)


func add(species: Plant.Species, place: Vector2) -> Plant:
	var plant := Plant.new(_next_id, species, place)
	_next_id += 1
	all.append(plant)
	changes += 1
	if _neighbours != null:
		_note(plant)
	return plant


# The one with this id, or null if it is gone.
func find(id: int) -> Plant:
	for plant in all:
		if plant.id == id:
			return plant
	return null


# Those that may stand within so many tiles of a place, and some that stand a little further off.
func near(place: Vector2, within: float) -> Array:
	_note_all()
	return _neighbours.around(place, within)


# For the first time, and after a kept colony has been taken up again.
func _note_all() -> void:
	if _neighbours != null and _noted == all.size():
		return
	_neighbours = SpatialIndex.over(Vector2(_width, _tiles / maxf(_width, 1.0)), SQUARE)
	_is_stem_near.resize(_tiles)
	_is_stem_near.fill(0)
	_noted = 0
	for plant in all:
		_note(plant)


func _note(plant: Plant) -> void:
	_neighbours.note(plant, plant.place)
	_noted += 1
	if Plant.STEMS[plant.species] <= 0.0:
		return
	var middle := Vector2i(plant.place.floor())
	for y in range(middle.y - 1, middle.y + 2):
		for x in range(middle.x - 1, middle.x + 2):
			var tile := y * _width + x
			if x >= 0 and x < _width and tile >= 0 and tile < _is_stem_near.size():
				_is_stem_near[tile] = 1


# How far the leaves of a plant reach, in tiles.
func reach(plant: Plant) -> float:
	return widest / 2.0 * Plant.WIDTHS[plant.species] * plant.grown * plant.stature()


# --- One tick --------------------------------------------------------------------------------------

func update(world: World, dt: float, rng: Rng) -> void:
	var is_time := is_growing(world)
	if is_time and not _was_growing:
		_wake(world, rng)
	_was_growing = is_time
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		_look_at_ground(world, is_time)
	_turns_due += all.size() * dt / LOOKS_EVERY
	while _turns_due >= 1.0 and not all.is_empty():
		_turns_due -= 1.0
		_turn = _turn % all.size()
		var plant := all[_turn]
		_live(plant, world, is_time, rng)
		if plant in all:
			_turn += 1


# In spring and in summer. Without seasons always.
func is_growing(world: World) -> bool:
	return not world.seasons().is_on or world.seasons().share(Seasons.Season.SPRING) + world.seasons().share(Seasons.Season.SUMMER) > 0.5


# One of them has its turn.
func _live(plant: Plant, world: World, is_time: bool, rng: Rng) -> void:
	var seasons := world.seasons()
	plant.rich = soil.at(plant.place)
	plant.light = light_of(plant) * world.surface.light_at(plant.place)
	if plant.is_dying:
		plant.withered += LOOKS_EVERY / WITHERS
		if plant.withered >= 1.0:
			_remove(plant)
		return
	if is_time:
		# In spring everything begins anew, and without seasons as soon as the last seed has fallen.
		plant.has_carried = plant.has_carried and (seasons.year > 1.0 if seasons.is_on else plant.seeds > 0)
		if plant.grown < minf(plant.light / FULL_LIGHT, 1.0):
			plant.grown = minf(plant.grown + plant.light * LOOKS_EVERY / grows_in, 1.0)
		plant.dark_for = plant.dark_for + LOOKS_EVERY if plant.light < dies_below else maxf(plant.dark_for - LOOKS_EVERY, 0.0)
		if plant.dark_for >= withers_in or _is_undermined(plant, world.surface):
			plant.is_dying = true
	plant.sucked = maxf(plant.sucked - LOOKS_EVERY / SUCKED_FOR, 0.0)
	var is_cold := seasons.is_on and seasons.share(Seasons.Season.WINTER) > 0.4
	if plant.lives_on():
		plant.leaves = move_toward(plant.leaves, 0.0 if is_cold else 1.0, LOOKS_EVERY / LEAVES_IN)
	elif is_cold:
		# It stands there dry until the snow is gone.
		plant.withered = minf(plant.withered + LOOKS_EVERY / WITHERS, 1.0)
	_carry(plant, world, rng)
	if plant.seeds > 0 and (is_cold or not seasons.is_on or (seasons.year >= Plant.RIPENS[plant.species].y and seasons.year < 3.0)):
		_let_fall(plant, world, is_cold, rng)


# When it is time it has got its seeds, more of them the larger it is and the richer its ground. Without seasons when it is full-grown.
func _carry(plant: Plant, world: World, rng: Rng) -> void:
	var seasons := world.seasons()
	if plant.has_carried or plant.is_flower() or plant.grown < Plant.BLOOMS_FROM:
		return
	if (seasons.year < Plant.RIPENS[plant.species].x or seasons.year >= 3.0) if seasons.is_on else plant.grown < 1.0:
		return
	plant.has_carried = true
	plant.picked.clear()
	plant.full = roundi(carries * Plant.SEEDS[plant.species] * lerpf(1.0, rich_ground, plant.rich) * plant.grown * rng.float_between(1.0 - seeds_differ, 1.0 + seeds_differ) \
		* world.aphids().seeds_left(plant, world.surface))
	plant.seeds = plant.full
	if not plant.cut.is_empty():
		world.cutting().leave_out_seeds(plant, world)


# Then its seeds fall, one by one, and the last of them when winter comes at the latest.
func _let_fall(plant: Plant, world: World, is_cold: bool, rng: Rng) -> void:
	var ripens := Plant.RIPENS[plant.species]
	var lasts := (ripens.z - ripens.y) * _season_length(world) if world.seasons().is_on else FALLS_IN
	plant.falls_due += plant.full * LOOKS_EVERY / lasts if not is_cold else float(plant.seeds)
	while plant.falls_due >= 1.0 and plant.seeds > 0:
		plant.falls_due -= 1.0
		var place := drop_seed(plant, world.surface, rng)
		world.report(SimEvent.Type.SEED_FELL, world.surface.id, place, roundi(plant.height() * FALLS_FROM * 100.0))


# In seconds.
func _season_length(world: World) -> float:
	return (world.daytime.length if world.daytime.length > 0.0 else Seasons.DAY) * maxf(world.seasons().days, 0.01)


# One of its seeds falls down, somewhere under its leaves. Returns where it lies.
func drop_seed(plant: Plant, surface: SurfaceSim, rng: Rng) -> Vector2:
	plant.seeds -= 1
	var out := maxf(sqrt(rng.next_float()) * reach(plant) * FALLS_WITHIN, plant.stem() + 0.25)
	var place := (plant.place + Vector2.from_angle(rng.float_between(-PI, PI)) * out).clamp(Vector2.ONE, surface.size - Vector2.ONE)
	surface.drop_crumb(place, plant.crumb() as Crumb.Kind)
	return place


# How much light gets to a plant, from 0 to 1. Whoever stands close by and is larger takes most of it where their leaves overlap, and two
# that are alike take half of it from each other.
func light_of(plant: Plant) -> float:
	var own := reach(plant)
	var light := 1.0
	for other: Plant in near(plant.place, own + widest / 2.0 * Plant.STATURE.y):
		if other == plant or other.leaves < SHADES_FROM or other.withered > 0.5 or other.is_felled():
			continue
		var its := reach(other)
		var overlap := own + its - plant.place.distance_to(other.place)
		if overlap <= 0.0:
			continue
		light *= 1.0 - clampf(overlap / (2.0 * own), 0.0, 1.0) * its * its / (own * own + its * its)
	return light


# Whether an entrance has opened right where it stands, or a tree is there. In a colony from before there were trees that happens.
func _is_undermined(plant: Plant, surface: SurfaceSim) -> bool:
	return surface.has_root_at(plant.place) or surface.entrances.any(func(entrance: Entrance) -> bool: return not entrance.is_fallen_in and entrance.place.distance_to(plant.place) < entrance.radius + plant.stem())


func _remove(plant: Plant) -> void:
	all.erase(plant)
	changes += 1
	if _neighbours != null:
		_neighbours.forget(plant, plant.place)
		_noted -= 1


# --- Seeds on the ground ---------------------------------------------------------------------------

# Seeds that have lain there for long enough take root, and so do sprouts on the waste heap.
func _look_at_ground(world: World, is_time: bool) -> void:
	var surface := world.surface
	surface.age_loose_crumbs(LOOKS_EVERY)
	_tell_what_grows_less(surface)
	if world.seasons().is_on and world.seasons().snow >= 1.0:
		_lie_under_snow(surface)
	surface.sources = surface.sources.filter(func(source: SurfaceSim.FoodSource) -> bool: return source.crumbs > 0 or not source.is_plants)
	if not is_time:
		return
	for i in range(surface.loose_crumbs.size() - 1, -1, -1):
		var place := surface.loose_crumbs[i]
		if surface.loose_ages[i] >= roots_in and Plant.from_crumb(surface.loose_kinds[i]) >= 0 and is_ground(place, surface):
			add(Plant.from_crumb(surface.take_loose_crumb(i)) as Plant.Species, place)
	for i in range(surface.waste.size() - 1, -1, -1):
		var piece := surface.waste[i]
		if piece.of in [Waste.Of.SPROUT, Waste.Of.SEED] and piece.carrier_id < 0 and piece.age >= roots_in and Plant.from_crumb(piece.kind) >= 0 and is_ground(piece.place, surface):
			surface.waste.remove_at(i)
			add(Plant.from_crumb(piece.kind) as Plant.Species, piece.place)


# Whether something can take root at this place.
func is_ground(place: Vector2, surface: SurfaceSim) -> bool:
	if not Rect2(Vector2.ZERO, surface.size).grow(-FROM_EDGE).has_point(place):
		return false
	var obstacle := surface.obstacle_near(place)
	return (obstacle == null or obstacle.distance_to(place) >= FROM_STONE) and surface.trunks.all(func(trunk: Trunk) -> bool: return trunk.is_clear(place, FROM_STONE)) \
		and surface.entrances.all(func(entrance: Entrance) -> bool: return entrance.is_fallen_in or entrance.place.distance_to(place) >= entrance.radius + FROM_ENTRANCE) \
		and near(place, FROM_STEM + THICKEST).all(func(plant: Plant) -> bool: return plant.place.distance_to(place) >= FROM_STEM + plant.stem())


# What has fallen from a plant and lies there when everything is white is under the snow, in one place for each plant. So it can be dug
# out like whatever else lay there in autumn (Snow). Berries do not keep.
func _lie_under_snow(surface: SurfaceSim) -> void:
	if _has_snowed:
		return
	_has_snowed = true
	for plant in all:
		if plant.is_flower():
			continue
		var kind := plant.crumb() as Crumb.Kind
		var count := 0
		for i in range(surface.loose_crumbs.size() - 1, -1, -1):
			if surface.loose_crumbs[i].distance_to(plant.place) <= reach(plant) + 0.5 and surface.loose_kinds[i] == kind:
				surface.take_loose_crumb(i)
				count += 1
		if count > 0 and not Crumb.is_fresh(kind):
			surface.sources.append(SurfaceSim.FoodSource.under(plant.place + Vector2(0.0, plant.stem() + 0.4), kind, count))


# It is spring. What is still there from last year begins to grow, whatever has died in winter falls over, and the others are a year older.
# Flowers have sent out their seeds, and berry bushes their runners.
func _wake(world: World, rng: Rng) -> void:
	var surface := world.surface
	_has_snowed = false
	for plant: Plant in all.duplicate():
		if plant.grown >= Plant.BLOOMS_FROM and plant.is_flower():
			_send_seeds(plant, surface, rng)
		elif plant.grown >= Plant.BLOOMS_FROM and Plant.HAS_RUNNERS[plant.species] and rng.next_float() < young_ones:
			var place := plant.place + Vector2.from_angle(rng.float_between(-PI, PI)) * reach(plant) * rng.float_between(RUNS.x, RUNS.y)
			if is_ground(place, surface):
				add(plant.species, place)
		if plant.lives_on():
			plant.winters += 1
			plant.has_carried = false
			plant.is_dying = plant.is_dying or (plant.is_flower() and plant.winters >= FLOWERS_LAST)
			if plant.cuts > 0:
				world.cutting().wake(plant)
		elif plant.withered > 0.5:
			_remove(plant)
			if surface.litter != null and Plant.STEMS[plant.species] > 0.0:
				surface.litter.let_stalk_fall(plant.place, plant.height(), plant.id)
	for source: SurfaceSim.FoodSource in surface.sources.duplicate():
		if source.crumbs <= 0 or Plant.from_crumb(source.kind) < 0 or Crumb.is_fresh(source.kind):
			continue
		for i in range(source.crumbs if source.is_plants else mini(WILD_SPROUTS, source.crumbs)):
			source.crumbs -= 1
			if source.is_plants and rng.next_float() >= survives_winter:
				continue
			surface.drop_crumb((source.position + Vector2.from_angle(rng.float_between(-PI, PI)) * sqrt(rng.next_float()) * 2.0).clamp(Vector2.ONE, surface.size - Vector2.ONE), source.kind)
		if source.is_plants:
			surface.sources.erase(source)


# With the wind, wherever that carries them.
func _send_seeds(plant: Plant, surface: SurfaceSim, rng: Rng) -> void:
	for i in range(1 if plant.lives_on() else ANNUALS_NEED):
		if rng.next_float() >= young_ones:
			continue
		var far := DANDELIONS_FLY if plant.species == Plant.Species.DANDELION else FLIES
		var place := plant.place + Vector2.from_angle(surface.wind + rng.float_between(-1.2, 1.2)) * rng.float_between(far.x, far.y)
		if is_ground(place, surface):
			add(plant.species, place)


# The more plants of a kind carry seeds the less of it comes from anywhere else.
func _tell_what_grows_less(surface: SurfaceSim) -> void:
	for kind in range(surface.fewer.size()):
		var species := Plant.from_crumb(kind)
		var carriers := 0
		for plant in all:
			carriers += 1 if plant.species == species and plant.grown >= Plant.BLOOMS_FROM else 0
		surface.fewer[kind] = HALF_OF_IT / (HALF_OF_IT + carriers)


# How much more often insects come now because of the flowers, from 1 up.
func insects_come(year: float) -> float:
	var blooming := 0
	for plant in all:
		blooming += 1 if plant.is_flower() and plant.is_blooming(year) else 0
	return 1.0 + draws_insects * blooming / (blooming + HALF_OF_INSECTS)


# Where the next one lies, beside a flower, or Vector2.INF if that has nothing to do with flowers. The more there are the likelier.
func beside_flower(year: float, surface: SurfaceSim, rng: Rng) -> Vector2:
	var blooming := all.filter(func(one: Plant) -> bool: return one.is_flower() and one.is_blooming(year))
	if blooming.is_empty() or rng.next_float() >= blooming.size() / (blooming.size() + HALF_OF_INSECTS):
		return Vector2.INF
	var plant: Plant = blooming[rng.int_between(0, blooming.size() - 1)]
	var place := plant.place + Vector2.from_angle(rng.float_between(-PI, PI)) * rng.float_between(BESIDE_FLOWER.x, BESIDE_FLOWER.y)
	return place if is_ground(place, surface) else Vector2.INF


# --- Ants and plants -------------------------------------------------------------------------------

# Somebody has dropped a piece of waste here.
func enrich(place: Vector2) -> void:
	soil.enrich(place, enriches)


# An ant has taken up a crumb: how far it gets with it until it loses it, in tiles, or INF if it does not.
func loses_after(kind: int, way: float, rng: Rng) -> float:
	if loses <= 0.0 or Plant.from_crumb(kind) < 0 or rng.next_float() >= loses:
		return INF
	return way * rng.float_between(LOST_AT.x, LOST_AT.y)


# Nobody walks through a stem: this place, or if one is there the nearest beside it. Whoever comes up against one, on its way to `bearing`,
# goes round it as fast as it would have gone on, on the side that leads more nearly there.
func beside_stems(place: Vector2, bearing := INF) -> Vector2:
	if all.is_empty():
		return place
	_note_all()
	var tile := floori(place.y) * _width + floori(place.x)
	if tile < 0 or tile >= _is_stem_near.size() or _is_stem_near[tile] == 0:
		return place
	for plant: Plant in near(place, THICKEST + HALF_ANT):
		var gap := plant.stem()
		if gap <= 0.0:
			continue
		var off := place - plant.place
		gap += HALF_ANT
		if off.length_squared() < gap * gap:
			var out := off.normalized() if off != Vector2.ZERO else Vector2.RIGHT
			if bearing != INF:
				var side := 1.0 if out.cross(Vector2.from_angle(bearing)) >= 0.0 else -1.0
				out = out.rotated(side * (gap - off.length()) / gap)
			place = plant.place + out * gap
	return place
