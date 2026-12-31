# sim/garden.gd
# The garden (DESIGN.md §8.10): a fungus that ants grow deep in the nest on leaves, as real leaf-cutters do. A piece of a leaf that somebody brings home (Harvest) is laid on it, and chewed to pulp.
# On that the fungus grows, tuft beside tuft along the floor of a chamber, as far as there is room. Larvae and the queen can live on it as they do on meat, and leaf-cutters on nothing else.
#
# It is never eaten bare: without a little of each tuft nothing would grow again.
#
# Its worst enemy is MOULD, as in nature. A grey patch begins somewhere by chance, and the more likely the less the garden is looked after. It grows, it spreads to the tufts beside it, and nothing
# grows where it is. Whoever tends the garden pulls it out and carries it to the waste heap, and the later that is done the more goes with it. One healthy tuft always stays.
#
# There can be a garden in every chamber. The player begins another one by laying some pieces of the fungus down there, and the others go on with that. So do they by themselves once there is no more room.
class_name Garden
extends RefCounted

# What an ant does there.
enum Job {
	BRINGS,     # A piece of a leaf.
	CHEWS,      # One that lies there.
	WEEDS,      # Pulls out mould.
	LICKS,      # Cleans it. So mould is less likely.
	PUTS_BACK,  # A piece of fungus that nobody needs.
	PLANTS,     # And one in another chamber.
}


# One tuft of it.
class Tuft:
	# Where it stands on the floor, in tiles, and which one it is from where the garden has begun: 0 there, 1 beside it to the right, -1 to the left.
	var place := Vector2.ZERO
	var at := 0
	# What tells it from the others for the eye. That stays the same if a garden falls into two.
	var number := 0
	# How much fungus there is, in pieces as an ant carries them, and how much pulp for it to grow on, in pieces of leaf.
	var fungus := 0.0
	var pulp := 0.0
	# How mouldy it is, from 0 to 1, and how much of that has been loosened already.
	var mould := 0.0
	var loosened := 0.0
	# Who weeds it or is on her way to do so: her id, or -1.
	var keeper_id := -1

	func is_healthy() -> bool:
		return mould <= 0.0


# A piece of a leaf that lies on it and is not chewed yet.
class Leaf:
	var snippet: Cutting.Snippet
	var place := Vector2.ZERO
	# Which tuft it becomes pulp for, how far it is chewed, from 0 to 1, for how long it has been there, in seconds, and who is at it: her id, or -1.
	var tuft: Garden.Tuft
	var chewed := 0.0
	var age := 0.0
	var keeper_id := -1


# All of it that is in one chamber.
class Plot:
	# Where it has begun, on the floor, in tiles.
	var place := Vector2.ZERO
	# From left to right.
	var tufts: Array[Garden.Tuft] = []
	var leaves: Array[Garden.Leaf] = []
	# Whether the others look after it. While the player has laid too few pieces down here they do not, and it lives for so many seconds more.
	var is_tended := true
	var yours := 0
	var lives_for := 0.0
	# How well it is looked after, from 0 to 1.
	var care := 1.0
	# How far to the left and to the right there is room for tufts, counted as Tuft.at is, and what that was worked out for.
	var room := Vector2i.ZERO
	var room_for := Vector3i(-1, -1, -1)

	func at(number: int) -> Garden.Tuft:
		for tuft in tufts:
			if tuft.at == number:
				return tuft
		return null

	func total() -> float:
		var sum := 0.0
		for tuft in tufts:
			sum += tuft.fungus
		return sum


# The keys this class reads from the "garden" section of data/tuning.json: those that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["tuft_holds", "bits_per_leaf", "bit_grows_in", "pulp_most", "chew_time", "chew_rubs", "weed_time", "weed_strokes", "mould_every", "mould_grows_in", "mould_spreads_in", "mould_eats_in"]
const ZERO_OR_MORE: Array[String] = ["starting_tufts", "starting_pulp", "keeps", "tenders", "care_lasts"]
const WHOLE: Array[String] = ["starting_tufts", "tenders"]

# Tufts stand so far apart, in tiles, and a garden goes no further from where it has begun than so many of them.
const APART := 0.45
const FURTHEST := 11
# So far it keeps away from the walls, from stores, from the middle of the nursery and from the queen's own place, in tiles.
const FROM_WALLS := 0.5
const FROM_STORES := 1.7
const FROM_LARDERS := 0.9
const FROM_BROOD := 2.3
const FROM_QUEEN := 1.5
# The floor may go up or down by so much from one tuft to the next, in tiles.
const STEP := 0.45
# Two tufts beside each other are no longer on one floor if one of them stands so much lower. So many of them beyond a hole are a garden of their own.
const ONE_FLOOR := 0.7
const LEAST_PART := 3
# A garden needs room for so many tufts.
const LEAST_ROOM := 5
# How often it grows, in ticks, and how often it is looked for work there, in seconds.
const GROWS_EVERY := 10
const LOOKS_EVERY := 1.0
# With nothing on it a tuft grows at this share of its full speed, and it is planted with so much, in pieces.
const FROM_NOTHING := 0.3
const PLANTED := 0.12
# There is this chance of mould for a garden with so many tufts, none for one with only a few, and with all the care there can be only this share of it.
const TUFTS := 10.0
const TOO_FEW := 3
const WITH_CARE := 0.25
# Mould begins so large, and is noticed from here on. From there on it spreads. Others than gardeners come for it only from so much on, or if a leaf has lain there for so long, in seconds.
const BEGINS := 0.05
const NOTICED := 0.15
const SPREADS_FROM := 0.5
const URGENT := 0.55
const WAITS := 45.0
# An empty end where a leaf could go counts as if it had this much pulp already. So gaps are filled first.
const AT_THE_ENDS := 0.35
# A larger piece of leaf gives more pulp than one of this length, in tiles, and a smaller one less, but no more and no less than these.
const LEAF_LENGTH := 0.8
const WORTH := Vector2(0.5, 2.0)
# How close an ant has to be to a tuft or a leaf, in tiles.
const REACH := 0.55
# A worker gives up after so many seconds, and one that licks does so for between so many.
const PATIENCE := 60.0
const LICKS_FOR := Vector2(3.0, 6.0)
# How long an ant bows when she lays something down, in seconds.
const LAYS_DOWN_FOR := 0.45
# What the player has begun with too few pieces lives for so long, in seconds.
const LIVES_FOR := 120.0
# Workers begin another garden when all there are hold so much of what they could, as a share.
const FULL := 0.85
# From this share on of what its tufts can hold it is better to eat of it than to let it stand.
const NEARLY := 0.8
# While the thumb rubs it stays where it is for so long after each time, in seconds.
const STANDS_FOR := 0.35
# And for so long after the last stroke that has pulled at mould the next one does not dig, in seconds.
const WEEDS_FOR := 1.2
const NOBODY := -1

