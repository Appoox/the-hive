# sim/nursing.gd
# Workers that feed the larvae (DESIGN.md §8.2). A larva cannot get at the food in the stores by
# itself: a nurse fetches a crumb and gives it to all of them that lie close together. What each
# gets lasts it for a while, and after that it goes hungry and does not grow. Eggs and pupae need
# nothing.
#
# In real colonies it is the young workers that nurse and the old ones that go out. So the older
# ones only do it here when a larva has gone without already.
class_name Nursing
extends RefCounted

# How often it is looked which larvae need feeding, in seconds.
const LOOK_INTERVAL := 0.5
# A larva is due when what it has been given last is down to this share.
const DUE_FROM := 0.4
# A crumb goes round so many larvae, those within this many tiles of the first.
const PER_CRUMB := 4
const FEEDS_WITHIN := 1.8
# A nurse gives up after so many seconds.
const PATIENCE := 45.0
# Whoever has lived through this share of its life is an older one.
const YOUNG_UNTIL := 0.45
# She gives the queen the crumb from so close to her mouth, and stands so far in front of it, in
# tiles.
const HANDS_OVER_WITHIN := 0.95
# From a floor that is no more than this lower than the queen's she reaches up to her, in tiles: between the nursery and a garden there is a step (NestPlan).
const REACHES_UP := 0.7
const STANDS_BEFORE := 0.5
# How long a nurse stands there while she hands something over, in seconds.
const HANDS_OVER_FOR := 0.7

var _until_look := 0.0


# DESIGN.md §3.3 step 6, for the ants that feed larvae, in id order.
func update(world: World, dt: float) -> void:
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOK_INTERVAL
		_look(world)
	for ant in world.nest.ants:
		if ant.state == Ant.State.NURSING and not ant.is_steered:
			_nurse(ant, world, dt)


# Finds the larvae that are due and that nobody is on her way to, the hungriest first. And whether
# somebody is on her way to the queen.
func _look(world: World) -> void:
	var colony := world.colony
	var wards: Array[Colony.Larva] = []
	world.nest.wards = wards
	if world.nest.queen_nurse_id >= 0:
		var hers := world.nest.find_ant(world.nest.queen_nurse_id)
		if hers == null or hers.state != Ant.State.NURSING or not hers.serves_queen:
			world.nest.queen_nurse_id = -1
	if not colony.needs_nurses() or world.defence().is_unsafe(world):
		return
	for larva in colony.larvae:
		if larva.nurse_id >= 0:
			var nurse := world.nest.find_ant(larva.nurse_id)
			if nurse != null and nurse.state == Ant.State.NURSING:
				continue
			larva.nurse_id = -1
		if colony.is_due(larva, DUE_FROM) and larva.shut_off_for <= 0.0:
			wards.append(larva)
	var has_meat := world.nest.has_meat
	wards.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		var of_a := lasts_for(a, has_meat)
		var of_b := lasts_for(b, has_meat)
		return of_a < of_b or (of_a == of_b and a.id < b.id))


# How much longer a larva has what it needs, in seconds. If there is meat that is what it needs to grow.
static func lasts_for(larva: Colony.Larva, has_meat: bool) -> float:
	return minf(larva.fed_for, larva.grows_for) if has_meat else larva.fed_for


# Whether an idle worker goes to feed the queen, or a larva.
static func takes_up(ant: Ant, nest: NestSim) -> bool:
	if nest.is_queen_due and nest.queen_nurse_id < 0 and ant.nurses() and ant.carried == Ant.Carried.NOTHING \
			and ant.is_on_surface() and not (nest.is_out_of_food and not nest.has_meat):
		_goes_to_queen(ant, nest)
		return true
	if nest.wards.is_empty() or not ant.nurses() or ant.carried != Ant.Carried.NOTHING or not ant.is_on_surface():
		return false
	# And among leaf-cutters it is the tiny ones.
	if (ant.age_share() > YOUNG_UNTIL or (nest.has_gardeners and ant.caste != Ant.Caste.GARDENER)) and lasts_for(nest.wards[0], nest.has_meat) > 0.0:
		return false
	if nest.crumb_size > 0.0 and nest.crumbs_to_spare <= 0 and ant.crop < Eating.LEAST and not nest.has_meat:
		return false  # She has nothing to give them, and had better look for food.
	if nest.way_to_brood.distance_from(ant.square, ant.segment_index) == INF:
		return false  # She cannot get there. Something else has to be done first.
	_goes_to_wards(ant, nest.wards.duplicate(), nest)
	return true


