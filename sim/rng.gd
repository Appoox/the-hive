# sim/rng.gd
# The simulation's one source of randomness (DESIGN.md §3.2, CLAUDE.md hard
# rule 3).
#
# Wraps Godot's RandomNumberGenerator, a RefCounted (not a Node). For a given
# seed its sequence is fixed on the pinned engine version, and its state can be
# read and restored, so a run can be saved or replayed. The global randi() and
# randf() are never used: they share one generator with the whole engine, which
# anything, presentation included, can advance.
#
# World owns one instance. It is deliberately not a static: two worlds in one
# process (the determinism test runs two side by side) must not draw from each
# other's sequence.
class_name Rng
extends RefCounted

# Only uniform draws are offered. RandomNumberGenerator's randfn goes through
# log and cos, which are not guaranteed to round the same way on every C
# library, so it stays out until something needs a normal distribution and
# that has been thought through.
var _generator := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_generator.seed = seed_value


# Uniform from 0.0 to 1.0, both ends included.
func next_float() -> float:
	return _generator.randf()


# Uniform from `from` to `to`.
func float_between(from: float, to: float) -> float:
	return _generator.randf_range(from, to)


# Uniform from `from` to `to`, both ends included.
func int_between(from: int, to: int) -> int:
	return _generator.randi_range(from, to)


# Which of several: any of them, each as likely as its share of all their weights.
func pick(weights: Array[float]) -> int:
	var sum := 0.0
	for weight in weights:
		sum += weight
	var draw := next_float() * sum
	for i in range(weights.size() - 1):
		draw -= weights[i]
		if draw < 0.0:
			return i
	return weights.size() - 1


# Where the sequence has got to. Restoring it with restore_state() replays the
# draws from that point exactly.
func state() -> int:
	return _generator.state


func restore_state(saved_state: int) -> void:
	_generator.state = saved_state
