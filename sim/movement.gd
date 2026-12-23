# sim/movement.gd
# Moves ants along the surface (DESIGN.md §6.1, §15 item 5).
#
# Kinematic: an ant is a point on the terrain's outline (Surface) that slides
# along it. There are no physics bodies (CLAUDE.md hard rule 6) and no gravity,
# so floors, walls and ceilings are all the same to an ant.
#
# Each tick, in order: stay on the surface (re-attaching if the ground under
# the ant changed), pick a direction from the player's drag, finish any turn,
# then crawl, or dig if standing still, and finally swing the drawn body toward
# the surface normal. An ant whose digging has just opened a hole crawls into it
# before it does anything else, unless the player drags it elsewhere.
class_name Movement
extends RefCounted

# The keys read from the "movement" and "terrain" sections of tuning.json.
const MOVEMENT_KEYS: Array[String] = ["crawl_speed", "turn_rate", "corner_ease", "perpendicular_deadzone_deg"]
const TERRAIN_KEYS: Array[String] = ["dig_bite_radius", "dig_bite_overlap", "dig_aim_limit_deg"]

# How far from its piece of outline an ant may drift, in tiles, and still count
# as on it. Far below anything visible; it absorbs 32-bit float error.
const ON_SURFACE_TOLERANCE := 1e-4
# Most outline pieces one tick may cross. A tick moves well under a tile, so
# this only guards against a broken outline looping forever.
const MAX_PIECES_PER_TICK := 64

# Tiles per second at full drag.
var crawl_speed: float
# Radians per second when turning round.
var turn_rate: float
# Seconds for the drawn body to swing through 90 degrees. 0 snaps.
var corner_ease: float
# A drag whose alignment with the surface (the cosine of the angle between
# them) is at most this counts as perpendicular, and the ant keeps going the
# way it was going. It is the sine of perpendicular_deadzone_deg.
var keep_going_below: float
# Radius of a dig bite, in tiles.
var dig_bite_radius: float
# How much of a bite's width lies behind the ant's feet, over the hole it came
# out of, as a share from 0 to 1 (_dig).
var dig_bite_overlap: float
# How far an aimed bite may lean from straight into the ground, as the cosine
# and sine of dig_aim_limit_deg (_bite_direction).
var aim_limit_cos: float
var aim_limit_sin: float


# Reads and checks the "movement" and "terrain" tuning sections. Returns null
# after push_error if anything is missing or out of range.
static func from_dict(movement_tuning: Dictionary, terrain_tuning: Dictionary) -> Movement:
	for key in MOVEMENT_KEYS:
		if not movement_tuning.has(key):
			push_error("Movement: movement tuning is missing \"%s\"." % key)
			return null
	for key in TERRAIN_KEYS:
		if not terrain_tuning.has(key):
			push_error("Movement: terrain tuning is missing \"%s\"." % key)
			return null
	var movement := Movement.new()
	movement.crawl_speed = float(movement_tuning["crawl_speed"])
	movement.turn_rate = float(movement_tuning["turn_rate"])
	movement.corner_ease = float(movement_tuning["corner_ease"])
	var deadzone := float(movement_tuning["perpendicular_deadzone_deg"])
	movement.dig_bite_radius = float(terrain_tuning["dig_bite_radius"])
	movement.dig_bite_overlap = float(terrain_tuning["dig_bite_overlap"])
	var aim_limit := float(terrain_tuning["dig_aim_limit_deg"])
	if movement.crawl_speed < 0.0:
		push_error("Movement: crawl_speed must not be negative, got %s." % movement.crawl_speed)
		return null
	# A zero turn rate would leave an ant stuck mid-turn for ever.
	if movement.turn_rate <= 0.0:
		push_error("Movement: turn_rate must be above 0, got %s." % movement.turn_rate)
		return null
	if movement.corner_ease < 0.0:
		push_error("Movement: corner_ease must not be negative, got %s." % movement.corner_ease)
		return null
	# At 90 degrees every drag would count as perpendicular and steer nothing.
	if deadzone < 0.0 or deadzone >= 90.0:
		push_error("Movement: perpendicular_deadzone_deg must be from 0 to under 90, got %s." % deadzone)
		return null
	if movement.dig_bite_radius <= 0.0:
		push_error("Movement: dig_bite_radius must be above 0, got %s." % movement.dig_bite_radius)
		return null
	# At 1 the whole bite would lie behind the ant, in the open, and digging would
	# get nowhere.
	if movement.dig_bite_overlap < 0.0 or movement.dig_bite_overlap >= 1.0:
		push_error("Movement: dig_bite_overlap must be from 0 to under 1, got %s." % movement.dig_bite_overlap)
		return null
	# At 90 degrees a bite could lie half in the air along the surface, and the
	# ant would scrape a groove for ever without getting into the ground.
	if aim_limit < 0.0 or aim_limit >= 90.0:
		push_error("Movement: dig_aim_limit_deg must be from 0 to under 90, got %s." % aim_limit)
		return null
	movement.keep_going_below = sin(deg_to_rad(deadzone))
	movement.aim_limit_cos = cos(deg_to_rad(aim_limit))
	movement.aim_limit_sin = sin(deg_to_rad(aim_limit))
	return movement


