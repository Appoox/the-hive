# sim/hauling.gd
# How workers carry out the spoil that digging leaves (DESIGN.md §4.3). An idle one takes
# it up when it has nothing better to do. It fetches one load after the other, takes each
# out by the nearest entrance and drops it on the heap there, until there is no more.
#
# The spoil itself lies in the nest (NestSim.spoil), and the heaps are at the entrances.
# Here is only what is done with them.
class_name Hauling
extends RefCounted

# The keys this class reads from the "nestwork" section of data/tuning.json: those that
# must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["spoil_load", "player_load"]
const ZERO_OR_MORE: Array[String] = ["heap_share", "spoil_haul_time", "haul_chance", "heap_spread"]
# Nobody drops spoil closer to a hole than this, in tiles from its edge: it would fall
# back in.
const CLEAR_OF_HOLE := 0.5
# A wall is built up to so far out from there, in tiles.
const WALL_DEPTH := 0.7
# An ant gets at loose dirt that is no further from its nose than this, in tiles.
const GRASP := 1.4
# The way to it may end on the wall across from it, and then the next bit can be this far away. After so many tries in vain an ant leaves off.
const GRASP_ACROSS := 2.1
const TRIES := 4
# Heaps are measured in handfuls of so many square tiles of ground, however much anybody carries
# at a time.
const HANDFUL := 0.2
# Whoever is shut in with a load waits for so long until it presses that into the walls, in seconds.
const WAITS_WITH_LOAD := 3.0


# The spoil of one bite, where it was dug.
class Pile:
	# The middle of the bite, in tiles.
	var place: Vector2
	# The cells that still hold spoil, from the top down. What lies on the floor goes last.
	var cells: Array[Vector2i]
	# Whether the player has put it down where more is to come (Walling). As long as that is so no worker takes it.
	var is_yours := false
	# Whether a young queen has put it into the shaft above her, which she is closing (Founding). She does not take it out of there again.
	var is_in_shaft := false

	func _init(centre: Vector2, dug: Array[Vector2i]) -> void:
		place = centre
		cells = dug


# How much ground one ant carries at a time, in square tiles, and how much the player's does.
var spoil_load: float
var player_load: float
# How long it takes to gather that, in seconds.
var spoil_haul_time: float
# How likely an idle worker is to take it up after a rest, if there is spoil that nobody
# is fetching.
var haul_chance: float
# How far a heap reaches: this many tiles from the edge of the hole, times the cube root
# of how many handfuls there are in it. Heaps of any size have the same shape.
var heap_spread: float
# How much earth there is outside for each square tile that has been dug, in cubic tiles.
var heap_share: float
# How many cells of terrain there are in a square tile.
var cells_in_tile: int


# Reads and checks the "nestwork" tuning section. Returns null after push_error if
# anything is missing or out of range.
static func from_dict(nestwork_tuning: Dictionary, terrain_tuning: Dictionary) -> Hauling:
	if not TuningCheck.passes("Hauling", nestwork_tuning, ABOVE_ZERO, ZERO_OR_MORE, []):
		return null
	if float(nestwork_tuning["haul_chance"]) > 1.0:
		push_error("Hauling: haul_chance must be at most 1, got %s." % float(nestwork_tuning["haul_chance"]))
		return null
	var hauling := Hauling.new()
	hauling.spoil_load = float(nestwork_tuning["spoil_load"])
	hauling.player_load = float(nestwork_tuning["player_load"])
	hauling.spoil_haul_time = float(nestwork_tuning["spoil_haul_time"])
	hauling.haul_chance = float(nestwork_tuning["haul_chance"])
	hauling.heap_spread = float(nestwork_tuning["heap_spread"])
	hauling.heap_share = float(nestwork_tuning["heap_share"])
	hauling.cells_in_tile = int(terrain_tuning["cells_per_tile"]) ** 2
	return hauling


# How many cells of terrain one load is, of the player's ant or of any other.
func cells_per_load(terrain: Terrain, is_players := false) -> int:
	return maxi(roundi((player_load if is_players else spoil_load) * terrain.cells_per_tile * terrain.cells_per_tile), 1)


# How many loads of spoil lie in the nest.
func loads_in(nest: NestSim) -> int:
	var loads := 0
	for pile in nest.spoil:
		loads += ceili(float(pile.cells.size()) / cells_per_load(nest.terrain)) if not pile.is_yours else 0
	return loads


