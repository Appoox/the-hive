# sim/thieves.gd
# Thief ants (DESIGN.md §9.1): tiny ants from a nest of their own nearby. They dig a gallery to the
# brood that is too narrow for anybody else, come through it a few at a time, and carry larvae off.
#
# They do not fight. A soldier that gets at one kills it, and whoever steers an ant can chase them
# away, or close the gallery where it comes out. The other workers do nothing: real thief ants give
# off something that keeps them away from their own brood. Nor do they raise the alarm, so it is
# worth having a look at the larvae now and then.
class_name Thieves
extends RefCounted

# The keys this class reads from the "thieves" section of data/tuning.json: those that must be
# above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["interval", "gallery_speed", "party_every"]
const ZERO_OR_MORE: Array[String] = ["first_arrival", "party", "takes_most"]
const WHOLE: Array[String] = ["party", "takes_most"]
# Larva.carrier_id of a larva that a thief has: no ant has this id.
const IN_THEIR_JAWS := -3
# Their gallery begins this far from the side of the map and winds this far to either side of
# straight, in tiles. It has so many bends. And how often a way without rock is looked for.
const FROM_SIDE := 0.4
const WINDS := 0.7
const BENDS := 9
const SPREAD := 5.0
const TRIES := 16
# How far from the middle of the nursery the wall may be that it comes out of, in tiles.
const WALL_WITHIN := 10.0
# They are this much slower than your ants, come out this many seconds apart, and need so long to
# take a larva up.
const PACE := 0.7
const APART := 0.8
const TAKES_FOR := 0.9
# They stay away after so many seconds, or once they have got enough.
const VISIT_LASTS := 150.0
# So close a soldier gets them, and whoever is steered scares them, in tiles.
const CAUGHT_WITHIN := 0.6
# So close to where the gallery comes out one can close it, in tiles.
const CLOSES_WITHIN := 1.1


class Thief:
	# What Movement moves.
	var body := Ant.new(-1)
	# What it is after, and then has in its jaws. Null on its way home with nothing.
	var larva: Colony.Larva
	var is_leaving := false
	# How long until it comes out of the gallery, and how much longer it takes over the larva, in
	# seconds.
	var comes_in := 0.0
	var takes_for := 0.0


# Until they come next, in seconds.
var next_in := INF
# The gallery from the side of the map to the nest, in tiles, and how much of it has been dug.
var gallery := PackedVector2Array()
var dug := 0.0
var is_open := false
# What is left of this visit, in seconds, until the next few come out, and how many larvae they
# have got so far on it.
var visit_left := 0.0
var next_party_in := 0.0
var taken := 0
var thieves: Array[Thief] = []

var _tuning := {}


# Reads and checks the "thieves" tuning section. Returns null after push_error if anything is
# missing or out of range. Without a section there are none.
static func from_dict(thieves_tuning: Dictionary) -> Thieves:
	if not is_tuning_valid(thieves_tuning):
		return null
	var all := Thieves.new()
	all.retune(thieves_tuning)
	if not thieves_tuning.is_empty():
		all.next_in = float(thieves_tuning["first_arrival"])
	return all


