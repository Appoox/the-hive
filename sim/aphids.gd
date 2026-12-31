# sim/aphids.gd
# Aphids (DESIGN.md §10.13): small green insects that sit together on the stems of plants and drink from them. Ants tap them for sweet drops, keep
# ladybirds off them, carry them to other plants, keep their eggs over the winter, and eat some.
#
# In spring a few herds come by themselves, far from the nest, and all summer long they have young ones. Where ants look after them they get
# many. That costs the plant: it has fewer seeds, and with too many of them it withers. Where nobody does, ladybirds and their larvae eat them.
class_name Aphids
extends RefCounted

# What a worker does at a herd: drink her fill, stay there and guard it, or go home, after she has guarded it for a while.
enum Shift { DRINKS, GUARDS, LEAVES }

# The keys this class reads from the "aphids" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["doubles_in", "drop_in", "bears", "overrun_in"]
const ZERO_OR_MORE: Array[String] = ["wild", "guards", "eaten", "costs_seeds", "hunters_every"]
# How often herds and eggs are looked after, and how often it is looked for workers who come past a herd, in seconds: they are fast.
const LOOKS_EVERY := 1.0
const SENDS_EVERY := 0.35

# In seasons since the last winter: when the eggs hatch that have come through it, when herds begin to come by themselves and until when, when they
# lay eggs, by when the last of them are dead, and from when to when ladybirds are about.
const HATCH_AT := 0.12
const COME_FROM := 0.4
const COME_UNTIL := 2.0
const EGGS_FROM := 2.4
const DEAD_BY := 2.95
const HUNT_FROM := 0.5
const HUNT_UNTIL := 2.4

# Which plants those go to that come by themselves, by Plant.Species: the ones with stems. Ants may put some on any other as well.
const HOSTS: Array[bool] = [false, true, true, true, true, false, true, false, false, false, false, false]
# And on which of them they are black, as the black bean aphid is, and not green.
const DARK_ON: Array[bool] = [false, true, false, false, false, false, false, false, true, true, true, true]
# How many come at a time, how far from an entrance at least, in tiles, and how often, in seconds, as long as there are too few herds.
const COME_TOGETHER := 5.0
const COME_FAR_FROM := 12.0
const COME_EVERY := 40.0
# A plant of this height, in tiles, bears as many as any can, and a small one this share of that at least.
const BEARS_ALL_FROM := 2.4
const BEARS_LEAST := 0.3
# There are never more than so many times as many on a plant as it bears. When there are nearly as many as it bears some get wings and fly to
# another plant: from which share on, how many at a time, how far at the most, in tiles, and how often, in seconds.
const NEVER_ABOVE := 1.5
const FLY_FROM := 0.85
const FLY_TOGETHER := 2.0
const FLY_WITHIN := 16.0
const FLY_EVERY := 60.0
# With so many of them a plant loses as many seeds as it can.
const COSTS_ALL_FROM := 12.0

# How many drops fill an ant's crop, how long she takes over one, in seconds, and for how long at most she stays to drink.
const DROPS_TO_FILL := 4.0
const TAPS_FOR := 0.7
const PATIENCE := 60.0
# For how long one stays there to guard them, in seconds, and how often she goes a few steps. When she is this hungry she goes home before that.
const GUARDS_FOR := 110.0
const PACES_EVERY := 3.0
const TOO_HUNGRY := 0.7
# A herd of so many has one guard, and from so many on as many as the tuning says. And never more than this share of the workers guard any.
const ONE_GUARD_FROM := 3.0
const GUARDS_FROM := 8.0
const GUARDS_SHARE := 0.2
# From how far a worker who looks for food notices a herd, in tiles.
const NOTICES := 3.5
# They leave so many alone when they take some home to eat. Those that are too many for the plant they always do.
const LEAVE_ALONE := 6.0
const TOO_MANY := 0.95

# How long a row of them is along a stem, in tiles, how many sit beside each other on a thick stem, on a leaf and on a thin twig, and how much of
# a limb they take up at the most, as a share.
const ROW := 0.19
const ON_STEM := 3
const ON_TWIG := 2
const THICK := 0.08
const TAKES_UP := 0.7
# How far around a stem the outer ones sit, in radians, and across a leaf, in tiles.
const ROUND := 1.15
const ACROSS := 0.14
# From how far beyond the last one of them an ant can reach them, in tiles.
const REACH := 0.55

# Herds of so many draw ladybirds. How many of those that come are larvae, as a share, how long one stays if nobody chases it away, and in how
# many seconds it eats an aphid, first the ladybird and then its larva.
const DRAWS_FROM := 6.0
const LARVAE := 0.4
const STAYS := Vector2(45.0, 80.0)
const EATS_IN := Vector2(8.0, 5.0)
# How long a ladybird takes to land, in seconds, and from how far it is seen to come, in tiles. How fast a larva climbs, in tiles a second.
const LANDS_IN := 1.4
const COMES_FROM := Vector3(3.4, 1.2, 3.0)
const LARVA_CLIMBS := 0.4
# How close an ant has to get to it, in tiles.
const MEETS := 0.55
# How fast a ladybird flies off, in tiles a second, and how long one sees it, in seconds. How hard a larva is thrown, to the side and up, and how
# long it lies there before it crawls away.
const FLIES_OFF := Vector2(2.6, 1.9)
const SEEN_FOR := 2.0
const THROWN := Vector2(1.5, 1.2)
const LIES_FOR := 5.0
# How long an ant wipes her mouth after that, in seconds: they taste bitter.
const WIPES_FOR := 1.8

# How many eggs each lays, how many of those that are left outside come through the winter, as a share, how many a worker carries at a time, and how
# many they keep at the most.
const EGGS_EACH := 1.5
const LEFT_OUTSIDE := 0.1
const EGGS_AT_ONCE := 4
const KEEP_MOST := 24
# In the nest: how often somebody licks them clean, how long that takes, and after how long without that they get mouldy, all in seconds.
const LICKED_EVERY := 45.0
const LICKS_FOR := 2.5
const MOULD_AFTER := 300.0
const MOULD_EVERY := 20.0
# How often one of them hatches there, in seconds, how many workers carry young ones out at a time, how far from the entrance the plant may be that they
# bring them to, in tiles, and until when, in seasons.
const HATCHES_EVERY := 3.0
const CARRY_OUT := 2
const BRING_WITHIN := 26.0
const BRING_UNTIL := 0.95
const FROM_WALL := 0.5
const AT_HEAP := 0.6

