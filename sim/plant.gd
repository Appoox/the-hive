# sim/plant.gd
# A plant that stands on the surface (DESIGN.md §10.8), as data: of which species it is, where it stands, how large it is, and what it
# carries. What becomes of it is up to Plants.
#
# Those that carry something to eat grow from what they carry (Crumb.Kind). The seeds of the last four are of no use to ants, and fly
# with the wind.
class_name Plant
extends RefCounted

enum Species { GRASS, SUNFLOWER, HAZEL, BLUEBERRY, WHEAT, STRAWBERRY, RASPBERRY, VIOLET, DANDELION, CLOVER, DAISY, POPPY }

# What each carries, and grows from: a Crumb.Kind, or -1.
const CARRIES: Array[int] = [Crumb.Kind.GRASS_SEED, Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.NUT, Crumb.Kind.BERRY, Crumb.Kind.WHEAT, Crumb.Kind.STRAWBERRY,
	Crumb.Kind.RASPBERRY, Crumb.Kind.VIOLET_SEED, -1, -1, -1, -1]
# How many of them, as a share of what Plants says.
const SEEDS: Array[float] = [1.0, 1.0, 0.9, 1.0, 1.2, 0.6, 1.0, 0.4, 0.0, 0.0, 0.0, 0.0]
# How wide each gets, as a share of the widest, how high, in tiles, and how thick its stem is at the ground, from the middle to the side.
# Small ones have none that anybody would have to walk around.
const WIDTHS: Array[float] = [0.62, 1.0, 1.0, 0.76, 0.52, 0.5, 0.88, 0.36, 0.48, 0.4, 0.36, 0.46]
const HEIGHTS: Array[float] = [1.7, 4.4, 3.2, 1.7, 3.2, 0.8, 2.6, 0.7, 1.3, 0.8, 1.0, 2.3]
const STEMS: Array[float] = [0.22, 0.24, 0.36, 0.24, 0.2, 0.0, 0.26, 0.0, 0.0, 0.0, 0.0, 0.0]
# Which live for several years, and only lose their leaves in winter. The others die.
const LIVES_ON: Array[bool] = [false, false, true, true, false, true, true, true, true, true, true, false]
# Which send out runners that a young one grows from beside them, as strawberries and raspberries do. Their berries do not keep until spring.
const HAS_RUNNERS: Array[bool] = [false, false, false, true, false, true, true, false, false, false, false, false]
# When it blooms, from and to, when what it carries is ripe, and when that begins to fall and has all fallen: in seasons since the last
# winter ended, so 1.5 is the middle of summer.
const BLOOMS: Array[Vector2] = [Vector2(1.0, 1.5), Vector2(1.0, 1.75), Vector2(0.0, 0.2), Vector2(0.45, 1.15), Vector2(1.0, 1.4), Vector2(0.4, 1.0), Vector2(0.7, 1.2),
	Vector2(0.3, 0.95), Vector2(0.35, 1.0), Vector2(0.85, 2.2), Vector2(0.3, 2.4), Vector2(0.95, 1.7)]
const RIPENS: Array[Vector3] = [Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8),
	Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8), Vector3(1.45, 2.0, 2.8), Vector3(1.0, 1.05, 1.5), Vector3(2.0, 2.1, 2.8), Vector3(2.0, 2.1, 2.8), Vector3(1.7, 1.75, 2.4)]
# One that has just come up is this large, as a share of what it may become.
const SEEDLING := 0.06
# A stem is only in the way from this size on. Whatever is smaller bends.
const STIFF_FROM := 0.3
# From this size on it blooms, and carries something.
const BLOOMS_FROM := 0.35
# No two are alike: each gets so much smaller or larger than others of its species.
const STATURE := Vector2(0.8, 1.15)

