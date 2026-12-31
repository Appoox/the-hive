# sim/foods.gd
# The three kinds of food (DESIGN.md §8.8), and how each comes home, as with real ants.
#
# What is SWEET is for the ants themselves. An ant drinks her fill at a drop, goes home with it in her
# crop and gives it to the others from mouth to mouth (Eating). Nobody can store that.
#
# SEEDS are carried to the stores one by one, and keep (Colony.food).
#
# MEAT is what larvae need to grow, and the queen for her eggs. It comes in dead insects (Insect), far
# too large for one ant. Whoever finds one takes hold and pulls. If nobody comes to help she bites off
# a piece and takes that home, and her trail brings others. Once there are enough of them they drag it
# all the way. Is the entrance too narrow for it, then they cut it up there. The pieces lie in a
# larder beside the brood. Whatever has died in the nest is meat as well.
#
# Without the tuning section there are only crumbs, that everybody lives on.
class_name Foods
extends RefCounted

# The keys this class reads from the "foods" section of data/tuning.json: those that must be above 0,
# those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["drop_drinks", "drop_interval", "drink_crumbs", "insect_interval", "insect_pieces", "insect_pieces_far",
	"pieces_per_ant", "drag_speed", "your_pull", "meat_per_larva", "eggs_per_piece", "calls_for_help", "fresh_fills"]
const ZERO_OR_MORE: Array[String] = ["drop_count", "drink_time", "insect_count", "waits_for_help", "cut_time", "starting_meat", "enough_meat", "fresh_lasts"]
const WHOLE: Array[String] = ["drop_count", "drop_drinks", "insect_count", "insect_pieces", "insect_pieces_far", "eggs_per_piece", "starting_meat", "enough_meat"]
# An ant takes hold of an insect when she is so close to its edge, in tiles.
const HOLDS_WITHIN := 0.5
# An ant that comes out of the nest goes to one that lies at the entrance, no further from it than this.
const SEES_AT_HOME := 3.0
# It begins to move when they pull with this share of what it takes for full speed, and more than so
# many times that does not make it any faster.
const STARTS_AT := 0.6
const TO_SPARE := 1.1
const FASTEST := 1.5
# How fast it turns lengthwise to the way it goes, in radians a second, and how far it keeps from a
# stone, in tiles.
const TURNS := 0.6
const PAST_STONES := 0.1
# Whoever has less than this in her crop drinks again, as a share of a full one.
const THIRSTY := 0.5
# How far ants that pull differ in how long they wait for help, as a share.
const PATIENCE_SPREAD := 0.35
# The larder is so far from the end of the nursery's floor, in tiles, and a nursery that is no further
# off than this, across and down, is the same one.
const FROM_WALL := 0.9
# And so far from the middle of a garden, if that lies at the same end.
const BESIDE_GARDEN := 2.8
const SAME_NURSERY := Vector2(9.0, 1.5)
# An ant that has got nothing else to eat takes meat, from this hunger on, as a share.
const EATS_MEAT_FROM := 0.7
# Whether anything has gone bad is looked at once in so many ticks.
const SPOILS_EVERY := 20
# What is dropped into the nest falls so much faster every second, in tiles a second.
const FALLS := 26.0
# How long an ant bows when she lays a piece down, in seconds.
const LAYS_DOWN_FOR := 0.45