# She goes to the first of these larvae. The others close to that one are hers too.
static func _goes_to_wards(ant: Ant, wards: Array[Colony.Larva], nest: NestSim) -> void:
	var first := wards[0]
	var hers := 0
	for larva in wards:
		if hers < PER_CRUMB and larva.place.distance_to(first.place) <= FEEDS_WITHIN:
			larva.nurse_id = ant.id
			nest.wards.erase(larva)
			hers += 1
	ant.ward = first
	ant.serves_queen = false
	ant.state = Ant.State.NURSING
	ant.work_left = PATIENCE


# One tick in the life of a nurse: to the nearest store for a crumb, and then to the larva.
func _nurse(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var ward := ant.ward
	ant.work_left -= dt * world.movement().quickness(ant)
	if ant.serves_queen:
		_serve_queen(ant, world, dt)
		return
	if ward == null or not ward.is_at_home() or not ward in world.colony.larvae or ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_stop(ant)
		return
	# With enough in her crop she need not fetch anything, unless it is meat that they want.
	if ant.has_food() or (world.eating().is_on and ant.crop >= world.colony.meal_of(ward) and not nest.has_meat):
		if world.brood().go_to(ant, ward.place, world, dt):
			feed(ant, ward.place, world)
			ant.busy_left = HANDS_OVER_FOR
			_stop(ant)
		elif Brood.is_held_up(ant):
			ward.shut_off_for = Brood.SHUT_OFF_FOR
			_stop(ant)
			world.brood().clear_way(ant, world)
		return
	_fetch_crumb(ant, world, dt)


# One tick on her way to the larder. There she takes a piece of meat.
func _fetch_meat(ant: Ant, larder: NestSim.Store, world: World, dt: float) -> void:
	var nest := world.nest
	var way := nest.way_to_place(larder.place, world.movement())
	if ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF:
		_stop(ant)
	elif world.movement().follow(ant, nest.terrain, way, dt) or nest.is_at_store(ant, larder):
		world.foods().take_piece(larder, ant, world)
		ant.carried = Ant.Carried.MEAT


# One tick on her way to a garden. There she takes a piece of the fungus.
func _fetch_fungus(ant: Ant, plot: Garden.Plot, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.is_on_surface() and nest.way_to_place(plot.place, world.movement()).distance_from(ant.square, ant.segment_index) == INF:
		_stop(ant)
	elif world.garden().plot_at(ant, nest) == plot or world.brood().go_to(ant, world.garden().where_to_take(plot), world, dt, plot.place):
		world.garden().take_bit(plot, nest)
		ant.carried = Ant.Carried.FUNGUS
		world.report(SimEvent.Type.FUNGUS_TAKEN, nest.id, ant.position, ant.id)


# One tick on her way to a seed that has sprouted beside a store: real harvester ants give those to their larvae, and for
# them it is as good as meat (Waste). Returns whether there is one.
func _fetch_sprout(ant: Ant, world: World, dt: float) -> bool:
	var nest := world.nest
	var sprout := world.waste().fresh_sprout(nest) if nest.has_sprout else null
	if sprout == null:
		return false
	if world.brood().go_to(ant, sprout.place, world, dt, nest.store_near(sprout.place).place) or ant.position.distance_to(sprout.place) <= Waste.TAKES_FROM:
		nest.waste.erase(sprout)
		ant.carried = Ant.Carried.MEAT
		ant.load_kind = sprout.kind
		ant.is_load_sprouted = true
	return true


# One tick on her way to the nearest store. There she takes a crumb, or gives up if there is none. If
# there is meat she fetches that instead: larvae grow on nothing else, nor does the queen lay for it. But
# if the queen is only hungry, a crumb will do as well.
func _fetch_crumb(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if not ant.serves_queen and _fetch_sprout(ant, world, dt):
		return
	var larder := world.foods().larder_with_meat(nest) if world.foods().is_on else null
	var is_any_good := ant.serves_queen and nest.is_queen_hungry and world.colony.has_crumb()
	var plot := world.garden().plot_with_fungus(nest, ant.position) if world.garden().is_on and not is_any_good else null
	# If there is both, first what would not get any more: a garden that is nearly full hardly grows.
	if plot != null and (larder == null or world.garden().is_nearly_full(plot)):
		_fetch_fungus(ant, plot, world, dt)
		return
	if larder != null and not is_any_good:
		_fetch_meat(ant, larder, world, dt)
		return
	if nest.lives_on_fungus:
		_stop(ant)
		return
	var way := nest.way_to_food if world.eating().is_on else nest.way_in
	var is_hers_alone := world.eating().is_on and not ant.serves_queen and nest.crumbs_to_spare <= 0
	if is_hers_alone or not world.colony.has_crumb() or (ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF):
		_stop(ant)
	elif world.movement().follow(ant, nest.terrain, way, dt) or nest.is_at_heap(ant, true):
		var store := nest.store_near(ant.position)
		if world.colony.is_a_crumb(store.food):
			ant.load_kind = world.colony.take_crumb(store)
			ant.carried = Ant.Carried.FOOD
			world.report(SimEvent.Type.FOOD_TAKEN, nest.id, ant.position, ant.id)
		else:
			_stop(ant)


# One tick in the life of a nurse that brings the queen a crumb. She goes to where the queen has her
# mouth, or will have it when she has turned round (Queen).
func _serve_queen(ant: Ant, world: World, dt: float) -> void:
	var queen := world.nest.queen
	if world.colony.is_queen_dead or ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_stop(ant)
		return
	if not ant.has_food():
		_fetch_crumb(ant, world, dt)
		return
	if _reaches(ant, queen):
		var is_for_eggs := ant.carried == Ant.Carried.MEAT or ant.carried == Ant.Carried.FUNGUS or not world.foods().is_on
		ant.carried = Ant.Carried.NOTHING
		queen.take_crumb(is_for_eggs, ant.load_kind)
		if is_for_eggs:
			world.colony.next_larva = maxf(world.colony.next_larva - queen.eggs_per_crumb, 0.0)
		world.report(SimEvent.Type.QUEEN_FED, world.nest.id, NestSim.nose_of(ant), ant.id)
		ant.busy_left = HANDS_OVER_FOR
		_stop(ant)
		return
	var side := signf(ant.position.x - queen.place.x) if world.nest.is_on_floor_of(ant, queen.place) else queen.side
	world.brood().go_to(ant, queen.place + Vector2(side * (Queen.MOUTH_AHEAD + STANDS_BEFORE), 0.0), world, dt, queen.home)
	if Brood.is_held_up(ant) and world.nest.has_dirt_near(NestSim.nose_of(ant), Hauling.GRASP_ACROSS):
		_stop(ant)
		world.brood().clear_way(ant, world)


# Whether a nurse gets at the queen's mouth from where she stands.
static func _reaches(ant: Ant, queen: Queen) -> bool:
	var off := ant.position - queen.mouth()
	return off.length() <= HANDS_OVER_WITHIN or (absf(off.x) <= HANDS_OVER_WITHIN and off.y > 0.0 and off.y <= Queen.MOUTH_HEIGHT + REACHES_UP)


# She has done what she could. A crumb that she still has goes back to the store.
func _stop(ant: Ant) -> void:
	ant.serves_queen = false
	if ant.ward != null and ant.ward.nurse_id == ant.id:
		ant.ward.nurse_id = -1
	ant.ward = null
	ant.state = Ant.State.RETURNING if ant.has_food() else Ant.State.IDLE
	ant.stride_left = 0.0


static func _goes_to_queen(ant: Ant, nest: NestSim) -> void:
	nest.queen_nurse_id = ant.id
	ant.serves_queen = true
	ant.ward = null
	ant.state = Ant.State.NURSING
	ant.work_left = PATIENCE


# A worker that comes home with a crumb takes it straight on to the queen if she is hungry and
# nobody else is on her way to her. Returns whether it does.
static func goes_on_to_queen(ant: Ant, nest: NestSim) -> bool:
	if not nest.is_queen_hungry or nest.queen_nurse_id >= 0 or not ant.nurses():
		return false
	_goes_to_queen(ant, nest)
	return true


# The same with a piece of meat: straight on to the queen if she is waiting for one, or to larvae that are,
# instead of to the larder. Returns whether somebody is.
static func goes_on_with_meat(ant: Ant, world: World) -> bool:
	var nest := world.nest
	if not ant.nurses() or not ant.is_on_surface() or world.defence().is_unsafe(world) \
			or nest.way_to_brood.distance_from(ant.square, ant.segment_index) == INF:
		return false
	if nest.is_queen_due and nest.queen_nurse_id < 0:
		_goes_to_queen(ant, nest)
		return true
	# Not only those that nurses would come to: as long as the larder is empty those do not.
	var waiting: Array[Colony.Larva] = []
	for larva in world.colony.larvae:
		if larva.nurse_id < 0 and larva.is_at_home() and world.colony.stage_of(larva) == Colony.Stage.LARVA and world.colony.lacks_meat(larva, DUE_FROM):
			waiting.append(larva)
	if waiting.is_empty():
		return false
	waiting.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		return a.grows_for < b.grows_for or (a.grows_for == b.grows_for and a.id < b.id))
	_goes_to_wards(ant, waiting, nest)
	return true


# The player's ant gives these larvae a sip out of its crop, which it has less of already, the hungriest first. What they do not need goes back.
func give_sip(ant: Ant, larvae: Array[Colony.Larva], amount: float, world: World) -> void:
	larvae.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		return a.fed_for < b.fed_for or (a.fed_for == b.fed_for and a.id < b.id))
	var eaters := larvae.slice(0, PER_CRUMB)
	ant.crop += world.colony.feed_brood(eaters, amount)
	world.eating().give_from_crop(ant)
	for larva: Colony.Larva in eaters:
		world.report(SimEvent.Type.LARVA_FED, larva.scene_id, larva.place, larva.id)


# An ant gives its crumb and what it has in its crop to the larvae around a place, the hungriest
# first. What they do not need it keeps. Returns how many have got something.
func feed(ant: Ant, place: Vector2, world: World) -> int:
	var around: Array[Colony.Larva] = []
	for larva in world.colony.larvae:
		if larva.place.distance_to(place) <= FEEDS_WITHIN and world.colony.is_due(larva, 0.95):
			around.append(larva)
	around.sort_custom(func(a: Colony.Larva, b: Colony.Larva) -> bool:
		return a.fed_for < b.fed_for or (a.fed_for == b.fed_for and a.id < b.id))
	var crumb := world.eating().worth(ant.load_kind, world.colony) if ant.carried == Ant.Carried.FOOD else 0.0
	var eaters := around.slice(0, PER_CRUMB)
	if ant.carried == Ant.Carried.MEAT:
		world.foods().put_back(world.colony.feed_meat(eaters, world.colony.food_per_crumb()), world)
	elif ant.carried == Ant.Carried.FUNGUS:
		world.garden().put_back(world.colony.feed_meat(eaters, world.colony.food_per_crumb()) / world.colony.food_per_crumb(), world.nest, ant.position)
	elif world.eating().is_on:
		var left := world.colony.feed_brood(eaters, crumb + ant.crop)
		if crumb == 0.0:
			world.eating().give_from_crop(ant)
		ant.crop = 0.0
		world.eating().swallow(ant, left, world.colony)
	else:
		world.colony.food += world.colony.feed_brood(eaters, crumb)
	ant.carried = Ant.Carried.NOTHING
	for larva: Colony.Larva in eaters:
		larva.nurse_id = -1
		world.report(SimEvent.Type.LARVA_FED, larva.scene_id, larva.place, larva.id)
	return mini(around.size(), PER_CRUMB)
