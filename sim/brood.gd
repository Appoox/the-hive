# sim/brood.gd
# Where the larvae are and who carries them (DESIGN.md §7.2, §8.2, §15.4). They lie in beds
# on the floor of the nursery. One that lies anywhere else, because the queen has just laid
# it or somebody has put it down, is fetched by an idle worker and put to bed.
#
# When there is alarm in the nest the workers take the larvae away from the worm, and bring
# them back when it has faded. Where to is up to Defence; the carrying is here.
class_name Brood
extends RefCounted

# Beds lie to the left and right of the middle of the nursery by turns, this far apart, in
# tiles, and only when the floor is full on top of each other, this much higher.
const BED_SPACING := 0.8
const BED_ROW_HEIGHT := 0.35
# So many rows of them count as room for the brood: with one, how wide the nursery is decides how
# many larvae there can be. And so much of the floor is left free at its ends and around a store,
# in tiles.
const ROWS := 1
const AT_THE_ENDS := 0.4
const NARROW := 0.2
const STORE_ROOM := 1.0
# The floor under a bed is looked for from so high above that in the middle, at least, in tiles. Where that is in the ground already there is none: a tunnel may lead up there at a slant, and its
# ramp is no place to lie on.
const FROM_ABOVE := 0.4
# A chamber that is at least so much deeper is a better nursery, in tiles, if it has at least so
# many beds, and one for every larva there is. It is looked for once in so many seconds.
#
# And there have to be so many more for those that the queen will still lay, unless the present nursery has not got them either.
const DEEPER := 2.0
const BEDS_TO_MOVE := 6
const BEDS_TO_SPARE := 4
# The player can choose a chamber for it that has so many beds, no closer to where the brood lies now than this, in tiles.
const BEDS_TO_FOUND := 4
# So long nobody carries a larva back that the player has laid down somewhere else, in seconds, so that there is time to fetch the next.
const LEFT_ALONE_FOR := 150.0
const APART := 3.0
const LOOKS_DEEPER_EVERY := 5.0
# How much of the floor is left free at the queen's own place, from the middle of it, in tiles.
const QUEEN_ROOM := 1.35
# From how close an ant gets hold of a larva, in tiles.
const GRASP := 0.45
# What lies this close to the middle of the nursery, to the side and in height, lies in the
# nursery. In tiles.
const ALONG_THE_FLOOR := 12.0
const ON_THE_FLOOR := 1.1
# An ant goes along the floor to a place that is no further off than this. It is a little
# more than what the nursery measures, so that it gets anywhere from the nursery's middle.
const FLOOR_WALK := 12.5
# From how far a worker outside notices a larva that lies there, in tiles.
const NOTICED_FROM := 1.2
# Who goes to fetch a larva must have it in this time, in seconds, or it gives up.
const PATIENCE := 25.0
# How long one waits with a larva in its jaws when it cannot get to the nursery, in seconds.
const WAITS_FOR_WAY := 3.0
# How often it is looked whether any larva needs somebody, in seconds.
const LOOK_INTERVAL := 0.5
# If there is a hole in the nursery's floor right in the middle, it is looked in such steps to both sides where the floor goes on, no further than so many
# tiles, and the new middle is so far from the edge of the hole.
const HOLE_STEP := 0.25
const WIDEST_HOLE := 5.0
const FROM_HOLE := 0.5
# A dent in the floor is no hole until it is this deep, in tiles.
const DENT := 0.5
# Whoever does not get any further for so long leaves off, and for so long after that nobody tries to get to that larva again, both in seconds.
const HELD_UP := 1.5
const SHUT_OFF_FOR := 15.0

var _until_look := 0.0
var _until_deeper := LOOKS_DEEPER_EVERY
# Where the nursery was before water or frost came into it, or Vector2.INF. They go back there when that is over.
var _flooded := Vector2.INF
# Whether there is no bed in the nursery that is above the water. And how often the ground had changed when its floor was looked at last.
var _is_without_dry_bed := false
var _floor_is_for := -1
# Where that floor ends on the left (x) and on the right (y), in tiles from the left of the map. What lies beyond, such as on the other side of a hole, has a
# way of its own.
var _floor := Vector2(-INF, INF)


# Puts the first brood to bed.
func settle(colony: Colony, nest: NestSim) -> void:
	for larva in colony.larvae:
		put_to_bed(larva, colony, nest)


