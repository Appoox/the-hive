# sim/nest_sim.gd
# The nest: a cross-section through the ground, seen from the side (DESIGN.md
# §10.1). It has terrain that ants crawl on and dig, and, once a colony lives in
# it, a granary, a nursery, and the ways there and out.
class_name NestSim
extends SceneSim

# What WorldState leaves out: all the ways, which build_ways() and whoever needs one work out
# again.
# An entrance that falls in is full of earth from here to here, in tiles from the top.
const FALLS_IN_FROM := 1.0
# What is dropped in the nest falls so much faster every second, in tiles a second. Whatever has just begun to is as fast as this.
const FALLS := 26.0
const JUST_FALLING := 0.01
# And it does not stay on a ledge that is no wider than so many cells.
const LEDGE := 3
const FALLS_IN_TO := 3.0
# So much further up and down as well, in tiles. A shaft is no wider than this, in tiles, and it takes at least so many rows of cells to close it.
const ROUND_IT := 0.3
const WIDEST_SHAFT := 2.0
const FEWEST_ROWS := 5
const NOT_KEPT: Array[String] = ["way_to_visitors", "beds", "beds_for", "beds_at", "beds_at_for", "_nursery_floor", "_nursery_floor_for", "way_in", "way_to_food", "_food_way_from", "_food_way_age", "way_to_brood", "way_to_alarm", "way_to_worm", "way_to_spoil", "way_to_bite", "way_to_remains", "_errands"]
# How far off the ground an ant's nose is, in tiles.
const NOSE_HEIGHT := 0.25
# How many ways there are besides those to the entrances (_build_next_way).
const OTHER_WAYS := 4
# So many ways to single places are kept at most (way_to_place), and one is worked out again
# at the earliest after this many ticks, when the ground has changed.
const MOST_ERRANDS := 32
const ERRAND_TICKS := 10
# No cell of a pile of loose dirt is further from its middle than this, in tiles.
const PILE_REACH := 3.0
# Loose dirt is in the way of those who tend a garden if it is no further from its ends than this, in tiles.
const BESIDE_GARDEN := 1.5
# How wide a crumb is on the heap, and how far from the edge of that ants stand, in tiles.
const CRUMB_WIDTH := 0.21
const STANDS_BESIDE := 0.45
# Buried seeds count as dug up when the ground is open anywhere on a circle of this radius round
# them, in tiles. It is looked at in so many places.
const FIND_REACH := 0.45
const FIND_SIDES := 8
# A floor is followed in steps of this, so far at most, and it goes on where there is so much
# room above it and no higher step than that. All in tiles.
const FLOOR_STEP := 0.1
const LONGEST_FLOOR := 14.0
const HEADROOM := 0.3
# Where a floor gets so much higher or lower than it is elsewhere, in tiles, a tunnel leads away from it at a slant.
const RAMP := 0.8


# The way to a single place that somebody has to get to.
class Errand:
	var place: Vector2
	var way: DistanceField
	var changes: int  # Terrain.changes() as it was when the way was worked out
	var ticks_ago := 0
	# And for how many ticks nobody has asked for it.
	var unasked_for := 0


# A place where food is heaped up, on the floor, in tiles, and how much of the colony's food lies
# there.
class Store:
	var place: Vector2
	var food := 0.0
	# What each crumb of the heap is of (Crumb.Kind), and for how long it has been lying there, in seconds.
	var kinds := PackedByteArray()
	var ages := PackedFloat32Array()
	# The drops of resin that somebody has stuck to the wall here (Resin): how much of each is left, from 0 to 1.
	var resin := PackedFloat32Array()
	# Where the floor under it is, and how far that goes on to both sides of it, in tiles. And what
	# that was worked out for: Terrain.changes().
	var foot := Vector2.ZERO
	var room := 0.0
	var known_for := -1
	# How many crumbs the player has laid here since this was no longer, or not yet, the store where everything goes (Hoarding).
	var yours := 0
	# For how much longer nobody carries them over to the store where everything goes, in seconds, so that there is time to fetch the next.
	var left_alone := 0.0

	func _init(at: Vector2) -> void:
		place = at

	# So many crumbs lie here. If food has come or gone in any other way than in somebody's jaws, as at the
	# start or when the worm has been here, this puts right what they are of.
	func tidy(count: int) -> void:
		while kinds.size() < count:
			lay(Crumb.kept(kinds.size()))
		if kinds.size() > count:
			kinds.resize(count)
			ages.resize(count)

	func lay(kind: Crumb.Kind) -> void:
		kinds.append(kind)
		ages.append(0.0)

	# Whether there is anything in it that goes bad.
	func has_fresh() -> bool:
		for kind in kinds:
			if Crumb.is_fresh(kind as Crumb.Kind):
				return true
		return false

	# Somebody takes one: what is fresh first, and of that the oldest, before it goes bad.
	func take() -> Crumb.Kind:
		return remove(_first()) if not kinds.is_empty() else Crumb.Kind.GRASS_SEED

	# What that one is of.
	func next() -> Crumb.Kind:
		return kinds[_first()] as Crumb.Kind if not kinds.is_empty() else Crumb.Kind.GRASS_SEED

	func _first() -> int:
		var first := kinds.size() - 1
		var oldest := -1.0
		for i in range(kinds.size()):
			if Crumb.is_fresh(kinds[i] as Crumb.Kind) and ages[i] > oldest:
				oldest = ages[i]
				first = i
		return first

	# The last one comes to lie where this one was.
	func remove(index: int) -> Crumb.Kind:
		var kind := kinds[index] as Crumb.Kind
		kinds[index] = kinds[-1]
		ages[index] = ages[-1]
		kinds.resize(kinds.size() - 1)
		ages.resize(ages.size() - 1)
		return kind


var terrain: Terrain

