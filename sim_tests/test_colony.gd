extends GutTest
# Colony tests (DESIGN.md §7.2, §8): the store and who eats from it, the brood, the
# queen's laying, and what each ant can go without. No World here, so nothing
# crawls: ants are only mouths.

const DT := 0.05  # one tick at 20 Hz
# Round numbers: an ant eats 0.1 food a second, and a larva 0.5 a second for 10
# seconds. At most the queen lays one every 8 seconds.
const TUNING := {
	"starting_ants": 4, "starting_larvae": 0, "starting_food": 0, "egg_interval": 8.0, "intake_time": 20.0,
	"intake_trusted": 1.0, "food_per_larva": 5, "larva_maturation_time": 10.0, "larva_starve_time": 20.0, "food_upkeep_per_ant": 0.1,
	"ant_starve_time_min": 50.0, "ant_starve_time_max": 150.0, "soldier_ratio_default": 0.25, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0, "food_per_crumb": 10, "crumbs_per_dead_ant": 0, "remains_last": 240.0, "egg_share": 0.0, "pupa_share": 0.0, "fed_lasts": 0.0, "life_min": 0.0, "life_max": 0.0,
}

var rng: Rng


func before_each():
	rng = Rng.new(8471)


func _colony(changes := {}) -> Colony:
	var tuning := TUNING.duplicate()
	tuning.merge(changes, true)
	return Colony.from_dict(tuning)


# An ant that can go 100 seconds without food, `hungry_for` of them gone.
func _ant(hungry_for := 0.0) -> Ant:
	var ant := Ant.new(1)
	ant.full_reserve = 100.0
	ant.reserve = 100.0 - hungry_for
	return ant


func _feed(colony: Colony, ants: Array[Ant], seconds: float) -> void:
	for i in range(roundi(seconds / DT)):
		colony.feed(ants, DT)


# Lets the queen lay for `seconds` while a crumb comes in every `crumb_every`
# seconds (0 for none), in a colony of `ant_count` ants. Nobody eats, so no larva
# grows up.
func _lay(colony: Colony, seconds: float, crumb_every := 0.0, ant_count := 0) -> void:
	for i in range(1, roundi(seconds / DT) + 1):
		if crumb_every > 0.0 and i % roundi(crumb_every / DT) == 0:
			colony.store_crumb()
		colony.lay(DT, ant_count)


# --- Ants eating --------------------------------------------------------------

func test_with_food_enough_ants_stay_full_and_the_store_pays():
	var colony := _colony({"starting_food": 100})
	var ants: Array[Ant] = [_ant(), _ant()]
	_feed(colony, ants, 50.0)
	assert_almost_eq(ants[0].reserve, 100.0, 1e-6)
	assert_almost_eq(ants[1].reserve, 100.0, 1e-6)
	assert_almost_eq(colony.food, 90.0, 1e-6, "2 ants at 0.1 a second for 50 seconds")


func test_a_hungry_ant_eats_what_it_missed():
	var colony := _colony({"starting_food": 100})
	var ants: Array[Ant] = [_ant(60.0)]
	colony.feed(ants, DT)
	assert_almost_eq(ants[0].reserve, 100.0, 1e-6)
	assert_almost_eq(colony.food, 100.0 - 6.0 - 0.005, 1e-6, "60 seconds' worth, and this tick's")


func test_with_no_food_ants_live_on_their_reserves():
	var colony := _colony()
	var ants: Array[Ant] = [_ant()]
	_feed(colony, ants, 30.0)
	assert_almost_eq(ants[0].reserve, 70.0, 1e-6)
	assert_eq(colony.food, 0.0)


func test_too_little_food_is_shared_evenly():
	var colony := _colony({"starting_food": 3})
	var ants: Array[Ant] = [_ant(80.0), _ant(50.0), _ant(40.0)]
	colony.feed(ants, 0.0)
	assert_almost_eq(ants[0].reserve, 30.0, 1e-6, "1 food each is 10 seconds' worth, whoever is hungriest")
	assert_almost_eq(ants[1].reserve, 60.0, 1e-6)
	assert_almost_eq(ants[2].reserve, 70.0, 1e-6)
	assert_eq(colony.food, 0.0)


func test_an_ant_that_needs_less_than_its_share_leaves_the_rest_to_the_others():
	var colony := _colony({"starting_food": 6})
	var ants: Array[Ant] = [_ant(10.0), _ant(50.0), _ant(70.0)]
	colony.feed(ants, 0.0)
	assert_almost_eq(ants[0].reserve, 100.0, 1e-6, "it needed 1 of its 2")
	assert_almost_eq(ants[1].reserve, 75.0, 1e-6, "2.5 each for the other two")
	assert_almost_eq(ants[2].reserve, 55.0, 1e-6)
	assert_almost_eq(colony.food, 0.0, 1e-6)


