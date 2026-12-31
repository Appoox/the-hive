# sim/kin.gd
# All the colonies of one family (DESIGN.md §8.7): the first, and the one that a young queen of
# hers has founded. Each is a World of its own, with its own nest, ground, food and worms, and all
# of them live on all the time. The player is in one of them.
#
# If the player flies as the young queen the other land is there as soon as she comes to it, without a nest (World.wild). She founds one there (Founding),
# or dies, and then the land is forgotten, and the first colony raises another one in the next year.
#
# The ground of the one joins that of the other: whoever steers an ant over the edge on that side
# comes out at the edge of the other, with whatever the ant carries.
class_name Kin
extends RefCounted

# The keys this class reads from the "kin" section of data/tuning.json.
const ZERO_OR_MORE: Array[String] = ["queens_from", "queens", "founding_time"]
const WHOLE: Array[String] = ["queens_from", "queens"]
# The seed of the daughter's nest comes from that of the first, by this.
const NEXT_SEED := 777_001
# An ant goes over from so close to the edge, in tiles, and comes out so far from the other.
const AT_EDGE := 0.7
const COMES_OUT_AT := 1.6

# What WorldState leaves out. Whoever keeps a family finishes the tick first.
const NOT_KEPT: Array[String] = ["_to_do"]
# What the rivals do outside that whoever is there sees.
const SEEN_BY_ALL: Array[SimEvent.Type] = [SimEvent.Type.SPOIL_DROPPED, SimEvent.Type.SEED_FELL, SimEvent.Type.CRUMB_DROPPED, SimEvent.Type.ANT_DIED]

var worlds: Array[World] = []
# In which of them the player is.
var here := 0
# On which side of the first one's ground the other lies: 1 for the right, -1 for the left.
var side := 1
# How long it takes until the young queen has a nest that one can go to, in seconds, or below 0 if
# none has flown yet.
var founds_in := -1.0

# The other colony on the land of the first one, or null if there is none in this game.
var rivals: Rivals

var _tuning := {}
# What is still to be done in the tick that has been begun, one colony after the other.
var _to_do: Array[Callable] = []
# How many young queens of the first colony have died so far that this knows of.
var _lost := 0


# A new game: a colony that begins in this nest, and rivals far out on its land, if there are any in this game. `whats_in` is what the player has chosen, or null for everything.
static func begin(nest_map: Dictionary, tuning: Dictionary, whats_in: Choice = null, is_small := false) -> Kin:
	var wide := Rivals.widened(whats_in.applied_to(tuning) if whats_in != null else tuning)
	var kin := of(World.from_dict(nest_map, wide, whats_in), tuning)
	if kin != null and wide.has("rivals"):
		kin.rivals = Rivals.settle(kin.worlds[0], _for_others(kin.worlds[0], tuning), is_small)
		if kin.rivals == null:
			return null
	return kin


# A new game that begins with a young queen in the air (DESIGN.md §15.12), over land where nobody lives yet but the rivals, if there are any. They have no more to begin with than she will have.
static func begin_alone(tuning: Dictionary, whats_in: Choice = null) -> Kin:
	var own := with_starts(tuning)
	var wide := Rivals.widened(whats_in.applied_to(own) if whats_in != null else own)
	var land := World.wild(NestPlan.draw_up_wild(int(wide["sim"]["default_seed"]), wide["nest_plan"]), wide, whats_in)
	var kin := of(land, tuning)
	if kin == null:
		return null
	land.let_queen_fly_in()
	if wide.has("rivals"):
		kin.rivals = Rivals.settle(land, _for_others(land, own), true)
		if kin.rivals == null:
			return null
	return kin


# The numbers that the rivals on this one's land go by. What is different for leaf-cutters depends on whether they are some (Rivals).
static func _for_others(first: World, tuning: Dictionary) -> Dictionary:
	return Rivals.widened(first.choice.for_others().applied_to(tuning))


# The numbers for a nest with a single chamber that a young queen has founded. What was passed in stays as it is.
static func with_starts(tuning: Dictionary) -> Dictionary:
	var own := tuning.duplicate(true)
	for start: String in ["small_start", "daughter_start"]:
		for section: String in own.get(start, {}):
			# Without a section of its own there is none of that in this game (Foods).
			if own[start][section] is Dictionary and own.has(section):
				own[section].merge(own[start][section], true)
	return own


# On which side of its ground the land of a daughter will be, for a colony with this seed.
static func side_of(world_seed: int) -> int:
	return 1 if world_seed % 2 == 0 else -1


# A family of one so far. `tuning` is the whole parsed tuning.json. Null if the "kin" section is
# bad: that has been reported. Without one there will never be another colony.
static func of(first: World, tuning: Dictionary) -> Kin:
	if first == null or not is_tuning_valid(tuning.get("kin", {})):
		return null
	var kin := Kin.new()
	kin.worlds.append(first)
	kin.side = side_of(first.world_seed)
	kin._take(tuning)
	return kin