# Where a colony living here stores its food and has its brood, in tiles, and its queen.
# The entrances are openings in the top of the ground.
#
# There can be more stores than that (§4.5): where the player has put a crumb down in a chamber
# of its own. The first of `stores` is the granary.
var granary := Vector2.ZERO
var stores: Array[Store] = []
# The one that everybody brings food to, or null for whichever is nearest. And the one that the player has chosen for that, or null (Hoarding).
var main_store: Store
var chosen_store: Store
# Where meat lies, beside the brood (Foods): one place, and any that the brood has moved away from.
var larders: Array[Store] = []
# The one that the player has chosen for that, or null as long as it lies beside the brood. And whether meat can be kept there now: then it is where everybody brings it, or else null (Hoarding).
var chosen_larder: Store
var main_larder: Store
var nursery := Vector2.ZERO
# Whether the player has chosen where that is (Brood). Then the workers do not move it any deeper.
var is_nursery_yours := false
var queen: Queen
# The way to the granary from everywhere an ant can stand (DESIGN.md §6.3). Every
# entrance has the way out by it. Null until build_ways(): a nest with no colony does
# without.
var way_in: DistanceField
# And the way to the middle of the nursery.
var way_to_brood: DistanceField
# Whether there is alarm anywhere in here that ants react to, where it comes from, in tiles,
# and the way there (Alarm). Null while there is none. If it comes from outside, that is by
# this entrance.
var is_alarmed := false
var alarm_place := Vector2.ZERO
var alarm_entrance: Entrance
var way_to_alarm: DistanceField
# The way to the head of a worm that is in here, and away from it (Raids). Else null.
var way_to_worm: DistanceField
# Ants of the other colony that are in here, in the order in which they came (Rivals). They are none of `ants`, because they do not live here. And the way to the nearest of them that somebody is after.
var visitors: Array[Ant] = []
var way_to_visitors: DistanceField
# Whether there are any, or anybody is still after them (Brawl).
var is_disturbed := false
# The spoil that lies about, by the bites it was dug in, the oldest first (§4.3), and the
# way to the first of those. Null if there is none, and until the next time that ways are
# built.
var spoil: Array[Hauling.Pile] = []
# Where walls are being built and places filled up, and whether there is too little earth for it, so that some has to be dug (Walling).
var sites: Array[Walling.Site] = []
var needs_earth := false
# How many of the cells that take_dirt took last were clay.
var clay_taken := 0
var way_to_spoil: DistanceField
# Whether there are as many ants as the nest has room for (Digging). World says so.
var is_crowded := false
# And whether there will still be when all the loose dirt has been carried out. Only then does
# more digging help.
var needs_room := false
# An ant that is hungrier than this, as a share, has other things to do than to dig or to haul. And
# whether there is not a single crumb left in any store (Eating).
var hungry_from := 0.0
var is_out_of_food := false
# Whether there is a piece of meat in any larder (Foods).
var has_meat := false
# Whether a seed has sprouted in a store that larvae can eat instead of that (Waste).
var has_sprout := false
# How many crumbs there are for the ants and the larvae. The last one is for the queen if she is
# hungry: without her there is no colony.
var crumbs_to_spare := 0
# The way to the nearest store that has a crumb in it, for whoever wants one: `way_in`, as long as
# there are crumbs in all of them. What it was worked out from, that way and those stores, and how
# many ticks ago.
var way_to_food: DistanceField
var _food_way_from := []
var _food_way_age := 0
# How much food there is in a crumb, where ants stop at the edge of the heap (heap_edge). Else 0.
var crumb_size := 0.0
# Whether somebody should bring the queen a crumb, whether that is because she is hungry and not only
# because she is to lay, and who is on her way to her: her id, or -1.
var is_queen_due := false
var is_queen_hungry := false
var queen_nurse_id := -1
# How many ants go out now, as a share of what they do by day (Daytime).
var outings := 1.0
# Whether it is winter, and nobody goes out at all (Seasons).
var is_winter := false
# How cold it is in every part of it (Frost), or null.
var frost: Frost
# From where to where on the nursery's floor ants sit in winter, in tiles from the left (Wintering).
var huddle := Vector2.ZERO
# The larvae that somebody should feed, the hungriest first (Nursing).
var wards: Array[Colony.Larva] = []
# Whether all the beds are taken (Brood.room_in). And where they are, from the middle outward,
# with what that was worked out for.
var is_nursery_full := false
var beds := PackedVector2Array()
var beds_for := Vector3.INF
# The beds that there are in any chamber, by the middle of it, as long as nothing changes on which that depends (Brood).
var beds_at: Dictionary[Vector2, PackedVector2Array] = {}
var beds_at_for := PackedVector2Array()
# What nursery_floor() has found out.
var _nursery_floor := Vector2.ZERO
var _nursery_floor_for := Vector3.INF
# The nest's plan, as digging goes by it, and what is being dug at the moment: the bites
# that are left of it, the next first, and the way to that one.
var layout: Digging.Layout
var bites: Array[Digging.Bite] = []
var way_to_bite: DistanceField
# The way to whatever has died in the nest and is still to be brought to a store. Null if there is
# nothing, or if it has not been worked out yet.
var way_to_remains: DistanceField
# Seeds that still lie buried. Dug up, they are among the remains.
var buried: Array[Remains] = []
# The tunnel that the player has dug last, for as long as nobody has gone on with it. Or null.
var begun: Digging.Begun
# Where tunnels have been closed and not opened again yet, the first first (Closing).
var plugs: Array[Closing.Plug] = []
# Where worms have dug through whole ground (Raids): the middle of each bite, in tiles, and how far it went to all sides. So one knows later which tunnels are theirs (Closing).
var worms_bites := PackedVector3Array()
# Whether that has been noted from the beginning. In a colony that was kept before v0.11.7 it has not (recall_worms).
var notes_worms := false
# Hollows in the ground that nobody has dug into yet (§4.7). x and y are the middle of each, in
# tiles, and z is how large it is, in square tiles. Until then no way leads there, and they are
# no room for anybody.
var pockets: Array[Vector3] = []
# How often all the ways have been built, and terrain.changes() as it was when the last
# change was noticed.
var ways_built := 0
var _ways_changes := 0
# How many ways are out of date, because something has been dug since, and which of them
# was built last (_build_next_way).
var _ways_outdated := 0
var _last_way := 0
# terrain.cells_opened_at_top as it was when entrances were last looked for.
var _top_cells_opened := 0
var _errands: Array[Errand] = []
# Where it is written down what has been dug, for the end. Null if nobody lives here.
var chronicle: Chronicle
# The gardens that ants grow here (Garden), and who looks after them. And whether everybody lives on what grows there, as leaf-cutters do.
var plots: Array[Garden.Plot] = []
var garden: Garden
var lives_on_fungus := false
# Whether there are any tiny ones, who look after the garden and the brood (Colony.count_castes).
var has_gardeners := false
# How likely an idle worker is to go out for leaves by herself after a rest (Harvest).
var calls_for_leaves := 0.0
# And whether nobody has time for roofs and small stones because of that.
var has_urgent_work := false
# Where aphids' eggs lie that ants have brought in (Aphids).
var egg_heaps: Array[Aphids.Heap] = []


func _init(nest_terrain: Terrain) -> void:
	super(SceneId.NEST)
	terrain = nest_terrain


# Works out the ways out and to the granary for ants that move as `movement` has it.
func build_ways(movement: Movement) -> void:
	for entrance in entrances:
		entrance.way = _way_out_by(entrance, movement)
	way_in = way_to_store(movement)
	way_to_food = way_in  # Until somebody has looked where there is any (look_for_food).
	_food_way_from = []
	way_to_brood = way_to(nursery, movement)
	way_to_spoil = _way_to_dirt(movement)
	way_to_bite = _way_to_next_bite(movement)
	ways_built += 1
	_ways_changes = terrain.changes()
	_ways_outdated = 0


# The way to the store that everything goes to, or to the nearest if there is none like that.
func way_to_store(movement: Movement) -> DistanceField:
	var places := PackedVector2Array()
	for store in stores:
		if main_store == null or store == main_store:
			places.append(store.place)
	return DistanceField.to_any(terrain, places, movement.step_across_reach, movement.step_cost())