# One that somebody has let go of on the ground crawls to the nearest plant no further than this, in tiles, so fast, in tiles a second.
const CRAWLS_WITHIN := 7.0
const CRAWLS := 0.4
const THERE := 0.35
# When their stem is cut so many of them find another plant.
const SAVED := 4


# Those that sit together on one plant.
class Herd:
	var plant_id := -1
	# On which of its limbs (Limbs), and how far along that the middle of them is, as a share.
	var limb := 0
	var at := 0.5
	# Whether they are black.
	var is_dark := false
	# How many there are. Below 1 there are none, and the rest is one that is on its way.
	var count := 0.0
	# How many of them have a drop ready.
	var ready := 0.0
	# How many eggs they have laid here, in autumn, and whether they have done so this year.
	var eggs := 0
	var has_laid := false
	# In how many seconds the next ladybird comes by, and the next of them fly off because it gets too full here.
	var until_hunter := 0.0
	var until_flight := FLY_EVERY
	# What somebody had cut off the plant when they sat down where they are (Plant.cuts).
	var cuts := 0


# A ladybird, or its larva, that has come to eat them.
class Hunter:
	var id := 0
	var plant_id := -1
	var is_larva := false
	# Where it is on the plant, or where it is going to land, as for a herd. How far a larva has climbed, in tiles.
	var limb := 0
	var at := 0.0
	var climbed := 0.0
	# Where that is in space, in tiles from where the plant stands, which way is out of what it sits on, and which way it looks.
	var place := Vector3.ZERO
	var up := Vector3(0.0, 1.0, 0.0)
	var ahead := Vector3(0.0, 0.0, 1.0)
	# How long until it has landed, until it eats the next one, and how much longer it stays, all in seconds.
	var lands_in := 0.0
	var eats_in := 0.0
	var stays_for := 0.0
	# Whether it has gone off the plant, for how long, in seconds, and how fast it flies or falls, in tiles a second.
	var is_off := false
	var off_for := 0.0
	var speed := Vector3.ZERO


# One on the ground, on its way to a plant.
class Stray:
	var place := Vector2.ZERO
	var plant_id := -1
	var is_dark := false


# Eggs that ants have brought into the nest, in a heap beside their larvae, and the young ones that have hatched out of them there. How long it is since
# somebody has licked them, in seconds.
class Heap:
	var place := Vector2.ZERO
	var eggs := 0
	var young := 0
	var is_dark := false
	var licked_ago := 0.0
	var licker_id := -1


# How many herds there are at least that have come by themselves. How long it takes until there are twice as many aphids in one, and until each has the
# next drop ready, in seconds.
var wild := 0.0
var doubles_in := 1.0
var drop_in := 1.0
# How many workers guard a large herd, and how likely one who comes to drink takes one home to eat instead if the larvae lack meat, as a share.
var guards := 0.0
var eaten := 0.0
# How many a large plant bears, and after how many seconds with too many of them it withers. How many of its seeds it loses to them at the most, as a
# share, and how often a ladybird comes by, in seconds.
var bears := 1.0
var overrun_in := 1.0
var costs_seeds := 0.0
var hunters_every := 0.0
var is_on := false

var _until_look := LOOKS_EVERY
var _until_send := SENDS_EVERY
var _until_come := 0.0
var _next_hunter := 0


# Reads and checks the "aphids" tuning section. Without one there are none. Returns null after push_error if anything is missing or out of range.
static func from_dict(aphids_tuning: Dictionary) -> Aphids:
	if not is_tuning_valid(aphids_tuning):
		return null
	var aphids := Aphids.new()
	aphids.retune(aphids_tuning)
	return aphids


