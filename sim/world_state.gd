# sim/world_state.gd
# Keeps a whole World as bytes, and makes a World of them again (DESIGN.md §15.5), so that a
# colony is still there the next time. game/ writes the bytes to a file.
#
# There is no list of what has to be kept. It goes from the World to everything that the World
# has, and from there to what that has, and notes every variable of each object by its name. So
# whatever is added to the simulation one day is kept too, without anybody having to think of
# it. An object that several others know of, such as the larva that an ant carries, is noted
# once, and afterwards they all have the same one again.
#
# What can be worked out again is left out, because it is large: the outline of the nest, for
# one, and the ways through it. Each class names that in a constant, NOT_KEPT, and
# World.take_up_again() works it out.
#
# If something moves from one class to another it stays there by its old name, asks the new one, and is named in a constant that begins with KEPT_BY_. Then it is
# noted only once, and a file from before that still says where it belongs.
class_name WorldState
extends RefCounted

# Goes up whenever what was kept before can no longer be made sense of.
const VERSION := 2
# How a value is noted that is more than a number, a vector or a packed array: as an array with
# one of these in front.
enum Noted { OBJECT, ARRAY, DICTIONARY, CHANCE }


# Every class that a World is made of, by the name it is noted under, with something to call its
# _init with. What that sets is overwritten right after.
static func _classes() -> Dictionary:
	return {
		"Kin": [Kin, []],
		"Rivals": [Rivals, []],
		"Brawl": [Brawl, []],
		"Visits": [Visits, []],
		"Commuting": [Commuting, []],
		"Plugging": [Plugging, []],
		"Leading": [Leading, []],
		"Raiding": [Raiding, []],
		"Patrol": [Patrol, []],
		"Round": [Patrol.Round, []],
		"Border": [Border, []],
		"World": [World, []],
		"NestSim": [NestSim, [null]],
		"SurfaceSim": [SurfaceSim, [SceneSim.SceneId.SURFACE]],
		"Land": [Land, []],
		"Lying": [Lying, []],
		"FoodSource": [SurfaceSim.FoodSource, []],
		"EarthField": [EarthField, []],
		"Obstacle": [Obstacle, [Obstacle.Kind.STONE, Vector2.ZERO, Vector2.ONE, 1.0]],
		"Entrance": [Entrance, [0, 0.0]],
		"Terrain": [Terrain, []],
		"PheromoneField": [PheromoneField, []],
		"Weather": [Weather, []],
		"Shower": [Shower, []],
		"Hoarding": [Hoarding, []],
		"Rearing": [Rearing, []],
		"Fat": [Fat, []],
		"Rest": [Rest, []],
		"Swimming": [Swimming, []],
		"Seasons": [Seasons, []],
		"Litter": [Litter, []],
		"Frost": [Frost, []],
		"Snow": [Snow, []],
		"Wintering": [Wintering, []],
		"Waste": [Waste, []],
		"Piece": [Waste.Piece, [Waste.Of.HUSK, Vector2.ZERO]],
		"Garden": [Garden, []],
		"Harvest": [Harvest, []],
		"Plot": [Garden.Plot, []],
		"Tuft": [Garden.Tuft, []],
		"GardenLeaf": [Garden.Leaf, []],
		"Stick": [Litter.Stick, [Vector2.ZERO, 0.0, 1.0]],
		"Plants": [Plants, []],
		"Plant": [Plant, [0, Plant.Species.GRASS, Vector2.ZERO]],
		"Soil": [Soil, []],
		"Water": [Water, []],
		"Ant": [Ant, [0]],
		"Colony": [Colony, []],
		"Larva": [Colony.Larva, [0]],
		"Queen": [Queen, []],
		"Movement": [Movement, []],
		"Foraging": [Foraging, []],
		"Hauling": [Hauling, []],
		"Pile": [Hauling.Pile, [Vector2.ZERO, [] as Array[Vector2i]]],
		"Digging": [Digging, []],
		"Layout": [Digging.Layout, []],
		"Chamber": [Digging.Chamber, [1, 0.0, 0.0, 0.0]],
		"Begun": [Digging.Begun, [Vector2.ZERO]],
		"Store": [NestSim.Store, [Vector2.ZERO]],
		"Bite": [Digging.Bite, [Vector2.ZERO, 1.0, Vector2.DOWN]],
		"Trunk": [Trunk, []],
		"Paving": [Paving, []],
		"Clay": [Clay, []],
		"Walling": [Walling, []],
		"Site": [Walling.Site, []],
		"Resin": [Resin, []],
		"Climbing": [Climbing, []],
		"Sharing": [Sharing, []],
		"Cutting": [Cutting, []],
		"Nectar": [Nectar, []],
		"Aphids": [Aphids, []],
		"Roof": [Roof, []],
		"Herd": [Aphids.Herd, []],
		"Hunter": [Aphids.Hunter, []],
		"Stray": [Aphids.Stray, []],
		"Heap": [Aphids.Heap, []],
		"Snippet": [Cutting.Snippet, []],
		"Fall": [Cutting.Fall, []],
		"Wound": [Resin.Wound, [Resin.By.BRANCH, Vector2.ZERO]],
		"Brood": [Brood, []],
		"Handling": [Handling, []],
		"Alarm": [Alarm, []],
		"Raids": [Raids, []],
		"Worm": [Worm, [0, 1.0, 0.0]],
		"Defence": [Defence, []],
		"Messenger": [Messenger, []],
		"Nursing": [Nursing, []],
		"Daytime": [Daytime, []],
		"Thieves": [Thieves, []],
		"Thief": [Thieves.Thief, []],
		"Swarming": [Swarming, []],
		"Bird": [Swarming.Bird, []],
		"Founding": [Founding, []],
		"Eating": [Eating, []],
		"Foods": [Foods, []],
		"Insect": [Insect, [0, Insect.Kind.BEETLE, Vector2.ZERO, 1, 0.0]],
		"Remains": [Remains, [Remains.Of.WORKER, 0, Vector2.ZERO, 1, 1.0]],
		"Closing": [Closing, []],
		"Plug": [Closing.Plug, [Vector2.ZERO, Vector2.RIGHT, 1.0, 0.0]],
		"Rng": [Rng, [0]],
		"Chronicle": [Chronicle, []],
		"Choice": [Choice, []],
	}