func test_food_is_neither_made_nor_lost_in_sharing_it():
	var colony := _colony({"starting_food": 40, "starting_larvae": 3})
	var ants: Array[Ant] = []
	for i in range(12):
		ants.append(_ant(7.0 * i))
	var eaten := 0.0
	for tick in range(400):
		var before := 0.0
		for ant in ants:
			before += ant.reserve
		var grown := 0.0
		for larva in colony.larvae:
			grown -= larva.growth
		colony.feed(ants, DT)
		for ant in ants:
			before -= ant.reserve + DT
		for larva in colony.larvae:
			grown += larva.growth
		eaten += -before * 0.1 + grown * 0.5
	assert_almost_eq(colony.food + eaten, 40.0, 1e-6)


# --- The brood ----------------------------------------------------------------

func test_a_larva_grows_up_on_food_per_larva():
	var colony := _colony({"starting_food": 20, "starting_larvae": 1})
	_feed(colony, [], 9.9)
	assert_eq(colony.take_grown().size(), 0, "not yet")
	_feed(colony, [], 0.2)
	var grown := colony.take_grown()
	assert_eq(grown.size(), 1)
	assert_eq(colony.larvae.size(), 0, "it is no larva any more")
	assert_almost_eq(colony.food, 15.0, 0.1)


func test_the_larvae_get_what_the_ants_leave():
	var colony := _colony({"starting_food": 5, "starting_larvae": 1})
	var ants: Array[Ant] = [_ant(80.0)]  # it would eat 8
	colony.feed(ants, DT)
	assert_eq(colony.larvae[0].growth, 0.0)
	assert_almost_eq(colony.larvae[0].hunger, DT, 1e-9)


func test_larvae_grow_only_as_far_as_they_are_fed():
	# Two larvae eat 1 food a second, so 5 food is half of what they need.
	var colony := _colony({"starting_food": 5, "starting_larvae": 2})
	_feed(colony, [], 10.0)
	assert_almost_eq(colony.larvae[0].growth, 5.0, 1e-6)
	assert_almost_eq(colony.larvae[1].growth, 5.0, 1e-6)
	assert_almost_eq(colony.larvae[0].hunger, 5.0, 1e-6)


func test_a_larva_starves_after_larva_starve_time_without_food():
	var colony := _colony({"starting_larvae": 1})
	_feed(colony, [], 19.9)
	assert_eq(colony.take_starved().size(), 0)
	_feed(colony, [], 0.2)
	assert_eq(colony.take_starved().size(), 1)
	assert_eq(colony.larvae.size(), 0)


func test_a_larva_that_eats_again_gets_over_its_hunger():
	var colony := _colony({"starting_larvae": 1, "larva_maturation_time": 100.0})
	_feed(colony, [], 15.0)
	colony.store_crumb()
	_feed(colony, [], 10.0)
	assert_almost_eq(colony.larvae[0].hunger, 5.0, 1e-6, "15 seconds without, 10 with")


func test_growth_share_goes_from_0_to_1_while_a_larva_grows_up():
	var colony := _colony({"starting_food": 20, "starting_larvae": 1})
	var larva := colony.larvae[0]
	assert_eq(colony.growth_share(larva), 0.0)
	_feed(colony, [], 2.5)
	assert_almost_eq(colony.growth_share(larva), 0.25, 1e-6)
	_feed(colony, [], 9.0)
	assert_eq(colony.growth_share(larva), 1.0, "and not beyond")


func test_the_store_amounts_to_whole_crumbs_and_perhaps_part_of_one():
	assert_eq(_colony().crumbs_stored(), 0)
	assert_eq(_colony({"starting_food": 20}).crumbs_stored(), 2)
	assert_eq(_colony({"starting_food": 20.1}).crumbs_stored(), 3)
	assert_eq(_colony({"starting_food": 20, "food_per_crumb": 0}).crumbs_stored(), 0, "crumbs without food in them")


# --- Laying -------------------------------------------------------------------

func test_with_plenty_coming_in_the_queen_lays_every_egg_interval():
	var colony := _colony()
	for i in range(5):
		colony.store_crumb()
	_lay(colony, 33.0, 1.0)
	assert_eq(colony.larvae.size(), 4, "at 8, 16, 24 and 32 seconds")
	assert_almost_eq(colony.food, 380.0, 1e-9, "38 crumbs: laying itself costs nothing")
	for i in range(4):
		assert_eq(colony.larvae[i].id, i)


func test_what_comes_in_is_an_average_over_intake_time():
	var colony := _colony({"food_per_crumb": 1})
	_lay(colony, 200.0, 0.5)
	assert_almost_eq(colony.intake, 2.0, 0.05, "1 food every half second")
	_lay(colony, 20.0)
	assert_almost_eq(colony.intake, 2.0 * exp(-1.0), 0.05, "and it is forgotten as slowly")