static func is_tuning_valid(aphids_tuning: Dictionary) -> bool:
	return aphids_tuning.is_empty() or TuningCheck.passes("Aphids", aphids_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(aphids_tuning: Dictionary) -> void:
	is_on = not aphids_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(aphids_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on or world.surface.plants == null or world.is_rival():
		return  # Another colony on the same land leaves aphids alone.
	var surface := world.surface
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		var year := world.seasons().year if world.seasons().is_on else 1.5
		if not world.is_guest:  # What lives out there is the same for all nests of a colony.
			_let_come(world, year, rng)
			for herd: Herd in surface.herds.duplicate():
				_live(herd, world, year, rng)
			surface.herds = surface.herds.filter(func(herd: Herd) -> bool: return herd.count >= 1.0 or herd.eggs > 0)
		_look_after_eggs(world, year)
	_until_send -= dt
	if _until_send <= 0.0:
		_until_send += SENDS_EVERY
		_send_workers(world)
	for hunter: Hunter in surface.hunters.duplicate() if not world.is_guest else [] as Array[Hunter]:
		_hunt(hunter, world, dt)
	for stray: Stray in surface.strays.duplicate() if not world.is_guest else [] as Array[Stray]:
		_crawl(stray, world, dt)
	for scene in world.scenes:
		# A copy, because some go to the other scene.
		for ant: Ant in scene.ants.duplicate():
			ant.wipes_left = maxf(ant.wipes_left - dt, 0.0)
			ant.is_load_aphid = ant.is_load_aphid and ant.carried == Ant.Carried.MEAT
			if ant.is_steered:
				continue
			if ant.state == Ant.State.HERDING:
				if scene == world.nest:
					_go_on_inside(ant, world, dt)
				else:
					_go_on_outside(ant, world, dt)
			elif (ant.carried == Ant.Carried.APHID or ant.carried == Ant.Carried.APHID_EGGS) and ant.state != Ant.State.CLIMBING:
				let_go(ant, world)  # It has something more urgent to do.


# --- Herds ------------------------------------------------------------------------------------------

# The one on this plant, or null.
static func herd_on(plant_id: int, surface: SurfaceSim) -> Herd:
	for herd in surface.herds:
		if herd.plant_id == plant_id:
			return herd
	return null


# How many this plant bears without withering.
func room_on(plant: Plant) -> float:
	return bears * clampf(plant.height() / BEARS_ALL_FROM, BEARS_LEAST, 1.0)


# How many of its seeds the aphids leave a plant, as a share.
func seeds_left(plant: Plant, surface: SurfaceSim) -> float:
	var herd := herd_on(plant.id, surface) if is_on else null
	return 1.0 - costs_seeds * minf(herd.count / COSTS_ALL_FROM, 1.0) if herd != null else 1.0


# Whether aphids can live on this one now.
static func suits(plant: Plant) -> bool:
	return Climbing.carries(plant) and not plant.is_dying and plant.withered < 0.3 and not plant.is_felled()


# As long as there are too few herds some come with the wind, one herd after the other.
func _let_come(world: World, year: float, rng: Rng) -> void:
	_until_come -= LOOKS_EVERY
	if _until_come > 0.0 or year < COME_FROM or year >= COME_UNTIL or world.surface.herds.size() >= roundi(wild):
		return
	_until_come = COME_EVERY
	var surface := world.surface
	var free := surface.plants.all.filter(func(plant: Plant) -> bool:
		return HOSTS[plant.species] and suits(plant) and plant.place.distance_to(surface.nearest_entrance(plant.place).place) >= COME_FAR_FROM and herd_on(plant.id, surface) == null)
	if not free.is_empty():
		var plant: Plant = free[rng.int_between(0, free.size() - 1)]
		_join(plant, COME_TOGETHER, DARK_ON[plant.species], world)


# So many of them sit down on this plant, with those that are there already.
func _join(plant: Plant, count: float, is_dark: bool, world: World, limb := -1, at := 0.5) -> void:
	var herd := herd_on(plant.id, world.surface)
	if herd == null:
		herd = Herd.new()
		herd.plant_id = plant.id
		herd.is_dark = is_dark
		herd.until_hunter = hunters_every
		herd.limb = limb
		herd.at = clampf(at, 0.12, 0.88)
		if limb < 0 and not _look_for_home(herd, plant, world):
			return
		herd.cuts = plant.cuts
		world.surface.herds.append(herd)
	herd.count += count


# Where on its plant a herd sits best: rather far up on a stem, on the twig of a bush that one sees best, or else on a leaf. Returns whether there is
# such a place.
func _look_for_home(herd: Herd, plant: Plant, world: World) -> bool:
	var limbs := Limbs.straight(plant, world)
	var best := -INF
	for limb in limbs.all:
		var worth := -INF
		match limb.part:
			Limbs.Part.STEM:
				# Of a bush the one in the middle is covered by leaves.
				worth = 3.0 if not plant.is_woody() else 0.0
			Limbs.Part.TWIG:
				var out := limb.point_at(1.0) / maxf(limbs.wide, 0.1)
				worth = 2.0 + absf(out.x) + 0.5 * out.y + (0.6 if limb.number < Limbs.OTHERS_FROM else 0.0)
			Limbs.Part.LEAF:
				worth = -2.0 + 0.5 * Climbing.nearer(limb.point_at(0.6)) / maxf(limbs.wide, 0.1) + limb.length() / maxf(limbs.wide, 0.1)
		if worth > best and limb.left >= 1.0:
			best = worth
			herd.limb = limb.id
			herd.at = {Limbs.Part.STEM: 0.62, Limbs.Part.TWIG: 0.6, Limbs.Part.LEAF: 0.55}[limb.part]
	return best > -INF


# One second in the life of a herd.
func _live(herd: Herd, world: World, year: float, rng: Rng) -> void:
	var surface := world.surface
	var plant := surface.plants.find(herd.plant_id)
	if plant == null or plant.is_felled() or (plant.is_dying and plant.withered > 0.6):
		_scatter(herd, plant.place if plant != null else Vector2.INF, world)
		return
	if plant.cuts != herd.cuts:
		herd.cuts = plant.cuts
		var limb := Limbs.straight(plant, world).find(herd.limb)
		if (limb == null or limb.left < 1.0) and not _look_for_home(herd, plant, world):
			_scatter(herd, plant.place, world)
			return
	if year < EGGS_FROM and (herd.has_laid or herd.eggs > 0):
		_wait_for_spring(herd, year, rng)
		return
	if year >= EGGS_FROM:
		if not herd.has_laid:
			herd.has_laid = true
			herd.eggs += roundi(herd.count * EGGS_EACH)
		herd.count = maxf(herd.count - herd.count * LOOKS_EVERY / maxf((DEAD_BY - year) * _season_length(world), LOOKS_EVERY), 0.0)
		herd.ready = minf(herd.ready, herd.count)
		return
	var room := room_on(plant)
	herd.count += herd.count * log(2.0) / doubles_in * LOOKS_EVERY * maxf(1.0 - herd.count / (room * NEVER_ABOVE), 0.0)
	herd.ready = minf(herd.ready + herd.count * LOOKS_EVERY / drop_in, floorf(herd.count))
	if herd.count > room:
		plant.sucked += LOOKS_EVERY / overrun_in + LOOKS_EVERY / Plants.SUCKED_FOR
		plant.is_dying = plant.is_dying or plant.sucked >= 1.0
	if herd.count > room * FLY_FROM:
		herd.until_flight -= LOOKS_EVERY
		if herd.until_flight <= 0.0:
			herd.until_flight = FLY_EVERY
			_fly_on(herd, plant, world, rng)
	_draw_hunters(herd, plant, world, year, rng)


# Some of them have got wings, and found a herd of their own on another plant.
func _fly_on(herd: Herd, plant: Plant, world: World, rng: Rng) -> void:
	var surface := world.surface
	var there := surface.plants.near(plant.place, FLY_WITHIN).filter(func(other: Plant) -> bool:
		return HOSTS[other.species] and suits(other) and other.place.distance_to(plant.place) <= FLY_WITHIN and herd_on(other.id, surface) == null)
	if there.is_empty():
		return
	herd.count -= FLY_TOGETHER
	_join(there[rng.int_between(0, there.size() - 1)], FLY_TOGETHER, herd.is_dark, world)


# In winter there are only their eggs. Of those that nobody has brought into a nest few hatch.
func _wait_for_spring(herd: Herd, year: float, rng: Rng) -> void:
	herd.count = 0.0
	herd.ready = 0.0
	if year < HATCH_AT:
		return
	herd.has_laid = false
	var come_through := herd.eggs * LEFT_OUTSIDE
	herd.eggs = 0
	herd.count = floorf(come_through) + (1.0 if rng.next_float() < fposmod(come_through, 1.0) else 0.0)


# In seconds.
static func _season_length(world: World) -> float:
	return (world.daytime.length if world.daytime.length > 0.0 else Seasons.DAY) * maxf(world.seasons().days, 0.01)


# Their plant is gone, or what they sat on. A few find another one.
func _scatter(herd: Herd, place: Vector2, world: World) -> void:
	for i in range(mini(floori(herd.count), SAVED) if place != Vector2.INF else 0):
		_set_down(place + Vector2.from_angle(i * Limbs.GOLDEN_ANGLE) * 0.5, herd.is_dark, world.surface)
	herd.count = 0.0
	herd.eggs = 0


# --- Where each of them sits -------------------------------------------------------------------------

# How many sit beside each other on this limb.
static func beside_each_other(limb: Limbs.Limb) -> int:
	return ON_STEM if limb.half_width >= THICK or limb.is_flat() else ON_TWIG


# How much of the limb they take up, in tiles, on a plant that is so large.
static func spread(count: float, limb: Limbs.Limb, grown: float) -> float:
	return minf(ceilf(count / beside_each_other(limb)) * ROW, limb.length() * grown * TAKES_UP)


# Where the one with this number sits, in tiles from where the plant stands, which way is out of the limb there, and which way it looks: mostly down
# the stem. They sit in rows across it, and every other row a little further round.
static func seat(number: int, herd: Herd, limb: Limbs.Limb, grown: float) -> Array[Vector3]:
	var each := beside_each_other(limb)
	var rows := maxf(ceilf(herd.count / each), 1.0)
	var row := floori(number / float(each))
	var own := (hash(Vector2i(number, herd.plant_id * 7 + 3)) % 997) / 996.0 - 0.5
	# The first sit in the middle, and whoever comes later sits further out to either side.
	var out := ceilf(row / 2.0) * (1.0 if row % 2 == 1 else -1.0)
	var along := herd.at + (out + own * 0.4) * spread(herd.count, limb, grown) / rows / maxf(limb.length() * grown, 0.05)
	var aside := (number % each - (each - 1) / 2.0) / maxf((each - 1) / 2.0, 0.5) + (0.22 if row % 2 == 1 else -0.22) + own * 0.2
	var found := on_limb(limb, clampf(along, 0.03, 0.97), aside, grown)
	found.append((-limb.way_at(along) + found[1].cross(limb.way_at(along)) * own * 0.9).normalized())
	return found


# A place on a limb, so far along it, and `aside` from -1 to 1 from the left to the right as one sees it: around a stem on the side that one looks at,
# or across a leaf. And which way is out of it there.
static func on_limb(limb: Limbs.Limb, along: float, aside: float, grown: float) -> Array[Vector3]:
	var way := limb.way_at(along)
	var place := limb.point_at(along) * grown
	if limb.is_flat():
		var up := Climbing.out_of(limb, along)
		return [place + way.cross(up) * aside * ACROSS + up * Climbing.HALF_THICK, up]
	var toward := Vector3(0.0, cos(Climbing.LOOKS_DOWN), sin(Climbing.LOOKS_DOWN))
	var front := (toward - way * way.dot(toward)).normalized()
	var right := front.cross(way)
	if right.x < 0.0 or (right.x == 0.0 and right.z < 0.0):
		right = -right
	var out := front * cos(aside * ROUND) + right * sin(aside * ROUND)
	return [place + out * limb.half_width * grown, out]


# The herd that an ant up on a plant can reach from where it is, or null.
func near(ant: Ant, world: World) -> Herd:
	if not is_on or ant.plant_id < 0 or ant.fall_speed > 0.0:
		return null
	var herd := herd_on(ant.plant_id, world.surface)
	var plant := world.surface.plants.find(ant.plant_id)
	if herd == null or plant == null:
		return null
	var limb := world.climbing().limbs_of(plant, world).find(herd.limb)
	if limb == null:
		return null
	var half := spread(maxf(herd.count, 1.0), limb, plant.grown) / 2.0
	if ant.limb == herd.limb:
		return herd if absf(ant.limb_at - herd.at) * limb.length() * plant.grown <= half + REACH else null
	return herd if ant.perch.distance_to(limb.point_at(herd.at) * plant.grown) <= half + REACH else null


# --- What ants do with them ---------------------------------------------------------------------------

# Whether an ant can still drink something here.
func has_drop_for(ant: Ant, herd: Herd, world: World) -> bool:
	return herd.ready >= 1.0 and ant.crop < world.foods().full_crop(world.colony) * 0.99


# She taps one with her feelers, and drinks the drop that it lets go of.
func tap(ant: Ant, herd: Herd, world: World) -> void:
	herd.ready -= 1.0
	world.foods().sip(ant, world.colony, 1.0 / DROPS_TO_FILL)
	ant.drinks_left = TAPS_FOR
	world.report(SimEvent.Type.APHID_TAPPED, world.surface.id, ant.position, ant.id)


# She takes one up in her jaws: a live one, to bring it to another plant, or one to eat.
func take(ant: Ant, herd: Herd, to_eat := false) -> void:
	herd.count -= 1.0
	herd.ready = minf(herd.ready, maxf(floorf(herd.count), 0.0))
	ant.carried = Ant.Carried.MEAT if to_eat else Ant.Carried.APHID
	ant.is_load_aphid = to_eat
	ant.is_load_dark = herd.is_dark
	ant.is_scouting = false


# She sets it down where she is: on a plant that is where it stays, and on the ground it crawls away to one.
func settle(ant: Ant, world: World) -> void:
	ant.carried = Ant.Carried.NOTHING
	var plant := world.surface.plants.find(ant.plant_id) if ant.plant_id >= 0 else null
	if plant == null:
		_set_down(world.surface.jaws_place(ant), ant.is_load_dark, world.surface)
		return
	var limb := world.climbing().limbs_of(plant, world).find(ant.limb)
	var stays := limb != null and limb.part in [Limbs.Part.STEM, Limbs.Part.TWIG, Limbs.Part.LEAF]
	_join(plant, 1.0, ant.is_load_dark, world, ant.limb if stays else -1, ant.limb_at)
	world.report(SimEvent.Type.APHID_SETTLED, world.surface.id, ant.position, ant.id)


# She takes some of their eggs up in her jaws, all that she can.
func take_eggs(ant: Ant, herd: Herd) -> void:
	ant.load_eggs = mini(herd.eggs, EGGS_AT_ONCE)
	ant.is_load_dark = herd.is_dark
	herd.eggs -= ant.load_eggs
	ant.carried = Ant.Carried.APHID_EGGS
	ant.is_scouting = false


# She lets go of what she has, wherever she is.
func let_go(ant: Ant, world: World) -> void:
	var is_eggs := ant.carried == Ant.Carried.APHID_EGGS
	if not is_eggs and ant.scene_id == SceneSim.SceneId.SURFACE:
		settle(ant, world)
		return
	ant.carried = Ant.Carried.NOTHING
	if ant.scene_id == SceneSim.SceneId.NEST:
		var heap := heap_near(world.nest, ant.position, CRAWLS_WITHIN)
		if heap == null:
			heap = _begin_heap(world.nest, ant.position)
		heap.is_dark = ant.is_load_dark
		if is_eggs:
			heap.eggs += ant.load_eggs
		else:
			heap.young += 1
	elif ant.plant_id >= 0:
		var herd := herd_on(ant.plant_id, world.surface)
		if herd != null:
			herd.eggs += ant.load_eggs
	ant.load_eggs = 0


# --- Workers up on the plant ---------------------------------------------------------------------------

# Finds somebody for each herd that wants looking after, among those who are looking for food nearby.
func _send_workers(world: World) -> void:
	var surface := world.surface
	if surface.herds.is_empty() or surface.is_winter or world.weather().pours() > 0.0 or not world.climbing().is_on:
		return
	var herders := surface.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.CLIMBING and ant.errand == Climbing.Errand.HERD)
	var workers := world.living_ants().filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.WORKER).size()
	var guarding := herders.filter(func(ant: Ant) -> bool: return ant.shift == Shift.GUARDS).size()
	for herd in surface.herds:
		var plant := surface.plants.find(herd.plant_id)
		if plant == null or not Climbing.carries(plant):
			continue
		var here := herders.filter(func(ant: Ant) -> bool: return ant.climbs_for == plant.id)
		var drinking := here.filter(func(ant: Ant) -> bool: return ant.shift == Shift.DRINKS).size()
		var may_guard := here.size() < guards_for(herd) and guarding < maxf(workers * GUARDS_SHARE, 1.0)
		var may_drink := drinking < floori(herd.ready / DROPS_TO_FILL)
		var may_fetch := herd.eggs > 0 and drinking == 0 and kept_in(world.nest) < KEEP_MOST
		if not may_guard and not may_drink and not may_fetch:
			continue
		for ant in surface.ants:
			if ant.is_steered or ant.state != Ant.State.FORAGING or ant.carried != Ant.Carried.NOTHING or ant.caste != Ant.Caste.WORKER or ant.position.distance_to(plant.place) > NOTICES:
				continue
			if may_guard or may_fetch or world.foods().is_thirsty(ant, world.colony):
				world.climbing().send(ant, plant, Climbing.Errand.HERD)
				ant.shift = Shift.DRINKS
				break


