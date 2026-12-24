# sim/surface_sim.gd
# The surface: open ground above the nest, seen from above (DESIGN.md §10.1), with
# holes that lead into the nest, and food lying on it here and there.
#
# Not to be confused with Surface, the outline ants crawl on in the nest. Out here
# there is nothing to crawl along: an ant walks wherever it likes (Movement.walk).
class_name SurfaceSim
extends SceneSim

# The keys this class reads from the "surface" section of data/tuning.json: those
# that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["width_tiles", "height_tiles", "food_source_count", "food_respawn_interval",
	"food_smell_reach"]
const ZERO_OR_MORE: Array[String] = ["food_per_source", "food_distance_min"]
const WHOLE: Array[String] = ["width_tiles", "height_tiles", "food_source_count", "food_per_source"]
# What a surface is built with and keeps.
const FIXED: Array[String] = ["width_tiles", "height_tiles", "food_source_count"]
# Food lies at least this far from the edge, in tiles, so that it is never half
# hidden there.
const EDGE_MARGIN := 3.0
# How often to look for a better place for food before making do with the last.
const MOST_TRIES := 100


# One place where food lies: crumbs, close together.
class FoodSource:
	var position := Vector2.ZERO
	var crumbs := 0


var size := Vector2.ZERO
var sources: Array[FoodSource] = []
# How far from the middle of a source its smell can still be made out, in tiles.
var food_smell_reach: float
# How long the next empty source has been growing back, in seconds.
var regrowth := 0.0

var _food_per_source: int
var _food_respawn_interval: float
var _food_distance_min: float


