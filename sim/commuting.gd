# sim/commuting.gd
# Ants that go from one nest of the colony to another (DESIGN.md §8.12). A colony with several nests is one colony: as in real ants with more than one nest workers go to and fro, and with them
# the brood and the food, so that no nest has too much while another lacks it. Nobody has to begin that. It is worked out every few seconds who has more than its share of anything, and then a worker
# takes some of that along and lives in the other nest from then on. Those that have come one too many go back, and rather not with empty jaws.
#
# How many workers a nest is to have goes by how much room there is in it, but a small one gets more than its share of that: they dig, and then it gets still more. And how much of the brood goes by how many workers there are to look after it: rather the older ones,
# because in carpenter ants that is what lies in the nests without a queen (https://extension.psu.edu/carpenter-ants).
class_name Commuting
extends RefCounted

# What an ant takes along: nothing but itself, a crumb, a piece of meat, one of the brood, or a piece of fungus.
enum Cargo { NOTHING, CRUMB, MEAT, LARVA, FUNGUS }
const FOOD: Array[Cargo] = [Cargo.CRUMB, Cargo.MEAT]

# The keys this class reads from the "nests" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["looks_every", "ants_per_mover"]
const ZERO_OR_MORE: Array[String] = ["least_workers", "differs_by"]
# A nest that has only just been begun counts as if it had room for at least so many ants.
const LEAST_ROOM := 4.0
# However small a nest is, it gets this share of all workers as long as there are only a few.
const AT_LEAST := 0.3
# So many crumbs for each ant, and pieces of meat for each of its brood, a nest keeps for itself in any case, and never fewer than the second number.
const KEEPS_CRUMBS := Vector2(1.0, 2.0)
const KEEPS_PIECES := Vector2(1.0, 1.0)
# An ant that does not get to what it wants to take along within this time goes without, in seconds. And it does nothing but this for no longer than that in all.
const PATIENCE := 40.0
const GIVES_UP_AFTER := 240.0
# So close to a larva or a store it takes something up, in tiles.
const TAKES_FROM := 0.7


# How a nest stands: what it has, counted with everything that is on its way there, and without what is about to leave.
class Stand:
	var world: World
	var ants := 0
	var workers := 0
	var larvae := 0
	var crumbs := 0
	var pieces := 0
	var bits := 0
	# How many workers and how many of the brood it is to have.
	var wanted := 0.0
	var brood_wanted := 0.0
	var has_garden := false


var is_on := false
var looks_every := 1.0
var ants_per_mover := 1.0
var least_workers := 0.0
var differs_by := 1.0
# How many have gone over so far, and what they had with them, by Cargo.
var moved := PackedInt32Array([0, 0, 0, 0, 0])

var _until_look := 0.0


static func is_tuning_valid(nests_tuning: Dictionary) -> bool:
	return nests_tuning.is_empty() or TuningCheck.passes("Commuting", nests_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(nests_tuning: Dictionary) -> void:
	is_on = not nests_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(nests_tuning[key]))


# One tick of `dt` seconds. `nests` are all of the colony in which somebody lives.
func update(nests: Array[World], dt: float) -> void:
	if nests.size() < 2:
		return
	_until_look -= dt
	if is_on and _until_look <= 0.0:
		_until_look = looks_every
		_look(nests)


# One tick of those of this nest that are on their way. That is a part of its own tick, so that it goes by the same steps.
func go_on(world: World, dt: float) -> void:
	for scene in world.scenes:
		# A copy, because some go out.
		for ant: Ant in scene.ants.duplicate():
			if ant.state != Ant.State.COMMUTING:
				if ant.bound_for != null:
					ant.bound_for = null  # It has something more urgent to do.
					if ant.larva != null and ant.carried != Ant.Carried.LARVA and ant.state != Ant.State.CARRYING_BROOD:
						world.brood().let_go(ant)
				continue
			if ant.is_steered or ant.bound_for == null:
				_give_up(ant, world)
				continue
			ant.work_left -= dt
			ant.commutes_for += dt
			if ant.commutes_for > GIVES_UP_AFTER or ant.bound_for.nest.entrances.all(func(hole: Entrance) -> bool: return hole.is_fallen_in):
				_give_up(ant, world)
			elif scene == world.nest:
				_set_out(ant, world, dt)
			else:
				Leading.walk_to(ant, ant.bound_for.surface.nearest_entrance(ant.position).place, 0.0, 1.0, world, dt)