# How many workers this herd wants to have around it.
func guards_for(herd: Herd) -> int:
	return roundi(guards) if herd.count >= GUARDS_FROM else mini(roundi(guards), 1 if herd.count >= ONE_GUARD_FROM else 0)


# Whether what a worker climbs this plant for is still there.
func is_worth_it(ant: Ant, plant: Plant, world: World) -> bool:
	if ant.errand == Climbing.Errand.SETTLE:
		return ant.carried == Ant.Carried.APHID
	var herd := herd_on(plant.id, world.surface)
	return is_on and herd != null and (herd.count >= 1.0 or herd.eggs > 0)


# One tick of a worker up on a plant with aphids, or with one in her jaws. Returns whether she has anything left to do there.
func goes_on(ant: Ant, limbs: Limbs, plant: Plant, speed: float, dt: float, world: World, rng: Rng) -> bool:
	var climbing := world.climbing()
	if ant.errand == Climbing.Errand.SETTLE:
		return _brings_one(ant, limbs, plant, speed * dt, world)
	var hunter := _hunter_on(plant.id, world.surface)
	if hunter != null and hunter.lands_in <= 0.0 and ant.carried == Ant.Carried.NOTHING:
		# Everybody up there runs at it. What happens when they meet is up to _hunt().
		climbing.goes_toward(ant, limbs, plant, hunter.limb, hunter.at, speed * dt)
		return true
	var herd := herd_on(plant.id, world.surface)
	var limb := limbs.find(herd.limb) if herd != null else null
	if limb == null or not is_worth_it(ant, plant, world) or ant.carried != Ant.Carried.NOTHING:
		return false
	if ant.busy_left > 0.0:
		return true
	# Each has a place of her own beside them, and a guard goes from one to the next.
	var half := spread(maxf(herd.count, 1.0), limb, plant.grown) / 2.0
	var turn := floori(ant.work_left / PACES_EVERY) if ant.shift == Shift.GUARDS else 0
	var along := herd.at + ((ant.id + turn) % 3 - 1) * (half * 0.8 + 0.1) / maxf(limb.length() * plant.grown, 0.05)
	if not climbing.goes_toward(ant, limbs, plant, limb.id, clampf(along, 0.03, 0.97), speed * dt):
		return ant.work_left > 0.0
	if ant.shift == Shift.GUARDS:
		if ant.work_left > 0.0 and ant.hunger() < TOO_HUNGRY and herd.count >= 1.0:
			return true
		ant.shift = Shift.LEAVES
		ant.work_left = PATIENCE
	return _takes_something(ant, herd, plant, world, rng)


