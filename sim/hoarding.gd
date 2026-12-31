# sim/hoarding.gd
# Which store the ants bring their food to (DESIGN.md §8.1). Real ants have no plan of their nest: they lay a thing down where more of the same lies, and seeds are
# kept in dry chambers. So the largest heap draws all that comes in, and one near the top counts for more. Where the player has laid three crumbs, that one it is. The
# other heaps are carried over there, crumb by crumb.
#
# Meat lies beside the brood (Foods). Since v0.14 the player can choose another place for that as well, in the same way.
class_name Hoarding
extends RefCounted

# The keys this class reads from the "hoarding" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["tips_from"]
const ZERO_OR_MORE: Array[String] = ["likes_top", "movers"]
# How often it is looked where everything goes, in seconds.
const LOOKS_EVERY := 1.0
# The store that they bring it to already counts for so much more, so that they do not go to and fro between two that are as good.
const STAYS := 1.15
# An ant that is to carry a crumb over gives up after so many seconds, if it cannot get there. And only those go that are less hungry than this.
const PATIENCE := 60.0
const NOT_HUNGRY := 0.4
# A store that they begin by themselves lies so far below the top at least, in tiles, because rain gets in there.
const BELOW_TOP := 2.0
# So long nobody carries away what the player has laid in another store, in seconds. If it has not got enough by then, it does not count any more.
const LEFT_ALONE_FOR := 150.0

# How many crumbs the player has to lay in a chamber before the others bring theirs there.
var tips_from := 1.0
# How many crumbs it is worth that a store lies right at the top, and not at the bottom of the nest. And how many ants carry crumbs over at a time.
var likes_top := 0.0
var movers := 0.0
var is_on := false

var _until_look := 0.0


# Reads and checks the "hoarding" tuning section. Without one everybody goes to the store that is nearest. Returns null after push_error if anything is missing or out
# of range.
static func from_dict(hoarding_tuning: Dictionary) -> Hoarding:
	if not is_tuning_valid(hoarding_tuning):
		return null
	var hoarding := Hoarding.new()
	hoarding.retune(hoarding_tuning)
	return hoarding


