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

# What has been left out, as numbers from the list above.
var left_out: Array[int] = []


# A game without these.
static func without(these: Array) -> Choice:
	var choice := Choice.new()
	choice.left_out.assign(these)
	return choice


# Whether this is in the game.
func has(of: Of) -> bool:
	return not of in left_out and (not NEEDS.has(of) or has(NEEDS[of]))


# The numbers of this game: the whole parsed tuning.json, without what has been left out. What was passed in stays as it is.
func applied_to(tuning: Dictionary) -> Dictionary:
	if left_out.is_empty():
		return tuning
	var own := tuning.duplicate()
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