# Whether there are three kinds at all.
var is_on := false
# How many times as much there is in a crumb that is fresh as in a seed (Crumb), and for how long it is any
# good in a store, in seconds. With 0 it keeps too.
var fresh_fills := 1.0
var fresh_lasts := 0.0
# How many sweet drops there are, how many ants can drink of one, how long until an empty one is full
# again somewhere else, how long an ant drinks, in seconds, and how many crumbs that is worth.
var drop_count := 0
var drop_drinks := 0
var drop_interval := 0.0
var drink_time := 0.0
var drink_crumbs := 0.0
# How many insects lie about at the most, how long after one has gone the next is there, in seconds,
# and how many pieces one has near the nest, and in the far corners.
var insect_count := 0
var insect_interval := 0.0
var insect_pieces := 0
var insect_pieces_far := 0
# With an ant for every so many pieces an insect gets dragged at this speed, in tiles a second. The
# player's ant pulls like so many others.
var pieces_per_ant := 1.0
var drag_speed := 0.0
var your_pull := 0.0
# How long an ant that pulls in vain waits for help, and how long she bites until a piece is off, in
# seconds.
var waits_for_help := 0.0
var cut_time := 0.0
# How many times as much scent she lays on her way home then as with a crumb.
var calls_for_help := 1.0
# How many pieces a larva eats until it is grown, how many eggs the queen lays for one, and how many
# the colony begins with.
var meat_per_larva := 0.0
var eggs_per_piece := 0
var starting_meat := 0
# With so many pieces in the larders the others leave insects alone, and look for something else. The
# player's ant may bring as many as it likes.
var enough_meat := 0

# How long the next empty drop, and the next insect, have been on their way, in seconds.
var _drop_due := 0.0
var _insect_due := 0.0
var _next_insect_id := 0


# Reads and checks the "foods" tuning section. Returns null after push_error if anything is missing or
# out of range.
static func from_dict(foods_tuning: Dictionary) -> Foods:
	if not is_tuning_valid(foods_tuning):
		return null
	var foods := Foods.new()
	foods.retune(foods_tuning)
	return foods


