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
#
# An ant that finds its own way goes by a DistanceField instead of a drag
# (follow). It turns, crawls and steps across just as a dragged one does.
#
# All of that is about the nest. Out on the surface, which is seen from above, there
# is no outline to keep to, and an ant walks whichever way it faces (walk).
#
# An ant holds on to whatever it is on, but it can reach across a
# gap no wider than step_across_reach: to a surface that faces it, if the thumb
# turns straight away from the one it is on (_step_across), or over a hole in
# its way (_step_over). And one that hangs from a ceiling lets go of it if the
# thumb pulls straight away from that, and falls, however deep it is (_hangs).
class_name Movement
extends RefCounted

# The keys read from the "movement" and "terrain" sections of tuning.json.
const MOVEMENT_KEYS: Array[String] = ["crawl_speed", "turn_rate", "corner_ease", "perpendicular_deadzone_deg",
	"step_across_reach", "carry_speed_mult", "carry_turn_penalty", "still_held_deg", "loose_dirt_speed", "climb_speed", "lets_go_in", "gravity"]
const TERRAIN_KEYS: Array[String] = ["dig_bite_radius", "dig_bite_overlap", "dig_aim_limit_deg", "stroke_dig_time"]
# THE PLAYER'S BITES. A dig that goes no more up or down than this is one to the side, as the height of its way: that is 25 degrees. It is a gallery if there is a floor within so
# many tiles below the ant, measured so far beside the wall that it is on, where the corner between them is no longer round, and if so much ground is left above it. Each bite of it goes so deep into the wall.
const FLAT_WITHIN := 0.42
const AT_FOOT := 1.25
const FOOT_BESIDE := 0.6
const BELOW_TOP := 0.6
const GALLERY_BITE := 0.9
# Any other bite goes on in line with the last one if its middle is no further from that, in tiles, and its way differs by no more than this, in radians.
# It turns by so much of that difference, because no thumb is quite steady.
const GOES_ON_WITHIN := 1.5
const BENDS_BY := 0.5
const TURNS_BY := 0.35

# How far from its piece of outline an ant may drift, in tiles, and still count
# as on it. Far below anything visible; it absorbs 32-bit float error.
const ON_SURFACE_TOLERANCE := 1e-4
# Most outline pieces one tick may cross. A tick moves well under a tile, so
# this only guards against a broken outline looping forever.
const MAX_PIECES_PER_TICK := 64
# How an ant at the edge of a gap feels for the far side: straight along the
# drag first, then ever lower, in this many steps of this many radians. The far
# edge can lie lower than the near one.
const FEEL_STEPS := 4
const FEEL_STEP := PI / 12.0
# It is only a gap if going round it along the surface is at least this many
# times as far as stepping over it. Down off a ledge and on along the floor
# below is at most 1.41 times as far as the slant, so an ant walks that.
const GAP_RATIO := 1.5
# A surface is a ceiling if its normal points down by at least this much: up to a slope of 60 degrees.
const CEILING := 0.5
# No ant falls faster than this, in tiles a second. They are light, and the air holds them back.
const FASTEST_FALL := 18.0
# How fast it is when it has just let go: as if it had fallen for so many seconds.
const START_OF_FALL := 0.02
# How often an ant in an alarm looks down from a ceiling, in seconds, and how much shorter its way has to be from there, in tiles.
const LOOKS_DOWN_EVERY := 0.25
const WORTH_FALLING := 2.0
# How far behind the far end of a bite to look for ground, in cells, and how finely.
# Undug ground is found within one cell of there.
const LOOK_AHEAD_CELLS := 2.0
const LOOK_AHEAD_STEP := 0.5
# How many strokes of the thumb wait at most until the ant can dig again (Ant.strokes_due).
const MOST_STROKES_DUE := 2
# How far above the ground an ant's body is, in tiles: with that in water it is in the water.
const IN_WATER_AT := 0.15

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
# The widest gap an ant steps across, in tiles. 0 keeps it on its surface.
var step_across_reach: float
# For how long the thumb has to pull an ant away from a ceiling until it lets go, in seconds, or 0 if it never does. And how much faster it
# gets while it falls, in tiles a second for every second.
var lets_go_in := 0.0
var gravity := 1.0
# How much of its crawling speed and of its turn rate an ant has left while it
# carries something, as shares of 1 (DESIGN.md §6.4).
var carry_speed_share: float
var carry_turn_share: float
# How far the thumb may turn after taking an ant into the nest, in radians, and still
# mean "go on in" (World._held_on).
var still_held: float
# How much of its crawling speed an ant has left in loose dirt, and on a stone or a twig, as
# shares of 1.
var loose_dirt_share: float
var climb_share: float
# The same for water. The weather says how much (Weather).
var in_water_share := 1.0
# The same for one that is quite stiff from the cold (Frost), and for one that carries another ant (Snow).
var stiff_share := 1.0
var burden_share := 1.0
# Radius of a dig bite, in tiles.
var dig_bite_radius: float
# How much of a bite's width lies behind the ant's feet, over the hole it came
# out of, as a share from 0 to 1 (_dig).
var dig_bite_overlap: float
# How far an aimed bite may lean from straight into the ground, as the cosine
# and sine of dig_aim_limit_deg (_bite_direction).
var aim_limit_cos: float
var aim_limit_sin: float
# How much digging one stroke of the thumb does, in seconds of steady work (TickInput).
var stroke_dig_time: float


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
	movement.step_across_reach = float(movement_tuning["step_across_reach"])
	movement.lets_go_in = float(movement_tuning["lets_go_in"])
	movement.gravity = float(movement_tuning["gravity"])
	movement.carry_speed_share = float(movement_tuning["carry_speed_mult"])
	var turn_penalty := float(movement_tuning["carry_turn_penalty"])
	movement.carry_turn_share = 1.0 - turn_penalty
	movement.still_held = deg_to_rad(float(movement_tuning["still_held_deg"]))
	movement.loose_dirt_share = float(movement_tuning["loose_dirt_speed"])
	movement.climb_share = float(movement_tuning["climb_speed"])
	var deadzone := float(movement_tuning["perpendicular_deadzone_deg"])
	movement.dig_bite_radius = float(terrain_tuning["dig_bite_radius"])
	movement.dig_bite_overlap = float(terrain_tuning["dig_bite_overlap"])
	var aim_limit := float(terrain_tuning["dig_aim_limit_deg"])
	movement.stroke_dig_time = float(terrain_tuning["stroke_dig_time"])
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
	if movement.lets_go_in < 0.0 or movement.gravity <= 0.0:
		push_error("Movement: lets_go_in must not be negative and gravity must be above 0, got %s and %s." % [movement.lets_go_in, movement.gravity])
		return null
	if movement.step_across_reach < 0.0:
		push_error("Movement: step_across_reach must not be negative, got %s." % movement.step_across_reach)
		return null
	# At no speed, or no turning, an ant that picked something up would never get
	# it home.
	if movement.carry_speed_share <= 0.0 or movement.carry_speed_share > 1.0:
		push_error("Movement: carry_speed_mult must be above 0 and at most 1, got %s." % movement.carry_speed_share)
		return null
	if movement.loose_dirt_share <= 0.0 or movement.loose_dirt_share > 1.0:
		push_error("Movement: loose_dirt_speed must be above 0 and at most 1, got %s." % movement.loose_dirt_share)
		return null
	if movement.climb_share <= 0.0 or movement.climb_share > 1.0:
		push_error("Movement: climb_speed must be above 0 and at most 1, got %s." % movement.climb_share)
		return null
	if movement.still_held < 0.0:
		push_error("Movement: still_held_deg must not be negative, got %s." % float(movement_tuning["still_held_deg"]))
		return null
	if turn_penalty < 0.0 or turn_penalty >= 1.0:
		push_error("Movement: carry_turn_penalty must be from 0 to under 1, got %s." % turn_penalty)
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
	if movement.stroke_dig_time <= 0.0:
		push_error("Movement: stroke_dig_time must be above 0, got %s." % movement.stroke_dig_time)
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
	ant.afloat = false
	_attach(ant, terrain, found)
	ant.display_normal = ant.normal
	# Any hole it was on its way into is somewhere else now, and so is any gap.
	ant.digging = false
	ant.crossing = false
	ant.hole_distance = 0.0
	ant.roll = 0.0
	ant.followed_drag = Vector2.ZERO
	ant.facing_gap_time = 0.0
	return true


