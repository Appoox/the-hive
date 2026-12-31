# tools/colony_run.gd
# Plays many colonies headless, as fast as the machine allows, and sums up how
# they went: whether the numbers in data/tuning.json make an economy or a death
# spiral (DESIGN.md §14, v0.2). Nothing in the game uses it.
#
#   "$GODOT" --headless --path . -s res://tools/colony_run.gd
#   "$GODOT" --headless --path . -s res://tools/colony_run.gd -- minutes=120 colony.egg_interval=40
#
# What it takes after the "--", all of it optional:
#   colonies=N         how many colonies to play, each from a seed of its own
#   minutes=N          how long to play each one, in minutes of the game's time
#   famine=N           from minute N on, no food grows back outside
#   own_nests=0        all of them in the hand-made nest, instead of each in one of its own
#   small=1            each begins with a small nest
#   ants=0|1|2         some who do both, harvesters, or leaf-cutters (Choice.Ants)
#   stride=2           steps twice as long, as in a nest where the player is not (Kin)
#   section.key=value  another number for this run only, for anything in tuning.json
extends SceneTree

const NEST_MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# About how many rows the table gets, however long the run is.
const ROWS := 12

# The options and what they are when not given. The last two are for the processes
# this one starts: which part of the colonies to play, out of how many. Given only
# part=0, this one plays them all itself, slowly, and shows any error they run into.
var _options := {"colonies": 12, "minutes": 60, "famine": -1, "own_nests": 1, "small": 0, "ants": 0, "stride": 1, "part": -1, "parts": 1}
var _nest_map: Dictionary
var _tuning: Dictionary
var _minutes_per_row: int


func _init() -> void:
	_nest_map = JSON.parse_string(FileAccess.get_file_as_string(NEST_MAP_PATH))
	_tuning = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	if OS.get_cmdline_user_args().has("small=1"):
		for section: String in _tuning["small_start"]:
			if _tuning["small_start"][section] is Dictionary:
				_tuning[section].merge(_tuning["small_start"][section], true)
	# Building a world first finds an impossible number before anything is played.
	if not _read_command_line() or World.from_dict(_nest_map, _tuning) == null:
		quit(1)
		return
	_minutes_per_row = maxi(1, ceili(float(_options["minutes"]) / ROWS))
	if _options["part"] >= 0:
		for number in range(_options["part"], _options["colonies"], _options["parts"]):
			print(JSON.stringify(_play(number)))
		quit()
		return
	var first_seed := int(_tuning["sim"]["default_seed"])
	print("Playing %d colonies for %d minutes each, seeds %d to %d." % [_options["colonies"], _options["minutes"],
		first_seed, first_seed + _options["colonies"] - 1])
	var colonies := _play_all()
	if colonies.size() == _options["colonies"]:
		_print_table(colonies)
	else:
		push_error("colony_run: only %d of %d colonies were played to the end. Add part=0 to see why." % [
			colonies.size(), _options["colonies"]])
	quit(0 if colonies.size() == _options["colonies"] else 1)


# Reads the options into _options, and other numbers into _tuning. Returns false
# after push_error if there is something it does not know.
func _read_command_line() -> bool:
	for argument in OS.get_cmdline_user_args():
		var key := argument.get_slice("=", 0)
		var value := argument.get_slice("=", 1)
		var section := key.get_slice(".", 0)
		var name := key.get_slice(".", 1)
		if not value.is_valid_float():
			push_error("colony_run: \"%s\" should be something=number." % argument)
			return false
		if _options.has(key):
			_options[key] = int(value)
		elif _tuning.get(section) is Dictionary and _tuning[section].has(name):
			print("%s is %s instead of %s." % [key, float(value), _tuning[section][name]])
			_tuning[section][name] = float(value)
		else:
			push_error("colony_run: there is no \"%s\" in %s." % [key, TUNING_PATH])
			return false
	if _options["colonies"] < 1 or _options["minutes"] < 1:
		push_error("colony_run: colonies and minutes must be at least 1.")
		return false
	return true


# Plays every colony, on all cores at once, and returns how each one went. GDScript
# on several threads is slower than on one, so each core gets a Godot of its own,
# which plays its part and prints a line for each colony.
func _play_all() -> Array[Dictionary]:
	var parts := mini(OS.get_processor_count(), _options["colonies"])
	var pipes: Array[FileAccess] = []
	for part in range(parts):
		var arguments := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s",
			get_script().resource_path, "--"]
		arguments.append_array(OS.get_cmdline_user_args())
		arguments.append_array(["part=%d" % part, "parts=%d" % parts])
		pipes.append(OS.execute_with_pipe(OS.get_executable_path(), arguments)["stdio"])
	var colonies: Array[Dictionary] = []
	for pipe in pipes:
		# A pipe never reports the end of a file: reading past the end is an error.
		while pipe.get_error() == OK:
			var line := pipe.get_line()
			if line.begins_with("{"):
				colonies.append(JSON.parse_string(line))
	return colonies


