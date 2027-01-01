# sim/colony.gd
# The colony as a whole (DESIGN.md §8): its food store, who eats from it, the
# brood, and the queen's laying.
#
# The ants themselves are not here but wherever they are, in the nest or outside.
# World knows them all and passes them in.
class_name Colony
extends RefCounted

# The keys this class reads from the "colony" section of data/tuning.json: those
# that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["starting_ants", "egg_interval", "intake_time", "intake_trusted", "food_per_larva",
	"larva_maturation_time", "larva_starve_time", "food_upkeep_per_ant", "ant_starve_time_min", "ant_starve_time_max",
	"alert_alarm", "alert_time"]
const ZERO_OR_MORE: Array[String] = ["starting_larvae", "starting_food", "soldier_ratio_default", "soldier_ratio_most", "soldiers_per_worker_most", "soldiers_help_below", "gardener_ratio", "food_per_crumb",
	"crumbs_per_dead_ant", "remains_last", "egg_share", "pupa_share", "fed_lasts", "life_min", "life_max"]
const WHOLE: Array[String] = ["starting_ants", "starting_larvae", "crumbs_per_dead_ant"]


# A larva that becomes a queen eats so many times as much.
const ROYAL_EATS := 3.0
# A larva that is not to pupate yet stays so many seconds before that.
const LAST_MOMENT := 0.5
# Where eggs cost meat, the queen lays as fast as she can when the ants are no hungrier than the first of
# these on average, and not at all from the second on. And there has to be food at home for all of
# them for so long, in seconds.
const WELL_FED_AT := 0.22
const HUNGRY_AT := 0.32
const LASTS_FOR := 120.0
# An egg gets to be this large, as a share of a grown larva.
const EGG_GROWS := 0.08
# Up to this share of the most soldiers that there can be for each worker nothing keeps larvae from becoming soldiers. From there on they get fewer and fewer.
const FREE_UP_TO := 0.5
# How large the tiny ones are, as a share of the others.
const GARDENERS_ARE := 0.6

# What the brood goes through (DESIGN.md §8.2). Only a larva eats.
enum Stage { EGG, LARVA, PUPA }


# One larva, or the egg that it was, or the pupa that it becomes. It lies where somebody has put
# it, and does nothing but eat and grow.
class Larva:
	var id: int
	# Where it lies, in tiles, and in which scene. While an ant has it in its jaws it goes
	# along with that ant (Brood).
	var place := Vector2.ZERO
	var scene_id := SceneSim.SceneId.NEST
	# Which of the beds in the nursery it lies in (Brood.bed_place), or -1 for none.
	var bed := -1
	# The ant that has it, or that is on its way to fetch it: its id, or -1 for nobody.
	var carrier_id := -1
	var is_carried := false
	# Seconds it has grown: an ant at larva_maturation_time.
	var growth := 0.0
	# Seconds it has gone without food: dead at larva_starve_time.
	var hunger := 0.0
	# For how long it has been under water, in seconds (Brood), and in the frost (Frost).
	var under_water := 0.0
	var frozen_for := 0.0
	# Whether ants hold it up in the water (Swimming).
	var afloat := false
	# For how much longer nobody carries it back that the player has laid down away from the nursery, in seconds (Brood).
	var yours_for := 0.0
	# For how much longer nobody tries again to get to it, because loose dirt is in the way, in seconds (Brood).
	var shut_off_for := 0.0
	# How much longer what a nurse has given it lasts, in seconds, and the nurse that is on her way
	# to it: her id, or -1 (Nursing).
	var fed_for := 0.0
	var nurse_id := -1
	# How much longer it can grow on the meat that it has been given, in seconds (Foods). On anything
	# else it only stays alive.
	var grows_for := 0.0
	# How much faster it grows where it lies because that is warm, as a share (Roof).
	var warmth := 0.0
	# Whether it becomes a queen. Then it eats more, unless the player has raised it.
	var is_royal := false
	# How many whole pieces of meat the player has given it, and for how much longer it does not pupate yet, so that there is time to fetch the next, in seconds
	# (Rearing).
	var pieces := 0
	var digests := 0.0
	# For how long it has gone hungry in all, in seconds, if a young queen raises it (Founding).
	var went_without := 0.0
	# Whether it is one of those that she raises on what her own body gives, and not on what comes into the nest.
	var is_first := false

	func _init(larva_id: int) -> void:
		id = larva_id

	# Whether it lies in the nest, where it can be fed and can turn into an ant.
	func is_at_home() -> bool:
		return scene_id == SceneSim.SceneId.NEST and not is_carried


