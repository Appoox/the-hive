# sim/crumb.gd
# What a crumb of food is of (DESIGN.md §8.8). Every place outside where food lies has one kind of it, and
# each crumb keeps its kind: in an ant's jaws, on the heap in a store, and wherever somebody drops it.
#
# Seeds and nuts keep for as long as you like. Berries, mushrooms and bread are fresh: they fill more, but
# they go bad after a while in the store (Foods).
class_name Crumb
extends RefCounted

# The first six are found anywhere. The next only come from plants (Plant), and pieces of acorns from under an oak (Trunk).
enum Kind { GRASS_SEED, SUNFLOWER_SEED, NUT, BERRY, MUSHROOM, BREAD, WHEAT, STRAWBERRY, RASPBERRY, VIOLET_SEED, ACORN }

# Which of them are fresh, and which keep.
const FRESH: Array[bool] = [false, false, false, true, true, true, false, true, true, false, false]
# Which are whole seeds: a husk is left of them, and they sprout. Of an acorn an ant only ever has a piece.
const WHOLE: Array[bool] = [true, true, true, false, false, false, true, false, false, true, false]
# How far out each kind is found most, on the scale of SurfaceSim.farness, and how much more seldom it is
# further from there. So the small ones lie near the nest, and nuts and bread in the corners.
const FOUND_AT: Array[float] = [0.0, 0.45, 0.85, 0.15, 0.55, 1.0]
const FOUND_WITHIN := 0.35
const FOUND_ANYWHERE := 0.08
# What is in a store that nobody has carried there, such as at the start: some of each that keeps.
const KEPT: Array[Kind] = [Kind.GRASS_SEED, Kind.SUNFLOWER_SEED, Kind.GRASS_SEED, Kind.NUT, Kind.GRASS_SEED]


static func is_fresh(kind: Kind) -> bool:
	return FRESH[kind]


static func is_whole(kind: Kind) -> bool:
	return WHOLE[kind]


# What grows or lies in a place that is so far out. `likelier` is how much likelier than usual each kind is now
# (Seasons).
static func pick(farness: float, rng: Rng, likelier := PackedFloat32Array()) -> Kind:
	var pulls: Array[float] = []
	for kind in range(FOUND_AT.size()):
		var off := (farness - FOUND_AT[kind]) / FOUND_WITHIN
		pulls.append((FOUND_ANYWHERE + exp(-off * off)) * (likelier[kind] if kind < likelier.size() else 1.0))
	return rng.pick(pulls) as Kind


static func kept(number: int) -> Kind:
	return KEPT[number % KEPT.size()]