# Whether an idle worker that has rested takes it up now, by chance: only if there is more
# spoil than ants on their way to it, and only while it has eaten its fill. A hungry
# colony has more urgent things to do.
#
# But if the dirt cuts it off from the food or from the way out it takes it up at once, however
# hungry it is.
func takes_up(ant: Ant, nest: NestSim, rng: Rng) -> bool:
	if not (ant.caste == Ant.Caste.WORKER or ant.helps_out) or not nest.has_dirt_to_fetch():
		return false
	var is_cut_off := nest.is_cut_off(ant)
	if nest.is_winter and not is_cut_off and not nest.sites.any(func(site: Walling.Site) -> bool: return site.is_begun):
		return false  # Nobody goes out. The dirt lies there until spring.
	if not is_cut_off and (ant.carried != Ant.Carried.NOTHING or ant.hunger() > nest.hungry_from or rng.next_float() >= haul_chance):
		return false
	var fetching := 0
	for other in nest.ants:
		if other.state == Ant.State.HAULING_SPOIL and other.carried == Ant.Carried.NOTHING:
			fetching += 1
	if fetching >= loads_in(nest):
		return false
	# It needs its jaws. Somebody will take the crumb to the store.
	nest.let_fall(ant)
	ant.state = Ant.State.HAULING_SPOIL
	ant.work_left = spoil_haul_time
	return true


# What an ant does that has got to the spoil: for a while it gathers its load, and then
# it has one and is on its way to the nearest entrance. Returns the place in the nest that
# is clear of spoil now, as {"place": Vector2}, or {} if it is still gathering.
func gather(ant: Ant, nest: NestSim, dt: float) -> Dictionary:
	ant.work_left -= dt
	if ant.work_left > 0.0:
		return {}
	# What is nearest to it, so that the way gets free from the outside in.
	var taken := nest.take_dirt(NestSim.nose_of(ant), cells_per_load(nest.terrain), GRASP, false)
	if taken.is_empty():
		taken = nest.take_dirt(NestSim.nose_of(ant), cells_per_load(nest.terrain), GRASP_ACROSS, false)
	if taken.is_empty():
		# Somebody else was quicker. Or she cannot get at it, and then she would stand there until she starves.
		nest.way_to_spoil = null
		ant.work_left = spoil_haul_time
		ant.missed += 1
		if ant.missed >= TRIES:
			ant.missed = 0
			ant.state = Ant.State.IDLE
		return {}
	ant.missed = 0
	ant.carried = Ant.Carried.SPOIL
	ant.load_cells = taken.size()
	ant.load_clay = nest.clay_taken
	ant.clay_to_press = Clay.NOT_DECIDED
	ant.entrance_id = nest.nearest_entrance(ant).id
	return {"place": nest.terrain.cell_centre(taken[0])}


# One tick of an ant with a load that has no way out at all: there is loose dirt in it, or somebody has closed it. With full jaws nobody can clear the way, and once every ant that is
# shut in had some they all stood there until they starved. So after a moment it presses its load into the walls, as a young queen does who has shut herself in (Founding), and goes on with the rest.
func press_into_wall(ant: Ant, nest: NestSim, stride: float, dt: float) -> void:
	ant.work_left -= dt
	if ant.work_left > -WAITS_WITH_LOAD:
		return
	ant.carried = Ant.Carried.NOTHING
	ant.load_cells = 0
	ant.work_left = spoil_haul_time
	go_on(ant, nest, stride)


# Puts an ant that has just come out with a load at the edge of its entrance. It is going
# to drop it somewhere on the heap, any way round and any way out. But if water has run in through `gaps` in the
# wall, one value for each direction (Weather.gaps_at), it goes to one of those, the likelier the wider that
# is, and drops it close to the hole.
func set_out(ant: Ant, surface: SurfaceSim, rng: Rng, gaps := PackedFloat32Array()) -> void:
	var bearing := rng.float_between(-PI, PI)
	var entrance := surface.entrance_of(ant)
	if Roof.cover(entrance) >= Roof.COVERED:
		gaps = PackedFloat32Array()  # The roof leads the water away, and there is no room for earth beside the hole.
	if not gaps.is_empty():
		var all := 0.0
		for gap in gaps:
			all += gap
		var left := (bearing + PI) / TAU * all
		for i in range(gaps.size()):
			left -= gaps[i]
			if left <= 0.0:
				bearing = TAU * i / gaps.size()
				break
	surface.place_at_entrance(ant, wrapf(bearing, -PI, PI))
	ant.drop_distance = _somewhere_on(entrance, rng) if gaps.is_empty() else entrance.radius + CLEAR_OF_HOLE + rng.next_float() * WALL_DEPTH


