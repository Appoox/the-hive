# sim/cutting.gd
# Cutting plants, as real ants do it (DESIGN.md §10.11). On a leaf an ant turns around its hind legs, while one of its jaws slices through the
# leaf like a knife, and a half-moon comes off. The player draws that arc with the thumb. At a stem, a twig or a stalk it gnaws, by short strokes
# of the thumb, until that breaks and falls with all that grows out of it.
#
# Where the player has begun to gnaw workers go on, until it is through. The deeper the notch is the further it leans over to that side, and whatever
# is under it when it falls gets it on the back. What comes off a leaf an
# ant carries in its jaws, or it falls. Out of a cut stem runs sweet sap. Leaves grow again after a while, and a plant that lives for several
# years grows new stems in spring, but every cut takes strength out of its root, and without any it dies.
class_name Cutting
extends RefCounted


# A piece of a plant that has been cut off and lies somewhere, or that an ant has in its jaws: a leaf or a part of it, a blossom, or a half-moon.
class Snippet:
	# What it is of, so that it can be drawn: which plant and of which species, which of its leaves or blossoms, how long that was, in tiles, and how
	# many seasons after the last winter it came off.
	var plant_id := 0
	var species: Plant.Species
	var part: Limbs.Part
	var number := 0
	var length := 1.0
	var year := 0.0
	# Which piece of that: from here to there along it, as shares, and the half-moons that it had lost already. Or it is a half-moon itself. Of each
	# (x: how far along its middle is, y: at which edge, 1 or -1, z: how far that reaches, as shares of the length).
	var from := 0.0
	var to := 1.0
	var moons: Array = []
	var is_half_moon := false
	var moon := Vector3.ZERO
	# Where it lies, in tiles, which way it points, and how old it is, in seconds.
	var place := Vector2.ZERO
	var bearing := 0.0
	var age := 0.0

	# How much there is of it, in tiles, from one end to the other.
	func reach() -> float:
		return moon.z * length * 2.0 if is_half_moon else length * (to - from)


# Whatever is beyond this place on a limb has broken off, and is on its way down.
class Fall:
	var plant_id := 0
	var limb := 0
	# How far it has tipped over, in radians, and how fast it does that.
	var angle := 0.0
	var speed := 0.0


# The keys this class reads from the "cutting" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["arc_speed", "half_moon", "stem_strokes", "leaves_back_in", "wilts_in"]
const ZERO_OR_MORE: Array[String] = ["root_costs", "root_recovers", "helpers", "helper_strokes", "sap", "crushes", "pins_for"]

# An ant that slices leaves off if the thumb does not go on for so long, in seconds.
const RESTS_FOR := 0.45
# It tells about it whenever it has got this much further round, in radians. When the thumb has turned this far the half-moon is through: nobody
# draws a whole half circle.
const TELLS_EVERY := 0.17
const HALF_ROUND := PI * 0.75
# On a leaf that is no wider than this, from the middle to its edge, in tiles, there is no room for a half-moon: it is cut right across.
const NARROW := 0.14
# Two half-moons at the same edge of a leaf are at least so far apart, as a share of how large they are. An ant that has no room where it stands
# looks for some up to this far along the leaf, as a share of its length, so often.
const APART := 1.3
const LOOKS_ALONG := 0.36
const LOOKS := 7
# No half-moon begins nearer to the stalk or to the tip than this, as shares of the length.
const FIRST := 0.14
const LAST := 0.84
# A stem counts as much for its root as so many leaves for every tile that it is long, if it is as thick as that of a sunflower.
const STEM_COUNTS := 4.0
# Gnawing goes on in the same notch if that is no further away than this, in tiles. Below this place of a stem, as a share, nobody gets at it.
const NOTCH_REACH := 0.4
# The jaws of an ant are so far ahead of its middle, in tiles.
const JAWS_AHEAD := 0.36
# One that is no deeper than this closes again by itself, all of it in so many seconds, and workers do not go on with it: the thumb may have meant
# something else.
const SLIGHT := 0.2
const CLOSES_IN := 30.0
# From this depth on the plant leans over, so far just before it breaks, in radians. Then it falls the faster the less it stands upright, and it
# has this much of a push at the beginning, in radians a second. Lying it has tipped over so far.
const BENDS_FROM := 0.3
const BENDS_TO := 0.3
const PUSH := 0.55
const LIES := PI / 2.0
# Nobody bothers with a stub that is shorter than this, in tiles.
const STUB := 1.0
const LOWEST := 0.04
# Wood is so much harder than anything green. And however thin something is, it takes this many strokes.
const WOOD := 1.6
const LEAST_STROKES := 3.0
const SUNFLOWER_THICK := 0.15
# A stem that has fallen and is at least as thick and as long as this, in tiles, lies there for ants to climb over (Obstacle).
const LIES_THICK := 0.045
const LIES_LONG := 1.0
# There are never more pieces lying about than this. And how close one is taken up from, in tiles.
const MOST_SNIPPETS := 90
# What a leaf that has begun to come again notes instead of a time: whether what is left of it gets longer, or a new one grows in its place.
const LENGTHENS := -1.0
const NEW_ONE := -2.0
# In so many seconds it is as long as the old one was.
const GROWS_IN := 40.0
const TAKES_WITHIN := 0.7
# How often leaves are looked after, in seconds.
const LOOKS_EVERY := 1.0
# How far workers come to go on with a notch, in tiles.
const HELPS_FROM := 7.0