# Puts an ant on this place on the outline, one of those that Surface.along() gives, facing on along it or back.
func take_place(ant: Ant, terrain: Terrain, found: Dictionary, faces_forward: bool) -> void:
	ant.digging = false
	ant.crossing = false
	ant.hole_distance = 0.0
	_attach(ant, terrain, found)
	ant.facing_sign = 1 if faces_forward else -1
	ant.heading = 0.0 if faces_forward else PI


# Turns an ant that has just come in over the rim of an opening to face inward.
func face_in(ant: Ant, terrain: Terrain) -> void:
	var goes_in_forward := not Surface.next_segment(terrain, ant.square, _segment(ant, terrain), true).is_empty()
	ant.facing_sign = 1 if goes_in_forward else -1
	ant.heading = 0.0 if goes_in_forward else PI


# Takes an ant off the outline: it is somewhere else now.
func leave(ant: Ant) -> void:
	ant.afloat = false
	ant.segment_index = -1
	ant.digging = false
	ant.crossing = false
	ant.hole_distance = 0.0


# Moves an ant that floats on the water by so much, level, and looking the way that it paddles: to the left if `goes` is below 0, and to the right if it is above.
# While it floats nothing else moves it (Swimming).
func drift(ant: Ant, by: Vector2, goes: float, dt: float) -> void:
	ant.segment_index = -1
	ant.digging = false
	ant.crossing = false
	ant.hole_distance = 0.0
	ant.is_in_dirt = false
	ant.is_in_water = true
	ant.normal = Vector2.UP
	if absf(goes) > 0.05:
		ant.facing_sign = 1 if goes > 0.0 else -1
	_turn(ant, dt)
	_swing_body(ant, dt)
	ant.position += by