# How far from the middle of an entrance a load ends up, in tiles: anywhere on its heap.
func _somewhere_on(entrance: Entrance, rng: Rng) -> float:
	# Not onto the roof, if there is one, but around it.
	var nearest := entrance.radius + (entrance.roof_reach if Roof.cover(entrance) > 0.0 else 0.0) + CLEAR_OF_HOLE
	# The root spreads them evenly over the heap, and not thicker in the middle.
	return lerpf(nearest, maxf(entrance.heap_reach, nearest + CLEAR_OF_HOLE), sqrt(rng.next_float()))


# Which way an ant goes that carries spoil out, or has: straight away from the entrance,
# and back once it has got rid of its load.
func choose_way(ant: Ant, surface: SurfaceSim) -> void:
	if ant.carried == Ant.Carried.NOTHING:
		ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()


# Whether an ant with a load has got far enough out to drop it.
func is_far_enough(ant: Ant, surface: SurfaceSim) -> bool:
	return ant.carried == Ant.Carried.SPOIL and ant.position.distance_to(surface.entrance_of(ant).place) >= ant.drop_distance


# Drops a load on the heap that an ant has carried it to. Next time it takes as long to
# gather one again.
func drop(ant: Ant, surface: SurfaceSim) -> void:
	ant.work_left = spoil_haul_time
	heap_up(surface.entrance_of(ant), load_of(ant))
	surface.pour(surface.jaws_place(ant), load_of(ant) * heap_share, Clay.share_of(ant))
	ant.carried = Ant.Carried.NOTHING


# The player's ant puts its load down outside, wherever it is. On a heap it belongs to the heap.
func drop_by_hand(ant: Ant, surface: SurfaceSim) -> void:
	var entrance := surface.nearest_entrance(ant.position)
	if ant.position.distance_to(entrance.place) <= entrance.heap_reach + CLEAR_OF_HOLE:
		heap_up(entrance, load_of(ant))
	surface.pour(surface.jaws_place(ant), load_of(ant) * heap_share, Clay.share_of(ant))


# Pours out all that the heap at an entrance has in it, load by load, as if ants had just carried it
# out.
func strew(entrance: Entrance, surface: SurfaceSim, rng: Rng) -> void:
	var loads := ceili(entrance.heap)
	for i in range(loads):
		var place := entrance.place + Vector2.from_angle(rng.float_between(-PI, PI)) * _somewhere_on(entrance, rng)
		surface.pour(place, entrance.heap / loads * HANDFUL * heap_share)


# A young queen throws what she digs out of the hole (Founding), all around it.
func throw_out(entrance: Entrance, area: float, surface: SurfaceSim) -> void:
	heap_up(entrance, area)
	# Each time a little further round.
	surface.pour(entrance.place + Vector2.from_angle(entrance.heap * 2.4) * lerpf(entrance.radius + 0.4, entrance.heap_reach + 0.4, 0.5), area * heap_share)


# How much ground an ant carries, in square tiles.
func load_of(ant: Ant) -> float:
	return ant.load_cells / float(cells_in_tile)


# Adds so much ground to the heap at an entrance, in square tiles.
func heap_up(entrance: Entrance, area: float) -> void:
	entrance.heap += area / HANDFUL
	entrance.heap_reach = entrance.radius + heap_spread * pow(entrance.heap, 1.0 / 3.0)


# What an ant does next that has come back in without a load: it goes for another, if
# there is one and it has eaten its fill. Otherwise it is idle.
func go_on(ant: Ant, nest: NestSim, stride: float) -> void:
	if not nest.has_dirt_to_fetch() or (ant.hunger() > nest.hungry_from and not nest.is_cut_off(ant)):
		ant.state = Ant.State.IDLE
		ant.stride_left = stride
