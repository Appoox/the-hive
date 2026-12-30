# sim/walling.gd
# How ants put earth back into the nest (DESIGN.md §4.6): walls that make a tunnel narrower, and places that they fill up. So a tunnel of any width can be closed.
#
# Black garden ants build walls like this: a lump of earth that one has put down smells of it, and others add theirs (https://doi.org/10.1073/pnas.1509829113). And a fungus-growing ant fills old chambers with the
# earth from new ones (https://doi.org/10.1371/journal.pone.0158920).
#
# The player begins. With earth in its jaws the ant runs along a wall while the button is held, and the earth sticks there, layer by layer. Or it puts three loads down in one place. From then on workers bring theirs
# there: until a tunnel is as narrow as others, so that it can be closed (Closing), or until there is no way through any more. If no loose dirt lies about they dig some, where they would make room next.
class_name Walling
extends RefCounted

# The keys this class reads from the "walling" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["wall_layer", "wall_leaves", "wall_until", "too_wide", "widest_fill", "loads_to_fill"]
const ZERO_OR_MORE: Array[String] = []
# How long the piece of a layer is that is laid at once, and how far the player's ant has to be away from it for that, in tiles.
const PIECE := 0.5
const LEFT_BEHIND := 0.62
# A layer goes so far into the hollows of the wall below it, in tiles.
const INTO_HOLLOWS := 0.35
# Nothing is built closer to the top of the ground than this, in tiles: an entrance stays as wide as it is.
const BELOW_TOP := 1.3
# What is built at one place reaches so far to both sides along the tunnel: a wall, which is flatter toward its ends, and what fills one up. In tiles.
const WALL_REACHES := 1.5
const WALL_ROUNDED := 0.55
const FILL_REACHES := 0.85
# A place that is filled up is closed right into the walls, by so much, in tiles.
const INTO_WALLS := 0.3
# Two loads lie in one place, and a load belongs to something that is being built, if they are no further apart than this, in tiles.
const ONE_PLACE := 2.2
# So long nobody carries away what the player has put down, in seconds. If there are not enough loads by then it is loose dirt like any other.
const LEFT_ALONE_FOR := 150.0
# The narrowest way across a tunnel is looked for in so many directions.
const DIRECTIONS := 16
# How often it is looked what is still to do, in seconds. And how close a worker has to get, in tiles.
const LOOKS_EVERY := 0.5
# A layer is no more cells than this at once.
const A_LAYER := 24
# A place that is filled up stays open at the far wall, by so much, in tiles, until nobody is behind it any more. Then it is closed at once.
const WAY_OUT := 0.5
const GETS_TO := 1.1
# A layer is not laid over larvae, the queen or a store that are so close, in tiles.
const ROOM_FOR_LARVA := 0.6
const ROOM_FOR_QUEEN := 1.4
const ROOM_FOR_STORE := 1.6


# A place where something is being built.
class Site:
	# Whether it is to be closed, or only made narrower.
	var is_fill := false
	# Where on a wall it was begun, which way it is from there to the other side, as a vector of length 1, and how far that was, in tiles.
	var root := Vector2.ZERO
	var across := Vector2.UP
	var width := 0.0
	# How many loads the player has put down there, and for how long nobody touches those yet, in seconds.
	var loads := 0
	var left_alone := 0.0
	# Whether the workers help. And where they have to go for that: that moves as it grows.
	var is_begun := false
	var goal := Vector2.ZERO
	# If it is to be closed: which tiles would be cut off from the brood by that (Terrain.open_tiles), and whether the queen, a store or the way out is among what would be. It is looked for as it is begun, as long
	# as there is a wide way through.
	var behind := PackedInt32Array()
	var is_needed := false
	# And to which entrances one could get from the brood when it was begun, by their ids. Whichever of them leads nowhere any more once it is closed falls in.
	var holes := PackedInt32Array()


# How thick one layer is, how much of a tunnel stays open whatever one builds, how narrow the workers make it, and from which width on they do so, all in tiles.
var wall_layer := 0.25
var wall_leaves := 1.0
var wall_until := 1.4
var too_wide := 2.2
# The widest place that can be filled up, in tiles. And how many loads the player has to put down there.
var widest_fill := 8.0
var loads_to_fill := 3.0
var is_on := false

var _until_look := 0.0


# Reads and checks the "walling" tuning section. Without one nobody builds. Returns null after push_error if anything is missing or out of range.
static func from_dict(walling_tuning: Dictionary) -> Walling:
	if not is_tuning_valid(walling_tuning):
		return null
	var walling := Walling.new()
	walling.retune(walling_tuning)
	return walling