static func is_tuning_valid(thieves_tuning: Dictionary) -> bool:
	return thieves_tuning.is_empty() or TuningCheck.passes("Thieves", thieves_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


func retune(thieves_tuning: Dictionary) -> void:
	_tuning = thieves_tuning.duplicate()


# Where the gallery comes out in the nest, in tiles, or Vector2.INF if there is none yet.
func mouth() -> Vector2:
	return gallery[-1] if is_open else Vector2.INF


# DESIGN.md §3.3 step 5, after the worm.
func update(world: World, dt: float, rng: Rng) -> void:
	if _tuning.is_empty():
		return
	if gallery.is_empty():
		next_in -= dt * (1.0 - world.seasons().cold())
		if next_in <= 0.0 and int(_tuning["party"]) > 0 and not world.colony.larvae.is_empty():
			_plan(world.nest, rng)
		return
	if not is_open:
		dug += float(_tuning["gallery_speed"]) * dt
		if dug >= _length():
			is_open = true
			visit_left = VISIT_LASTS
			next_party_in = 0.0
			taken = 0
		return
	visit_left -= dt
	next_party_in -= dt
	var is_over := visit_left <= 0.0 or taken >= int(_tuning["takes_most"])
	if next_party_in <= 0.0 and not is_over and not world.defence().is_unsafe(world):
		next_party_in = float(_tuning["party_every"])
		for i in range(int(_tuning["party"])):
			var thief := Thief.new()
			thief.comes_in = i * APART
			thieves.append(thief)
	for thief: Thief in thieves.duplicate():
		_go_on(thief, is_over, world, dt)
	if is_over and thieves.is_empty():
		_forget()


# Somebody has closed the gallery. They will come again another time, by another way.
func close(world: World) -> void:
	world.report(SimEvent.Type.GALLERY_CLOSED, world.nest.id, mouth())
	for thief in thieves:
		_drop(thief, world)
	thieves.clear()
	_forget()


func _forget() -> void:
	gallery.clear()
	dug = 0.0
	is_open = false
	next_in = float(_tuning["interval"])


# --- The gallery -------------------------------------------------------------------------------

func _length() -> float:
	var length := 0.0
	for i in range(1, gallery.size()):
		length += gallery[i].distance_to(gallery[i - 1])
	return length


# From one side of the map to the wall of the nursery that faces it, without going through rock.
func _plan(nest: NestSim, rng: Rng) -> void:
	next_in = 10.0  # If there is no way now they try again soon.
	var size := nest.terrain.size_in_tiles()
	var middle := nest.floor_below(nest.nursery) - Vector2(0.0, 0.35)
	for i in range(TRIES):
		var side := -1.0 if rng.next_float() < 0.5 else 1.0
		var down := rng.float_between(0.0, 0.25)
		var wall := Surface.first_hit(nest.terrain, middle, Vector2(side, down).normalized(), WALL_WITHIN)
		if wall.is_empty():
			continue
		var from := Vector2(FROM_SIDE if side < 0.0 else size.x - FROM_SIDE, clampf(wall["point"].y + rng.float_between(-SPREAD, SPREAD), 3.0, size.y - 1.0))
		var way := PackedVector2Array()
		var aside: Vector2 = from.direction_to(wall["point"]).orthogonal()
		for k in range(BENDS + 1):
			var share := k / float(BENDS)
			way.append(from.lerp(wall["point"], share) + aside * rng.float_between(-WINDS, WINDS) * (1.0 if k > 0 and k < BENDS else 0.0))
		if _is_free(nest.terrain, way):
			gallery = way
			dug = 0.0
			is_open = false
			return


# Whether all of this way is through soil.
func _is_free(terrain: Terrain, way: PackedVector2Array) -> bool:
	for i in range(1, way.size()):
		for k in range(8):
			var place := way[i - 1].lerp(way[i], k / 8.0)
			if terrain.material_at(terrain.cell_at(place)) != Terrain.TileMaterial.SOIL:
				return false
	return true


# --- One of them --------------------------------------------------------------------------------

func _go_on(thief: Thief, is_over: bool, world: World, dt: float) -> void:
	var nest := world.nest
	if thief.comes_in > 0.0:
		thief.comes_in -= dt
		if thief.comes_in > 0.0:
			return
		world.movement().place(thief.body, nest.terrain, mouth())
	elif not thief.body.is_on_surface() and not thief.body.crossing:
		world.movement().place(thief.body, nest.terrain, mouth())
	if _is_caught(thief, world):
		return
	if not thief.is_leaving:
		if is_over or world.defence().is_unsafe(world) or (thief.larva != null and not _can_have(thief.larva, world)):
			thief.larva = null
		if thief.larva == null and not is_over:
			thief.larva = _nearest_larva(thief.body.position, world)
		if thief.larva == null:
			thief.is_leaving = true
		elif world.brood().go_to(thief.body, thief.larva.place, world, dt * PACE):
			thief.takes_for += dt
			if thief.takes_for >= TAKES_FOR:
				_take(thief)
		return
	if thief.larva != null:
		thief.larva.place = thief.body.position
	if world.movement().follow(thief.body, nest.terrain, nest.way_to_place(mouth(), world.movement()), dt * PACE):
		if thief.larva != null:
			world.colony.larvae.erase(thief.larva)
			taken += 1
			world.report(SimEvent.Type.LARVA_STOLEN, nest.id, mouth(), thief.larva.id)
		thieves.erase(thief)


# A soldier kills it, and an ant that is steered scares it away. Returns whether it is dead.
func _is_caught(thief: Thief, world: World) -> bool:
	var place := thief.body.position
	var soldier := SpatialIndex.nearest_of(world.nest.ants, place, CAUGHT_WITHIN, func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER)
	if soldier != null:
		_drop(thief, world)
		thieves.erase(thief)
		world.report(SimEvent.Type.THIEF_DIED, world.nest.id, place, soldier.id)
		return true
	if SpatialIndex.nearest_of(world.nest.ants, place, CAUGHT_WITHIN, func(ant: Ant) -> bool: return ant.is_steered) != null:
		_drop(thief, world)
		thief.is_leaving = true
	return false


# Whether a larva is there for the taking.
func _can_have(larva: Colony.Larva, world: World) -> bool:
	return larva in world.colony.larvae and larva.is_at_home() and larva.carrier_id < 0


# The nearest that no other of them is after, or null.
func _nearest_larva(place: Vector2, world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in world.colony.larvae:
		if not _can_have(larva, world) or not Brood.is_in_nursery(larva.place, world.nest) \
				or thieves.any(func(other: Thief) -> bool: return other.larva == larva):
			continue
		if found == null or larva.place.distance_to(place) < found.place.distance_to(place):
			found = larva
	return found


func _take(thief: Thief) -> void:
	thief.larva.is_carried = true
	thief.larva.carrier_id = IN_THEIR_JAWS
	thief.larva.bed = -1
	thief.is_leaving = true


# It lets go of what it has. The larva lives, and somebody will bring it back to a bed.
func _drop(thief: Thief, world: World) -> void:
	if thief.larva != null and thief.larva.carrier_id == IN_THEIR_JAWS:
		thief.larva.carrier_id = -1
		thief.larva.is_carried = false
		thief.larva.place = world.nest.floor_below(thief.body.position)
	thief.larva = null


# The nearest of them to a place that is out of the gallery, or null.
func nearest(place: Vector2, reach: float) -> Thief:
	var found: Thief = null
	for thief in thieves:
		if thief.comes_in <= 0.0 and thief.body.position.distance_to(place) <= reach:
			reach = thief.body.position.distance_to(place)
			found = thief
	return found