# She has got to the herd: she takes eggs home if there are any, or one to eat if there are too many or the larvae lack meat, or drinks. After that she
# stays to guard them if somebody is wanted. Returns whether she stays.
func _takes_something(ant: Ant, herd: Herd, plant: Plant, world: World, rng: Rng) -> bool:
	if herd.eggs > 0 and kept_in(world.nest) < KEEP_MOST and not ant.has_drunk:
		take_eggs(ant, herd)
		return false
	if not ant.has_drunk and herd.count > LEAVE_ALONE and world.foods().is_on:
		var are_too_many := herd.count > room_on(plant) * TOO_MANY
		if are_too_many or (world.surface.is_meat_wanted and rng.next_float() < eaten):
			take(ant, herd, true)
			return false
	if has_drop_for(ant, herd, world) and ant.work_left > 0.0:
		tap(ant, herd, world)
		ant.busy_left = TAPS_FOR
		return true
	if ant.shift == Shift.LEAVES or world.seasons().is_winter():
		return false
	var there := world.surface.ants.filter(func(other: Ant) -> bool:
		return other != ant and other.state == Ant.State.CLIMBING and other.climbs_for == plant.id and other.errand == Climbing.Errand.HERD and other.shift == Shift.GUARDS)
	if there.size() >= guards_for(herd):
		return false
	ant.shift = Shift.GUARDS
	ant.work_left = GUARDS_FOR
	return true


