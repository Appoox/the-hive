# sim/litter.gd
# What lies about on the surface and is in the way (DESIGN.md §10.7): leaves that fall in autumn and have rotted by
# summer, and small sticks. Everybody walks more slowly where that lies. But where many ants go, workers drag it
# aside, one leaf or stick at a time, and so there are paths. The player's ant can do that anywhere (Handling), and
# drops it wherever it likes. The large twigs that ants climb over (Obstacle) rot
# as well, over years, and new ones fall.
class_name Litter
extends RefCounted


# A small stick: where its middle is, which way it lies, and how long it is, in tiles.
class Stick:
	var place: Vector2
	var bearing: float
	var length: float

	func _init(at: Vector2, way: float, how_long: float) -> void:
		place = at
		bearing = way
		length = how_long


# The keys this class reads from the "litter" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["leaves_fall_in", "leaves_rot_in", "leaves_pace", "sticks_pace", "traffic_lasts", "twigs_last"]
const ZERO_OR_MORE: Array[String] = ["sticks", "busy", "tidies"]
# What WorldState leaves out, because it is worked out again (_mark_sticks).
const NOT_KEPT: Array[String] = ["_has_stick", "_marked_for", "_thickness", "_thick_for"]
# Every tile has its turn once in so many seconds: leaves fall and rot slowly, and there is no need to look
# more often.
const ROUND := 2.0
# From how many leaves on one of them is worth dragging away, how many it takes along, and how many lie where it
# is dropped, as shares of a tile that is full of them.
const WORTH_IT := 0.3
const TAKES := 0.45
const DROPS := 0.3
# Less than this on a tile counts as nothing, in tiles walked.
const FORGOTTEN := 0.02
# How far aside an ant drags something, in tiles, and for how long it tries, in seconds.
const ASIDE := Vector2(1.8, 3.2)
const TRIES := 9.0
# How close it is to a stick when it comes across it, in tiles, and how long sticks are.
const NEAR := 0.45
const STICK_LENGTH := Vector2(0.7, 1.5)
# Within so far of a stick's line one has to climb over it, in tiles.
const IN_THE_WAY := 0.2
# A twig gets thinner in the last part of its life, as a share of that, in so many steps. New ones fall in
# autumn, so many seconds apart.
const THINS_FROM := 0.25
const THIN_STEPS := 5
# The green stem of a plant lasts so much of what a twig does, and dries in so many steps.
const GREEN_LASTS := 0.5
const DRY_STEPS := 8.0
const TWIGS_FALL_EVERY := 90.0
# How thickly leaves fall under an oak and under a pine, as shares of the usual.
const UNDER_OAK := 1.5
const UNDER_PINE := 0.25

var leaves_fall_in := 1.0
var leaves_rot_in := 1.0
var leaves_pace := 1.0
var sticks := 0.0
var sticks_pace := 1.0
var busy := 0.0
var traffic_lasts := 1.0
var tidies := 0.0
var twigs_last := 1.0

# For every tile: how many leaves lie there, from 0 to 1, and how far ants have walked on it lately, in tiles.
var leaves := PackedFloat32Array()
var traffic := PackedFloat32Array()
var lying: Array[Stick] = []
# Goes up whenever leaves have come or gone, and whenever a stick has, so that whoever draws them can tell.
var leaf_changes := 0
var stick_changes := 0

# On which tiles there may be a stick within reach of whoever is there, and for which sticks that has been noted.
var _has_stick := PackedByteArray()
var _marked_for := Vector2i(-1, -1)
# The tiles that ants have walked on lately.
var _walked_on := PackedInt32Array()
var _until_forget := ROUND
var _width := 0
var _next := 0
var _due := 0.0
var _is_any_leaf := false
var _found_leaf := false
# For every tile how thickly leaves fall there, as a share of the usual, and for how many trees that is.
var _thickness := PackedFloat32Array()
var _thick_for := 0
# How long ago the last twig has fallen, in seconds.
var _since_twig := 0.0


# Reads and checks the "litter" tuning section. Without one there is none, and it returns null, as it does after
# push_error if anything is missing or out of range.
static func from_dict(litter_tuning: Dictionary, size: Vector2) -> Litter:
	if litter_tuning.is_empty() or not is_tuning_valid(litter_tuning):
		return null
	var litter := Litter.new()
	litter._width = int(size.x)
	litter.leaves.resize(int(size.x) * int(size.y))
	litter.traffic.resize(litter.leaves.size())
	litter.retune(litter_tuning)
	return litter