# Gives a larva the free bed that is nearest to the middle.
func put_to_bed(larva: Colony.Larva, colony: Colony, nest: NestSim) -> void:
	var bed := 0
	while colony.larvae.any(func(other: Colony.Larva) -> bool: return other != larva and other.bed == bed) \
			or (nest.is_unfit(bed_place(nest, bed)) and bed < 2 * room_in(nest)):
		bed += 1
	larva.bed = bed
	larva.place = bed_place(nest, bed)
	larva.scene_id = nest.id
	larva.is_carried = false
	larva.carrier_id = -1


# Where a bed is, in tiles. The middle itself is left free, because that is where ants come
# in and out.
#
# If there are more larvae than beds they lie on top of each other, but no higher than there is room for.
static func bed_place(nest: NestSim, bed: int) -> Vector2:
	var beds := _beds_in(nest, nest.nursery)
	var place := beds[bed % beds.size()]
	var row := floori(float(bed) / beds.size())
	while row > 0 and nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, row * BED_ROW_HEIGHT + BED_ROW_HEIGHT / 2.0))):
		row -= 1
	return place - Vector2(0.0, row * BED_ROW_HEIGHT)


# How many larvae the nursery has room for. A wider floor has room for more.
static func room_in(nest: NestSim) -> int:
	return _beds_in(nest, nest.nursery).size() * ROWS


# The beds in a row, from the middle of the nursery outward, to its left and right by turns: as
# far as its floor goes, but not at the queen's own place, nor at a store, nor in loose dirt.
static func _beds_in(nest: NestSim, middle: Vector2) -> PackedVector2Array:
	var key := Vector3(middle.x, middle.y, nest.terrain.changes() + (nest.stores.size() + nest.larders.size() * 16) * 1e7)
	if nest.beds_for == key:
		return nest.beds
	var beds := _look_for_beds(nest, middle)
	if beds.is_empty():
		# There is always some place, and be it on top of each other at the bottom of a shaft that has only just been dug.
		var on_floor := nest.floor_below(middle)
		var ends := nest.floor_ends(on_floor)
		var narrow := minf(NARROW, (ends.y - ends.x) / 2.0)
		for side: float in [-BED_SPACING, BED_SPACING]:
			var above := Vector2(clampf(middle.x + side, ends.x + narrow, ends.y - narrow), minf(middle.y, on_floor.y - FROM_ABOVE))
			beds.append(nest.floor_below(above) if not nest.terrain.is_solid(nest.terrain.cell_at(above)) else on_floor)
	nest.beds = beds
	nest.beds_for = key
	return beds


static func _look_for_beds(nest: NestSim, middle: Vector2) -> PackedVector2Array:
	# What it depends on: the ground, and where the queen and the stores are. While that is the same nobody has to look again.
	var depends_on := PackedVector2Array([Vector2(nest.terrain.changes(), nest.stores.size()), nest.queen.home])
	for store: NestSim.Store in nest.stores + nest.larders:
		depends_on.append(store.place)
	if nest.beds_at_for != depends_on:
		nest.beds_at_for = depends_on
		nest.beds_at.clear()
	if not nest.beds_at.has(middle):
		nest.beds_at[middle] = _find_beds(nest, middle)
	return nest.beds_at[middle]


static func _find_beds(nest: NestSim, middle: Vector2) -> PackedVector2Array:
	var beds := PackedVector2Array()
	var on_floor := nest.floor_below(middle)
	var ends := nest.floor_ends(on_floor)
	var from_above := minf(middle.y, on_floor.y - FROM_ABOVE)
	var below_stores := PackedVector2Array()
	for store: NestSim.Store in nest.stores + nest.larders:
		below_stores.append(nest.floor_below(store.place))
	for i in range(2, 2 * ceili(NestSim.LONGEST_FLOOR / BED_SPACING)):
		var x := on_floor.x + floori(i / 2.0) * BED_SPACING * (-1.0 if i % 2 == 0 else 1.0)
		if x < ends.x + AT_THE_ENDS or x > ends.y - AT_THE_ENDS:
			continue
		if nest.terrain.is_solid(nest.terrain.cell_at(Vector2(x, from_above))):
			continue
		var place := nest.floor_below(Vector2(x, from_above))
		if place.y - on_floor.y > NestSim.RAMP:
			continue
		if place.distance_to(nest.queen.home) < QUEEN_ROOM and not nest.queen.home == Vector2.ZERO:
			continue
		var is_at_store := false
		for below in below_stores:
			is_at_store = is_at_store or below.distance_to(place) < STORE_ROOM
		if is_at_store:
			continue
		if nest.terrain.material_at(nest.terrain.cell_at(place - Vector2(0.0, 0.2))) == Terrain.TileMaterial.SPOIL_PILE:
			continue
		beds.append(place)
	return beds