# Notes down in which stores there is a crumb, on every tick, and works out the way there again when
# that has changed, though not more often than once in so many ticks.
func look_for_food(movement: Movement) -> void:
	if lives_on_fungus:
		has_meat = garden.to_spare > 0
		crumbs_to_spare = garden.to_spare - (1 if is_queen_hungry else 0)
		is_out_of_food = crumbs_to_spare <= 0
		var plot := garden.plot_with_fungus(self, granary)
		way_to_food = way_to_place(plot.place, movement) if plot != null else way_in
		return
	var there: Array = [way_in]
	crumbs_to_spare = -1 if is_queen_hungry else 0
	for i in range(stores.size()):
		crumbs_to_spare += floori(stores[i].food / crumb_size)
		if stores[i].food >= crumb_size:
			there.append(i)
	is_out_of_food = there.size() == 1
	has_meat = has_sprout or (garden != null and garden.to_spare > 0) or larders.any(func(larder: Store) -> bool: return larder.food >= crumb_size)
	_food_way_age += 1
	if is_out_of_food or there.size() == stores.size() + 1:
		way_to_food = way_in
		_food_way_from = there
	elif there != _food_way_from and (_food_way_age >= ERRAND_TICKS or way_to_food == null):
		var places := PackedVector2Array()
		for i: int in there.slice(1):
			places.append(stores[i].place)
		way_to_food = DistanceField.to_any(terrain, places, movement.step_across_reach, movement.step_cost())
		_food_way_from = there
		_food_way_age = 0


# The store that is nearest to a place as the crow flies.
func store_near(place: Vector2) -> Store:
	var nearest := stores[0]
	for store in stores:
		if store.place.distance_to(place) < nearest.place.distance_to(place):
			nearest = store
	return nearest


# How far the heap in a store reaches from its middle, in tiles. It cannot be any wider than the
# floor that it lies on.
func heap_edge(store: Store) -> float:
	return minf(CRUMB_WIDTH * sqrt(store.food / crumb_size), _foot_of(store).room) if crumb_size > 0.0 else 0.0


# The same store, with what is under it as the ground is now.
func _foot_of(store: Store) -> Store:
	if store.known_for != terrain.changes():
		store.known_for = terrain.changes()
		store.foot = floor_below(store.place)
		store.room = floor_beside(store.foot)
	return store


# Whether an ant has got to the edge of a heap, on the floor beside it. With `for_food` it wants a
# crumb, so that there has to be one.
func is_at_heap(ant: Ant, for_food := false) -> bool:
	if crumb_size <= 0.0 or ant.normal.y > -0.7:
		return false
	var store := store_near(ant.position)
	return (not for_food or store.food >= crumb_size) and is_at_store(ant, store)


# The same with one particular heap.
func is_at_store(ant: Ant, store: Store) -> bool:
	if crumb_size <= 0.0 or ant.normal.y > -0.7:
		return false
	var foot := _foot_of(store).foot
	return absf(ant.position.y - foot.y) <= HEADROOM and absf(ant.position.x - foot.x) <= heap_edge(store) + STANDS_BESIDE


# Whether an ant stands on the same floor as this place is on.
func is_on_floor_of(ant: Ant, place: Vector2) -> bool:
	return ant.normal.y < -0.7 and absf(ant.position.y - place.y) <= HEADROOM * 2.0


# The food of the colony is one pool. What ants eat comes out of all stores alike.
func share_out(food: float) -> void:
	var heaped := 0.0
	for store in stores:
		heaped += store.food
	for store in stores:
		store.food = store.food * food / heaped if heaped > 0.0 else food / stores.size()


# How far the floor goes on to the left (x) and to the right (y) of a place on it, in tiles from
# the left of the map: up to a wall, a hole or a step.
#
# That goes up and down with it, and where a tunnel leads away from it at a slant its ramp counts as floor as well. With `varies` it ends where it has got so much higher or lower than here.
func floor_ends(place: Vector2, varies := INF) -> Vector2:
	return Vector2(_end_of_floor(place, -1.0, varies), _end_of_floor(place, 1.0, varies))


# Where something can lie that is to lie at `x` on the same floor as this place: there, or if the floor is a ramp by then, at its foot.
func lies_at(place: Vector2, x: float) -> Vector2:
	var at := place
	while absf(x - at.x) > 0.001:
		var next := Vector2(move_toward(at.x, x, FLOOR_STEP), place.y - HEADROOM)
		if terrain.is_solid(terrain.cell_at(next)):
			break
		var ground := floor_below(next)
		if ground.y - place.y > RAMP:
			break
		at = ground
	return at


func _end_of_floor(place: Vector2, way: float, varies: float) -> float:
	var at := place
	while absf(at.x - place.x) < LONGEST_FLOOR:
		var next := at + Vector2(way * FLOOR_STEP, -HEADROOM)
		if terrain.is_solid(terrain.cell_at(next)):
			break
		var ground := floor_below(next)
		if absf(ground.y - at.y) > HEADROOM or absf(ground.y - place.y) > varies:
			break
		at = ground
	return at.x


func way_to(place: Vector2, movement: Movement) -> DistanceField:
	return DistanceField.to(terrain, place, movement.step_across_reach, movement.step_cost())


# The way to any single place, such as one where a larva has been put down. It is kept for
# whoever asks again.
func way_to_place(place: Vector2, movement: Movement) -> DistanceField:
	for errand in _errands:
		if errand.place.distance_to(place) > 0.05:
			continue
		if errand.changes != terrain.changes() and errand.ticks_ago >= ERRAND_TICKS:
			_plan(errand, movement)
		errand.unasked_for = 0
		return errand.way
	if _errands.size() >= MOST_ERRANDS:
		# The one that nobody has asked for the longest time is forgotten. Until v0.14 there were only eight, and always the first was forgotten. When
		# ten nurses set out for ten larvae each of them had to find its way anew on every tick, and that stopped the game for a tenth of a second.
		var idlest := 0
		for i in range(1, _errands.size()):
			idlest = i if _errands[i].unasked_for > _errands[idlest].unasked_for else idlest
		_errands.remove_at(idlest)
	var errand := Errand.new()
	errand.place = place
	_plan(errand, movement)
	_errands.append(errand)
	return errand.way


func _plan(errand: Errand, movement: Movement) -> void:
	errand.way = way_to(errand.place, movement)
	errand.changes = terrain.changes()
	errand.ticks_ago = 0


# The ground straight below a place in the open, to within a small part of a cell.
func floor_below(place: Vector2) -> Vector2:
	return terrain.ground_below(place)


# The floor of the nursery. In winter every ant asks for it on every tick.
func nursery_floor() -> Vector2:
	var key := Vector3(nursery.x, nursery.y, terrain.changes())
	if _nursery_floor_for != key:
		_nursery_floor_for = key
		_nursery_floor = floor_below(nursery)
	return _nursery_floor


# --- Falling ----------------------------------------------------------------------------------------

# Where something gets to in a small step that is let go of at this place in the open, or that very place if it lies there: straight down, or down along whatever is
# steeper than it is wide. On its way it keeps clear of the walls.
func next_down(place: Vector2) -> Vector2:
	var cell := 1.0 / terrain.cells_per_tile
	var is_open := func(at: Vector2) -> bool: return not terrain.is_solid(terrain.cell_at(at))
	if is_open.call(place + Vector2(0.0, cell * 0.5)):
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
	var way := _off_the_ledge(terrain.cell_at(place))
	if way == 0:
		return place
	return place + Vector2(signi(way) * cell, cell * 0.5 if absi(way) == 1 else 0.0)


