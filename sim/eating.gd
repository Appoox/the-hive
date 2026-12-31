# sim/eating.gd
# How ants eat (DESIGN.md §8.6). A hungry ant walks to the nearest store, takes a crumb there and
# eats it. What it does not need itself it keeps in its crop, and gives to hungry ants that it
# meets: from mouth to mouth, as real ants do. So a few that come to the heap feed all the others.
# Whoever is outside eats where it finds food.
#
# The player's ant eats by itself wherever it stands at food, and others feed it as it passes. Far
# out it gets faint after a while: slower, and paler round its edge (AntRenderer).
#
# Larvae and the queen cannot come to the heap. Nurses bring them their food (Nursing).
class_name Eating
extends RefCounted

# The keys this class reads from the "eating" section of data/tuning.json: those that must be above
# 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["eats_from", "begs_from", "meal_time", "share_time", "queen_due_from", "queen_starve_time", "eggs_per_crumb",
	"yours_lasts", "faint_speed"]
const ZERO_OR_MORE: Array[String] = ["faint_from"]
const WHOLE: Array[String] = ["eggs_per_crumb"]
# An ant tops itself up from its own crop when it is so hungry. One that is this hungry eats the
# crumb that it carries, and does not go on looking for food outside. As shares.
const TOPS_UP_FROM := 0.15
const EATS_ITS_LOAD_FROM := 0.88
# And one that is this hungry eats even while there is alarm.
const EATS_IN_ALARM_FROM := 0.75
const GOES_HOME_FROM := 0.7
# An ant can have no more in its crop than this, in crumbs.
const CROP_HOLDS := 2.0
# The player's ant helps itself when it is so hungry, and it need not come right up to the heap, in
# tiles.
const YOURS_FROM := 0.2
const YOURS_REACH := 0.6
# Two ants meet when there is so much between their middles, in tiles: then their heads touch. They
# have to be on the same floor or wall, no further apart than this across it.
const MEETS := Vector2(0.62, 1.2)
const SAME_WALL := 0.3
# It is looked for ants that meet once in so many ticks.
const LOOK_TICKS := 2
# Nobody gives less food than this. When the stores are empty those who have more in them share
# even that with whoever is hungrier by so much, as a share.
const LEAST := 1.0
const SHARES_EVENLY_FROM := 0.25

# Whether ants eat like this at all. Without the tuning section they live off the store from
# wherever they are (Colony.feed).
var is_on := false
# From which hunger on an ant goes to eat, and takes food from others, as shares.
var eats_from := 0.0
var begs_from := 0.0
# How long a crumb lasts one that eats it, and how long two ants stand mouth to mouth, in seconds.
var meal_time := 0.0
var share_time := 0.0
# How many times as much there is in a crumb that is fresh (Crumb). Foods says so.
var fresh_fills := 1.0
# The same for a violet's seed. Plants says so.
var violet_fills := 1.0
# How long the queen lives without food, in seconds, from which hunger on somebody brings her a
# crumb whether she is to lay or not, as a share, and how many eggs she lays for one.
var queen_starve_time := 0.0
var queen_due_from := 0.0
var eggs_per_crumb := 0
# How long the player's ant lives without food, in seconds, from which hunger on it is faint, and how
# fast it still is in the end, both as shares.
var yours_lasts := 0.0
var faint_from := 0.0
var faint_speed := 1.0

# How they put on fat for the winter. World says so.
var fat := Fat.new()

var _ticks := 0


# Reads and checks the "eating" tuning section. Returns null after push_error if anything is
# missing or out of range.
static func from_dict(eating_tuning: Dictionary) -> Eating:
	if not is_tuning_valid(eating_tuning):
		return null
	var eating := Eating.new()
	eating.retune(eating_tuning)
	return eating