static func is_tuning_valid(foods_tuning: Dictionary) -> bool:
	return foods_tuning.is_empty() or TuningCheck.passes("Foods", foods_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


func retune(foods_tuning: Dictionary) -> void:
	is_on = not foods_tuning.is_empty()
	if not is_on:
		return
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if key in WHOLE:
			set(key, int(foods_tuning[key]))
		else:
			set(key, float(foods_tuning[key]))


# What there is when a colony begins: every drop is full, every insect is there, and there is some
# meat in the larder.
func lay_out(world: World, rng: Rng) -> void:
	if not is_on:
		return
	if not world.is_guest:
		_mix_kinds(world.surface, rng)
		for i in range(drop_count):
			_new_drop(world.surface, rng)
		for i in range(insect_count):
			_new_insect(world.surface, rng)
	if starting_meat > 0:
		_store_meat(world, larder_of(world.nest), starting_meat)


# DESIGN.md §3.3 step 6, after Eating.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on:
		return
	var surface := world.surface
	if not surface.has_kinds:
		_mix_kinds(surface, rng)  # A colony from before there were any.
	if fresh_lasts > 0.0 and world.tick_count % SPOILS_EVERY == 0:
		_let_spoil(world, dt * SPOILS_EVERY)
	if not world.is_guest:
		_bring_new_ones(surface, dt * world.seasons().insects(), rng, world.seasons().year if world.seasons().is_on else 1.5)
	surface.is_meat_wanted = not has_enough_meat(world.colony)
	surface.thirsty_below = drink_crumbs * world.colony.food_per_crumb() * THIRSTY
	for ant in surface.ants:
		_look_around(ant, world)
	for insect in surface.insects:
		_drag(insect, world, dt)
	surface.insects = surface.insects.filter(func(insect: Insect) -> bool: return insect.pieces > 0)
	for ant in world.nest.ants:
		ant.insect_id = -1
		if ant.is_steered:
			if ant.has_drunk and ant.position.distance_to(world.nest.store_near(ant.position).place) <= world.handling().granary_reach:
				come_home(ant, world.colony)
			continue
		if ant.carried == Ant.Carried.MEAT and (ant.state == Ant.State.RETURNING or ant.state == Ant.State.IDLE):
			ant.state = Ant.State.BRINGING_MEAT
		elif ant.state == Ant.State.RETURNING and ant.carried == Ant.Carried.NOTHING and not ant.has_drunk and _is_insect_inside(world.nest):
			ant.state = Ant.State.CLEARING
		if ant.state == Ant.State.BRINGING_MEAT:
			_bring(ant, world, dt)
	for body in world.nest.remains:
		if body.of == Remains.Of.INSECT:
			_tumble(body, world.nest, dt)
	_clear_old_larders(world.nest)


# --- What lies about --------------------------------------------------------------------------

# From now on the food outside is of different kinds.
func _mix_kinds(surface: SurfaceSim, rng: Rng) -> void:
	surface.has_kinds = true
	for source in surface.sources:
		source.kind = Crumb.pick(surface.farness(source.position), rng)


# What is fresh gets old in the stores, and is thrown away when it has gone bad.
func _let_spoil(world: World, dt: float) -> void:
	var crumb := world.colony.food_per_crumb()
	for store in world.nest.stores:
		store.tidy(world.colony.crumbs_in(store.food))
		for i in range(store.kinds.size() - 1, -1, -1):
			if not Crumb.is_fresh(store.kinds[i] as Crumb.Kind):
				continue
			store.ages[i] += dt * world.resin().speed_in(store)
			if store.ages[i] >= fresh_lasts and store.food >= crumb:
				store.food -= crumb
				world.colony.food = maxf(world.colony.food - crumb, 0.0)
				var kind := store.remove(i)
				world.report(SimEvent.Type.CRUMB_SPOILED, world.nest.id, store.place, kind)
				if world.waste().is_on:
					# It lies beside the heap until somebody carries it out.
					var aside := world.nest.heap_edge(store) * (1.0 if world.nest.waste.size() % 2 == 0 else -1.0)
					world.waste().add(Waste.Of.BAD_FOOD, world.nest, world.nest.floor_below(store.place + Vector2(aside, 0.0)), kind)


func _bring_new_ones(surface: SurfaceSim, dt: float, rng: Rng, year: float) -> void:
	while surface.drops.filter(func(drop: SurfaceSim.FoodSource) -> bool: return not drop.is_sap).size() < drop_count:
		_new_drop(surface, rng)
	for drop in surface.drops:
		if drop.crumbs == 0 and not drop.is_sap:
			_drop_due += dt
			if _drop_due >= drop_interval:
				_drop_due = 0.0
				_fill(drop, surface, rng)
			break
	if surface.insects.size() < insect_count:
		_insect_due += dt * (surface.plants.insects_come(year) if surface.plants != null else 1.0)
		if _insect_due >= insect_interval:
			_insect_due = 0.0
			_new_insect(surface, rng, surface.plants.beside_flower(year, surface, rng) if surface.plants != null else Vector2.INF)


func _new_drop(surface: SurfaceSim, rng: Rng) -> void:
	var drop := SurfaceSim.FoodSource.new()
	_fill(drop, surface, rng)
	surface.drops.append(drop)


func _fill(drop: SurfaceSim.FoodSource, surface: SurfaceSim, rng: Rng) -> void:
	drop.position = surface.place_for_food(rng)
	drop.crumbs = drop_drinks


# The further from the nest the larger it is. It lies `beside` a flower, if there is one that it has come to.
func _new_insect(surface: SurfaceSim, rng: Rng, beside := Vector2.INF) -> void:
	var place := beside if beside != Vector2.INF else surface.place_for_food(rng)
	var share := surface.farness(place)
	var insect := Insect.new(_next_insect_id, rng.int_between(0, Insect.Kind.size() - 1) as Insect.Kind, place,
		maxi(roundi(lerpf(insect_pieces, insect_pieces_far, share)), 1), share)
	insect.bearing = rng.float_between(-PI, PI)
	surface.insects.append(insect)
	_next_insect_id += 1


# --- Outside ----------------------------------------------------------------------------------

# A worker that looks for food and comes across some of this.
func _look_around(ant: Ant, world: World) -> void:
	if ant.is_steered or not ant.forages() or ant.state != Ant.State.FORAGING or ant.busy_left > 0.0 \
			or ant.carried != Ant.Carried.NOTHING:
		return
	var insect := world.surface.insect_near(ant.position, HOLDS_WITHIN)
	if insect != null and not is_others(insect, world) and (insect.is_home or insect.holders > 0 or not has_enough_meat(world.colony)) and take_hold(ant, insect, world.surface):
		return
	if insect == null and ant.stride_left <= 0.0:
		# One that lies at the entrance nobody can miss.
		var beside := world.surface.insect_near(ant.position, SEES_AT_HOME)
		if beside != null and beside.is_home and beside.holders < beside.places():
			ant.wanted_bearing = (beside.position - ant.position).angle()
			ant.stride_left = HOLDS_WITHIN
			return
	if is_thirsty(ant, world.colony):
		var drop := world.surface.drop_near(ant.position, world.food_reach())
		if drop != null:
			drink(ant, drop, world.colony)


func has_enough_meat(colony: Colony) -> bool:
	return colony.pieces_stored() >= enough_meat


func is_thirsty(ant: Ant, colony: Colony) -> bool:
	return ant.crop < drink_crumbs * colony.food_per_crumb() * THIRSTY


# She fills her crop, and takes it home.
func drink(ant: Ant, drop: SurfaceSim.FoodSource, colony: Colony) -> void:
	drop.crumbs -= 1
	fill_up(ant, colony)


# How much something sweet fills a crop.
func full_crop(colony: Colony) -> float:
	return drink_crumbs * colony.food_per_crumb()


# She takes only this share of that, from an aphid.
func sip(ant: Ant, colony: Colony, share: float) -> void:
	ant.crop = maxf(ant.crop, minf(ant.crop + full_crop(colony) * share, full_crop(colony)))
	ant.has_drunk = true


func fill_up(ant: Ant, colony: Colony) -> void:
	ant.crop = maxf(ant.crop, drink_crumbs * colony.food_per_crumb())
	ant.has_drunk = true
	ant.drinks_left = drink_time
	if not ant.is_steered:
		ant.busy_left = drink_time
		ant.is_scouting = false
		if ant.plant_id < 0:
			ant.state = Ant.State.RETURNING  # And whoever is up on a plant climbs down first (Climbing).


# An ant that has drunk is at home, where the others are that she can give it to.
func come_home(ant: Ant, colony: Colony) -> void:
	ant.has_drunk = false
	ant.has_brought = true
	colony.count_intake(ant.crop)


# Whether ants of the other colony on this land have hold of it.
static func is_others(insect: Insect, world: World) -> bool:
	return insect.holders > 0 and insect.is_guests != world.is_guest


# Takes hold of an insect at the nearest place that is free. Returns whether there is one.
func take_hold(ant: Ant, insect: Insect, surface: SurfaceSim) -> bool:
	var taken := PackedInt32Array()
	for other in surface.ants:
		if other.insect_id == insect.id:
			taken.append(other.hold)
	var nearest := -1
	var closest := INF
	for number in range(insect.places()):
		var away := (insect.position + insect.hold(number).rotated(insect.bearing)).distance_to(ant.position)
		if away < closest and not number in taken:
			closest = away
			nearest = number
	if nearest < 0:
		return false
	ant.insect_id = insect.id
	ant.hold = nearest
	ant.work_left = _patience_of(ant)
	if not ant.is_steered:
		ant.is_scouting = false
		ant.state = Ant.State.PULLING
	return true


func _patience_of(ant: Ant) -> float:
	return waits_for_help * (1.0 + PATIENCE_SPREAD * (fposmod(ant.id * 0.618, 1.0) * 2.0 - 1.0))


# How many ants it takes to drag it at full speed.
func weight_of(insect: Insect) -> float:
	return maxf(insect.pieces / pieces_per_ant, 0.1)


# Whether the player's ant could drag it all by itself, and with a little to spare: at the very limit it
# would hardly move.
func is_light_enough(insect: Insect) -> bool:
	return your_pull >= weight_of(insect) * STARTS_AT * TO_SPARE


# One tick of everybody who has hold of it. The others pull toward the nearest entrance, and the
# player's ant wherever the thumb points.
func _drag(insect: Insect, world: World, dt: float) -> void:
	if is_others(insect, world):
		return
	insect.is_guests = world.is_guest
	var surface := world.surface
	var home := surface.nearest_entrance(insect.position)
	var way := (home.place - insect.position).normalized()
	var pull := Vector2.ZERO
	var holders: Array[Ant] = []
	for ant in surface.ants:
		if ant.insect_id != insect.id:
			continue
		if not ant.is_steered and ant.state != Ant.State.PULLING:
			ant.insect_id = -1  # Something more urgent has called it away.
			continue
		holders.append(ant)
		# However far the thumb is out, the ant pulls with all it has.
		pull += ant.move_intent.normalized() * your_pull if ant.is_steered else way
	insect.holders = holders.size()
	var strength := pull.length() / weight_of(insect)
	insect.speed = Vector2.ZERO
	if strength >= STARTS_AT and not insect.is_home:
		insect.speed = _go_past_stones(insect, pull.normalized() * drag_speed * minf(strength, FASTEST), surface)
		insect.speed *= world.movement().climbing_speed(surface.rise(insect.position, insect.speed.normalized()))
		insect.position = (insect.position + insect.speed * dt).clamp(Vector2.ZERO, surface.size)
		var goes := insect.speed.angle()
		if absf(angle_difference(insect.bearing, goes)) > PI / 2.0:
			goes += PI  # Tail first.
		insect.bearing = wrapf(rotate_toward(insect.bearing, goes, TURNS * dt), -PI, PI)
	insect.still_for = 0.0 if insect.speed != Vector2.ZERO else insect.still_for + dt
	for ant in holders:
		ant.position = insect.position + insect.hold(ant.hold).rotated(insect.bearing)
		ant.bearing = (insect.position - ant.position).angle()
		ant.wanted_bearing = ant.bearing
		if not ant.is_steered:
			_wait_or_cut(ant, insect, world, dt)
	if insect.pieces <= 0:
		for ant in holders:
			if ant.insect_id == insect.id:  # And not the one that has just bitten off the last piece.
				_let_go(ant)
	elif not insect.is_home:
		_look_if_home(insect, home, holders, world)


# Which way it goes, and how fast, if a stone is in the way: along its edge then, always round the same
# side of it.
func _go_past_stones(insect: Insect, speed: Vector2, surface: SurfaceSim) -> Vector2:
	var stone := surface.obstacle_near(insect.position)
	var gap := insect.width() / 2.0 + PAST_STONES
	if stone == null or stone.kind != Obstacle.Kind.STONE or stone.distance_to(insect.position) > gap or stone.away_from(insect.position).dot(speed) >= 0.0:
		insect.way_round = 0
		return speed
	var out := stone.away_from(insect.position)
	if insect.way_round == 0:
		insect.way_round = 1 if out.orthogonal().dot(speed) >= 0.0 else -1
	return (out.orthogonal() * insect.way_round + out * maxf(gap - stone.distance_to(insect.position), 0.0)).normalized() * speed.length()


# An ant that pulls in vain bites off a piece after a while, and goes home with that. At the entrance
# they all do so at once.
func _wait_or_cut(ant: Ant, insect: Insect, world: World, dt: float) -> void:
	if insect.is_home:
		ant.work_left = minf(ant.work_left, 0.0)
	elif insect.still_for == 0.0:
		ant.work_left = _patience_of(ant)
		return
	ant.work_left -= dt
	if ant.work_left <= -cut_time and insect.pieces > 0:
		cut(ant, insect, world)


# She has bitten off a piece, and has it in her jaws.
func cut(ant: Ant, insect: Insect, world: World) -> void:
	insect.pieces -= 1
	_let_go(ant)
	ant.carried = Ant.Carried.MEAT
	if not ant.is_steered:
		ant.state = Ant.State.RETURNING
	world.report(SimEvent.Type.MEAT_CUT, ant.scene_id, ant.position, ant.id)


func _let_go(ant: Ant) -> void:
	ant.insect_id = -1
	ant.work_left = 0.0
	if not ant.is_steered:
		ant.state = Ant.State.FORAGING


# It has got to an entrance. If that is wide enough it falls in, and is cut up inside.
func _look_if_home(insect: Insect, home: Entrance, holders: Array[Ant], world: World) -> void:
	var is_narrow := home.radius < insect.width() / 2.0
	var far := insect.position.distance_to(home.place)
	if far > (home.radius + insect.width() / 2.0 if is_narrow else home.radius * 0.7):
		return
	if is_narrow:
		insect.is_home = true
		world.report(SimEvent.Type.INSECT_HOME, SceneSim.SceneId.SURFACE, insect.position, insect.id)
		return
	var nest := world.nest
	var body := Remains.new(Remains.Of.INSECT, insect.id, Vector2(home.x, 0.4), insect.pieces, INF)
	body.insect = insect
	nest.remains.append(body)
	insect.pieces = 0
	for ant in holders:
		_let_go(ant)
		if not ant.is_steered:
			ant.state = Ant.State.RETURNING  # After it, to cut it up.
	world.report(SimEvent.Type.INSECT_HOME, nest.id, body.position, insect.id)


# --- In the nest ------------------------------------------------------------------------------

# One tick of an insect that has been dropped in. It falls, slides on down wherever it is steep, and
# comes to lie on a floor, as deep as the shaft takes it. It falls again if that is dug away.
func _tumble(body: Remains, nest: NestSim, dt: float) -> void:
	body.falls += FALLS * dt
	var left := body.falls * dt
	while left > 0.0:
		var to := _next_down(body, nest.terrain)
		if to == body.position:
			if body.parts[0] != to:
				body.parts = [to]
				nest.way_to_remains = null  # There is a way to it from now on.
			body.falls = 0.0
			return
		left -= body.position.distance_to(to)
		body.position = to


# Where it gets to in a small step, or where it is if it can fall no further.
static func _next_down(body: Remains, terrain: Terrain) -> Vector2:
	var cell := 1.0 / terrain.cells_per_tile
	var place := body.position
	var is_open := func(at: Vector2) -> bool: return not terrain.is_solid(terrain.cell_at(at))
	if is_open.call(place + Vector2(0.0, cell * 0.5)):
		# It keeps away from the walls on its way.
		var room := Vector2.ZERO
		for side: float in [-1.0, 1.0]:
			var far := cell
			while far < 1.0 and is_open.call(place + Vector2(side * far, 0.0)):
				far += cell
			room += Vector2(side, 0.0) * far
		var aside := clampf(room.x * 0.5, -cell * 0.5, cell * 0.5)
		if not is_open.call(place + Vector2(aside, cell * 0.5)):
			aside = 0.0
		return place + Vector2(aside, cell * 0.5)
	for side: float in [1.0, -1.0]:
		if is_open.call(place + Vector2(side * cell, 0.0)) and is_open.call(place + Vector2(side * cell, cell)):
			return place + Vector2(side * cell, cell * 0.5)
	return place


# Where meat is stored now: where the player has chosen, or else beside the brood.
func larder_of(nest: NestSim) -> NestSim.Store:
	return nest.main_larder if nest.main_larder != null else larder_by_brood(nest)


# The larder at one end of the nursery's floor.
func larder_by_brood(nest: NestSim) -> NestSim.Store:
	for larder in nest.larders:
		if absf(larder.place.x - nest.nursery.x) <= SAME_NURSERY.x and absf(larder.place.y - nest.floor_below(nest.nursery).y) <= SAME_NURSERY.y:
			return larder
	var floor_there := nest.floor_below(nest.nursery)
	var ends := nest.floor_ends(floor_there)
	var best := floor_there
	var most := -INF
	for end: float in [ends.x + FROM_WALL, ends.y - FROM_WALL]:
		var x := end
		for plot in nest.plots:
			if absf(plot.place.y - floor_there.y) < 1.0 and absf(plot.place.x - end) < BESIDE_GARDEN:
				x = plot.place.x + signf(floor_there.x - plot.place.x) * BESIDE_GARDEN  # The garden is there already.
		# Away from the beds, and from the seeds if they are in here too.
		var room := absf(x - floor_there.x) + minf(nest.store_near(Vector2(x, floor_there.y)).place.distance_to(Vector2(x, floor_there.y)), 3.0)
		if room > most:
			most = room
			best = nest.floor_below(Vector2(x, floor_there.y - 0.3))
	var larder := NestSim.Store.new(best)
	nest.larders.append(larder)
	return larder


# The larder that somebody fetches meat from: the oldest one that has any, so that those that the brood
# has moved away from get empty. Null if there is no meat.
func larder_with_meat(nest: NestSim) -> NestSim.Store:
	for larder in nest.larders:
		if larder.food >= nest.crumb_size and nest.crumb_size > 0.0:
			return larder
	return null


# One tick in the life of an ant that takes a piece of meat to the larder.
func _bring(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if ant.carried != Ant.Carried.MEAT:
		ant.state = Ant.State.IDLE
		return
	if ant.busy_left > 0.0 or Nursing.goes_on_with_meat(ant, world):
		return
	var larder := larder_of(nest)
	var way := nest.way_to_place(larder.place, world.movement())
	if ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF:
		nest.let_fall(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	var before := ant.position
	var is_there := world.movement().follow(ant, nest.terrain, way, dt) or nest.is_at_store(ant, larder)
	if not ant.moves_store:
		world.foraging().lay_trail(ant, nest, NestSim.nose_of(ant), ant.position.distance_to(before))
	if not is_there:
		return
	var has_only_moved := ant.moves_store
	store_piece(ant, world)
	ant.busy_left = LAYS_DOWN_FOR
	if has_only_moved:
		ant.state = Ant.State.IDLE  # It comes from another larder. There is no more of that outside.
		ant.stride_left = 0.0
		return
	# Where that came from there may be more: in the nest, or else outside.
	ant.state = Ant.State.CLEARING if nest.remains.any(func(body: Remains) -> bool: return body.is_meat()) else Ant.State.FORAGING
	ant.entrance_id = nest.nearest_entrance(ant).id


# An ant lays her piece down in the larder, or in another one if that is where the player's ant is.
func store_piece(ant: Ant, world: World, larder: NestSim.Store = null) -> void:
	ant.carried = Ant.Carried.NOTHING
	ant.moves_store = false
	_store_meat(world, larder if larder != null else larder_of(world.nest), 1)
	world.report(SimEvent.Type.MEAT_STORED, world.nest.id, ant.position, ant.id)


func _store_meat(world: World, larder: NestSim.Store, pieces: int) -> void:
	larder.food += pieces * world.colony.food_per_crumb() * world.colony.yields
	world.colony.meat += pieces * world.colony.food_per_crumb() * world.colony.yields


# Takes a piece out of a larder.
func take_piece(larder: NestSim.Store, ant: Ant, world: World) -> void:
	larder.food -= world.colony.food_per_crumb()
	world.colony.meat = maxf(world.colony.meat - world.colony.food_per_crumb(), 0.0)
	world.report(SimEvent.Type.MEAT_TAKEN, world.nest.id, ant.position, ant.id)


# What the larvae have left of a piece goes back.
func put_back(amount: float, world: World) -> void:
	if amount > 0.0:
		larder_of(world.nest).food += amount
		world.colony.meat += amount


func _is_insect_inside(nest: NestSim) -> bool:
	return nest.remains.any(func(body: Remains) -> bool: return body.of == Remains.Of.INSECT and body.crumbs > 0)


func _clear_old_larders(nest: NestSim) -> void:
	if nest.larders.size() > 1:
		var now := larder_of(nest)
		nest.larders = nest.larders.filter(func(larder: NestSim.Store) -> bool: return larder == now or larder == nest.chosen_larder or larder.yours > 0 or larder.food >= nest.crumb_size)