# --- Keeping ----------------------------------------------------------------------------------

# Everything there is to know about a World, or about a Kin with all of its Worlds, as bytes. Call
# it between ticks.
static func keep(whole: RefCounted) -> PackedByteArray:
	if whole is Kin:
		(whole as Kin).finish_tick()
	var notes := _Notes.new()
	notes.note(whole)
	return var_to_bytes({"version": VERSION, "names": notes.names, "objects": notes.objects})


# Goes through a world and notes what it finds.
class _Notes:
	# For each class, by the name it is noted under: the names of its variables.
	var names := {}
	# Every object: the name of its class, and its values, in the order of those names.
	var objects := []
	# Which number each object has in that list, and what class each script is.
	var _numbers := {}
	var _class_of := {}

	func _init() -> void:
		var classes := WorldState._classes()
		for class_id: String in classes:
			_class_of[classes[class_id][0]] = class_id

	func note(object: Object) -> Array:
		if object is RandomNumberGenerator:
			return [Noted.CHANCE, object.seed, object.state]
		if _numbers.has(object):
			return [Noted.OBJECT, _numbers[object]]
		var class_id: String = _class_of.get(object.get_script(), "")
		if class_id == "":
			push_error("WorldState: nothing is known of the class of %s." % object)
			return [Noted.OBJECT, -1]
		if not names.has(class_id):
			names[class_id] = WorldState._variables_of(object)
		_numbers[object] = objects.size()
		var values := []
		# First its place in the list, because what it has may know it too.
		objects.append([class_id, values])
		for name: String in names[class_id]:
			values.append(_value(object.get(name)))
		return [Noted.OBJECT, _numbers[object]]

	func _value(value: Variant) -> Variant:
		if value is Object:
			return note(value)
		if value is Array:
			var noted := []
			for entry: Variant in value:
				noted.append(_value(entry))
			return [Noted.ARRAY, noted]
		if value is Dictionary:
			var noted := []
			for key: Variant in value:
				noted.append(_value(key))
				noted.append(_value(value[key]))
			return [Noted.DICTIONARY, noted]
		return value


