# sim/founding.gd
# A young queen on her own (DESIGN.md §8.7), on land where nobody lives yet: from when she gets there (Kin) until her first worker comes out of its pupa.
#
# She lands, throws off her wings and breaks the ground open. Below she digs a chamber, and what comes out of that she carries into the shaft until it is closed, as real ones do. Then she lays eggs, one
# after the other, and feeds the larvae from her own body. There is nothing else to eat for minutes: what she gives to one of them the others do not get.
#
# When the first worker is there it is a colony, in just the nest that she has dug (World.begin_colony), and nothing appears out of nowhere. This class goes on raising the rest of her first brood on what she has left
# (go_on_raising), also while the player is somebody else. When that is used up it is over.
#
# Nobody hunts her but the ants that really live there: the workers of another colony, if she comes too close to them (Brawl).
class_name Founding
extends RefCounted

# What can be worked out again (WorldState).
const NOT_KEPT: Array[String] = ["_goal", "_goal_for", "_ways_out", "_ways_out_for"]

# The keys this class reads from the "founding" section of data/tuning.json: those that must be above 0, those that may be 0 too, and those that are whole
# numbers.
const ABOVE_ZERO: Array[String] = ["breaks_in", "queen_body", "eggs_ripen_in", "first_eggs_take", "first_meals", "meal_keeps", "goes_without", "first_pupae_take", "loads_to_close"]
const ZERO_OR_MORE: Array[String] = ["rich_softer", "manures", "keeps_her_for"]
const WHOLE: Array[String] = ["queen_body", "first_meals", "loads_to_close"]
# Her nest needs so much room around it: from stones, twigs, trees and puddles, and from the edge of the land, in tiles.
const FROM_THINGS := 1.7
const FROM_EDGE := Vector2(9.0, 6.0)
# And from the holes of a colony that lives on this land already: near them she would not live for long.
const FROM_OTHERS := 28.0
const FROM_OWN := 26.0
const ROOM_STEP := 4.0
# If she goes on with the button so close to where the ground is loose already it is the same hole, in tiles.
const SAME_HOLE := 1.0
# The hole that she breaks open: how deep it is at first, half its width, and in what steps it is dug, in tiles.
const FIRST_HOLE := 2.1
const HOLE_RADIUS := 0.62
const HOLE_STEP := 0.3
# She closes the shaft above her: no higher up than this depth, as close to her chamber as it goes, or so far above its floor if that has no ceiling, in tiles. For that she has to be no further away from there than this.
# Until v0.14.3 it was as far up as possible. In a deep nest that was out of her reach, and nobody saw where it was.
const CLOSES_FROM := 1.4
const CLOSES_ABOVE := 0.9
const REACHES := 2.7
# A chamber is a place with so much floor, in tiles. Before there is one there is nothing to close.
const CHAMBER_FLOOR := 2.0
const HIGHEST_CHAMBER := 4.0
# So much of a shaft one load of earth fills, in tiles. If loose dirt lies in the way for as long as all the loads would that it takes, she is shut in as well.
const LOAD_FILLS := 1.0
# Earth that she puts down there belongs to what is there already if that is so close, in tiles. And such a share of a full load counts as one. All of it adds up: until v0.14.3 less than a third of a load did
# not count at all, and whoever took up little each time went on for ever.
const SAME_PLACE := 1.3
const COUNTS_FROM := 0.7
# She takes up loose dirt that is so close to her, and gathers a load from as far away as this, in tiles.
const TAKES_WITHIN := 1.2
const GATHERS_WITHIN := 2.0
# She lays no egg into loose dirt: none may lie so close to it, in tiles.
const CLEAR_OF_DIRT := 0.3
# She lays once her chamber has so much floor, in tiles. Eggs lie so far apart, no more than so many of them.
const FLOOR_TO_LAY := 3.2
const EGGS_APART := 0.45
const MOST_EGGS := 12
# And an egg comes to lie no further from the end of her body than this, in tiles.
const LAID_WITHIN := 1.0
# And the ceiling is at least so high there, in tiles.
const LEAST_HEIGHT := 0.25
# A larva takes something when what she has given it last is down to this share. And she feeds the one that is this close to her, in tiles.
const HUNGRY_FROM := 0.4
const FEEDS_WITHIN := 1.1
# So many meals a larva is worth that has died.
const MEAL_OF_DEAD := 1.0
# When she has nothing but herself left to look after, the number at the top warns when it is so many times as much as one worker would take.
const WARNS_EARLY := 1.5
# When she has nothing left and there is no brood any more she lives for so many seconds.
const LIVES_ON_FOR := 25.0
# How large and how strong the first workers are: one that has gone hungry all the time as a larva, as a share of one that never has.
const SMALLEST := 0.72
# As a queen among her workers she is as well fed as she has something left, but no worse than this, as a share.
const STARTS_AT_LEAST := 0.45
# When the player is somebody else she looks after her first brood herself, and does something so often at most, in seconds.
const TENDS_EVERY := 1.0

