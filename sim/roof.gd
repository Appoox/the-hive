# sim/roof.gd
# A roof that ants lay over the hill around an entrance (DESIGN.md §4.10), as wood ants do: of needles from under the pine, of leaves that have fallen, and
# of pieces that somebody has cut off plants. Small stones (Paving) lie further out, at the foot of the hill.
#
# It leads the rain away from the hole, keeps the cold out of it, and holds the hill together. In spring and summer it catches the sun, so that larvae in a
# chamber right below grow faster. At night, in the rain and in winter workers pull some of it over the hole. Whoever comes home then has to push through.
#
# Each roof is made of so many pieces, in rings around the hole, and lasts only as long as those do: needles a year, and leaves a season. So it is never
# done for good.
class_name Roof
extends RefCounted

enum Of { NOTHING, NEEDLES, LEAF, CUT_LEAF }
# What a worker does about a roof: bring pieces for it, or move those over the hole.
enum Job { BRINGS, HOLE }

# The keys this class reads from the "roof" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["roofs_every", "roof_reach", "needles_last", "leaves_last", "warms_down_to", "covered_in"]
const ZERO_OR_MORE: Array[String] = ["builders", "sheds", "insulates", "warms", "pushes_through"]
# How many rings of pieces there are, and how many pieces in each. The first ring lies right around the hole.
const RINGS := 3
const AROUND := 14
const PIECES := RINGS * AROUND
# For every worker that is at it so many others have to be idle at home, so that somebody is left for whatever comes.
const KEEPS_IDLE := 2
# How much of a hill is roofed, as a share of the way from the hole to its foot, and how far at least, in tiles.
const COVERS_HILL := 0.62
const LEAST_REACH := 1.0
# How far from the edge of the hole the first ring is, and the last one from the edge of the roof, in tiles.
const FIRST_RING := 0.2
const LAST_RING := 0.35
# How often it is looked after everything here, and for somebody who could help, in seconds.
const LOOKS_EVERY := 1.0
# How close an ant has to be to what it takes, to the place where it lays it, and, if it is the player's, to a gap in the roof, in tiles.
const TAKES_FROM := 0.45
const LAYS_WITHIN := 0.35
const LAYS_FROM := 0.9
# A worker brings so many before it goes home again, and gives up after so many seconds without getting rid of one.
const LAYS_MOST := 3
const PATIENCE := 90.0
# How far workers look for leaves, in tiles. Needles they fetch from however far: one smells the pine.
const LEAVES_WITHIN := 16.0
const NEEDLES_FROM := 0.5
# Leaves lie so thickly where one is worth fetching, as a share of a tile that is full of them.
const WORTH_IT := 0.3
# With so much of the first ring there is enough to cover the hole with. And from so little on it counts as covered.
const ENOUGH_FOR_HOLE := 0.6
const COVERED := 0.5
# It is time for that from so much darkness on, or so much rain, both from 0 to 1.
const DARK_FROM := 0.55
const RAINS_FROM := 0.12
# How much of the cold an open hole under a finished roof still keeps out, against a covered one.
const OPEN_INSULATES := 0.3
# While the worm is on it, it tears off a piece of the first ring every so many ticks.
const TEARS_EVERY := 8
# How far to both sides of the hole one still feels the warmth, in tiles, and how much of it is left at night.
const WARMS_ASIDE := 9.0
const WARM_FROM := 0.4
const AT_NIGHT := 0.5

# How long it takes until the next worker goes out for the roof, in seconds, and how many do so at a time.
var roofs_every := 1.0
var builders := 0.0
# How far a roof reaches from the edge of the hole at the most, in tiles.
var roof_reach := 1.0
# How long needles last, and leaves, in seasons.
var needles_last := 1.0
var leaves_last := 1.0
# How much of the rain a finished roof keeps out while its hole is open, and how much of the cold while that is covered, both as shares.
var sheds := 0.0
var insulates := 0.0
# How much faster larvae grow right below a finished roof while the sun shines, as a share, and down to where, in tiles.
var warms := 0.0
var warms_down_to := 1.0
# How long it takes one worker to cover the hole, or to uncover it, and how long to push through it, in seconds.
var covered_in := 1.0
var pushes_through := 0.0
var is_on := false

