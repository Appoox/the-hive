# sim/choice.gd
# What is in this game (DESIGN.md §15.9). Whoever begins in the third way chooses that beforehand, and it holds until the
# colony is over, for a daughter's nest too. Every other game has all of it.
#
# Most of what can be left out has sections of its own in data/tuning.json, and without them there is none of that. So this
# takes them away before anybody reads them, and does so again whenever the numbers change.
class_name Choice
extends RefCounted

# What can be left out. New ones go to the end, because a colony that is kept knows them by their number.
enum Of {
	WORM,
	THIEVES,
	RAIN,
	NIGHT,
	SEASONS,
	PLANTS,
	TREES,
	APHIDS,
	LEAVES,
	OLD_AGE,
	HUNGRY_QUEEN,  # Whether she can starve. She lays for what she gets to eat in any case.
	SECOND_NEST,
	RIVALS,
}

# Which ants one has (DESIGN.md §15.12): harvesters, who live on seeds, insects and sweet drops, leaf-cutters, who grow a fungus on leaves and live on that, or some who do both.
enum Ants { BOTH, HARVESTERS, LEAF_CUTTERS }

# The sections that are missing without it.
const SECTIONS := {
	Of.THIEVES: ["thieves"],
	Of.RAIN: ["weather"],
	Of.SEASONS: ["seasons", "frost", "snow"],
	Of.PLANTS: ["plants", "climbing", "cutting", "nectar", "aphids"],
	Of.TREES: ["trees", "resin"],
	Of.APHIDS: ["aphids"],
	Of.LEAVES: ["litter"],
	Of.SECOND_NEST: ["kin"],
	Of.RIVALS: ["rivals"],
}
# And what has another value without it: the section, the key and the value.
const VALUES := {
	Of.NIGHT: [["day", "night_share", 0.0]],
	Of.OLD_AGE: [["colony", "life_min", 0.0], ["colony", "life_max", 0.0]],
}
# What cannot be there without something else. Aphids live on plants.
const NEEDS := {Of.APHIDS: Of.PLANTS}

# The section with the values that are different for leaf-cutters.
const LEAF_CUTTERS_START := "leafcutters_start"

# What has been left out, as numbers from the list above.
var left_out: Array[int] = []
var ants := Ants.BOTH


# A game without these.
static func without(these: Array) -> Choice:
	var choice := Choice.new()
	choice.left_out.assign(these)
	return choice


# A game with these ants.
static func with(these: Ants) -> Choice:
	var choice := Choice.new()
	choice.ants = these
	return choice


# The same, but with ants that live on seeds and insects as well as on a garden: what others on this land begin from (Rivals).
func for_others() -> Choice:
	return Choice.without(left_out)


# Whether they grow a garden. Without plants there would be nothing to grow it on.
func has_garden() -> bool:
	return ants != Ants.HARVESTERS and has(Of.PLANTS)


# Whether this is in the game. Leaf-cutters cannot do without plants.
func has(of: Of) -> bool:
	if of == Of.PLANTS and ants == Ants.LEAF_CUTTERS:
		return true
	return not of in left_out and (not NEEDS.has(of) or has(NEEDS[of]))


# The numbers of this game: the whole parsed tuning.json, without what has been left out. What was passed in stays as it is.
func applied_to(tuning: Dictionary) -> Dictionary:
	if left_out.is_empty() and ants == Ants.BOTH:
		return tuning
	var own := tuning.duplicate()
	if not has_garden():
		own.erase("garden")
		own.erase("harvest")
	elif ants == Ants.LEAF_CUTTERS:
		for section: String in tuning.get(LEAF_CUTTERS_START, {}):
			if tuning[LEAF_CUTTERS_START][section] is Dictionary and own.has(section):
				own[section] = (own[section] as Dictionary).merged(tuning[LEAF_CUTTERS_START][section], true)
	for of: int in Of.values():
		if has(of as Of):
			continue
		for section: String in SECTIONS.get(of, []):
			own.erase(section)
		for change: Array in VALUES.get(of, []):
			if own.has(change[0]):
				own[change[0]] = (own[change[0]] as Dictionary).duplicate()
				own[change[0]][change[1]] = change[2]
	return own