# Real brood lies deep: once there is a chamber further down with enough beds, that one is the
# nursery (DESIGN.md §8.2). The workers carry the larvae there, one by one, and later on also
# those that the queen lays. She stays where she is.
#
# But where the player has laid the brood it stays, however high up that is.
func _look_deeper(world: World) -> void:
	var nest := world.nest
	if nest.layout == null or nest.is_alarmed or world.raids().is_about() or not nest.plugs.is_empty():
		return
	if _flooded != Vector2.INF:
		if _fit_beds(nest, _flooded) < _look_for_beds(nest, _flooded).size() or world.weather().rain > 0.0:
			return
		var back := _flooded
		_flooded = Vector2.INF
		if back.y > nest.nursery.y or nest.is_nursery_yours:
			_move_nursery(back, world)
		return
	if nest.is_nursery_yours:
		return
	# Room for all of them, and for some that are still to come. Until v0.11 they moved from a wide chamber into a narrow one, and then it was full.
	var needed := maxi(BEDS_TO_MOVE, maxi(world.colony.larvae.size(), mini(_look_for_beds(nest, nest.nursery).size(), world.colony.larvae.size() + BEDS_TO_SPARE)))
	var best: Digging.Chamber = null
	for chamber in nest.layout.chambers:
		if chamber.floor_y < maxf(nest.nursery.y + DEEPER, best.floor_y if best != null else 0.0):
			continue
		var middle := chamber.middle()
		if nest.terrain.is_solid(nest.terrain.cell_at(middle)):
			continue  # It has only been planned. To look for a wall from in there would take long.
		if nest.bites.any(func(bite: Digging.Bite) -> bool: return absf(bite.centre.y - chamber.floor_y) < Digging.CHAMBER_RADIUS * 2.0 \
				and bite.centre.x >= minf(chamber.from_x, chamber.far_end) - 1.0 and bite.centre.x <= maxf(chamber.from_x, chamber.far_end) + 1.0):
			continue  # They are still digging there, and what comes out of the wall lies in the way.
		middle = _above_floor(middle, nest)
		var there := Surface.nearest(nest.terrain, middle)
		if nest.way_to_brood.distance_from(there["square"], there["index"]) == INF:
			continue  # It is full of loose dirt.
		if _fit_beds(nest, middle) >= needed:
			best = chamber
	if best != null:
		_move_nursery(_above_floor(best.middle(), nest), world)


# The ground has changed. The nursery may have a hole in its floor now.
#
# Or somebody has filled it up. Then the brood goes to whichever chamber has the most beds, or if there is none to the next open place.
func _look_at_floor(world: World) -> void:
	var nest := world.nest
	if nest.terrain.is_solid(nest.terrain.cell_at(nest.nursery)):
		var open := Vector2.INF
		var most := 0
		for chamber in nest.layout.chambers if nest.layout != null else ([] as Array[Digging.Chamber]):
			var middle := chamber.middle()
			if not nest.terrain.is_solid(nest.terrain.cell_at(middle)) and _look_for_beds(nest, middle).size() > most:
				open = middle
				most = _look_for_beds(nest, middle).size()
		if open == Vector2.INF:
			var wall := Surface.nearest(nest.terrain, nest.nursery)
			if wall.is_empty():
				return
			open = nest.rests_at(wall["point"] + wall["point"].direction_to(nest.nursery) * -0.3) - Vector2(0.0, 0.3)
		_move_nursery(_above_floor(open, nest), world)
		return
	var beside := _above_floor(nest.nursery, nest)
	if beside != nest.nursery:
		_move_nursery(beside, world)
	else:
		_measure_floor(nest)


func _measure_floor(nest: NestSim) -> void:
	_floor = nest.floor_ends(nest.floor_below(nest.nursery))
	_floor_is_for = nest.terrain.changes()


# The same place, or if there is a hole in the floor below it, as the worm digs one (Raids), a place beside that: on the side with more beds. Otherwise
# whoever looks for the floor there would find that of another chamber, further down.
static func _above_floor(place: Vector2, nest: NestSim) -> Vector2:
	if nest.floor_below(place).y - place.y <= ON_THE_FLOOR:
		return place
	var best := place
	var most := 0
	for side: float in [-1.0, 1.0]:
		var away := HOLE_STEP
		while away <= WIDEST_HOLE and not nest.terrain.is_solid(nest.terrain.cell_at(place + Vector2(side * away, 0.0))):
			var beside := place + Vector2(side * (away + FROM_HOLE), 0.0)
			if nest.floor_below(place + Vector2(side * away, 0.0)).y - place.y <= ON_THE_FLOOR and nest.floor_below(beside).y - place.y <= ON_THE_FLOOR \
					and not nest.terrain.is_solid(nest.terrain.cell_at(beside)):
				var beds := _look_for_beds(nest, beside).size()
				if beds > most:
					most = beds
					best = beside
				break
			away += HOLE_STEP
	return best