# Advances one ant by one tick of `dt` seconds.
#
# Returns what its digging opened this tick: {} if nothing, otherwise {"centre": Vector2,
# "cells": Array[Vector2i]}, the centre of the bite in tiles and the cells that are open
# now. Movement knows nothing of scenes or events; the caller turns this into a TILE_DUG
# event and a pile of spoil.
func step(ant: Ant, terrain: Terrain, dt: float) -> Dictionary:
	if ant.afloat:
		return {}
	ant.digging = false  # Until _dig finds soil to dig this tick.
	_feel_dirt(ant, terrain)
	if ant.crossing or ant.hole_distance > 0.0:
		ant.is_in_dirt = false  # The dirt from its own bite is no hindrance: it rakes that back.
	# How far it can go this tick at full drag.
	var distance := full_speed(ant) * dt
	var was_crossing := ant.crossing
	if ant.crossing:
		# Crossing its hole or a gap, it has nothing underfoot, and is on its way to
		# the wall. It gets there whatever the thumb does, and at full speed.
		distance = _cross(ant, terrain, distance, dt)
	else:
		_stay_on_surface(ant, terrain)
	if not ant.crossing and not ant.is_on_surface():
		return {}
	var intent := ant.move_intent.limit_length(1.0)
	var strength := intent.length()
	var drag := intent / strength if strength > 0.0 else Vector2.ZERO
	if strength > 0.0 and not ant.crossing:
		_choose_direction(ant, terrain, drag)
		ant.hole_distance = 0.0  # Wherever it was going, the drag decides now.
	if strength == 0.0:
		ant.followed_drag = Vector2.ZERO  # The next drag is a new one.
		ant.facing_gap_time = 0.0
		ant.lets_go_for = 0.0
	if strength > 0.0 or not ant.dig_intent:
		ant.dig_direction = Vector2.ZERO  # The next dig starts afresh.
		ant.is_through = false
		ant.strokes_due = 0
	var turned := _turn(ant, dt)
	var dug := {}
	if ant.crossing:
		pass  # Not there yet.
	elif ant.hole_distance > 0.0:
		# Whether or not it is still told to dig: the hole opening is when a thumb
		# is likely to lift, and an ant left half way down the wall would next dig
		# into the wall.
		if turned:
			var along := minf(distance, ant.hole_distance)
			_crawl(ant, terrain, along)
			ant.hole_distance -= along
	elif strength > 0.0:
		if turned and not _step_across(ant, terrain, drag, dt) and not _hangs(ant, terrain, drag, dt):
			_crawl(ant, terrain, distance * strength, drag)
	elif ant.dig_intent and not was_crossing and not ant.is_through:
		# Digging is the standing-still action (DESIGN.md §11.1). An ant that has
		# only just landed has not stood still yet.
		var seconds := dt
		if ant.digs_by_strokes:
			seconds = ant.strokes_due * stroke_dig_time
			ant.strokes_due = 0
		if seconds > 0.0:
			dug = _dig(ant, terrain, seconds)
	_swing_body(ant, dt)
	return dug


# Takes an ant one tick of `dt` seconds along the way `field` shows from wherever
# it is (DESIGN.md §6.3), at full speed. Returns whether it is there: on the piece
# of outline that `field` leads to.
#
# The field has chosen for every piece of outline, so there is no drag to read and
# no gap to feel for. From a piece it does not reach, the ant stays where it is.
#
# `share` is how fast it goes, as a share of its full speed: a worm's head is moved like
# this too (Raids).
func follow(ant: Ant, terrain: Terrain, field: DistanceField, dt: float, share := 1.0) -> bool:
	if ant.afloat:
		return false
	ant.digging = false
	ant.hole_distance = 0.0  # If it has just dug, the field knows how to go on from there.
	_feel_dirt(ant, terrain)
	var distance := full_speed(ant) * share * dt
	if ant.crossing:
		distance = _cross(ant, terrain, distance, dt)
	else:
		_stay_on_surface(ant, terrain)
	if ant.is_on_surface() and ant.roused_left > 0.0 and _drops_in(ant, terrain, field, dt):
		return false
	if ant.is_on_surface():
		var way := field.way_from(ant.square, ant.segment_index)
		if way == DistanceField.Way.ACROSS:
			var landing := field.landing_from(ant.square, ant.segment_index)
			# If there is no wall any more where it would land, it waits until the way has been worked out again.
			if _is_still_there(terrain, landing) and _face_gap(ant, dt):
				# Where the way on from there is another step, it goes on the way it was
				# going, as _place_across() explains.
				landing["facing_sign"] = _facing_along(field.way_from(landing["square"], landing["index"]), -ant.facing_sign)
				_set_off(ant, terrain, landing)
				_cross(ant, terrain, distance)
		elif way != DistanceField.Way.HERE:
			ant.facing_gap_time = 0.0
			ant.facing_sign = _facing_along(way, ant.facing_sign)
			if _turn(ant, dt) and way != DistanceField.Way.NONE:
				_crawl(ant, terrain, distance, Vector2.ZERO, field)
	_swing_body(ant, dt)
	return ant.is_on_surface() and field.way_from(ant.square, ant.segment_index) == DistanceField.Way.HERE


# Takes an ant one tick of `dt` seconds away from where `field` leads, along the outline, as
# fast as it can. Where neither way leads further from there it stays.
func flee(ant: Ant, terrain: Terrain, field: DistanceField, dt: float) -> void:
	if ant.afloat:
		return
	ant.digging = false
	ant.hole_distance = 0.0
	_feel_dirt(ant, terrain)
	var distance := full_speed(ant) * dt
	if ant.crossing:
		_cross(ant, terrain, distance, dt)
	else:
		_stay_on_surface(ant, terrain)
	if not ant.crossing and ant.is_on_surface():
		ant.facing_sign = -_facing_along(field.way_from(ant.square, ant.segment_index), -ant.facing_sign)
		var next := Surface.next_segment(terrain, ant.square, _segment(ant, terrain), ant.facing_sign > 0)
		var is_furthest := not next.is_empty() \
			and field.distance_from(next["square"], next["index"]) < field.distance_from(ant.square, ant.segment_index)
		if _turn(ant, dt) and not is_furthest:
			_crawl(ant, terrain, distance)
	_swing_body(ant, dt)


