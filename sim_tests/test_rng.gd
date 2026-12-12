extends GutTest
# Rng tests (DESIGN.md §3.2, §15 item 7): one seed gives one sequence, each
# generator keeps its own, and a saved state replays exactly.


func _draws(rng: Rng, count: int) -> Array:
	var draws := []
	for i in range(count):
		draws.append(rng.next_float())
	return draws


func test_the_same_seed_gives_the_same_sequence():
	assert_eq(_draws(Rng.new(8471), 100), _draws(Rng.new(8471), 100))


func test_different_seeds_give_different_sequences():
	assert_ne(_draws(Rng.new(1), 10), _draws(Rng.new(2), 10))


func test_two_generators_do_not_share_a_sequence():
	# Two worlds in one process must not draw from each other's sequence.
	var busy := Rng.new(5)
	var quiet := Rng.new(5)
	_draws(busy, 50)
	assert_eq(_draws(quiet, 10), _draws(Rng.new(5), 10), "drawing from one did not advance the other")


func test_the_global_generator_does_not_disturb_it():
	# The reason the global randf() is banned: anything can advance it.
	var rng := Rng.new(11)
	var expected := _draws(Rng.new(11), 10)
	randf()
	randi()
	assert_eq(_draws(rng, 10), expected)


func test_restoring_the_state_replays_the_draws():
	var rng := Rng.new(3)
	_draws(rng, 7)
	var saved := rng.state()
	var first := _draws(rng, 20)
	rng.restore_state(saved)
	assert_eq(_draws(rng, 20), first)


func test_draws_stay_in_range():
	var rng := Rng.new(1)
	var floats_in_range := true
	var ranged_in_range := true
	var ints_seen := {}
	for i in range(300):
		var f := rng.next_float()
		floats_in_range = floats_in_range and f >= 0.0 and f <= 1.0
		var r := rng.float_between(-2.0, 3.0)
		ranged_in_range = ranged_in_range and r >= -2.0 and r <= 3.0
		ints_seen[rng.int_between(2, 4)] = true
	assert_true(floats_in_range, "next_float stays within 0 to 1")
	assert_true(ranged_in_range, "float_between stays within its bounds")
	var ints := ints_seen.keys()
	ints.sort()
	assert_eq(ints, [2, 3, 4], "int_between gives both ends and nothing outside them")