# With an aphid in her jaws: to where the others sit on this plant, or where they could. Returns whether she still has it.
func _brings_one(ant: Ant, limbs: Limbs, plant: Plant, distance: float, world: World) -> bool:
	if ant.carried != Ant.Carried.APHID:
		return false
	var herd := herd_on(plant.id, world.surface)
	if herd == null:
		herd = Herd.new()
		if not _look_for_home(herd, plant, world):
			let_go(ant, world)
			return false
	if ant.work_left > 0.0 and limbs.find(herd.limb) != null and not world.climbing().goes_toward(ant, limbs, plant, herd.limb, herd.at, distance):
		return true
	settle(ant, world)
	return false


# --- On the ground, and in the nest --------------------------------------------------------------------

# On the ground: with a young one to a plant, and with eggs home.
func _go_on_outside(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	if ant.carried == Ant.Carried.APHID:
		var plant := _plant_for_young(world)
		if plant == null:
			let_go(ant, world)
			world.foraging().take_over(ant)
		else:
			world.climbing().send(ant, plant, Climbing.Errand.SETTLE)
		return
	if ant.carried != Ant.Carried.APHID_EGGS:
		world.foraging().take_over(ant)
		return
	var before := ant.position
	ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = surface.beside_trunks(ant.position.clamp(Vector2.ZERO, surface.size), ant.bearing)
	if ant.position != before and surface.is_going_in(ant):
		world.come_in(ant)


# The plant that young ones are carried to: the nearest to the nest that has room for more.
func _plant_for_young(world: World) -> Plant:
	var surface := world.surface
	var nearest := BRING_WITHIN
	var found: Plant = null
	for plant in surface.plants.all:
		var way := plant.place.distance_to(surface.nearest_entrance(plant.place).place)
		if way >= nearest or not suits(plant):
			continue
		var herd := herd_on(plant.id, surface)
		if herd == null or herd.count < room_on(plant) * 0.4:
			nearest = way
			found = plant
	return found


# In the nest: with eggs to the heap, with a young one out, and with empty jaws to the heap, to lick it or to fetch a young one.
func _go_on_inside(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.busy_left > 0.0:
		return
	ant.work_left -= dt
	if ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		if ant.carried != Ant.Carried.NOTHING:
			let_go(ant, world)
		_rest(ant, nest)
		return
	if ant.carried == Ant.Carried.APHID:
		if world.movement().follow(ant, nest.terrain, nest.entrance_of(ant).way, dt):
			world.go_out(ant)
		return
	var heap := _heap_for(nest) if ant.carried == Ant.Carried.APHID_EGGS else _heap_of(ant, nest)
	if heap == null:
		_rest(ant, nest)
		return
	if not world.brood().go_to(ant, heap.place, world, dt) and ant.position.distance_to(heap.place) > AT_HEAP:
		return
	if ant.carried == Ant.Carried.APHID_EGGS:
		heap.eggs += ant.load_eggs
		heap.is_dark = ant.is_load_dark
		ant.load_eggs = 0
		ant.carried = Ant.Carried.NOTHING
		ant.busy_left = TAPS_FOR
		_rest(ant, nest)
	elif heap.young > 0:
		take_young(ant, heap)
		ant.entrance_id = nest.nearest_entrance(ant).id
		ant.work_left = PATIENCE * 2.0
	else:
		heap.licked_ago = 0.0
		ant.busy_left = LICKS_FOR
		ant.drinks_left = LICKS_FOR
		_rest(ant, nest)


static func _rest(ant: Ant, nest: NestSim) -> void:
	for heap in nest.egg_heaps:
		if heap.licker_id == ant.id:
			heap.licker_id = -1
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0


# Some of the eggs, to lay them somewhere else in the nest, or down a plant again.
func take_from_heap(ant: Ant, heap: Heap) -> void:
	ant.load_eggs = mini(heap.eggs, EGGS_AT_ONCE)
	heap.eggs -= ant.load_eggs
	ant.carried = Ant.Carried.APHID_EGGS


func take_young(ant: Ant, heap: Heap) -> void:
	heap.young -= 1
	ant.carried = Ant.Carried.APHID
	ant.is_load_dark = heap.is_dark


# How many eggs the colony has, those that somebody is just bringing not counted.
static func kept_in(nest: NestSim) -> int:
	var sum := 0
	for heap in nest.egg_heaps:
		sum += heap.eggs
	return sum


# The nearest heap within so many tiles, or null.
static func heap_near(nest: NestSim, place: Vector2, reach: float) -> Heap:
	var found: Heap = null
	for heap in nest.egg_heaps:
		if heap.place.distance_to(place) <= reach:
			reach = heap.place.distance_to(place)
			found = heap
	return found


# The one that an ant is on its way to.
static func _heap_of(ant: Ant, nest: NestSim) -> Heap:
	for heap in nest.egg_heaps:
		if heap.licker_id == ant.id:
			return heap
	return null


# Where workers bring the eggs to: beside the brood, at the end of the nursery's floor where no meat lies.
static func _heap_for(nest: NestSim) -> Heap:
	var floor_there := nest.floor_below(nest.nursery)
	for heap in nest.egg_heaps:
		if absf(heap.place.y - floor_there.y) <= 1.5 and absf(heap.place.x - floor_there.x) <= Brood.FLOOR_WALK:
			return heap
	var ends := nest.floor_ends(floor_there)
	var best := floor_there
	var most := -INF
	for x: float in [ends.x + FROM_WALL, ends.y - FROM_WALL]:
		var off := INF
		for larder in nest.larders:
			off = minf(off, larder.place.distance_to(Vector2(x, floor_there.y)))
		if minf(off, 50.0) > most:
			most = minf(off, 50.0)
			best = nest.floor_below(Vector2(x, floor_there.y - 0.3))
	return _begin_heap(nest, best)


static func _begin_heap(nest: NestSim, place: Vector2) -> Heap:
	var heap := Heap.new()
	heap.place = place
	nest.egg_heaps.append(heap)
	return heap


# What happens to the eggs in the nest: they have to be licked now and then, or they get mouldy, and in spring they hatch, and somebody carries the
# young ones out.
func _look_after_eggs(world: World, year: float) -> void:
	var nest := world.nest
	for heap in nest.egg_heaps:
		heap.licked_ago += LOOKS_EVERY
		if heap.eggs > 0 and heap.licked_ago >= MOULD_AFTER and fmod(heap.licked_ago, MOULD_EVERY) < LOOKS_EVERY:
			heap.eggs -= 1
		var is_spring := year >= HATCH_AT and year < BRING_UNTIL
		if is_spring and heap.eggs > 0 and world.tick_count % roundi(HATCHES_EVERY * world.tick_hz) < world.tick_hz:
			heap.eggs -= 1
			heap.young += 1
		elif not is_spring and year < EGGS_FROM:
			heap.young = 0  # Nobody has found a plant for them, or taken them out in time.
			heap.eggs = 0
		var is_young_due := heap.young > 0 and _plant_for_young(world) != null and nest.outings > 0.5
		if (is_young_due or (heap.eggs > 0 and heap.licked_ago >= LICKED_EVERY)) and heap.licker_id < 0:
			_send_to(heap, is_young_due, world)
		elif heap.licker_id >= 0:
			var licker := world.find_ant(heap.licker_id)
			if licker == null or licker.is_steered or licker.state != Ant.State.HERDING or licker.carried != Ant.Carried.NOTHING:
				heap.licker_id = -1
	nest.egg_heaps = nest.egg_heaps.filter(func(heap: Heap) -> bool: return heap.eggs > 0 or heap.young > 0)


# Somebody who has nothing to do goes to this heap.
func _send_to(heap: Heap, to_fetch: bool, world: World) -> void:
	var nest := world.nest
	if world.defence().is_unsafe(world) or (to_fetch and nest.is_winter):
		return
	if to_fetch and world.living_ants().filter(func(one: Ant) -> bool: return one.carried == Ant.Carried.APHID and not one.is_steered).size() >= CARRY_OUT:
		return
	var ant: Ant = SpatialIndex.nearest_of(nest.ants, heap.place, INF, func(one: Ant) -> bool:
		return not one.is_steered and one.state == Ant.State.IDLE and one.caste == Ant.Caste.WORKER and one.carried == Ant.Carried.NOTHING and one.busy_left <= 0.0 and one.is_on_surface() \
			and one.chill < 0.5 and nest.way_to_brood.distance_from(one.square, one.segment_index) < INF)
	if ant == null:
		return
	ant.state = Ant.State.HERDING
	ant.work_left = PATIENCE
	heap.licker_id = ant.id


# --- Ladybirds and their larvae ------------------------------------------------------------------------

# The one that is at a plant now, or null.
static func _hunter_on(plant_id: int, surface: SurfaceSim) -> Hunter:
	for hunter in surface.hunters:
		if hunter.plant_id == plant_id and not hunter.is_off:
			return hunter
	return null


# Now and then one comes by, by day and when it does not rain, whether there are ants or not.
func _draw_hunters(herd: Herd, plant: Plant, world: World, year: float, rng: Rng) -> void:
	if hunters_every <= 0.0 or herd.count < DRAWS_FROM or year < HUNT_FROM or year >= HUNT_UNTIL or world.daytime.darkness() > 0.5 or world.weather().pours() > 0.0 \
			or _hunter_on(plant.id, world.surface) != null:
		return
	herd.until_hunter -= LOOKS_EVERY
	if herd.until_hunter > 0.0:
		return
	herd.until_hunter = hunters_every * rng.float_between(0.6, 1.4)
	send_hunter(herd, plant, rng.next_float() < LARVAE, world)


func send_hunter(herd: Herd, plant: Plant, is_larva: bool, world: World) -> Hunter:
	var hunter := Hunter.new()
	hunter.id = _next_hunter
	_next_hunter += 1
	hunter.plant_id = plant.id
	hunter.is_larva = is_larva
	hunter.limb = herd.limb
	hunter.at = herd.at
	hunter.lands_in = 0.0 if is_larva else LANDS_IN
	hunter.eats_in = EATS_IN.y if is_larva else EATS_IN.x
	hunter.stays_for = STAYS.y if is_larva else STAYS.x
	world.surface.hunters.append(hunter)
	return hunter


# One tick of one of them.
func _hunt(hunter: Hunter, world: World, dt: float) -> void:
	var surface := world.surface
	if hunter.is_off:
		_go_off(hunter, surface, world.movement().gravity, dt)
		return
	var plant := surface.plants.find(hunter.plant_id)
	var limbs := world.climbing().limbs_of(plant, world) if plant != null else null
	var herd := herd_on(hunter.plant_id, surface)
	hunter.stays_for -= dt
	if limbs == null or limbs.find(herd.limb if herd != null else hunter.limb) == null or herd == null or herd.count < 1.0 or hunter.stays_for <= 0.0:
		_leave(hunter, Vector2.from_angle(hunter.id * Limbs.GOLDEN_ANGLE))
		return
	_come_to(hunter, herd, limbs, plant, dt)
	for ant in surface.ants_of_colony():
		if ant.plant_id != plant.id or ant.fall_speed > 0.0 or ant.perch.distance_to(hunter.place) > MEETS or hunter.lands_in > 0.3:
			continue
		if not hunter.is_larva:
			_chase_off(hunter, ant, world)
			return
		if not ant.is_steered and ant.carried == Ant.Carried.NOTHING:
			throw_off(hunter, ant, world)
			return


# It gets to the herd, and eats one after the other.
func _come_to(hunter: Hunter, herd: Herd, limbs: Limbs, plant: Plant, dt: float) -> void:
	var goal := limbs.find(herd.limb)
	hunter.limb = herd.limb
	# It sits at the lower end of them, where one sees it best.
	hunter.at = clampf(herd.at - spread(herd.count, goal, plant.grown) * 0.5 / maxf(goal.length() * plant.grown, 0.05), 0.04, 0.96)
	var is_there := hunter.lands_in <= 0.0
	if hunter.is_larva:
		hunter.climbed += LARVA_CLIMBS * dt
		var way := limbs.way_up(herd.limb, hunter.at, hunter.climbed / maxf(plant.grown, 0.05))
		hunter.limb = int(way.x)
		hunter.at = way.y
		is_there = way.z > 0.0
	else:
		hunter.lands_in -= dt
	var limb := limbs.find(hunter.limb)
	# In the middle of a thick stem, and on top of a twig.
	var found := on_limb(limb, hunter.at, 0.0, plant.grown)
	if beside_each_other(limb) == ON_TWIG:
		for aside: float in [-0.8, 0.8]:
			if on_limb(limb, hunter.at, aside, plant.grown)[1].z > found[1].z:
				found = on_limb(limb, hunter.at, aside, plant.grown)
	hunter.up = found[1]
	hunter.ahead = limb.way_at(hunter.at)
	hunter.place = found[0] + COMES_FROM * pow(maxf(hunter.lands_in, 0.0) / LANDS_IN, 1.5)
	if not is_there:
		return
	hunter.eats_in -= dt
	if hunter.eats_in <= 0.0:
		hunter.eats_in = EATS_IN.y if hunter.is_larva else EATS_IN.x
		herd.count = maxf(herd.count - 1.0, 0.0)
		herd.ready = minf(herd.ready, floorf(herd.count))


# An ant has got at a ladybird and bites it in the leg. It flies off, and the ant wipes its mouth.
func _chase_off(hunter: Hunter, ant: Ant, world: World) -> void:
	var away := Vector2(hunter.place.x - ant.perch.x, 0.2)
	_leave(hunter, away.normalized())
	_wipe(ant)
	world.report(SimEvent.Type.LADYBIRD_FLED, world.surface.id, ant.position, ant.id)


# An ant takes a larva by its skin and throws it off the plant.
func throw_off(hunter: Hunter, ant: Ant, world: World) -> void:
	_leave(hunter, Vector2(ant.perch_ahead.x + (0.4 if ant.perch_up.x >= 0.0 else -0.4), 0.35).normalized())
	_wipe(ant)
	world.report(SimEvent.Type.HUNTER_THROWN, world.surface.id, ant.position, ant.id)


static func _wipe(ant: Ant) -> void:
	ant.wipes_left = WIPES_FOR
	if not ant.is_steered:
		ant.busy_left = maxf(ant.busy_left, WIPES_FOR)


# The larva that the player's ant can get hold of from where it is, or null.
func larva_near(ant: Ant, world: World) -> Hunter:
	for hunter in world.surface.hunters:
		if hunter.is_larva and not hunter.is_off and hunter.plant_id == ant.plant_id and ant.plant_id >= 0 and hunter.place.distance_to(ant.perch) <= MEETS + 0.15:
			return hunter
	return null


# It goes off its plant, this way.
static func _leave(hunter: Hunter, away: Vector2) -> void:
	hunter.is_off = true
	var goes := THROWN if hunter.is_larva else FLIES_OFF
	hunter.speed = Vector3(away.x * goes.x, away.y * goes.x, goes.y)


# A ladybird flies away, and a larva falls and crawls off.
static func _go_off(hunter: Hunter, surface: SurfaceSim, gravity: float, dt: float) -> void:
	hunter.off_for += dt
	if not hunter.is_larva:
		hunter.place += hunter.speed * dt
		hunter.speed += hunter.speed * dt
	elif hunter.place.z > 0.0:
		hunter.speed.z -= gravity * dt
		hunter.place += hunter.speed * dt
		if hunter.place.z <= 0.0:
			hunter.place.z = 0.0
			hunter.off_for = 0.0
			hunter.speed = Vector3(signf(hunter.speed.x) * LARVA_CLIMBS, LARVA_CLIMBS * 0.4, 0.0)
			hunter.up = Vector3(0.0, 0.0, 1.0)
			hunter.ahead = hunter.speed.normalized()
	else:
		hunter.place += hunter.speed * dt
	if hunter.off_for >= (LIES_FOR if hunter.is_larva and hunter.place.z <= 0.0 else SEEN_FOR if not hunter.is_larva else INF):
		surface.hunters.erase(hunter)


# --- On the ground --------------------------------------------------------------------------------------

func _set_down(place: Vector2, is_dark: bool, surface: SurfaceSim) -> void:
	var stray := Stray.new()
	stray.is_dark = is_dark
	stray.place = place.clamp(Vector2.ZERO, surface.size)
	surface.strays.append(stray)


func take_stray(ant: Ant, stray: Stray, surface: SurfaceSim) -> void:
	surface.strays.erase(stray)
	ant.carried = Ant.Carried.APHID
	ant.is_load_dark = stray.is_dark


# The one that is nearest to a place on the ground, no further than that, or null.
static func stray_near(place: Vector2, surface: SurfaceSim, reach: float) -> Stray:
	var found: Stray = null
	for stray in surface.strays:
		if stray.place.distance_to(place) <= reach:
			reach = stray.place.distance_to(place)
			found = stray
	return found


# To the nearest plant. If there is none nobody will see it again.
func _crawl(stray: Stray, world: World, dt: float) -> void:
	var surface := world.surface
	var plant := surface.plants.find(stray.plant_id) if stray.plant_id >= 0 else null
	if plant == null or not suits(plant):
		plant = null
		var nearest := CRAWLS_WITHIN
		for other: Plant in surface.plants.near(stray.place, CRAWLS_WITHIN):
			if suits(other) and other.place.distance_to(stray.place) <= nearest:
				nearest = other.place.distance_to(stray.place)
				plant = other
		if plant == null:
			surface.strays.erase(stray)
			return
		stray.plant_id = plant.id
	stray.place = stray.place.move_toward(plant.place, CRAWLS * dt)
	if stray.place.distance_to(plant.place) <= THERE:
		surface.strays.erase(stray)
		_join(plant, 1.0, stray.is_dark, world)
