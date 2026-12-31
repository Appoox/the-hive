# game/world_driver.gd
# Runs the simulation (DESIGN.md §3.1): owns the World, ticks it once per
# physics tick, and hands its events on once per frame (CLAUDE.md hard rule 2).
#
# It is on the presentation side of the boundary, so sim/ never touches a
# Node. It is a node of its own rather than part of the nest's view because the
# world keeps ticking while the surface is on screen: both scenes tick every tick,
# whichever one is shown (§3.1).
class_name WorldDriver
extends Node

# Every event the World reported since the last frame, oldest first. The nest's
# view listens, to redraw dug ground.
signal events_drained(events: Array[SimEvent])
# The World has just ticked. For showing state that changes on every tick, such
# as soil coming loose under a dig: it is read straight from the sim, not
# reported as events.
signal ticked
# The world goes faster or slower from now on, or has stopped, or goes on.
signal speed_changed
# The player has gone over to other land (Kin), or has come back. Whoever shows the World has to
# begin again with that one: `world` stays the old one.
signal gone_over
# It has gone into another nest on its land, one of its own colony or that of the rivals, or out of that. `world` is the one that steers it from now on.
signal nest_changed
# Others live now where the rivals were (Rivals).
signal others_have_settled

# The fastest speed at which ants are still drawn gliding from where they were to
# where they are. Beyond it they get too far in one step: the straight line
# between the two places leads through the soil.
const FASTEST_BLENDED := 4
# However fast the world should go, it stops ticking for this frame after so long.
# What is left of the frame goes to drawing. Without this a slow phone would fall
# further behind with every step, until it froze.
#
# Until v0.14 it was so long for every physics step, and the longer a frame takes the more
# of those the engine puts into the next, up to eight. So a colony that was to go 20 times as fast
# was drawn three times a second, and came no further for it.
const LONGEST_STEP_USEC := 30_000

# All the colonies there are, and the one where the player is.
var kin: Kin
var world: World
# What the possessed ant is told to do on every tick. ThumbInput
# (game/input/thumb_input.gd) replaces it whenever the thumb changes what it
# says; until a thumb lands it is empty, and the ant stands still. While the whole
# colony is watched, the owning view says that the player is away (TickInput.away).
var input := TickInput.new()
# Whether a finger holds the button for taking up and putting down (DeedButton), and whether
# it has landed there since the last tick. A quick tap can be over before the next one.
var _is_acting := false
var _has_acted := false
# Whether the button for alarm has been tapped since the last tick, and the one that sends a
# worm (tools/colony_overlay.gd).
var _is_alarm_due := false
var _is_going_on := false
var _is_worm_due := false
var _is_rain_due := false
var _is_season_due := false
var _is_queen_due := false
var _is_scout_due := false
var _is_raid_due := false
# Whether the button with the wings has been tapped since then (WingsButton).
var _is_flight_due := false
# How many strokes the thumb has made since the last tick, if it digs by strokes.
var _strokes := 0
var _tugs := 0
# The land that the player was on when this began to show it.
var _lives_on: World
# And the rivals that it shows.
var _their_world: World
# Whether a tick has been begun in this very frame, how many frames ago that was, and how long all of it has taken so far, in microseconds.
var _has_just_begun := false
var _frames_ago := 0
var _spent := 0
# In which frame it last went faster than the game does, and how long it has ticked in that so far, in microseconds.
var _fast_frame := -1
var _fast_usec := 0
# And how far it has gone round in an arc on a leaf, in radians.
var _arc := 0.0
# Whether the world ticks at all. False when the engine's physics tick rate is
# not the World's tick_hz; see start().
var ticking := false
# How many ticks the world makes in the time of one. 0 is a pause (DESIGN.md §11.1), and
# apart from that it is always 1 in the game; the debug tools make a colony live faster
# (§12).
var speed := 1:
	set(new_speed):
		if new_speed == 0 and speed > 0:
			_speed_before_pause = speed
			_paused_at = Engine.get_physics_interpolation_fraction()
			_is_held = true
		speed = new_speed
		speed_changed.emit()
# How long one tick takes to work out, in milliseconds, averaged over the last
# few steps. Shown by the debug tools.
var tick_msec := 0.0

# Each ant's pose as it was just before the latest tick, by ant id. drawn_pose
# blends from these to the ants' current state (§3.1).
var _previous_poses: Dictionary[int, AntPose] = {}
# How fast it went before it was paused, and how far between two ticks the ants were
# drawn then. They stay just there until the first tick after the pause.
var _speed_before_pause := 1
var _paused_at := 0.0
var _is_held := false


# Builds the World from the parsed nest map and the whole parsed tuning.json. Returns
# false if the World cannot be built; it has already reported why.
#
# If the engine's physics tick rate is not the World's tick_hz, this reports an
# error and the world never ticks. The ant stays frozen rather than running at
# the wrong speed, where feel would be tuned against the wrong numbers. The
# rate is a project setting (DESIGN.md §2.6); game/ checks it here because the
# sim knows nothing of the engine.
#
# `whats_in` is what the player has chosen to be in this game (Choice), or null for everything.
func start(nest_map: Dictionary, tuning: Dictionary, whats_in: Choice = null, is_small := false) -> bool:
	return _run(Kin.begin(nest_map, tuning, whats_in, is_small))