static func is_tuning_valid(kin_tuning: Dictionary) -> bool:
	return kin_tuning.is_empty() or TuningCheck.passes("Kin", kin_tuning, [], ZERO_OR_MORE, WHOLE)


# Takes new values between ticks, for all of them. Returns whether they were taken.
func retune(tuning: Dictionary) -> bool:
	if not is_tuning_valid(tuning.get("kin", {})):
		return false
	var wide := Rivals.widened(worlds[0].choice.applied_to(tuning)) if rivals != null else tuning
	for one in worlds:
		if not one.retune(_with_seed_of(one, wide if one == worlds[0] else tuning)):
			return false  # The first has refused, so the others have not been asked.
	if rivals != null and not rivals.retune(_with_seed_of(worlds[0], _for_others(worlds[0], tuning))):
		return false
	_take(tuning)
	return true


func _take(tuning: Dictionary) -> void:
	_tuning = worlds[0].choice.applied_to(tuning).duplicate(true)
	var own: Dictionary = _tuning.get("kin", {})
	for i in range(worlds.size()):
		worlds[i].kin_side = side_from(i)
	worlds[0].queens_from = int(own.get("queens_from", 0))
	_want_queens()


func _want_queens() -> void:
	worlds[0].queens_wanted = int(_tuning.get("kin", {}).get("queens", 0)) if worlds.size() == 1 and founds_in < 0.0 else 0


# World.retune() refuses another seed than the one it began with.
static func _with_seed_of(one: World, tuning: Dictionary) -> Dictionary:
	var own := tuning.duplicate()
	own["sim"] = (tuning.get("sim", {}) as Dictionary).duplicate()
	own["sim"]["default_seed"] = one.world_seed
	return own


# Whether this began with a young queen alone (begin_alone), and she has died before there was a colony. Then there is nothing left to go on with.
func is_lost() -> bool:
	return worlds[0].founding != null and worlds[0].find_ant(worlds[0].founding.queen_id) == null


# The one where the player is.
func world() -> World:
	return rivals.world if is_abroad() else worlds[here]


# Whether the player's ant is in the nest of the rivals now.
func is_abroad() -> bool:
	return rivals != null and here == 0 and rivals.is_player_there(worlds[0])


# The colony that the player belongs to, wherever the ant is.
func home() -> World:
	return worlds[here]


# On which side of this one's ground the other lies.
func side_from(which: int) -> int:
	return side if which == 0 else -side


# One tick of all of them. Where the player is not, everybody lives by themselves.
func tick(input: TickInput) -> void:
	begin_tick(input)
	finish_tick()


# The same in pieces, one for each colony: this does the first of them, and go_on() the next. So whoever shows it can spread a tick over several frames. What comes of it is the same.
func begin_tick(input: TickInput) -> void:
	finish_tick()
	if rivals != null:
		rivals.introduce(worlds[0])
	for i in range(worlds.size()):
		_to_do.append(_tick_one.bind(i, input))
		if i == 0 and rivals != null:
			_to_do.append(rivals.tick.bind(worlds[0], input))
	_to_do.append(_end_tick.bind(input))
	go_on()


# Does the next piece. Returns whether there is another.
func go_on() -> bool:
	if not _to_do.is_empty():
		(_to_do.pop_front() as Callable).call()
	return not _to_do.is_empty()


# Whether a tick has been begun and there is something left to do in it.
func is_in_tick() -> bool:
	return not _to_do.is_empty()


func finish_tick() -> void:
	while go_on():
		pass


func _tick_one(i: int, input: TickInput) -> void:
	if worlds[i].founding != null and i != here:
		return  # She has flown back. Nobody lives there.
	if i > 0:
		worlds[i].weather().follow(worlds[0].weather())  # It is the same sky.
	var told := input if i == here and not is_abroad() else TickInput.away()
	told.send_rain = input.send_rain
	told.send_season = input.send_season
	told.send_queen = input.send_queen and worlds.size() == 1 and int(_tuning.get("kin", {}).get("queens", 0)) > 0
	worlds[i].tick(told)


func _end_tick(input: TickInput) -> void:
	for one in worlds:
		if one != world():
			one.drain_events()  # Nobody is there to see it.
	if rivals != null and rivals.world != world():
		for event in rivals.world.drain_events():
			# What happens on the ground that both share can be seen, too.
			if event.scene_id == SceneSim.SceneId.SURFACE and event.type in SEEN_BY_ALL:
				worlds[0].pass_on(event)
	if worlds[0].founding != null:
		return  # This is the first of them, and she has still to found it (begin_alone).
	if worlds.size() == 1 or worlds[1].founding != null:
		_look_after_young_queen()
	if worlds.size() == 1:
		_wait_for_daughter()
		_go_over(input)
	elif worlds[1].founding != null or not _go_where_there_is_life():
		_go_over(input)


