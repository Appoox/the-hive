# sim/kin.gd
# All the nests of one family (DESIGN.md §8.7, §8.12). Each is a World of its own, with its own chambers, brood and food, and all of them live on all the time. The player's ant lives in one of them.
#
# Since v0.14 all of them lie on the same land and are one colony: they use the same trails, know each other, and workers carry food and brood to and fro (Commuting). An ant that goes into another nest of
# its colony lives there from then on, and so does the player's. One is founded by a young queen that the player flies (Founding), or on foot: a worker digs a hole far from every other nest, and the player lays three of the brood
# down in it. The first nest is the host of the land, and the others are guests there, as the rivals are.
#
# Until then a young queen flew over the edge to other land. A family from that time goes on as it was: `worlds` has a second one, and whoever steers an ant over the edge on that side comes out at the edge of the other.
#
# In a nest where nobody looks a step stands for two (World.stride), so that each of those costs only half as much.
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
# Another nest of the colony that is this close to the player's ant can be seen, and so can any ant that is, in tiles.
const IN_VIEW := 17.0
# With so many of the brood in a hole that has been dug on foot workers move in at once, and with fewer after so many seconds. A hole that nobody lies in and nobody is in falls in after so long, in seconds.
const MOVES_IN_FROM := 3
const MOVES_IN_AFTER := 120.0
const FALLS_IN_AFTER := 60.0
# How often a place for a nest is looked for that a young queen founds whom nobody steers.
const MOST_TRIES := 120
# There are never more nests than this on one land, wherever they would still fit.
const MOST_NESTS := 9

# What WorldState leaves out. Whoever keeps a family finishes the tick first.
const NOT_KEPT: Array[String] = ["_to_do", "matters_in"]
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
# Whether two ticks are to be done at once (tick_twice).
var hurries := false

# The other nests of the first colony on its own land, in the order in which they have been founded. And the one of them that the player's ant lives in, or null if it lives in the first one.
var nests: Array[World] = []
var lives_with: World
var commuting := Commuting.new()

# In which nest there is something that keeps the colony from resting (matter()).
var matters_in: World

# The other colony on the land of the first one, or null if there is none in this game.
var rivals: Rivals

var _tuning := {}
# What is still to be done in the tick that has been begun, one colony after the other.
var _to_do: Array[Callable] = []
# How many nests there have been so far besides the first, how many ticks have gone by, and for how long there is nobody or hardly anybody in one that has been begun on foot, in seconds.
var _founded := 0
var _clock := 0
var _waits_for := 0.0
# Where the young queen nobody steers will have her nest.
var _chance: Rng
# Which nest the worm of this land is after now, one of the rivals' too, or null if it is the first one or none.
var _worm_is_with: World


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
static func with_starts(tuning: Dictionary, starts: Array[String] = ["small_start", "daughter_start"]) -> Dictionary:
	var own := tuning.duplicate(true)
	for start in starts:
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
	if first == null or not is_tuning_valid(tuning.get("kin", {})) or not Commuting.is_tuning_valid(tuning.get("nests", {})):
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
	if not is_tuning_valid(tuning.get("kin", {})) or not Commuting.is_tuning_valid(tuning.get("nests", {})):
		return false
	var wide := Rivals.widened(worlds[0].choice.applied_to(tuning)) if rivals != null else tuning
	for one in worlds:
		if not one.retune(_with_seed_of(one, wide if one == worlds[0] else tuning)):
			return false  # The first has refused, so the others have not been asked.
	for one in nests:
		if not one.retune(_with_seed_of(one, _tuning_of_nest(one.nest_number, worlds[0].choice.applied_to(tuning)))):
			return false
	if rivals != null and not rivals.retune(_with_seed_of(worlds[0], _for_others(worlds[0], tuning))):
		return false
	if worlds.size() > 1:
		# From before v0.14: she has her nest beyond the edge already.
		founds_in = -1.0
		worlds[0].flown = 0
	_take(tuning)
	return true