# The food in the granary. It arrives in crumbs and is one pool from then on.
var food := 0.0
# How much of what is brought home there really is, as a share: 1, but for a rival colony, which is as strong as chance has it (Rivals).
var yields := 1.0
# The meat in the larders, measured as `food` is: a piece is as much as a crumb. And how much of it a
# larva needs until it is grown (Foods). Where that is 0 it grows on crumbs.
var meat := 0.0
var meat_per_larva := 0.0
# How many pieces there are to be had in the garden, which are as good as meat (Garden), and whether everybody lives on that alone, as leaf-cutters do. World says so.
var bits := 0
var lives_on_fungus := false
# The food that has been coming in lately, per second: an average over about the
# last intake_time seconds, in which what came in longer ago counts for less.
var intake := 0.0
# The brood, oldest first.
var larvae: Array[Larva] = []
# How near the queen is to laying the next larva, from 0 to 1.
var next_larva := 0.0
# How many crumbs the queen has been brought that she has not laid for yet (feed_queen).
var gifts := 0
# The share of new ants that become soldiers as long as all is quiet, and the most it can
# rise to when there has been a lot of alarm (soldier_share).
var soldier_ratio := 0.0
# How much food there is on an ant that has died, in crumbs, and how long what is left of the dead
# lies there before it has withered, in seconds (Remains).
var crumbs_per_dead_ant := 0
var remains_last := 0.0
var soldier_ratio_most := 0.0
# How much alarm there has been lately. It is forgotten little by little.
var alert := 0.0
# How many soldiers there are for each worker, and with how many of them no larva becomes a soldier any more. 0 for no such limit.
var soldiers_per_worker := 0.0
var soldiers_per_worker_most := 0.0
# How many workers there are, how many tiny ones who stay in the garden (Garden), and what share of both those are to be.
var workers := 0
var gardeners := 0
var gardener_ratio := 0.0
# Whether soldiers do the work of workers now, because there are fewer than so many of those for each soldier (count).
var do_soldiers_help := false
var soldiers_help_below := 0.0
# Set once no ant is left, and for good (DESIGN.md §8.5). Without its queen a colony lives on
# until then, but there will be no more larvae.
var is_dead := false
var is_queen_dead := false
# Whether ants live on their fat, as long as they have any (Fat). And how fast the brood gets on now, as a share of the usual (Seasons).
var lives_on_fat := false
var brood_pace := 1.0

var _egg_interval: float
var _intake_time: float
var _intake_trusted: float
var _food_per_larva: float
var _larva_maturation_time: float
var _larva_starve_time: float
var _food_upkeep_per_ant: float
var _ant_starve_time_min: float
var _ant_starve_time_max: float
var _food_per_crumb: float
# The shares of its time that the brood is an egg and a pupa, how long what a larva has been fed
# lasts it, and how long ants live, the shortest and the longest, both in seconds. Where one of the
# last three is 0 larvae feed themselves, and ants do not die of age.
var _egg_share := 0.0
var _pupa_share := 0.0
var _fed_lasts := 0.0
var _life_min := 0.0
var _life_max := 0.0
var _alert_alarm: float
var _alert_time: float
var _next_larva_id := 0


# Builds a colony from the "colony" tuning section, with its first brood and food
# but no ants yet: World places those. Returns null after push_error if anything
# is missing or out of range.
static func from_dict(colony_tuning: Dictionary) -> Colony:
	if not is_tuning_valid(colony_tuning):
		return null
	var colony := Colony.new()
	colony.retune(colony_tuning)
	colony.food = float(colony_tuning["starting_food"])
	for i in range(int(colony_tuning["starting_larvae"])):
		colony._add_larva()
	return colony