var arc_speed := 1.0
var half_moon := 1.0
var stem_strokes := 1.0
var leaves_back_in := 1.0
var wilts_in := 1.0
var root_costs := 0.0
var root_recovers := 0.0
var helpers := 0.0
var helper_strokes := 0.0
var sap := 0.0
# What the stem of a sunflower does to a worm that it falls on: how much health that costs it, and for how long it holds it down, in seconds. Thinner
# ones do less.
var crushes := 0.0
var pins_for := 0.0
var is_on := false

# What is on its way down now.
var falls: Array[Fall] = []

var _until_look := LOOKS_EVERY


# Reads and checks the "cutting" tuning section. Without one nobody cuts anything. Returns null after push_error if anything is missing or out of
# range.
static func from_dict(cutting_tuning: Dictionary) -> Cutting:
	if not is_tuning_valid(cutting_tuning):
		return null
	var cutting := Cutting.new()
	cutting.retune(cutting_tuning)
	return cutting


static func is_tuning_valid(cutting_tuning: Dictionary) -> bool:
	return cutting_tuning.is_empty() or TuningCheck.passes("Cutting", cutting_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(cutting_tuning: Dictionary) -> void:
	is_on = not cutting_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(cutting_tuning[key]))


# One tick of `dt` seconds: what has broken off falls over, what lies about wilts, and leaves grow again.
func update(world: World, dt: float) -> void:
	var surface := world.surface
	if world.is_rival():
		return
	if world.is_kin:
		# What lies about out there and grows again is up to the first nest of the colony. This one only has its own ants there.
		_until_look -= dt
		if is_on and surface.plants != null and _until_look <= 0.0:
			_until_look += LOOKS_EVERY
			_look_after_workers(world)
		return
	for fall: Fall in falls.duplicate():
		_tip_over(fall, world, dt)
	for snippet in surface.snippets:
		snippet.age += dt
	if not surface.snippets.is_empty():
		if world.seasons().snow >= 1.0:
			surface.snippets.clear()  # They rot under the snow.
			surface.snippet_changes += 1
		elif surface.snippets[0].age > wilts_in * 2.0:
			surface.snippets.pop_front()
			surface.snippet_changes += 1
	if not is_on or surface.plants == null:
		return
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look += LOOKS_EVERY
	var is_growing := surface.plants.is_growing(world)
	for plant in surface.plants.all:
		if plant.cuts > 0 and not plant.is_dying:
			_let_close(plant)
			if is_growing:
				_let_grow(plant)
	surface.drops = surface.drops.filter(func(drop: SurfaceSim.FoodSource) -> bool: return not drop.is_sap or drop.crumbs > 0)
	_look_after_workers(world)


func _look_after_workers(world: World) -> void:
	for scene in world.scenes:
		for ant in scene.ants:
			if ant.carried == Ant.Carried.SNIPPET and not ant.is_steered and ant.state != Ant.State.ROOFING and not _takes_it_home(ant, world):
				let_go(ant, world)  # The player has gone on as another one.
	_call_helpers(world)


# Whether it is for the garden (Harvest), and not only left over in its jaws.
static func _takes_it_home(ant: Ant, world: World) -> bool:
	return world.garden().is_on and (ant.state == Ant.State.CLIMBING or ant.state == Ant.State.RETURNING or ant.state == Ant.State.GARDENING or ant.state == Ant.State.FLEEING or ant.scene_id == SceneSim.SceneId.NEST)


# --- Slicing a leaf --------------------------------------------------------------------------------------

# Whether the player's ant is somewhere where an arc of the thumb cuts something.
func can_slice(ant: Ant, world: World) -> bool:
	if not is_on or ant.plant_id < 0 or ant.fall_speed > 0.0 or ant.caste != Ant.Caste.WORKER or world.surface.plants == null:
		return false
	var plant := world.surface.plants.find(ant.plant_id)
	var limb := world.climbing().limbs_of(plant, world).find(ant.limb) if plant != null else null
	return limb != null and limb.part == Limbs.Part.LEAF