# Whether an ant has got to the very end of the outline, at the rim of an opening, and faces
# out of the nest.
func is_at_end(ant: Ant, terrain: Terrain) -> bool:
	if not ant.is_on_surface():
		return false
	var segment := _segment(ant, terrain)
	return ant.position == (segment.to if ant.facing_sign > 0 else segment.from) \
		and Surface.next_segment(terrain, ant.square, segment, ant.facing_sign > 0).is_empty()


# Whether an ant stands at the very end of the outline, at the rim of an opening, and
# is told to go on: out of the nest.
func is_going_out(ant: Ant, terrain: Terrain) -> bool:
	if ant.move_intent == Vector2.ZERO or not ant.is_on_surface():
		return false
	if ant.heading != (0.0 if ant.facing_sign > 0 else PI):
		return false  # It is still turning round.
	var segment := _segment(ant, terrain)
	var end := segment.to if ant.facing_sign > 0 else segment.from
	return ant.position == end and Surface.next_segment(terrain, ant.square, segment, ant.facing_sign > 0).is_empty()


# An ant that stays just where it is, such as one that bites another, keeps hold of the wall: if that has been dug away below it, it takes the nearest.
func keep_hold(ant: Ant, terrain: Terrain) -> void:
	if not ant.crossing and not ant.afloat:
		_stay_on_surface(ant, terrain)


# Takes an ant that is in no hurry one tick of `dt` seconds along the outline, the
# way it faces, at `share` of its full speed; at 0 it stays where it is. Where the
# outline ends, at the rim of an opening, it turns round.
func amble(ant: Ant, terrain: Terrain, share: float, dt: float) -> void:
	if ant.afloat:
		return
	ant.digging = false
	_feel_dirt(ant, terrain)
	if ant.crossing:
		# It was on its way over a gap when it stopped being in a hurry.
		_cross(ant, terrain, full_speed(ant) * dt, dt)
	else:
		_stay_on_surface(ant, terrain)
	if not ant.crossing and ant.is_on_surface() and _turn(ant, dt) and share > 0.0:
		var before := ant.position
		var distance := full_speed(ant) * share * dt
		_crawl(ant, terrain, distance)
		ant.stride_left -= distance
		if ant.position == before:
			ant.facing_sign = -ant.facing_sign
	_swing_body(ant, dt)


# Takes an ant one tick of `dt` seconds across open ground: it swings round to its
# wanted_bearing at turn_rate, and walks the way it faces at `share` of its full
# speed. So it goes round in a curve rather than turning on the spot. Up a stone, a twig or a heap
# of earth it climbs, which takes longer.
func walk(ant: Ant, share: float, dt: float, ground: SurfaceSim = null) -> void:
	ant.is_in_dirt = false
	ant.is_in_water = false
	ant.bearing = wrapf(rotate_toward(ant.bearing, ant.wanted_bearing, _turn_rate(ant) * dt), -PI, PI)
	var way := Vector2.from_angle(ant.bearing)
	var rise := ground.rise(ant.position, way) if ground != null else 0.0
	ant.is_climbing = rise != 0.0
	var distance := full_speed(ant) * share * dt * (climbing_speed(rise) if rise != 0.0 else 1.0) * (ground.pace_at(ant.position) if ground != null else 1.0) * ant.rushes
	ant.position += way * distance
	ant.stride_left -= distance


# How fast an ant gets on over the ground where it goes up by `rise` tiles for every tile ahead, or
# down if that is below 0, as a share of its speed on level ground. The steeper it is the longer
# is the way along the slope, whether up or down. And uphill it is slower as well: at climb_speed
# if it went straight up. Real desert ants run slowest on steep ways up, and downhill they keep
# their speed (DESIGN.md §10.1).
func climbing_speed(rise: float) -> float:
	var ahead := 1.0 / sqrt(1.0 + rise * rise)
	return ahead * lerpf(1.0, climb_share, maxf(rise, 0.0) * ahead)


# How far an ant could crawl in the time it takes to face a gap, in tiles: what
# stepping across costs it on top of the gap itself. DistanceField weighs that
# against going round.
func step_cost() -> float:
	return PI / 2.0 / turn_rate * crawl_speed


# How fast an ant is that is stiff from the cold (Frost, Snow), as a share of its usual speed. Whoever gives up after a while has to count that time by
# this too: in a frozen nest one nurse after the other turned back before she got to the queen, who starved beside a full store.
func quickness(ant: Ant) -> float:
	return lerpf(1.0, stiff_share, ant.chill)


# How fast this ant crawls at full drag, and turns, with what it is carrying.
func full_speed(ant: Ant) -> float:
	return crawl_speed * (carry_speed_share if ant.carried != Ant.Carried.NOTHING else 1.0) \
		* (loose_dirt_share if ant.is_in_dirt else 1.0) * (in_water_share if ant.is_in_water else 1.0) * ant.vigour \
		* quickness(ant) * (burden_share if ant.burden != null else 1.0) * ant.held_share


# Whether loose dirt fills the way where the ant is now, or water.
func _feel_dirt(ant: Ant, terrain: Terrain) -> void:
	ant.is_in_water = terrain.is_wet(terrain.cell_at(ant.position + ant.normal * IN_WATER_AT))
	ant.is_in_dirt = ant.is_on_surface() and OutlineGraph.is_loose(terrain, ant.square, ant.segment_index)