# Puts an ant on the surface nearest to `pos`, body already settled. Returns
# false if the terrain has no surface at all.
func place(ant: Ant, terrain: Terrain, pos: Vector2) -> bool:
	var found := Surface.nearest(terrain, pos)
	if found.is_empty():
		return false
	_attach(ant, terrain, found)
	ant.display_normal = ant.normal
	# Any hole it was on its way into is somewhere else now.
	ant.crossing = false
	ant.hole_distance = 0.0
	return true


# Advances one ant by one tick of `dt` seconds.
#
# Returns what its digging opened this tick: {} if nothing, otherwise
# {"centre": Vector2}, the centre of the bite in tiles. Movement knows nothing
# of scenes or events; the caller turns this into a TILE_DUG event.
func step(ant: Ant, terrain: Terrain, dt: float) -> Dictionary:
	ant.digging = false  # Until _dig finds soil to dig this tick.
	# Crossing its hole, it has nothing underfoot, and is on its way to the wall.
	if not ant.crossing and not _stay_on_surface(ant, terrain):
		return {}
	var intent := ant.move_intent.limit_length(1.0)
	var strength := intent.length()
	if strength > 0.0 and not ant.crossing:
		_choose_direction(ant, terrain, intent / strength)
		ant.hole_distance = 0.0  # Wherever it was going, the drag decides now.
	if strength > 0.0 or not ant.dig_intent:
		ant.dig_direction = Vector2.ZERO  # The next dig starts afresh.
	var turned := _turn(ant, dt)
	var dug := {}
	if ant.is_entering_hole():
		# Whether or not it is still told to dig: the hole opening is when a thumb
		# is likely to lift, and an ant left half way down the wall would next dig
		# into the wall.
		if turned:
			_enter_hole(ant, terrain, crawl_speed * dt)
	elif strength > 0.0:
		if turned:
			_crawl(ant, terrain, crawl_speed * strength * dt)
	elif ant.dig_intent:
		# Digging is the standing-still action (DESIGN.md §11.1).
		dug = _dig(ant, terrain, dt)
	_swing_body(ant, dt)
	return dug


# Faces the ant whichever way along the surface agrees with the drag. A drag
# nearly perpendicular to the surface agrees with neither, so the ant keeps
# going the way it was going: drag right into a wall and it climbs; drag up a
# wall and it carries on across the ceiling.
func _choose_direction(ant: Ant, terrain: Terrain, direction: Vector2) -> void:
	var alignment := direction.dot(_segment(ant, terrain).direction())
	if absf(alignment) > keep_going_below:
		ant.facing_sign = 1 if alignment > 0.0 else -1


# Turns the ant toward its facing. Returns true only if it was already fully
# round at the start of the tick: a tick spent turning is not spent crawling,
# so reversing reads as turning on the spot, not sliding.
func _turn(ant: Ant, dt: float) -> bool:
	var target := 0.0 if ant.facing_sign > 0 else PI
	if ant.heading == target:
		return true
	ant.heading = move_toward(ant.heading, target, turn_rate * dt)
	return false


# Slides the ant `distance` tiles along the outline, from piece to piece. At a
# corner the next piece simply has a different normal; the ant never stops
# there (the drawn body catches up in _swing_body).
func _crawl(ant: Ant, terrain: Terrain, distance: float) -> void:
	var forward := ant.facing_sign > 0
	for i in range(MAX_PIECES_PER_TICK):
		var segment := _segment(ant, terrain)
		var end := segment.to if forward else segment.from
		var remaining := ant.position.distance_to(end)
		if distance <= remaining:
			ant.position = ant.position.move_toward(end, distance)
			return
		distance -= remaining
		ant.position = end
		var next := Surface.next_segment(terrain, ant.square, segment, forward)
		if next.is_empty():
			return
		ant.square = next["square"]
		ant.segment_index = next["index"]
		ant.normal = _segment(ant, terrain).normal()