# Whether from_dict() would take these values. Reports what is wrong with them.
static func is_tuning_valid(colony_tuning: Dictionary) -> bool:
	if not TuningCheck.passes("Colony", colony_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE):
		return false
	if float(colony_tuning["ant_starve_time_max"]) < float(colony_tuning["ant_starve_time_min"]):
		push_error("Colony: ant_starve_time_max must not be below ant_starve_time_min.")
		return false
	if float(colony_tuning["egg_share"]) + float(colony_tuning["pupa_share"]) > 0.9:
		push_error("Colony: egg_share and pupa_share must leave some time for the larva.")
		return false
	if float(colony_tuning["intake_trusted"]) > 1.0:
		push_error("Colony: intake_trusted must be at most 1, got %s." % float(colony_tuning["intake_trusted"]))
		return false
	for key: String in ["soldier_ratio_default", "soldier_ratio_most"]:
		if float(colony_tuning[key]) > 1.0:
			push_error("Colony: %s must be at most 1, got %s." % [key, float(colony_tuning[key])])
			return false
	return true


# Takes new values between ticks (World.retune). What the colony started with
# stays as it was, and so does what each living ant can go without food. Refuses,
# after push_error and changing nothing, values that from_dict() would refuse.
# Returns whether the values were taken.
func retune(colony_tuning: Dictionary) -> bool:
	if not is_tuning_valid(colony_tuning):
		return false
	_egg_interval = float(colony_tuning["egg_interval"])
	_intake_time = float(colony_tuning["intake_time"])
	_intake_trusted = float(colony_tuning["intake_trusted"])
	_food_per_larva = float(colony_tuning["food_per_larva"])
	_larva_maturation_time = float(colony_tuning["larva_maturation_time"])
	_larva_starve_time = float(colony_tuning["larva_starve_time"])
	_food_upkeep_per_ant = float(colony_tuning["food_upkeep_per_ant"])
	_ant_starve_time_min = float(colony_tuning["ant_starve_time_min"])
	_ant_starve_time_max = float(colony_tuning["ant_starve_time_max"])
	_food_per_crumb = float(colony_tuning["food_per_crumb"])
	crumbs_per_dead_ant = int(colony_tuning["crumbs_per_dead_ant"])
	remains_last = float(colony_tuning["remains_last"])
	_egg_share = float(colony_tuning["egg_share"])
	_pupa_share = float(colony_tuning["pupa_share"])
	_fed_lasts = float(colony_tuning["fed_lasts"])
	_life_min = float(colony_tuning["life_min"])
	_life_max = float(colony_tuning["life_max"])
	soldier_ratio = float(colony_tuning["soldier_ratio_default"])
	soldier_ratio_most = float(colony_tuning["soldier_ratio_most"])
	soldiers_per_worker_most = float(colony_tuning["soldiers_per_worker_most"])
	soldiers_help_below = float(colony_tuning["soldiers_help_below"])
	gardener_ratio = minf(float(colony_tuning["gardener_ratio"]), 1.0)
	_alert_alarm = float(colony_tuning["alert_alarm"])
	_alert_time = float(colony_tuning["alert_time"])
	return true


# A new ant of this caste, its reserve full. How long that lasts it is its own for
# life, drawn from `rng`: in a shortage the leanest ants die first, and the colony
# shrinks to what its food supports. If all lasted equally long they would all die
# at once.
func new_ant(ant_id: int, caste: Ant.Caste, rng: Rng) -> Ant:
	var ant := Ant.new(ant_id)
	ant.caste = caste
	if caste == Ant.Caste.GARDENER:
		ant.build = GARDENERS_ARE
	ant.full_reserve = rng.float_between(_ant_starve_time_min, _ant_starve_time_max)
	ant.reserve = ant.full_reserve
	if _life_max > 0.0:
		ant.life = rng.float_between(minf(_life_min, _life_max), _life_max)
	return ant


# The caste of the next ant, by chance, at the ratio as it is now (DESIGN.md §7.2).
func next_caste(rng: Rng) -> Ant.Caste:
	if rng.next_float() < soldier_share():
		return Ant.Caste.SOLDIER
	# Of tiny ones there are always about as many as there should be.
	return Ant.Caste.GARDENER if gardeners < floori((workers + gardeners + 1) * gardener_ratio) else Ant.Caste.WORKER


