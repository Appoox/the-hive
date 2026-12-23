extends GutTest
# Outside tests (DESIGN.md §8.1): the stand-in for the surface. Ants are gone for a
# while and bring back a crumb if there is one, and one empty source at a time
# grows back.

const DT := 0.05  # one tick at 20 Hz
const TUNING := {"food_source_count": 3, "food_per_source": 2, "food_respawn_interval": 10.0, "time_outside_min": 4.0,
	"time_outside_max": 6.0}

var rng: Rng


func before_each():
	rng = Rng.new(8471)


func _outside(changes := {}) -> Outside:
	var tuning := TUNING.duplicate()
	tuning.merge(changes, true)
	return Outside.from_dict(tuning)


# Runs `seconds` and returns every ant that came back meanwhile.
func _run(outside: Outside, seconds: float) -> Array[Ant]:
	var back: Array[Ant] = []
	for i in range(roundi(seconds / DT)):
		back.append_array(outside.update(DT, rng))
	return back


func test_an_ant_is_gone_for_a_while_and_brings_back_a_crumb():
	var outside := _outside()
	var ant := Ant.new(7)
	outside.send(ant, rng)
	assert_eq(_run(outside, 3.9).size(), 0, "4 seconds at least")
	assert_eq(_run(outside, 2.2), [ant] as Array[Ant], "and 6 at most")
	assert_eq(ant.carried, Ant.Carried.FOOD)
	assert_eq(outside.crumbs_left(), 5, "one of the 3 sources' 2 crumbs")
	assert_eq(outside.trips.size(), 0)


func test_times_outside_spread_over_the_whole_range():
	var outside := _outside({"food_source_count": 1})
	for i in range(100):
		outside.send(Ant.new(i), rng)
	assert_between(_run(outside, 5.0).size(), 35, 65, "half are back half way through it")


func test_an_ant_comes_back_with_nothing_when_nothing_is_left():
	var outside := _outside({"food_respawn_interval": 1000.0})
	for i in range(8):
		outside.send(Ant.new(i), rng)
	var back := _run(outside, 6.1)
	assert_eq(back.size(), 8)
	var crumbs := 0
	for ant in back:
		if ant.carried == Ant.Carried.FOOD:
			crumbs += 1
	assert_eq(crumbs, 6, "3 sources of 2")
	assert_eq(outside.sources, [0, 0, 0] as Array[int])


func test_empty_sources_grow_back_one_at_a_time():
	var outside := _outside()
	outside.sources = [0, 0, 1]
	_run(outside, 9.9)
	assert_eq(outside.sources, [0, 0, 1] as Array[int])
	_run(outside, 0.2)
	assert_eq(outside.sources, [2, 0, 1] as Array[int], "one of them, whole")
	_run(outside, 10.1)
	assert_eq(outside.sources, [2, 2, 1] as Array[int])
	_run(outside, 30.0)
	assert_eq(outside.sources, [2, 2, 1] as Array[int], "only once it is empty")


func test_regrowth_waits_for_a_source_to_be_empty():
	var outside := _outside()
	_run(outside, 9.0)
	outside.sources = [0, 2, 2]
	_run(outside, 9.0)
	assert_eq(outside.sources[0], 0, "the 9 seconds before do not count")


func test_a_lost_ant_does_not_come_back():
	var outside := _outside()
	var lost := Ant.new(1)
	var other := Ant.new(2)
	outside.send(lost, rng)
	outside.send(other, rng)
	assert_true(outside.lose(lost))
	assert_false(outside.lose(lost), "it is not out there any more")
	assert_eq(_run(outside, 6.1), [other] as Array[Ant])


func test_new_values_are_in_force_for_the_next_trip():
	var outside := _outside()
	var before := Ant.new(1)
	outside.send(before, rng)
	var changed := TUNING.duplicate()
	changed.merge({"time_outside_min": 30.0, "time_outside_max": 30.0}, true)
	assert_true(outside.retune(changed))
	outside.send(Ant.new(2), rng)
	assert_eq(_run(outside, 29.0), [before] as Array[Ant], "it comes back when it was going to")
	assert_eq(_run(outside, 1.2).size(), 1)


func test_the_number_of_sources_cannot_be_retuned():
	var outside := _outside()
	var changed := TUNING.duplicate()
	changed["food_source_count"] = 4
	assert_false(outside.retune(changed))
	assert_push_error("food_source_count cannot change")
	assert_eq(outside.sources.size(), 3)


func test_impossible_values_are_rejected():
	for bad in [["food_source_count", 0, "must be above 0"], ["food_per_source", 1.5, "must be a whole number"],
			["food_respawn_interval", 0.0, "must be above 0"], ["time_outside_max", 3.0, "must not be below"]]:
		assert_null(_outside({bad[0]: bad[1]}), bad[0])
		assert_push_error(bad[2])