static func is_tuning_valid(litter_tuning: Dictionary) -> bool:
	return litter_tuning.is_empty() or TuningCheck.passes("Litter", litter_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(litter_tuning: Dictionary) -> void:
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		set(key, float(litter_tuning[key]))
	# A colony that was kept before there was a list of them.
	_walked_on.clear()
	for tile in range(traffic.size()):
		if traffic[tile] > 0.0:
			_walked_on.append(tile)


# The sticks that lie there from the beginning, always the same on the same ground: they come from its seed.
func strew(surface: SurfaceSim, seed_number: int) -> void:
	var chance := Rng.new(seed_number + 977)
	for i in range(roundi(sticks)):
		_let_fall(surface, chance)


# One tick of `dt` seconds. A number is drawn only when something falls.
func update(world: World, dt: float, rng: Rng) -> void:
	var seasons := world.seasons()
	var falls := seasons.share(Seasons.Season.AUTUMN) if seasons.is_on else 0.0
	var rots := seasons.share(Seasons.Season.SPRING) + seasons.share(Seasons.Season.SUMMER) if seasons.is_on else 1.0
	_forget_steps(dt)
	var change := falls * ROUND / leaves_fall_in - rots * ROUND / leaves_rot_in
	if _thick_for != world.surface.trunks.size():
		_look_at_trees(world.surface)
	# Without any leaf there is nothing to look at.
	_due = _due + leaves.size() * dt / ROUND if change > 0.0 or _is_any_leaf or _found_leaf or _next > 0 else 0.0
	var count := floori(_due)
	_due -= count
	# In local variables, because there are hundreds of tiles in every tick. The array is the same one, not a copy.
	var lies := leaves
	var next := _next
	var size := lies.size()
	for turn in range(count):
		var here := lies[next]
		if change > 0.0:
			# They fall more thickly here than there.
			var thick := (0.65 + 0.35 * sin(next * 12.9898 + floori(next / float(_width)) * 4.1414)) * (_thickness[next] if not _thickness.is_empty() else 1.0)
			lies[next] = clampf(here + change * thick, 0.0, 1.0)
			_found_leaf = _found_leaf or lies[next] > 0.0
		elif here > 0.0:
			lies[next] = clampf(here + change, 0.0, 1.0)
			_found_leaf = _found_leaf or lies[next] > 0.0
		next += 1
		if next >= size:
			next = 0
			if _is_any_leaf or _found_leaf:
				leaf_changes += 1
			_is_any_leaf = _found_leaf
			_found_leaf = false
	_next = next
	_let_twigs_rot(world, dt, rng, falls)


# Most leaves come from the oak, and hardly any from the pine. Without trees they come from somewhere, as many here as there.
func _look_at_trees(surface: SurfaceSim) -> void:
	_thick_for = surface.trunks.size()
	_thickness.clear()
	if surface.trunks.is_empty():
		return
	_thickness.resize(leaves.size())
	for tile in range(leaves.size()):
		var place := Vector2(tile % _width + 0.5, floori(tile / float(_width)) + 0.5)
		var share := surface.leaves_far
		for trunk in surface.trunks:
			var cover := trunk.cover(place, surface.crown)
			share = lerpf(share, UNDER_OAK if trunk.kind == Trunk.Kind.OAK else UNDER_PINE, cover)
		_thickness[tile] = 0.0 if surface.trunks.any(func(trunk: Trunk) -> bool: return trunk.distance_to(place) < 0.0) else share


# Half of what ants have walked anywhere is forgotten after a while. Only a few tiles are ever walked on.
func _forget_steps(dt: float) -> void:
	_until_forget -= dt
	if _until_forget > 0.0:
		return
	_until_forget = ROUND
	var kept := pow(0.5, ROUND / traffic_lasts)
	var still := PackedInt32Array()
	for tile in _walked_on:
		traffic[tile] *= kept
		if traffic[tile] < FORGOTTEN:
			traffic[tile] = 0.0
		else:
			still.append(tile)
	_walked_on = still


# How fast one walks at this place, as a share of the usual.
func pace_at(place: Vector2) -> float:
	var tile := _tile(place)
	if tile < 0:
		return 1.0
	var pace := lerpf(1.0, leaves_pace, smoothstep(0.15, 0.8, leaves[tile])) if _is_any_leaf or _found_leaf else 1.0
	if sticks_pace < 1.0 and _stick_near(place, IN_THE_WAY) != null:
		pace *= sticks_pace
	return pace


# --- Ants --------------------------------------------------------------------------------------

func is_dragging(ant: Ant) -> bool:
	return ant.carried == Ant.Carried.LEAF or ant.carried == Ant.Carried.STICK


# An ant has walked so far outside, and is here now. It may take something up that lies on a path.
func tread(ant: Ant, walked: float, rng: Rng) -> void:
	var tile := _tile(ant.position)
	if tile < 0 or walked <= 0.0:
		return
	if traffic[tile] == 0.0:
		_walked_on.append(tile)
	traffic[tile] += walked
	if traffic[tile] < busy or tidies <= 0.0 or ant.is_steered or ant.caste != Ant.Caste.WORKER or ant.carried != Ant.Carried.NOTHING \
			or not ant.state in [Ant.State.FORAGING, Ant.State.RETURNING]:
		return
	var stick := _stick_near(ant.position, NEAR)
	if stick == null and leaves[tile] < WORTH_IT:
		return
	if rng.next_float() >= tidies * walked:
		return
	var side := 1.0 if rng.next_float() < 0.5 else -1.0
	ant.drags_to = ant.position + Vector2.from_angle(ant.bearing + side * PI / 2.0) * lerpf(ASIDE.x, ASIDE.y, rng.next_float())
	ant.drags_for = TRIES
	take(ant)


# Whether there is something here that the player's ant can take up: a stick, or enough leaves.
func has_some_at(place: Vector2) -> bool:
	var tile := _tile(place)
	return _stick_near(place, NEAR) != null or (tile >= 0 and leaves[tile] >= WORTH_IT)


func has_stick_at(place: Vector2) -> bool:
	return _stick_near(place, NEAR) != null


# It takes up what lies here, a stick rather than a leaf.
func take(ant: Ant) -> void:
	var stick := _stick_near(ant.position, NEAR)
	if stick != null:
		ant.carried = Ant.Carried.STICK
		ant.stick_length = stick.length
		lying.erase(stick)
		stick_changes += 1
	else:
		var tile := _tile(ant.position)
		ant.carried = Ant.Carried.LEAF
		leaves[tile] = maxf(leaves[tile] - TAKES, 0.0)
		leaf_changes += 1


# It takes a leaf from here, whatever else may lie there. Returns whether there was one.
func take_leaf(ant: Ant) -> bool:
	var tile := _tile(ant.position)
	if tile < 0 or leaves[tile] <= 0.0:
		return false
	ant.carried = Ant.Carried.LEAF
	leaves[tile] = maxf(leaves[tile] - TAKES, 0.0)
	leaf_changes += 1
	return true


# One tick in the life of an ant that drags something aside.
func drag(ant: Ant, surface: SurfaceSim, movement: Movement, dt: float) -> void:
	ant.drags_for -= dt
	ant.wanted_bearing = (ant.drags_to - ant.position).angle()
	movement.walk(ant, 1.0, dt, surface)
	if ant.drags_for <= 0.0 or ant.position.distance_to(ant.drags_to) < 0.35:
		let_go(ant)


func let_go(ant: Ant) -> void:
	if ant.carried == Ant.Carried.STICK:
		lying.append(Stick.new(ant.position + Vector2.from_angle(ant.bearing) * 0.4, wrapf(ant.bearing + PI / 2.0, -PI, PI), ant.stick_length))
		stick_changes += 1
	elif ant.carried == Ant.Carried.LEAF:
		var tile := _tile(ant.position)
		if tile >= 0:
			leaves[tile] = minf(leaves[tile] + DROPS, 1.0)
			leaf_changes += 1
	ant.carried = Ant.Carried.NOTHING


# --- What falls and rots --------------------------------------------------------------------------

# Every ant outside asks this on every tick, and hardly ever is there one.
func _stick_near(place: Vector2, reach: float) -> Stick:
	if _marked_for != Vector2i(stick_changes, lying.size()):
		_mark_sticks()
	var tile := _tile(place)
	if tile >= 0 and _has_stick[tile] == 0:
		return null
	for stick in lying:
		var off := place - stick.place
		if absf(off.x) > stick.length or absf(off.y) > stick.length:
			continue
		var way := Vector2.from_angle(stick.bearing)
		var along := clampf(off.dot(way), -stick.length / 2.0, stick.length / 2.0)
		if off.distance_to(way * along) < reach:
			return stick
	return null


# Notes on which tiles there may be a stick within reach.
func _mark_sticks() -> void:
	_marked_for = Vector2i(stick_changes, lying.size())
	_has_stick.resize(leaves.size())
	_has_stick.fill(0)
	for stick in lying:
		var half := Vector2.ONE * (stick.length / 2.0 + NEAR)
		var from := Vector2i((stick.place - half).floor())
		var to := Vector2i((stick.place + half).floor())
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var tile := _tile(Vector2(x, y))
				if tile >= 0:
					_has_stick[tile] = 1


# What is left of a plant from last year falls over, and lies there as a stick. `number` says how. There are never many more of them than at
# the beginning: the oldest rot.
func let_stalk_fall(place: Vector2, height: float, number: int) -> void:
	lying.append(Stick.new(place, wrapf(number * 2.39996, -PI, PI), clampf(height * 0.4, STICK_LENGTH.x, STICK_LENGTH.y)))
	if lying.size() > sticks * 1.5:
		lying.remove_at(0)
	stick_changes += 1


func _let_fall(surface: SurfaceSim, chance: Rng) -> void:
	var place := Vector2(chance.float_between(3.0, surface.size.x - 3.0), chance.float_between(3.0, surface.size.y - 3.0))
	var stick := Stick.new(place, chance.float_between(-PI, PI), chance.float_between(STICK_LENGTH.x, STICK_LENGTH.y))
	if surface.entrances[0].place.distance_to(place) > 3.0 and surface.obstacle_near(place) == null and not surface.has_root_at(place):
		lying.append(stick)
		stick_changes += 1


# A large twig lasts `twigs_last` seasons, or half as long or half as long again. In autumn others fall, and small
# sticks with them, until there are as many as at the beginning.
func _let_twigs_rot(world: World, dt: float, rng: Rng, falls: float) -> void:
	var surface := world.surface
	var season := (world.daytime.length if world.daytime.length > 0.0 else Seasons.DAY) * maxf(world.seasons().days, 0.1)
	for obstacle in surface.obstacles:
		if obstacle.kind != Obstacle.Kind.TWIG:
			continue
		if obstacle.left <= 0.0:
			# How old it is already nobody knows. It is the same every time on the same ground.
			obstacle.left = twigs_last * season * (0.15 + 1.35 * fposmod(obstacle.from.x * 0.731 + obstacle.from.y * 0.377, 1.0))
			obstacle.lasts = twigs_last * season
			if obstacle.is_green:
				# The stem of a plant that somebody has cut (Cutting) is soft, and rots sooner.
				obstacle.lasts *= GREEN_LASTS
				obstacle.left = obstacle.lasts
			obstacle.full = obstacle.radius
		if obstacle.is_green and ceilf(obstacle.left / obstacle.lasts * DRY_STEPS) != ceilf((obstacle.left - dt) / obstacle.lasts * DRY_STEPS):
			surface.obstacle_changes += 1  # It gets a little browner.
		obstacle.left -= dt
		var thin := ceilf(clampf(obstacle.left / (obstacle.lasts * THINS_FROM), 0.0, 1.0) * THIN_STEPS) / THIN_STEPS
		var radius := obstacle.full * lerpf(0.35, 1.0, thin)
		if not is_equal_approx(radius, obstacle.radius):
			obstacle.radius = radius
			surface.obstacle_changes += 1
	for obstacle in surface.obstacles:
		if obstacle.kind == Obstacle.Kind.TWIG and obstacle.left <= 0.0:
			surface.take_away(obstacle)
			break
	if falls <= 0.5:
		return
	_since_twig += dt
	if _since_twig >= TWIGS_FALL_EVERY:
		_since_twig = 0.0
		surface.let_twig_fall(rng)
		if lying.size() < roundi(sticks):
			_let_fall(surface, rng)


func _tile(place: Vector2) -> int:
	var x := floori(place.x)
	var tile := floori(place.y) * _width + x
	return tile if x >= 0 and x < _width and tile >= 0 and tile < leaves.size() else -1
