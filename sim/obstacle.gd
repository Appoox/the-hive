# sim/obstacle.gd
# A stone or a twig that lies on the surface (DESIGN.md §10.1). Ants walk round it.
#
# To the sim they all have one kind of shape: the ground within `radius` tiles of a
# straight line. A stone's line is short and its radius is large, and a twig's is the
# other way round. Such a shape has no hollows, so an ant that goes along its edge and
# keeps to one side always gets past it (Movement.walk).
class_name Obstacle
extends RefCounted

enum Kind { STONE, TWIG }

# How close the middle of an ant gets to its edge, in tiles: half an ant's width.
const ANT_HALF_WIDTH := 0.35

var kind: Kind
# The two ends of its line, in tiles.
var from: Vector2
var to: Vector2
var radius: float


func _init(obstacle_kind: Kind, line_from: Vector2, line_to: Vector2, half_width: float) -> void:
	kind = obstacle_kind
	from = line_from
	to = line_to
	radius = half_width


# How far a place is from its edge, in tiles. Below 0 is under it.
func distance_to(place: Vector2) -> float:
	return place.distance_to(_nearest_on_line(place)) - radius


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