func _turn_rate(ant: Ant) -> float:
	return turn_rate * (carry_turn_share if ant.carried != Ant.Carried.NOTHING else 1.0)


# The facing_sign that goes this way along the outline, or `otherwise` for a way
# that does not go along it.
func _facing_along(way: DistanceField.Way, otherwise: int) -> int:
	if way == DistanceField.Way.FORWARD:
		return 1
	if way == DistanceField.Way.BACKWARD:
		return -1
	return otherwise


# Faces the ant whichever way along the surface agrees with the drag. A drag
# nearly perpendicular to the surface agrees with neither, so the ant keeps
# going the way it was going: drag right into a wall and it climbs; drag up a
# wall and it carries on across the ceiling.
func _choose_direction(ant: Ant, terrain: Terrain, direction: Vector2) -> void:
	var segment := _segment(ant, terrain)
	var agreed := _agreement(direction, segment)
	if agreed != 0:
		ant.facing_sign = agreed
	if absf(direction.dot(segment.direction())) >= Surface.ALONG:
		ant.followed_drag = direction
		ant.followed_normal = ant.normal


# Which way along a piece of outline a drag goes: 1 or -1, as facing_sign, or 0
# if it is too near perpendicular to say.
func _agreement(drag: Vector2, segment: Surface.Segment) -> int:
	var alignment := drag.dot(segment.direction())
	if absf(alignment) <= keep_going_below:
		return 0
	return 1 if alignment > 0.0 else -1


# Turns the ant toward its facing. Returns true only if it was already fully
# round at the start of the tick: a tick spent turning is not spent crawling,
# so reversing reads as turning on the spot, not sliding.
func _turn(ant: Ant, dt: float) -> bool:
	var target := 0.0 if ant.facing_sign > 0 else PI
	if ant.heading == target:
		return true
	ant.heading = move_toward(ant.heading, target, _turn_rate(ant) * dt)
	return false


# Slides the ant `distance` tiles along the outline, from piece to piece. At a
# corner the next piece simply has a different normal; the ant never stops
# there (the drawn body catches up in _swing_body).
#
# `drag` is the way it is being dragged, if it is. Where the surface turns away
# from that, or back against it, there may be a gap to step over.
#
# `field` is what it is following, if it is. It goes no further than the first
# piece from which that leads another way, even mid-tick: running on past the
# place to step across, it would only turn round and run past it again.
#
# Where loose dirt begins only the player's ant goes on, and one that digs (DESIGN.md §4.3).
func _crawl(ant: Ant, terrain: Terrain, distance: float, drag := Vector2.ZERO, field: DistanceField = null) -> void:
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
		if not ant.is_steered and ant.state != Ant.State.DIGGING and not ant.is_in_dirt and OutlineGraph.is_loose(terrain, next["square"], next["index"]):
			return
		ant.square = next["square"]
		ant.segment_index = next["index"]
		var onto := _segment(ant, terrain)
		ant.normal = onto.normal()
		if field != null and _facing_along(field.way_from(ant.square, ant.segment_index), 0) != ant.facing_sign:
			return
		var agreed := _agreement(drag, segment) * ant.facing_sign
		var agrees := _agreement(drag, onto) * ant.facing_sign
		if agrees < agreed and drag.dot(ant.normal) > 0.0 and _step_over(ant, terrain, drag, agrees < 0):
			_cross(ant, terrain, distance)
			return
		if agrees < 0 and ant.normal.y >= CEILING and drag.y > 0.0 and _let_go(ant, terrain):
			return  # The lowest place of the ceiling: from here on it would go up again.


# Steps over a gap in the ant's way (DESIGN.md §6.1). The surface has just turned
# away from the drag, as at the edge of a hole, or, if `is_against`, right back
# against it. Returns whether the ant has set off.
#
# If the surface goes on along the drag on the far side, within reach, the ant
# goes straight there. If not, it is a bend, and the ant follows its surface
# round. Only where that would turn it back does it step across to whatever
# faces it there.
func _step_over(ant: Ant, terrain: Terrain, drag: Vector2, is_against: bool) -> bool:
	var spot := _place_over(ant, terrain, drag, is_against)
	if spot.is_empty() and is_against:
		var far_side := _facing_side(ant, terrain, drag)
		if not far_side.is_empty():
			spot = _place_across(ant, terrain, drag, far_side)
	if spot.is_empty():
		return false
	_set_off(ant, terrain, spot)
	return true


# Steps across to a surface that faces the ant's, if the drag points straight
# away from the one it is on (DESIGN.md §6.1). Returns whether that is what the
# ant is doing this tick: turning to face the gap, or setting off.
func _step_across(ant: Ant, terrain: Terrain, drag: Vector2, dt: float) -> bool:
	var far_side := {}
	var points_away := drag.dot(ant.normal) > 0.0 and _agreement(drag, _segment(ant, terrain)) == 0
	if points_away and _thumb_turned(ant, drag):
		far_side = _facing_side(ant, terrain, drag)
	if far_side.is_empty():
		ant.facing_gap_time = 0.0
		return false
	if _face_gap(ant, dt):
		_set_off(ant, terrain, _place_across(ant, terrain, drag, far_side))
		_cross(ant, terrain, full_speed(ant) * dt)
	return true


