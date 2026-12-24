# sim/foraging.gd
# How workers look for food out on the surface and find their way home (DESIGN.md
# §6.3, §7.3, §15.2).
#
# They choose where to go now and then rather than all the time: once every stride.
# In between an ant keeps to the way it has chosen. Movement does the walking.
class_name Foraging
extends RefCounted

# The keys this class reads from the "foraging" section of data/tuning.json: those
# that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["stride", "search_time", "food_sight", "food_reach"]
const ZERO_OR_MORE: Array[String] = ["wander_noise"]
# And those it reads from the "pheromone" section.
const TRAIL_KEYS: Array[String] = ["ai_trail_strength"]

# How far an ant walks before it chooses its way again, in tiles.
var stride: float
# How far it may turn at each choice while it is only wandering, in radians.
var wander_noise: float
# How long it looks for food before it goes home without any, in seconds: from half
# of this to half as much again, by chance.
var search_time: float
# From how far off it notices food, and from how close it picks up a crumb, in tiles
# from the middle of the source.
var food_sight: float
var food_reach: float
# How much scent an ant with food lays on every tile it walks.
var ai_trail_strength: float


# Reads and checks the "foraging" and "pheromone" tuning sections. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(foraging_tuning: Dictionary, pheromone_tuning: Dictionary) -> Foraging:
	if not (TuningCheck.passes("Foraging", foraging_tuning, ABOVE_ZERO, ZERO_OR_MORE, []) \
			and TuningCheck.passes("Foraging", pheromone_tuning, [], TRAIL_KEYS, [])):
		return null
	var foraging := Foraging.new()
	foraging.stride = float(foraging_tuning["stride"])
	foraging.wander_noise = float(foraging_tuning["wander_noise"])
	foraging.search_time = float(foraging_tuning["search_time"])
	foraging.food_sight = float(foraging_tuning["food_sight"])
	foraging.food_reach = float(foraging_tuning["food_reach"])
	foraging.ai_trail_strength = float(pheromone_tuning["ai_trail_strength"])
	return foraging


# Puts an ant that has just come out of the nest at the edge of the entrance, facing
# away from it whichever way chance has it, with a search ahead of it.
func set_out(ant: Ant, surface: SurfaceSim, rng: Rng) -> void:
	ant.bearing = rng.float_between(-PI, PI)
	ant.wanted_bearing = ant.bearing
	ant.position = surface.entrance + Vector2.from_angle(ant.bearing) * surface.entrance_radius
	ant.stride_left = stride
	ant.search_left = search_time * rng.float_between(0.5, 1.5)


# Decides which way an ant goes for the next `dt` seconds, if it is time to choose
# again.
func choose_way(ant: Ant, surface: SurfaceSim, dt: float, rng: Rng) -> void:
	if ant.state == Ant.State.FORAGING:
		ant.search_left -= dt
		if ant.search_left <= 0.0:
			ant.state = Ant.State.RETURNING
	if ant.state == Ant.State.RETURNING:
		# Ants find home without a trail: they keep track of where it lies.
		ant.wanted_bearing = (surface.entrance - ant.position).angle()
		return
	var food := surface.food_near(ant.position, food_sight)
	if food != null:
		ant.wanted_bearing = (food.position - ant.position).angle()
		return
	if ant.stride_left > 0.0:
		return
	ant.stride_left = stride
	ant.wanted_bearing = _away_from_edge(ant, surface, ant.bearing + rng.float_between(-wander_noise, wander_noise))


# Takes a crumb from the food an ant has got to, if it is looking for some. Then it
# is on its way home.
func pick_up(ant: Ant, surface: SurfaceSim) -> void:
	if ant.state != Ant.State.FORAGING:
		return
	var food := surface.food_near(ant.position, food_reach)
	if food != null:
		food.crumbs -= 1
		ant.carried = Ant.Carried.FOOD
		ant.state = Ant.State.RETURNING


# An ant that carries food lays scent along its way, in the nest too (DESIGN.md
# §5.2). `nose` is where it has got to, `walked` tiles from where it was.
func lay_trail(ant: Ant, scene: SceneSim, nose: Vector2, walked: float) -> void:
	if ant.carried == Ant.Carried.FOOD:
		scene.forage_scent.lay(nose, ai_trail_strength * walked)


# This bearing, or, if it would soon lead off the map, the one it bounces back in.
func _away_from_edge(ant: Ant, surface: SurfaceSim, bearing: float) -> float:
	var way := Vector2.from_angle(bearing)
	var ahead := ant.position + way * stride * 2.0
	if (ahead.x < 0.0 and way.x < 0.0) or (ahead.x > surface.size.x and way.x > 0.0):
		way.x = -way.x
	if (ahead.y < 0.0 and way.y < 0.0) or (ahead.y > surface.size.y and way.y > 0.0):
		way.y = -way.y
	return way.angle()