# The share of new ants that become soldiers now. Nobody sets it: the more alarm there has
# been lately, the larger it is, false alarms included. Real colonies raise more soldiers,
# too, once they have noticed enemies nearby.
#
# But the more soldiers there are already the fewer larvae become one, and with half as many of them as workers none does. In real big-headed ants grown soldiers
# give off something that keeps larvae from that. Until v0.13 there was no such limit, and after many alarms a colony could end up with hardly anybody who
# brought in food.
func soldier_share() -> float:
	var share := lerpf(soldier_ratio, maxf(soldier_ratio_most, soldier_ratio), alert / (alert + _alert_alarm))
	if soldiers_per_worker_most <= 0.0:
		return share
	return share * clampf((1.0 - soldiers_per_worker / soldiers_per_worker_most) / (1.0 - FREE_UP_TO), 0.0, 1.0)


# Counts who is there. If there are fewer workers than soldiers, those go out for food as well and look after the brood, until there are enough workers again: so do
# real ones, within an hour. World does this once a second.
func count_castes(ants: Array[Ant]) -> void:
	var soldiers := 0
	workers = 0
	gardeners = 0
	for ant in ants:
		if ant.caste == Ant.Caste.WORKER:
			workers += 1
		elif ant.caste == Ant.Caste.SOLDIER:
			soldiers += 1
		elif ant.caste == Ant.Caste.GARDENER:
			gardeners += 1
	soldiers_per_worker = soldiers / maxf(workers + gardeners, 1.0)
	# One more than that before they stop, so that it does not change to and fro.
	do_soldiers_help = workers + gardeners < soldiers * soldiers_help_below + (1.0 if do_soldiers_help else 0.0)
	for ant in ants:
		if ant.caste != Ant.Caste.SOLDIER:
			continue
		ant.helps_out = do_soldiers_help
		if not do_soldiers_help and ant.state == Ant.State.FORAGING and not ant.is_steered:
			ant.state = Ant.State.RETURNING if ant.scene_id == SceneSim.SceneId.SURFACE else Ant.State.IDLE


# So much alarm has been laid (Alarm).
func hear_alarm(amount: float) -> void:
	alert += amount


# The queen has been killed. Nobody will take her place. In a few kinds of ant that can happen,
# but in most a new queen flies off to mate and does not come back (DESIGN.md §15.5).
func lose_queen() -> void:
	is_queen_dead = true
	gifts = 0


# How much food an ant uses up in a second, and how much there is in a crumb.
func upkeep() -> float:
	return _food_upkeep_per_ant


func food_per_crumb() -> float:
	return _food_per_crumb


# How many eggs the queen is due to lay, where she only lays by what she is fed (Eating): it adds up
# as the time to the next one does in lay(), but no further than what one crumb is good for. What she
# eats for an egg is part of what an ant costs.
func reckon_eggs(dt: float, ant_count: int, eggs_per_crumb: int) -> void:
	intake *= exp(-dt / _intake_time)
	alert *= exp(-dt / _alert_time)
	var left_over := intake * _intake_trusted - (ant_count + larvae.size()) * _food_upkeep_per_ant
	var cost := _food_per_larva + _food_per_crumb / eggs_per_crumb
	next_larva = minf(next_larva + clampf(left_over / cost, 0.0, 1.0 / _egg_interval) * dt, eggs_per_crumb)


# The same where eggs are laid for meat, and that is what an ant costs (Foods). Then she lays as fast as
# she can while the ants are well fed, and not at all once they go hungry. `in_reach` is all the other
# food at home, in the stores and in their crops. What comes in need not be reckoned up for that: if it
# is too little for so many ants, they get hungrier.
#
# `pace` is how fast she lays now, as a share of the usual: in winter not at all (Seasons).
func reckon_eggs_by_hunger(dt: float, ants: Array[Ant], in_reach: float, eggs_per_piece: int, pace := 1.0) -> void:
	intake *= exp(-dt / _intake_time)
	alert *= exp(-dt / _alert_time)
	var hunger := 0.0
	for ant in ants:
		hunger += ant.hunger()
	hunger /= maxi(ants.size(), 1)
	var share := clampf(inverse_lerp(HUNGRY_AT, WELL_FED_AT, hunger), 0.0, 1.0)
	if in_reach < ants.size() * _food_upkeep_per_ant * LASTS_FOR:
		share = 0.0
	next_larva = minf(next_larva + share / _egg_interval * dt * pace, eggs_per_piece)


