# sim/rearing.gd
# How the player raises a young queen (DESIGN.md §8.7). What an ant becomes goes by what she is fed on as a larva: in Florida harvester ants those that get more insects
# than seeds become larger, and the largest are queens. So the player brings one larva whole pieces of meat, one after the other. With enough of them she becomes a queen.
# If that stops too early she becomes an ant like the others, only larger. Workers never do it by themselves.
class_name Rearing
extends RefCounted

# The keys this class reads from the "rearing" section of data/tuning.json: those that must be above 0, those that may be 0 too, and those that are whole numbers.
const ABOVE_ZERO: Array[String] = ["pieces", "piece_lasts"]
const ZERO_OR_MORE: Array[String] = ["larger_by"]
const WHOLE: Array[String] = ["pieces"]

# How many pieces of meat it takes, and for how long after each of them she stays a larva at least, in seconds, so that there is time to fetch the next.
var pieces := 1.0
var piece_lasts := 1.0
# By how much an ant is larger for each piece, as a share, if they were not enough. So much longer she lives as well.
var larger_by := 0.0
var is_on := false


# Reads and checks the "rearing" tuning section. Without one nobody can raise a queen by hand. Returns null after push_error if anything is missing or out of range.
static func from_dict(rearing_tuning: Dictionary) -> Rearing:
	if not is_tuning_valid(rearing_tuning):
		return null
	var rearing := Rearing.new()
	rearing.retune(rearing_tuning)
	return rearing


static func is_tuning_valid(rearing_tuning: Dictionary) -> bool:
	return rearing_tuning.is_empty() or TuningCheck.passes("Rearing", rearing_tuning, ABOVE_ZERO, ZERO_OR_MORE, WHOLE)


# Takes new values between ticks. {} switches it off.
func retune(rearing_tuning: Dictionary) -> void:
	is_on = not rearing_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(rearing_tuning[key]))


# Whether there is any use for another young queen: only one second nest can be founded, so there is one of them at a time (Kin).
func can_raise(world: World) -> bool:
	return is_on and world.young_queens() < world.queens_wanted


# The larva that a piece of meat in the ant's jaws would go to: one that has had some already, or else the nearest. Null if none is in reach or there is no use for a queen.
func larva_for(ant: Ant, world: World) -> Colony.Larva:
	# Fungus from the garden is as good for that as meat.
	if ant == null or (ant.carried != Ant.Carried.MEAT and ant.carried != Ant.Carried.FUNGUS) or ant.scene_id != SceneSim.SceneId.NEST or not can_raise(world):
		return null
	var found: Colony.Larva = null
	var nearest := world.handling().take_reach
	for larva in world.colony.larvae:
		var apart := larva.place.distance_to(ant.position)
		if apart > world.handling().take_reach or not larva.is_at_home() or world.colony.stage_of(larva) != Colony.Stage.LARVA:
			continue
		if found == null or larva.pieces > found.pieces or (larva.pieces == found.pieces and apart < nearest):
			found = larva
			nearest = apart
	return found


# The ant gives this larva all of the piece that it has in its jaws. What it does not need now goes into its body.
func give(ant: Ant, larva: Colony.Larva, world: World) -> void:
	ant.carried = Ant.Carried.NOTHING
	larva.pieces += 1
	larva.nurse_id = -1
	world.colony.fill_up(larva)
	world.report(SimEvent.Type.LARVA_FED, larva.scene_id, larva.place, larva.id)
	if larva.pieces >= int(pieces):
		larva.is_royal = true
		larva.digests = 0.0
		world.report(SimEvent.Type.LARVA_ROYAL, larva.scene_id, larva.place, larva.id)
	else:
		larva.digests = piece_lasts


# How far she is on her way to a queen, from 0 to 1.
func share_of(larva: Colony.Larva) -> float:
	return 1.0 if larva.is_royal else clampf(larva.pieces / pieces, 0.0, 1.0)


# An ant that has got some such pieces as a larva, but not enough for a queen, is larger than others and lives longer.
func let_be_born(larva: Colony.Larva, ant: Ant) -> void:
	if larva.pieces > 0 and not larva.is_royal:
		ant.build *= 1.0 + larger_by * larva.pieces
		ant.life *= 1.0 + larger_by * larva.pieces