# The thumb has gone so much further round, in radians. The ant goes after it as fast as it can.
func go_round(ant: Ant, turned: float) -> void:
	if turned == 0.0 or ant.plant_id < 0:
		return
	if ant.arc_way != 0.0 and ant.arc_way != signf(turned):
		stop(ant)  # The thumb goes back, so it begins anew, that way round.
	ant.arc_way = signf(turned)
	ant.arc_due = clampf(ant.arc_due + turned, -HALF_ROUND, HALF_ROUND)


# What the player's ant does on a leaf while the thumb draws an arc. Returns whether it cuts, and so does nothing else.
func slices(ant: Ant, limbs: Limbs, plant: Plant, dt: float, world: World) -> bool:
	if ant.arc_due == 0.0 and not ant.is_slicing:
		return false
	var limb := limbs.find(ant.limb)
	if not is_on or limb.part != Limbs.Part.LEAF or (not ant.is_slicing and not _begins(ant, limb, plant)):
		stop(ant)
		return false
	if ant.arc_due == 0.0:
		ant.arc_rest += dt
		if ant.arc_rest >= RESTS_FOR:
			stop(ant)
		return true
	ant.arc_rest = 0.0
	var step := minf(absf(ant.arc_due), deg_to_rad(arc_speed) * dt)
	ant.arc_due = move_toward(ant.arc_due, 0.0, step)
	var before := ant.sliced
	ant.sliced += step
	if floori(ant.sliced / TELLS_EVERY) > floori(before / TELLS_EVERY):
		world.report(SimEvent.Type.LEAF_SLICED, ant.scene_id, ant.position, ant.id)
	if ant.sliced >= HALF_ROUND - 0.001:
		_take_piece(ant, limb, plant, world)
	return true


# It leaves off, and whatever it has not cut through holds together again.
func stop(ant: Ant) -> void:
	ant.arc_due = 0.0
	ant.arc_way = 0.0
	ant.arc_rest = 0.0
	ant.sliced = 0.0
	ant.is_slicing = false


# Puts its hind feet on the edge of the leaf where there is room for a half-moon: as near as possible, and rather at the edge where one sees what it
# does. If there is none any more, or the leaf is too narrow, or this is only the stalk, it cuts right across. Returns whether it can begin.
func _begins(ant: Ant, limb: Limbs.Limb, plant: Plant) -> bool:
	var from := limb.blade_from()
	var blade := limb.length() * (1.0 - from) * plant.grown
	ant.slice_side = 0
	ant.slice_at = clampf(ant.limb_at, 0.06, 0.95)
	if (limb.left >= 1.0 or limb.is_new) and ant.limb_at >= from:
		var here := (ant.limb_at - from) / (1.0 - from)
		var side := 1 if Climbing.nearer(across(limb, ant.slice_at)) > 0.0 else -1
		for i in range(LOOKS * 4):
			var off := floori(i / 4.0) * LOOKS_ALONG / LOOKS * (1.0 if i % 4 < 2 else -1.0)
			var at := clampf(here + off, FIRST, LAST)
			var edge := side if i % 2 == 0 else -side
			if Limbs.edge_of_leaf(plant.species, at) * blade > NARROW and _has_room(plant, limb.id, at, edge, blade):
				ant.slice_side = edge
				ant.slice_at = from + at * (1.0 - from)
				break
	# It turns the same way round as the thumb. So it begins at one end of the half-moon or at the other.
	var back := Climbing.seen(-limb.way_at(ant.slice_at))
	var inward := Climbing.seen(-across(limb, ant.slice_at) * (ant.slice_side if ant.slice_side != 0 else 1))
	ant.slice_way = 1.0 if signf(back.cross(inward)) == signf(ant.arc_due) else -1.0
	ant.is_slicing = true
	ant.sliced = 0.0
	return true


# Whether a leaf is so narrow everywhere that there is no room for a half-moon.
func is_narrow(plant: Plant, leaf: Limbs.Limb) -> bool:
	var blade := leaf.length() * (1.0 - leaf.blade_from()) * plant.grown
	for i in range(1, 10):
		if Limbs.edge_of_leaf(plant.species, i / 10.0) * blade > NARROW:
			return false
	return true