func _take(tuning: Dictionary) -> void:
	_tuning = worlds[0].choice.applied_to(tuning).duplicate(true)
	var own: Dictionary = _tuning.get("kin", {})
	for i in range(worlds.size()):
		worlds[i].kin_side = side_from(i)
	worlds[0].queens_from = int(own.get("queens_from", 0))
	commuting.retune(_tuning.get("nests", {}))
	_want_queens()


# In every nest there may be some, unless one is just looking for a place of her own.
func _want_queens() -> void:
	var wanted := int(_tuning.get("kin", {}).get("queens", 0)) if founds_in < 0.0 and nests.size() + 1 < MOST_NESTS else 0
	for one in all_here():
		one.queens_wanted = wanted


# World.retune() refuses another seed than the one it began with.
static func _with_seed_of(one: World, tuning: Dictionary) -> Dictionary:
	var own := tuning.duplicate()
	own["sim"] = (tuning.get("sim", {}) as Dictionary).duplicate()
	own["sim"]["default_seed"] = one.world_seed
	return own


# Whether nobody lives any more in any nest of the colony, wherever the player's ant was last.
func is_over() -> bool:
	return living().is_empty() and worlds.all(func(one: World) -> bool: return one.colony.is_dead or one.founding != null) and worlds[0].founding == null and nests.all(func(one: World) -> bool: return one.colony.is_dead)


# Whether any of its nests has a queen.
func has_queen() -> bool:
	return (worlds + nests).any(func(one: World) -> bool: return not one.colony.is_queen_dead or one.founding != null)


# The nest whose messenger has told the player the worst news that are not over yet, or null if there are none (Messenger).
func who_told() -> World:
	var worst: World = null
	for one: World in all_here() if here == 0 else [worlds[here]] as Array[World]:
		var told := one.messenger().told
		if told != Messenger.News.NOTHING and (worst == null or told > worst.messenger().told):
			worst = one
	return worst


# What keeps the colony from resting until spring, or NONE if all is well in every nest (Rest). The player's own is asked first. `matters_in` is where that is then.
func matter(is_resting := false) -> Rest.Matter:
	matters_in = home()
	var found := matters_in.rest().look(matters_in, is_resting)
	if found != Rest.Matter.NONE or here != 0:
		return found
	for one in living():
		if one != home():
			found = one.rest().look(one, is_resting)
			if found != Rest.Matter.NONE and found != Rest.Matter.NOT_WINTER:
				matters_in = one
				return found
	return Rest.Matter.NONE


# The nest of the colony that the worm is after now, or the first one if it is after none of them.
func with_worm() -> World:
	for one in nests:
		if one.raids().worm != null:
			return one
	return worlds[here]


# Whether this began with a young queen alone (begin_alone), and she has died before there was a colony. Then there is nothing left to go on with.
func is_lost() -> bool:
	return worlds[0].founding != null and worlds[0].find_ant(worlds[0].founding.queen_id) == null


# The one that steers the player's ant now.
func world() -> World:
	return rivals.world if is_abroad() else home()


# Whether the player's ant is in the nest of the rivals now.
func is_abroad() -> bool:
	return rivals != null and here == 0 and rivals.is_player_there(home())


# The nest that the player's ant belongs to, wherever it is.
func home() -> World:
	return lives_with if here == 0 and lives_with != null else worlds[here]


# All nests of the first colony on its land, the first one included. In some of them there may not live anybody yet.
func all_here() -> Array[World]:
	var all: Array[World] = [worlds[0]]
	all.append_array(nests)
	return all


# Those of them that somebody lives in.
func living() -> Array[World]:
	return all_here().filter(func(one: World) -> bool: return one.founding == null and not one.is_unsettled and not one.colony.is_dead)


# On which side of this one's ground the other lies.
func side_from(which: int) -> int:
	return side if which == 0 else -side


# One tick of all of them. Where the player is not, everybody lives by themselves.
func tick(input: TickInput) -> void:
	begin_tick(input)
	finish_tick()


# Two ticks at once, for when a colony goes so fast that nobody sees single steps (WorldDriver).
func tick_twice(input: TickInput) -> void:
	hurries = true
	tick(input)
	hurries = false


