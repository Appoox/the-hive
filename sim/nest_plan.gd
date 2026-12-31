# sim/nest_plan.gd
# Draws up a nest for a new colony (DESIGN.md §4.7, §15.5): the same kind of map as the hand-made
# one (data/maps/handmade_colony.json, MapShapes), but another one for every seed. So no two
# games are alike, and the same seed always gives the same nest.
#
# All of them are built as real ones are: a steep, winding shaft that is open at the top, and
# low, flat chambers off it, one below another, with the food above the brood (§4.8). What
# differs is how deep they lie, to which side, how wide they are, and where the stones and the air
# pockets are. And the plan: there may be a second shaft from the surface, a fork, or a loop.
class_name NestPlan
extends RefCounted

# What it reads from the "nest_plan" section of tuning.json: how likely each of the three is, and
# how many stones and air pockets there may be.
const ZERO_OR_MORE: Array[String] = ["second_shaft_chance", "fork_chance", "loop_chance", "rocks_least", "rocks_most", "pockets_most",
	"seeds_least", "seeds_most"]
const WHOLE: Array[String] = ["rocks_least", "rocks_most", "pockets_most", "seeds_least", "seeds_most"]
# The plan draws from chance of its own, so that nothing on the surface goes along with it.
const OWN_CHANCE := 7919
# The ground that all of them lie in, in tiles.
const GROUND := Vector2i(60, 32)
# The first shaft comes out this far from the left, in tiles, and all tunnels are this wide.
const OPENS_AT := Vector2(23.0, 37.0)
const TUNNEL_WIDTH := Vector2(1.18, 1.32)
# How deep the floor of the first chamber is, and how much deeper that of each next one.
const FIRST_FLOOR := Vector2(4.8, 6.3)
const NEXT_FLOOR := Vector2(4.2, 5.4)
# How wide chambers are. The last one has to have room for the brood and for the queen beside it.
const WIDTH := Vector2(7.8, 10.2)
const NURSERY_WIDTH := Vector2(9.2, 10.6)
const SMALL_WIDTH := Vector2(10.6, 11.8)
const CHAMBER_HEIGHT := Vector2(1.55, 1.7)
# The one for the garden (Garden) lies on the other side of the shaft from the brood, with its floor so much lower. It has a chance of its own, so that everything else is as it would be without
# one.
const GARDEN_WIDTH := Vector2(8.4, 9.6)
const GARDEN_LOWER := 0.5
const GARDEN_CHANCE := 60_013
# A chamber goes on this far beyond the shaft on its other side, and the shaft meets it so high
# above its floor.
const BEHIND_SHAFT := 0.9
const ABOVE_FLOOR := 0.8
# How far the shaft wanders to the side from one chamber to the next, and half way there.
const WANDERS := 1.2
const WINDS := 0.7
# Where a fork is below the floor of the first chamber, and how far apart its two ways end.
const FORKS_BELOW := 1.5
const FORK_SPREAD := Vector2(2.6, 3.6)
# A tunnel that comes to the far end of a chamber gets there so far from its end.
const FROM_END := 1.1
# How far a loop goes out beyond the chambers that it joins.
const LOOP_OUT := Vector2(0.9, 1.8)
# Where things are in their chambers: how far from the shaft the store is, as a share of the
# chamber's width, how far the brood is, and how far the queen is from the far end, in tiles.
const STORE_AT := 0.55
const BROOD_AT := 2.6
const QUEEN_FROM_END := 2.1
const LIES_ABOVE := 0.4
# How deep the hollow is where nobody has dug yet.
const HOLLOW := 0.15
# How large stones are, from the middle to the edge, and how flat.
const ROCK_SIZE := Vector2(0.75, 2.4)
const ROCK_FLATNESS := Vector2(0.7, 0.95)
# How long an air pocket is and how wide, like the burrow of something that is long gone, and how
# much it bends.
const POCKET_LENGTH := Vector2(0.5, 3.4)
const POCKET_WIDTH := Vector2(0.95, 1.35)
const POCKET_BENDS := 0.45
# Both keep so far from everything else, and from where the shaft may go on: so far to its sides,
# and so far down. And so often a place for one is looked for.
const DISTANCE := 1.5
const ROOM_BELOW := Vector2(3.2, 9.0)
const TRIES := 60
# Seeds that lie buried: how much room they take, from the middle to the edge, and how many crumbs
# they are, close to the top and at the bottom of the map.
const SEEDS_SIZE := 0.55
const SEEDS_CRUMBS := Vector2(6.0, 20.0)