var _until_look := LOOKS_EVERY
var _until_send := 0.0


# Reads and checks the "roof" tuning section. Without one there are no roofs. Returns null after push_error if anything is missing or out of range.
static func from_dict(roof_tuning: Dictionary) -> Roof:
	if not is_tuning_valid(roof_tuning):
		return null
	var roof := Roof.new()
	roof.retune(roof_tuning)
	return roof


static func is_tuning_valid(roof_tuning: Dictionary) -> bool:
	return roof_tuning.is_empty() or TuningCheck.passes("Roof", roof_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(roof_tuning: Dictionary) -> void:
	var was_on := is_on
	is_on = not roof_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(roof_tuning[key]))
	# At first there is more urgent work than this.
	_until_send = minf(_until_send, roofs_every) if was_on else roofs_every


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	var surface := world.surface
	surface.pushes_through = pushes_through if is_on else 0.0
	surface.seconds_a_tick = dt
	if not is_on:
		for entrance in surface.entrances:
			entrance.roof_reach = 0.0
		return
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		for entrance in surface.entrances:
			_let_rot(entrance, world)
			# It covers the top of the hill, and grows with it. The foot is for the stones (Paving).
			entrance.roof_reach = clampf((entrance.heap_reach - entrance.radius) * COVERS_HILL, LEAST_REACH, roof_reach)
			entrance.draught = 1.0 - insulates * cover(entrance) * lerpf(OPEN_INSULATES, 1.0, entrance.lid)
			if (entrance.lid >= COVERED) != wants_hole_covered(entrance, world):
				_send_to_hole(entrance, world)
		_warm_larvae(world)
	if world.raids().is_about() and world.tick_count % TEARS_EVERY == 0:
		for entrance in surface.entrances:
			_let_worm_tear(entrance, world)
	_until_send -= dt
	if _until_send <= 0.0:
		_until_send = roofs_every if _send(world) else LOOKS_EVERY
	for scene in world.scenes:
		# A copy, because some go to the other scene.
		for ant: Ant in scene.ants.duplicate():
			if ant.is_steered:
				continue
			if ant.state != Ant.State.ROOFING:
				if ant.carried == Ant.Carried.NEEDLES:
					ant.carried = Ant.Carried.NOTHING  # It has something more urgent to do, and they fall apart.
			elif scene == world.surface:
				_go_on(ant, world, dt)
			elif ant.roof_job == Job.HOLE:
				_move_lid(ant, world, dt)
			else:
				_go_out(ant, world, dt)


# --- What there is of a roof ---------------------------------------------------------------------------

# How much of it is there, from 0 to 1.
static func cover(entrance: Entrance) -> float:
	var there := 0
	for kind in entrance.roof:
		there += 1 if kind != Of.NOTHING else 0
	return there / float(PIECES)


# The same for the ring right around the hole.
static func first_ring(entrance: Entrance) -> float:
	if entrance.roof.is_empty():
		return 0.0
	var there := 0
	for i in range(AROUND):
		there += 1 if entrance.roof[i] != Of.NOTHING else 0
	return there / float(AROUND)


# Where this piece lies on the ground.
func place_of(entrance: Entrance, number: int) -> Vector2:
	var ring := floori(number / float(AROUND))
	var out := entrance.radius + lerpf(FIRST_RING, maxf(entrance.roof_reach - LAST_RING, FIRST_RING), ring / float(RINGS - 1))
	return entrance.place + Vector2.from_angle(way_of(number)) * out


# Which way down the hill it points, in radians. The pieces of one ring lie between those of the next, as on every roof.
static func way_of(number: int) -> float:
	return TAU * (number % AROUND + 0.5 * (floori(number / float(AROUND)) % 2)) / AROUND


# The next one that is missing, from the hole outward, or -1.
static func next_missing(entrance: Entrance) -> int:
	return 0 if entrance.roof.is_empty() else entrance.roof.find(Of.NOTHING)