static func is_tuning_valid(walling_tuning: Dictionary) -> bool:
	return walling_tuning.is_empty() or TuningCheck.passes("Walling", walling_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. {} switches it off.
func retune(walling_tuning: Dictionary) -> void:
	is_on = not walling_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(walling_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	if not is_on:
		return
	var nest := world.nest
	for site in nest.sites:
		site.left_alone = maxf(site.left_alone - dt, 0.0)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look += LOOKS_EVERY
		_look(world)
	for ant in nest.ants:
		if ant.is_steered:
			_run_along(ant, world)
		elif ant.state == Ant.State.WALLING:
			_bring(ant, world, dt)
		elif ant.state == Ant.State.HAULING_SPOIL and ant.carried == Ant.Carried.SPOIL and not nest.sites.is_empty():
			var site := _site_that_wants(nest)
			if site != null:
				ant.site = site
				ant.state = Ant.State.WALLING


# --- Layer by layer, by the player --------------------------------------------------------------------

# Whether the player's ant could lay a layer where it is: with earth in its jaws, on a wall that is far enough from the other side.
func can_build(ant: Ant, nest: NestSim) -> bool:
	return is_on and ant.scene_id == nest.id and ant.carried == Ant.Carried.SPOIL and ant.load_cells > 0 and ant.is_on_surface() and not ant.crossing \
		and _has_room(ant.position, _wall_at(ant, nest.terrain), nest.terrain)


# Where it has run a layer sticks to the wall as soon as it has left the place.
func _run_along(ant: Ant, world: World) -> void:
	if not ant.is_building:
		return
	if ant.carried != Ant.Carried.SPOIL or ant.load_cells <= 0:
		ant.is_building = false
		return
	if not ant.is_on_surface() or ant.crossing:
		ant.wall_path.clear()
		return
	if ant.wall_path.is_empty() or ant.wall_path[-2].distance_to(ant.position) >= PIECE:
		ant.wall_path.append(ant.position)
		ant.wall_path.append(_wall_at(ant, world.nest.terrain))
	while ant.wall_path.size() >= 4 and ant.wall_path[0].distance_to(ant.position) >= LEFT_BEHIND:
		var place := ant.wall_path[0]
		var out := ant.wall_path[1]
		ant.wall_path = ant.wall_path.slice(2)
		_lay_layer(ant, place, out, world)


func _lay_layer(ant: Ant, place: Vector2, out: Vector2, world: World) -> void:
	var nest := world.nest
	if ant.load_cells <= 0 or not _has_room(place, out, nest.terrain) or _is_taken(place, world):
		return
	var along := out.orthogonal()
	var cells := nest.terrain.open_cells_in(place, maxf(PIECE, wall_layer) + INTO_HOLLOWS, func(off: Vector2) -> bool:
		return absf(off.dot(along)) <= PIECE * 0.56 and off.dot(out) > -INTO_HOLLOWS and off.dot(out) <= wall_layer)
	cells = cells.slice(0, ant.load_cells)
	if cells.is_empty():
		return
	_press(cells, ant, world)
	ant.has_built = true
	var there := Surface.first_hit(nest.terrain, place + out * (wall_layer + 0.05), out, widest_fill)
	if there.is_empty() or there["distance"] + wall_layer < too_wide:
		return
	var site := _site_near(place, nest)
	if site == null:
		site = Site.new()
		site.root = place
		site.across = out
		site.width = there["distance"] + wall_layer
		site.is_begun = true
		nest.sites.append(site)
		_until_look = 0.0


# Which way it is out of the wall that an ant stands on.
func _wall_at(ant: Ant, terrain: Terrain) -> Vector2:
	var segments := Surface.segments_in(terrain, ant.square)
	return segments[ant.segment_index].normal() if ant.segment_index < segments.size() else ant.normal


func _has_room(place: Vector2, out: Vector2, terrain: Terrain) -> bool:
	return place.y >= BELOW_TOP and Surface.first_hit(terrain, place + out * 0.05, out, wall_leaves + wall_layer).is_empty()


# Whether larvae, the queen or food lie there.
func _is_taken(place: Vector2, world: World) -> bool:
	var nest := world.nest
	if not world.colony.is_queen_dead and nest.queen.place.distance_to(place) < ROOM_FOR_QUEEN:
		return true
	return world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.scene_id == nest.id and larva.place.distance_to(place) < ROOM_FOR_LARVA) \
		or (nest.stores + nest.larders).any(func(store: NestSim.Store) -> bool: return store.food > 0.0 and nest.floor_below(store.place).distance_to(place) < ROOM_FOR_STORE)


# --- Load by load, by the player ----------------------------------------------------------------------

# The player's ant puts a load down in the nest. Returns whether that has gone into something that is being built. Otherwise it lies there as loose dirt, and is left alone for a while.
func put_down(ant: Ant, world: World) -> bool:
	var nest := world.nest
	var place := NestSim.nose_of(ant)
	if not is_on or place.y < BELOW_TOP:
		return false
	var site := _site_near(place, nest)
	if site == null:
		site = _narrowest_across(ant, nest.terrain)
		if site == null:
			return false
		nest.sites.append(site)
	site.loads += 1
	site.left_alone = LEFT_ALONE_FOR
	if not site.is_begun and site.loads < loads_to_fill:
		return false
	if not site.is_begun:
		# With this one it begins. What lies there already belongs to it.
		site.is_begun = true
		_look_behind(site, world)
		ant.load_cells += nest.take_dirt(site.root + site.across * minf(site.width, 1.0) / 2.0, 100_000, ONE_PLACE, true).size()
	_until_look = 0.0
	var had := ant.load_cells
	_add(site, ant, world)
	return ant.load_cells < had


# How many loads the player has put down here that still wait for more, or 0.
func laid_here(ant: Ant, nest: NestSim) -> int:
	var site := _site_near(NestSim.nose_of(ant), nest) if is_on and ant.scene_id == nest.id else null
	return site.loads if site != null and not site.is_begun else 0


func _site_near(place: Vector2, nest: NestSim) -> Site:
	var found: Site = null
	var nearest := ONE_PLACE
	for site in nest.sites:
		var gap := place.distance_to(Geometry2D.get_closest_point_to_segment(place, site.root, site.root + site.across * site.width))
		if gap < nearest:
			nearest = gap
			found = site
	return found


# The shortest way from wall to wall where an ant is, from the lower end to the upper one. Null if it is too wide there.
func _narrowest_across(ant: Ant, terrain: Terrain) -> Site:
	var out := _wall_at(ant, terrain) if ant.is_on_surface() else ant.normal
	var there := Surface.first_hit(terrain, ant.position + out * 0.05, out, widest_fill)
	var place: Vector2 = ant.position + out * (there["distance"] / 2.0 if not there.is_empty() else NestSim.NOSE_HEIGHT)
	# From close to a wall it would only cut off a corner. So it is looked for from the middle, and then once more from the middle of that.
	var first := _shortest_through(place, terrain)
	return _shortest_through(first.root + first.across * first.width / 2.0, terrain) if first != null else null


func _shortest_through(place: Vector2, terrain: Terrain) -> Site:
	var best: Site = null
	for i in range(DIRECTIONS):
		var way := Vector2.from_angle(PI * i / DIRECTIONS)
		var there := Surface.first_hit(terrain, place, way, widest_fill)
		var back := Surface.first_hit(terrain, place, -way, widest_fill)
		if there.is_empty() or back.is_empty():
			continue
		var width: float = there["distance"] + back["distance"]
		if width > widest_fill or (best != null and width >= best.width):
			continue
		best = Site.new()
		best.is_fill = true
		best.width = width
		best.root = there["point"] if there["point"].y > back["point"].y else back["point"]
		best.across = best.root.direction_to(back["point"] if best.root == there["point"] else there["point"])
	return best


# --- By the workers -----------------------------------------------------------------------------------

# What is still to be done, and whether there is earth enough for it.
func _look(world: World) -> void:
	var nest := world.nest
	nest.needs_earth = false
	for site: Site in nest.sites.duplicate():
		if not site.is_begun:
			if site.left_alone <= 0.0:
				nest.sites.erase(site)
			continue
		var open := _still_open(site, nest.terrain)
		if open.is_empty():
			_finish(site, world)
			continue
		site.goal = Surface.nearest(nest.terrain, nest.terrain.cell_centre(open[0])).get("point", site.root)
		var under_way := 0
		for ant in nest.ants:
			under_way += ant.load_cells if ant.state == Ant.State.WALLING and ant.site == site else 0
		if open.size() > under_way and not nest.has_dirt_to_fetch():
			nest.needs_earth = true
	for pile in nest.spoil:
		pile.is_yours = pile.is_yours and nest.sites.any(func(site: Site) -> bool: return not site.is_begun and _reaches(site, pile.place))


func _reaches(site: Site, place: Vector2) -> bool:
	return place.distance_to(Geometry2D.get_closest_point_to_segment(place, site.root, site.root + site.across * site.width)) < ONE_PLACE + 1.0


# The first one that does not get as much already as it still needs.
func _site_that_wants(nest: NestSim) -> Site:
	for site in nest.sites:
		if not site.is_begun:
			continue
		var under_way := 0
		for ant in nest.ants:
			under_way += ant.load_cells if ant.state == Ant.State.WALLING and ant.site == site else 0
		if _still_open(site, nest.terrain).size() > under_way:
			return site
	return null


# A worker brings its load there. If it cannot, or there is nothing to do there any more, it takes it out as any other.
func _bring(ant: Ant, world: World, dt: float) -> void:
	var nest := world.nest
	var way := nest.way_to_place(ant.site.goal, world.movement()) if ant.site in nest.sites and ant.carried == Ant.Carried.SPOIL else null
	if way == null or (ant.is_on_surface() and way.distance_from(ant.square, ant.segment_index) == INF):
		_leave_off(ant, nest)
		return
	if world.movement().follow(ant, nest.terrain, way, dt) or ant.position.distance_to(ant.site.goal) <= GETS_TO:
		_add(ant.site, ant, world)
		_leave_off(ant, nest)


func _leave_off(ant: Ant, nest: NestSim) -> void:
	ant.site = null
	ant.state = Ant.State.HAULING_SPOIL
	ant.entrance_id = nest.nearest_entrance(ant).id


# --- What it looks like ------------------------------------------------------------------------------

# The cells that are still to be filled there, those first that are next: from the wall where it was begun toward the other side, and in the middle first, so that it grows like a mound. With the last ones a place
# is really closed.
func _still_open(site: Site, terrain: Terrain, with_last := false) -> Array[Vector2i]:
	var along := site.across.orthogonal()
	var reach := FILL_REACHES if site.is_fill else WALL_REACHES
	var most := site.width - wall_until
	if site.is_fill:
		most = site.width + INTO_WALLS if with_last else site.width - WAY_OUT
	var middle := site.root + site.across * most / 2.0
	var keys := {}
	var cells := terrain.open_cells_in(middle, maxf(most, reach) + 0.5, func(off: Vector2) -> bool:
		var from_middle := absf(off.dot(along))
		var out := off.dot(site.across) + most / 2.0
		return from_middle <= reach and out >= -INTO_WALLS and (out <= most if site.is_fill else out + from_middle * from_middle * WALL_ROUNDED <= most))
	for cell in cells:
		var off := terrain.cell_centre(cell) - site.root
		keys[cell] = off.dot(site.across) + pow(off.dot(along), 2.0) * WALL_ROUNDED
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return keys[a] < keys[b] or (keys[a] == keys[b] and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	return cells


# An ant adds what it has. The last bit that closes a place is up to _finish(): that is scraped off the walls.
func _add(site: Site, ant: Ant, world: World) -> void:
	var open := _still_open(site, world.nest.terrain)
	var cells := open.slice(0, ant.load_cells)
	if not cells.is_empty():
		_press(cells, ant, world)


# Presses loose earth from the jaws of an ant into these cells.
func _press(cells: Array[Vector2i], ant: Ant, world: World) -> void:
	var nest := world.nest
	nest.forget_dirt(cells)
	nest.terrain.fill_cells(cells)
	var clay_cells := mini(ant.load_clay, cells.size())
	nest.terrain.mark_clay(cells, clay_cells)
	ant.load_clay -= clay_cells
	ant.load_cells -= cells.size()
	if ant.load_cells <= 0:
		ant.carried = Ant.Carried.NOTHING
	_free_what_lies_there(cells, world)
	# More than a layer is as much as when a tunnel comes down.
	world.report(SimEvent.Type.EARTH_LAID if cells.size() <= A_LAYER else SimEvent.Type.TILE_COLLAPSED, nest.id, _middle_of(cells, nest.terrain), ant.id if cells.size() <= A_LAYER else -1)


# Whatever lay in these cells, which are solid now, lies on the ground beside them.
func _free_what_lies_there(cells: Array[Vector2i], world: World) -> void:
	var nest := world.nest
	var terrain := nest.terrain
	var are_solid := {}
	for cell in cells:
		are_solid[cell] = true
	# A thing on a floor lies right at the edge of the ground, so it is a little higher up that counts.
	var is_buried := func(place: Vector2) -> bool: return are_solid.has(terrain.cell_at(place - Vector2(0.0, 1.5 / terrain.cells_per_tile)))
	var out_of_there := func(place: Vector2) -> Vector2:
		var wall := Surface.nearest(terrain, place)
		if wall.is_empty():
			return place
		var segment: Surface.Segment = Surface.segments_in(terrain, wall["square"])[wall["index"]]
		var point: Vector2 = wall["point"]
		return nest.floor_below(point + segment.normal() * 0.3)
	var lying := nest.lying
	for i in range(lying.crumbs.size()):
		if is_buried.call(lying.crumbs[i]):
			lying.crumbs[i] = out_of_there.call(lying.crumbs[i])
	for i in range(lying.meat.size()):
		if is_buried.call(lying.meat[i]):
			lying.meat[i] = out_of_there.call(lying.meat[i])
	for places: Array[Vector2] in [lying.pebbles, lying.lumps]:
		for i in range(places.size()):
			if is_buried.call(places[i]):
				places[i] = out_of_there.call(places[i])
				lying.pebble_changes += 1
	for larva in world.colony.larvae:
		if larva.scene_id == nest.id and is_buried.call(larva.place):
			larva.place = out_of_there.call(larva.place)
	for piece in nest.waste:
		if is_buried.call(piece.place):
			piece.place = out_of_there.call(piece.place)
	for body in nest.remains:
		for i in range(body.parts.size()):
			if is_buried.call(body.parts[i]):
				body.parts[i] = out_of_there.call(body.parts[i])
				body.position = body.parts[i]


static func _middle_of(cells: Array[Vector2i], terrain: Terrain) -> Vector2:
	var sum := Vector2.ZERO
	for cell in cells:
		sum += terrain.cell_centre(cell)
	return sum / cells.size()


# A wall is as thick as it should be, or a place is to be closed now. Nobody is walled in: whoever is behind it comes out first. If the brood, the queen, a store or the way out were cut off by it, it is a closed tunnel
# like any other (Closing), and the workers dig it open again when all is quiet.
func _finish(site: Site, world: World) -> void:
	var nest := world.nest
	if not site.is_fill:
		nest.sites.erase(site)
		return
	if not site.is_needed:
		var is_anybody_there := false
		for ant in nest.everybody():
			var nose := NestSim.nose_of(ant)
			if site.behind.has(floori(nose.y) * nest.terrain.width_tiles() + floori(nose.x)):
				is_anybody_there = true
				if not ant.is_steered and ant.state == Ant.State.IDLE:
					ant.state = Ant.State.RETURNING
		if is_anybody_there:
			return
	var open := _still_open(site, nest.terrain, true)
	nest.forget_dirt(open)
	nest.terrain.fill_cells(open)
	nest.sites.erase(site)
	var plug := _plug_of(site)
	if site.is_needed:
		nest.plugs.append(plug)
	else:
		var joined := Closing.joined_to_brood(nest)
		for id in site.holes:
			if not nest.entrances[id].is_fallen_in and not Closing.is_joined(joined, Closing.hole_of(nest.entrances[id]), nest):
				world.closing().shut(nest.entrances[id], world)
	_free_what_lies_there(open, world)
	world.report(SimEvent.Type.TILE_COLLAPSED, nest.id, _middle_of(open, nest.terrain) if not open.is_empty() else plug.middle)


static func _plug_of(site: Site) -> Closing.Plug:
	return Closing.Plug.new(site.root + site.across * site.width / 2.0, site.across.orthogonal(), FILL_REACHES, site.width)


# What would be cut off from the brood. The place itself is a part of that: nobody is to stand in there either when it closes.
func _look_behind(site: Site, world: World) -> void:
	var nest := world.nest
	var before := nest.terrain.tiles_joined_to(nest.nursery)
	var after := nest.terrain.tiles_joined_to(nest.nursery, _plug_of(site).middle, maxf(FILL_REACHES, site.width / 2.0 + INTO_WALLS))
	for tile in range(before.size()):
		if before[tile] == 1 and after[tile] == 0:
			site.behind.append(tile)
	var across := nest.terrain.width_tiles()
	var is_cut_off := func(place: Vector2) -> bool: return site.behind.has(floori(place.y) * across + floori(place.x))
	site.is_needed = (not world.colony.is_queen_dead and is_cut_off.call(nest.queen.place)) \
		or (nest.stores + nest.larders).any(func(store: NestSim.Store) -> bool: return store.food > 0.0 and is_cut_off.call(store.place)) \
		or nest.entrances.all(func(entrance: Entrance) -> bool: return entrance.is_fallen_in or (after[floori(entrance.x)] == 0 and after[across + floori(entrance.x)] == 0))
	var joined := Closing.joined_to_brood(nest)
	for entrance in nest.entrances:
		if not entrance.is_fallen_in and Closing.is_joined(joined, Closing.hole_of(entrance), nest):
			site.holes.append(entrance.id)