static func is_tuning_valid(eating_tuning: Dictionary) -> bool:
	if eating_tuning.is_empty():
		return true
	if not TuningCheck.passes("Eating", eating_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	for key: String in ["eats_from", "begs_from", "queen_due_from", "faint_from"]:
		if float(eating_tuning[key]) >= 1.0:
			push_error("Eating: %s must be under 1, got %s." % [key, float(eating_tuning[key])])
			return false
	return true


func retune(eating_tuning: Dictionary) -> void:
	is_on = not eating_tuning.is_empty()
	if not is_on:
		return
	eats_from = float(eating_tuning["eats_from"])
	begs_from = float(eating_tuning["begs_from"])
	meal_time = float(eating_tuning["meal_time"])
	share_time = float(eating_tuning["share_time"])
	queen_due_from = float(eating_tuning["queen_due_from"])
	queen_starve_time = float(eating_tuning["queen_starve_time"])
	eggs_per_crumb = int(eating_tuning["eggs_per_crumb"])
	yours_lasts = float(eating_tuning["yours_lasts"])
	faint_from = float(eating_tuning["faint_from"])
	faint_speed = minf(float(eating_tuning["faint_speed"]), 1.0)


# DESIGN.md §3.3 step 6, after everybody whose business is more urgent has been told what to do.
func update(world: World, dt: float) -> void:
	for scene in world.scenes:
		for ant in scene.ants:
			ant.busy_left = maxf(ant.busy_left - dt, 0.0)
			if ant.meal_left > 0.0 and ant.meal_left <= dt:
				world.waste().leave_husk(ant, scene, world.nest)
			ant.meal_left = maxf(ant.meal_left - dt, 0.0)
			ant.share_left = maxf(ant.share_left - dt, 0.0)
			ant.drinks_left = maxf(ant.drinks_left - dt, 0.0)
			if is_on:
				_digest(ant, world.colony)
	for ant in world.abroad:
		# In the nest of others it digests, but finds nothing to eat but what it has with it.
		ant.busy_left = maxf(ant.busy_left - dt, 0.0)
		ant.meal_left = maxf(ant.meal_left - dt, 0.0)
		if is_on:
			_digest(ant, world.colony)
	if not is_on:
		return
	var nest := world.nest
	nest.hungry_from = eats_from
	nest.look_for_food(world.movement())
	for ant in nest.ants:
		if ant.is_steered:
			_feed_yours(ant, world)
		elif ant.state == Ant.State.EATING:
			_go_to_eat(ant, world, dt)
		elif ant.crop <= 0.0 and (ant.hunger() >= eats_from or world.fat().wants_from_store(ant, world)) and (_is_free(ant) or _cannot_wait(ant, world)) \
				and (_can_get_food(ant, world) or _has_to_eat_meat(ant, world) != null or _has_to_eat_fungus(ant, world) != null):
			ant.state = Ant.State.EATING
			ant.rest_left = 0.0
	for ant in world.surface.ants:
		if ant.plant_id < 0:
			_eat_outside(ant, world)
	_ticks += 1
	if _ticks % LOOK_TICKS == 0:
		_let_them_share(world)


# What an ant has eaten goes from its crop into itself.
func _digest(ant: Ant, colony: Colony) -> void:
	if ant.crop > 0.0 and (ant.hunger() > TOPS_UP_FROM or fat.wants(ant, colony)):
		var amount := ant.crop
		ant.crop = 0.0
		swallow(ant, amount, colony)
	if ant.has_food() and ant.hunger() >= EATS_ITS_LOAD_FROM:
		_begin_meal(ant, colony, ant.load_kind if ant.carried == Ant.Carried.FOOD else Ant.FUNGUS_MEAL if ant.carried == Ant.Carried.FUNGUS else Ant.MEAT_MEAL)
		ant.carried = Ant.Carried.NOTHING
	ant.vigour = lerpf(1.0, faint_speed, faintness(ant)) if ant.is_steered else 1.0


# How faint the player's ant is, from 0 to 1.
func faintness(ant: Ant) -> float:
	return clampf((ant.hunger() - faint_from) / (1.0 - faint_from), 0.0, 1.0) if is_on else 0.0


# The player takes an ant over. It can go without food for longer than most, so that there is time
# to come home.
func take_in_hand(ant: Ant) -> void:
	if not is_on or ant.full_reserve >= yours_lasts:
		return
	ant.reserve *= yours_lasts / ant.full_reserve
	ant.full_reserve = yours_lasts


# An ant feeds larvae from its crop: it stands there mouth to mouth with them for a moment.
func give_from_crop(ant: Ant) -> void:
	ant.share_left = share_time
	ant.shares_with = -1
	ant.is_giving = true


# How much food there is in a crumb of this kind, or in a piece of meat (Ant.MEAT_MEAL).
func worth(kind: int, colony: Colony) -> float:
	if kind == Crumb.Kind.VIOLET_SEED:
		return colony.food_per_crumb() * violet_fills  # Only the small sweet piece on it, and not the seed.
	return colony.food_per_crumb() * (fresh_fills if kind >= 0 and Crumb.is_fresh(kind as Crumb.Kind) else 1.0)


# So much food goes into an ant: first what it needs, and the rest into its crop.
func swallow(ant: Ant, amount: float, colony: Colony) -> void:
	var need := (ant.full_reserve - ant.reserve) * colony.upkeep()
	var own := minf(need, amount)
	ant.reserve += own / colony.upkeep()
	var put_on := minf(amount - own, fat.room(ant, colony))
	ant.fat += put_on
	ant.crop = minf(ant.crop + amount - own - put_on, CROP_HOLDS * colony.food_per_crumb())


# An ant eats a crumb, which has just been taken from wherever it was.
func _begin_meal(ant: Ant, colony: Colony, kind: int) -> void:
	swallow(ant, worth(kind, colony), colony)
	ant.meal_kind = kind
	ant.meal_left = meal_time
	if not ant.is_steered:
		ant.busy_left = meal_time


# --- At the heap ------------------------------------------------------------------------------

# Whether an ant can leave what it is doing for a meal, or to give or take food. Nobody has time for
# that while there is alarm.
static func _is_free(ant: Ant) -> bool:
	if ant.busy_left > 0.0 or ant.roused_left > 0.0 or not ant.is_on_surface() or ant.carried != Ant.Carried.NOTHING:
		return false
	return ant.is_steered or ant.state < Ant.State.CARRYING_BROOD


# But whoever would starve before long eats in spite of it, unless it sees the worm. When a worm dug its way in very slowly, ants starved beside a full store until v0.13.
static func _cannot_wait(ant: Ant, world: World) -> bool:
	return ant.hunger() >= EATS_IN_ALARM_FROM and ant.busy_left <= 0.0 and ant.is_on_surface() and ant.carried == Ant.Carried.NOTHING and not ant.is_biting \
		and (ant.state < Ant.State.CARRYING_BROOD or ant.state == Ant.State.ATTACKING) and not world.raids().is_seen_from(ant.position, world.nest.id)


func _can_get_food(ant: Ant, world: World) -> bool:
	return world.nest.crumbs_to_spare > 0 and world.nest.way_to_food.distance_from(ant.square, ant.segment_index) < INF


# With nothing left in the stores a hungry ant eats what is meant for the larvae: the larder where she
# finds that, or null.
func _has_to_eat_meat(ant: Ant, world: World) -> NestSim.Store:
	if not world.foods().is_on or not world.nest.is_out_of_food or ant.hunger() < Foods.EATS_MEAT_FROM:
		return null
	var larder := world.foods().larder_with_meat(world.nest)
	if larder == null or world.nest.way_to_place(larder.place, world.movement()).distance_from(ant.square, ant.segment_index) == INF:
		return null
	return larder


# The same with the garden, if there is no meat either.
func _has_to_eat_fungus(ant: Ant, world: World) -> Garden.Plot:
	if world.nest.lives_on_fungus or world.garden().to_spare <= 0 or not world.nest.is_out_of_food or ant.hunger() < Foods.EATS_MEAT_FROM:
		return null
	var plot := world.garden().plot_with_fungus(world.nest, ant.position)
	if plot == null or world.nest.way_to_place(plot.place, world.movement()).distance_from(ant.square, ant.segment_index) == INF:
		return null
	return plot


func _go_to_eat(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var garden := world.garden()
	var plot := _has_to_eat_fungus(ant, world) if ant.is_on_surface() and _has_to_eat_meat(ant, world) == null else null
	if plot != null or (nest.lives_on_fungus and garden.plot_at(ant, nest) != null):
		var is_there := garden.plot_at(ant, nest)
		if is_there != null or world.brood().go_to(ant, plot.place, world, dt):
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
			_take_from_garden(ant, world)
		return
	var larder := _has_to_eat_meat(ant, world) if ant.is_on_surface() else null
	if larder != null:
		if world.movement().follow(ant, nest.terrain, nest.way_to_place(larder.place, world.movement()), dt) or nest.is_at_store(ant, larder):
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
			world.foods().take_piece(larder, ant, world)
			_begin_meal(ant, world.colony, Ant.MEAT_MEAL)
		return
	if ant.is_on_surface() and not _can_get_food(ant, world):
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	if not world.movement().follow(ant, nest.terrain, nest.way_to_food, dt) and not nest.is_at_heap(ant, true):
		return
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
	_take_from_store(ant, world)


# A piece out of the garden that it is at.
func _take_from_garden(ant: Ant, world: World) -> void:
	var plot := world.garden().plot_at(ant, world.nest)
	if plot == null or world.garden().spare_in(plot) < 1:
		return
	world.garden().take_bit(plot, world.nest)
	_begin_meal(ant, world.colony, Ant.FUNGUS_MEAL)
	world.report(SimEvent.Type.FUNGUS_TAKEN, world.nest.id, ant.position, ant.id)


func _take_from_store(ant: Ant, world: World) -> void:
	if world.nest.lives_on_fungus:
		_take_from_garden(ant, world)
		return
	var store := world.nest.store_near(ant.position)
	if not world.colony.is_a_crumb(store.food):
		return
	_begin_meal(ant, world.colony, world.colony.take_crumb(store))
	world.report(SimEvent.Type.FOOD_TAKEN, world.nest.id, ant.position, ant.id)


func _feed_yours(ant: Ant, world: World) -> void:
	if ant.meal_left > 0.0 or (ant.hunger() < YOURS_FROM and not world.fat().wants_from_store(ant, world)) or ant.carried != Ant.Carried.NOTHING:
		return
	if world.nest.lives_on_fungus:
		_take_from_garden(ant, world)
		return
	var store := world.nest.store_near(ant.position)
	if ant.position.distance_to(world.nest.floor_below(store.place)) <= world.nest.heap_edge(store) + YOURS_REACH:
		_take_from_store(ant, world)


# --- Outside ----------------------------------------------------------------------------------

func _eat_outside(ant: Ant, world: World) -> void:
	if ant.busy_left > 0.0 or ant.meal_left > 0.0 or ant.carried != Ant.Carried.NOTHING \
			or (not ant.is_steered and ant.state >= Ant.State.CARRYING_BROOD) or ant.plant_id >= 0:
		return
	# Leaf-cutters have no use for seeds or meat. They drink as they cut (Harvest).
	if not world.nest.lives_on_fungus and (ant.hunger() >= (YOURS_FROM if ant.is_steered else begs_from) or world.fat().wants(ant, world.colony)):
		var source := world.surface.food_near(ant.position, world.food_reach())
		var body := world.surface.remains_near(ant.position, world.food_reach()) if source == null else null
		if source != null:
			source.crumbs -= 1
			_begin_meal(ant, world.colony, source.kind)
		elif body != null:
			body.crumbs -= 1
			_begin_meal(ant, world.colony, Ant.MEAT_MEAL if body.is_meat() else body.kind)
	if not ant.is_steered and ant.state == Ant.State.FORAGING and ant.hunger() >= GOES_HOME_FROM and world.nest.crumbs_to_spare > 0:
		ant.state = Ant.State.RETURNING


# --- From mouth to mouth ------------------------------------------------------------------------

func _let_them_share(world: World) -> void:
	var nest := world.nest
	var givers: Array[Ant] = []
	for ant in nest.ants:
		if _is_free(ant) and (ant.crop >= LEAST or (nest.is_out_of_food and ant.hunger() < 1.0 - SHARES_EVENLY_FROM)):
			givers.append(ant)
	if givers.is_empty():
		return
	for taker in nest.ants:
		var is_thin := world.fat().wants(taker, world.colony)
		if (taker.hunger() < begs_from and not is_thin) or not _is_free(taker) or taker.crop > 0.0:
			continue
		var giver := SpatialIndex.nearest_of(givers, taker.position, MEETS.y, func(other: Ant) -> bool: return _can_give(other, taker))
		if giver != null:
			_pass_on(giver, taker, world)


func _can_give(giver: Ant, taker: Ant) -> bool:
	if giver == taker or giver.busy_left > 0.0 or (giver.crop < LEAST and giver.hunger() > taker.hunger() - SHARES_EVENLY_FROM):
		return false
	var gap := giver.position - taker.position
	return giver.normal.dot(taker.normal) > 0.9 and absf(gap.dot(taker.normal)) < SAME_WALL and gap.length() >= MEETS.x


# They turn to each other and stand there for a moment. The player's ant need not stop for it.
func _pass_on(giver: Ant, taker: Ant, world: World) -> void:
	var upkeep := world.colony.upkeep()
	if giver.crop >= LEAST:
		var amount := minf(giver.crop, (taker.full_reserve - taker.reserve) * upkeep + fat.room(taker, world.colony))
		giver.crop -= amount
		swallow(taker, amount, world.colony)
	elif taker.hunger() >= begs_from:
		# Nobody has any to spare. The one that has more in it gives the other so much that both can go
		# on for equally long.
		var time := minf((giver.reserve - taker.reserve) / 2.0, taker.full_reserve - taker.reserve)
		if time <= 0.0:
			return
		giver.reserve -= time
		taker.reserve += time
	else:
		return
	stand_together(giver, taker)


# Two ants stand mouth to mouth for a moment.
func stand_together(giver: Ant, taker: Ant) -> void:
	for pair: Array in [[giver, taker], [taker, giver]]:
		var ant: Ant = pair[0]
		var other: Ant = pair[1]
		ant.share_left = share_time
		ant.shares_with = other.id
		ant.is_giving = ant == giver
		if not ant.is_steered:
			ant.busy_left = share_time
			ant.facing_sign = 1 if (other.position - ant.position).dot(Vector2(-ant.normal.y, ant.normal.x)) > 0.0 else -1
