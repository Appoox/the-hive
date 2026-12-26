# sim/plant.gd
# A plant that stands on the surface (DESIGN.md §10.8), as data: of what it has grown, where it stands, how large it is, and what it
# carries. What becomes of it is up to Plants.
#
# There are four kinds, by the seed that each comes from (Crumb.Kind): grass, sunflowers, hazels from nuts, and blueberries. The first
# two die in winter, and the other two are bushes, which only lose their leaves.
class_name Plant
extends RefCounted

# By Crumb.Kind: how wide each gets, as a share of the widest, how high, in tiles, and how thick its stem is at the ground, from the
# middle to the side.
const WIDTHS: Array[float] = [0.62, 1.0, 1.0, 0.76]
const HEIGHTS: Array[float] = [1.7, 4.4, 3.2, 1.7]
const STEMS: Array[float] = [0.22, 0.24, 0.36, 0.24]
# One that has just come up is this large, as a share of what it may become.
const SEEDLING := 0.06
# A stem is only in the way from this size on. Whatever is smaller bends.
const STIFF_FROM := 0.3

var id: int
var kind: Crumb.Kind
var place: Vector2
# How large it is, as a share of the largest of its kind, and how much light it has got lately, as a share.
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
# How much of its leaves it has, and how far it has withered, both from 0 to 1. One that is dying is gone after that.
var leaves := 1.0
var withered := 0.0
var is_dying := false
# How many winters it has lived through.
var winters := 0
# How many of its seeds lie on the ground around it.
var fallen := 0
var _falls_due := 0.0


func _init(plant_id: int, of: Crumb.Kind, where: Vector2) -> void:
	id = plant_id
	kind = of
	place = where


# Whether something can grow from a crumb of this kind.
static func grows_from(crumb: int) -> bool:
	return crumb < WIDTHS.size()


# Bushes live for many years, and the others for one.
func is_bush() -> bool:
	return kind == Crumb.Kind.NUT or kind == Crumb.Kind.BERRY


func height() -> float:
	return HEIGHTS[kind] * grown


# How thick its stem is, from the middle to the side, in tiles, as far as anybody has to walk around it.
func stem() -> float:
	return STEMS[kind] * grown if grown >= STIFF_FROM else 0.0
