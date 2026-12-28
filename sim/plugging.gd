# sim/plugging.gd
# Filling the hole of another colony with earth (DESIGN.md §9.2). Some desert ants do that to their neighbours early in the morning, who then lose hours before they get out for food
# (https://doi.org/10.1007/bf00378823).
#
# Whoever stands at the hole of the others scrapes the earth that lies around it down into the shaft, or drops a load there that it has brought. Once there is enough the shaft is closed like any
# tunnel (Closing), and whoever lives there has to dig it open again. If nobody goes on with it before that, what is there already slides down and is trodden flat after a while.
#
# Both colonies can do it to each other, by the same rule.
class_name Plugging
extends RefCounted

# How far from the edge of the hole an ant can stand for that, in tiles.
const REACHES := 1.1
# How deep down there is earth in the shaft then, from the top, in tiles, and how far apart two plugs are.
const DEEP: Array[float] = [2.0, 2.4, 2.8, 3.2, 3.6, 4.0]
const APART := 1.1
const MOST := 2

# How long one ant scrapes until a hole is full, in seconds, what share of that a square tile of earth is that somebody brings, and after how many seconds nothing is left of what has not closed it.
var fill_time := 1.0
var by_tile := 0.0
var slides_in := 1.0
# How many times as long a worker digs through that as through a tunnel that has been closed from inside: more slides down after it all the time.
var holds := 1.0


func take(own: Dictionary) -> void:
	fill_time = float(own["fill_time"])
	by_tile = float(own["fill_by_tile"])
	slides_in = float(own["fill_slides_in"])
	holds = float(own["fill_holds"])


# The hole of the others that this ant could fill from where it stands, or null.
static func hole_for(ant: Ant, world: World) -> Entrance:
	if ant.scene_id != SceneSim.SceneId.SURFACE or ant.caste != Ant.Caste.WORKER or ant.altitude > 0.0 or ant.plant_id >= 0 \
			or not ant.carried in [Ant.Carried.NOTHING, Ant.Carried.SPOIL]:
		return null
	for entrance in world.surface.others_entrances:
		if not entrance.is_fallen_in and entrance.filled < 1.0 and entrance.place.distance_to(ant.position) <= entrance.radius + REACHES:
			return entrance
	return null


# One tick of an ant that scrapes earth into it.
func scrape(entrance: Entrance, dt: float) -> void:
	entrance.filled = minf(entrance.filled + dt / fill_time, 1.0)
	entrance.filled_lately = true


# It drops its load into it.
func drop_in(ant: Ant, entrance: Entrance, hauling: Hauling) -> void:
	entrance.filled = minf(entrance.filled + by_tile * hauling.load_of(ant), 1.0)
	entrance.filled_lately = true
	ant.carried = Ant.Carried.NOTHING
	ant.load_cells = 0
	ant.load_clay = 0


# One tick of `dt` seconds for all the holes of a colony.
func update(host: World, dt: float) -> void:
	for entrance in host.nest.entrances:
		if entrance.filled <= 0.0:
			continue
		if not entrance.stoppers.is_empty():
			# It is open again when somebody has dug through all of them.
			entrance.stoppers = entrance.stoppers.filter(func(plug: Closing.Plug) -> bool: return plug in host.nest.plugs)
			entrance.filled = 1.0 if not entrance.stoppers.is_empty() else 0.0
		elif entrance.filled >= 1.0:
			if not host.nest.is_anybody_in_shaft(entrance):
				_close(entrance, host)
		elif not entrance.filled_lately:
			entrance.filled = maxf(entrance.filled - dt / slides_in, 0.0)
		entrance.filled_lately = false


func _close(entrance: Entrance, host: World) -> void:
	var last := -INF
	for depth in DEEP:
		if entrance.stoppers.size() >= MOST or depth < last + APART:
			continue
		var plug := host.closing().plug_in_shaft(entrance, depth, host, true)
		if plug != null:
			plug.packed = holds
			host.closing().close(plug, host)
			entrance.stoppers.append(plug)
			last = depth
	if entrance.stoppers.is_empty():
		entrance.filled = 0.0  # No earth stays in a shaft like that.