# How far it is from this cell to where it goes further down, in cells, below 0 to the left: no further than a ledge is wide on which nothing stays. 0 if it does not.
func _off_the_ledge(cell: Vector2i) -> int:
	var to_right := true
	var to_left := true
	for out in range(1, LEDGE + 1):
		to_right = to_right and not terrain.is_solid(cell + Vector2i(out, 0))
		if to_right and not terrain.is_solid(cell + Vector2i(out, 1)):
			return out
		to_left = to_left and not terrain.is_solid(cell + Vector2i(-out, 0))
		if to_left and not terrain.is_solid(cell + Vector2i(-out, 1)):
			return -out
	return 0


# One tick in which something falls like that. `falls` is how fast it is already, in tiles a second. Returns where it is then, and as z how fast: 0 if it has come to lie.
func tumble(place: Vector2, falls: float, dt: float) -> Vector3:
	falls += FALLS * dt
	var left := falls * dt
	while left > 0.0:
		var to := next_down(place)
		if to == place:
			return Vector3(place.x, place.y, 0.0)
		left -= place.distance_to(to)
		place = to
	return Vector3(place.x, place.y, falls)


# One tick of everything in here that is falling: insects that have been dropped in whole, and ants that have died on a wall. An insect falls again if the ground under it
# is dug away.
func let_things_fall(dt: float) -> void:
	for body in remains:
		if body.of != Remains.Of.INSECT and body.falls <= 0.0:
			continue
		var there := tumble(body.position, body.falls, dt)
		body.position = Vector2(there.x, there.y)
		body.falls = there.z
		if body.falls == 0.0 and body.of != Remains.Of.INSECT:
			body.position = floor_below(body.position)
		if body.falls == 0.0 and body.parts[0] != body.position:
			body.parts = [body.position]
			way_to_remains = null  # There is a way to it from now on.
	for piece in waste:
		if piece.falls > 0.0:
			var there := tumble(piece.place, piece.falls, dt)
			piece.falls = there.z
			piece.place = Vector2(there.x, there.y) if piece.falls > 0.0 else floor_below(Vector2(there.x, there.y))


# Where something small comes to lie in the end that is let go of at this place. Nothing stays on the wall of a shaft.
func rests_at(place: Vector2) -> Vector2:
	var cell := terrain.cell_at(place)
	var has_slid := false
	while cell.y < terrain.height - 1:
		if not terrain.is_solid(cell + Vector2i.DOWN):
			cell.y += 1
			continue
		var way := _off_the_ledge(cell)
		if way == 0:
			break
		cell += Vector2i(way, 1)
		has_slid = true
	return floor_below(terrain.cell_centre(cell) if has_slid else place)


# Something has been dug. Whatever lay there comes down.
func _let_fall_again() -> void:
	for i in range(loose_crumbs.size()):
		if _hangs(loose_crumbs[i]):
			loose_crumbs[i] = rests_at(loose_crumbs[i])
	for i in range(loose_meat.size()):
		if _hangs(loose_meat[i]):
			loose_meat[i] = rests_at(loose_meat[i])
	for piece in waste:
		if piece.falls == 0.0 and piece.of != Waste.Of.MOULD and _hangs(piece.place):
			piece.falls = JUST_FALLING
	for body in remains:
		if body.of != Remains.Of.WORM and body.of != Remains.Of.SEEDS and body.falls == 0.0 and _hangs(body.position):
			body.falls = JUST_FALLING


func _hangs(place: Vector2) -> bool:
	return not terrain.is_solid(terrain.cell_at(place + Vector2(0.0, 1.5 / terrain.cells_per_tile)))


# How far the floor goes on to both sides of a place on it, in tiles, before it ends at a
# wall or a hole on either.
func floor_beside(place: Vector2) -> float:
	var step := 0.2 / terrain.cells_per_tile
	var far := INF
	for side: float in [-1.0, 1.0]:
		var away := 0.0
		# Never further than any floor goes. On top of the ground outside there is no wall anywhere: until v0.11 the game stood still for ever there.
		while away < LONGEST_FLOOR and not terrain.is_solid(terrain.cell_at(place + Vector2(side * away, -0.1))) \
				and terrain.is_solid(terrain.cell_at(place + Vector2(side * away, step * 2.0))):
			away += step
		far = minf(far, away)
	return far


# The way to the next bite that there is anything left to dig of. Those that somebody else
# has taken meanwhile are left out.
func _way_to_next_bite(movement: Movement) -> DistanceField:
	while not bites.is_empty() and terrain.soil_within(bites[0].centre, bites[0].radius, bites[0].half_height).is_empty():
		plugs.erase(bites.pop_front().plug)
	if bites.is_empty():
		return null
	if bites[0].plug != null:
		# From either side of it.
		return DistanceField.to_either(terrain, bites[0].plug.ends, movement.step_across_reach, movement.step_cost())
	return DistanceField.to(terrain, bites[0].centre, movement.step_across_reach, movement.step_cost(), true)


# Makes the opening in the top of the ground around `x` an entrance, and returns it. Null
# if the ground is closed there.
func open_entrance(x: float) -> Entrance:
	if Surface.rims_at(terrain, x).size() != 2:
		return null
	var entrance := Entrance.new(entrances.size(), x)
	entrances.append(entrance)
	_measure(entrance)
	return entrance


# Makes every opening an entrance that is not one yet, from left to right, and returns
# the new ones. Those there are already may have been dug wider since.
func look_for_entrances() -> Array[Entrance]:
	_top_cells_opened = terrain.cells_opened_at_top
	var opened: Array[Entrance] = []
	for entrance in entrances:
		_measure(entrance)
	for opening in Surface.openings(terrain):
		if not entrances.any(func(entrance: Entrance) -> bool: return entrance.x >= opening.x and entrance.x <= opening.y):
			opened.append(open_entrance((opening.x + opening.y) / 2.0))
	return opened


# Looks how wide an entrance is at the top.
func _measure(entrance: Entrance) -> void:
	var rims := Surface.rims_at(terrain, entrance.x)
	entrance.radius = maxf(rims[0]["point"].distance_to(rims[1]["point"]) / 2.0, Entrance.SMALLEST_RADIUS)


# An entrance falls in: earth fills the shaft right below the top. Only a hollow is left of it. Whoever wants to use it has
# to dig it open again.
#
# The tunnel of a worm often runs into another shaft not far below the top. Until v0.11.7 that one was filled with earth as well, and in three of sixteen nests nobody got in or out any more. So the earth goes only as far
# down as every other entrance still leads where it did. If the two are one right from the top it cannot fall in. One that leads nowhere any more (Closing.shut) can always. Returns which cells are full of earth now.
func cave_in(entrance: Entrance, leads_nowhere := false) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var rows := _rows_of_shaft(entrance, LONGEST_FLOOR if leads_nowhere else WIDEST_SHAFT)
	if not leads_nowhere:
		var joined := Closing.joined_to_brood(self)
		var to_keep := entrances.filter(func(other: Entrance) -> bool: return other != entrance and not other.is_fallen_in and Closing.is_joined(joined, Closing.hole_of(other), self))
		while rows.size() >= FEWEST_ROWS:
			var without := Closing.joined_to_brood(self, null, terrain.marked(rows))
			if to_keep.all(func(other: Entrance) -> bool: return Closing.is_joined(without, Closing.hole_of(other), self)):
				break
			rows.resize(floori(rows.size() * 0.75))
		if rows.size() < FEWEST_ROWS:
			return cells
	for row in rows:
		cells.append_array(row)
	forget_dirt(cells)
	terrain.fill_cells(cells)
	entrance.is_fallen_in = true
	entrance.cleared = 0.0
	return cells