# The same in pieces, one for each nest: this does the first of them, and go_on() the next. So whoever shows it can spread a tick over several frames. What comes of it is the same.
#
# The nest that the player's ant lives in is the first of them, because everybody looks at that one.
func begin_tick(input: TickInput) -> void:
	finish_tick()
	introduce()
	if here == 0:
		_to_do.append(_tick_here.bind(home(), input))
	for one in all_here():
		if here != 0 or one != home():
			_to_do.append(_tick_here.bind(one, input))
	if rivals != null:
		_to_do.append(_tick_rivals.bind(input))
	for i in range(1, worlds.size()):
		_to_do.append(_tick_other_land.bind(i, input))
	_to_do.append(_end_tick.bind(input))
	go_on()


# Does the next piece, and goes on past nests that have no turn in this tick. Returns whether there is another.
func go_on() -> bool:
	while not _to_do.is_empty():
		if (_to_do.pop_front() as Callable).call():
			break
	return not _to_do.is_empty()


# How many pieces there are left to do in the tick that has been begun.
func pieces_left() -> int:
	return _to_do.size()


# Whether a tick has been begun and there is something left to do in it.
func is_in_tick() -> bool:
	return not _to_do.is_empty()


func finish_tick() -> void:
	while go_on():
		pass


# Every nest knows who of the others is outside, and where their holes are, where the player's ant is, and after which of them the worm is.
func introduce() -> void:
	var all := all_here()
	var yours := home().find_ant(home().possessed_id) if all.size() > 1 else null
	for one in all:
		one.surface.friends.clear()
		one.surface.friends_entrances.clear()
		one.commuting = commuting
		if one != home():
			one.possessed_id = -1  # Nobody there is the player's, not even the next one that is born.
		one.yours_elsewhere = yours if one != home() else null
		one.you_live_in = home() if one != home() else null
		one.worm_is_with = null
		if one != worlds[0]:
			one.share_ground(worlds[0])
		for other in all:
			if other == one:
				continue
			one.surface.friends.append(other.surface)
			if not other.surface.is_wild:
				one.surface.friends_entrances.append_array(other.nest.entrances)
			if other.raids().is_about():
				one.worm_is_with = other
	if rivals != null:
		rivals.introduce(all)


# Whether it is this one's turn, and if so how many ticks its next step stands for: two where nobody looks. Those of which half go on every other tick take turns by their `number`. If there is something that is only told once nobody
# is left out: whoever is a tick ahead then is so afterwards, too.
func _takes_turn(one: World, number: int, input: TickInput) -> bool:
	if hurries:
		one.ahead = 0
		one.stride = 2
		return true
	if one.ahead > 0 and input.tells_everybody():
		one.stride = 1
		return true
	if one.ahead > 0:
		one.ahead -= 1
		return false
	one.stride = 1 if _is_looked_at(one) or (_clock + number) % 2 == 1 else 2
	one.ahead = one.stride - 1
	return true


# How long the tick that is just being done stands for, in seconds. That is up to none of the nests: each of them may be doing two steps at once.
func _tick_takes() -> float:
	return worlds[0].seconds_in(2 if hurries else 1)


# Whether the player could see anything of this one now: the ant is in there, or it is outside and any ant or hole of it is close by.
func _is_looked_at(one: World) -> bool:
	if one == world() or one == home():
		return true
	var yours := home().find_ant(home().possessed_id)
	if yours == null or is_abroad():
		return true
	if yours.scene_id == SceneSim.SceneId.NEST:
		return not home().nest.visitors.is_empty()  # They may be among them.
	if one.surface.ants.any(func(ant: Ant) -> bool: return ant.position.distance_to(yours.position) < IN_VIEW):
		return true
	return one.nest.entrances.any(func(hole: Entrance) -> bool: return hole.place.distance_to(yours.position) < IN_VIEW)


func _told(one: World, input: TickInput) -> TickInput:
	var told := input if one == home() and not is_abroad() else TickInput.away()
	told.send_rain = input.send_rain
	told.send_season = input.send_season
	told.send_queen = input.send_queen and one == home() and int(_tuning.get("kin", {}).get("queens", 0)) > 0
	return told