# An ant that hangs from a ceiling, and is pulled straight away from that, holds still for a moment and lets go (DESIGN.md §6.1). Unlike
# for a step across it does not matter whether the thumb has turned there or the surface has, as at the end of a wall that one climbs down:
# down is down. Returns whether that is what it is doing this tick.
func _hangs(ant: Ant, terrain: Terrain, drag: Vector2, dt: float) -> bool:
	if lets_go_in <= 0.0 or ant.normal.y < CEILING or drag.dot(ant.normal) <= 0.0 or _agreement(drag, _segment(ant, terrain)) != 0:
		ant.lets_go_for = 0.0
		return false
	ant.lets_go_for += dt
	return ant.lets_go_for < lets_go_in or _let_go(ant, terrain)


# The ant falls straight down, onto whatever is there. Returns whether there is anything: at the rim of an opening there may be none.
func _let_go(ant: Ant, terrain: Terrain) -> bool:
	if lets_go_in <= 0.0:
		return false
	var below := Surface.first_hit(terrain, ant.position, Vector2.DOWN, terrain.height_tiles())
	if below.is_empty():
		return false
	ant.lets_go_for = 0.0
	below["facing_sign"] = -ant.facing_sign  # It goes on the way it was going.
	_set_off(ant, terrain, below)
	ant.fall_speed = gravity * START_OF_FALL
	return true


# An ant that runs because of the alarm lets go of a ceiling as well, if that saves it a good part of its way. It looks down now and then.
# Returns whether it has let go.
func _drops_in(ant: Ant, terrain: Terrain, field: DistanceField, dt: float) -> bool:
	if lets_go_in <= 0.0 or ant.normal.y < CEILING:
		ant.lets_go_for = 0.0
		return false
	ant.lets_go_for += dt
	if ant.lets_go_for < LOOKS_DOWN_EVERY:
		return false
	ant.lets_go_for = 0.0
	var below := Surface.first_hit(terrain, ant.position, Vector2.DOWN, terrain.height_tiles())
	if below.is_empty() or field.distance_from(below["square"], below["index"]) > field.distance_from(ant.square, ant.segment_index) - WORTH_FALLING:
		return false
	below["facing_sign"] = _facing_along(field.way_from(below["square"], below["index"]), -ant.facing_sign)
	_set_off(ant, terrain, below)
	ant.fall_speed = gravity * START_OF_FALL
	return true


# Turns an ant toward a gap it is about to step across. Returns whether it now
# faces it.
#
# Facing the gap is a quarter turn, and a tick spent turning is not spent
# crawling (_turn). So a thumb that only sweeps past on its way round, to send
# the ant back, does not send it across.
func _face_gap(ant: Ant, dt: float) -> bool:
	ant.facing_gap_time += dt
	return ant.facing_gap_time * _turn_rate(ant) >= PI / 2.0


# Whether a drag that points away from the ant's surface does so because the
# thumb turned, or has just landed. If instead the surface has turned under a
# steady drag, at a bend, the ant keeps going round it as at any corner. Both may
# have turned a little since the drag last ran along the surface, so it goes by
# which turned further.
func _thumb_turned(ant: Ant, drag: Vector2) -> bool:
	if ant.followed_drag == Vector2.ZERO:
		return true
	return absf(ant.followed_drag.angle_to(drag)) > absf(ant.followed_normal.angle_to(ant.normal))


# Where an ant at the edge of a gap can step over to, to go on along the drag:
# a place as Surface.nearest() returns one, with the "facing_sign" that goes on
# from there. {} if there is none, or if it is as well to walk round.
func _place_over(ant: Ant, terrain: Terrain, drag: Vector2, is_against: bool) -> Dictionary:
	var down := _segment(ant, terrain).direction() * ant.facing_sign
	var lower := FEEL_STEP if drag.cross(down) > 0.0 else -FEEL_STEP
	for i in range(FEEL_STEPS + 1):
		var feeler := drag.rotated(lower * i)
		if feeler.dot(ant.normal) <= 0.0:
			break  # Down to the ground it stands on.
		var far_side := Surface.first_hit(terrain, ant.position, feeler, step_across_reach)
		var spot := {} if far_side.is_empty() else _way_on(ant, terrain, far_side, drag)
		if spot.is_empty():
			continue
		# An ant that would turn back cannot walk there, however near it is.
		var gap := ant.position.distance_to(spot["point"])
		if not is_against and _is_walk(ant, terrain, spot, gap * GAP_RATIO):
			break
		return spot
	return {}


# Whether following the surface takes the ant to `spot` within `length` tiles.
func _is_walk(ant: Ant, terrain: Terrain, spot: Dictionary, length: float) -> bool:
	var way := Surface.way_to(terrain, spot, ant.position, length, spot["facing_sign"] > 0)
	return way["distance"] <= ON_SURFACE_TOLERANCE


# The place straight ahead along the drag, if it is on a surface that faces the
# ant's and is within reach, as Surface.first_hit() returns one. Otherwise {}.
func _facing_side(ant: Ant, terrain: Terrain, drag: Vector2) -> Dictionary:
	var far_side := Surface.first_hit(terrain, ant.position, drag, step_across_reach)
	if far_side.is_empty() or ant.normal.dot(_piece(terrain, far_side).normal()) >= 0.0:
		return {}
	return far_side


