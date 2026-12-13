# game/world_driver.gd
# Runs the simulation (DESIGN.md §3.1): owns the World, ticks it once per
# physics tick, and hands its events on once per frame (CLAUDE.md hard rule 2).
#
# It is on the presentation side of the boundary, so sim/ never touches a
# Node. It is a node of its own rather than part of the nest's view because,
# from v0.4, the world must keep ticking while the surface is on screen: both
# scenes tick every tick, whichever one is shown (§3.1).
class_name WorldDriver
extends Node

# Every event the World reported since the last frame, oldest first. Nothing
# listens yet: the first event, TILE_DUG, needs dig input (§15 item 11), and
# how dug ground is redrawn is decided there.
signal events_drained(events: Array[SimEvent])

var world: World
# What the possessed ant is told to do on every tick. Always empty until input
# exists (§15 item 11), so for now the ant stands still.
var input := TickInput.new()
# Whether the world ticks at all. False when the engine's physics tick rate is
# not the World's tick_hz; see start().
var ticking := false

# Each ant's pose as it was just before the latest tick, by ant id. Renderers
# blend from these to the ants' current state (§3.1).
var _previous_poses: Dictionary[int, AntPose] = {}


# Builds the World from the parsed nest map and the whole parsed tuning.json.
# Returns false if the World cannot be built; it has already reported why.
#
# If the engine's physics tick rate is not the World's tick_hz, this reports an
# error and the world never ticks. The ant stays frozen rather than running at
# the wrong speed, where feel would be tuned against the wrong numbers. The
# rate is a project setting (DESIGN.md §2.6); game/ checks it here because the
# sim knows nothing of the engine.
func start(nest_map: Dictionary, tuning: Dictionary) -> bool:
	world = World.from_dict(nest_map, tuning)
	if world == null:
		return false
	ticking = Engine.physics_ticks_per_second == world.tick_hz
	if not ticking:
		push_error(("WorldDriver: the engine runs %d physics ticks per second but tuning.json's"
			+ " sim.tick_hz is %d, so the world will not tick. Set Project Settings > Physics >"
			+ " Common > Physics Ticks per Second to %d (DESIGN.md §2.6).")
			% [Engine.physics_ticks_per_second, world.tick_hz, world.tick_hz])
	return true


# The scene with this id, or null if the world has none.
func scene(scene_id: SceneSim.SceneId) -> SceneSim:
	for scene_sim in world.scenes:
		if scene_sim.id == scene_id:
			return scene_sim
	return null


# How an ant was posed just before the latest tick, or null if there has been
# no tick since it appeared.
func previous_pose(ant_id: int) -> AntPose:
	return _previous_poses.get(ant_id)


# Godot's delta is not passed on: the sim always advances by its own fixed
# tick_seconds, never by a variable delta (DESIGN.md §3.2).
func _physics_process(_delta: float) -> void:
	if not ticking:
		return
	# Copied before the tick, so renderers can blend from the tick before.
	# Rebuilt each time, so an ant that has gone leaves nothing behind.
	_previous_poses.clear()
	for scene_sim in world.scenes:
		for ant in scene_sim.ants:
			_previous_poses[ant.id] = AntPose.of(ant)
	world.tick(input)


# Draining once a frame, not once a tick: a frame can hold several ticks or
# none, and events wait in the World until the frame that shows them.
func _process(_delta: float) -> void:
	if world == null:
		return
	var events := world.drain_events()
	if not events.is_empty():
		events_drained.emit(events)