# Whether there is room for a half-moon so far along the blade of a leaf, as a share, at either edge.
func has_room_at(plant: Plant, leaf: Limbs.Limb, at: float) -> bool:
	var blade := leaf.length() * (1.0 - leaf.blade_from()) * plant.grown
	return is_on and Limbs.edge_of_leaf(plant.species, at) * blade > NARROW and (_has_room(plant, leaf.id, at, 1, blade) or _has_room(plant, leaf.id, at, -1, blade))


func _has_room(plant: Plant, limb: int, at: float, side: int, blade: float) -> bool:
	var size := moon_size(plant.species, at, blade)
	for bite: Vector3 in plant.bites.get(limb, []):
		if roundi(bite.y) == side and absf(bite.x - at) < (size + bite.z) / 2.0 * APART:
			return false
	return true


# How wide a leaf is where an ant cuts it, from its middle to its edge, in tiles of a full-grown plant.
static func width_at(limb: Limbs.Limb, species: Plant.Species, at: float) -> float:
	var from := limb.blade_from()
	return Limbs.edge_of_leaf(species, (at - from) / (1.0 - from)) * limb.length() * (1.0 - from)


# Which way across a leaf leads to its first edge.
static func across(limb: Limbs.Limb, at: float) -> Vector3:
	return limb.way_at(at).cross(Climbing.out_of(limb, at)).normalized()


# How far a half-moon there reaches from its middle, as a share of the length of the leaf, which is `blade` tiles long: no further than that the
# rib in the middle still holds.
func moon_size(species: Plant.Species, at: float, blade: float) -> float:
	return minf(half_moon / maxf(blade, 0.05), Limbs.edge_of_leaf(species, at) * 0.92)


# The arc is closed: the ant has the piece in its jaws, or if there is something in them already it falls.
func _take_piece(ant: Ant, limb: Limbs.Limb, plant: Plant, world: World) -> void:
	var at := ant.slice_at
	var side := ant.slice_side
	stop(ant)
	var piece := _piece_of(plant, limb, world)
	var from := limb.blade_from()
	if side == 0:
		piece.from = clampf((at - from) / (1.0 - from), 0.0, 0.95) * piece.to
		plant.cut[limb.id] = at * limb.left
		plant.bites.erase(limb.id)
	else:
		var u := (at - from) / (1.0 - from)
		piece.is_half_moon = true
		piece.moon = Vector3(u, side, moon_size(plant.species, u, limb.length() * (1.0 - from) * plant.grown))
		piece.moons = []
		var bites: Array = plant.bites.get(limb.id, [])
		bites.append(piece.moon)
		plant.bites[limb.id] = bites
	plant.regrows[limb.id] = leaves_back_in
	plant.cuts += 1
	_cost_root(plant, (1.0 if side == 0 else 0.3) / mass_of(Limbs.uncut(plant, world).all))
	world.report(SimEvent.Type.LEAF_CUT, ant.scene_id, ant.position, ant.id)
	world.harvest().note(plant)
	if ant.carried == Ant.Carried.NOTHING:
		ant.carried = Ant.Carried.SNIPPET
		ant.snippet = piece
	else:
		let_fall(piece, ant.position, ant.perch.z, world)
	if side != 0:
		ant.limb_at = at
	elif plant.cut[limb.id] <= Limbs.STUB_FROM:
		world.climbing().fall(ant, world)
	else:
		ant.limb_at = 0.9  # On what is left.


# All that there is of this leaf or blossom.
func _piece_of(plant: Plant, limb: Limbs.Limb, world: World) -> Snippet:
	var piece := Snippet.new()
	piece.plant_id = plant.id
	piece.species = plant.species
	piece.part = limb.part
	piece.number = limb.number
	piece.year = world.seasons().year if world.seasons().is_on else 1.5
	piece.moons = plant.bites.get(limb.id, []).duplicate()
	var points := limb.points if limb.left >= 1.0 or limb.is_new else limb.whole
	var blade := points[-2].distance_to(points[-1])
	piece.length = blade * plant.grown
	if points != limb.points:
		piece.to = clampf(points[-2].distance_to(limb.points[-1]) / maxf(blade, 0.001), 0.0, 1.0) if limb.points.size() == points.size() else 0.0
	return piece


# --- Gnawing at a stem -----------------------------------------------------------------------------------

# Whether strokes of the thumb get through what the ant is on, and not through a leaf.
static func can_gnaw(limb: Limbs.Limb) -> bool:
	return limb != null and not limb.is_flat()


# Where along a limb an ant has its jaws, as a share.
func _jaws_at(ant: Ant, limb: Limbs.Limb, plant: Plant) -> float:
	return clampf(ant.limb_at + ant.limb_way * JAWS_AHEAD / maxf(limb.length() * plant.grown, 0.1), LOWEST, 0.97)