# Whether there is one in this game.
var is_on := false
# How many tufts a colony begins with, and how much pulp is under each.
var starting_tufts := 0
var starting_pulp := 0.0
# How many pieces of fungus a tuft holds, how many a piece of leaf becomes, how many seconds one takes on a full tuft, and how much of each tuft is never taken.
var tuft_holds := 1.0
var bits_per_leaf := 1.0
var bit_grows_in := 1.0
var keeps := 0.0
# How many pieces of leaf there can be under a tuft.
var pulp_most := 1.0
# How long an ant chews at a leaf, in seconds, or how often the thumb has to rub over it. And the same for pulling out mould, there by strokes.
var chew_time := 1.0
var chew_rubs := 1.0
var weed_time := 1.0
var weed_strokes := 1.0
# How many workers at a time tend it where there are no gardeners, and how long it is kept clean by one of them, in seconds.
var tenders := 0
var care_lasts := 0.0
# In how many seconds mould begins, on average, in how many a patch has grown all over a tuft and gets to the next, and in how many it eats a piece of fungus.
var mould_every := 1.0
var mould_grows_in := 1.0
var mould_spreads_in := 1.0
var mould_eats_in := 1.0

# How many pieces there are to be had now, in all gardens together.
var to_spare := 0

var _until_look := LOOKS_EVERY


# Reads and checks the "garden" tuning section. Without one there is none. Returns null after push_error if anything is missing or out of range.
static func from_dict(garden_tuning: Dictionary) -> Garden:
	if not is_tuning_valid(garden_tuning):
		return null
	var garden := Garden.new()
	garden.retune(garden_tuning)
	return garden