var breaks_in := 1.0
var rich_softer := 0.0
var queen_body := 1
var first_eggs_take := 1.0
var first_meals := 1
var meal_keeps := 1.0
var goes_without := 1.0
var first_pupae_take := 1.0
# An egg is ripe in her so many seconds after the last one, and it takes so many loads of earth to close her shaft.
var eggs_ripen_in := 1.0
var loads_to_close := 1
# How much of a meal she gives the fungus that she has planted in a second, as long as nobody brings it any leaves. Real ones manure it, too.
var manures := 0.0
# And for how many seconds a meal keeps herself alive, until somebody brings her anything. Real ones lose about half their weight while they are shut in, and only half of that goes into their brood. At 0 she lives
# on nothing: until v0.14.4 whoever did nothing at all lived for ever.
var keeps_her_for := 0.0
# Whether she still has the bit of fungus that she has brought along in her mouth, as young queens of leaf-cutters do (Garden).
var has_bit := false

# The young queen: her id, how much she still has to give, in meals, and how much more she can take from the strangers, from 1 to 0.
var queen_id := -1
var body_left := 0.0
var health := 1.0
# Where her wings lie since she has thrown them off, and which way they point (z), or Vector3.INF. And how far she has got with breaking the ground, from 0
# to 1, and where that is.
var wings_at := Vector3.INF
# How much longer until the next egg is ripe, in seconds. And how many loads of earth she has put into the shaft, how many cells that is in all, and where they lie.
var ripe_in := 0.0
var loads := 0
var cells_there := 0
var loads_at := Vector2.INF
var broken := 0.0
var broken_at := Vector2.INF
var is_open := false
var _starves_for := 0.0
var _until_tends := 0.0
# What goal_for_dirt() has found out, and Terrain.changes() as it was then.
var _goal := Vector2.INF
var _goal_for := -1
# The ways out by each of the holes as if there were no loose dirt, and Terrain.changes() as it was then.
var _ways_out: Array[DistanceField] = []
var _ways_out_for := -1
# How long after her first worker is there the first worm comes, in seconds.
var worm_in := 0.0


# Reads and checks the "founding" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(founding_tuning: Dictionary) -> Founding:
	if not is_tuning_valid(founding_tuning) or founding_tuning.is_empty():
		return null
	var founding := Founding.new()
	founding.retune(founding_tuning)
	founding.body_left = founding.queen_body
	return founding