# How many strokes it takes to get through this.
func strokes_for(limb: Limbs.Limb, plant: Plant) -> float:
	var thick := limb.half_width * plant.grown / SUNFLOWER_THICK
	return maxf(stem_strokes * pow(thick, 1.4) * (WOOD if plant.is_woody() else 1.0), LEAST_STROKES)


# Which way the thumb has to stroke for the player's ant to gnaw at what it is on, as seen on the screen, or ZERO if there is nothing to gnaw at.
func way_to_gnaw(ant: Ant, world: World) -> Vector2:
	if not is_on or ant.plant_id < 0 or ant.fall_speed > 0.0 or ant.caste != Ant.Caste.WORKER or world.surface.plants == null:
		return Vector2.ZERO
	var plant := world.surface.plants.find(ant.plant_id)
	var limb := world.climbing().limbs_of(plant, world).find(ant.limb) if plant != null else null
	if not can_gnaw(limb) or _is_stub(limb, plant) or is_falling(plant, ant.limb):
		return Vector2.ZERO
	return Climbing.seen(-Climbing.out_of(limb, ant.limb_at) * ant.limb_side).normalized()


# Nobody bothers with the short end that is left of something.
func _is_stub(limb: Limbs.Limb, plant: Plant) -> bool:
	return limb.left < 1.0 and limb.length() * plant.grown < STUB


func is_falling(plant: Plant, limb: int) -> bool:
	return falls.any(func(fall: Fall) -> bool: return fall.plant_id == plant.id and fall.limb == limb)


# An ant makes so many strokes at the limb that it is on, where it is.
func gnaw(ant: Ant, limbs: Limbs, plant: Plant, strokes: float, world: World) -> void:
	var limb := limbs.find(ant.limb)
	if not is_on or strokes <= 0.0 or not can_gnaw(limb) or _is_stub(limb, plant) or is_falling(plant, limb.id):
		return
	var notch: Vector4 = plant.notches.get(limb.id, Vector4(-1.0, 0.0, 0.0, 0.0))
	var jaws := _jaws_at(ant, limb, plant)
	if notch.x < 0.0 or absf(notch.x - jaws) * limb.length() * plant.grown > NOTCH_REACH:
		notch = Vector4(jaws, 0.0, ant.limb_side, 0.0)
	notch.y = minf(notch.y + strokes / strokes_for(limb, plant), 1.0)
	plant.notches[limb.id] = notch
	_bend(plant, limb, notch)
	world.report(SimEvent.Type.STEM_GNAWED, ant.scene_id, ant.position, ant.id)
	if notch.y >= 1.0:
		_break_off(plant, limb, world)


# The deeper the notch, the further it leans over.
func _bend(plant: Plant, limb: Limbs.Limb, notch: Vector4) -> void:
	var angle := BENDS_TO * smoothstep(BENDS_FROM, 1.0, notch.y)
	if angle > 0.0 or plant.tipped.has(limb.id):
		var to := _falls_to(limb, notch)
		plant.tipped[limb.id] = Vector4(notch.x, to.x, to.y, angle)
	plant.cuts += 1


# It gives way at the notch, and everything beyond that falls over to the side that the notch is on, because nothing holds it there. Whoever is on
# it lets go.
func _break_off(plant: Plant, limb: Limbs.Limb, world: World) -> void:
	var notch: Vector4 = plant.notches[limb.id]
	var fall := Fall.new()
	fall.plant_id = plant.id
	fall.limb = limb.id
	fall.angle = plant.tipped[limb.id].w
	fall.speed = PUSH
	falls.append(fall)
	plant.notches.erase(limb.id)
	var gone := world.climbing().limbs_of(plant, world).beyond(limb.id, notch.x)
	for ant: Ant in world.surface.ants_of_colony().duplicate():
		if ant.plant_id == plant.id and ant.fall_speed <= 0.0 and gone.any(func(one: Limbs.Limb) -> bool: return one.id == ant.limb) and (ant.limb != limb.id or ant.limb_at > notch.x + 0.02):
			world.climbing().fall(ant, world)
	world.report(SimEvent.Type.STEM_BROKE, world.surface.id, plant.place, plant.id)