# One of the nests on this land. Like the others below this returns whether it has done anything.
func _tick_here(one: World, input: TickInput) -> bool:
	if not (one == worlds[0] or one in nests) or not _takes_turn(one, one.nest_number, input):
		return false
	if one != worlds[0]:
		one.weather().follow(worlds[0].weather())  # It is the same sky.
	one.tick(_told(one, input))
	return true


# The one on other land, in a family from before v0.14.
func _tick_other_land(i: int, input: TickInput) -> bool:
	if worlds[i].founding != null and i != here:
		return false  # She has flown back. Nobody lives there.
	if not _takes_turn(worlds[i], i, input):
		return false
	worlds[i].weather().follow(worlds[0].weather())
	worlds[i].tick(_told(worlds[i], input))
	return true


func _tick_rivals(input: TickInput) -> bool:
	if not _takes_turn(rivals.world, nests.size() + 1, input):
		return false
	rivals.tick(all_here(), home(), input)
	return true


func _end_tick(input: TickInput) -> bool:
	_look_back_on_tick(input)
	return true


# What is up to none of the nests alone.
func _look_back_on_tick(input: TickInput) -> void:
	_clock += 2 if hurries else 1
	var shown := world()
	for one: World in worlds + nests + ([rivals.world] if rivals != null else [] as Array[World]):
		if one == shown:
			continue
		var is_on_this_land := here == 0 and (one == worlds[0] or not one in worlds)
		var is_ours := one == worlds[0] or one in nests
		for event in one.drain_events():
			# What happens on the ground that all of them share can be seen, too. And one is told of what an ant from another nest has come for.
			if is_on_this_land and ((event.scene_id == SceneSim.SceneId.SURFACE and (is_ours or event.type in SEEN_BY_ALL)) or (is_ours and event.type == SimEvent.Type.POSSESSED_ANT_CALLED)):
				shown.pass_on(event)
	if worlds[0].founding != null:
		return  # This is the first of them, and she has still to found it (begin_alone).
	_bury_the_fallen()
	_go_to_other_nests()
	_look_after_nests()
	if input.send_worm and here == 0 and home() != worlds[0] and _worm_is_with == null and not worlds[0].raids().is_about():
		_send_worm(home())  # Only the first nest does that by itself.
	_lead_worm()
	commuting.update(living(), _tick_takes())
	if worlds.size() > 1 and worlds[1].founding != null and worlds[1].queens_lost > 0:
		# In a family from before v0.14: she has died over there, so nobody will live there.
		worlds.remove_at(1)
		if here == 1:
			here = 0
			worlds[0].take_anybody()
	_look_after_young_queens()
	if not _go_where_there_is_life() and worlds.size() > 1:
		_go_over(input)
	_stay_somebody()


# The player is somebody as long as anybody lives here. In a colony from before v0.14 that can be one of the rivals, who has come along on a raid, or nobody since she has left (Rivals.tick).
#
# If there is no ant to go on as in this nest, such as when only a young queen is left who waits on the hill, it is one in another nest, and if there is none at all it is the queen.
func _stay_somebody() -> void:
	var one := home()
	var who := one.possessed_id
	if one.founding != null or (who == one.nest.queen.ant_id and not one.colony.is_queen_dead):
		return
	var is_this_one := func(ant: Ant) -> bool: return ant.id == who
	if who >= 0 and (one.abroad.any(is_this_one) or (one.find_ant(who) != null and not one.nest.visitors.any(is_this_one))):
		return
	one.possessed_id = -1
	one.take_anybody()
	if one.possessed_id < 0 and here == 0:
		_take_somebody()
	if home().possessed_id < 0 and not one.colony.is_queen_dead and not one.colony.is_dead:
		one.possessed_id = one.nest.queen.ant_id


# Whoever the worm of another nest has swallowed or bitten to death outside (Raids).
func _bury_the_fallen() -> void:
	for one in all_here() if not nests.is_empty() else [] as Array[World]:
		for ant: Ant in one.surface.ants.duplicate():
			if ant.health <= 0.0:
				one.kill(ant, ant.was_eaten)


# --- Another nest ---------------------------------------------------------------------------------