# Where an ant lands that steps straight across to `far_side`, which
# _facing_side() found, as _place_over() returns one.
func _place_across(ant: Ant, terrain: Terrain, drag: Vector2, far_side: Dictionary) -> Dictionary:
	var spot := _way_on(ant, terrain, far_side, drag)
	if not spot.is_empty():
		return spot
	# Nothing there runs on along the drag, so it goes on the way it was going,
	# which on a surface that faces its own is the other way along the outline,
	# unless the drag leans enough to choose.
	var agreed := _agreement(drag, _piece(terrain, far_side))
	far_side["facing_sign"] = agreed if agreed != 0 else -ant.facing_sign
	return far_side


# Where the surface on the far side of a gap runs on along the drag: the nearest
# such place to `far_side` that is within reach, as _place_over() returns one.
# {} if there is none.
func _way_on(ant: Ant, terrain: Terrain, far_side: Dictionary, drag: Vector2) -> Dictionary:
	var best := {}
	for facing_sign: int in [1, -1]:
		var spot := Surface.where_it_runs(terrain, far_side, drag, step_across_reach, facing_sign > 0)
		if spot.is_empty() or ant.position.distance_to(spot["point"]) > step_across_reach:
			continue
		if best.is_empty() or spot["distance"] < best["distance"]:
			best = spot
			best["facing_sign"] = facing_sign
	return best


# Sends the ant straight across a gap to `spot`, one that _place_over() or
# _place_across() found.
func _set_off(ant: Ant, terrain: Terrain, spot: Dictionary) -> void:
	ant.crossing = true
	ant.landing = spot["point"]
	ant.segment_index = -1
	ant.facing_gap_time = 0.0
	if spot["facing_sign"] == ant.facing_sign:
		# The ground stays on the same side of it, so it goes nose first, as if on a
		# floor that ran straight across. Over a hole that keeps it level.
		var along := ant.position.direction_to(ant.landing) * ant.facing_sign
		ant.normal = Vector2(along.y, -along.x)
	else:
		# The ground is on its other side there, so it rolls over on the way. Seen
		# from the surface it is making for, it now stands upside down and faces the
		# other way along the outline: said like that, it looks just as it did.
		ant.facing_sign = spot["facing_sign"]
		ant.heading = PI - ant.heading
		ant.display_normal = -ant.display_normal
		ant.roll = PI - ant.roll
		ant.normal = _piece(terrain, spot).normal()


# Takes a bite out of the ground under the ant's feet: a disc reaching into the
# ground along the normal, or toward the aim if there is one. Unaimed, standing
# on a floor digs down; on a wall, sideways. Returns {} unless the bite opened
# cells this tick, then the bite as step() describes it.
#
# dig_bite_overlap of the disc's width lies behind the ant's feet, so each bite
# overlaps the hole the last one left. Discs that only touched would make a
# tunnel pinched in at every join, like a string of beads.
#
# `seconds` is how much work it does on this tick: as much as so long a time of digging
# steadily.
#
# Until v0.11 that was all, and what came of it "looks like worm bites": each disc lay wherever the feet happened to be. Now a dig to the side goes on at the
# level of the floor, as high as the chambers of the workers and as flat as those (Digging). And any other goes on in line with the bite before.
func _dig(ant: Ant, terrain: Terrain, seconds: float) -> Dictionary:
	var direction := _bite_direction(ant)
	var is_aimed := ant.dig_aim != Vector2.ZERO
	var floor_y := _floor_at_foot(ant, terrain) if is_aimed and absf(direction.y) <= FLAT_WITHIN else INF
	if floor_y < INF and floor_y - Digging.CHAMBER_RADIUS * 2.0 > BELOW_TOP:
		return _dig_gallery(ant, terrain, seconds, signf(direction.x), floor_y)
	var centre := ant.position + direction * dig_bite_radius * (1.0 - 2.0 * dig_bite_overlap)
	var goes_on := ant.last_bite.distance_to(centre) <= GOES_ON_WITHIN and absf(ant.last_way.angle_to(direction)) <= BENDS_BY
	if goes_on and is_aimed:
		direction = ant.last_way.slerp(direction, TURNS_BY)
		centre = ant.last_bite + direction * maxf((centre - ant.last_bite).dot(direction), dig_bite_radius * 0.5)
	# A bite may come out through the top of the ground, but only on its way up.
	# Otherwise a new dig from the rim of an opening would go sideways, and scrape
	# a trench along the top.
	if centre.y < dig_bite_radius and direction.y > -Surface.ALONG:
		return {}
	var opened := dig_at(ant, terrain, centre, dig_bite_radius, direction, seconds, INF, ant.last_bite if goes_on else Vector2.INF)
	if opened.is_empty():
		return {}
	ant.dig_direction = direction
	ant.last_bite = centre
	ant.last_way = direction
	ant.is_through = _is_open_ahead(terrain, centre, direction)
	return {"centre": centre, "cells": opened}


# A bite out of the wall to one side, with a floor that goes on where the one that the ant has come from ends.
func _dig_gallery(ant: Ant, terrain: Terrain, seconds: float, side: float, floor_y: float) -> Dictionary:
	var direction := Vector2(side, 0.0)
	var radius := Digging.CHAMBER_RADIUS * Digging.BITE_ACROSS
	var centre := Vector2(ant.position.x + side * (GALLERY_BITE - radius), floor_y - Digging.CHAMBER_RADIUS)
	var opened := dig_at(ant, terrain, centre, radius, direction, seconds, Digging.CHAMBER_RADIUS)
	if opened.is_empty():
		return {}
	ant.dig_direction = direction
	ant.last_bite = centre
	ant.last_way = direction
	ant.is_through = _is_open_ahead(terrain, centre + direction * (radius - dig_bite_radius), direction)
	return {"centre": centre, "cells": opened}