# The open cells of the shaft below an entrance where the earth comes down, row by row from the top: it may lean. It ends where it gets wider than so many tiles: that is a chamber, or another shaft that it runs into.
func _rows_of_shaft(entrance: Entrance, widest: float) -> Array[Array]:
	var rows: Array[Array] = []
	var first := terrain.cell_at(Vector2(entrance.x, 0.0)).x
	var last := first
	for y in range(floori((FALLS_IN_TO + ROUND_IT) * terrain.cells_per_tile) + 1):
		var row: Array[Vector2i] = []
		var x := first
		while x <= last or (not row.is_empty() and row[-1].x == x - 1):
			if not terrain.is_solid(Vector2i(x, y)):
				if row.is_empty():
					while not terrain.is_solid(Vector2i(x - 1, y)):
						x -= 1
				row.append(Vector2i(x, y))
			x += 1
		if row.is_empty() or row[-1].x - row[0].x >= widest * terrain.cells_per_tile:
			break
		first = row[0].x
		last = row[-1].x
		if y >= floori((FALLS_IN_FROM - ROUND_IT) * terrain.cells_per_tile):
			rows.append(row)
	return rows


# Every ant that is in here, whether it lives here or not.
func everybody() -> Array[Ant]:
	return ants if visitors.is_empty() else ants + visitors


# Whether an ant is where the earth would fall.
func is_anybody_in_shaft(entrance: Entrance) -> bool:
	return everybody().any(func(ant: Ant) -> bool: return ant.position.y <= FALLS_IN_TO + 1.0 and absf(ant.position.x - entrance.x) <= FALLS_IN_TO)


# Whether one that has fallen in has been dug open again.
func is_open_again(entrance: Entrance) -> bool:
	var rims := Surface.rims_at(terrain, entrance.x)
	return rims.any(func(rim: Dictionary) -> bool: return way_in.distance_from(rim["square"], rim["index"]) < INF)


# The rim of an entrance on one side: the left one for a `side` below 0, or else the
# right one. In tiles.
func rim_toward(entrance: Entrance, side: float) -> Vector2:
	var rims := Surface.rims_at(terrain, entrance.x)
	return rims[0 if side < 0.0 else rims.size() - 1]["point"]


# The entrance that an ant has the shortest way to. The first of all if it cannot get to
# any.
func nearest_entrance(ant: Ant) -> Entrance:
	var nearest := entrances[0]
	for entrance in entrances:
		if distance_to(entrance, ant) < distance_to(nearest, ant):
			nearest = entrance
	return nearest


# How far an ant has to crawl to an entrance, in tiles. INF if there is no way.
func distance_to(entrance: Entrance, ant: Ant) -> float:
	return entrance.way.distance_from(ant.square, ant.segment_index)


# Where an ant smells and lays scent: a little off the ground it is on. The ground
# itself can be the edge of a tile that is not open.
static func nose_of(ant: Ant) -> Vector2:
	return ant.position + ant.normal * NOSE_HEIGHT


func nose_place(ant: Ant) -> Vector2:
	return nose_of(ant)


# Unless that is in the ground, because it stands right at a wall.
func jaws_place(ant: Ant) -> Vector2:
	var ahead := nose_of(ant) + ant.along() * JAWS_AHEAD
	return nose_of(ant) if terrain.is_solid(terrain.cell_at(ahead)) else ahead


# In the nest it falls to the floor.
func drop_crumb(place: Vector2, kind := Crumb.Kind.GRASS_SEED, is_yours := false) -> void:
	super(rests_at(place), kind, is_yours)


func drop_meat(place: Vector2) -> void:
	loose_meat.append(rests_at(place))


# The way out by an entrance. If the ground is closed there it leads nowhere.
func _way_out_by(entrance: Entrance, movement: Movement) -> DistanceField:
	return way_out_by(entrance, movement)


# The same, and with `goes_through_dirt` as if no loose dirt lay about.
func way_out_by(entrance: Entrance, movement: Movement, goes_through_dirt := false) -> DistanceField:
	var way := DistanceField.out_at(terrain, entrance.x, movement.step_across_reach, movement.step_cost(), goes_through_dirt)
	return way if way != null else DistanceField.nowhere(terrain, movement.step_across_reach)


# Where a shaft has been filled up right to the top (Walling) there may be ground now in the middle of a hole. Then that goes on beside it, where it is still open. If nothing of it is left it has
# fallen in. Until v0.14 it stayed where it was, without any way to it, and no ant knew what to do any more.
func _follow_holes() -> void:
	for entrance in entrances:
		if entrance.is_fallen_in or not Surface.rims_at(terrain, entrance.x).is_empty():
			continue
		var beside := INF
		for opening in Surface.openings(terrain):
			var middle := (opening.x + opening.y) / 2.0
			var is_taken := entrances.any(func(other: Entrance) -> bool: return other != entrance and other.x >= opening.x and other.x <= opening.y)
			if opening.y >= entrance.x - entrance.radius and opening.x <= entrance.x + entrance.radius and not is_taken and absf(middle - entrance.x) < absf(beside - entrance.x):
				beside = middle
		if beside < INF and Surface.rims_at(terrain, beside).size() == 2:
			entrance.x = beside
			_measure(entrance)
		else:
			entrance.is_fallen_in = true


# DESIGN.md §3.3 step 4: builds the ways again if the terrain has changed since. Returns
# the entrances that this has opened.
#
# One way is built on a tick, so that no tick takes long. Until its turn comes each goes on
# as it was, which is right everywhere but where something was dug. There an ant waits for
# the few ticks that it takes.
func update_ways(movement: Movement) -> Array[Entrance]:
	var opened: Array[Entrance] = []
	if ways_built == 0:
		return opened  # Nobody lives here.
	for errand in _errands:
		errand.ticks_ago += 1
		errand.unasked_for += 1
	if terrain.changes() != _ways_changes:
		_ways_changes = terrain.changes()
		_follow_holes()
		if terrain.cells_opened_at_top != _top_cells_opened:
			opened = look_for_entrances()
			for entrance in opened:
				entrance.way = _way_out_by(entrance, movement)
		_ways_outdated = entrances.size() + OTHER_WAYS
		way_to_remains = null
		_look_for_finds()
		_let_fall_again()
	# First those that somebody is waiting for.
	var plug := _plug_without_way()
	if way_to_bite == null and not bites.is_empty():
		way_to_bite = _way_to_next_bite(movement)
	elif plug != null:
		plug.way_there = DistanceField.to_either(terrain, plug.ends, movement.step_across_reach, movement.step_cost())
		plug.known_for = _ways_changes
	elif way_to_spoil == null and has_dirt_to_fetch():
		way_to_spoil = _way_to_dirt(movement)
	elif way_to_remains == null and not remains.is_empty():
		var places := PackedVector2Array()
		for body in remains:
			places.append_array(body.parts)
		way_to_remains = DistanceField.to_any(terrain, places, movement.step_across_reach, movement.step_cost())
	elif _ways_outdated > 0:
		_build_next_way(movement)
	return opened


# A closed tunnel to which nobody knows the way in the nest as it is now, or null.
func _plug_without_way() -> Closing.Plug:
	for plug in plugs:
		if plug.known_for != _ways_changes:
			return plug
	return null