# A chamber as it is planned: which side of the shaft it is on, 1 for the right, where the shaft
# meets it, its floor and its width.
class Room:
	var side: int
	var shaft_x: float
	var floor_y: float
	var width: float
	var height: float

	func far_end() -> float:
		return shaft_x + side * (width - BEHIND_SHAFT)

	# So far from the shaft, on the floor.
	func at(from_shaft: float) -> Vector2:
		return Vector2(shaft_x + side * from_shaft, floor_y - LIES_ABOVE)


# The map of the nest that belongs to this seed. A small one has a single chamber for
# everything, and a large one three. With `has_garden` there is one more, for that. Returns {} after push_error if the "nest_plan" tuning
# section lacks something.
static func draw_up(world_seed: int, is_small: bool, plan_tuning: Dictionary, has_garden := false) -> Dictionary:
	if not TuningCheck.passes("NestPlan", plan_tuning, [], ZERO_OR_MORE, WHOLE):
		return {}
	var rng := Rng.new(world_seed + OWN_CHANCE)
	var rooms := _plan_rooms(rng, 1 if is_small else 3)
	var tunnel_width := rng.float_between(TUNNEL_WIDTH.x, TUNNEL_WIDTH.y)
	var opens_at := rooms[0].shaft_x + rng.float_between(-WANDERS, WANDERS)
	var shaft: Array[Vector2] = [Vector2(opens_at + 0.2, -2.4), Vector2(opens_at, 0.4),
		Vector2((opens_at + rooms[0].shaft_x) / 2.0 + rng.float_between(-WINDS, WINDS), (0.4 + rooms[0].floor_y) / 2.0), _meets(rooms[0])]
	var tunnels: Array[Array] = [shaft]
	var side_tunnels: Array[Array] = []
	if not is_small:
		if rng.next_float() < float(plan_tuning["fork_chance"]):
			_fork(rng, rooms, tunnels, side_tunnels)
		else:
			for i in range(1, rooms.size()):
				tunnels.append(_winding(rng, _meets(rooms[i - 1]), _meets(rooms[i])))
		if rng.next_float() < float(plan_tuning["loop_chance"]):
			side_tunnels.append(_loop(rng, rooms))
		if rng.next_float() < float(plan_tuning["second_shaft_chance"]):
			side_tunnels.append(_second_shaft(rng, rooms))
	var brood_room := rooms[-1]
	var store_room := rooms[0] if is_small else rooms[1]
	if has_garden:
		rooms.append(_beside(brood_room, Rng.new(world_seed + GARDEN_CHANCE)))
	var map := {
		"width_tiles": GROUND.x, "height_tiles": GROUND.y,
		"ant_start": _noted(rooms[0].at(rooms[0].width * 0.45)),
		"entrance": [opens_at, 0.0],
		# In the small nest everything is in one chamber: the store beside the shaft, then the brood,
		# and the queen at the far end.
		"granary": _noted(store_room.at(1.5 if is_small else store_room.width * STORE_AT)),
		"nursery": _noted(brood_room.at(4.5 if is_small else BROOD_AT)),
		"queen": _noted(brood_room.at(brood_room.width - BEHIND_SHAFT - QUEEN_FROM_END)),
		"chambers": rooms.map(func(room: Room) -> Dictionary: return {"centre_x": room.shaft_x + room.side * (room.width / 2.0 - BEHIND_SHAFT),
			"floor_y": room.floor_y, "width": room.width, "height": room.height}),
		"tunnels": tunnels.map(func(points: Array) -> Dictionary: return {"width": tunnel_width, "points": points.map(_noted)}) \
			+ side_tunnels.map(func(points: Array) -> Dictionary: return {"width": tunnel_width, "points": points.map(_noted), "is_aside": true}),
		"pillars": [],
	}
	if has_garden:
		map["garden"] = _noted(rooms[-1].at((rooms[-1].width - BEHIND_SHAFT) * 0.5))
	# Everything that lies in the ground so far, stones and pockets included, as circles.
	var laid: Array[Vector3] = []
	map["rocks"] = _strew_rocks(rng, rooms, tunnels + side_tunnels, laid, rng.int_between(int(plan_tuning["rocks_least"]), int(plan_tuning["rocks_most"])))
	map["pockets"] = _leave_pockets(rng, rooms, tunnels + side_tunnels, laid, rng.int_between(0, int(plan_tuning["pockets_most"])))
	map["seeds"] = _bury_seeds(rng, rooms, tunnels + side_tunnels, laid, rng.int_between(int(plan_tuning["seeds_least"]), int(plan_tuning["seeds_most"])))
	return map