# --- A nest of her own --------------------------------------------------------------------------

func _wait_for_daughter() -> void:
	var mother := worlds[0]
	if founds_in < 0.0:
		if mother.flown > 0:
			founds_in = float(_tuning["kin"]["founding_time"])
			mother.queens_wanted = 0
		return
	founds_in -= mother.tick_seconds
	if founds_in <= 0.0:
		founds_in = 0.0
		_found()


# What she has flown for is over if she has died, and the first colony does not raise another one before next spring.
func _look_after_young_queen() -> void:
	var mother := worlds[0]
	var has_died := mother.queens_lost > _lost or (worlds.size() > 1 and worlds[1].queens_lost > 0)
	if not has_died and not (worlds.size() > 1 and mother.flown > 0):
		return
	if worlds.size() > 1:
		# Nobody will live there, or another young queen has flown off by herself.
		worlds.remove_at(1)
		if here == 1:
			here = 0
			mother.take_anybody()
	_want_queens()
	if has_died:
		_lost = mother.queens_lost
		var seasons := mother.seasons()
		mother.queens_from_day = mother.daytime.days + mother.daytime.hour + ((4.0 - seasons.year) * seasons.days if seasons.is_on else 4.0)


# The land beyond the edge, for a young queen who comes over it. Nobody has lived there yet.
func _discover_land() -> bool:
	var mother := worlds[0]
	var tuning := _tuning_of_daughter()
	var land := World.wild(NestPlan.draw_up_wild(mother.world_seed + NEXT_SEED, tuning["nest_plan"]), tuning, mother.choice)
	if land == null:
		return false  # It has been reported.
	_take_sky_from(mother, land)
	worlds.append(land)
	_want_queens()
	return true


# She has raised her first workers. The nest has a single chamber, as any that begins with one queen.
func _found() -> void:
	var mother := worlds[0]
	var tuning := _tuning_of_daughter()
	var daughter := World.from_dict(NestPlan.draw_up(mother.world_seed + NEXT_SEED, true, tuning["nest_plan"], mother.choice.has_garden()), tuning, mother.choice)
	if daughter == null:
		return  # It has been reported.
	_take_sky_from(mother, daughter)
	worlds.append(daughter)
	mother.report(SimEvent.Type.NEST_FOUNDED, SceneSim.SceneId.SURFACE, mother.surface.entrances[0].place)


func _tuning_of_daughter() -> Dictionary:
	var tuning := with_starts(_tuning)
	tuning["sim"]["default_seed"] = worlds[0].world_seed + NEXT_SEED
	return tuning


# It is the same time there, and the same sky.
func _take_sky_from(mother: World, daughter: World) -> void:
	daughter.daytime.hour = mother.daytime.hour
	daughter.daytime.days = mother.daytime.days
	daughter.seasons().snow = mother.seasons().snow
	daughter.seasons().skipped = mother.seasons().skipped
	daughter.surface.wind = mother.surface.wind
	daughter.kin_side = side_from(1)


# --- From one to the other -----------------------------------------------------------------------

# Whether the player's ant has got to the edge, and wants to go on. A young queen who is ready to found a nest finds land there that nobody has seen yet.
func _go_over(input: TickInput) -> void:
	var from := worlds[here]
	var ant := from.find_ant(from.possessed_id)
	if ant == null or not ant.is_steered or ant.scene_id != SceneSim.SceneId.SURFACE or ant.is_wingless:
		return  # A young queen without wings stays where she has thrown them off.
	var way := side_from(here)
	var gap := from.surface.size.x - ant.position.x if way > 0 else ant.position.x
	if gap > AT_EDGE or (cos(ant.bearing) if ant.altitude > 0.0 else input.move.x) * way <= 0.2:
		return
	var is_founder := ant.caste == Ant.Caste.WINGED and ant.mated >= 1.0
	if worlds.size() == 1 and not (is_founder and _discover_land()):
		return
	if worlds[1].founding != null and not is_founder:
		return  # Workers do not go where nobody lives.
	var to := worlds[1 - here]
	from.swarming().bird = null
	var share := ant.position.y / from.surface.size.y
	var place := Vector2(COMES_OUT_AT if way > 0 else to.surface.size.x - COMES_OUT_AT, share * to.surface.size.y)
	var larva := from.let_leave(ant)
	to.welcome(ant, place, larva)
	if to.founding != null:
		to.founding.queen_id = ant.id
		to.swarming().bird_in = to.swarming().bird_every
	here = 1 - here


# When the last ant of a colony is gone the player goes on in the other, if anybody lives there.
# Returns whether that is so.
func _go_where_there_is_life() -> bool:
	if not worlds[here].colony.is_dead or worlds[1 - here].colony.is_dead:
		return false
	here = 1 - here
	worlds[here].take_anybody()
	return true