var id: int
var species: Species
var place: Vector2
# How large it is, as a share of what it can get to, and how much light it has got lately, as a share.
var grown := SEEDLING
var light := 1.0
# For how many seconds it has had too little of that.
var dark_for := 0.0
# How rich the ground is that it stands in, from 0 to 1 (Soil).
var rich := 0.0
# How many seeds it carries, and how many it had when they were ripe. And whether it has had its seeds for this year.
var seeds := 0
var full := 0
var has_carried := false
# Which of those are gone, out of `full`, if somebody has picked them (Climbing). Those that fall are the last ones first.
var picked := PackedInt32Array()
# How much of its leaves it has, and how far it has withered, both from 0 to 1. One that is dying is gone after that.
var leaves := 1.0
var withered := 0.0
var is_dying := false
# How much too many aphids have taken out of it, from 0 to 1 (Aphids). At 1 it dies.
var sucked := 0.0
# How many winters it has lived through.
var winters := 0
# What somebody has cut off it (Cutting). Of each limb that has been cut through, by its id (Limbs): how much of it is left, as a share of its
# length. Of each leaf that half-moons have been cut out of: how far along it the middle of each is, on which side, -1 or 1, and how large it is,
# as shares of its length. And of each stem that somebody has begun to gnaw at: how far along it (x), how deep, from 0 to 1 (y), on which side (z).
# (In part 10 of v0.10 w was for how long it had been standing there nearly through. Nobody asks for that any more.)
var cut := {}
var bites := {}
var notches := {}
# In how many seconds each leaf that has been cut comes again, or how it does by now (Cutting.LENGTHENS, NEW_ONE).
var regrows := {}
# Which limbs have tipped over at a notch, with all that grows out of them beyond that: how far along each of them that is (x), to which side as
# seen from above (y and z), and how far, in radians (w).
var tipped := {}
# How far each of its drops of nectar has come (Nectar): at 1 it is there to drink.
var nectar := PackedFloat32Array()
# How much strength there is left in its root, from 0 to 1. Whatever is cut off uses it up.
var root := 1.0
# Goes up whenever any of that changes.
var cuts := 0
# How much of the next seed has come off already, from 0 to 1.
var falls_due := 0.0


func _init(plant_id: int, of: Species, where: Vector2) -> void:
	id = plant_id
	species = of
	place = where


# What grows from a crumb of this kind: a Species, or -1 if nothing does.
static func from_crumb(kind: int) -> int:
	return CARRIES.find(kind) if kind >= 0 else -1


func crumb() -> int:
	return CARRIES[species]


# Whether it is there for what it looks like, and for the insects that it draws.
func is_flower() -> bool:
	return CARRIES[species] < 0


func lives_on() -> bool:
	return LIVES_ON[species]


# Whether the one stem that it had has been cut (Cutting).
func is_felled() -> bool:
	return cut.has(0) and species == Species.SUNFLOWER


# Whether its stems are of wood.
func is_woody() -> bool:
	return species == Species.HAZEL or species == Species.BLUEBERRY or species == Species.RASPBERRY


# Something about it that is its own, from 0 to 1, and always the same: `which` tells one such thing from another.
func own(which: int) -> float:
	return (hash(Vector2i(id * 31 + 7, which)) % 9973) / 9972.0


# How much larger it gets than others of its species, or smaller, as a share.
func stature() -> float:
	return lerpf(STATURE.x, STATURE.y, own(0))


func height() -> float:
	return HEIGHTS[species] * grown * stature()


# How limp it is, from 0 to 1: dry, or because aphids have drunk too much of it.
func limpness() -> float:
	return maxf(withered, sucked * 0.6)


# How thick its stem is, from the middle to the side, in tiles, as far as anybody has to walk around it.
func stem() -> float:
	return STEMS[species] * grown if grown >= STIFF_FROM else 0.0


# The numbers of the seeds that still hang on it (Limbs.fruits).
func hanging() -> PackedInt32Array:
	var left := PackedInt32Array()
	for i in range(full):
		if left.size() == seeds:
			break
		if not i in picked:
			left.append(i)
	return left


# Whether it is in bloom, `year` seasons after the last winter.
func is_blooming(year: float) -> bool:
	return grown >= BLOOMS_FROM and not is_dying and year >= BLOOMS[species].x and year < BLOOMS[species].y