# Whether the larva that the player's ant lays down here is one too many for the balance, so that all the others are brought here from then on: in a chamber that could
# be a nursery, where so many of the player's lie already (Hoarding.tips_from). Until v0.11 one was enough, but only right below a roof, where it is warm (Roof).
func can_found_nursery(ant: Ant, world: World) -> bool:
	if world.hoarding().is_on:
		return laid_here(ant, world) >= int(world.hoarding().tips_from) - 1
	return (world.roof().is_warm(ant.position, world.nest) or (world.nest.is_nursery_yours and ant.position.y > world.nest.nursery.y + APART)) and laid_here(ant, world) >= 0


# How many larvae lie here that the player has laid down and that nobody has carried back yet, or -1 where there can be no nursery: that needs the floor of a chamber
# with some beds, away from where the brood is now, while all is quiet.
func laid_here(ant: Ant, world: World) -> int:
	var nest := world.nest
	if nest.is_alarmed or world.raids().is_about() or ant.position.y < Hoarding.BELOW_TOP or ant.normal.y > -0.7 or ant.is_in_dirt or ant.position.distance_to(nest.nursery) < APART or is_in_nursery(ant.position, nest) \
			or nest.is_unfit(ant.position) or nest.way_to_brood.distance_from(ant.square, ant.segment_index) == INF:
		return -1
	if _look_for_beds(nest, _middle_of_chamber(ant.position, nest)).size() < BEDS_TO_FOUND:
		return -1
	var ends := nest.floor_ends(nest.floor_below(ant.position - Vector2(0.0, 0.3)))
	return world.colony.larvae.filter(func(larva: Colony.Larva) -> bool:
		return larva.yours_for > 0.0 and larva.is_at_home() and absf(larva.place.y - ant.position.y) <= ON_THE_FLOOR and larva.place.x >= ends.x and larva.place.x <= ends.y).size()


# The player's ant has laid a larva down somewhere in the nest. For a while the others leave it there.
func leave_yours(larva: Colony.Larva, world: World) -> void:
	if world.hoarding().is_on and larva.is_at_home() and not is_in_nursery(larva.place, world.nest):
		larva.yours_for = LEFT_ALONE_FOR


# The queen has laid here because the player has led her here. In the nursery somebody puts it to bed. Anywhere else it is left where it lies for a while, and once so many lie there that they
# tip the balance (Hoarding) this is where all of the brood goes.
func keep_there(larva: Colony.Larva, world: World) -> void:
	var her := world.nest.queen
	if not her.is_led() or is_in_nursery(larva.place, world.nest):
		return
	leave_yours(larva, world)
	if larva.yours_for > 0.0 and laid_here(her.walker, world) >= int(world.hoarding().tips_from):
		found_nursery(her.walker, world)


# From now on this is where the brood lies. The workers bring the others.
func found_nursery(ant: Ant, world: World) -> void:
	# Without that rule: deeper down the workers know themselves where it is best.
	world.nest.is_nursery_yours = world.hoarding().is_on or world.roof().is_warm(ant.position, world.nest)
	for larva in world.colony.larvae:
		larva.yours_for = 0.0
	_flooded = Vector2.INF
	_move_nursery(_middle_of_chamber(ant.position, world.nest), world)


# The middle of the floor that somebody stands on, a little above it.
static func _middle_of_chamber(place: Vector2, nest: NestSim) -> Vector2:
	var ends := nest.floor_ends(nest.floor_below(place - Vector2(0.0, 0.3)))
	return Vector2(clampf(place.x, (ends.x + ends.y) / 2.0 - ALONG_THE_FLOOR / 3.0, (ends.x + ends.y) / 2.0 + ALONG_THE_FLOOR / 3.0), place.y - 0.4)


func _move_nursery(middle: Vector2, world: World) -> void:
	var nest := world.nest
	nest.nursery = middle
	nest.way_to_brood = nest.way_to(nest.nursery, world.movement())
	_measure_floor(nest)
	for larva in world.colony.larvae:
		if larva.scene_id == nest.id and not larva.is_carried:
			larva.bed = -1


# --- Water and frost (DESIGN.md §10.5, §10.6) -------------------------------------------------------

# How many of the beds in a chamber are fit for the brood: neither under water nor too cold.
static func _fit_beds(nest: NestSim, middle: Vector2) -> int:
	var beds := _look_for_beds(nest, middle)
	if not _is_any_danger(nest):
		return beds.size()
	var fit := 0
	for bed in beds:
		fit += 0 if nest.is_unfit(bed) else 1
	return fit