# Seeds that somebody has dug up are there for everybody. It is enough to have come upon their edge.
func _look_for_finds() -> void:
	for i in range(buried.size() - 1, -1, -1):
		var find := buried[i]
		for k in range(FIND_SIDES):
			if not terrain.is_solid(terrain.cell_at(find.position + Vector2.from_angle(TAU * k / FIND_SIDES) * FIND_REACH)):
				buried.remove_at(i)
				remains.append(find)
				# They fall to where one can get at them.
				find.parts = [find.position]
				break


# Notes a hollow, given by any place in it.
func note_pocket(place: Vector2) -> void:
	var cells := terrain.hollow_around(place).size()
	pockets.append(Vector3(place.x, place.y, float(cells) / (terrain.cells_per_tile * terrain.cells_per_tile)))


# The same for what is left open among these cells (Terrain.cells_joined_to) once an entrance has fallen in: the rest of its shaft, if that went on further down.
func note_hollow(cells: PackedByteArray) -> void:
	var rows := {}
	for i in range(cells.size()):
		if cells[i] == 1:
			var cell := Vector2i(i % terrain.width, floori(float(i) / terrain.width))
			if not terrain.is_solid(cell) and terrain.cell_centre(cell).y > FALLS_IN_FROM:
				if not rows.has(cell.y):
					rows[cell.y] = [] as Array[int]
				rows[cell.y].append(cell.x)
	if rows.is_empty():
		return
	# Halfway down, and there in the middle: closer to its own walls than to any others.
	var across: Array[int] = rows[rows.keys()[floori(rows.size() / 2.0)]]
	note_pocket(terrain.cell_centre(Vector2i(across[floori(across.size() / 2.0)], rows.keys()[floori(rows.size() / 2.0)])))


# A worm has bitten through the ground here, and that has opened so many cells. Where it came through a chamber or another tunnel there was hardly anything left to open, and that is none of its own.
func note_worms_bite(place: Vector2, radius: float, opened: int) -> void:
	if opened >= Raids.BITE_EVERY * radius * terrain.cells_per_tile * terrain.cells_per_tile:
		worms_bites.append(Vector3(place.x, place.y, radius))


# In a colony from before that was noted, one still knows it of the holes that a worm has made: those without a wall around them say so, and of any other the chronicle says when it was dug.
func recall_worms(from: Chronicle) -> void:
	notes_worms = true
	for entrance in entrances:
		entrance.made_by_worm = entrance.is_worms or (from != null and from.was_worm_there(from.dug_at(terrain.cell_at(Vector2(entrance.x, 0.0)), terrain.width)))


# A hollow that somebody has dug into is part of the nest from then on.
func _look_for_pockets() -> void:
	for i in range(pockets.size() - 1, -1, -1):
		var wall := Surface.nearest(terrain, Vector2(pockets[i].x, pockets[i].y))
		if way_in.distance_from(wall["square"], wall["index"]) < INF:
			pockets.remove_at(i)


# How much open ground belongs to the nest, in square tiles.
func open_area() -> float:
	var area := terrain.open_area()
	for pocket in pockets:
		area -= pocket.z
	return area - dirt_area()


# How much of the open ground is full of loose dirt, in square tiles. That is no room for
# anybody.
func dirt_area() -> float:
	var cells := 0
	for pile in spoil:
		cells += pile.cells.size()
	return float(cells) / (terrain.cells_per_tile * terrain.cells_per_tile)


# The way to where loose dirt begins. What is left over in the middle of a tunnel is in
# nobody's way, and is fetched where it lies. Null if there is none at all.
func _way_to_dirt(movement: Movement) -> DistanceField:
	for pile in spoil:
		if pile.is_yours:
			continue
		if spoil.any(func(other: Hauling.Pile) -> bool: return other.is_yours):
			return way_to(pile.place, movement)  # The nearest may be some that nobody is to touch.
		var way := DistanceField.to_dirt(terrain, movement.step_across_reach, movement.step_cost(), _where_dirt_is_in_the_way())
		return way if way != null else way_to(pile.place, movement)
	return null


# On the floor of the nursery, and where a garden grows. While loose dirt lay there nobody got to the larvae behind it, and with a lot of dirt everywhere in the nest it lay there for many minutes: until
# v0.13 whatever was nearest was carried out first.
func _where_dirt_is_in_the_way() -> Array[Rect2]:
	var areas: Array[Rect2] = [Rect2(nursery.x - Brood.ALONG_THE_FLOOR, nursery.y - Brood.ON_THE_FLOOR, Brood.ALONG_THE_FLOOR * 2.0, Brood.ON_THE_FLOOR * 2.0)]
	for plot in plots:
		if not plot.tufts.is_empty():
			areas.append(Rect2(plot.tufts[0].place.x - BESIDE_GARDEN, plot.place.y - Brood.ON_THE_FLOOR, plot.tufts[-1].place.x - plot.tufts[0].place.x + BESIDE_GARDEN * 2.0, Brood.ON_THE_FLOOR * 1.5))
	return areas


# Whether loose dirt cuts an ant off from the stores or from the way out. Then nothing is more
# urgent than to clear it away. The same if it lies between an ant and the brood (since v0.14):
# whoever has the food cannot bring any to the queen and the larvae then. In one winter, when
# nobody carries dirt out, a queen starved a few tiles from a full store.
func is_cut_off(ant: Ant) -> bool:
	if spoil.is_empty() or not ant.is_on_surface():
		return false
	# In winter nobody wants to get out, and it is closed on purpose.
	return way_in.distance_from(ant.square, ant.segment_index) == INF or (not is_winter and distance_to(nearest_entrance(ant), ant) == INF) \
		or (way_to_brood != null and way_to_brood.distance_from(ant.square, ant.segment_index) == INF)


# Whether the brood cannot stay at a place: it is under water, or it is getting too cold.
func is_unfit(place: Vector2) -> bool:
	return terrain.is_under_water(place) or (frost != null and frost.is_too_cold(place))


# Whether there is any loose dirt within reach of a place. What a young queen closes her shaft with counts only if `counts_shaft`.
func has_dirt_near(place: Vector2, reach: float, counts_yours := true, counts_shaft := true) -> bool:
	for pile in spoil:
		if pile.place.distance_to(place) > reach + PILE_REACH or (pile.is_yours and not counts_yours) or (pile.is_in_shaft and not counts_shaft):
			continue
		for cell in pile.cells:
			if terrain.cell_centre(cell).distance_to(place) <= reach:
				return true
	return false


# How many cells of loose dirt there are within reach of a place.
func dirt_near(place: Vector2, reach: float) -> int:
	var count := 0
	for pile in spoil:
		if pile.place.distance_to(place) <= reach + PILE_REACH:
			for cell in pile.cells:
				count += 1 if terrain.cell_centre(cell).distance_to(place) <= reach else 0
	return count


# Whether the loose dirt that is nearest to a place is clay.
func is_clay_near(place: Vector2, reach: float) -> bool:
	if terrain.clay.is_empty():
		return false
	var found := false
	for pile in spoil:
		if pile.place.distance_to(place) > reach + PILE_REACH:
			continue
		for cell in pile.cells:
			var distance := terrain.cell_centre(cell).distance_to(place)
			if distance <= reach:
				reach = distance
				found = terrain.count_clay([cell] as Array[Vector2i]) > 0
	return found