static func is_tuning_valid(garden_tuning: Dictionary) -> bool:
	return garden_tuning.is_empty() or TuningCheck.passes("Garden", garden_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


# Takes new values between ticks.
func retune(garden_tuning: Dictionary) -> void:
	is_on = not garden_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if not is_on:
			continue
		if key in WHOLE:
			set(key, int(garden_tuning[key]))
		else:
			set(key, float(garden_tuning[key]))


# What a colony begins with: a small one, here or wherever there is room for it beside the brood.
func lay_out(nest: NestSim, here := Vector2.INF) -> void:
	if not is_on or starting_tufts == 0 or not nest.plots.is_empty():
		return
	var place := here if here != Vector2.INF else find_place(nest)
	if place == Vector2.INF:
		return
	var plot := _begin(place, nest, true)
	for i in range(starting_tufts):
		var tuft := _tuft_at(plot, ceili(i / 2.0) * (1 if i % 2 == 1 else -1), nest)
		if tuft != null:
			tuft.fungus = lerpf(0.75, 0.55, i / float(starting_tufts)) * tuft_holds
			tuft.pulp = starting_pulp
	_count(nest)


# All the garden that there is now: so many tufts around a place on the floor (Founding).
func begin_with(place: Vector2, tufts: int, nest: NestSim) -> void:
	nest.plots.clear()
	var plot := _begin(place, nest, true)
	var number := 0
	for i in range(2 * FURTHEST):
		var tuft := _tuft_at(plot, ceili(i / 2.0) * (1 if i % 2 == 1 else -1), nest)
		if tuft == null:
			continue
		tuft.fungus = 0.6 * tuft_holds
		tuft.pulp = starting_pulp
		number += 1
		if number >= tufts:
			break
	_count(nest)


# Another garden begins with a single piece of fungus that somebody has brought from another nest (Commuting).
func add_plot(place: Vector2, nest: NestSim) -> void:
	var plot := _begin(place, nest, true)
	var tuft := _tuft_at(plot, 0, nest)
	if tuft != null:
		tuft.fungus = 1.0
		tuft.pulp = starting_pulp
	_count(nest)


# The garden from which somebody can take a piece without harm, or null.
func plot_with_bit(nest: NestSim) -> Plot:
	for plot in nest.plots:
		if spare_in(plot) >= 1:
			return plot
	return null


# One tick of `dt` seconds.
func update(world: World, dt: float, rng: Rng) -> void:
	var nest := world.nest
	if not is_on:
		to_spare = 0
		return
	for plot: Plot in nest.plots.duplicate():
		_look_for_room(plot, nest)
	if world.is_every(GROWS_EVERY):
		_go_on(nest, world.seconds_in(GROWS_EVERY), rng)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		_send(world, rng)
	for ant in nest.ants:
		if ant.is_steered:
			_rub(ant, nest, world, dt)
			continue
		if ant.state == Ant.State.RETURNING or ant.state == Ant.State.IDLE:
			if ant.carried == Ant.Carried.SNIPPET:
				_gives(ant, Job.BRINGS)
			elif ant.carried == Ant.Carried.FUNGUS:
				_gives(ant, Job.PUTS_BACK)
		if ant.state == Ant.State.GARDENING and ant.busy_left <= 0.0:
			_work(ant, world, dt, rng)


# --- What grows there ---------------------------------------------------------------------------------

func _go_on(nest: NestSim, dt: float, rng: Rng) -> void:
	for plot: Plot in nest.plots.duplicate():
		plot.care = maxf(plot.care - dt / maxf(care_lasts, 0.1), 0.0)
		for leaf in plot.leaves:
			leaf.age += dt
		for tuft in plot.tufts:
			_grow(tuft, plot, dt)
		_let_mould(plot, dt, rng)
		if not plot.is_tended:
			plot.lives_for -= dt
		# What is bare at an end is no longer part of it.
		for end: int in [0, -1]:
			while plot.tufts.size() > 1 and _is_bare(plot.tufts[end], plot):
				plot.tufts.remove_at(0 if end == 0 else plot.tufts.size() - 1)
		if plot.tufts.is_empty() or (not plot.is_tended and plot.lives_for <= 0.0):
			nest.plots.erase(plot)
	_count(nest)


func _grow(tuft: Tuft, plot: Plot, dt: float) -> void:
	if not tuft.is_healthy():
		tuft.fungus = maxf(tuft.fungus - tuft.mould * dt / mould_eats_in, 0.0)
		return
	if tuft.pulp <= 0.0 or tuft.fungus >= tuft_holds:
		return
	if tuft.fungus < PLANTED:
		# It spreads over from beside.
		var left := plot.at(tuft.at - 1)
		var right := plot.at(tuft.at + 1)
		if (left == null or left.fungus < PLANTED or not left.is_healthy()) and (right == null or right.fungus < PLANTED or not right.is_healthy()):
			return
	var grows := minf(lerpf(FROM_NOTHING, 1.0, tuft.fungus / tuft_holds) / bit_grows_in * dt, tuft_holds - tuft.fungus)
	grows = minf(grows, tuft.pulp * bits_per_leaf)
	tuft.fungus += grows
	tuft.pulp = maxf(tuft.pulp - grows / bits_per_leaf, 0.0)


func _let_mould(plot: Plot, dt: float, rng: Rng) -> void:
	var healthy := plot.tufts.filter(func(tuft: Tuft) -> bool: return tuft.is_healthy()).size()
	if plot.tufts.is_empty():
		return
	if rng.next_float() < dt / mould_every * maxi(plot.tufts.size() - TOO_FEW, 0) / (TUFTS - TOO_FEW) * lerpf(1.0, WITH_CARE, plot.care):
		var tuft := plot.tufts[rng.int_between(0, plot.tufts.size() - 1)]
		if tuft.is_healthy() and healthy > 1:
			tuft.mould = BEGINS
			healthy -= 1
	for tuft: Tuft in plot.tufts.duplicate():
		if tuft.is_healthy():
			continue
		if tuft.fungus <= 0.0:
			# There is nothing left for it to live on.
			tuft.pulp = 0.0
			tuft.mould = maxf(tuft.mould - dt / mould_grows_in, 0.0)
			tuft.loosened = 0.0 if tuft.is_healthy() else tuft.loosened
			continue
		tuft.mould = minf(tuft.mould + dt / mould_grows_in, 1.0)
		if tuft.mould < SPREADS_FROM:
			continue
		for side: int in [-1, 1]:
			var next := plot.at(tuft.at + side)
			if next != null and next.is_healthy() and next.fungus > 0.0 and healthy > 1 and rng.next_float() < dt / mould_spreads_in:
				next.mould = BEGINS
				healthy -= 1


func _is_bare(tuft: Tuft, plot: Plot) -> bool:
	return tuft.fungus <= 0.01 and tuft.pulp <= 0.0 and tuft.is_healthy() and tuft.keeper_id == NOBODY and not plot.leaves.any(func(leaf: Leaf) -> bool: return leaf.tuft == tuft)


# How many pieces there are to be had.
func _count(nest: NestSim) -> void:
	to_spare = 0
	for plot in nest.plots:
		to_spare += spare_in(plot)


func spare_in(plot: Plot) -> int:
	if not plot.is_tended:
		return 0
	var spare := 0.0
	for tuft in plot.tufts:
		if tuft.is_healthy():
			spare += maxf(tuft.fungus - keeps, 0.0)
	return floori(spare)


# How full it is, as a share of what there is room for: what grows there and what that still can grow on.
func fullness(plot: Plot) -> float:
	var there := plot.total()
	for tuft in plot.tufts:
		there += tuft.pulp * bits_per_leaf
	return there / maxf((plot.room.y - plot.room.x + 1) * (tuft_holds + pulp_most * bits_per_leaf), 0.1)


# Whether there is so much fungus on its tufts that they hardly grow any more.
func is_nearly_full(plot: Plot) -> bool:
	return plot.total() >= plot.tufts.size() * tuft_holds * NEARLY


# How many more pieces of leaf there is room for in all of them.
func leaves_wanted(nest: NestSim) -> int:
	var wanted := 0.0
	for plot in nest.plots:
		if not plot.is_tended:
			continue
		wanted += (plot.room.y - plot.room.x + 1 - plot.tufts.size()) * pulp_most
		for tuft in plot.tufts:
			wanted += maxf(pulp_most - tuft.pulp, 0.0) if tuft.is_healthy() else 0.0
		wanted -= plot.leaves.size()
	return maxi(floori(wanted), 0)


# --- Where it is ------------------------------------------------------------------------------------------

# How far there is room to both sides, as the ground is now. If somebody has dug below it, it comes down with that, and where the chamber has been filled up it is gone.
func _look_for_room(plot: Plot, nest: NestSim) -> void:
	var now := Vector3i(nest.terrain.changes(), nest.stores.size() + nest.larders.size() * 16, roundi(nest.nursery.x * 10.0) + roundi(nest.nursery.y * 10.0) * 1000)
	if plot.room_for == now:
		return
	plot.room_for = now
	var floor_y := plot.place.y
	for tuft: Tuft in plot.tufts.duplicate():
		var above := tuft.place - Vector2(0.0, 0.3)
		if nest.terrain.is_solid(nest.terrain.cell_at(above)):
			plot.tufts.erase(tuft)
			plot.leaves = plot.leaves.filter(func(leaf: Leaf) -> bool: return leaf.tuft != tuft)
			continue
		tuft.place = nest.floor_below(above)
		if tuft.at == 0:
			plot.place = tuft.place
	_hold_together(plot, floor_y, nest)
	for leaf in plot.leaves:
		leaf.place.y = leaf.tuft.place.y
	plot.room = _room_around(plot.place, nest)
	for tuft in plot.tufts:
		plot.room = Vector2i(mini(plot.room.x, tuft.at), maxi(plot.room.y, tuft.at))  # Whatever grows there already stays.


# A garden is what stands on one floor. If a worm or somebody else has dug a hole through that, the largest part that still stands where the floor was is the garden from now on. Another one that is
# large enough is a garden of its own, and what has come down into the hole is brought back to the rest.
func _hold_together(plot: Plot, floor_y: float, nest: NestSim) -> void:
	var parts: Array[Array] = []
	for tuft in plot.tufts:
		var last: Tuft = parts[-1][-1] if not parts.is_empty() else null
		if last == null or tuft.at != last.at + 1 or absf(tuft.place.y - last.place.y) > ONE_FLOOR:
			parts.append([])
		parts[-1].append(tuft)
	if parts.size() < 2:
		return
	var has_fallen := func(part: Array) -> bool: return part.all(func(tuft: Tuft) -> bool: return tuft.place.y - floor_y > ONE_FLOOR)
	var largest: Array = parts[0]
	for part in parts:
		if part.size() - (FURTHEST * 2 if has_fallen.call(part) else 0) > largest.size() - (FURTHEST * 2 if has_fallen.call(largest) else 0):
			largest = part
	var brought := 0.0
	var homeless: Array[Leaf] = []
	for part in parts:
		if part == largest:
			continue
		var its_leaves := plot.leaves.filter(func(leaf: Leaf) -> bool: return leaf.tuft in part)
		plot.leaves = plot.leaves.filter(func(leaf: Leaf) -> bool: return not leaf.tuft in part)
		if part.size() >= LEAST_PART and not has_fallen.call(part):
			var other := Plot.new()
			other.is_tended = plot.is_tended
			other.lives_for = plot.lives_for
			other.care = plot.care
			other.tufts.assign(part)
			other.leaves.assign(its_leaves)
			_count_from(other, plot.place)
			nest.plots.append(other)
			continue
		homeless.append_array(its_leaves)
		for tuft: Tuft in part:
			brought += tuft.fungus if tuft.is_healthy() else 0.0
	plot.tufts.assign(largest)
	_count_from(plot, plot.place)
	# As much of it as there is room for.
	for tuft in plot.tufts:
		if tuft.is_healthy():
			var more := minf(brought, tuft_holds - tuft.fungus)
			tuft.fungus += more
			brought -= more
	for leaf in homeless:
		leaf.tuft = plot.at(int(_emptiest(plot).x))
		if leaf.tuft == null:
			leaf.tuft = plot.tufts[0]
		leaf.place = leaf.tuft.place
		plot.leaves.append(leaf)


# From now on it begins at the tuft that is nearest to this place, and the others are counted from there.
func _count_from(plot: Plot, place: Vector2) -> void:
	var first := plot.tufts[0]
	for tuft in plot.tufts:
		if tuft.place.distance_to(place) < first.place.distance_to(place):
			first = tuft
	var off := first.at
	for tuft in plot.tufts:
		tuft.at -= off
	plot.place = first.place


# From where to where there could be tufts around a place on a floor, counted as Tuft.at is.
func _room_around(place: Vector2, nest: NestSim) -> Vector2i:
	var room := Vector2i.ZERO
	for side: int in [-1, 1]:
		var on := place
		for i in range(1, FURTHEST + 1):
			var next := on + Vector2(side * APART, -STEP)
			if nest.terrain.is_solid(nest.terrain.cell_at(next)) or nest.terrain.is_solid(nest.terrain.cell_at(next + Vector2(side * FROM_WALLS, 0.0))):
				break
			next = nest.floor_below(next)
			if absf(next.y - on.y) > STEP or not _is_free(next, nest):
				break
			on = next
			if side < 0:
				room.x = -i
			else:
				room.y = i
	return room


# Whether nothing else is there that needs the floor.
func _is_free(place: Vector2, nest: NestSim) -> bool:
	# For leaf-cutters the first store is only where everybody goes (World).
	if not nest.lives_on_fungus and (nest.stores.any(func(store: NestSim.Store) -> bool: return _is_by(place, store.place, FROM_STORES)) \
			or nest.larders.any(func(larder: NestSim.Store) -> bool: return _is_by(place, larder.place, FROM_LARDERS))):
		return false
	return not _is_by(place, nest.nursery, FROM_BROOD) and (nest.queen == null or nest.queen.home == Vector2.ZERO or not _is_by(place, nest.queen.home, FROM_QUEEN))


static func _is_by(place: Vector2, other: Vector2, reach: float) -> bool:
	return absf(place.x - other.x) < reach and absf(place.y - other.y) < 1.2


# The best place for one, or Vector2.INF: the middle of the free floor that is nearest to the brood. No other garden is in the same chamber.
func find_place(nest: NestSim, least := LEAST_ROOM) -> Vector2:
	var best := Vector2.INF
	var nearest := INF
	if nest.layout == null:
		return best
	for chamber in nest.layout.chambers:
		var ends := Vector2(minf(chamber.from_x, chamber.far_end), maxf(chamber.from_x, chamber.far_end))
		var x := ends.x + 1.0
		while x < ends.y - 0.5:
			var above := Vector2(x, chamber.floor_y - 0.8)
			x += APART
			if nest.terrain.is_solid(nest.terrain.cell_at(above)):
				continue
			var place := nest.floor_below(above)
			if absf(place.y - chamber.floor_y) > 1.0 or not _is_free(place, nest) or nest.terrain.is_wet(nest.terrain.cell_at(place - Vector2(0.0, 0.2))) \
					or nest.plots.any(func(other: Plot) -> bool: return absf(other.place.y - place.y) < 1.5 and absf(other.place.x - place.x) < FURTHEST * APART * 1.6):
				continue
			var room := _room_around(place, nest)
			if room.y - room.x + 1 < least:
				continue
			# Rather in the middle of a floor, and close to the brood.
			var off := place.distance_to(nest.nursery) + absf(room.y + room.x) * APART * 0.5
			if off < nearest:
				nearest = off
				best = place
	return best


func _begin(place: Vector2, nest: NestSim, is_tended: bool) -> Plot:
	var plot := Plot.new()
	plot.place = nest.floor_below(place - Vector2(0.0, 0.3))
	plot.is_tended = is_tended
	plot.lives_for = LIVES_FOR
	nest.plots.append(plot)
	_look_for_room(plot, nest)
	return plot


# The tuft of this number. If there is none yet it begins now, or null if there is no room for it.
func _tuft_at(plot: Plot, number: int, nest: NestSim) -> Tuft:
	var found := plot.at(number)
	if found != null or number < plot.room.x or number > plot.room.y:
		return found
	var tuft := Tuft.new()
	tuft.at = number
	var beside := plot.at(number - signi(number)) if number != 0 else null
	tuft.number = beside.number + signi(number) if beside != null else number
	var on := plot.place
	for i in range(absi(number)):
		on = nest.floor_below(on + Vector2(signf(number) * APART, -STEP))
	tuft.place = on
	var index := 0
	while index < plot.tufts.size() and plot.tufts[index].at < number:
		index += 1
	plot.tufts.insert(index, tuft)
	return tuft


# --- Leaves ---------------------------------------------------------------------------------------------------

# The garden that wants a leaf most, or null: that is the nearest where there is room for one.
func plot_for_leaf(nest: NestSim, place: Vector2) -> Plot:
	var found: Plot = null
	var nearest := INF
	for plot in nest.plots:
		if not plot.is_tended:
			continue
		var off := plot.place.distance_to(place) + (1000.0 if _emptiest(plot).z >= pulp_most else 0.0)
		if off < nearest:
			nearest = off
			found = plot
	return found


# Where the next leaf goes: x is the number of the tuft, and z how much pulp there is already, with what lies there.
func _emptiest(plot: Plot) -> Vector3:
	var best := Vector3(0.0, 0.0, INF)
	# How many leaves lie on each.
	var lie_on: Dictionary[Tuft, int] = {}
	for leaf in plot.leaves:
		lie_on[leaf.tuft] = lie_on.get(leaf.tuft, 0) + 1
	for tuft in plot.tufts:
		if not tuft.is_healthy():
			continue
		var there := tuft.pulp
		for i in range(lie_on.get(tuft, 0)):
			there += 1.0
		if there < best.z:
			best = Vector3(tuft.at, 0.0, there)
	for side: int in [-1, 1]:
		var end := (plot.tufts[-1].at if side > 0 else plot.tufts[0].at) + side if not plot.tufts.is_empty() else 0
		if end >= plot.room.x and end <= plot.room.y and best.z > AT_THE_ENDS and (plot.at(end - side) == null or plot.at(end - side).is_healthy()):
			best = Vector3(end, 0.0, AT_THE_ENDS)
	return best


# A piece of a leaf comes to lie on it: where it is needed most, or on the tuft that is nearest to `here`.
func lay_leaf(snippet: Cutting.Snippet, plot: Plot, nest: NestSim, here := Vector2.INF) -> Leaf:
	var leaf := Leaf.new()
	leaf.snippet = snippet
	if here == Vector2.INF:
		leaf.tuft = _tuft_at(plot, int(_emptiest(plot).x), nest)
	else:
		for tuft in plot.tufts:
			if leaf.tuft == null or tuft.place.distance_to(here) < leaf.tuft.place.distance_to(here):
				leaf.tuft = tuft
	if leaf.tuft == null:
		leaf.tuft = plot.tufts[0]
	leaf.place = leaf.tuft.place
	plot.leaves.append(leaf)
	return leaf


# How much pulp it gives, in pieces.
static func worth(snippet: Cutting.Snippet) -> float:
	return clampf(snippet.reach() / LEAF_LENGTH, WORTH.x, WORTH.y) if snippet != null else 1.0


# A queen who is still alone gives it something of her own body, where there is least. It grows on that as on pulp.
func manure(plot: Plot, amount: float, nest: NestSim) -> void:
	var tuft := _tuft_at(plot, int(_emptiest(plot).x), nest)
	if tuft == null:
		return
	tuft.pulp += amount
	_plant_on(tuft, plot)


# Somebody chews at it. Returns whether nothing is left of it now but pulp.
func chew(leaf: Leaf, plot: Plot, by: float) -> bool:
	leaf.chewed = minf(leaf.chewed + by, 1.0)
	if leaf.chewed < 1.0:
		return false
	plot.leaves.erase(leaf)
	leaf.tuft.pulp += worth(leaf.snippet)
	_plant_on(leaf.tuft, plot)
	return true


# Real ones plant a little of the fungus on fresh pulp.
func _plant_on(tuft: Tuft, plot: Plot) -> void:
	if tuft.fungus >= PLANTED:
		return
	var richest := _richest(plot)
	if richest != null and richest != tuft and richest.fungus > PLANTED * 2.0:
		richest.fungus -= PLANTED
		tuft.fungus += PLANTED


func leaf_near(nest: NestSim, place: Vector2, reach := REACH) -> Leaf:
	var found: Leaf = null
	for plot in nest.plots:
		for leaf in plot.leaves:
			if leaf.place.distance_to(place) <= reach:
				reach = leaf.place.distance_to(place)
				found = leaf
	return found


func plot_of(leaf: Leaf, nest: NestSim) -> Plot:
	for plot in nest.plots:
		if leaf in plot.leaves:
			return plot
	return null


# --- Fungus -----------------------------------------------------------------------------------------------------

# The garden that somebody here gets some of, or null: the nearest that has any to spare.
func plot_with_fungus(nest: NestSim, place: Vector2) -> Plot:
	var found: Plot = null
	var nearest := INF
	for plot in nest.plots:
		if spare_in(plot) > 0 and plot.place.distance_to(place) < nearest:
			nearest = plot.place.distance_to(place)
			found = plot
	return found


# The tuft with the most on it that is not mouldy, or null.
func _richest(plot: Plot) -> Tuft:
	var found: Tuft = null
	for tuft in plot.tufts:
		if tuft.is_healthy() and (found == null or tuft.fungus > found.fungus):
			found = tuft
	return found


func where_to_take(plot: Plot) -> Vector2:
	var richest := _richest(plot)
	return richest.place if richest != null else plot.place


# Somebody takes a piece out of it, from where there is most.
func take_bit(plot: Plot, nest: NestSim) -> void:
	var left := 1.0
	for i in range(plot.tufts.size()):
		var richest := _richest(plot)
		if richest == null or left <= 0.0:
			break
		var bite := minf(left, maxf(richest.fungus - keeps, 0.0))
		if bite <= 0.0:
			break
		richest.fungus -= bite
		left -= bite
	_count(nest)


# So much of a piece goes back, to where there is least.
func put_back(amount: float, nest: NestSim, place := Vector2.INF) -> void:
	var plot: Plot = null
	for one in nest.plots:
		if one.is_tended and (plot == null or (place != Vector2.INF and one.place.distance_to(place) < plot.place.distance_to(place))):
			plot = one
	if plot == null or amount <= 0.0:
		return
	var poorest: Tuft = null
	for tuft in plot.tufts:
		if tuft.is_healthy() and (poorest == null or tuft.fungus < poorest.fungus):
			poorest = tuft
	if poorest != null:
		poorest.fungus = minf(poorest.fungus + amount, tuft_holds)
	_count(nest)


# --- By the player ------------------------------------------------------------------------------------------------

# How many pieces the player has laid down in this chamber where no garden is yet, or -1 where there can be none: it needs a floor with some room, away from any other.
func laid_here(ant: Ant, nest: NestSim) -> int:
	if not is_on or ant.normal.y > -0.7 or not ant.is_on_surface() or ant.is_in_dirt or ant.is_in_water or ant.position.y < Hoarding.BELOW_TOP:
		return -1
	var foot := nest.floor_below(ant.position - Vector2(0.0, 0.3))
	for plot in nest.plots:
		if absf(plot.place.y - foot.y) < 1.2 and absf(plot.place.x - foot.x) <= (FURTHEST + 1) * APART:
			return plot.yours if not plot.is_tended else -1
	var room := _room_around(foot, nest)
	return 0 if room.y - room.x + 1 >= LEAST_ROOM and _is_free(foot, nest) else -1


# The garden that the player's ant is at, or null.
func plot_at(ant: Ant, nest: NestSim) -> Plot:
	for plot in nest.plots:
		if absf(plot.place.y - ant.position.y) > 1.2 or plot.tufts.is_empty():
			continue
		if ant.position.x >= plot.tufts[0].place.x - APART * 1.5 and ant.position.x <= plot.tufts[-1].place.x + APART * 1.5:
			return plot
	return null


# The player lays a piece down: back into the garden that the ant is at, or in another chamber. With `needed` of them that is a garden from then on, and the others go on there. Returns how many it still takes.
func lay_down(ant: Ant, nest: NestSim, needed: int) -> int:
	var plot := plot_at(ant, nest)
	if plot != null and plot.is_tended:
		put_back(1.0, nest, ant.position)
		return 0
	var foot := nest.floor_below(ant.position - Vector2(0.0, 0.3))
	if plot == null:
		for one in nest.plots:
			if not one.is_tended and absf(one.place.y - foot.y) < 1.2 and absf(one.place.x - foot.x) <= (FURTHEST + 1) * APART:
				plot = one
	if plot == null:
		plot = _begin(foot, nest, false)
	var number := clampi(roundi((foot.x - plot.place.x) / APART), plot.room.x, plot.room.y)
	var tuft := _tuft_at(plot, number, nest)
	if tuft.fungus >= tuft_holds * 0.5:
		tuft = _tuft_at(plot, clampi(number + (1 if plot.yours % 2 == 0 else -1), plot.room.x, plot.room.y), nest)
	tuft.fungus = minf(tuft.fungus + 1.0, tuft_holds)
	plot.yours += 1
	plot.lives_for = LIVES_FOR
	if plot.yours >= needed:
		plot.is_tended = true
	_count(nest)
	return maxi(needed - plot.yours, 0)


# The mouldy tuft that the player's ant gets at, or null.
func mouldy_near(nest: NestSim, place: Vector2, reach := REACH) -> Tuft:
	var found: Tuft = null
	for plot in nest.plots:
		for tuft in plot.tufts:
			if not tuft.is_healthy() and tuft.place.distance_to(place) <= reach:
				reach = tuft.place.distance_to(place)
				found = tuft
	return found


# So many strokes of the thumb at it. Returns whether there were any left to do.
func pull(ant: Ant, strokes: int, world: World) -> bool:
	var tuft := mouldy_near(world.nest, ant.position)
	if tuft == null:
		return false
	ant.weeds_for = WEEDS_FOR
	for i in range(strokes):
		world.report(SimEvent.Type.MOULD_PULLED, world.nest.id, tuft.place, ant.id)
		if _loosen(tuft, 1.0 / weed_strokes, world):
			break
	return true


# Whether the thumb means mould with its strokes, and not the ground: there is some in reach, or has just been.
func is_weeding(ant: Ant, nest: NestSim) -> bool:
	return is_on and ant.scene_id == nest.id and not ant.is_abroad and (ant.weeds_for > 0.0 or mouldy_near(nest, ant.position) != null)


# Whether rubbing means a leaf that lies here.
func can_rub(ant: Ant, nest: NestSim) -> bool:
	return is_on and ant.scene_id == nest.id and not ant.is_abroad and ant.carried == Ant.Carried.NOTHING and leaf_near(nest, ant.position) != null


# The thumb rubs over a leaf, and the ant chews at it. It stays where it is meanwhile.
func _rub(ant: Ant, nest: NestSim, world: World, dt: float) -> void:
	ant.chews_for = maxf(ant.chews_for - dt, 0.0)
	ant.weeds_for = maxf(ant.weeds_for - dt, 0.0)
	if ant.tugs_due <= 0 or ant.holders > 0 or ant.carried != Ant.Carried.NOTHING:
		return
	var leaf := leaf_near(nest, ant.position)
	if leaf == null:
		return
	var rubs := ant.tugs_due
	ant.tugs_due = 0
	ant.chews_for = STANDS_FOR
	for i in range(rubs):
		world.report(SimEvent.Type.LEAF_CHEWED, nest.id, leaf.place, ant.id)
		if chew(leaf, plot_of(leaf, nest), 1.0 / chew_rubs):
			break


# --- Mould --------------------------------------------------------------------------------------------------------------

# Some of it has come loose. When all of it has, it lies there until somebody carries it out, and as much of the tuft has gone with it as it was mouldy. Returns whether it is out now.
func _loosen(tuft: Tuft, by: float, world: World) -> bool:
	tuft.loosened += by
	if tuft.loosened < 0.999:
		return false
	var left := 1.0 - tuft.mould
	tuft.fungus *= left
	tuft.pulp *= left
	tuft.mould = 0.0
	tuft.loosened = 0.0
	tuft.keeper_id = NOBODY
	if world.waste().is_on:
		world.waste().add(Waste.Of.MOULD, world.nest, tuft.place)
	world.report(SimEvent.Type.MOULD_GONE, world.nest.id, tuft.place)
	return true


# --- Whoever tends it ------------------------------------------------------------------------------------------------------

func _gives(ant: Ant, job: Job) -> void:
	ant.state = Ant.State.GARDENING
	ant.garden_job = job
	ant.work_left = PATIENCE
	ant.tuft = null
	ant.leaf = null


# Finds somebody for everything that is to be done there.
func _send(world: World, rng: Rng) -> void:
	var nest := world.nest
	var at_it := 0
	for ant in nest.ants:
		at_it += 1 if ant.state == Ant.State.GARDENING and ant.garden_job in [Job.CHEWS, Job.WEEDS, Job.LICKS, Job.PLANTS] and ant.caste != Ant.Caste.GARDENER else 0
	for plot in nest.plots:
		for tuft in plot.tufts:
			if tuft.keeper_id != NOBODY and not _is_kept(nest.find_ant(tuft.keeper_id), tuft, null):
				tuft.keeper_id = NOBODY
		for leaf in plot.leaves:
			if leaf.keeper_id != NOBODY and not _is_kept(nest.find_ant(leaf.keeper_id), null, leaf):
				leaf.keeper_id = NOBODY
	if nest.plots.is_empty() or nest.is_alarmed or world.raids().is_about():
		return
	# Larvae that have nothing any more come first, as long as there is something to give them. Otherwise the only gardener of a young colony did nothing but chew, and beside a full garden nobody grew up.
	var does_brood_wait := to_spare > 0 and not nest.wards.is_empty() and Nursing.lasts_for(nest.wards[0], nest.has_meat) <= 0.0
	for plot in nest.plots:
		if not plot.is_tended:
			continue
		for tuft in plot.tufts:
			if tuft.mould >= (URGENT if does_brood_wait else NOTICED) and tuft.keeper_id == NOBODY:
				at_it += _counts(_call(world, plot, Job.WEEDS, tuft, null, tuft.mould >= URGENT, at_it))
		if does_brood_wait:
			continue
		for leaf in plot.leaves:
			if leaf.keeper_id == NOBODY:
				at_it += _counts(_call(world, plot, Job.CHEWS, null, leaf, leaf.age >= WAITS, at_it))
	if does_brood_wait:
		return
	# Those who have nothing else to do clean it.
	for plot in nest.plots:
		if plot.is_tended and plot.care < 0.6 and not plot.tufts.is_empty():
			at_it += _counts(_call(world, plot, Job.LICKS, plot.tufts[rng.int_between(0, plot.tufts.size() - 1)], null, false, at_it))
	_spread(world)


func _is_kept(ant: Ant, tuft: Tuft, leaf: Leaf) -> bool:
	return ant != null and ant.state == Ant.State.GARDENING and ant.tuft == tuft and ant.leaf == leaf and not ant.is_steered


# Only of workers there are no more than `tenders` at it.
static func _counts(ant: Ant) -> int:
	return 1 if ant != null and ant.caste != Ant.Caste.GARDENER else 0


# Sends the nearest who is free: a gardener if there are any, or else any worker, as long as there are fewer than `tenders` at it. Returns who goes, or null.
func _call(world: World, plot: Plot, job: Job, tuft: Tuft, leaf: Leaf, is_urgent: bool, at_it: int) -> Ant:
	var nest := world.nest
	var way := nest.way_to_place(plot.place, world.movement())
	var is_free := func(ant: Ant) -> bool:
		return ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING and not ant.is_steered and ant.is_on_surface() and ant.busy_left <= 0.0 and ant.roused_left <= 0.0 \
			and (ant.hunger() <= nest.hungry_from or nest.is_out_of_food) and way.distance_from(ant.square, ant.segment_index) < INF
	var found := SpatialIndex.nearest_of(nest.ants, plot.place, INF, func(ant: Ant) -> bool: return ant.caste == Ant.Caste.GARDENER and is_free.call(ant))
	if found == null and at_it < tenders and (is_urgent or world.colony.gardeners == 0):
		found = SpatialIndex.nearest_of(nest.ants, plot.place, INF, func(ant: Ant) -> bool: return ant.caste != Ant.Caste.GARDENER and ant.nurses() and is_free.call(ant))
	if found == null:
		return null
	_gives(found, job)
	found.plot = plot
	found.tuft = tuft
	found.leaf = leaf
	if job == Job.WEEDS:
		tuft.keeper_id = found.id
	elif job == Job.CHEWS:
		leaf.keeper_id = found.id
	return found


# When there is no more room in any of them somebody plants a piece in another chamber, as real ones do.
func _spread(world: World) -> void:
	var nest := world.nest
	if to_spare < 2 or nest.is_winter or nest.plots.any(func(plot: Plot) -> bool: return not plot.is_tended or fullness(plot) < FULL) \
			or nest.ants.any(func(ant: Ant) -> bool: return ant.state == Ant.State.GARDENING and ant.garden_job == Job.PLANTS):
		return
	var place := find_place(nest)
	if place == Vector2.INF:
		return
	var planter := _call(world, plot_with_fungus(nest, place), Job.PLANTS, null, null, true, 0)
	if planter != null:
		planter.fetches_at = place


# One tick of somebody at work there.
func _work(ant: Ant, world: World, dt: float, rng: Rng) -> void:
	var nest := world.nest
	ant.work_left -= dt * world.movement().quickness(ant)
	if ant.garden_job == Job.BRINGS or ant.garden_job == Job.PUTS_BACK:
		_bring(ant, world, dt)
		return
	if ant.work_left <= 0.0 or world.defence().is_unsafe(world) or ant.plot == null or not ant.plot in nest.plots or (ant.tuft != null and not ant.tuft in ant.plot.tufts):
		stop(ant)
		return
	if Brood.is_held_up(ant):
		stop(ant)
		world.brood().clear_way(ant, world)
		return
	match ant.garden_job:
		Job.WEEDS:
			if ant.tuft == null or ant.tuft.is_healthy():
				stop(ant)
			elif _is_there(ant, ant.tuft.place, ant.plot, world, dt):
				var tuft := ant.tuft
				if _loosen(tuft, dt / weed_time, world):
					stop(ant)
					_carry_out(ant, tuft.place, world)
		Job.CHEWS:
			if ant.leaf == null or not ant.leaf in ant.plot.leaves:
				stop(ant)
			elif _is_there(ant, ant.leaf.place, ant.plot, world, dt) and chew(ant.leaf, ant.plot, dt / chew_time):
				stop(ant)
		Job.LICKS:
			if ant.tuft == null:
				stop(ant)
			elif _is_there(ant, ant.tuft.place, ant.plot, world, dt):
				ant.plot.care = 1.0
				ant.busy_left = rng.float_between(LICKS_FOR.x, LICKS_FOR.y)
				stop(ant)
		Job.PLANTS:
			_plant(ant, world, dt)


# She has pulled it out, and takes it to the waste heap herself, if nobody else has to be asked for that.
func _carry_out(ant: Ant, place: Vector2, world: World) -> void:
	var nest := world.nest
	var piece := world.waste().piece_near(nest, place, REACH)
	if piece == null or piece.of != Waste.Of.MOULD or nest.is_winter or not ant.forages() or nest.distance_to(nest.nearest_entrance(ant), ant) == INF:
		return
	world.waste().take(ant, piece, nest)
	ant.state = Ant.State.TIDYING
	ant.work_left = Waste.PATIENCE
	ant.entrance_id = nest.nearest_entrance(ant).id


# On her way to somewhere in a garden. Returns whether she is there.
func _is_there(ant: Ant, place: Vector2, plot: Plot, world: World, dt: float) -> bool:
	if ant.position.distance_to(place) <= REACH and ant.normal.y < -0.7:
		return true
	return world.brood().go_to(ant, place, world, dt, plot.place)


# With a piece of a leaf, or of the fungus, to the garden.
func _bring(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var is_leaf := ant.carried == Ant.Carried.SNIPPET
	if not is_leaf and ant.carried != Ant.Carried.FUNGUS:
		stop(ant)
		return
	if ant.plot == null or not ant.plot in nest.plots or not ant.plot.is_tended:
		ant.plot = plot_for_leaf(nest, ant.position)
	if ant.plot == null or (ant.is_on_surface() and nest.way_to_place(ant.plot.place, world.movement()).distance_from(ant.square, ant.segment_index) == INF):
		# There is none, or no way to it. It crumbles. What she has drunk she can give to the others all the same.
		ant.carried = Ant.Carried.NOTHING
		ant.snippet = null
		if ant.has_drunk:
			world.foods().come_home(ant, world.colony)
		stop(ant)
		return
	var goal := _emptiest(ant.plot)
	var tuft := ant.plot.at(int(goal.x))
	var before := ant.position
	var there := _is_there(ant, tuft.place if tuft != null else ant.plot.place + Vector2((goal.x - signf(goal.x)) * APART, 0.0), ant.plot, world, dt)
	if is_leaf:
		world.foraging().lay_trail(ant, nest, NestSim.nose_of(ant), ant.position.distance_to(before))
	# If there is loose dirt between, she lays it down where she is.
	var is_held_up := Brood.is_held_up(ant)
	if not there and not is_held_up:
		return
	ant.held_for = 0.0
	if is_leaf:
		lay_leaf(ant.snippet, ant.plot, nest, ant.position if is_held_up else Vector2.INF)
		world.report(SimEvent.Type.LEAF_LAID, nest.id, ant.position, ant.id)
	else:
		put_back(1.0, nest, ant.position)
		world.report(SimEvent.Type.FUNGUS_LAID, nest.id, ant.position, ant.id)
	ant.carried = Ant.Carried.NOTHING
	ant.snippet = null
	ant.plot = null
	if ant.has_drunk:
		world.foods().come_home(ant, world.colony)
	ant.busy_left = LAYS_DOWN_FOR
	ant.stride_left = 0.0
	ant.state = Ant.State.IDLE
	if is_leaf and ant.forages() and not nest.is_winter and _goes_out_again(ant, nest):
		ant.state = Ant.State.FORAGING  # Where that came from there is more.
		ant.is_scouting = false
		ant.entrance_id = nest.nearest_entrance(ant).id


# In the dark only some go straight out again, by their numbers.
static func _goes_out_again(ant: Ant, nest: NestSim) -> bool:
	return nest.outings >= 1.0 or fposmod(ant.id * 0.618, 1.0) < nest.outings


# With a piece of the fungus to a chamber that has none.
func _plant(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.carried != Ant.Carried.FUNGUS:
		if spare_in(ant.plot) < 1:
			stop(ant)
		elif _is_there(ant, where_to_take(ant.plot), ant.plot, world, dt):
			take_bit(ant.plot, nest)
			ant.carried = Ant.Carried.FUNGUS
			ant.work_left = PATIENCE
			world.report(SimEvent.Type.FUNGUS_TAKEN, nest.id, ant.position, ant.id)
		return
	if ant.is_on_surface() and nest.way_to_place(ant.fetches_at, world.movement()).distance_from(ant.square, ant.segment_index) == INF:
		stop(ant)
		return
	if ant.position.distance_to(ant.fetches_at) > REACH and not world.brood().go_to(ant, ant.fetches_at, world, dt):
		return
	ant.carried = Ant.Carried.NOTHING
	var plot := _begin(ant.fetches_at, nest, true)
	_tuft_at(plot, 0, nest).fungus = 1.0
	_count(nest)
	world.report(SimEvent.Type.GARDEN_BEGUN, nest.id, plot.place, ant.id)
	ant.busy_left = LAYS_DOWN_FOR
	stop(ant)


# She leaves off. What she still has in her jaws she takes back first.
func stop(ant: Ant) -> void:
	if ant.tuft != null and ant.tuft.keeper_id == ant.id:
		ant.tuft.keeper_id = NOBODY
	if ant.leaf != null and ant.leaf.keeper_id == ant.id:
		ant.leaf.keeper_id = NOBODY
	ant.tuft = null
	ant.leaf = null
	ant.plot = null
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