# It goes about the business of its own nest again.
func _give_up(ant: Ant, world: World) -> void:
	ant.bound_for = null
	ant.fetches = Cargo.NOTHING
	if ant.larva != null and ant.carried != Ant.Carried.LARVA:
		world.brood().let_go(ant)
	if ant.state == Ant.State.COMMUTING:
		world.foraging().take_over(ant)
		if ant.scene_id == world.surface.id:
			ant.state = Ant.State.CARRYING_BROOD if ant.carried == Ant.Carried.LARVA else Ant.State.RETURNING


# In its own nest: to what it is to take along, if anything, and then out.
func _set_out(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.fetches != Cargo.NOTHING and ant.carried == Ant.Carried.NOTHING:
		if ant.work_left <= 0.0:
			ant.fetches = Cargo.NOTHING
		else:
			_fetch(ant, world, dt)
			return
	if ant.is_on_surface() and nest.is_cut_off(ant):
		_give_up(ant, world)  # Loose dirt is in the way, or earth, and that has to be cleared first.
		return
	var entrance := nest.nearest_entrance(ant)
	ant.entrance_id = entrance.id
	if world.movement().follow(ant, nest.terrain, entrance.way, dt) and nest.entrance_at(ant) != null:
		ant.entrance_id = nest.entrance_at(ant).id
		world.go_out(ant)


func _fetch(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	match ant.fetches:
		Cargo.CRUMB:
			var store: NestSim.Store = null
			for one in nest.stores:
				if world.colony.is_a_crumb(one.food) and (store == null or one.food > store.food):
					store = one
			if store == null:
				ant.fetches = Cargo.NOTHING
			elif world.movement().follow(ant, nest.terrain, nest.way_to_place(store.place, world.movement()), dt) or nest.is_at_store(ant, store):
				ant.load_kind = world.colony.take_crumb(store)
				ant.carried = Ant.Carried.FOOD
				world.report(SimEvent.Type.FOOD_TAKEN, nest.id, NestSim.nose_of(ant), ant.id)
		Cargo.MEAT:
			var larder := world.foods().larder_with_meat(nest)
			if larder == null:
				ant.fetches = Cargo.NOTHING
			elif world.movement().follow(ant, nest.terrain, nest.way_to_place(larder.place, world.movement()), dt) or ant.position.distance_to(nest.floor_below(larder.place)) <= TAKES_FROM:
				world.foods().take_piece(larder, ant, world)
				ant.carried = Ant.Carried.MEAT
		Cargo.LARVA:
			if ant.larva != null and (ant.larva.is_carried or ant.larva.carrier_id != ant.id or not ant.larva in world.colony.larvae):
				world.brood().let_go(ant)  # It is an ant by now, or somebody else has it.
			if ant.larva == null:
				var larva := _larva_for(world)
				if larva == null:
					ant.fetches = Cargo.NOTHING
					return
				ant.larva = larva
				larva.carrier_id = ant.id
			if ant.position.distance_to(ant.larva.place) <= TAKES_FROM:
				world.brood().take(ant, ant.larva)
			elif world.movement().follow(ant, nest.terrain, nest.way_to_place(ant.larva.place, world.movement()), dt):
				world.brood().take(ant, ant.larva)
		Cargo.FUNGUS:
			var plot := world.garden().plot_with_bit(nest)
			if plot == null:
				ant.fetches = Cargo.NOTHING
			elif world.movement().follow(ant, nest.terrain, nest.way_to_place(plot.place, world.movement()), dt) or world.garden().plot_at(ant, nest) == plot:
				world.garden().take_bit(plot, nest)
				ant.carried = Ant.Carried.FUNGUS
				world.report(SimEvent.Type.FUNGUS_TAKEN, nest.id, NestSim.nose_of(ant), ant.id)


# One of the brood that nobody has anything to do with: the one that will be an ant the soonest.
static func _larva_for(world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in world.colony.larvae:
		if larva.is_at_home() and larva.carrier_id < 0 and larva.nurse_id < 0 and not larva.is_first and not larva.is_royal and larva.pieces == 0 and larva.yours_for <= 0.0 and not larva.afloat \
				and (found == null or larva.growth > found.growth):
			found = larva
	return found


# --- Who has too much of what ----------------------------------------------------------------------

func _look(nests: Array[World]) -> void:
	var stands: Array[Stand] = []
	var movers := 0
	var ants := 0
	for world in nests:
		var stand := _count(world)
		stands.append(stand)
		ants += stand.ants
		movers += _under_way(world)
	if movers >= maxi(ceili(ants / ants_per_mover), 1) or not nests.all(_is_quiet):
		return
	_say_what_each_is_to_have(stands, nests)
	var best := 0.0
	var from: Stand = null
	var to: Stand = null
	var what := Cargo.NOTHING
	for one in stands:
		for other in stands:
			if one == other:
				continue
			for cargo: Cargo in Cargo.values():
				# Food goes even from a nest with hardly anybody in it. Whoever has brought it goes back, or somebody else does.
				if one.workers <= (1.0 if cargo in FOOD else least_workers):
					continue
				var worth := _worth(one, other, cargo)
				if worth > best:
					best = worth
					from = one
					to = other
					what = cargo
	if from != null and best >= 1.0:
		_send(from.world, to.world, what)


# Nobody goes while there is danger, in the rain, at night or in winter.
static func _is_quiet(world: World) -> bool:
	return not world.nest.is_alarmed and not world.raids().is_about() and not world.nest.is_winter and world.nest.outings > 0.5


static func _under_way(world: World) -> int:
	var count := 0
	for scene in world.scenes:
		for ant in scene.ants:
			count += 1 if ant.state == Ant.State.COMMUTING else 0
	return count


# What a nest has. Whoever is on the way to another one is counted there already, with what it is to bring.
func _count(world: World) -> Stand:
	var stand := Stand.new()
	stand.world = world
	stand.ants = world.living_ants().size()
	stand.larvae = world.colony.larvae.size()
	stand.crumbs = world.colony.crumbs_stored() if not world.nest.lives_on_fungus else 0
	stand.pieces = world.colony.pieces_stored() if not world.nest.lives_on_fungus else 0
	stand.has_garden = not world.nest.plots.is_empty()
	stand.bits = world.garden().to_spare if world.garden().is_on else 0
	for scene in world.scenes:
		for ant in scene.ants:
			if ant.caste == Ant.Caste.WORKER and ant.state != Ant.State.COMMUTING:
				stand.workers += 1
	return stand


func _say_what_each_is_to_have(stands: Array[Stand], nests: Array[World]) -> void:
	var by_nest := {}
	for stand in stands:
		by_nest[stand.world] = stand
	for world in nests:
		for scene in world.scenes:
			for ant in scene.ants:
				var goal: Stand = by_nest.get(ant.bound_for) if ant.state == Ant.State.COMMUTING else null
				if goal == null:
					continue
				goal.workers += 1
				goal.ants += 1
				(by_nest[world] as Stand).ants -= 1
				var comes := Cargo.LARVA if ant.carried == Ant.Carried.LARVA else Cargo.CRUMB if ant.carried == Ant.Carried.FOOD else Cargo.MEAT if ant.carried == Ant.Carried.MEAT \
					else Cargo.FUNGUS if ant.carried == Ant.Carried.FUNGUS else ant.fetches as Cargo
				goal.larvae += 1 if comes == Cargo.LARVA else 0
				goal.crumbs += 1 if comes == Cargo.CRUMB else 0
				goal.pieces += 1 if comes == Cargo.MEAT else 0
				goal.has_garden = goal.has_garden or comes == Cargo.FUNGUS
				if ant.carried == Ant.Carried.NOTHING and comes == Cargo.LARVA or ant.carried == Ant.Carried.LARVA:
					(by_nest[world] as Stand).larvae -= 1
	var workers := 0
	var larvae := 0
	var room := 0.0
	for stand in stands:
		workers += stand.workers
		larvae += stand.larvae
		room += _weight(stand)
	for stand in stands:
		var share := _weight(stand) / room
		stand.wanted = maxf(workers * share, minf(least_workers + 1.0, workers * AT_LEAST))
		stand.brood_wanted = larvae * stand.workers / maxf(workers, 1.0)


# With nine times as much room a nest gets three times as many workers.
static func _weight(stand: Stand) -> float:
	return sqrt(maxf(stand.world.room(), LEAST_ROOM))


# How much good it does if a worker goes from the one to the other with this, in ants, or 0 if it does none.
func _worth(from: Stand, to: Stand, cargo: Cargo) -> float:
	# How many workers too many there are, and how many are missing there.
	var spare := minf(from.workers - from.wanted, to.wanted - to.workers)
	var worth := 0.0
	match cargo:
		Cargo.NOTHING:
			return spare if spare >= differs_by else 0.0
		Cargo.LARVA:
			worth = minf(from.larvae - from.brood_wanted, to.brood_wanted - to.larvae)
			if worth < 1.0 or _larva_for(from.world) == null:
				return 0.0
		Cargo.CRUMB:
			if from.crumbs <= maxf(from.ants * KEEPS_CRUMBS.x, KEEPS_CRUMBS.y) or to.world.nest.lives_on_fungus:
				return 0.0
			var has := from.crumbs / maxf(from.ants, 1.0)
			var lacks := to.crumbs / maxf(to.ants, 1.0)
			if has < lacks * 1.6 + 0.5:
				return 0.0
			worth = minf(has - lacks, 3.0)
		Cargo.MEAT:
			if from.pieces <= maxf(from.larvae * KEEPS_PIECES.x, KEEPS_PIECES.y) or to.world.nest.lives_on_fungus:
				return 0.0
			var has := from.pieces / (from.larvae + 1.0)
			var lacks := to.pieces / (to.larvae + 1.0)
			if has < lacks * 1.6 + 0.5:
				return 0.0
			worth = minf(has - lacks, 3.0)
		Cargo.FUNGUS:
			if from.bits < 1 or to.has_garden or not to.world.garden().is_on or to.world.garden().find_place(to.world.nest, 2) == Vector2.INF:
				return 0.0
			worth = 3.0
	# It stays there. So it is worth more if it is needed there, and less if it is needed here.
	return maxf(worth + clampf(spare, -2.0, 2.0) * 0.5, 0.0)


func _send(from: World, to: World, cargo: Cargo) -> void:
	var entrance := from.nest.entrances[0]
	var ant := SpatialIndex.nearest_of(from.nest.ants, Vector2(entrance.x, 0.0), INF, func(one: Ant) -> bool:
		return one.caste == Ant.Caste.WORKER and one.state == Ant.State.IDLE and one.carried == Ant.Carried.NOTHING and not one.is_steered and one.larva == null and one.hunger() < 0.5)
	if ant != null:
		send_to(ant, to, cargo)


# From now on this ant is on its way there, with that.
func send_to(ant: Ant, to: World, cargo := Cargo.NOTHING) -> void:
	ant.state = Ant.State.COMMUTING
	ant.rest_left = 0.0
	ant.bound_for = to
	ant.fetches = cargo
	ant.work_left = PATIENCE
	ant.commutes_for = 0.0


# --- There -------------------------------------------------------------------------------------------

# An ant has just come into `to` that has lived in another nest until now (Kin). It goes on there with what it has brought.
func settle_in(ant: Ant, to: World) -> void:
	var cargo := Cargo.NOTHING
	match ant.carried:
		Ant.Carried.FOOD:
			cargo = Cargo.CRUMB
		Ant.Carried.MEAT:
			cargo = Cargo.MEAT
		Ant.Carried.LARVA:
			cargo = Cargo.LARVA
		Ant.Carried.FUNGUS:
			cargo = Cargo.FUNGUS
	moved[cargo] += 1
	ant.bound_for = null
	ant.fetches = Cargo.NOTHING
	if ant.is_steered:
		return
	to.foraging().take_over(ant)
	ant.scene_id = to.nest.id
	if cargo == Cargo.NOTHING:
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
	elif cargo == Cargo.FUNGUS and to.nest.plots.is_empty():
		_begin_garden(ant, to)


# The first piece of fungus that comes into a nest is laid down where there is room for a garden.
func _begin_garden(ant: Ant, to: World) -> void:
	var place := to.garden().find_place(to.nest, 2)
	if place == Vector2.INF:
		return  # There is none any more. She keeps it in her jaws and eats it (Garden).
	ant.carried = Ant.Carried.NOTHING
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
	to.garden().add_plot(place, to.nest)
	to.report(SimEvent.Type.GARDEN_BEGUN, to.nest.id, place, ant.id)