static func _is_any_danger(nest: NestSim) -> bool:
	return (nest.terrain.water != null and nest.terrain.water.count > 0) or (nest.frost != null and nest.frost.is_any)


# Whoever lies in the water has to be fetched out of it. And if that is more than half of the nursery, all of the
# brood goes to another chamber, as real ants carry theirs when the nest is flooded: the deepest one that is dry
# and has room for them, or else the one with most beds that are. The same with frost, but if it is no warmer anywhere
# else they stay where they are.
func _look_out_for_danger(world: World) -> void:
	var nest := world.nest
	if not _is_any_danger(nest):
		return
	var is_any_wet := false
	for larva in world.colony.larvae:
		if larva.is_at_home() and is_in_water(larva, nest.terrain):
			larva.bed = -1
			is_any_wet = true
	if not is_any_wet and not nest.is_unfit(nest.floor_below(nest.nursery)):
		return
	var needed := maxi(world.colony.larvae.size(), 1)
	var most := _fit_beds(nest, nest.nursery)
	if nest.layout == null or most >= needed or most * 2 > room_in(nest):
		return
	var best: Digging.Chamber = null
	var best_y := 0.0
	for chamber in nest.layout.chambers:
		var middle := chamber.middle()
		if nest.terrain.is_solid(nest.terrain.cell_at(middle)):
			continue
		middle = _above_floor(middle, nest)
		if absf(middle.x - nest.nursery.x) + absf(middle.y - nest.nursery.y) < 0.5:
			continue
		var there := Surface.nearest(nest.terrain, middle)
		if nest.way_to_brood.distance_from(there["square"], there["index"]) == INF:
			continue
		var fit := mini(_fit_beds(nest, middle), needed)
		if fit > most or (fit == most and best != null and chamber.floor_y > best_y):
			most = fit
			best = chamber
			best_y = chamber.floor_y
	if best != null:
		if _flooded == Vector2.INF:
			_flooded = nest.nursery
		_move_nursery(_above_floor(best.middle(), nest), world)


# Whether all beds in the nursery are under water. While there is another one left the larvae go there, even if the middle is a puddle.
static func _has_no_dry_bed(nest: NestSim) -> bool:
	if nest.terrain.water == null or nest.terrain.water.count == 0 or not nest.terrain.is_under_water(nest.floor_below(nest.nursery)):
		return false
	for bed in _beds_in(nest, nest.nursery):
		if not nest.terrain.is_under_water(bed):
			return false
	return true