# The nest that the player's ant belongs to. While the ant is in the nest of the rivals `world` is theirs.
var home: World:
	get: return kin.home()


# The first nest of the colony on the land where the player is. All that lies and grows out there belongs to that one, and so do the weather and the snow.
var land: World:
	get: return kin.worlds[kin.here]


# Whether the player's ant is in the nest of the rivals now.
func is_abroad() -> bool:
	return kin.is_abroad()


# The other colony on the land where the player is, or null.
func rivals() -> Rivals:
	return kin.rivals if kin != null and kin.here == 0 else null


# Goes on with a family that was kept (ColonyFile), with the numbers of today's tuning.json.
func take_up(kept: Kin, tuning: Dictionary) -> bool:
	kept.retune(tuning)
	return _run(kept)


func _run(family: Kin) -> bool:
	if family == null:
		return false
	kin = family
	world = kin.world()
	_lives_on = land
	_their_world = kin.rivals.world if kin.rivals != null else null
	ticking = Engine.physics_ticks_per_second == world.tick_hz
	if not ticking:
		push_error(("WorldDriver: the engine runs %d physics ticks per second but tuning.json's"
			+ " sim.tick_hz is %d, so the world will not tick. Set Project Settings > Physics >"
			+ " Common > Physics Ticks per Second to %d (DESIGN.md §2.6).")
			% [Engine.physics_ticks_per_second, world.tick_hz, world.tick_hz])
	return true


# Gives the World new tuning while it runs, for the tuning overlay
# (tools/tuning_overlay.gd). Returns false if the World refused it, and then
# nothing has changed; it has already reported why.
#
# Events still waiting are handed on first. They were reported under the old
# values, and showing them goes by the values in force: dug ground is redrawn as
# far out as the World's dig_bite_radius.
func retune(tuning: Dictionary) -> bool:
	_hand_on_events()
	return kin.retune(tuning)


# Stops the world, or lets it go on as fast as before.
func toggle_pause() -> void:
	speed = _speed_before_pause if speed == 0 else 0


# Goes as fast as the game does from now on, or from the end of a pause.
func go_at_game_speed() -> void:
	_speed_before_pause = 1
	if speed > 0:
		speed = 1


# The finger on the button for taking up and putting down has landed or lifted.
func act(is_held: bool) -> void:
	_is_acting = is_held
	_has_acted = _has_acted or is_held


# The thumb has made a stroke into the ground (ThumbInput).
func stroke() -> void:
	_strokes += 1


# It has been jerked to or fro while strangers have hold of the ant.
func tug() -> void:
	_tugs += 1


# It has gone so much further round on a leaf, in radians.
func arc(turned: float) -> void:
	_arc += turned


func raise_alarm() -> void:
	_is_alarm_due = true


# The player goes on as the ant that CasteButton shows.
func go_on() -> void:
	_is_going_on = true


# The player goes on as the young queen who waits on the hill.
func fly() -> void:
	_is_flight_due = true


func send_worm() -> void:
	_is_worm_due = true


func send_rain() -> void:
	_is_rain_due = true


func send_season() -> void:
	_is_season_due = true


func send_queen() -> void:
	_is_queen_due = true


func send_scout() -> void:
	_is_scout_due = true


func send_raid() -> void:
	_is_raid_due = true


# What the ant is told on the next tick: what the thumb says, and the buttons. Always a new
# one, so that each stays a record of what the ant was told.
func _next_input() -> TickInput:
	var next := TickInput.new(input.move, input.dig, input.aim)
	next.is_away = input.is_away
	next.strokes = input.strokes if input.strokes == TickInput.STEADILY else _strokes
	_strokes = 0
	next.tugs = _tugs
	_tugs = 0
	next.arc = _arc
	_arc = 0.0
	next.act = _is_acting or _has_acted
	next.alarm = _is_alarm_due
	next.go_on = _is_going_on
	next.send_worm = _is_worm_due
	next.send_rain = _is_rain_due
	next.send_season = _is_season_due
	next.send_queen = _is_queen_due
	next.send_scout = _is_scout_due
	next.send_raid = _is_raid_due
	next.fly = _is_flight_due
	_has_acted = false
	_is_alarm_due = false
	_is_going_on = false
	_is_worm_due = false
	_is_rain_due = false
	_is_season_due = false
	_is_queen_due = false
	_is_scout_due = false
	_is_raid_due = false
	_is_flight_due = false
	return next


# How far this frame is on its way from the last tick to the next, from 0 to 1, for whoever
# draws something that moves.
func blend() -> float:
	if speed > FASTEST_BLENDED:
		return 1.0
	return _paused_at if _is_held else Engine.get_physics_interpolation_fraction()


# The player's ant, or null while there is no worker alive.
func possessed_ant() -> Ant:
	return world.find_ant(world.possessed_id)