# The ground of the same place before anybody has dug there: with its stones and what is buried, but there is only a hollow at the top where the entrance will
# be (Founding). Nothing lies in the way below that.
static func draw_up_wild(world_seed: int, plan_tuning: Dictionary) -> Dictionary:
	var map := draw_up(world_seed, true, plan_tuning)
	if map.is_empty():
		return {}
	var x := float(map["entrance"][0])
	map["chambers"] = []
	map["tunnels"] = [{"width": TUNNEL_WIDTH.x, "points": [[x, -2.4], [x, HOLLOW]]}]
	map["pockets"] = []
	for place: String in ["ant_start", "granary", "nursery", "queen"]:
		map[place] = [x, HOLLOW]
	return map


static func _plan_rooms(rng: Rng, count: int) -> Array[Room]:
	var rooms: Array[Room] = []
	for i in range(count):
		var room := Room.new()
		room.side = 1 if rng.next_float() < 0.5 else -1
		room.width = _between(rng, SMALL_WIDTH if count == 1 else NURSERY_WIDTH if i == count - 1 else WIDTH)
		room.height = _between(rng, CHAMBER_HEIGHT)
		if i == 0:
			room.shaft_x = _between(rng, OPENS_AT)
			room.floor_y = _between(rng, FIRST_FLOOR)
		else:
			room.shaft_x = rooms[-1].shaft_x + rng.float_between(-WANDERS, WANDERS)
			room.floor_y = rooms[-1].floor_y + _between(rng, NEXT_FLOOR)
		rooms.append(room)
	return rooms


# A chamber on the other side of the shaft from this one. Nothing else lies there: loops and other shafts all keep above the brood, or to its side.
static func _beside(room: Room, rng: Rng) -> Room:
	var other := Room.new()
	other.side = -room.side
	other.shaft_x = room.shaft_x
	other.floor_y = room.floor_y + GARDEN_LOWER
	other.width = _between(rng, GARDEN_WIDTH)
	other.height = _between(rng, CHAMBER_HEIGHT)
	return other


# --- Tunnels ----------------------------------------------------------------------------------

# Where the shaft meets a chamber.
static func _meets(room: Room) -> Vector2:
	return Vector2(room.shaft_x, room.floor_y - ABOVE_FLOOR)


static func _winding(rng: Rng, from: Vector2, to: Vector2) -> Array:
	return [from, (from + to) / 2.0 + Vector2(rng.float_between(-WINDS, WINDS), 0.0), to]


# Below the first chamber the shaft forks: one way leads to the store, and the other to the
# brood, on opposite sides. The one to the brood is the shaft that is dug on later.
static func _fork(rng: Rng, rooms: Array[Room], tunnels: Array[Array], side_tunnels: Array[Array]) -> void:
	var fork := Vector2(rooms[0].shaft_x + rng.float_between(-0.5, 0.5), rooms[0].floor_y + FORKS_BELOW)
	var side := rooms[1].side
	rooms[2].side = -side
	rooms[1].shaft_x = fork.x + side * _between(rng, FORK_SPREAD)
	rooms[2].shaft_x = fork.x - side * _between(rng, FORK_SPREAD) * 0.5
	tunnels.append([_meets(rooms[0]), fork])
	tunnels.append(_winding(rng, fork, _meets(rooms[2])))
	side_tunnels.append(_winding(rng, fork, _meets(rooms[1])))


# Joins the far ends of two chambers that lie on the same side. Of three there are always two.
static func _loop(rng: Rng, rooms: Array[Room]) -> Array:
	var upper := rooms[0]
	var lower := rooms[1] if rooms[1].side == upper.side else rooms[2]
	if lower.side != upper.side:
		upper = rooms[1]
	var from := Vector2(upper.far_end() - upper.side * FROM_END, upper.floor_y - ABOVE_FLOOR)
	var to := Vector2(lower.far_end() - lower.side * FROM_END, lower.floor_y - ABOVE_FLOOR)
	var out := maxf(from.x * upper.side, to.x * upper.side) + _between(rng, LOOP_OUT)
	return [from, Vector2(out * upper.side, (from.y + to.y) / 2.0), to]


# Another way out, from the far end of the first chamber, or of the second if that lies on the
# other side. So nothing is in its way.
static func _second_shaft(rng: Rng, rooms: Array[Room]) -> Array:
	var room := rooms[1] if rooms[1].side != rooms[0].side and rng.next_float() < 0.5 else rooms[0]
	var to := Vector2(room.far_end() - room.side * FROM_END, room.floor_y - ABOVE_FLOOR)
	var top := to.x + room.side * rng.float_between(-0.5, 2.5)
	return [Vector2(top, -2.4), Vector2(top, 0.4), Vector2((top + to.x) / 2.0 + rng.float_between(-WINDS, WINDS), (0.4 + to.y) / 2.0), to]


