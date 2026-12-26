# sim/obstacle.gd
# A stone or a twig that lies on the surface (DESIGN.md §10.1). Ants climb over it.
#
# To the sim they all have one kind of shape: the ground within `radius` tiles of a
# straight line. A stone's line is short and its radius is large, and a twig's is the
# other way round.
#
# And it has a height: a stone is a flattened dome, and a twig is nearly round. The surface view
# lights it by the same shape (obstacle.gdshader), and tilts the ants that are on it (Footing).
class_name Obstacle
extends RefCounted

enum Kind { STONE, TWIG }

# How close the middle of an ant gets to its edge, in tiles: half an ant's width.
const ANT_HALF_WIDTH := 0.35
# The shape of its back, for a stone and for a twig: how steep it is, and how much of that is taken
# off at the edge, where it would otherwise go straight up.
const STEEPNESS: Array[float] = [0.95, 1.0]
const EDGE_EASED: Array[float] = [0.4, 0.12]
# An ant stands on six feet, so it feels a slope over so much ground, in tiles.
const FEET_APART := 0.6

var kind: Kind
# The two ends of its line, in tiles.
var from: Vector2
var to: Vector2
var radius: float


# Of a twig: how many seconds it has left until it has rotted away, how many it had, and how thick it was (Litter).
# 0 as long as nobody has looked.
var left := 0.0
var lasts := 0.0
var full := 0.0
# Whether it is the stem of a plant that has been cut (Cutting), and still green.
var is_green := false


func _init(obstacle_kind: Kind, line_from: Vector2, line_to: Vector2, half_width: float) -> void:
	kind = obstacle_kind
	from = line_from
	to = line_to
	radius = half_width


# How far a place is from its edge, in tiles. Below 0 is under it.
func distance_to(place: Vector2) -> float:
	return place.distance_to(_nearest_on_line(place)) - radius


# How high it is at this place, in tiles. Beside it that is 0.
#
# If `out` is how far a place is from its line, as a share of the way to the edge, it goes down by
# steepness * out / (up + eased) there for every tile, where `up` is how high a ball would be. This
# is that added up from the edge.
func height_at(place: Vector2) -> float:
	var out := place.distance_to(_nearest_on_line(place)) / radius
	if out >= 1.0:
		return 0.0
	var up := sqrt(1.0 - out * out)
	var eased := EDGE_EASED[kind]
	return STEEPNESS[kind] * radius * (up - eased * log((up + eased) / eased))


# How steeply it goes up for an ant at this place that walks `way`, in tiles up for every tile
# ahead. Below 0 it goes down.
func rise(place: Vector2, way: Vector2) -> float:
	var half := way * FEET_APART / 2.0
	return (height_at(place + half) - height_at(place - half)) / FEET_APART


# Which way leads straight away from it, from a place beside it.
func away_from(place: Vector2) -> Vector2:
	var way := place - _nearest_on_line(place)
	if way.is_zero_approx():
		# On its very line one way is as good as another, so long as it is not along it.
		way = (to - from).orthogonal() if to != from else Vector2.UP
	return way.normalized()


# This place, or if it is less than `gap` tiles from the edge, the nearest that is not.
func beside(place: Vector2, gap: float) -> Vector2:
	var missing := gap - distance_to(place)
	return place + away_from(place) * missing if missing > 0.0 else place


# Whether it keeps at least `gap` tiles from another one, edge to edge.
func is_clear_of(other: Obstacle, gap: float) -> bool:
	# Most are so far apart that there is nothing to work out.
	var reach := (from.distance_to(to) + other.from.distance_to(other.to)) / 2.0 + radius + other.radius + gap
	if ((from + to) / 2.0).distance_to((other.from + other.to) / 2.0) >= reach:
		return true
	# Two lines that do not cross are closest at an end of one of them.
	return not _crosses(other) and minf(minf(distance_to(other.from), distance_to(other.to)) - other.radius,
		minf(other.distance_to(from), other.distance_to(to)) - radius) >= gap


# Whether their lines cross: then the ends of each lie on different sides of the other.
func _crosses(other: Obstacle) -> bool:
	return (to - from).cross(other.from - from) * (to - from).cross(other.to - from) < 0.0 \
		and (other.to - other.from).cross(from - other.from) * (other.to - other.from).cross(to - other.from) < 0.0


func _nearest_on_line(place: Vector2) -> Vector2:
	var line := to - from
	if line == Vector2.ZERO:
		return from
	return from + line * clampf((place - from).dot(line) / line.length_squared(), 0.0, 1.0)