# Builds the surface from the "surface" tuning section, with the first of the nest's
# entrances in the middle and every source full. Returns null after push_error if
# anything is missing or out of range.
static func from_dict(surface_tuning: Dictionary, nest_entrances: Array[Entrance], rng: Rng) -> SurfaceSim:
	if not is_tuning_valid(surface_tuning):
		return null
	var surface := SurfaceSim.new(SceneId.SURFACE)
	surface.size = Vector2(float(surface_tuning["width_tiles"]), float(surface_tuning["height_tiles"]))
	surface.entrances = nest_entrances
	for entrance in nest_entrances:
		surface.put_on_the_ground(entrance)
	surface._take(surface_tuning)
	for i in range(int(surface_tuning["food_source_count"])):
		surface.sources.append(FoodSource.new())
		surface._grow(surface.sources[i], rng)
	return surface


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(surface_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("SurfaceSim", surface_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	var furthest := Vector2(float(surface_tuning["width_tiles"]), float(surface_tuning["height_tiles"])) / 2.0 \
		- Vector2(EDGE_MARGIN, EDGE_MARGIN)
	# In the corners there is room for food a little beyond this, but hardly any.
	if float(surface_tuning["food_distance_min"]) > maxf(furthest.x, furthest.y):
		push_error("SurfaceSim: food_distance_min leaves no room for food on ground of this size.")
		return false
	return true


# Whether retune() would take these values: those from_dict() would, on ground of
# the same size and with as many sources. Reports what is wrong.
func accepts(surface_tuning: Dictionary) -> bool:
	if not is_tuning_valid(surface_tuning):
		return false
	for key in FIXED:
		var is_now: float = {"width_tiles": size.x, "height_tiles": size.y, "food_source_count": sources.size()}[key]
		if float(surface_tuning[key]) != is_now:
			push_error("SurfaceSim: %s cannot change while the world runs." % key)
			return false
	return true


# Takes new values between ticks (World.retune). Food that is already there stays
# as it is. Refuses, changing nothing, what accepts() refuses. Returns whether the
# values were taken.
func retune(surface_tuning: Dictionary) -> bool:
	if not accepts(surface_tuning):
		return false
	_take(surface_tuning)
	return true


# Food grows back one empty source at a time: every food_respawn_interval seconds
# one of them is full again, however many are empty, and somewhere else. So that
# interval alone caps what the surface yields, whatever the number of ants looking.
func regrow(dt: float, rng: Rng) -> void:
	for source in sources:
		if source.crumbs == 0:
			regrowth += dt
			if regrowth >= _food_respawn_interval:
				regrowth = 0.0
				_grow(source, rng)
			return


func crumbs_left() -> int:
	var crumbs := 0
	for source in sources:
		crumbs += source.crumbs
	return crumbs


# The nearest source within `reach` tiles that has any food left, or null.
func food_near(place: Vector2, reach: float) -> FoodSource:
	var nearest: FoodSource = null
	for source in sources:
		var distance := place.distance_to(source.position)
		if source.crumbs > 0 and distance <= reach:
			nearest = source
			reach = distance
	return nearest


# How strongly a source smells at a place: 1 at its middle, and evenly less further
# away, down to 0 at food_smell_reach.
#
# This is no pheromone. No ant lays it, and it neither spreads nor fades: it is there
# for as long as the food is, and the same all round, because there is no wind.
func smell_of(source: FoodSource, place: Vector2) -> float:
	return maxf(1.0 - place.distance_to(source.position) / food_smell_reach, 0.0)


# DESIGN.md §3.3 step 6: moves every ant in id order, the one the player steers by the
# thumb and any other as it chooses. Returns the ants that have walked into the
# entrance, to be taken into the nest by World.
func update_ants(movement: Movement, foraging: Foraging, hauling: Hauling, dt: float, rng: Rng, events: Array[SimEvent]) -> Array[Ant]:
	var home: Array[Ant] = []
	for ant in ants:
		var before := ant.position
		if ant.is_steered:
			var strength := minf(ant.move_intent.length(), 1.0)
			if strength > 0.0:
				ant.wanted_bearing = ant.move_intent.angle()
				movement.walk(ant, strength, dt)
		elif ant.state == Ant.State.HAULING_SPOIL:
			hauling.choose_way(ant, self)
			movement.walk(ant, 1.0, dt)
			if hauling.is_far_enough(ant, self):
				hauling.drop(ant, self)
				events.append(SimEvent.new(SimEvent.Type.SPOIL_DROPPED, id, ant.position, ant.id))
		else:
			foraging.choose_way(ant, self, dt, rng)
			movement.walk(ant, 1.0, dt)
		ant.position = ant.position.clamp(Vector2.ZERO, size)
		foraging.lay_trail(ant, self, ant.position, ant.position.distance_to(before))
		foraging.pick_up(ant, self)
		if ant.position != before and _is_going_in(ant):
			home.append(ant)
	return home


# Says where on the surface an entrance comes out. The nest is a slice through the ground
# from left to right, and the first entrance is in the middle of the surface. So any
# other is as far left or right of that as it is in the nest (DESIGN.md §10.3).
func put_on_the_ground(entrance: Entrance) -> void:
	var edge := Vector2(EDGE_MARGIN, EDGE_MARGIN)
	entrance.place = (size / 2.0 + Vector2(entrance.x - entrances[0].x, 0.0)).clamp(edge, size - edge)


# The entrance nearest to a place, as the crow flies.
func nearest_entrance(place: Vector2) -> Entrance:
	var nearest := entrances[0]
	for entrance in entrances:
		if entrance.place.distance_to(place) < nearest.place.distance_to(place):
			nearest = entrance
	return nearest


# Puts an ant at the edge of the entrance it has come out of, facing away from it this
# way.
func place_at_entrance(ant: Ant, bearing: float) -> void:
	ant.bearing = bearing
	ant.wanted_bearing = bearing
	ant.position = entrance_of(ant).place + Vector2.from_angle(bearing) * entrance_of(ant).radius


# Whether an ant is on its way down a hole and not on its way out of it. If so, that is
# its entrance from then on. One that looks for food and walks over an entrance goes in
# too, and comes out again. That is what happens to those that follow a trail the wrong
# way.
func _is_going_in(ant: Ant) -> bool:
	for entrance in entrances:
		var to_middle := entrance.place - ant.position
		if to_middle.length() <= entrance.radius and Vector2.from_angle(ant.bearing).dot(to_middle) > 0.0:
			ant.entrance_id = entrance.id
			return true
	return false


# Fills a source, somewhere by chance: anywhere but close to the first entrance. Close to
# one that the player has dug it may lie, and that is what digging one is good for.
func _grow(source: FoodSource, rng: Rng) -> void:
	source.crumbs = _food_per_source
	for i in range(MOST_TRIES):
		source.position = Vector2(rng.float_between(EDGE_MARGIN, size.x - EDGE_MARGIN),
			rng.float_between(EDGE_MARGIN, size.y - EDGE_MARGIN))
		if source.position.distance_to(entrances[0].place) >= _food_distance_min:
			return


func _take(surface_tuning: Dictionary) -> void:
	_food_per_source = int(surface_tuning["food_per_source"])
	_food_respawn_interval = float(surface_tuning["food_respawn_interval"])
	_food_distance_min = float(surface_tuning["food_distance_min"])
	food_smell_reach = float(surface_tuning["food_smell_reach"])
