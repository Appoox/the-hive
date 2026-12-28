# sim/swimming.gd
# Ants in deep water in the nest (DESIGN.md §10.5). They do not go under: they come up to the top, paddle slowly the way that they were going, and climb out where
# there is a wall. If larvae are in the same water they make a raft of them instead: larvae float well, so they lie at the bottom, and the ants stand on them and hold
# them together, as real ants do in a flood. As many larvae as they can hold do not drown. The raft drifts to where the way out is, and there others can take the
# larvae out of it. Nobody dies of all this.
class_name Swimming
extends RefCounted

# The keys this class reads from the "swimming" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["deep", "rises", "paddles"]
const ZERO_OR_MORE: Array[String] = ["raft_holds"]
# How far in front of the wall it hangs on an ant feels for water, as Movement does, and how deep its feet are in the water when it floats, in tiles.
const FEELS_AT := 0.25
# So far off the ground that somebody is on there is water to be found, and not the ground itself, in tiles.
const OFF_GROUND := 0.12
const LEGS_IN := 0.12
# How close to a wall one has to be to climb out, in tiles, and how much the thumb has to point there, or up.
const AT_WALL := 0.22
const TO_WALL := 0.35
# How far above it the player's ant can take hold of a ceiling, in tiles.
const REACHES_UP := 0.7
# On a raft each ant takes up so much room, and each larva, in tiles. A larva is so thick, from one that has just hatched to a grown one, and lies so deep in the
# water, as a share of that. It drifts at this share of the speed of an ant that paddles.
const ANT_ROOM := 0.5
const LARVA_ROOM := 0.34
const THICK := Vector2(0.2, 0.44)
const LIES_IN := 0.62
const DRIFTS := 0.4
# Water stands no higher than this above anybody, in tiles: more than any chamber is high.
const HIGHEST := 12.0


# One stretch of the water's top, from wall to wall, with whoever floats there. In tiles.
class Pool:
	var from := 0.0
	var to := 0.0
	var top := 0.0
	var ants: Array[Ant] = []
	var larvae: Array[Colony.Larva] = []
	# Which end is nearer to the way out: -1 for the left one, and 1.
	var better := 1.0


	func has(place: Vector2) -> bool:
		return place.x >= from and place.x <= to and absf(place.y - top) <= HIGHEST

# Whether anybody floats at all: not without the section.
var is_on := false
# From so much water above its feet on an ant floats, in tiles. How fast it comes up, and how fast it paddles, in tiles a second. How many larvae each can carry.
var deep := 1.0
var rises := 1.0
var paddles := 1.0
var raft_holds := 0.0

# Where the middle of each raft is (x), and how high above the water the backs of its larvae are (y), by the place of its water: one for every whole tile that this
# begins in.
var _rafts: Dictionary[Vector2i, Vector2] = {}
var _is_any := false


# Reads and checks the "swimming" tuning section. Without one everybody walks under water. Returns null after push_error if anything is missing or out of range.
static func from_dict(swimming_tuning: Dictionary) -> Swimming:
	if not is_tuning_valid(swimming_tuning):
		return null
	var swimming := Swimming.new()
	swimming.retune(swimming_tuning)
	return swimming


static func is_tuning_valid(swimming_tuning: Dictionary) -> bool:
	return swimming_tuning.is_empty() or TuningCheck.passes("Swimming", swimming_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. {} switches it off.
func retune(swimming_tuning: Dictionary) -> void:
	is_on = not swimming_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(swimming_tuning[key]))


# One tick of `dt` seconds, before anybody else moves them.
func update(world: World, dt: float) -> void:
	var nest := world.nest
	var is_wet := is_on and nest.terrain.water != null and nest.terrain.water.count > 0
	if not is_wet and not _is_any:
		return
	_is_any = false
	var pools: Array[Pool] = []
	for ant in nest.everybody():
		if not ant.afloat and is_wet and _is_in_deep_water(ant, nest.terrain):
			_begin(ant)
		if not ant.afloat:
			continue
		_is_any = true
		var pool := _pool_at(ant.position + ant.normal * OFF_GROUND, pools, nest) if is_wet else null
		if pool == null:
			_come_down(ant, world, dt)
		else:
			pool.ants.append(ant)
	for larva in world.colony.larvae:
		if larva.scene_id != nest.id or larva.is_carried:
			larva.afloat = false
			continue
		if not larva.afloat and not (is_wet and _water_over(nest.terrain, larva.place - Vector2(0.0, OFF_GROUND)) >= deep * 0.5):
			continue
		var pool := _pool_at(larva.place - Vector2(0.0, OFF_GROUND), pools, nest) if is_wet else null
		if pool != null:
			pool.larvae.append(larva)
		elif larva.afloat:
			larva.afloat = false
			larva.place = nest.floor_below(larva.place)
	for pool in pools:
		_carry(pool, world.colony, dt)
		for ant in pool.ants:
			_paddle(ant, pool, world, dt)
	_lift_queen(nest, dt, is_wet)