static func is_tuning_valid(founding_tuning: Dictionary) -> bool:
	return founding_tuning.is_empty() or TuningCheck.passes("Founding", founding_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


# Takes new values between ticks.
func retune(founding_tuning: Dictionary) -> void:
	if founding_tuning.is_empty():
		return
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		set(key, float(founding_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float, _rng: Rng) -> void:
	var queen := world.find_ant(queen_id)
	if queen == null:
		return
	queen.reserve = queen.full_reserve  # She lives on her own body, and how much of that is left is counted in meals.
	health = clampf(queen.health / world.raids().soldier_health, 0.0, 1.0)
	if keeps_her_for > 0.0 and queen.altitude <= 0.0:
		body_left = maxf(body_left - dt / keeps_her_for, 0.0)  # In the air it is her wings that tire.
	_starves_for = _starves_for + dt if body_left < 1.0 and world.colony.larvae.is_empty() else 0.0
	if _starves_for >= LIVES_ON_FOR:
		world.lose_young_queen(queen)
		return
	if queen.scene_id != world.nest.id:
		return
	ripe_in = maxf(ripe_in - dt, 0.0)
	_manure(world, dt)
	var grown := _raise(world, dt)
	if not grown.is_empty():
		world.begin_colony(grown[0])
		for i in range(1, grown.size()):
			world.let_first_hatch(grown[i], self)


# One tick once there is a colony. The rest of her first brood goes on growing on what she gives it. Returns false when there is nothing left of that.
func go_on_raising(world: World, dt: float) -> bool:
	ripe_in = maxf(ripe_in - dt, 0.0)
	for larva in _raise(world, dt):
		world.let_first_hatch(larva, self)
	if world.colony.is_queen_dead:
		body_left = 0.0
	elif not world.nest.queen.is_led():
		_until_tends -= dt
		if _until_tends <= 0.0:
			_until_tends = TENDS_EVERY
			_tend(world)
	var is_any_left := world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_first)
	if body_left < 1.0 and is_any_left:
		for larva in world.colony.larvae:
			if larva.is_first and world.colony.stage_of(larva) == Colony.Stage.LARVA and larva.fed_for <= 0.0:
				larva.is_first = false  # From now on it takes whatever the workers bring, as any other.
	return is_any_left or body_left >= 1.0


# While the player is somebody else she feeds the hungriest one herself, and lays another egg if she has enough for all of them.
func _tend(world: World) -> void:
	var queen := world.nest.queen
	if body_left < 1.0 or queen.doing == Queen.Doing.FLEEING or queen.doing == Queen.Doing.BITTEN or queen.lift > 0.05:
		return
	var hungriest: Colony.Larva = null
	for larva in world.colony.larvae:
		if larva.is_first and larva.is_at_home() and absf(larva.place.y - queen.place.y) <= Queen.SAME_CHAMBER and world.colony.is_due(larva, HUNGRY_FROM) and (hungriest == null or larva.fed_for < hungriest.fed_for):
			hungriest = larva
	if hungriest != null:
		_give(hungriest, world)
	elif ripe_in <= 0.0 and queen.can_lay() and not is_short(world, first_meals + 1):
		lay_egg(null, world)


# Whether nobody can get in to her any more: the shaft is closed or filled up, or there is so much loose dirt on the way as it takes to close it, no matter where that lies and how it got there. Until
# v0.14.3 only three loads in one certain place counted. Whoever had filled the shaft in any other way waited in vain for the button with the egg.
func is_shut_in(queen: Ant, world: World) -> bool:
	var nest := world.nest
	if queen.scene_id != nest.id or not queen.is_on_surface():
		return false
	if _ways_out_for != nest.terrain.changes() or _ways_out.size() != nest.entrances.size():
		_ways_out_for = nest.terrain.changes()
		_ways_out.clear()
		for entrance in nest.entrances:
			_ways_out.append(nest.way_out_by(entrance, world.movement(), true))
	for i in range(nest.entrances.size()):
		if not nest.entrances[i].is_fallen_in and _ways_out[i].dirt_on_way(queen.square, queen.segment_index) < loads_to_close * LOAD_FILLS:
			return false
	return true


# What the button does for her on her own land.
func deed_for(queen: Ant, world: World) -> Handling.Deed:
	if queen.scene_id == world.surface.id:
		if queen.carried == Ant.Carried.SPOIL:
			return Handling.Deed.PUT_DOWN_DIRT
		if is_open or not has_room_for_nest(queen.position, world.surface):
			return Handling.Deed.NONE  # She has a nest already, or it is no good place for one.
		return Handling.Deed.BREAK_GROUND if queen.is_wingless else Handling.Deed.SHED_WINGS
	if queen.carried == Ant.Carried.SPOIL:
		# Into the shaft with it, or onto what closes that already.
		return Handling.Deed.CLOSE_TUNNEL if place_in_shaft(queen, world) != Vector2.INF else Handling.Deed.PUT_DOWN_DIRT
	return deed_inside(queen, world)


# What she can do inside with nothing in her jaws, also later among her workers as long as the player has been steering her ever since.
#
# For planting and laying she has to be shut in. But her larvae she feeds also if she has opened the shaft again meanwhile.
func deed_inside(queen: Ant, world: World) -> Handling.Deed:
	if not has_bit and hungry_larva_near(queen, world) != null:
		return Handling.Deed.FEED_LARVAE if body_left >= 1.0 else Handling.Deed.NONE
	var can_plant := has_bit and floor_length(queen, world) >= FLOOR_TO_LAY and not queen.is_on_its_way() and _is_clear(queen.position, world)
	if (can_plant or (not has_bit and can_lay(queen, world))) and (world.founding == null or is_shut_in(queen, world)):
		return Handling.Deed.PLANT_FUNGUS if can_plant else Handling.Deed.LAY_EGG
	# Whatever lies within her reach, and what she has put down herself as well. Until v0.14.3 she could not take that up again.
	return Handling.Deed.TAKE_DIRT if world.nest.has_dirt_near(NestSim.nose_of(queen), TAKES_WITHIN, true, false) else Handling.Deed.NONE


# Whether there is room for a nest here: no stone, no tree and no water close by, and not the edge of the land.
static func has_room_for_nest(place: Vector2, surface: SurfaceSim) -> bool:
	if not Rect2(FROM_EDGE, surface.size - FROM_EDGE * 2.0).has_point(place):
		return false
	var obstacle := surface.obstacle_near(place)
	if obstacle != null and obstacle.distance_to(place) < FROM_THINGS:
		return false
	if surface.others_entrances.any(func(hole: Entrance) -> bool: return not hole.is_fallen_in and hole.place.distance_to(place) < FROM_OTHERS):
		return false
	if (surface.entrances + surface.friends_entrances).any(func(hole: Entrance) -> bool: return not hole.is_fallen_in and hole.place.distance_to(place) < FROM_OWN):
		return false  # There is another nest of the same colony.
	return not surface.trunks.any(func(trunk: Trunk) -> bool: return not trunk.is_clear(place, FROM_THINGS)) \
		and not surface.puddles.any(func(puddle: Vector3) -> bool: return Vector2(puddle.x, puddle.y).distance_to(place) < surface.puddle_reach(puddle.z) + FROM_THINGS)


# The nearest place where there is room for a nest, or Vector2.INF if there is none on this land. It looks further and further out, ROOM_STEP tiles at a time.
static func nearest_room(from: Vector2, surface: SurfaceSim) -> Vector2:
	if has_room_for_nest(from, surface):
		return from
	var out := ROOM_STEP
	while out < surface.size.x + surface.size.y:
		var ways := maxi(roundi(TAU * out / ROOM_STEP / 1.5), 6)
		for i in range(ways):
			var place := from + Vector2.from_angle(TAU * i / ways) * out
			if has_room_for_nest(place, surface):
				return place
		out += ROOM_STEP
	return Vector2.INF


func shed_wings(queen: Ant, world: World) -> void:
	queen.is_wingless = true
	wings_at = Vector3(queen.position.x, queen.position.y, queen.bearing)
	world.report(SimEvent.Type.WINGS_SHED, queen.scene_id, queen.position, queen.id)


# How long it takes to break the ground open here, in seconds. Rich ground (Soil) is softer than poor ground, and wet ground than dry (Weather).
func takes_to_break(place: Vector2, world: World) -> float:
	var plants := world.surface.plants
	return breaks_in * (1.0 - minf(rich_softer, 0.9) * (plants.soil.at(place) if plants != null else 0.0)) * maxf(lerpf(1.0, world.weather().softens, world.weather().wet), 0.1)


# One tick with the button held while she stands on the ground without wings.
func break_ground(queen: Ant, world: World, dt: float) -> void:
	if queen.move_intent != Vector2.ZERO:
		return  # She runs on, and what she has done so far waits for her there.
	if not is_at_loose_ground(queen):
		broken_at = queen.position
		broken = 0.0
	broken = minf(broken + dt / takes_to_break(broken_at, world), 1.0)
	queen.digging = true
	if broken >= 1.0:
		is_open = true
		world.break_ground(queen)


# Whether she stands where she has begun to break the ground open.
func is_at_loose_ground(queen: Ant) -> bool:
	return broken_at.distance_to(queen.position) <= SAME_HOLE


# Where the shaft can be closed: on the way out from her chamber, above its ceiling, and as close to that as it goes. Or as close to `near` as it goes, if there is earth already. Null if it cannot, or if she
# has no chamber yet.
func _plug_on_way(world: World, near := Vector2.INF) -> Closing.Plug:
	var nest := world.nest
	var way := nest.way_out_by(nest.entrances[0], world.movement(), true)
	var chamber := chamber_in(nest)
	if chamber == Vector3.INF or nest.entrances[0].is_fallen_in:
		return null
	var here := Surface.nearest(nest.terrain, Vector2(chamber.x, chamber.y))
	var best: Closing.Plug = null
	for place in way.places_to_goal(here["square"], here["index"]):
		if place["point"].y > chamber.z or place["point"].y < CLOSES_FROM - 0.3:
			continue
		var plug := world.closing().plug_from(place, world)
		if plug == null or plug.middle.y > chamber.z:
			continue
		if near == Vector2.INF:
			return plug
		if plug.middle.distance_to(near) <= SAME_PLACE and (best == null or plug.middle.distance_to(near) < best.middle.distance_to(near)):
			best = plug
	return best


# The middle of the longest floor in her nest, and how deep down the ceiling is above it (z), or Vector3.INF if none is long enough for a chamber.
static func chamber_in(nest: NestSim) -> Vector3:
	var longest := CHAMBER_FLOOR
	var found := Vector3.INF
	# What has been looked at, as where it begins, where it ends, and how deep down it is.
	var seen: Array[Vector3] = []
	for place in nest.terrain.outline_graph.floors(nest.terrain, CLOSES_FROM + 0.3) if nest.terrain.outline_graph != null else PackedVector2Array():
		if seen.any(func(one: Vector3) -> bool: return place.x > one.x - 0.2 and place.x < one.y + 0.2 and absf(place.y - one.z) < 0.5):
			continue
		var ends := nest.floor_ends(nest.floor_below(place - Vector2(0.0, 0.2)))
		seen.append(Vector3(ends.x, ends.y, place.y))
		if ends.y - ends.x > longest:
			longest = ends.y - ends.x
			var middle := nest.floor_below(Vector2((ends.x + ends.y) / 2.0, place.y - 0.3))
			found = Vector3(middle.x, middle.y, middle.y - _lowest_ceiling(ends, middle, nest))
	return found


# How high it is above a floor, in tiles, where it is lowest: not right at a wall, and not where a shaft leads up from it.
static func _lowest_ceiling(ends: Vector2, middle: Vector2, nest: NestSim) -> float:
	var lowest := INF
	for share: float in [0.2, 0.35, 0.5, 0.65, 0.8]:
		var there := nest.floor_below(Vector2(lerpf(ends.x, ends.y, share), middle.y - 0.3))
		var above := Surface.first_hit(nest.terrain, there - Vector2(0.0, 0.1), Vector2.UP, HIGHEST_CHAMBER)
		if not above.is_empty():
			lowest = minf(lowest, above["distance"] + 0.1)
	return lowest if lowest < INF else CLOSES_ABOVE


# Where the load that she has goes if she puts it into the shaft from where she is, or Vector2.INF if that is not within her reach, or not above her.
func place_in_shaft(queen: Ant, world: World) -> Vector2:
	var place := world.nest.plugs[0].middle if not world.nest.plugs.is_empty() else goal_for_dirt(world)
	if place == Vector2.INF or queen.position.y <= place.y:
		return Vector2.INF
	var away := queen.position.distance_to(place)
	return place if away <= REACHES and away > world.closing().plug_radius else Vector2.INF


# Where she is to bring the earth that she has dug, as long as the shaft is open: Vector2.INF if it cannot be closed anywhere, or if she has no chamber yet. For whoever shows it to the player.
func goal_for_dirt(world: World) -> Vector2:
	if not world.nest.plugs.is_empty():
		return Vector2.INF
	if cells_there > 0:
		return loads_at
	if _goal_for != world.nest.terrain.changes():
		_goal_for = world.nest.terrain.changes()
		var plug := _plug_on_way(world)
		_goal = plug.middle if plug != null else Vector2.INF
	return _goal


# Whether the player is to be shown where the earth belongs: there is a chamber, and it is not shut in yet.
func shows_goal(queen: Ant, world: World) -> bool:
	return goal_for_dirt(world) != Vector2.INF and not is_shut_in(queen, world)


# She pushes what she has in her jaws into the shaft above her. It lies there loosely until there is enough of it. Then it is closed. Whatever comes later makes it only thicker.
func fill_shaft(queen: Ant, world: World) -> void:
	var nest := world.nest
	var place := place_in_shaft(queen, world)
	if place == Vector2.INF:
		return
	if nest.plugs.is_empty():
		var before := nest.spoil.size()
		nest.put_dirt(place, queen.load_cells, queen.load_clay)
		for i in range(before, nest.spoil.size()):
			nest.spoil[i].is_in_shaft = true  # She does not want to take it up again.
		if cells_there == 0 or loads_at.distance_to(place) > SAME_PLACE:
			cells_there = 0
			loads_at = place
		cells_there += queen.load_cells
		loads = floori(cells_there / (COUNTS_FROM * world.hauling().cells_per_load(nest.terrain, true)))
	queen.carried = Ant.Carried.NOTHING
	queen.load_cells = 0
	world.report(SimEvent.Type.DIRT_PUT_DOWN, nest.id, place, queen.id)
	if not nest.plugs.is_empty() or loads < loads_to_close:
		return
	loads = 0
	cells_there = 0
	var plug := _plug_on_way(world, place)
	if plug == null:
		return  # She has dug there meanwhile, and it cannot be closed in this place any more.
	world.closing().close(plug, world, queen.id)
	# All of it is in there now, and what is too much is pressed into the walls.
	nest.take_dirt(place, 100_000, SAME_PLACE + world.closing().plug_radius)
	for pile in nest.spoil:
		if pile.is_in_shaft:
			nest.terrain.clear_spoil(pile.cells)
			world.report(SimEvent.Type.SPOIL_TAKEN, nest.id, pile.place)
	nest.spoil = nest.spoil.filter(func(pile: Hauling.Pile) -> bool: return not pile.is_in_shaft)


# How far she has got with closing the shaft, from 0 to 1.
func share_closed() -> float:
	return clampf(float(loads) / loads_to_close, 0.0, 1.0)


# --- Below the ground -----------------------------------------------------------------------------

# Whether no loose dirt lies at a place on the floor.
static func _is_clear(place: Vector2, world: World) -> bool:
	return not world.nest.has_dirt_near(place - Vector2(0.0, 0.15), CLEAR_OF_DIRT)


# The fungus that she has planted grows on what she gives it, until there are workers who bring leaves.
func _manure(world: World, dt: float) -> void:
	if manures <= 0.0 or has_bit or world.nest.plots.is_empty() or body_left < 1.0:
		return
	var given := manures * dt
	body_left -= given
	world.garden().manure(world.nest.plots[0], given, world.nest)


# The larva beside her that wants something most, or null.
func hungry_larva_near(queen: Ant, world: World) -> Colony.Larva:
	var found: Colony.Larva = null
	for larva in world.colony.larvae:
		if larva.place.distance_to(queen.position) <= FEEDS_WITHIN and world.colony.is_due(larva, HUNGRY_FROM) and (found == null or larva.fed_for < found.fed_for):
			found = larva
	return found


# She lays on the floor of a chamber that is large enough, as long as she has something left, and once the next egg is ripe.
func can_lay(queen: Ant, world: World) -> bool:
	return body_left >= 1.0 and ripe_in <= 0.0 and world.colony.larvae.size() < MOST_EGGS and queen.normal.y < -0.7 and not queen.is_on_its_way() \
		and floor_length(queen, world) >= FLOOR_TO_LAY and place_for_egg(queen.position, queen.along(), world) != Vector2.INF


# How long the floor is that she stands on, in tiles, or 0 if she does not. The rim of the hole is none.
func floor_length(queen: Ant, world: World) -> float:
	if queen.scene_id != world.nest.id or queen.normal.y > -0.7 or queen.position.y < CLOSES_FROM:
		return 0.0
	var ends := world.nest.floor_ends(world.nest.floor_below(queen.position - Vector2(0.0, 0.2)))
	return ends.y - ends.x


# Right behind her, or as close to that as there is room between the others.
static func place_for_egg(stands: Vector2, along: Vector2, world: World) -> Vector2:
	var nest := world.nest
	var behind := stands - along * Queen.LAID_BEHIND * nest.queen.size()
	var ends := nest.floor_ends(nest.floor_below(stands - Vector2(0.0, 0.2)))
	for i in range(2 * MOST_EGGS):
		var x := behind.x + ceili(i / 2.0) * EGGS_APART * (1.0 if i % 2 == 0 else -1.0)
		if absf(x - behind.x) > LAID_WITHIN or x < ends.x + 0.25 or x > ends.y - 0.25:
			continue
		var above := Vector2(x, stands.y - 0.25)
		if nest.terrain.is_solid(nest.terrain.cell_at(above)):
			continue  # She stands on a slope, and there is only ground at this height.
		var place := nest.floor_below(above)
		if nest.terrain.is_solid(nest.terrain.cell_at(place - Vector2(0.0, LEAST_HEIGHT))):
			continue  # There is hardly a crack.
		if not world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.place.distance_to(place) < EGGS_APART * 0.9) and _is_clear(place, world):
			return place
	return Vector2.INF