# How deep down the floor is below an ant that digs into a wall, or INF if it is up on the wall and not at its foot.
func _floor_at_foot(ant: Ant, terrain: Terrain) -> float:
	var deeper := 0.5 / terrain.cells_per_tile
	var beside := ant.position + Vector2(ant.normal.x, 0.0) * FOOT_BESIDE + Vector2(0.0, minf(ant.normal.y, 0.0)) * FOOT_BESIDE
	var down := 0.0
	while down <= AT_FOOT:
		if terrain.is_solid(terrain.cell_at(beside + Vector2(0.0, down))):
			# At the top of the cell that it has come to.
			return floorf((beside.y + down) * terrain.cells_per_tile) / terrain.cells_per_tile
		down += deeper
	return INF


# Digs at a bite around `centre` that goes this way, for `seconds`. Returns the cells
# that this has opened: none until the bite opens, and then all of them. ant.digging says
# whether there was anything left to dig. A flat bite goes only half_height up and down.
# If the bite goes on from another one the wall between them is smoothed as well.
func dig_at(ant: Ant, terrain: Terrain, centre: Vector2, radius: float, direction: Vector2, seconds: float,
		half_height := INF, goes_on_from := Vector2.INF) -> Array[Vector2i]:
	# Asked before the bite is applied, because that may leave no soil in it.
	ant.digging = not terrain.soil_within(centre, radius, half_height).is_empty()
	ant.bite_centre = centre
	var opened := terrain.apply_bite(centre, radius, seconds, half_height)
	if opened.is_empty():
		return opened
	if goes_on_from.is_finite():
		opened.append_array(terrain.smooth_between(goes_on_from, centre, radius))
	# The ant goes down into its own hole: to the surface nearest the far side of
	# the bite rather than nearest where it stood, which would be the hole's rim.
	# That is what turns held digging into a tunnel, not a crater.
	var far_end := Surface.nearest(terrain, centre + direction * radius)
	if not far_end.is_empty():
		# It gets there along the wall behind it, because going on the way it
		# faces takes it down that one head first. The wall reaches at most half
		# way round the bite.
		var wall := Surface.way_to(terrain, far_end, ant.position, PI * radius, ant.facing_sign > 0)
		ant.crossing = true
		ant.landing = wall["point"]
		ant.hole_distance = wall["to_go"]
		ant.segment_index = -1
		# The body starts turning to the wall as it reaches for it.
		ant.normal = _piece(terrain, wall).normal()
	return opened


# Whether a bite that has just opened leads out into the open: a chamber, a tunnel or
# the outside. That is so if there is no ground right behind its far end.
#
# An ant that went on digging from there would dig into whatever it had come to stand
# on, which is the roof or the end wall of that chamber: sideways, or back up again.
#
# Asked of the smoothed ground that ants crawl on (Terrain.density_at), not of single
# cells: what is left of a wall one cell thick is no ground to them.
func _is_open_ahead(terrain: Terrain, centre: Vector2, direction: Vector2) -> bool:
	var cells := 0.0
	while cells <= LOOK_AHEAD_CELLS:
		var spot := centre + direction * (dig_bite_radius + cells / terrain.cells_per_tile)
		if terrain.density_at(terrain.cell_at(spot)) > Surface.LEVEL:
			return false
		cells += LOOK_AHEAD_STEP
	return true


# Takes an ant `distance` tiles further across a gap, or into the hole it has
# just dug: straight across to the wall it is making for. Returns how much of the
# distance is left once it is there. One that falls goes as far as it falls in `dt` seconds.
func _cross(ant: Ant, terrain: Terrain, distance: float, dt := 0.0) -> float:
	var gap := ant.position.distance_to(ant.landing)
	var falls := ant.fall_speed > 0.0
	if falls:
		ant.fall_speed = minf(ant.fall_speed + gravity * dt, FASTEST_FALL)
		distance = ant.fall_speed * dt
	if distance < gap:
		ant.position = ant.position.move_toward(ant.landing, distance)
		return 0.0
	ant.position = ant.landing
	ant.crossing = false
	# Attaches it there, or nearby if the wall has been dug since.
	_stay_on_surface(ant, terrain)
	if falls:
		ant.fall_speed = 0.0
		return 0.0  # It lands, and that is it for this tick.
	return distance - gap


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
# of a smooth slope are followed almost at once. An ant that rolls over on its
# way across a gap does that at the same rate.
func _swing_body(ant: Ant, dt: float) -> void:
	if corner_ease <= 0.0:
		ant.display_normal = ant.normal
		ant.roll = 0.0
		return
	var current := ant.display_normal.angle()
	var difference := angle_difference(current, ant.normal.angle())
	var swing := (PI / 2.0) / corner_ease * dt
	ant.roll = move_toward(ant.roll, 0.0, swing)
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


# Whether a place on the outline is one now. The ground may have changed since somebody noted it.
func _is_still_there(terrain: Terrain, spot: Dictionary) -> bool:
	return spot["index"] < Surface.segments_in(terrain, spot["square"]).size()


# The piece of outline that a place lies on, as Surface.nearest() returns one.
func _piece(terrain: Terrain, spot: Dictionary) -> Surface.Segment:
	return Surface.segments_in(terrain, spot["square"])[spot["index"]]