static func is_tuning_valid(hoarding_tuning: Dictionary) -> bool:
	return hoarding_tuning.is_empty() or TuningCheck.passes("Hoarding", hoarding_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. {} switches it off.
func retune(hoarding_tuning: Dictionary) -> void:
	is_on = not hoarding_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(hoarding_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	if not is_on:
		return
	for store: NestSim.Store in world.nest.stores + world.nest.larders:
		if store.left_alone > 0.0:
			store.left_alone -= dt
			store.yours = store.yours if store.left_alone > 0.0 else 0
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		_choose(world)
		_choose_larder(world)
		_send(world)
	for ant in world.nest.ants:
		if ant.state == Ant.State.MOVING_STORE and not ant.is_steered:
			_go_on(ant, world, dt)


# The player's ant has laid a crumb down in a store. If it is one too many for the balance, that store draws all the others from now on.
func lay_yours(store: NestSim.Store, world: World) -> void:
	if not is_on or store == world.nest.main_store:
		return
	store.yours += 1
	store.left_alone = LEFT_ALONE_FOR
	if store.yours < tips_from:
		return
	for other in world.nest.stores:
		other.yours = 0
		other.left_alone = 0.0
	world.nest.chosen_store = store
	_choose(world)


# How many of the player's crumbs it still takes until this store draws the others, or 0 if it does already.
func still_to_come(store: NestSim.Store, nest: NestSim) -> int:
	return maxi(int(tips_from) - store.yours, 0) if is_on and store != nest.main_store and nest.stores.size() > 1 else 0


# The same with a piece of meat in a larder. The one beside the brood is chosen like any other, and from then on it goes along with the brood again.
func lay_your_meat(larder: NestSim.Store, world: World) -> void:
	var nest := world.nest
	if not is_on or larder == world.foods().larder_of(nest):
		return
	larder.yours += 1
	larder.left_alone = LEFT_ALONE_FOR
	if larder.yours < tips_from:
		return
	for other in nest.larders:
		other.yours = 0
		other.left_alone = 0.0
	nest.main_larder = null
	nest.chosen_larder = larder if larder != world.foods().larder_by_brood(nest) else null
	_choose_larder(world)


# How many of the player's pieces it still takes until this larder draws the others, or 0 if it does already.
func meat_still_to_come(larder: NestSim.Store, world: World) -> int:
	return maxi(int(tips_from) - larder.yours, 0) if is_on and larder != world.foods().larder_of(world.nest) else 0


# Whether meat can be kept where the player has chosen. While it cannot, it lies beside the brood.
func _choose_larder(world: World) -> void:
	var nest := world.nest
	nest.main_larder = nest.chosen_larder if nest.chosen_larder != null and _is_fit(nest.chosen_larder, nest) else null


# Which one they bring everything to.
func _choose(world: World) -> void:
	var nest := world.nest
	if nest.stores.size() < 2 and (nest.stores.is_empty() or _is_fit(nest.stores[0], nest)):
		_go_for(null, world)
		return
	var best: NestSim.Store = null
	var most := -INF
	var deepest := maxf(nest.nursery.y, 1.0)
	for store in nest.stores:
		if not _is_fit(store, nest):
			continue
		var pull := world.colony.crumbs_in(store.food) + likes_top * clampf(1.0 - store.place.y / deepest, 0.0, 1.0)
		pull *= STAYS if store == nest.main_store else 1.0
		if store == nest.chosen_store:
			pull = INF
		if pull > most:
			most = pull
			best = store
	if best == null:
		# If there is only dirt in the way they have to clear that, and not begin anew: whoever is cut off from the food is the first to do so (Hauling).
		if not nest.stores.all(func(store: NestSim.Store) -> bool: return _is_flooded(store, nest)):
			return
		best = _begin_one(world)
	if best != null:
		_go_for(best, world)


func _go_for(store: NestSim.Store, world: World) -> void:
	if store == world.nest.main_store:
		return
	world.nest.main_store = store
	world.nest.way_in = world.nest.way_to_store(world.movement())


# Whether food can be kept there now: nobody stands in the water, and there is a way there from outside.
func _is_fit(store: NestSim.Store, nest: NestSim) -> bool:
	var foot := nest.floor_below(store.place)
	if _is_flooded(store, nest):
		return false
	var there := Surface.nearest(nest.terrain, foot)
	return not there.is_empty() and nest.entrances.any(func(entrance: Entrance) -> bool:
		return entrance.way != null and entrance.way.distance_from(there["square"], there["index"]) < INF)


func _is_flooded(store: NestSim.Store, nest: NestSim) -> bool:
	return nest.terrain.is_under_water(nest.floor_below(store.place))


# There is no store left that is dry. So they begin one in the highest chamber that is, away from the brood.
func _begin_one(world: World) -> NestSim.Store:
	var nest := world.nest
	if nest.layout == null or nest.is_winter or nest.stores.size() >= Handling.MOST_STORES:
		return null
	var best := Vector2.INF
	for chamber in nest.layout.chambers:
		var middle := chamber.middle()
		if chamber.floor_y < BELOW_TOP or middle.y >= best.y or nest.terrain.is_solid(nest.terrain.cell_at(middle)) or middle.distance_to(nest.nursery) < Handling.FROM_BROOD:
			continue
		if nest.floor_ends(nest.floor_below(middle)).y - nest.floor_ends(nest.floor_below(middle)).x < Handling.STORE_FLOOR or not _is_fit(NestSim.Store.new(middle), nest) \
				or nest.stores.any(func(other: NestSim.Store) -> bool: return other.place.distance_to(middle) < Handling.STORES_APART / 2.0):
			continue
		best = middle
	if best == Vector2.INF:
		return null
	var store := NestSim.Store.new(best)
	nest.stores.append(store)
	return store


# --- Carrying the others over -----------------------------------------------------------------------

func _send(world: World) -> void:
	var nest := world.nest
	if (nest.main_store == null and nest.main_larder == null) or nest.is_alarmed or nest.is_winter or world.raids().is_about():
		return
	var there := nest.ants.filter(func(one: Ant) -> bool: return one.state == Ant.State.MOVING_STORE or one.moves_store).size()
	var from := _next_to_empty(world, nest.main_store.place if nest.main_store != null else nest.main_larder.place)
	if there >= movers or from == null:
		return
	var ant := SpatialIndex.nearest_of(nest.ants, from.place, INF, func(one: Ant) -> bool:
		return one.state == Ant.State.IDLE and one.caste == Ant.Caste.WORKER and not one.is_steered and one.carried == Ant.Carried.NOTHING and one.hunger() < NOT_HUNGRY \
			and one.is_on_surface() and nest.way_in.distance_from(one.square, one.segment_index) < INF)
	if ant != null:
		ant.state = Ant.State.MOVING_STORE
		ant.work_left = PATIENCE


# The nearest store with a crumb in it that is not the one where everything goes, or the nearest larder like that, or null.
func _next_to_empty(world: World, place: Vector2) -> NestSim.Store:
	var nest := world.nest
	var nearest: NestSim.Store = null
	var others: Array[NestSim.Store] = []
	if nest.main_store != null:
		others.append_array(nest.stores)
	if nest.main_larder != null:
		others.append_array(nest.larders)
	for store in others:
		if store != nest.main_store and store != nest.main_larder and store.left_alone <= 0.0 and world.colony.is_a_crumb(store.food) and _is_fit(store, nest) \
				and (nearest == null or store.place.distance_to(place) < nearest.place.distance_to(place)):
			nearest = store
	return nearest


# One that is on its way to a heap that gets smaller. With the crumb it goes home like any other.
func _go_on(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	ant.work_left -= dt
	var from := _next_to_empty(world, ant.position)
	if from == null or ant.work_left <= 0.0 or nest.is_alarmed or ant.carried != Ant.Carried.NOTHING:
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	if not nest.is_at_store(ant, from) and not world.brood().go_to(ant, nest.floor_below(from.place), world, dt):
		return
	if not world.colony.is_a_crumb(from.food):
		return
	if from in nest.larders:
		world.foods().take_piece(from, ant, world)
		ant.carried = Ant.Carried.MEAT
		ant.state = Ant.State.BRINGING_MEAT
		ant.moves_store = true
		return
	ant.load_kind = world.colony.take_crumb(from)
	ant.carried = Ant.Carried.FOOD
	ant.state = Ant.State.RETURNING
	ant.moves_store = true
	world.report(SimEvent.Type.FOOD_TAKEN, nest.id, from.place, ant.id)