# One tick of something that falls over: like a pole that stands on its end.
func _tip_over(fall: Fall, world: World, dt: float) -> void:
	var plant := world.surface.plants.find(fall.plant_id) if world.surface.plants != null else null
	if plant == null or not plant.tipped.has(fall.limb):
		falls.erase(fall)
		return
	var tipped: Vector4 = plant.tipped[fall.limb]
	var whole := Limbs.straight(plant, world)
	var limb := whole.find(fall.limb)
	var long := limb.length() * plant.grown * (1.0 - tipped.x) if limb != null else 0.0
	fall.speed += 1.5 * world.movement().gravity * sin(fall.angle) / maxf(long, 0.5) * dt
	fall.angle = minf(fall.angle + fall.speed * dt, LIES)
	plant.tipped[fall.limb] = Vector4(tipped.x, tipped.y, tipped.z, fall.angle)
	plant.cuts += 1
	if fall.angle < LIES:
		return
	falls.erase(fall)
	plant.tipped.erase(fall.limb)
	if limb != null:
		_lay_down(plant, whole, limb, tipped, world)


# It hits the ground. The seeds come off, the leaves and blossoms lie around it, and the stem stays there.
func _lay_down(plant: Plant, limbs: Limbs, limb: Limbs.Limb, tipped: Vector4, world: World) -> void:
	var gone := limbs.beyond(limb.id, tipped.x)
	var hinge := limb.point_at(tipped.x) * plant.grown
	var to := Vector2(tipped.y, tipped.z)
	_drop_seeds(plant, limbs, limb, tipped.x, gone, hinge, to, world)
	var share := mass_of(gone) / mass_of(Limbs.uncut(plant, world).all)
	for one in gone:
		# An ear is nothing without its grains.
		if one.part == Limbs.Part.LEAF or one.part == Limbs.Part.HEAD:
			var piece := _piece_of(plant, one, world)
			if piece.to < 0.1:
				continue
			var middle := _lands(one.point_at(0.5) * plant.grown, hinge, to)
			var tip := _lands(one.point_at(1.0) * plant.grown, hinge, to)
			piece.bearing = (tip - middle).angle() if tip != middle else to.angle()
			_lay(piece, plant.place + middle, world)
	_lay_stem(plant, limb, tipped.x, hinge, to, world)
	plant.cut[limb.id] = tipped.x * limb.left
	plant.cuts += 1
	for ant in world.surface.ants_of_colony():
		if ant.plant_id == plant.id and ant.limb == limb.id:
			ant.limb_at = minf(ant.limb_at / tipped.x, 1.0)  # Its place on what is left.
	_cost_root(plant, share)
	if limb.part == Limbs.Part.STEM and not plant.lives_on() and plant.species != Plant.Species.WHEAT:
		plant.is_dying = true  # It lives for one year only, and that was its one stem.
	_let_sap_run(plant, limb, world)
	world.report(SimEvent.Type.STEM_LIES, world.surface.id, plant.place + _lands(limb.point_at(1.0) * plant.grown, hinge, to), plant.id)


# Which way it falls, as seen from above. Something that leans falls to where it leans.
static func _falls_to(limb: Limbs.Limb, notch: Vector4) -> Vector2:
	var way := limb.way_at(notch.x)
	var leans := Vector2(way.x, way.y)
	return leans.normalized() if leans.length() > 0.35 else Vector2(signf(notch.z) if notch.z != 0.0 else 1.0, 0.12).normalized()


# Where on the ground something comes to lie that was here, both from the foot of the plant: what was above the hinge lies as far ahead.
static func _lands(place: Vector3, hinge: Vector3, to_side: Vector2) -> Vector2:
	var off := place - hinge
	var aside := to_side.orthogonal()
	return Vector2(hinge.x, hinge.y) + to_side * maxf(off.z, 0.0) + aside * Vector2(off.x, off.y).dot(aside)


# The seeds on what falls come off when it hits the ground.
func _drop_seeds(plant: Plant, limbs: Limbs, limb: Limbs.Limb, share: float, gone: Array[Limbs.Limb], hinge: Vector3, to_side: Vector2, world: World) -> void:
	if plant.crumb() < 0 or plant.seeds <= 0:
		return
	var ids := gone.map(func(one: Limbs.Limb) -> int: return one.id)
	if limbs.fruits.is_empty():
		# In ears there are as many in one as in another.
		var ears := limbs.of_part(Limbs.Part.EAR)
		var with_some := ears.filter(func(ear: Limbs.Limb) -> bool: return not ear.is_empty)
		for ear: Limbs.Limb in with_some:
			if ear.id in ids:
				for i in range(mini(ceili(plant.seeds / float(maxi(with_some.size(), 1))), plant.seeds)):
					plant.seeds -= 1
					var lies := _lands(ear.point_at(0.6) * plant.grown, hinge, to_side) + Vector2.from_angle(i * 2.4 + ear.number) * 0.25
					world.climbing().let_fall(plant.place + lies, 0.4, plant.crumb() as Crumb.Kind, world)
		return
	var on := limbs.carriers()
	for i in plant.hanging():
		if on[i] in ids and (on[i] != limb.id or limbs.fruits[i].z > limb.point_at(share).z):
			Climbing.take_off(plant, i)
			var lies := _lands(limbs.fruits[i] * plant.grown, hinge, to_side) + Vector2.from_angle(i * 2.4) * 0.2
			world.climbing().let_fall(plant.place + lies, 0.4, plant.crumb() as Crumb.Kind, world)