# One piece more. What was there is gone.
func lay(entrance: Entrance, number: int, of: Of, surface: SurfaceSim) -> void:
	if entrance.roof.is_empty():
		entrance.roof.resize(PIECES)
		entrance.roof_left.resize(PIECES)
	entrance.roof[number] = of
	entrance.roof_left[number] = 1.0
	_has_changed(surface)


func _let_rot(entrance: Entrance, world: World) -> void:
	var season := (world.daytime.length if world.daytime.length > 0.0 else Seasons.DAY) * maxf(world.seasons().days, 0.01)
	for i in range(entrance.roof.size()):
		if entrance.roof[i] == Of.NOTHING:
			continue
		entrance.roof_left[i] -= LOOKS_EVERY / (season * (needles_last if entrance.roof[i] == Of.NEEDLES else leaves_last))
		if entrance.roof_left[i] <= 0.0 or entrance.is_fallen_in:
			entrance.roof[i] = Of.NOTHING
			_has_changed(world.surface)
	if first_ring(entrance) < ENOUGH_FOR_HOLE * 0.5:
		entrance.lid = 0.0


# The worm does not mind any of it. Where it goes through the hole it takes along what lies over that, and some of what lies around.
func _let_worm_tear(entrance: Entrance, world: World) -> void:
	var worm := world.raids().worm
	if entrance.roof.is_empty() or worm.is_in_ground() or worm.distance_to(entrance.place, SceneSim.SceneId.SURFACE) > entrance.radius + FIRST_RING:
		return
	entrance.lid = 0.0
	var torn := floori(world.tick_count / float(TEARS_EVERY)) * 5 % AROUND
	if entrance.roof[torn] != Of.NOTHING:
		entrance.roof[torn] = Of.NOTHING
		_has_changed(world.surface)


# Tells the earth below which tiles are covered.
func _has_changed(surface: SurfaceSim) -> void:
	surface.roof_changes += 1
	var earth := surface.earth
	earth.roofed.resize(int(surface.size.x) * int(surface.size.y))
	earth.roofed.fill(0)
	for entrance in surface.entrances:
		if entrance.roof.is_empty():
			continue
		var far := entrance.radius + entrance.roof_reach
		for y in range(maxi(floori(entrance.place.y - far), 0), mini(ceili(entrance.place.y + far), int(surface.size.y))):
			for x in range(maxi(floori(entrance.place.x - far), 0), mini(ceili(entrance.place.x + far), int(surface.size.x))):
				var middle := Vector2(x + 0.5, y + 0.5)
				if middle.distance_to(entrance.place) <= far and entrance.roof[_nearest(entrance, middle, false)] != Of.NOTHING:
					earth.roofed[y * int(surface.size.x) + x] = 1


# The number of the piece whose place is nearest to this one: of those that are missing, or of all. -1 if there is none.
func _nearest(entrance: Entrance, place: Vector2, is_missing: bool) -> int:
	var found := -1
	var nearest := INF
	for i in range(PIECES):
		if is_missing and not entrance.roof.is_empty() and entrance.roof[i] != Of.NOTHING:
			continue
		var off := place_of(entrance, i).distance_to(place)
		if off < nearest:
			nearest = off
			found = i
	return found


# --- What it is good for ------------------------------------------------------------------------------

# How much of the water that would run in here the roof keeps out, from 0 to 1.
func keeps_out(entrance: Entrance) -> float:
	return cover(entrance) * lerpf(sheds, 1.0, entrance.lid) if is_on else 0.0


# Whether the hole is to be covered now: at night, in the rain, and all winter long, if there is enough to cover it with.
func wants_hole_covered(entrance: Entrance, world: World) -> bool:
	return first_ring(entrance) >= ENOUGH_FOR_HOLE and not entrance.is_fallen_in \
		and (world.daytime.darkness() >= DARK_FROM or world.weather().pours() >= RAINS_FROM or world.nest.is_winter)


