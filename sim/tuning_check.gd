# sim/tuning_check.gd
# Checks that a section of tuning.json holds the numbers a class needs, so that a
# missing or impossible one stops loudly instead of quietly skewing a run.
class_name TuningCheck
extends RefCounted


# Whether every key in `above_zero` and `zero_or_more` is in `section` with a
# number of that kind, and every key in `whole` has a whole one. Reports the first
# that is not, in the name of `who`.
static func passes(who: String, section: Dictionary, above_zero: Array[String], zero_or_more: Array[String],
		whole: Array[String]) -> bool:
	for key in above_zero + zero_or_more:
		if not section.has(key):
			push_error("%s: tuning is missing \"%s\"." % [who, key])
			return false
		var value := float(section[key])
		if value < 0.0 or (value == 0.0 and key in above_zero):
			push_error("%s: %s must %s, got %s." % [who, key, "be above 0" if key in above_zero else "not be negative", value])
			return false
		# JSON numbers arrive as floats, so a whole number is checked for rather
		# than an int type.
		if key in whole and value != floorf(value):
			push_error("%s: %s must be a whole number, got %s." % [who, key, value])
			return false
	return true