# A stem that is long and thick enough lies there like a twig, and anything else like a stick.
func _lay_stem(plant: Plant, limb: Limbs.Limb, from_share: float, hinge: Vector3, to_side: Vector2, world: World) -> void:
	var surface := world.surface
	var long := limb.length() * plant.grown * (1.0 - from_share)
	var from := plant.place + _lands(hinge, hinge, to_side)
	var to := plant.place + _lands(limb.point_at(1.0) * plant.grown, hinge, to_side)
	if to.distance_to(from) < long * 0.5:
		to = from + to_side * long
	var room := Rect2(Vector2.ONE, surface.size - Vector2.ONE * 2.0)
	if long >= LIES_LONG and limb.half_width * plant.grown >= LIES_THICK and room.has_point(from) and room.has_point(to):
		var stem := surface.lay_stem(from + to_side * 0.3, to, limb.half_width * plant.grown, plant.is_woody())
		var weight := stem.radius / SUNFLOWER_THICK
		world.raids().crush(stem, crushes * weight, pins_for * weight, world)
	elif surface.litter != null and long >= Litter.STICK_LENGTH.x:
		surface.litter.let_stalk_fall((from + to) / 2.0, long / 0.4, plant.id + limb.id)


# Sweet sap runs down to the foot of the plant, the more the thicker what has been cut was, and anybody can drink it there.
func _let_sap_run(plant: Plant, limb: Limbs.Limb, world: World) -> void:
	var drinks := roundi(sap * limb.half_width * plant.grown / SUNFLOWER_THICK)
	if drinks <= 0 or plant.withered > 0.4:
		return
	var drop := SurfaceSim.FoodSource.new()
	drop.position = (plant.place + Vector2(0.35, 0.55) + Vector2(0.0, plant.stem())).clamp(Vector2.ONE, world.surface.size - Vector2.ONE)
	drop.crumbs = drinks
	drop.is_sap = true
	world.surface.drops.append(drop)


# Its seeds are ripe now, but nothing hangs on a twig that has been cut off.
func leave_out_seeds(plant: Plant, world: World) -> void:
	var whole := Limbs.uncut(plant, world)
	var now := Limbs.straight(plant, world)
	if whole.fruits.is_empty():
		var ears := whole.of_part(Limbs.Part.EAR).size()
		plant.full = roundi(plant.full * now.of_part(Limbs.Part.EAR).size() / float(maxi(ears, 1)))
		plant.seeds = plant.full
		return
	var on := whole.carriers()
	for i in range(plant.full):
		var limb := now.find(on[i])
		if limb == null or (limb.left < 1.0 and not limb.is_flat() and whole.fruits[i].z > limb.points[-1].z):
			Climbing.take_off(plant, i)


# --- What lies about ---------------------------------------------------------------------------------------

# A piece falls from so high up and lies below.
func let_fall(piece: Snippet, place: Vector2, high: float, world: World) -> void:
	piece.bearing = wrapf(piece.number * 2.4 + piece.moon.x * 9.0, -PI, PI)
	_lay(piece, place, world)
	world.report(SimEvent.Type.SNIPPET_FELL, world.surface.id, piece.place, roundi(high * 100.0))


func _lay(piece: Snippet, place: Vector2, world: World) -> void:
	var surface := world.surface
	piece.place = place.clamp(Vector2.ONE, surface.size - Vector2.ONE)
	surface.snippets.append(piece)
	while surface.snippets.size() > MOST_SNIPPETS:
		surface.snippets.pop_front()
	surface.snippet_changes += 1


func piece_near(surface: SurfaceSim, place: Vector2, reach := TAKES_WITHIN) -> Snippet:
	var found: Snippet = null
	for piece in surface.snippets:
		var off := piece.place.distance_to(place)
		if off < reach:
			reach = off
			found = piece
	return found


func take(ant: Ant, surface: SurfaceSim, reach := TAKES_WITHIN) -> void:
	var piece := piece_near(surface, ant.position, reach)
	if piece == null:
		return
	surface.snippets.erase(piece)
	surface.snippet_changes += 1
	ant.carried = Ant.Carried.SNIPPET
	ant.snippet = piece