func store_crumb() -> void:
	food += _food_per_crumb * yields
	count_intake(_food_per_crumb * yields)


# So much food has come in, whether into a store or in the crop of an ant.
func count_intake(amount: float) -> void:
	intake += amount / _intake_time


# How many pieces of meat there are, the last of them perhaps only in part.
func pieces_stored() -> int:
	return crumbs_in(meat)


func has_piece() -> bool:
	return is_a_crumb(meat) or bits > 0


# Whether there is a whole crumb in the store.
func has_crumb() -> bool:
	return is_a_crumb(food)


# Whether so much food is a whole crumb.
func is_a_crumb(amount: float) -> bool:
	return _food_per_crumb > 0.0 and amount >= _food_per_crumb


# Takes a crumb out of a store again, if there is a whole one in there. Returns what it is of.
func take_crumb(store: NestSim.Store) -> Crumb.Kind:
	if not is_a_crumb(store.food):
		return Crumb.Kind.GRASS_SEED
	store.tidy(crumbs_in(store.food))
	store.food -= _food_per_crumb
	food -= _food_per_crumb
	return store.take()


# The worm eats this many crumbs of a store, or as many as there are.
func lose_crumbs(count: float, store: NestSim.Store) -> void:
	var lost := minf(count * _food_per_crumb, store.food)
	store.food -= lost
	food = maxf(food - lost, 0.0)


# Gives the queen a crumb, straight from the jaws. She lays for it at once, whatever comes
# in and whatever is in the store. It is the player who does that (DESIGN.md §8.3).
func feed_queen() -> void:
	gifts += 1


# How many crumbs the store amounts to, the last of them perhaps only in part: once
# there, food is one pool and not eaten by the crumb. For showing it (game/).
func crumbs_stored() -> int:
	return crumbs_in(food)


func crumbs_in(amount: float) -> int:
	return ceili(amount / _food_per_crumb) if _food_per_crumb > 0.0 else 0


# What it is now: an egg, a larva or a pupa.
func stage_of(larva: Larva) -> Stage:
	var share := growth_share(larva)
	if share < _egg_share:
		return Stage.EGG
	return Stage.PUPA if share >= 1.0 - _pupa_share else Stage.LARVA


# How large it is, from 0 when it is laid to 1 when it is a grown larva. An egg hardly grows, and
# a pupa not at all.
func size_share(larva: Larva) -> float:
	var share := growth_share(larva)
	if share < _egg_share:
		return EGG_GROWS * share / _egg_share
	return lerpf(EGG_GROWS if _egg_share > 0.0 else 0.0, 1.0, minf((share - _egg_share) / maxf(1.0 - _egg_share - _pupa_share, 0.01), 1.0))


# How far through the last stage a pupa is, from 0 to 1.
func pupa_share(larva: Larva) -> float:
	return clampf((growth_share(larva) - 1.0 + _pupa_share) / _pupa_share, 0.0, 1.0) if _pupa_share > 0.0 else 0.0


# Whether larvae have to be fed by somebody (Nursing), or get at the stores by themselves.
func needs_nurses() -> bool:
	return _fed_lasts > 0.0


# Whether a larva could do with something to eat: whether what it has got is down to this share.
func is_due(larva: Larva, share: float) -> bool:
	if not needs_nurses() or not larva.is_at_home() or stage_of(larva) != Stage.LARVA:
		return false
	return larva.fed_for <= _fed_lasts * share or (not larva.is_first and has_piece() and lacks_meat(larva, share))


# Whether a larva has room for something to eat that is no meat.
func could_eat(larva: Larva) -> bool:
	return needs_nurses() and larva.is_at_home() and stage_of(larva) == Stage.LARVA and larva.fed_for <= _fed_lasts * 0.95