# Whether an ant of the player's could begin another nest where it stands: a young queen who has mated, or a worker with nothing in its jaws (Handling).
static func can_begin_nest(ant: Ant, from: World) -> bool:
	if from.commuting == null or ant.altitude > 0.0 or ant.plant_id >= 0 or ant.is_abroad or from.surface.friends.size() >= MOST_NESTS - 1:
		return false
	if from.surface.is_winter or from.is_unsettled:
		return false
	return Founding.has_room_for_nest(ant.position, from.surface)


# What the player's ants have begun, by what they have asked for in their own nest (World.wants_nest).
func _look_after_nests() -> void:
	for from in all_here():
		if from.wants_nest >= 0:
			var ant := from.find_ant(from.wants_nest)
			from.wants_nest = -1
			if ant != null and ant.scene_id == from.surface.id and can_begin_nest(ant, from):
				_begin_nest(ant, from)
	for one: World in nests.duplicate():
		if one.founding != null:
			if one.queens_lost > 0:
				# A bird has caught her, or the rivals have killed her. Nobody will live there.
				_forget(one)
				_wait_a_year()
		elif one.is_unsettled:
			_wait_for_brood(one)
		elif one.colony.is_dead and one != home():
			_forget(one)


# From now on the ant lives in a nest that it has still to dig.
func _begin_nest(ant: Ant, from: World) -> void:
	_founded += 1
	var tuning := _tuning_of_nest(_founded)
	var one := World.wild(NestPlan.draw_up_wild(worlds[0].world_seed + NEXT_SEED * _founded, tuning["nest_plan"]), tuning, worlds[0].choice, worlds[0], _founded)
	if one == null:
		return  # It has been reported.
	_take_sky(one)
	nests.append(one)
	var is_yours := ant.id == from.possessed_id
	from.leading().disband(from)
	var place := ant.position
	var bearing := ant.bearing
	from.let_leave(ant)
	one.surface.add_ant(ant)
	ant.position = place
	ant.bearing = bearing
	ant.entrance_id = 0
	if is_yours:
		one.possessed_id = ant.id
		lives_with = one
	introduce()
	if ant.caste == Ant.Caste.WINGED:
		one.founding.queen_id = ant.id
		one.founding.shed_wings(ant, one)
		one.swarming().bird = from.swarming().bird
		from.swarming().bird = null
	else:
		one.begin_on_foot(ant)
		_waits_for = 0.0


# Workers move into a hole that has been dug on foot as soon as enough of the brood lies there. And if nobody goes on with it, it falls in.
func _wait_for_brood(one: World) -> void:
	var there := one.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return larva.is_at_home()).size()
	if one == home() and one.living_ants().is_empty():
		# The player's ant has died there, all alone.
		lives_with = null
		_take_somebody()
	if there >= MOVES_IN_FROM:
		one.settle_on_foot()
		return
	_waits_for = 0.0 if one == home() and there == 0 else _waits_for + _tick_takes()
	if there > 0 and _waits_for > MOVES_IN_AFTER:
		one.settle_on_foot()
	elif there == 0 and one != home() and _waits_for > FALLS_IN_AFTER:
		var ants := one.living_ants()
		if ants.is_empty() and one.colony.larvae.is_empty():
			_forget(one)
		for ant in ants:
			# Whoever has come along and is still here goes back to where the others live.
			var others := living()
			if ant.state != Ant.State.COMMUTING and not others.is_empty():
				commuting.send_to(ant, Brawl.nearest_of(others, one.surface.entrances[0].place))


# Nobody lives there any more, or ever will. Its holes are not to be seen any longer.
func _forget(one: World) -> void:
	for entrance in one.nest.entrances:
		entrance.is_fallen_in = true
		worlds[0].surface.land.holes.erase(entrance)
	nests.erase(one)
	if lives_with == one:
		lives_with = null
		if worlds[0].possessed_id < 0 or worlds[0].find_ant(worlds[0].possessed_id) == null:
			_take_somebody()


# The player goes on as somebody in the first nest, or if nobody lives there any more in any other one.
func _take_somebody() -> void:
	for one in living():
		one.take_anybody()
		if one.possessed_id >= 0:
			lives_with = one if one != worlds[0] else null
			return