func test_the_queen_lays_as_fast_as_the_food_left_over_can_raise_larvae():
	# 2 food a second come in, enough for 20 ants. The 17 there are leave 0.3 a second,
	# and a larva takes 5, so the first comes after 17 seconds. It will eat as much as
	# an ant, so the second takes 25 seconds, the third 50, and there it ends.
	var colony := _colony({"food_per_crumb": 1})
	_lay(colony, 200.0, 0.5, 100)
	assert_eq(colony.larvae.size(), 0, "a hundred ants would leave nothing")
	_lay(colony, 15.0, 0.5, 17)
	assert_eq(colony.larvae.size(), 0, "not yet, though 8 seconds are over")
	_lay(colony, 15.0, 0.5, 17)
	assert_eq(colony.larvae.size(), 1)
	_lay(colony, 25.0, 0.5, 17)
	assert_eq(colony.larvae.size(), 2)
	_lay(colony, 60.0, 0.5, 17)
	assert_eq(colony.larvae.size(), 3)
	_lay(colony, 300.0, 0.5, 17)
	assert_eq(colony.larvae.size(), 3, "20 mouths")


func test_the_queen_counts_on_only_part_of_what_comes_in():
	# The same 2 food a second would do for 20 ants. Counting on 60% of it she stops at
	# 12, and the rest stays in the store.
	var colony := _colony({"food_per_crumb": 1, "intake_trusted": 0.6})
	_lay(colony, 200.0, 0.5, 100)
	_lay(colony, 600.0, 0.5, 8)
	assert_eq(8 + colony.larvae.size(), 12)


func test_the_queen_stops_when_food_stops_coming_in_however_much_is_stored():
	var colony := _colony({"starting_food": 1000})
	_lay(colony, 100.0, 0.0, 4)
	assert_eq(colony.larvae.size(), 0, "nothing has ever come in")
	_lay(colony, 40.0, 1.0, 4)
	assert_gt(colony.larvae.size(), 2)
	_lay(colony, 100.0, 0.0, 4)
	var laid := colony.larvae.size()
	_lay(colony, 1000.0, 0.0, 4)
	assert_eq(colony.larvae.size(), laid)
	assert_gt(colony.food, 1000.0)


func test_the_queen_waits_until_there_is_food_for_a_larva():
	var colony := _colony()
	for i in range(10):
		colony.store_crumb()
	colony.food = 4.9  # The rest has been eaten.
	_lay(colony, 30.0)
	assert_eq(colony.larvae.size(), 0)
	colony.store_crumb()
	_lay(colony, DT)
	assert_eq(colony.larvae.size(), 1, "at once: she was ready, and only waited for food")
	_lay(colony, 7.0)
	assert_eq(colony.larvae.size(), 1, "and one at a time, whatever was missed")


# --- New ants -----------------------------------------------------------------

func test_each_ant_can_go_its_own_time_without_food():
	var colony := _colony()
	var shortest := INF
	var longest := 0.0
	for i in range(200):
		var ant := colony.new_ant(i, Ant.Caste.WORKER, rng)
		assert_eq(ant.reserve, ant.full_reserve, "it starts full")
		shortest = minf(shortest, ant.full_reserve)
		longest = maxf(longest, ant.full_reserve)
	assert_between(shortest, 50.0, 60.0)
	assert_between(longest, 140.0, 150.0)


func test_new_ants_are_soldiers_at_the_ratio():
	var colony := _colony()
	var soldiers := 0
	for i in range(1000):
		if colony.next_caste(rng) == Ant.Caste.SOLDIER:
			soldiers += 1
	assert_between(soldiers, 200, 300, "a quarter")
	colony.soldier_ratio = 0.0
	for i in range(100):
		assert_eq(colony.next_caste(rng), Ant.Caste.WORKER)


# --- Tuning -------------------------------------------------------------------

func test_new_values_are_in_force_and_leave_the_start_alone():
	var colony := _colony({"starting_food": 30})
	var changed := TUNING.duplicate()
	changed.merge({"food_per_crumb": 7, "starting_food": 999, "soldier_ratio_default": 0.5, "soldier_ratio_most": 0.0, "soldiers_per_worker_most": 0.0, "soldiers_help_below": 0.0, "gardener_ratio": 0.0, "alert_alarm": 100.0, "alert_time": 100.0}, true)
	assert_true(colony.retune(changed))
	assert_eq(colony.food, 30.0)
	colony.store_crumb()
	assert_eq(colony.food, 37.0)
	assert_eq(colony.soldier_ratio, 0.5)


func test_impossible_values_are_rejected():
	for bad in [["egg_interval", 0.0, "egg_interval must be above 0"], ["food_upkeep_per_ant", 0.0, "must be above 0"],
			["intake_time", 0.0, "intake_time must be above 0"],
			["intake_trusted", 1.2, "intake_trusted must be at most 1"],
			["starting_food", -1.0, "starting_food must not be negative"], ["starting_ants", 2.5, "must be a whole number"],
			["soldier_ratio_default", 1.1, "must be at most 1"], ["ant_starve_time_max", 40.0, "must not be below"]]:
		assert_null(_colony({bad[0]: bad[1]}), bad[0])
		assert_push_error(bad[2])


func test_missing_values_are_rejected():
	for key in TUNING:
		var tuning := TUNING.duplicate()
		tuning.erase(key)
		assert_null(Colony.from_dict(tuning))
		assert_push_error("missing \"%s\"" % key)
