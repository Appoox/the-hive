# sim/nectar.gd
# Drops of nectar on the leaves and stems of plants (DESIGN.md §10.12), for the ants that keep insects off them. Not every plant has any: of ours
# sunflowers right below the blossom and where their upper leaves begin, blueberries at the foot of their leaves, and strawberries.
#
# They are there in spring and in summer. Each fills an ant's crop once, and is back after a while. Ants climb for them (Climbing), and share them
# at home from mouth to mouth like anything sweet (Sharing).
class_name Nectar
extends RefCounted

# The keys this class reads from the "nectar" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["back_in"]
# How many places each species has, by Plant.Species. After the World List of Plants with Extrafloral Nectaries, extrafloralnectaries.org.
const PLACES: Array[int] = [0, 5, 0, 3, 0, 2, 0, 0, 0, 0, 0, 0]
# From when to when there are some, in seasons since the last winter, how fast they dry up after that, in seconds, and how large a plant has to be.
const FROM := 0.3
const TO := 2.0
const DRIES_IN := 60.0
const GROWN := 0.35
# How often plants are looked after, in seconds.
const LOOKS_EVERY := 1.0

# How long it takes until a drop is there again, in seconds.
var back_in := 1.0
var is_on := false

var _until_look := LOOKS_EVERY


# Reads and checks the "nectar" tuning section. Without one there are no drops on plants. Returns null after push_error if anything is missing or
# out of range.
static func from_dict(nectar_tuning: Dictionary) -> Nectar:
	if not is_tuning_valid(nectar_tuning):
		return null
	var nectar := Nectar.new()
	nectar.retune(nectar_tuning)
	return nectar


static func is_tuning_valid(nectar_tuning: Dictionary) -> bool:
	return nectar_tuning.is_empty() or TuningCheck.passes("Nectar", nectar_tuning, ABOVE_ZERO, [], [])


# Takes new values between ticks.
func retune(nectar_tuning: Dictionary) -> void:
	is_on = not nectar_tuning.is_empty()
	for key: String in ABOVE_ZERO if is_on else [] as Array[String]:
		set(key, float(nectar_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	if not is_on or world.surface.plants == null or world.is_guest:
		return
	_until_look -= dt
	if _until_look > 0.0:
		return
	_until_look += LOOKS_EVERY
	var year := world.seasons().year if world.seasons().is_on else 1.5
	for plant in world.surface.plants.all:
		var places := PLACES[plant.species]
		if places == 0:
			continue
		if plant.nectar.size() != places:
			# Not all at once: a plant that one comes across has some drops and some places where one is on its way.
			plant.nectar.resize(places)
			for i in range(places):
				plant.nectar[i] = plant.own(40 + i)
		var is_time := year >= FROM and year < TO and plant.grown >= GROWN and plant.withered < 0.3 and not plant.is_dying
		for i in range(places):
			plant.nectar[i] = move_toward(plant.nectar[i], 1.0 if is_time else 0.0, LOOKS_EVERY / (back_in if is_time else DRIES_IN))


# Whether any drop on this plant is there to drink.
func has_some(plant: Plant) -> bool:
	return is_on and 1.0 in plant.nectar


# The number of the drop that is nearest to an ant up on a plant, no further than it can reach, or -1.
func near(ant: Ant, world: World) -> int:
	var plant := world.surface.plants.find(ant.plant_id) if is_on and ant.plant_id >= 0 and world.surface.plants != null else null
	if plant == null or ant.fall_speed > 0.0 or not has_some(plant):
		return -1
	var limbs := world.climbing().limbs_of(plant, world)
	var found := -1
	var reach := world.climbing().fruit_reach
	for i in range(mini(plant.nectar.size(), limbs.nectaries.size())):
		var place := limbs.nectaries[i]
		if plant.nectar[i] < 1.0 or place.x < 0.0:
			continue
		var off := (limbs.at_nectary(i) * plant.grown).distance_to(ant.perch)
		if off <= reach:
			reach = off
			found = i
	return found


# The ant drinks this one.
func drink(ant: Ant, number: int, world: World) -> void:
	world.surface.plants.find(ant.plant_id).nectar[number] = 0.0
	world.foods().fill_up(ant, world.colony)