# Whoever walks down a hole of another nest of its colony lives there from now on: the player's ant with those that walk behind it, and those that are on their way there (Commuting).
func _go_to_other_nests() -> void:
	if nests.is_empty():
		return
	for from in all_here():
		if from.surface.friends_entrances.is_empty():
			continue
		for ant: Ant in from.surface.ants.duplicate():
			if not ant.is_steered and ant.bound_for == null:
				continue
			var hole := from.surface.going_in_at_friends(ant)
			if hole != null and ant.altitude <= 0.0 and ant.caste != Ant.Caste.WINGED and ant.insect_id < 0:
				_move(ant, from, _nest_with(hole), hole)


func _nest_with(hole: Entrance) -> World:
	for one in all_here():
		if hole in one.nest.entrances:
			return one
	return null


func _move(ant: Ant, from: World, to: World, hole: Entrance) -> void:
	var is_yours := ant.id == from.possessed_id
	if is_yours:
		for other: Ant in from.leading().row.duplicate():
			# Those who walk behind it come too, each by itself.
			if other.scene_id == from.surface.id and other.position.distance_to(ant.position) < Leading.TOGETHER_OUTSIDE:
				other.bound_for = to
				other.commutes_for = 0.0
				other.fetches = Commuting.Cargo.NOTHING
				from.leading().leave_row(other)
				other.state = Ant.State.COMMUTING
		from.leading().disband(from)
	if from.surface.litter != null and from.surface.litter.is_dragging(ant):
		from.surface.litter.let_go(ant)
	var larva := from.let_leave(ant)
	to.take_in(ant, hole, larva, is_yours)
	if is_yours:
		lives_with = to if to != worlds[0] else null
	commuting.settle_in(ant, to)


# --- Young queens ----------------------------------------------------------------------------------

# One that nobody steers has flown off by herself. After a while there is a nest of hers somewhere on this land, if there is room for one.
func _look_after_young_queens() -> void:
	if founds_in < 0.0:
		if all_here().any(func(one: World) -> bool: return one.flown > 0):
			founds_in = float(_tuning["kin"]["founding_time"])
	else:
		founds_in -= _tick_takes()
		if founds_in <= 0.0:
			founds_in = -1.0
			for one in all_here():
				if one.flown > 0:
					one.flown -= 1
					break
			_found()
			_wait_a_year()
	for one in all_here():
		if one.founding == null and one.queens_lost > one.queens_lost_noted:
			# She has died while she was still one of theirs.
			one.queens_lost_noted = one.queens_lost
			_wait_a_year()
	_want_queens()


# The next young queen that is raised without the player's help flies in another year.
func _wait_a_year() -> void:
	var mother := worlds[0]
	var seasons := mother.seasons()
	mother.queens_from_day = mother.daytime.days + mother.daytime.hour + ((4.0 - seasons.year) * seasons.days if seasons.is_on else 4.0)


# She has raised her first workers alone, and they open the nest now. It has a single chamber, as any that begins with one queen.
func _found() -> void:
	var mother := worlds[0]
	var place := _place_for_nest()
	if place == Vector2.INF:
		return  # There is no room for another one. She has not lived.
	_founded += 1
	var tuning := _tuning_of_nest(_founded)
	var one := World.from_dict(NestPlan.draw_up(mother.world_seed + NEXT_SEED * _founded, true, tuning["nest_plan"], mother.choice.has_garden()), tuning, mother.choice, mother, place, 0, _founded)
	if one == null:
		return  # It has been reported.
	_take_sky(one)
	nests.append(one)
	introduce()
	mother.report(SimEvent.Type.NEST_FOUNDED, SceneSim.SceneId.SURFACE, place)


# Anywhere on this land where there is room, or Vector2.INF. Nobody is to see it.
func _place_for_nest() -> Vector2:
	var surface := worlds[0].surface
	if nests.size() + 1 >= MOST_NESTS:
		return Vector2.INF
	if _chance == null:
		_chance = Rng.new(worlds[0].world_seed + NEXT_SEED)
	var yours := home().find_ant(home().possessed_id)
	for i in range(MOST_TRIES):
		var place := Vector2(_chance.next_float() * surface.size.x, _chance.next_float() * surface.size.y)
		if Founding.has_room_for_nest(place, surface) and (yours == null or yours.scene_id != surface.id or yours.position.distance_to(place) > IN_VIEW):
			return place
	return Vector2.INF