# Whether a larva could do with some meat, in the same way.
func lacks_meat(larva: Larva, share: float) -> bool:
	return meat_per_larva > 0.0 and larva.grows_for <= _fed_lasts * share


# Gives a crumb to these larvae, as much to each as it can take. Returns what is left of it.
func feed_crumb(eaters: Array[Larva]) -> float:
	return feed_brood(eaters, _food_per_crumb)


# The same with any amount of food.
func feed_brood(eaters: Array[Larva], amount: float) -> float:
	var left := amount
	for larva in eaters:
		var bite := minf((_fed_lasts - larva.fed_for) * _ration(larva), left)
		larva.fed_for += bite / _ration(larva)
		left -= bite
	return left


# The same with meat: on that they grow.
func feed_meat(eaters: Array[Larva], amount: float) -> float:
	var left := amount
	for larva in eaters:
		var ration := _meat_ration(larva)
		var bite := minf((_fed_lasts - larva.grows_for) * ration, left)
		larva.grows_for += bite / ration
		larva.fed_for = maxf(larva.fed_for, larva.grows_for)
		left -= bite
	return left


# How much meat a larva eats in a second.
func _meat_ration(larva: Larva) -> float:
	return _eats(larva) * meat_per_larva * _food_per_crumb / (_larva_maturation_time * maxf(1.0 - _egg_share - _pupa_share, 0.05))


# How many times as much as others it eats. One that the player has raised to be a queen has had that already.
func _eats(larva: Larva) -> float:
	return ROYAL_EATS if larva != null and larva.is_royal and larva.pieces == 0 else 1.0


# It has got all that it can eat now, of meat.
func fill_up(larva: Larva) -> void:
	larva.fed_for = _fed_lasts
	larva.grows_for = _fed_lasts


# How much food fills a larva that has nothing left.
func meal_of(larva: Larva) -> float:
	return _fed_lasts * _ration(larva)


# How much a larva eats in a second.
func _ration(larva: Larva = null) -> float:
	return _eats(larva) * _food_per_larva / (_larva_maturation_time * maxf(1.0 - _egg_share - _pupa_share, 0.05))


# One tick in the life of a larva that a young queen raises on what her own body gives (Founding). It is an egg, a larva and a pupa for so many seconds
# each, and only grows while a meal keeps it going. Without one it is dead after `starves_in` seconds. Returns whether it is an ant now.
func grow_by_hand(larva: Larva, dt: float, as_egg: float, as_larva: float, meal_keeps: float, starves_in: float, as_pupa: float) -> bool:
	var stage := stage_of(larva)
	if stage == Stage.EGG:
		larva.growth += _egg_share * _larva_maturation_time / as_egg * dt
	elif stage == Stage.PUPA:
		larva.growth += _pupa_share * _larva_maturation_time / as_pupa * dt
	elif larva.fed_for > 0.0:
		larva.fed_for = maxf(larva.fed_for - _fed_lasts / meal_keeps * dt, 0.0)
		larva.growth += (1.0 - _egg_share - _pupa_share) * _larva_maturation_time / as_larva * dt
		larva.hunger = 0.0
	else:
		larva.hunger += _larva_starve_time / starves_in * dt
		larva.went_without += dt
	return larva.growth >= _larva_maturation_time


# How many more of such meals it needs until it is a pupa, when a larva that a young queen raises takes `as_larva` seconds for that (grow_by_hand).
func meals_to_come(larva: Larva, as_larva: float, meal_keeps: float) -> int:
	var stage_from := _egg_share * _larva_maturation_time
	var grown := clampf((larva.growth - stage_from) / ((1.0 - _egg_share - _pupa_share) * _larva_maturation_time), 0.0, 1.0)
	return ceili(maxf((1.0 - grown) * as_larva / meal_keeps - larva.fed_for / _fed_lasts, 0.0) - 0.05)


# And how many seconds it takes until it is an ant, if it never goes hungry.
func seconds_to_come(larva: Larva, as_egg: float, as_larva: float, as_pupa: float) -> float:
	var grown := growth_share(larva)
	var pupa_from := 1.0 - _pupa_share
	return clampf(1.0 - grown / maxf(_egg_share, 1e-6), 0.0, 1.0) * as_egg + clampf((pupa_from - grown) / maxf(pupa_from - _egg_share, 1e-6), 0.0, 1.0) * as_larva \
		+ clampf((1.0 - grown) / maxf(_pupa_share, 1e-6), 0.0, 1.0) * as_pupa