# Whether larvae would grow faster at this place in the nest while the sun shines, so much that it is worth bringing them there.
func is_warm(place: Vector2, nest: NestSim) -> bool:
	return is_on and warms > 0.0 and nest.entrances.any(func(entrance: Entrance) -> bool: return cover(entrance) * _below(place, entrance) >= WARM_FROM)


# How well a place in the nest lies for that below an entrance, from 0 to 1.
func _below(place: Vector2, entrance: Entrance) -> float:
	return (1.0 - smoothstep(0.55, 1.0, place.y / warms_down_to)) * (1.0 - smoothstep(0.55, 1.0, absf(place.x - entrance.x) / WARMS_ASIDE))


# How much faster a larva grows at this place in the nest, as a share.
func warmth_at(place: Vector2, world: World) -> float:
	if not is_on or warms <= 0.0:
		return 0.0
	var seasons := world.seasons()
	var sun := seasons.share(Seasons.Season.SPRING) + seasons.share(Seasons.Season.SUMMER) if seasons.is_on else 1.0
	sun *= lerpf(1.0, AT_NIGHT, world.daytime.darkness()) * (1.0 - 0.5 * world.weather().pours())
	var warmest := 0.0
	for entrance in world.nest.entrances:
		warmest = maxf(warmest, cover(entrance) * _below(place, entrance))
	return warms * sun * warmest


func _warm_larvae(world: World) -> void:
	for larva in world.colony.larvae:
		larva.warmth = warmth_at(larva.place, world) if larva.is_at_home() else 0.0


# --- Workers ------------------------------------------------------------------------------------------

# Finds an idle worker for the next roof that is not finished. Returns whether there was one, and something for it to do.
func _send(world: World) -> bool:
	var nest := world.nest
	if nest.is_winter or nest.is_alarmed or world.raids().is_about() or nest.outings < 0.5:
		return false
	var at_it := world.living_ants().filter(func(ant: Ant) -> bool: return ant.state == Ant.State.ROOFING and ant.roof_job == Job.BRINGS).size()
	if at_it >= roundi(builders):
		return false
	for entrance in world.surface.entrances:
		if entrance.is_fallen_in or entrance.is_worms or next_missing(entrance) < 0:
			continue
		var ant := _spare_worker_for(entrance, nest, KEEPS_IDLE * (at_it + 1))
		if ant == null or not _choose(ant, entrance, world):
			continue
		ant.state = Ant.State.ROOFING
		ant.roof_job = Job.BRINGS
		ant.entrance_id = entrance.id
		ant.work_left = PATIENCE
		ant.stones_laid = 0
		return true
	return false


func _send_to_hole(entrance: Entrance, world: World) -> void:
	var nest := world.nest
	if nest.is_alarmed or world.raids().is_about() \
			or nest.ants.any(func(one: Ant) -> bool: return one.state == Ant.State.ROOFING and one.roof_job == Job.HOLE and one.entrance_id == entrance.id):
		return
	var ant := _idle_worker_for(entrance, nest)
	if ant == null:
		return
	ant.state = Ant.State.ROOFING
	ant.roof_job = Job.HOLE
	ant.entrance_id = entrance.id
	ant.work_left = PATIENCE


# For the hole whoever is nearest. That is done in no time.
static func _idle_worker_for(entrance: Entrance, nest: NestSim) -> Ant:
	var ant := SpatialIndex.nearest_of(nest.ants, Vector2(entrance.x, 0.0), INF, _is_idle.bind(nest))
	return ant if ant != null and nest.distance_to(entrance, ant) < INF else null


# To bring pieces, one that would not have done anything else: as far as can be from all trails, and so many others are idle besides. Whoever idles where a
# trail runs by goes out along that in a moment, and what it brings home counts for more than a roof.
static func _spare_worker_for(entrance: Entrance, nest: NestSim, others: int) -> Ant:
	if nest.has_urgent_work:
		return null
	var found: Ant = null
	var idle := 0
	var least := INF
	for ant in nest.ants:
		if not _is_idle(ant, nest):
			continue
		idle += 1
		var scent := nest.forage_scent.at(ant.position)
		if scent < least and nest.distance_to(entrance, ant) < INF:
			least = scent
			found = ant
	return found if idle > others else null