# The numbers for another nest: those of one that begins with a single queen. Thief ants only come to the first.
func _tuning_of_nest(number: int, whole := _tuning) -> Dictionary:
	var tuning := with_starts(whole, ["small_start", Rivals.SETTLERS_START])
	if rivals != null:
		tuning = Rivals.widened(tuning)
	tuning.erase("thieves")
	tuning["sim"] = (tuning["sim"] as Dictionary).duplicate()
	tuning["sim"]["default_seed"] = worlds[0].world_seed + NEXT_SEED * number
	return tuning


func _take_sky(one: World) -> void:
	one.daytime.hour = worlds[0].daytime.hour
	one.daytime.days = worlds[0].daytime.days
	one.seasons().snow = worlds[0].seasons().snow
	one.seasons().skipped = worlds[0].seasons().skipped
	one.weather().follow(worlds[0].weather())
	one.raids().comes = false


# --- The worm ----------------------------------------------------------------------------------------

# One worm lives on this land. Whenever it is due it comes out of the ground somewhere on the edge, and goes to the nest that it smells most from there, one of the rivals' too.
func _lead_worm() -> void:
	var raids := worlds[0].raids()
	var all := living()
	if rivals != null:
		all.append(rivals.world)
	raids.asks_where = all.size() > 1 or worlds[0].colony.is_dead
	if raids.is_elsewhere:
		if _worm_is_with == null and rivals != null:
			_worm_is_with = rivals.world  # In a game from before v0.14 there was nobody else.
		if _worm_is_with == null or not _worm_is_with.raids().is_about():
			if _worm_is_with != null:
				_worm_is_with.raids().give_back(raids)
			_worm_is_with = null
			raids.is_elsewhere = false
	elif raids.is_to_be_sent() and not all.is_empty():
		_send_worm(null, all)


# It comes out of the ground anywhere on the edge, and goes to this nest, or to the one of `all` that it smells most from there.
func _send_worm(goal: World, all: Array[World] = []) -> void:
	if _chance == null:
		_chance = Rng.new(worlds[0].world_seed + NEXT_SEED)
	var place := Raids.somewhere_on_edge(worlds[0].surface.size, _chance)
	if goal == null:
		goal = smells_most(all, place)
	goal.take_worm(worlds[0].raids(), place)
	_worm_is_with = goal if goal != worlds[0] else null


# Which of these nests a worm smells most from there.
func smells_most(all: Array[World], place: Vector2) -> World:
	var best := all[0]
	for one in all:
		if _smell_of(one, place) > _smell_of(best, place):
			best = one
	return best


# How much a worm smells of a nest from there. That goes by how many ants there are and how long their trails are, and by how far away it is.
func _smell_of(one: World, place: Vector2) -> float:
	if one.colony.is_dead:
		return 0.0
	var trails := one.surface.forage_scent.total() * (rivals.trails_smell if rivals != null else 0.0) / (1.0 if one.is_guest and not one.is_kin else maxf(living().size(), 1.0))
	return (one.living_ants().size() + trails) / maxf(place.distance_squared_to(one.surface.nearest_entrance(place).place), 1.0)


# --- Other land (families from before v0.14) ----------------------------------------------------------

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


# When the last ant of a nest is gone the player goes on in another one, if anybody lives there.
# Returns whether that is so.
func _go_where_there_is_life() -> bool:
	if not home().colony.is_dead:
		return false
	for one: World in (living() if here == 0 else [] as Array[World]) + worlds + (nests if here == 1 else [] as Array[World]):
		if one.colony.is_dead or one.founding != null or one.is_unsettled or one.living_ants().is_empty():
			continue
		here = 1 if worlds.size() > 1 and one == worlds[1] else 0
		lives_with = one if one in nests else null
		one.take_anybody()
		return true
	return false