# She plants her bit of fungus on the floor. It will be the garden of her colony.
func plant(queen: Ant, world: World) -> void:
	has_bit = false
	world.garden().begin_with(world.nest.floor_below(queen.position - Vector2(0.0, 0.3)), 1, world.nest)
	world.report(SimEvent.Type.GARDEN_BEGUN, world.nest.id, world.nest.plots[-1].place, queen.id)


# She lays one. `queen` is null if nobody steers her.
func lay_egg(queen: Ant, world: World) -> void:
	var her := world.nest.queen
	var place := place_for_egg(queen.position if queen != null else her.place, queen.along() if queen != null else Vector2(her.side, 0.0), world)
	if place == Vector2.INF:
		return
	var egg := world.colony.add_larva()
	egg.is_first = true
	egg.place = place
	body_left -= 1.0
	ripe_in = eggs_ripen_in
	her.lay(egg.id)
	if world.founding == null:
		world.brood().keep_there(egg, world)
	world.report(SimEvent.Type.LARVA_LAID, world.nest.id, place, egg.id)


func feed(queen: Ant, world: World) -> void:
	var larva := hungry_larva_near(queen, world)
	if larva != null and body_left >= 1.0:
		_give(larva, world)


func _give(larva: Colony.Larva, world: World) -> void:
	body_left -= 1.0
	world.colony.give_first_meal(larva)
	world.report(SimEvent.Type.LARVA_FED, world.nest.id, larva.place, larva.id)