# It has got so far already, from 0 to 1.
func give_growth(larva: Larva, share: float) -> void:
	larva.growth = share * _larva_maturation_time


# A whole meal, on top of what is left of the last one, so that nothing of it is lost.
func give_first_meal(larva: Larva) -> void:
	larva.fed_for += _fed_lasts


# How far a larva has grown, from 0 when it is laid to 1 when it becomes an ant.
func growth_share(larva: Larva) -> float:
	return clampf(larva.growth / _larva_maturation_time, 0.0, 1.0)


# How hungry a larva is, from 0 when it has eaten its fill to 1 when it starves.
func hunger_share(larva: Larva) -> float:
	return clampf(larva.hunger / _larva_starve_time, 0.0, 1.0)


# The queen's laying (DESIGN.md §8.3). What comes in beyond what the ants eat is
# what there is to raise larvae on, so that is how fast she lays, up to one larva
# every egg_interval seconds. If the store then holds less than one larva needs, she
# waits until it holds enough, and lays at once.
#
# She goes by what comes in and not by what is in the store. A full store says
# nothing about how many ants the colony can feed for good: it would go on growing
# on what it has stored, and starve once that is gone.
#
# Nor does she count on all that comes in, only on intake_trusted of it. Food comes in
# bursts, a lot while a source lasts and then little until the next is found. Counting
# on the bursts she would raise more ants than the lean times feed. What she does not
# count on goes into the store, and that is what the lean times are lived on.
#
# And if there is no room for another ant in the nest she waits until there is. She also
# waits while she is busy or running away (Queen.can_lay): then she is not `ready` either.
#
# For a crumb that she has been brought she lays right away, unless there is no room.
# Returns the larva that she has laid, or null.
func lay(dt: float, ant_count: int, is_ready := true) -> Larva:
	intake *= exp(-dt / _intake_time)
	alert *= exp(-dt / _alert_time)
	if is_queen_dead:
		return null
	# Each larva counts as the ant it will be. Without that the queen would only
	# notice them once they have grown up, and by then have laid too many.
	var left_over := intake * _intake_trusted - (ant_count + larvae.size()) * _food_upkeep_per_ant
	next_larva += clampf(left_over / _food_per_larva, 0.0, 1.0 / _egg_interval) * dt
	if gifts > 0 and is_ready:
		gifts -= 1
		return _add_larva()
	if next_larva >= 1.0 and food >= _food_per_larva and is_ready:
		next_larva = 0.0
		return _add_larva()
	return null


# One tick of eating. Every ant lives on its reserve and refills it from the
# store, wherever it is, outside too. If only the ants at home ate, the soldiers,
# who are always there, would get to every crumb first, and in a shortage the
# workers would starve and leave a colony of soldiers. The larvae get what the
# ants leave.
#
# That is how it goes where nobody says how ants eat. Otherwise each has to come by its food itself
# (`by_mouth`, Eating), and here they only get hungrier.
#
# `at_home` and `outside` are how fast ants get hungry there, as shares of the usual (Seasons).
func feed(ants: Array[Ant], dt: float, by_mouth := false, at_home := 1.0, outside := 1.0) -> void:
	for ant in ants:
		var needs := dt * (outside if ant.scene_id == SceneSim.SceneId.SURFACE else at_home)
		if ant.fat > 0.0 and lives_on_fat:
			var of_fat := minf(needs, ant.fat / _food_upkeep_per_ant)
			ant.fat -= of_fat * _food_upkeep_per_ant
			needs -= of_fat
		ant.reserve -= needs
	if not by_mouth:
		_feed_ants(ants)
	_feed_larvae(dt)


# Makes the brood that a colony starts with grow up one after the other instead of all at
# once.
func spread_ages() -> void:
	for i in range(larvae.size()):
		larvae[i].growth = _larva_maturation_time * (larvae.size() - i) / (larvae.size() + 1.0)
		larvae[i].fed_for = _fed_lasts
		larvae[i].grows_for = _fed_lasts