# Whether the water is so deep where an ant is that it cannot keep its feet on the ground.
func _is_in_deep_water(ant: Ant, terrain: Terrain) -> bool:
	return ant.is_on_surface() and _water_over(terrain, ant.position + ant.normal * FEELS_AT) + maxf(-ant.normal.y, 0.0) * FEELS_AT >= deep


# How high the water stands above a place in the nest, in tiles: 0 if that is dry.
static func _water_over(terrain: Terrain, place: Vector2) -> float:
	var cell := terrain.cell_at(place)
	if not terrain.is_wet(cell):
		return 0.0
	while terrain.is_wet(cell + Vector2i.UP):
		cell.y -= 1
	return maxf(place.y - float(cell.y) / terrain.cells_per_tile, 0.0)


# It loses its hold.
func _begin(ant: Ant) -> void:
	ant.afloat = true
	# Where the ground is below it, it paddles on the way that it was going. From a wall it goes away from there, and from a ceiling anywhere.
	ant.paddles_to = float(ant.facing_sign) if ant.normal.y < -0.5 else signf(ant.normal.x)


# There is no water below it any more, or no top to it. So it sinks to the ground with it, and stands there again.
func _come_down(ant: Ant, world: World, dt: float) -> void:
	var on_floor := world.nest.floor_below(ant.position)
	if on_floor.y - ant.position.y <= rises * dt * 2.0:
		ant.afloat = false
		world.movement().place(ant, world.nest.terrain, on_floor)
	else:
		world.movement().drift(ant, Vector2(0.0, rises * dt * 2.0), 0.0, dt)


# The water at a place, or right below it, or null if there is none there. It is looked for only once for all that are in the same.
func _pool_at(place: Vector2, pools: Array[Pool], nest: NestSim) -> Pool:
	var terrain := nest.terrain
	for pool in pools:
		if pool.has(place) and _is_open_between(terrain, place, pool):
			return pool
	var cell := terrain.cell_at(place)
	# Somebody who floats is in it only with the feet.
	var reach := ceili(terrain.cells_per_tile * 0.6)
	while reach > 0 and not terrain.is_wet(cell) and not terrain.is_solid(cell):
		cell.y += 1
		reach -= 1
	if not terrain.is_wet(cell):
		return null
	while terrain.is_wet(cell + Vector2i.UP):
		cell.y -= 1
	var pool := Pool.new()
	var left := cell.x
	var right := cell.x
	while terrain.is_wet(Vector2i(left - 1, cell.y)):
		left -= 1
	while terrain.is_wet(Vector2i(right + 1, cell.y)):
		right += 1
	pool.from = float(left) / terrain.cells_per_tile
	pool.to = float(right + 1) / terrain.cells_per_tile
	pool.top = float(cell.y) / terrain.cells_per_tile
	pool.better = _better_end(pool, nest)
	pools.append(pool)
	return pool


# Whether nothing solid lies between a place and the top of the water above or below it.
func _is_open_between(terrain: Terrain, place: Vector2, pool: Pool) -> bool:
	var x := terrain.cell_at(place).x
	var from := mini(terrain.cell_at(place).y, terrain.cell_at(Vector2(place.x, pool.top + 0.01)).y)
	var to := maxi(terrain.cell_at(place).y, terrain.cell_at(Vector2(place.x, pool.top + 0.01)).y)
	for y in range(from, to + 1):
		if terrain.is_solid(Vector2i(x, y)):
			return false
	return true


# From which end of the water it is nearer to the way out.
func _better_end(pool: Pool, nest: NestSim) -> float:
	var away: Array[float] = []
	for x: float in [pool.from, pool.to]:
		var wall := Surface.nearest(nest.terrain, Vector2(x, pool.top - 0.12))
		var nearest := INF
		for entrance in nest.entrances:
			if not wall.is_empty() and entrance.way != null:
				nearest = minf(nearest, entrance.way.distance_from(wall["square"], wall["index"]))
		away.append(nearest)
	return -1.0 if away[0] < away[1] else 1.0