# An ant as drawn this frame: blended from its pose just before the latest
# tick to its pose now, by how far this frame is through the next tick. The
# drawing runs one tick behind the sim in exchange for smooth motion at any
# frame rate (DESIGN.md §3.1).
#
# It is here, next to the poses it needs, because the ant's renderer and the
# camera must agree to the pixel on where the ant is.
func drawn_pose(ant: Ant) -> AntPose:
	var current := AntPose.of(ant)
	var previous: AntPose = _previous_poses.get(ant.id)
	if previous == null:
		return current  # No tick since it appeared, or the world is too fast.
	if previous.scene_id != current.scene_id:
		return current  # It has just gone through the entrance. There is no way between.
	return previous.blended_to(current, _paused_at if _is_held else Engine.get_physics_interpolation_fraction())


# Godot's delta is not passed on: the sim always advances by its own fixed
# tick_seconds, never by a variable delta (DESIGN.md §3.2).
func _physics_process(_delta: float) -> void:
	if not ticking or speed == 0:
		return
	if kin.is_in_tick():
		# There were too few frames for all of the last tick.
		var from := Time.get_ticks_usec()
		kin.finish_tick()
		_spent += Time.get_ticks_usec() - from
		_count_tick()
	_look_where_they_are()
	if not ticking:
		return
	# Copied before the tick, so drawn_pose can blend from the tick before. After a pause
	# that is from where the ants have been drawn all the while, or they would jump.
	# Rebuilt each time, so an ant that has gone leaves nothing behind.
	var poses: Dictionary[int, AntPose] = {}
	if speed <= FASTEST_BLENDED:
		for scene_sim in world.scenes:
			for ant in scene_sim.ants:
				poses[ant.id] = drawn_pose(ant) if _is_held else AntPose.of(ant)
			for ant in scene_sim.strangers:
				poses[ant.id] = drawn_pose(ant) if _is_held else AntPose.of(ant)
			for ant in scene_sim.others:
				poses[ant.id] = drawn_pose(ant) if _is_held else AntPose.of(ant)
		for friend in world.surface.friends:
			for ant in friend.ants + friend.strangers:
				poses[ant.id] = drawn_pose(ant) if _is_held else AntPose.of(ant)
		var her := world.nest.queen.walker
		if her != null and world.nest.queen.is_led():
			poses[her.id] = drawn_pose(her) if _is_held else AntPose.of(her)
	_previous_poses = poses
	_is_held = false
	var started := Time.get_ticks_usec()
	if speed == 1:
		# One colony now, and the others in the frames that follow.
		kin.begin_tick(_next_input())
		_spent = Time.get_ticks_usec() - started
		_has_just_begun = true
		_frames_ago = 0
		ticked.emit()
		return
	if Engine.get_process_frames() != _fast_frame:
		_fast_frame = Engine.get_process_frames()
		_fast_usec = 0
	var spent := 0
	var made := 0
	while made < speed and _fast_usec + spent < LONGEST_STEP_USEC and land == _lives_on:
		if speed > FASTEST_BLENDED and speed - made >= 2:
			kin.tick_twice(_next_input())  # Nobody sees single steps then.
			made += 2
		else:
			kin.tick(_next_input())
			made += 1
		spent = Time.get_ticks_usec() - started
	_fast_usec += spent
	if made == 0:
		return  # This frame has had its share. The next one goes on.
	tick_msec = lerpf(tick_msec, spent / 1000.0 / made, 0.1)
	ticked.emit()
	_look_where_they_are()


# The next nest has its turn in the tick that has been begun. Not in the same frame as the one before, as long as there are frames enough for all of them until the next tick.
func _go_on_with_tick() -> void:
	_frames_ago += 1
	if _has_just_begun:
		_has_just_begun = false
		return
	if kin.is_in_tick():
		var started := Time.get_ticks_usec()
		var frames_left := maxi(roundi(Engine.get_frames_per_second() / world.tick_hz) - _frames_ago + 1, 1)
		for i in range(ceili(kin.pieces_left() / float(frames_left))):
			if not kin.go_on():
				break
		_spent += Time.get_ticks_usec() - started
		if not kin.is_in_tick():
			_count_tick()
	_look_where_they_are()


# A tick is done that was spread over several frames.
func _count_tick() -> void:
	tick_msec = lerpf(tick_msec, _spent / 1000.0, 0.1)
	_spent = 0


# The player's ant may have gone into another nest or come out of it, or over to other land. For that whoever shows it takes the family up anew.
func _look_where_they_are() -> void:
	if land != _lives_on:
		ticking = false
		gone_over.emit()
	elif kin.world() != world:
		_hand_on_events()
		world = kin.world()
		nest_changed.emit()
	elif kin.rivals != null and kin.rivals.world != _their_world:
		ticking = false
		others_have_settled.emit()


# Draining once a frame, not once a tick: a frame can hold several ticks or
# none, and events wait in the World until the frame that shows them.
func _process(_delta: float) -> void:
	if world == null:
		return
	if ticking:
		_go_on_with_tick()
	_hand_on_events()


func _hand_on_events() -> void:
	var events := world.drain_events()
	if not events.is_empty():
		events_drained.emit(events)