# --- Stones and air pockets -------------------------------------------------------------------

static func _strew_rocks(rng: Rng, rooms: Array[Room], tunnels: Array, laid: Array[Vector3], wanted: int) -> Array[Dictionary]:
	var rocks: Array[Dictionary] = []
	for i in range(TRIES):
		if rocks.size() >= wanted:
			break
		# For every large one there are many small ones.
		var across := ROCK_SIZE.x * pow(ROCK_SIZE.y / ROCK_SIZE.x, rng.next_float())
		var high := across * _between(rng, ROCK_FLATNESS)
		var middle := _somewhere(rng)
		if _is_free(middle, across, rooms, tunnels, laid):
			laid.append(Vector3(middle.x, middle.y, across))
			rocks.append({"centre": _noted(middle), "radius": [across, high]})
	return rocks


# Hollows that no ant has dug, each a short tunnel that leads nowhere.
static func _leave_pockets(rng: Rng, rooms: Array[Room], tunnels: Array, laid: Array[Vector3], wanted: int) -> Array[Dictionary]:
	var pockets: Array[Dictionary] = []
	for i in range(TRIES):
		if pockets.size() >= wanted:
			break
		var middle := _somewhere(rng)
		var half := Vector2.from_angle(rng.float_between(0.0, TAU)) * _between(rng, POCKET_LENGTH) / 2.0
		var width := _between(rng, POCKET_WIDTH)
		var bend := half.orthogonal() * rng.float_between(-POCKET_BENDS, POCKET_BENDS)
		var reach := half.length() + width / 2.0
		if _is_free(middle, reach, rooms, tunnels, laid):
			laid.append(Vector3(middle.x, middle.y, reach))
			pockets.append({"width": width, "points": [_noted(middle - half), _noted(middle + bend), _noted(middle + half)]})
	return pockets


# Finds for whoever digs there. The deeper, the more.
static func _bury_seeds(rng: Rng, rooms: Array[Room], tunnels: Array, laid: Array[Vector3], wanted: int) -> Array[Dictionary]:
	var seeds: Array[Dictionary] = []
	for i in range(TRIES):
		if seeds.size() >= wanted:
			break
		var middle := _somewhere(rng)
		if _is_free(middle, SEEDS_SIZE, rooms, tunnels, laid):
			laid.append(Vector3(middle.x, middle.y, SEEDS_SIZE))
			seeds.append({"place": _noted(middle), "crumbs": roundi(lerpf(SEEDS_CRUMBS.x, SEEDS_CRUMBS.y, middle.y / GROUND.y) * rng.float_between(0.75, 1.25))})
	return seeds


static func _somewhere(rng: Rng) -> Vector2:
	return Vector2(rng.float_between(3.0, GROUND.x - 3.0), rng.float_between(3.5, GROUND.y - 3.0))


# Whether there is room for something round of this size.
static func _is_free(middle: Vector2, radius: float, rooms: Array[Room], tunnels: Array, laid: Array[Vector3]) -> bool:
	var reach := radius + DISTANCE
	for room in rooms:
		var box := Rect2(room.shaft_x - room.side * BEHIND_SHAFT, room.floor_y - room.height, 0.0, room.height).expand(Vector2(room.far_end(), room.floor_y))
		if box.grow(reach).has_point(middle):
			return false
	for points: Array in tunnels:
		for i in range(1, points.size()):
			if Geometry2D.get_closest_point_to_segment(middle, points[i - 1], points[i]).distance_to(middle) < reach + TUNNEL_WIDTH.y / 2.0:
				return false
	for other in laid:
		if Vector2(other.x, other.y).distance_to(middle) < reach + other.z:
			return false
	if middle.y - reach < 0.0:
		return false  # It would be open at the top, or a stone would stick out.
	var bottom := _meets(rooms[-1])
	return absf(middle.x - bottom.x) > ROOM_BELOW.x + radius or middle.y > bottom.y + ROOM_BELOW.y + radius or middle.y < bottom.y


# --- Small things -----------------------------------------------------------------------------

static func _between(rng: Rng, range_of: Vector2) -> float:
	return rng.float_between(range_of.x, range_of.y)


# As a map notes a place.
static func _noted(place: Vector2) -> Array:
	return [place.x, place.y]