# Takes so many cells of loose dirt away, those that are nearest to a place and no further than
# `reach` from it. Returns them.
#
# Workers do not touch what the player has put down for a purpose, unless `takes_yours`. And a young queen leaves in her shaft what she closes it with, unless `takes_shaft`.
func take_dirt(place: Vector2, count: int, reach: float, takes_yours := true, takes_shaft := true) -> Array[Vector2i]:
	var near: Array[Array] = []
	for pile in spoil:
		if pile.place.distance_to(place) > reach + PILE_REACH or (pile.is_yours and not takes_yours) or (pile.is_in_shaft and not takes_shaft):
			continue
		for cell in pile.cells:
			var distance := terrain.cell_centre(cell).distance_to(place)
			if distance <= reach:
				near.append([distance, near.size(), cell, pile])
	# The second number keeps those that are equally near in one order.
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var taken: Array[Vector2i] = []
	for entry: Array in near.slice(0, count):
		taken.append(entry[2])
		entry[3].cells.erase(entry[2])
	if not taken.is_empty():
		spoil = spoil.filter(func(pile: Hauling.Pile) -> bool: return not pile.cells.is_empty())
		clay_taken = terrain.count_clay(taken)
		terrain.clear_spoil(taken)
	return taken


# Whether there is any loose dirt for the workers.
func has_dirt_to_fetch() -> bool:
	return spoil.any(func(pile: Hauling.Pile) -> bool: return not pile.is_yours)


# In these cells there is no loose dirt any more: they have been filled, or are going to be.
func forget_dirt(cells: Array[Vector2i]) -> void:
	var are_gone := {}
	for cell in cells:
		are_gone[cell] = true
	for pile in spoil:
		pile.cells = pile.cells.filter(func(cell: Vector2i) -> bool: return not are_gone.has(cell))
	spoil = spoil.filter(func(pile: Hauling.Pile) -> bool: return not pile.cells.is_empty())
	way_to_spoil = null


# Puts loose dirt down around a place, as many cells of it as this, some of which are clay. Returns where it lies now.
func put_dirt(place: Vector2, count: int, clay_cells := 0) -> Array[Vector2i]:
	var cells := terrain.put_spoil(place, count)
	terrain.mark_clay(cells, clay_cells)
	_note_heap(place, cells)
	return cells


# There is loose dirt in these cells now, around a place. In a narrow shaft, or where there is a lot of it already, some of it can lie so far off that nobody there would find it as a part of this
# heap. Then there are several.
func _note_heap(place: Vector2, cells: Array[Vector2i]) -> void:
	while not cells.is_empty():
		var around := place
		var near := cells.filter(func(cell: Vector2i) -> bool: return terrain.cell_centre(cell).distance_to(around) < PILE_REACH)
		if not near.is_empty():
			spoil.append(Hauling.Pile.new(place, near))
		if near.size() == cells.size():
			return
		cells = cells.filter(func(cell: Vector2i) -> bool: return terrain.cell_centre(cell).distance_to(around) >= PILE_REACH)
		place = terrain.cell_centre(cells[floori(cells.size() / 2.0)])


# Every cell of loose dirt belongs to one heap, and nobody can carry off what belongs to none. In a colony that had been kept and taken up again that was so with most of it until
# v0.14: all heaps had got the cells of the last one. So here each cell gets back to a heap. Those that are lost make new ones, one for each tile of ground.
func put_dirt_in_order() -> void:
	var all := terrain.spoil_cells()
	var is_left := {}
	for cell in all:
		is_left[cell] = true
	for pile in spoil:
		pile.cells = pile.cells.filter(func(cell: Vector2i) -> bool: return terrain.cell_centre(cell).distance_to(pile.place) < PILE_REACH and is_left.erase(cell))
	spoil = spoil.filter(func(pile: Hauling.Pile) -> bool: return not pile.cells.is_empty())
	var new_ones := {}
	for cell in all:
		if not is_left.has(cell):
			continue
		var tile := Vector2i((Vector2(cell) / terrain.cells_per_tile).floor())
		if not new_ones.has(tile):
			new_ones[tile] = Hauling.Pile.new(Vector2(tile) + Vector2(0.5, 0.5), [] as Array[Vector2i])
			spoil.append(new_ones[tile])
		(new_ones[tile] as Hauling.Pile).cells.append(cell)


# Small pieces of ground that hang free since somebody has dug around them come down, as loose dirt. Returns places on what is open there now, no two of them closer
# together than so many tiles, for whoever draws it.
func let_pieces_fall(apart: float) -> Array[Vector2]:
	var places: Array[Vector2] = []
	for piece in terrain.take_loose_pieces():
		var lowest: Vector2i = piece[0]
		for cell: Vector2i in piece:
			var place := terrain.cell_centre(cell)
			if places.all(func(other: Vector2) -> bool: return other.distance_to(place) > apart):
				places.append(place)
			lowest = cell if cell.y > lowest.y else lowest
		var foot := rests_at(terrain.cell_centre(lowest)) - Vector2(0.0, 0.5 / terrain.cells_per_tile)
		if not put_dirt(foot, piece.size()).is_empty():
			places.append(foot)
	return places


# Builds one of the ways again. They take turns, and go on doing so when something else is
# dug before all have had theirs. So however much is dug, none is ever long out of date.
func _build_next_way(movement: Movement) -> void:
	_last_way = (_last_way + 1) % (entrances.size() + OTHER_WAYS)
	if _last_way < entrances.size():
		var entrance := entrances[_last_way]
		entrance.way = _way_out_by(entrance, movement)
	elif _last_way == entrances.size():
		way_in = way_to_store(movement)
		_look_for_pockets()
	elif _last_way == entrances.size() + 2:
		way_to_brood = way_to(nursery, movement)
	elif _last_way == entrances.size() + 1:
		way_to_spoil = _way_to_dirt(movement)
	else:
		way_to_bite = _way_to_next_bite(movement)
	_ways_outdated -= 1
	if _ways_outdated == 0:
		ways_built += 1


# What digging has opened: `cells`, in a bite around `centre`. It is reported, and what was
# in there is spoil from now on.
func _dug(ant: Ant, centre: Vector2, cells: Array[Vector2i], events: Array[SimEvent]) -> void:
	events.append(SimEvent.new(SimEvent.Type.TILE_DUG, id, centre, ant.id))
	if ant.is_steered:
		Digging.note_begun(self, centre, ant.is_through)
		# Whoever digs there does not want it any more.
		sites = sites.filter(func(site: Walling.Site) -> bool: return centre.distance_to(Geometry2D.get_closest_point_to_segment(centre, site.root, site.root + site.across * site.width)) > Walling.WALL_REACHES)
	_note_heap(centre, cells)
	if chronicle != null:
		chronicle.note_bite(cells, terrain.width)