# The larvae in this water, as far as the ants there can hold them, side by side as the bottom of a raft.
func _carry(pool: Pool, colony: Colony, dt: float) -> void:
	var carried := mini(floori(pool.ants.size() * raft_holds), pool.larvae.size())
	var key := Vector2i(floori(pool.from), floori(pool.top))
	if carried == 0:
		_rafts.erase(key)
		for larva in pool.larvae:
			larva.afloat = false
		return
	var middle := 0.0
	for larva in pool.larvae:
		middle += larva.place.x / pool.larvae.size()
	var half := maxf(pool.ants.size() * ANT_ROOM, carried * LARVA_ROOM) / 2.0
	middle = _rafts[key].x if _rafts.has(key) else middle
	# Once it holds together it drifts to where they can get out.
	var goal := pool.from + half if pool.better < 0.0 else pool.to - half
	middle = move_toward(middle, goal, paddles * DRIFTS * dt)
	middle = clampf(middle, minf(pool.from + half, (pool.from + pool.to) / 2.0), maxf(pool.to - half, (pool.from + pool.to) / 2.0))
	var backs := 0.0
	for i in range(pool.larvae.size()):
		var larva := pool.larvae[i]
		if i >= carried:
			larva.afloat = false
			continue
		larva.afloat = true
		larva.bed = -1
		var thick := lerpf(THICK.x, THICK.y, colony.size_share(larva))
		backs += thick * (1.0 - LIES_IN) / carried
		var place := Vector2(clampf(middle + (i - (carried - 1) / 2.0) * LARVA_ROOM, pool.from + 0.15, pool.to - 0.15), pool.top + thick * LIES_IN)
		larva.place = larva.place.move_toward(place, rises * dt)
	_rafts[key] = Vector2(middle, backs)


# One that floats, for a tick: up to the top, and along it.
func _paddle(ant: Ant, pool: Pool, world: World, dt: float) -> void:
	var key := Vector2i(floori(pool.from), floori(pool.top))
	var is_raft := _rafts.has(key) and not pool.larvae.is_empty() and not ant.is_steered
	var middle := _rafts[key].x if is_raft else 0.0
	# On the backs of the larvae it stands higher, and dry.
	var is_on_larvae := is_raft and absf(ant.position.x - middle) < pool.larvae.size() * LARVA_ROOM / 2.0 + 0.2
	var level := pool.top - _rafts[key].y if is_on_larvae else pool.top + LEGS_IN
	var up := clampf(level - ant.position.y, -rises * dt, rises * dt)
	var is_up := absf(level - ant.position.y) <= rises * dt * 1.5
	var goes := 0.0
	if ant.is_steered:
		goes = clampf(ant.move_intent.x, -1.0, 1.0)
	elif is_raft:
		# Each has its place on the raft, side by side in the order of their ids, and holds on to its neighbours.
		var place := clampf(middle + (pool.ants.find(ant) - (pool.ants.size() - 1) / 2.0) * ANT_ROOM, pool.from + 0.2, pool.to - 0.2)
		goes = clampf((place - ant.position.x) * 4.0, -1.0, 1.0) if absf(place - ant.position.x) > 0.04 else 0.0
	else:
		if ant.paddles_to == 0.0:
			ant.paddles_to = pool.better
		goes = ant.paddles_to
	var along := clampf(ant.position.x + goes * paddles * dt, pool.from + 0.06, pool.to - 0.06) - ant.position.x
	world.movement().drift(ant, Vector2(along, up), goes, dt)
	if is_up:
		_climb_out(ant, pool, world, goes)


# At a wall it gets hold again, just above the water. The player's ant does so when the thumb points there, or up.
func _climb_out(ant: Ant, pool: Pool, world: World, goes: float) -> void:
	var terrain := world.nest.terrain
	var left := ant.position.x - pool.from
	var right := pool.to - ant.position.x
	var side := -1.0 if left < right else 1.0
	var is_there := minf(left, right) <= AT_WALL
	var place := Vector2(pool.from if side < 0.0 else pool.to, pool.top - 0.12)
	if ant.is_steered:
		var intent := ant.move_intent
		var points_up := intent.y <= -TO_WALL
		if points_up and not is_there:
			# Where the ceiling is right above it, it takes hold of that.
			var above := ant.position
			while ant.position.y - above.y <= REACHES_UP and not terrain.is_solid(terrain.cell_at(above)):
				above.y -= 0.5 / terrain.cells_per_tile
			if not terrain.is_solid(terrain.cell_at(above)):
				return
			place = above
		elif not is_there or not (points_up or intent.x * side >= TO_WALL):
			return
	elif not is_there or goes * side <= 0.0:
		return
	if terrain.is_wet(terrain.cell_at(place + Vector2(-side * 0.1, -0.05))):
		return
	ant.afloat = false
	ant.paddles_to = 0.0
	world.movement().place(ant, terrain, place)


# The queen floats as well. In the rules she stays where she is.
func _lift_queen(nest: NestSim, dt: float, is_wet: bool) -> void:
	var queen := nest.queen
	var over := _water_over(nest.terrain, queen.place - Vector2(0.0, 0.1)) + 0.1 if is_wet else 0.0
	queen.lift = move_toward(queen.lift, over - LEGS_IN if over >= deep else 0.0, rises * dt)
	_is_any = _is_any or queen.lift > 0.0