# Whether she has not enough left for all of her brood, because she has laid too many eggs. Or whether she would not have if she gave so much more to somebody. What she needs herself until the first of them
# is there counts as well.
#
# As long as she has no brood at all it is what a single one would take, and half as much again, so that one sees it while there is still time.
func is_short(world: World, and_more := 0) -> bool:
	var needed := float(and_more)
	var first_in := INF
	if and_more == 0 and world.founding != null and keeps_her_for > 0.0 and world.colony.larvae.is_empty():
		needed = WARNS_EARLY * (1.0 + first_meals + (first_eggs_take + first_meals * meal_keeps + first_pupae_take) / keeps_her_for)
	for larva in world.colony.larvae:
		if larva.is_first:
			needed += world.colony.meals_to_come(larva, first_meals * meal_keeps, meal_keeps)
			first_in = minf(first_in, world.colony.seconds_to_come(larva, first_eggs_take, first_meals * meal_keeps, first_pupae_take))
	if world.founding != null and keeps_her_for > 0.0 and first_in < INF:
		needed += first_in / keeps_her_for
	return body_left < needed


# One tick in the lives of her brood. Returns those that are workers now.
func _raise(world: World, dt: float) -> Array[Colony.Larva]:
	var colony := world.colony
	var grown: Array[Colony.Larva] = []
	for larva: Colony.Larva in colony.larvae:
		if not larva.is_first:
			continue
		if not larva.is_carried and larva.scene_id == world.nest.id and not larva.afloat:
			# If she digs away the floor below it, it falls.
			larva.place = world.nest.floor_below(larva.place - Vector2(0.0, 0.1))
		if colony.grow_by_hand(larva, dt, first_eggs_take, first_meals * meal_keeps, meal_keeps, goes_without, first_pupae_take) and larva.is_at_home():
			grown.append(larva)
	for larva in colony.take_starved(true):
		if not colony.is_queen_dead or world.founding != null:
			body_left += MEAL_OF_DEAD  # She eats it, and has that for the others.
		var carrier := world.find_ant(larva.carrier_id) if larva.is_carried else null
		if carrier != null:
			world.brood().let_go(carrier)
		world.report(SimEvent.Type.LARVA_DIED, larva.scene_id, larva.place, larva.id)
	return grown


# How large a worker gets that has gone without food for so long as a larva, in seconds.
func build_after(hungry_for: float) -> float:
	return lerpf(1.0, SMALLEST, clampf(hungry_for / goes_without, 0.0, 1.0))
