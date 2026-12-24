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

# The fastest speed at which ants are still drawn gliding from where they were to
# where they are. Beyond it they get too far in one step: the straight line
# between the two places leads through the soil.
const FASTEST_BLENDED := 4
# However fast the world should go, it stops ticking for this step after so long.
# A step is there every 50 ms, and what is left of it goes to drawing. Without
# this a slow phone would fall further behind with every step, until it froze.
const LONGEST_STEP_USEC := 30_000

var world: World
# What the possessed ant is told to do on every tick. ThumbInput
# (game/input/thumb_input.gd) replaces it whenever the thumb changes what it
# says; until a thumb lands it is empty, and the ant stands still.
var input := TickInput.new()
# Whether the world ticks at all. False when the engine's physics tick rate is
# not the World's tick_hz; see start().
var ticking := false
# How many ticks the world makes in the time of one. Always 1 in the game; the
# debug tools make a colony live faster, and 0 is a pause (DESIGN.md §12).
var speed := 1
# How long one tick takes to work out, in milliseconds, averaged over the last
# few steps. Shown by the debug tools.
var tick_msec := 0.0

# Each ant's pose as it was just before the latest tick, by ant id. drawn_pose
# blends from these to the ants' current state (§3.1).
var _previous_poses: Dictionary[int, AntPose] = {}


# Builds the World from the parsed nest map and the whole parsed tuning.json: the
# game's, with its one ant, or one with a whole colony living in the nest by
# itself. Returns false if the World cannot be built; it has already reported why.
#
# If the engine's physics tick rate is not the World's tick_hz, this reports an
# error and the world never ticks. The ant stays frozen rather than running at
# the wrong speed, where feel would be tuned against the wrong numbers. The
# rate is a project setting (DESIGN.md §2.6); game/ checks it here because the
# sim knows nothing of the engine.
func start(nest_map: Dictionary, tuning: Dictionary, with_colony := false) -> bool:
	world = World.colony_from_dict(nest_map, tuning) if with_colony else World.from_dict(nest_map, tuning)
	if world == null:
		return false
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
	return world.retune(tuning)


# The scene with this id, or null if the world has none.
func scene(scene_id: SceneSim.SceneId) -> SceneSim:
	for scene_sim in world.scenes:
		if scene_sim.id == scene_id:
			return scene_sim
	return null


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
		return current  # No tick since it appeared, or the world is paused or too fast.
	if previous.scene_id != current.scene_id:
		return current  # It has just gone through the entrance. There is no way between.
	return previous.blended_to(current, Engine.get_physics_interpolation_fraction())


# Godot's delta is not passed on: the sim always advances by its own fixed
# tick_seconds, never by a variable delta (DESIGN.md §3.2).
func _physics_process(_delta: float) -> void:
	if not ticking:
		return
	# Copied before the tick, so drawn_pose can blend from the tick before.
	# Rebuilt each time, so an ant that has gone leaves nothing behind.
	_previous_poses.clear()
	if speed == 0:
		return
	if speed <= FASTEST_BLENDED:
		for scene_sim in world.scenes:
			for ant in scene_sim.ants:
				_previous_poses[ant.id] = AntPose.of(ant)
	var started := Time.get_ticks_usec()
	var spent := 0
	var made := 0
	while made < speed and spent < LONGEST_STEP_USEC:
		world.tick(input)
		made += 1
		spent = Time.get_ticks_usec() - started
	tick_msec = lerpf(tick_msec, spent / 1000.0 / made, 0.1)
	ticked.emit()


# Draining once a frame, not once a tick: a frame can hold several ticks or
# none, and events wait in the World until the frame that shows them.
func _process(_delta: float) -> void:
	if world == null:
		return
	_hand_on_events()


func _hand_on_events() -> void:
	var events := world.drain_events()
	if not events.is_empty():
		events_drained.emit(events)