# Takes the larvae that are ready to be ants out of the brood, and returns them. One that
# is being carried has to be put down first.
func take_grown() -> Array[Larva]:
	var grown: Array[Larva] = []
	for larva in larvae:
		if larva.growth >= _larva_maturation_time and larva.is_at_home() and not larva.is_first:
			grown.append(larva)
	for larva in grown:
		larvae.erase(larva)
	return grown


# Takes the larvae that have starved out of the brood, and returns them: those of the first brood of a queen who has founded this nest, or all others.
func take_starved(of_first := false) -> Array[Larva]:
	var starved: Array[Larva] = []
	for larva in larvae:
		if larva.hunger >= _larva_starve_time and larva.is_first == of_first:
			starved.append(larva)
	for larva in starved:
		larvae.erase(larva)
	return starved


# Fills every ant's reserve if there is food enough. If not, all of it is shared
# out evenly, and an ant that needs less than an even share leaves the rest to the
# others.
func _feed_ants(ants: Array[Ant]) -> void:
	var hungry := ants
	while food > 0.0 and not hungry.is_empty():
		var share := food / hungry.size()
		var still_hungry: Array[Ant] = []
		for ant in hungry:
			var need := (ant.full_reserve - ant.reserve) * _food_upkeep_per_ant
			if need <= share:
				ant.reserve = ant.full_reserve
				food -= need
			else:
				ant.reserve += share / _food_upkeep_per_ant
				food -= share
				still_hungry.append(ant)
		if still_hungry.size() == hungry.size():
			food = 0.0  # Everyone took a full share, so that was all of it.
		hungry = still_hungry
	food = maxf(food, 0.0)  # Rounding can leave it a hair below.


# A larva eats food_per_larva while it grows up, a little of it every tick, and
# grows only as far as it is fed. If there is too little for all, they share it
# evenly. One that is being carried, or lies outside, gets nothing.
func _feed_larvae(dt: float) -> void:
	dt *= brood_pace
	var eaters: Array[Larva] = []
	for larva in larvae:
		if larva.is_first or larva.frozen_for > 0.0:
			pass  # It neither grows nor eats, until it has got over that. Or it is up to Founding.
		elif not larva.is_at_home():
			larva.hunger += dt
		elif stage_of(larva) != Stage.LARVA:
			larva.growth += dt * (1.0 + larva.warmth)  # Eggs and pupae do not eat.
			larva.hunger = maxf(larva.hunger - dt, 0.0)
		elif not needs_nurses():
			eaters.append(larva)
		elif larva.fed_for > 0.0:
			# It has eaten that already: a nurse has taken it out of the store.
			larva.fed_for = maxf(larva.fed_for - dt, 0.0)
			if meat_per_larva <= 0.0 or larva.grows_for > 0.0:
				larva.growth += dt * (1.0 + larva.warmth)
			larva.grows_for = maxf(larva.grows_for - dt, 0.0)
			larva.hunger = maxf(larva.hunger - dt, 0.0)
		else:
			larva.hunger += dt
		if larva.digests > 0.0:
			larva.digests -= dt
			larva.growth = minf(larva.growth, (1.0 - _pupa_share) * _larva_maturation_time - LAST_MOMENT)
	if eaters.is_empty():
		return
	var ration := _ration() * dt
	var fed := clampf(food / (ration * eaters.size()), 0.0, 1.0)
	food = maxf(food - ration * fed * eaters.size(), 0.0)
	for larva in eaters:
		larva.growth += dt * fed * (1.0 + larva.warmth)
		# Eating its fill makes up for going hungry as fast as that went.
		larva.hunger = maxf(larva.hunger + (dt * (1.0 - fed) if fed < 1.0 else -dt), 0.0)


# A larva from another nest is one of this brood from now on.
func adopt(larva: Larva) -> void:
	larva.id = _next_larva_id
	_next_larva_id += 1
	larvae.append(larva)


func add_larva() -> Larva:
	return _add_larva()


func _add_larva() -> Larva:
	var larva := Larva.new(_next_larva_id)
	larvae.append(larva)
	_next_larva_id += 1
	return larva