static func _is_idle(ant: Ant, nest: NestSim) -> bool:
	return ant.caste == Ant.Caste.WORKER and not ant.is_steered and ant.state == Ant.State.IDLE and ant.carried == Ant.Carried.NOTHING and ant.is_on_surface() \
		and ant.busy_left <= 0.0 and ant.chill < 0.5 and ant.hunger() < nest.hungry_from


# What this worker brings next, and from where: whatever is nearest to the entrance. Returns whether there is anything.
func _choose(ant: Ant, entrance: Entrance, world: World) -> bool:
	var surface := world.surface
	var nearest := INF
	ant.roof_of = Of.NOTHING
	for piece in surface.snippets:
		var off := piece.place.distance_to(entrance.place)
		if piece.part == Limbs.Part.LEAF and off < minf(nearest, LEAVES_WITHIN) and off > entrance.radius + entrance.roof_reach:
			nearest = off
			ant.roof_of = Of.CUT_LEAF
			ant.fetches_at = piece.place
	if surface.litter != null and world.seasons().snow < 0.5:
		var far := minf(nearest, LEAVES_WITHIN)
		for y in range(maxi(floori(entrance.place.y - far), 1), mini(ceili(entrance.place.y + far), int(surface.size.y) - 1)):
			for x in range(maxi(floori(entrance.place.x - far), 1), mini(ceili(entrance.place.x + far), int(surface.size.x) - 1)):
				if surface.litter.leaves[y * int(surface.size.x) + x] < WORTH_IT:
					continue
				var middle := Vector2(x + 0.5, y + 0.5)
				var off := middle.distance_to(entrance.place)
				if off < nearest and off > entrance.radius + entrance.roof_reach:
					nearest = off
					ant.roof_of = Of.LEAF
					ant.fetches_at = middle
	var needles := nearest_needles(entrance.place, surface)
	if needles != Vector2.INF and needles.distance_to(entrance.place) < nearest:
		ant.roof_of = Of.NEEDLES
		ant.fetches_at = needles
	return ant.roof_of != Of.NOTHING


# The nearest place under the pine where needles lie, or Vector2.INF.
func nearest_needles(from: Vector2, surface: SurfaceSim) -> Vector2:
	var found := Vector2.INF
	for trunk in surface.trunks:
		if trunk.kind != Trunk.Kind.PINE:
			continue
		# Straight toward the tree, until there are some.
		for i in range(41):
			var place := from.lerp(trunk.middle, i / 40.0)
			if has_needles_at(place, surface) and place.distance_to(from) < found.distance_to(from):
				found = place
				break
	return found


# Whether needles lie at this place, and nothing else but them.
func has_needles_at(place: Vector2, surface: SurfaceSim) -> bool:
	return is_on and not surface.is_winter and surface.trunks.any(func(trunk: Trunk) -> bool:
		return trunk.kind == Trunk.Kind.PINE and trunk.cover(place, surface.crown) >= NEEDLES_FROM and trunk.distance_to(place) > Trunk.HALF_ANT)


# In the nest, on its way out.
func _go_out(ant: Ant, world: World, dt: float) -> void:
	ant.work_left -= dt
	if ant.work_left <= 0.0 or world.defence().is_unsafe(world):
		_rest(ant)
	elif world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt):
		world.go_out(ant)


# In the nest, right below the hole: it moves needles over it, or away from it.
func _move_lid(ant: Ant, world: World, dt: float) -> void:
	var entrance := world.nest.entrance_of(ant)
	var goal := 1.0 if wants_hole_covered(entrance, world) else 0.0
	ant.work_left -= dt
	if ant.work_left <= 0.0 or world.defence().is_unsafe(world) or entrance.lid == goal:
		_rest(ant)
	elif world.movement().follow(ant, world.nest.terrain, entrance.way, dt):
		entrance.lid = move_toward(entrance.lid, goal, dt / covered_in)
		ant.pushes_for = LOOKS_EVERY  # One sees it work.