# There is no dry bed. So an ant brings its larva to the nearest store that is dry, and lays it down beside the heap. There the nurses find it, and nobody
# has to stand about with it for minutes, because whoever has something in its jaws cannot eat. If no store is dry either it keeps it there after all.
func _lay_beside_store(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var found: NestSim.Store = null
	for store in nest.stores:
		if not nest.terrain.is_under_water(nest.floor_below(store.place)) and (found == null or store.place.distance_to(ant.position) < found.place.distance_to(ant.position)):
			found = store
	if found == null:
		world.movement().amble(ant, nest.terrain, 0.0, dt)
	elif nest.is_at_store(ant, found) or go_to(ant, nest.floor_below(found.place), world, dt):
		let_go(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0


# Those that have been under water for too long. They are gone from the colony then.
func take_drowned(world: World, dt: float) -> Array[Colony.Larva]:
	var drowned: Array[Colony.Larva] = []
	var terrain := world.nest.terrain
	if world.weather().drowns_in <= 0.0 or terrain.water == null:
		return drowned
	for larva in world.colony.larvae:
		if terrain.water.count > 0 and larva.is_at_home() and not larva.afloat and terrain.is_under_water(larva.place):
			larva.under_water += dt
			if larva.under_water >= world.weather().drowns_in:
				drowned.append(larva)
		else:
			larva.under_water = 0.0
	for larva in drowned:
		world.colony.larvae.erase(larva)
	return drowned


# Whether somebody has to fetch a larva out of the water: it lies below it, or ants hold it up in it (Swimming).
static func is_in_water(larva: Colony.Larva, terrain: Terrain) -> bool:
	return larva.afloat or terrain.is_under_water(larva.place)


# Whether a place is in the nursery.
static func is_in_nursery(place: Vector2, nest: NestSim) -> bool:
	return absf(place.y - nest.nursery.y) <= ON_THE_FLOOR and absf(place.x - nest.nursery.x) <= ALONG_THE_FLOOR


# Where a larva comes to lie that the queen lays: right behind her, wherever she is, or if there is a wall closer than that at the foot of it.
static func birth_place(nest: NestSim) -> Vector2:
	return nest.lies_at(nest.floor_below(nest.queen.place - Vector2(0.0, 0.2)), nest.queen.tail().x)


# An ant takes a larva in its jaws.
func take(ant: Ant, larva: Colony.Larva) -> void:
	ant.larva = larva
	ant.carried = Ant.Carried.LARVA
	larva.carrier_id = ant.id
	larva.is_carried = true
	larva.bed = -1
	larva.yours_for = 0.0


# An ant lets go of the larva that it has, or was going to fetch. One that it had lies where
# the ant is now. Larvae do not fall: real ones hold on with little hooks.
func let_go(ant: Ant) -> void:
	if ant.larva == null:
		return
	if ant.larva.carrier_id == ant.id:
		ant.larva.carrier_id = -1
		ant.larva.is_carried = false
	if ant.carried == Ant.Carried.LARVA:
		ant.carried = Ant.Carried.NOTHING
	ant.larva = null


# The nearest larva that nobody has in its jaws within `reach` tiles, or null.
func nearest(colony: Colony, scene_id: SceneSim.SceneId, place: Vector2, reach: float) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in colony.larvae:
		if larva.scene_id == scene_id and not larva.is_carried and larva.place.distance_to(place) <= reach:
			reach = larva.place.distance_to(place)
			found = larva
	return found


# DESIGN.md §3.3 step 6, for the ants that fetch and carry larvae, in id order: first those
# in the nest, and then those outside. Afterwards every larva that is carried is where its
# ant has got to.
func update(world: World, dt: float) -> void:
	_until_deeper -= dt
	if _until_deeper <= 0.0:
		_until_deeper = LOOKS_DEEPER_EVERY
		_look_deeper(world)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOK_INTERVAL
		if _floor_is_for != world.nest.terrain.changes():
			_look_at_floor(world)
		_look_out_for_danger(world)
		_is_without_dry_bed = _has_no_dry_bed(world.nest)
		_look_after(world)
	# A copy, because an ant may go to the other scene.
	for ant: Ant in world.nest.ants.duplicate():
		if ant.state != Ant.State.CARRYING_BROOD or ant.is_steered:
			continue
		if ant.carried != Ant.Carried.LARVA:
			fetch(ant, world, dt)
		elif world.defence().is_unsafe(world):
			world.defence().bring_to_safety(ant, world, dt)
		else:
			bring_to_bed(ant, world, dt)
	for ant: Ant in world.surface.ants.duplicate():
		if ant.state == Ant.State.CARRYING_BROOD and not ant.is_steered:
			_bring_home(ant, world, dt)
	for larva in world.colony.larvae:
		larva.yours_for = maxf(larva.yours_for - dt, 0.0)
		larva.shut_off_for = maxf(larva.shut_off_for - dt, 0.0)
		if larva.is_carried:
			_go_along(larva, world)


# Sends an idle worker for each larva that lies about in the nest, the nearest to it, and
# when there is alarm for those in their beds as well. One that lies outside is taken up by
# any worker that comes past with nothing in its jaws.
func _look_after(world: World) -> void:
	var is_unsafe := world.defence().is_unsafe(world)
	for larva in _those_in_water_first(world):
		if larva.is_carried or larva.carrier_id >= 0 or (larva.bed >= 0 and not is_unsafe) or larva.shut_off_for > 0.0:
			continue
		if larva.scene_id == SceneSim.SceneId.NEST:
			# When there is alarm only those go that have smelled it.
			var is_drowning := is_in_water(larva, world.nest.terrain)
			if larva.yours_for > 0.0 and not is_unsafe and not world.nest.is_unfit(larva.place):
				continue
			if _is_without_dry_bed and not is_drowning and not is_unsafe:
				continue  # It lies as well there as anywhere.
			var is_sent := send_for(larva, world, func(ant: Ant) -> bool:
				return (is_unsafe or is_drowning or _is_way_open(ant, world.nest)) and (ant.state == Ant.State.IDLE or (is_drowning and ant.state == Ant.State.FORAGING)) and ant.carried == Ant.Carried.NOTHING \
					and (not is_unsafe or ant.roused_left > 0.0))
			# While all is quiet one sets out at a time. Each needs a way of its own to its larva, and when
			# the nursery has just moved, to work out all of them at once would hold everything up. When it has
			# moved because of water, those in the water go first, and all of them at once.
			if is_sent and not is_unsafe and not is_drowning:
				return
			continue
		var passer_by := SpatialIndex.nearest_of(world.surface.ants, larva.place, NOTICED_FROM,
			func(ant: Ant) -> bool: return ant.nurses() and not ant.is_steered and ant.carried == Ant.Carried.NOTHING and ant.plant_id < 0)
		if passer_by != null:
			take(passer_by, larva)
			passer_by.state = Ant.State.CARRYING_BROOD


static func _those_in_water_first(world: World) -> Array[Colony.Larva]:
	var terrain := world.nest.terrain
	if terrain.water == null or terrain.water.count == 0:
		return world.colony.larvae
	var is_wet := func(larva: Colony.Larva) -> bool: return larva.scene_id == SceneSim.SceneId.NEST and is_in_water(larva, terrain)
	return world.colony.larvae.filter(is_wet) + world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return not is_wet.call(larva))


# One tick in the life of an ant that has a larva outside: it goes home with it, as soon as
# that is safe.
func _bring_home(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	if not world.defence().wait_outside(ant, world, dt):
		return
	ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	if surface.is_going_in(ant):
		world.come_in(ant)


# Sends the nearest worker that is free, as `is_free` has it, to fetch a larva. Returns
# whether there was one.
func send_for(larva: Colony.Larva, world: World, is_free: Callable) -> bool:
	var found := SpatialIndex.nearest_of(world.nest.ants, larva.place, INF,
		func(ant: Ant) -> bool: return ant.nurses() and not ant.is_steered and is_free.call(ant))
	if found == null:
		return false
	found.state = Ant.State.CARRYING_BROOD
	found.larva = larva
	found.work_left = PATIENCE
	larva.carrier_id = found.id
	return true


# One tick in the life of an ant in the nest that is on its way to fetch a larva. Returns
# whether it has it now.
func fetch(ant: Ant, world: World, dt: float) -> bool:
	var larva := ant.larva
	ant.work_left -= dt * world.movement().quickness(ant)
	if world.raids().is_seen_from(ant.position, world.nest.id):
		# It is too late for this one, unless the worm goes elsewhere.
		let_go(ant)
		ant.state = Ant.State.FLEEING
		return false
	# It has none any more if that has starved in its jaws.
	if larva == null or larva.is_carried or larva.carrier_id != ant.id or not larva in world.colony.larvae or ant.work_left <= 0.0:
		let_go(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return false
	if go_to(ant, larva.place, world, dt):
		take(ant, larva)
		return true
	if is_held_up(ant):
		larva.shut_off_for = SHUT_OFF_FOR
		let_go(ant)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		clear_way(ant, world)
	return false


# Whether an ant does not get to where it wants to go: mostly because there is loose dirt in the way, through which nobody goes but the player and those who dig. Until v0.13 nurses stood in front of
# that for minutes, with food in their jaws, and the larva behind it went hungry.
static func is_held_up(ant: Ant) -> bool:
	return ant.held_for >= HELD_UP


# It carries that away first, if it is one of those who do such work.
func clear_way(ant: Ant, world: World) -> void:
	var nest := world.nest
	ant.held_for = 0.0
	if not (ant.caste == Ant.Caste.WORKER or ant.helps_out) or nest.is_winter or not nest.has_dirt_near(NestSim.nose_of(ant), Hauling.GRASP_ACROSS):
		return
	# It needs its jaws. Somebody will take to the store what it had in there.
	nest.let_fall(ant)
	if ant.carried == Ant.Carried.NOTHING:
		ant.state = Ant.State.HAULING_SPOIL
		ant.work_left = world.hauling().spoil_haul_time


# One tick in the life of an ant that brings a larva to the nursery.
func bring_to_bed(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	if _is_without_dry_bed:
		_lay_beside_store(ant, world, dt)
		return
	if ant.is_on_surface() and not ant.is_on_its_way() and not is_in_nursery(ant.position, nest) and not _is_way_open(ant, nest):
		if nest.plugs.any(func(plug: Closing.Plug) -> bool: return plug.is_fresh):
			return  # In a moment it is known whether that stays closed. A larva that lay there would be a reason to open it.
		var hole := nest.nearest_entrance(ant)
		if hole.is_falling_in and nest.distance_to(hole, ant) < INF:
			# Its shaft leads nowhere any more (Closing). So it goes out again with the larva, and home by another entrance.
			ant.work_left = PATIENCE
			if world.movement().follow(ant, nest.terrain, hole.way, dt):
				ant.entrance_id = hole.id
				world.go_out(ant)
			return
		ant.work_left -= dt * world.movement().quickness(ant)
		if ant.work_left <= PATIENCE - WAITS_FOR_WAY:
			# Loose dirt is in the way. Somebody has to clear that away, and nobody can who has a larva in its jaws.
			_lay_down_here(ant, nest)
		return
	ant.work_left = PATIENCE
	if is_held_up(ant):
		# It is on the floor of the nursery itself.
		ant.larva.shut_off_for = SHUT_OFF_FOR
		_lay_down_here(ant, nest)
		clear_way(ant, world)
	elif go_to(ant, nest.floor_below(nest.nursery), world, dt):
		var larva := ant.larva
		let_go(ant)
		put_to_bed(larva, world.colony, nest)
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0


func _lay_down_here(ant: Ant, nest: NestSim) -> void:
	ant.larva.place = nest.floor_below(ant.position + ant.normal * 0.2)
	let_go(ant)
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0


# Whether an ant can get to the nursery at all from where it is.
static func _is_way_open(ant: Ant, nest: NestSim) -> bool:
	return not ant.is_on_surface() or nest.way_to_brood.distance_from(ant.square, ant.segment_index) < INF


# Takes an ant one tick of `dt` seconds toward a place in the nest where a larva lies or is
# to lie. Returns whether it is there.
#
# In the nursery it goes along the floor, as if the thumb pointed that way. To get to it, it
# follows the way there. Anywhere else a larva has a way of its own, on the other side of a hole in that floor too: otherwise the ant would go to the hole,
# and in there back to the nursery, for ever.
#
# To work out a way takes long. So if a place moves, as the queen does, `by` is one close to it that
# stays where it is, and until the ant is on the same floor it goes there.
func go_to(ant: Ant, place: Vector2, world: World, dt: float, by := Vector2.INF) -> bool:
	var before := ant.position
	var is_there := _go_toward(ant, place, world, dt, by)
	# In the cold everything takes longer. And whoever swims goes where the water takes her (Swimming).
	ant.held_for = 0.0 if is_there or ant.position != before or ant.afloat or ant.is_in_water else ant.held_for + dt * world.movement().quickness(ant)
	return is_there


func _go_toward(ant: Ant, place: Vector2, world: World, dt: float, by: Vector2) -> bool:
	var nest := world.nest
	var to := place - ant.position
	if to.length() <= GRASP or (absf(to.x) <= GRASP * 0.5 and absf(to.y) <= ON_THE_FLOOR):
		return true
	if absf(to.y) <= ON_THE_FLOOR and absf(to.x) <= FLOOR_WALK and ant.normal.y < 0.0 and not ant.is_on_its_way() and _is_floor_between(ant.position, place, nest):
		ant.move_intent = Vector2(signf(to.x), 0.0)
		world.movement().step(ant, nest.terrain, dt)
		ant.move_intent = Vector2.ZERO
		return false
	var goal := place if by == Vector2.INF else by
	# What hangs just beyond the edge of a hole is no longer on that floor.
	var is_there := is_in_nursery(goal, nest) and ((goal.x >= _floor.x and goal.x <= _floor.y) \
		or (goal.x >= _floor.x - GRASP and goal.x <= _floor.y + GRASP and nest.terrain.is_solid(nest.terrain.cell_at(goal + Vector2(0.0, DENT)))))
	var way := nest.way_to_brood if is_there else nest.way_to_place(goal, world.movement())
	return world.movement().follow(ant, nest.terrain, way, dt) and not is_there and goal == place


# Whether the floor goes on all the way from one place on it to another. Across a hole it does not: until v0.11 an ant took a step into it, turned back to the
# way round, took a step into it again, and stood there with the larva in its jaws until it starved.
func _is_floor_between(from: Vector2, to: Vector2, nest: NestSim) -> bool:
	if minf(from.x, to.x) >= _floor.x and maxf(from.x, to.x) <= _floor.y and is_in_nursery(from, nest) and is_in_nursery(to, nest):
		return true  # Mostly both are on the floor that is known already.
	var steps := ceili(absf(to.x - from.x) / HOLE_STEP)
	for i in range(1, steps):
		var at := from.lerp(to, i / float(steps))
		if not nest.terrain.is_solid(nest.terrain.cell_at(at + Vector2(0.0, DENT))):
			return false
	return true


# A larva that is carried is where its ant is.
func _go_along(larva: Colony.Larva, world: World) -> void:
	if larva.carrier_id == Worm.IN_ITS_MOUTH or larva.carrier_id == Thieves.IN_THEIR_JAWS:
		return
	var ant := world.find_ant(larva.carrier_id)
	if ant == null:
		larva.is_carried = false
		larva.carrier_id = -1
		return
	larva.place = ant.position
	larva.scene_id = ant.scene_id