# Plays the colony with this number from start to end. Returns how it stood at
# every row of the table, and the minute it died out in, or -1.
func _play(number: int) -> Dictionary:
	var tuning := _tuning.duplicate(true)
	tuning["sim"]["default_seed"] = int(tuning["sim"]["default_seed"]) + number
	var nest_map := _nest_map
	var whats_in := Choice.with(_options["ants"] as Choice.Ants)
	if _options["own_nests"] > 0 or _options["small"] > 0:
		nest_map = NestPlan.draw_up(int(tuning["sim"]["default_seed"]), _options["small"] > 0, tuning["nest_plan"], whats_in.has_garden())
	var world := World.from_dict(nest_map, tuning, whats_in)
	var nobody_steers := TickInput.away()
	var events: Array[SimEvent] = []
	var rows := [_standing(world, events)]
	var died_out := -1
	for minute in range(1, _options["minutes"] + 1):
		if minute - 1 == _options["famine"]:
			# What is still out there can be gathered; what grows back is nothing.
			tuning["surface"]["food_per_source"] = 0
			tuning["surface"]["food_per_source_far"] = 0
			world.retune(tuning)
		if not world.colony.is_dead:
			world.stride = _options["stride"]
			for tick in range(floori(60.0 * world.tick_hz / world.stride)):
				world.tick(nobody_steers)
			events.append_array(world.drain_events())
			if world.colony.is_dead:
				died_out = minute
		if minute % _minutes_per_row == 0 or minute == _options["minutes"]:
			rows.append(_standing(world, events))
			events.clear()
	return {"rows": rows, "died_out": died_out}


# How a colony stands now, and what it lost by these events.
func _standing(world: World, events: Array[SimEvent]) -> Dictionary:
	var ants := world.living_ants()
	return {
		"ants": ants.size(),
		"soldiers": ants.filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER).size(),
		"larvae": world.colony.larvae.size(),
		"food": world.colony.food,
		"ants_died": _count(events, SimEvent.Type.ANT_DIED),
		"larvae_died": _count(events, SimEvent.Type.LARVA_DIED),
	}


func _count(events: Array[SimEvent], type: SimEvent.Type) -> int:
	return events.filter(func(event: SimEvent) -> bool: return event.type == type).size()


func _print_table(colonies: Array[Dictionary]) -> void:
	print("")
	print("Each number is the middle one of all colonies; for ants, the fewest and the most are in")
	print("brackets. Deaths are the average per colony since the row above.")
	print("")
	print("minute  ants            soldiers  larvae    food  ants died  larvae died  colonies dead")
	for row in range(colonies[0]["rows"].size()):
		var minute := mini(row * _minutes_per_row, _options["minutes"])
		var ants := _sorted(colonies, row, "ants")
		print("%6d  %-14s  %8d  %6d  %6d  %9.1f  %11.1f  %13d" % [minute,
			"%d (%d to %d)" % [_middle(ants), ants[0], ants[-1]], _middle(_sorted(colonies, row, "soldiers")),
			_middle(_sorted(colonies, row, "larvae")), _middle(_sorted(colonies, row, "food")),
			_average(_sorted(colonies, row, "ants_died")), _average(_sorted(colonies, row, "larvae_died")),
			_died_out(colonies, minute).size()])
	var died_out := _died_out(colonies, _options["minutes"])
	print("")
	if died_out.is_empty():
		print("No colony died out.")
	else:
		print("%d of %d colonies died out, in minutes %s." % [died_out.size(), colonies.size(), ", ".join(died_out)])


# One number of every colony at this row, from the lowest to the highest.
func _sorted(colonies: Array[Dictionary], row: int, what: String) -> Array:
	var numbers := colonies.map(func(colony: Dictionary) -> float: return colony["rows"][row][what])
	numbers.sort()
	return numbers


# The minutes in which colonies had died out by `minute`, in order.
func _died_out(colonies: Array[Dictionary], minute: int) -> Array:
	var minutes := colonies.map(func(colony: Dictionary) -> int: return int(colony["died_out"]))
	minutes = minutes.filter(func(at: int) -> bool: return at >= 0 and at <= minute)
	minutes.sort()
	return minutes


func _middle(sorted_numbers: Array) -> float:
	@warning_ignore("integer_division")
	return sorted_numbers[sorted_numbers.size() / 2]


func _average(numbers: Array) -> float:
	return numbers.reduce(func(sum: float, number: float) -> float: return sum + number, 0.0) / numbers.size()