# DESIGN.md §3.3 step 6: moves every ant in id order, and reports each dig
# bite that opened ground as a TILE_DUG event. Digging happens here rather than
# in a terrain step (§3.3 step 3) because the digging ant starts down into its
# own hole on the tick the hole opens.
#
# The one the player steers goes by the thumb. Any other that is off somewhere follows
# the way there, and those that are not are idle. Returns the ants that have got
# somewhere, to an entrance on their way out or to the granary: what they do there is
# up to World.
func update_ants(movement: Movement, foraging: Foraging, hauling: Hauling, digging: Digging, dt: float, rng: Rng,
		events: Array[SimEvent], closing: Closing = null) -> Array[Ant]:
	var arrived: Array[Ant] = []
	for ant in ants:
		if not ant.is_steered:
			if ant.state >= Ant.State.CARRYING_BROOD:
				continue  # Those are up to Brood and Defence.
			if ant.busy_left > 0.0:
				movement.amble(ant, terrain, 0.0, dt)
				continue
			if ant.state == Ant.State.HAULING_SPOIL:
				if _haul(ant, movement, foraging, hauling, dt, events):
					arrived.append(ant)
				continue
			if ant.state == Ant.State.DIGGING:
				_dig(ant, movement, foraging, digging, dt, events)
				continue
			if ant.state == Ant.State.CLEARING:
				_clear(ant, movement, foraging, dt, events)
				continue
			if ant.state != Ant.State.FORAGING and ant.state != Ant.State.RETURNING:
				foraging.idle(ant, self, movement, hauling, digging, dt, rng, closing)
				continue
			if is_winter and ant.state == Ant.State.FORAGING:
				ant.state = Ant.State.IDLE
				ant.stride_left = 0.0
				continue
			var way := entrance_of(ant).way if ant.state == Ant.State.FORAGING else way_in
			if (not plugs.is_empty() or not spoil.is_empty()) and ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF:
				# The player has closed the way, or there is loose dirt in it. It waits here, and may help to
				# open it again.
				ant.state = Ant.State.IDLE
				ant.stride_left = 0.0
				continue
			var was_at := ant.position
			if movement.follow(ant, terrain, way, dt) or (ant.state == Ant.State.RETURNING and (ant.carried == Ant.Carried.FOOD or ant.has_drunk) \
					and (is_at_heap(ant) if main_store == null else is_at_store(ant, main_store))):
				arrived.append(ant)
			foraging.lay_trail(ant, self, nose_of(ant), ant.position.distance_to(was_at))
			continue
		var before := ant.position
		_steer(ant, movement, dt, events)
		foraging.lay_trail(ant, self, nose_of(ant), ant.position.distance_to(before))
		if entrance_at(ant) != null and movement.is_going_out(ant, terrain):
			arrived.append(ant)
	for ant in visitors:
		if ant.is_steered:
			_steer(ant, movement, dt, events)
			if entrance_at(ant) != null and movement.is_going_out(ant, terrain):
				arrived.append(ant)
	return arrived


# The same for the queen, who has no place among the ants. What she digs is reported to the world that she lives in.
func lead(her: Ant, movement: Movement, dt: float, world: World) -> void:
	var events: Array[SimEvent] = []
	_steer(her, movement, dt, events)
	for event in events:
		world.pass_on(event)


# One tick of the ant that a thumb steers.
func _steer(ant: Ant, movement: Movement, dt: float, events: Array[SimEvent]) -> void:
	var dug := movement.step(ant, terrain, dt)
	if not dug.is_empty():
		_dug(ant, dug["centre"], dug["cells"], events)


# One tick in the life of an ant that carries spoil out: on its way to the entrance with a
# load, on its way to the next, or gathering it. Returns whether it is at the entrance.
func _haul(ant: Ant, movement: Movement, foraging: Foraging, hauling: Hauling, dt: float, events: Array[SimEvent]) -> bool:
	if ant.carried == Ant.Carried.SPOIL:
		if is_winter:
			hauling.press_into_wall(ant, self, foraging.stride, dt)  # Nobody goes out into the cold with it.
			return false
		if ant.is_on_surface() and distance_to(entrance_of(ant), ant) == INF:
			var nearest := nearest_entrance(ant)
			if distance_to(nearest, ant) == INF:
				hauling.press_into_wall(ant, self, foraging.stride, dt)
				return false
			ant.entrance_id = nearest.id  # The one that it wanted to go out by is closed.
		return movement.follow(ant, terrain, entrance_of(ant).way, dt)
	if not has_dirt_to_fetch():
		hauling.go_on(ant, self, foraging.stride)
	elif way_to_spoil == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
	elif ant.is_on_surface() and way_to_spoil.distance_from(ant.square, ant.segment_index) == INF:
		ant.state = Ant.State.IDLE  # It cannot get at it.
		ant.stride_left = 0.0
	elif movement.follow(ant, terrain, way_to_spoil, dt):
		var cleared := hauling.gather(ant, self, dt)
		if not cleared.is_empty():
			events.append(SimEvent.new(SimEvent.Type.SPOIL_TAKEN, id, cleared["place"], ant.id))
	return false


# One tick in the life of an ant that fetches food from something that has died in the nest.
func _clear(ant: Ant, movement: Movement, foraging: Foraging, dt: float, events: Array[SimEvent]) -> void:
	if remains.is_empty() or (ant.is_on_surface() and way_to_remains != null and way_to_remains.distance_from(ant.square, ant.segment_index) == INF):
		ant.state = Ant.State.IDLE
		ant.stride_left = foraging.stride
	elif way_to_remains == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
	elif movement.follow(ant, terrain, way_to_remains, dt):
		if not foraging.takes_from_remains(ant, self):
			way_to_remains = null  # They are gone. What is left lies somewhere else.
			ant.state = Ant.State.IDLE
			ant.stride_left = foraging.stride
		elif ant.carried == Ant.Carried.MEAT:
			events.append(SimEvent.new(SimEvent.Type.MEAT_CUT, id, ant.position, ant.id))


# One tick in the life of an ant that makes room: on its way to where the next bite goes,
# or digging there.
func _dig(ant: Ant, movement: Movement, foraging: Foraging, digging: Digging, dt: float, events: Array[SimEvent]) -> void:
	if bites.is_empty() or (ant.hunger() > hungry_from and bites[0].plug == null):
		ant.state = Ant.State.IDLE
		ant.stride_left = foraging.stride
	elif way_to_bite == null:
		movement.amble(ant, terrain, 0.0, dt)  # The way is worked out before the next tick.
	elif not plugs.is_empty() and ant.is_on_surface() and way_to_bite.distance_from(ant.square, ant.segment_index) == INF:
		ant.state = Ant.State.IDLE  # It is on neither side of what is to be dug.
		ant.stride_left = 0.0
	elif movement.follow(ant, terrain, way_to_bite, dt):
		var centre := bites[0].centre
		var was_closed := bites[0].plug != null
		var opened := digging.work(ant, self, movement, dt)
		if opened.is_empty():
			return
		_dug(ant, centre, opened, events)
		if was_closed:
			# The earth that closed a tunnel goes back into its walls. Otherwise the way would still
			# not be free.
			take_dirt(centre, opened.size(), PILE_REACH)


# The entrance at one of whose rims an ant is, or null. Its own, if two of them have been
# dug into one opening.
func entrance_at(ant: Ant) -> Entrance:
	if not ant.is_on_surface():
		return null
	if _is_at(entrance_of(ant), ant):
		return entrance_of(ant)
	for entrance in entrances:
		if _is_at(entrance, ant):
			return entrance
	return null


func _is_at(entrance: Entrance, ant: Ant) -> bool:
	return entrance.way != null and entrance.way.way_from(ant.square, ant.segment_index) == DistanceField.Way.HERE