func let_go(ant: Ant, world: World) -> void:
	var piece := ant.snippet
	ant.carried = Ant.Carried.NOTHING
	ant.snippet = null
	if piece == null or ant.scene_id != SceneSim.SceneId.SURFACE:
		return  # In the nest nobody needs it, and it crumbles.
	if ant.plant_id >= 0:
		let_fall(piece, ant.position, ant.perch.z, world)
	else:
		piece.bearing = ant.bearing
		_lay(piece, world.surface.jaws_place(ant), world)


# --- Growing again ------------------------------------------------------------------------------------------

# How much these are worth to the plant together, in leaves.
static func mass_of(limbs: Array[Limbs.Limb]) -> float:
	var mass := 0.0
	for limb in limbs:
		mass += 1.0 if limb.part == Limbs.Part.LEAF else limb.length() * limb.half_width / SUNFLOWER_THICK * STEM_COUNTS
	return maxf(mass, 1.0)


func _cost_root(plant: Plant, share: float) -> void:
	plant.root -= root_costs * minf(share, 1.0)
	if plant.root <= 0.0:
		plant.is_dying = true


# A leaf that has been cut comes again after a while: half-moons fill up, what is left of a blade gets longer, and where nothing is left a new one
# grows. Stems wait for spring.
func _let_grow(plant: Plant) -> void:
	for id: int in plant.regrows.keys():
		if plant.regrows[id] > 0.0:
			plant.regrows[id] -= LOOKS_EVERY
			if plant.regrows[id] <= 0.0:
				plant.regrows[id] = NEW_ONE if plant.cut.get(id, 1.0) <= Limbs.STUB_FROM else LENGTHENS
			continue
		if plant.bites.has(id):
			var bites: Array = plant.bites[id]
			for i in range(bites.size() - 1, -1, -1):
				bites[i].z -= half_moon / GROWS_IN * LOOKS_EVERY
				if bites[i].z <= 0.02:
					bites.remove_at(i)
			if bites.is_empty():
				plant.bites.erase(id)
		elif plant.cut.has(id):
			plant.cut[id] = maxf(plant.cut[id], Limbs.STUB_FROM) + LOOKS_EVERY / GROWS_IN
			if plant.cut[id] >= 1.0:
				plant.cut.erase(id)
		if not plant.bites.has(id) and not plant.cut.has(id):
			plant.regrows.erase(id)
		plant.cuts += 1


# A slight notch closes again.
func _let_close(plant: Plant) -> void:
	for id: int in plant.notches.keys():
		var notch: Vector4 = plant.notches[id]
		if notch.y > SLIGHT:
			continue
		notch.y -= LOOKS_EVERY / CLOSES_IN
		plant.cuts += 1
		if notch.y > 0.0:
			plant.notches[id] = notch
		else:
			plant.notches.erase(id)


# Spring: a plant that lives for several years begins anew from the root, all the smaller the more of it is gone, and gets back some of its
# strength.
func wake(plant: Plant) -> void:
	var lost := 0.0
	for id: int in plant.cut:
		if floori(id / 1000.0) != Limbs.Part.LEAF:
			lost += 1.0 - float(plant.cut[id])
	if lost > 0.0:
		plant.grown = maxf(plant.grown * (1.0 - minf(lost, 1.0) * 0.7), 0.12)
	plant.root = minf(plant.root + root_recovers, 1.0)
	plant.cut.clear()
	plant.bites.clear()
	plant.notches.clear()
	plant.regrows.clear()
	plant.tipped.clear()
	plant.cuts += 1


# --- Workers that go on ----------------------------------------------------------------------------------------

# The limb with a notch in it that workers go on with, or -1.
static func notch_to_go_on_with(plant: Plant) -> int:
	for id: int in plant.notches:
		if plant.notches[id].y > SLIGHT:
			return id
	return -1


# Finds somebody who is looking for food near a stem that has been begun.
func _call_helpers(world: World) -> void:
	var surface := world.surface
	if helpers < 1.0 or helper_strokes <= 0.0 or surface.is_winter:
		return
	for plant in surface.plants.all:
		if notch_to_go_on_with(plant) < 0:
			continue
		var there := surface.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.CLIMBING and ant.errand == Climbing.Errand.NOTCH and ant.climbs_for == plant.id).size()
		if there >= roundi(helpers):
			continue
		var worker := SpatialIndex.nearest_of(surface.ants, plant.place, HELPS_FROM, func(ant: Ant) -> bool: return not ant.is_steered and ant.caste == Ant.Caste.WORKER \
			and ant.state == Ant.State.FORAGING and ant.carried == Ant.Carried.NOTHING and ant.busy_left <= 0.0)
		if worker != null:
			world.climbing().send(worker, plant, Climbing.Errand.NOTCH)