# The names of the variables that an object's script and those it extends give it, but for those
# that are not kept.
static func _variables_of(object: Object) -> PackedStringArray:
	var variables := PackedStringArray()
	var not_kept := _named_in(object, "NOT_KEPT") + _named_in(object, "KEPT_BY_")
	for property in object.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not property["name"] in not_kept:
			variables.append(property["name"])
	return variables


# All names in the constants of an object's script, and of those it extends, that are called this or begin with it.
static func _named_in(object: Object, constant: String) -> Array:
	var names := []
	var script: Script = object.get_script()
	while script != null:
		var constants := script.get_script_constant_map()
		for own: String in constants:
			if own.begins_with(constant):
				names.append_array(constants[own])
		script = script.get_base_script()
	return names


# --- Giving it back ---------------------------------------------------------------------------

# The World that these bytes were made of. Null if they are not whole, or from a version that
# kept something else.
static func give_back(bytes: PackedByteArray) -> World:
	var world := _whole_of(bytes) as World
	if world != null:
		world.take_up_again()
	return world


# The same for a Kin.
static func give_back_kin(bytes: PackedByteArray) -> Kin:
	var kin := _whole_of(bytes) as Kin
	if kin == null or kin.worlds.is_empty():
		return null
	for world: World in kin.worlds + kin.nests:
		world.take_up_again()
	if kin.rivals != null:
		kin.rivals.world.take_up_again()
	kin.introduce()
	return kin


static func _whole_of(bytes: PackedByteArray) -> Object:
	var kept: Variant = bytes_to_var(bytes) if bytes.size() > 4 else null
	if not kept is Dictionary or kept.get("version") != VERSION:
		return null
	var classes := _classes()
	# First all the objects, empty, and then what each of them has: that can be any of the others.
	var objects: Array[Object] = []
	for noted: Array in kept["objects"]:
		if not classes.has(noted[0]):
			return null
		# Each with a list of its own, if its _init takes one. Until v0.14 all heaps of loose dirt had one and the same after this, that of the last of them (NestSim.put_dirt_in_order).
		objects.append(classes[noted[0]][0].callv("new", (classes[noted[0]][1] as Array).duplicate(true)))
	for i in range(objects.size()):
		var class_id: String = kept["objects"][i][0]
		var variables: PackedStringArray = kept["names"][class_id]
		var known := _variables_of(objects[i])
		# What another object keeps for it by now, but it had itself when this file was written.
		var once := _named_in(objects[i], "KEPT_BY_")
		for k in range(variables.size()):
			if variables[k] in known or variables[k] in once:
				_fill(objects[i], variables[k], _made_of(kept["objects"][i][1][k], objects))
	return objects[0] if not objects.is_empty() else null


# A typed array stays the one that the object has, and is only filled.
static func _fill(object: Object, name: String, value: Variant) -> void:
	var own: Variant = object.get(name)
	if own is Array and value is Array:
		own.assign(value)
	elif own is Dictionary and value is Dictionary:
		own.assign(value)
	else:
		object.set(name, value)


static func _made_of(noted: Variant, objects: Array[Object]) -> Variant:
	if not noted is Array:
		return noted
	match noted[0]:
		Noted.OBJECT:
			return objects[noted[1]]
		Noted.CHANCE:
			var generator := RandomNumberGenerator.new()
			generator.seed = noted[1]
			generator.state = noted[2]
			return generator
		Noted.ARRAY:
			var entries := []
			for entry: Variant in noted[1]:
				entries.append(_made_of(entry, objects))
			return entries
	var dictionary := {}
	for i in range(0, noted[1].size(), 2):
		dictionary[_made_of(noted[1][i], objects)] = _made_of(noted[1][i + 1], objects)
	return dictionary