# Outside: to a piece, back to the hill with it, and home again after a few.
func _go_on(ant: Ant, world: World, dt: float) -> void:
	var surface := world.surface
	var entrance := surface.entrance_of(ant)
	ant.work_left -= dt
	var goal := entrance.place
	var number := next_missing(entrance)
	if material_in_jaws(ant) != Of.NOTHING:
		if ant.work_left <= 0.0 or number < 0:
			let_go(ant, world)
			return
		goal = place_of(entrance, number)
		if ant.position.distance_to(goal) <= LAYS_WITHIN:
			lay_what_it_has(ant, entrance, number, world)
			ant.stones_laid += 1
			ant.work_left = PATIENCE
			return
	elif ant.work_left > 0.0 and ant.stones_laid < LAYS_MOST and number >= 0 and ant.hunger() < world.nest.hungry_from and not world.nest.is_winter \
			and not world.nest.is_alarmed and not world.raids().is_about() and world.nest.outings >= 0.5:
		if ant.roof_of == Of.NOTHING and not _choose(ant, entrance, world):
			ant.stones_laid = LAYS_MOST
			return
		goal = ant.fetches_at
		if ant.position.distance_to(goal) <= TAKES_FROM:
			_take(ant, world)
			ant.roof_of = Of.NOTHING
			return
	ant.wanted_bearing = (goal - ant.position).angle()
	world.movement().walk(ant, 1.0, dt, surface)
	ant.position = surface.beside_trunks(ant.position.clamp(Vector2.ZERO, surface.size), ant.bearing)
	if goal == entrance.place and surface.is_going_in(ant):
		world.come_in(ant)
		_rest(ant)


# It takes up what it has come for, if that is still there.
func _take(ant: Ant, world: World) -> void:
	var surface := world.surface
	match ant.roof_of:
		Of.NEEDLES:
			ant.carried = Ant.Carried.NEEDLES
		Of.LEAF when surface.litter != null and surface.litter.take_leaf(ant):
			pass
		Of.CUT_LEAF when world.cutting().piece_near(surface, ant.position) != null:
			world.cutting().take(ant, surface)


static func _rest(ant: Ant) -> void:
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
	ant.pushes_for = 0.0


# --- In somebody's jaws -------------------------------------------------------------------------------

# What of all that it has in its jaws a roof could be made of.
static func material_in_jaws(ant: Ant) -> Of:
	match ant.carried:
		Ant.Carried.NEEDLES:
			return Of.NEEDLES
		Ant.Carried.LEAF:
			return Of.LEAF
		Ant.Carried.SNIPPET when ant.snippet != null and ant.snippet.part == Limbs.Part.LEAF:
			return Of.CUT_LEAF
	return Of.NOTHING


# The gap in a roof that the player's ant could fill from where it is: the entrance and the number of the piece, or nothing.
func gap_for(ant: Ant, world: World) -> Array:
	if not is_on or material_in_jaws(ant) == Of.NOTHING or ant.plant_id >= 0:
		return []
	for entrance in world.surface.entrances:
		var off := ant.position.distance_to(entrance.place)
		if entrance.is_fallen_in or off > entrance.radius + entrance.roof_reach + LAYS_FROM:
			continue
		var number := _nearest(entrance, ant.position, true)
		if number >= 0 and place_of(entrance, number).distance_to(ant.position) <= LAYS_FROM:
			return [entrance, number]
	return []


func lay_what_it_has(ant: Ant, entrance: Entrance, number: int, world: World) -> void:
	lay(entrance, number, material_in_jaws(ant), world.surface)
	ant.carried = Ant.Carried.NOTHING
	ant.snippet = null
	world.report(SimEvent.Type.ROOF_LAID, world.surface.id, place_of(entrance, number), ant.id)


# It lets go of it, wherever it is. Needles fall apart, and nobody finds them again.
func let_go(ant: Ant, world: World) -> void:
	match ant.carried:
		Ant.Carried.LEAF when world.surface.litter != null:
			world.surface.litter.let_go(ant)
		Ant.Carried.SNIPPET:
			world.cutting().let_go(ant, world)
	ant.carried = Ant.Carried.NOTHING