# Takes a bite out of the ground under the ant's feet: a disc reaching into the
# ground along the normal, or toward the aim if there is one. Unaimed, standing
# on a floor digs down; on a wall, sideways. Returns {} unless the bite opened
# cells this tick, then {"centre": the bite's centre}, as step() describes.
#
# dig_bite_overlap of the disc's width lies behind the ant's feet, so each bite
# overlaps the hole the last one left. Discs that only touched would make a
# tunnel pinched in at every join, like a string of beads.
func _dig(ant: Ant, terrain: Terrain, dt: float) -> Dictionary:
	var direction := _bite_direction(ant)
	var centre := ant.position + direction * dig_bite_radius * (1.0 - 2.0 * dig_bite_overlap)
	# Asked before the bite is applied, because that may leave no soil in it.
	ant.digging = not terrain.soil_within(centre, dig_bite_radius).is_empty()
	ant.bite_centre = centre
	var opened := terrain.apply_bite(centre, dig_bite_radius, dt)
	if opened.is_empty():
		return {}
	ant.dig_direction = direction
	# The ant goes down into its own hole: to the surface nearest the far side of
	# the bite rather than nearest where it stood, which would be the hole's rim.
	# That is what turns held digging into a tunnel, not a crater.
	var far_end := Surface.nearest(terrain, centre + direction * dig_bite_radius)
	if not far_end.is_empty():
		# It gets there along the wall behind it, because going on the way it
		# faces takes it down that one head first. The wall reaches at most half
		# way round the bite.
		var wall := Surface.way_to(terrain, far_end, ant.position, PI * dig_bite_radius, ant.facing_sign > 0)
		ant.crossing = true
		ant.hole_wall = wall["point"]
		ant.hole_distance = wall["to_go"]
		ant.segment_index = -1
		# The body starts turning to the wall as it reaches for it.
		ant.normal = Surface.segments_in(terrain, wall["square"])[wall["index"]].normal()
	return {"centre": centre}


# Takes an ant `distance` tiles further into the hole it has just dug: straight
# across to the wall it is making for, then along that to the hole's far end.
func _enter_hole(ant: Ant, terrain: Terrain, distance: float) -> void:
	if ant.crossing:
		var gap := ant.position.distance_to(ant.hole_wall)
		if distance < gap:
			ant.position = ant.position.move_toward(ant.hole_wall, distance)
			return
		distance -= gap
		ant.position = ant.hole_wall
		ant.crossing = false
		# Attaches it there, or nearby if the wall has been dug since.
		if not _stay_on_surface(ant, terrain):
			return
	var along := minf(distance, ant.hole_distance)
	_crawl(ant, terrain, along)
	ant.hole_distance -= along


# The way the ant's next bite goes, as a unit vector. Unaimed, that is straight
# into the ground, and then straight on for as long as the dig is held. Going by
# the ground alone, each bite would take its direction from the one short piece
# of outline the ant came out on, and a tunnel would wander.
#
# An aim may point anywhere, even up from a floor, where there is only air to
# dig. So the bite goes toward it, but leans at most dig_aim_limit_deg from
# straight into the ground. The ant then stands at the far side of the bite,
# facing further round, and the next one can lean again: over a few bites a
# tunnel bends to any aim, right back on itself if need be.
func _bite_direction(ant: Ant) -> Vector2:
	var into_ground := -ant.normal
	var aim := ant.dig_aim if ant.dig_aim != Vector2.ZERO else ant.dig_direction
	if aim == Vector2.ZERO:
		return into_ground
	aim = aim.normalized()
	if aim.dot(into_ground) >= aim_limit_cos:
		return aim
	# Along the surface, the way the ant faces (the outline keeps the ground on
	# its right). An aim straight out of the ground leans to neither side, so the
	# ant goes the way it faces.
	var forward := into_ground.orthogonal() * ant.facing_sign
	var side := -1.0 if aim.dot(forward) < 0.0 else 1.0
	return into_ground * aim_limit_cos + forward * side * aim_limit_sin


# Keeps the ant on its piece of outline. If the ground under it has changed,
# dug away or never placed, it re-attaches to the nearest surface
# (DESIGN.md §6.1). Returns false only if there is no surface at all.
func _stay_on_surface(ant: Ant, terrain: Terrain) -> bool:
	if ant.is_on_surface():
		var segments := Surface.segments_in(terrain, ant.square)
		if ant.segment_index < segments.size():
			var segment := segments[ant.segment_index]
			var point := segment.closest_point(ant.position)
			if point.distance_to(ant.position) <= ON_SURFACE_TOLERANCE:
				ant.position = point
				ant.normal = segment.normal()
				return true
	var found := Surface.nearest(terrain, ant.position)
	if found.is_empty():
		ant.segment_index = -1
		return false
	_attach(ant, terrain, found)
	return true


# Swings the drawn body toward the surface normal at 90 degrees per
# corner_ease seconds, so a sharp corner takes corner_ease and the small bends
# of a smooth slope are followed almost at once.
func _swing_body(ant: Ant, dt: float) -> void:
	if corner_ease <= 0.0:
		ant.display_normal = ant.normal
		return
	var current := ant.display_normal.angle()
	var difference := angle_difference(current, ant.normal.angle())
	var swing := (PI / 2.0) / corner_ease * dt
	if absf(difference) <= swing:
		ant.display_normal = ant.normal
	else:
		ant.display_normal = Vector2.from_angle(current + signf(difference) * swing)


func _attach(ant: Ant, terrain: Terrain, found: Dictionary) -> void:
	ant.square = found["square"]
	ant.segment_index = found["index"]
	ant.position = found["point"]
	ant.normal = _segment(ant, terrain).normal()


func _segment(ant: Ant, terrain: Terrain) -> Surface.Segment:
	return Surface.segments_in(terrain, ant.square)[ant.segment_index]
