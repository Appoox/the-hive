# sim/world.gd
# The whole simulation: every scene, the one seeded RNG, the event list and the
# fixed tick (DESIGN.md §2.5, §3, §15 item 7).
#
# game/ builds one World, calls tick() once per physics tick at tick_hz
# (DESIGN.md §3.1), and drains the events afterwards (CLAUDE.md hard rule 2).
# That is the whole interface: the sim never calls out, so it runs the same
# headless in sim_tests/ as in the game.
#
# v0.1: the nest is the only scene, holding one ant, the possessed one. The
# surface, the entrance links and the colony (§2.5) come in later milestones.
class_name World
extends RefCounted

# The keys this class reads from the "sim" section of data/tuning.json.
const SIM_KEYS: Array[String] = ["tick_hz", "default_seed"]

# Ticks per second, and the seconds one tick advances. Every rate in the sim is
# per second and multiplied by tick_seconds, so this is the only place the tick
# rate enters the simulation. game/ must call tick() at exactly tick_hz
# (DESIGN.md §2.6); it reads tick_hz from here to check that.
var tick_hz: int
var tick_seconds: float
# The seed this world started from, for the debug display (DESIGN.md §3.2).
var world_seed: int
# Ticks run so far. With the seed it names a moment: "seed 8471, tick 3300".
var tick_count := 0
# Every scene. Each step of the tick runs across them in this order.
var scenes: Array[SceneSim] = []
# The ant each tick's TickInput steers.
var possessed_id := -1

var _movement: Movement
# Private, so nothing in game/ can draw from it and change the run
# (CLAUDE.md hard rule 3). Its state is readable through rng_state().
var _rng: Rng
var _events: Array[SimEvent] = []
var _next_ant_id := 0


# Builds a world from the parsed nest map and the whole parsed tuning.json.
# sim/ never reads files (CLAUDE.md hard rule 1), so game/ or a test parses
# them and passes them in; this reads the "sim", "terrain" and "movement"
# sections, never "presentation" or "input". The map's "ant_start" is where the
# ant starts, in tiles: it is put on the surface nearest that point. Returns
# null after push_error if anything is missing or malformed.
static func from_dict(nest_map: Dictionary, tuning: Dictionary) -> World:
	var sim_tuning: Dictionary = tuning.get("sim", {})
	for key in SIM_KEYS:
		if not sim_tuning.has(key):
			push_error("World: sim tuning is missing \"%s\"." % key)
			return null
	# JSON numbers arrive as floats, so whole numbers are checked for rather
	# than an int type.
	var hz := float(sim_tuning["tick_hz"])
	if hz < 1.0 or hz != floorf(hz):
		push_error("World: tick_hz must be a whole number of at least 1, got %s." % hz)
		return null
	var seed_number := float(sim_tuning["default_seed"])
	if seed_number != floorf(seed_number):
		push_error("World: default_seed must be a whole number, got %s." % seed_number)
		return null
	var start = nest_map.get("ant_start")
	if not (start is Array and start.size() == 2 and _is_number(start[0]) and _is_number(start[1])):
		push_error("World: the nest map needs \"ant_start\" as [x, y] in tiles.")
		return null

	var terrain_tuning: Dictionary = tuning.get("terrain", {})
	var terrain := Terrain.from_dict(nest_map, terrain_tuning)
	if terrain == null:
		return null  # Terrain has already reported why.
	var movement := Movement.from_dict(tuning.get("movement", {}), terrain_tuning)
	if movement == null:
		return null  # Movement has already reported why.

	var world := World.new()
	world.tick_hz = int(hz)
	world.tick_seconds = 1.0 / hz
	world.world_seed = int(seed_number)
	world._rng = Rng.new(world.world_seed)
	world._movement = movement

	var nest := SceneSim.new(SceneSim.SceneId.NEST, terrain)
	world.scenes.append(nest)
	var ant := Ant.new(world._take_ant_id())
	if not movement.place(ant, terrain, Vector2(float(start[0]), float(start[1]))):
		push_error("World: the nest map has no surface to put the ant on.")
		return null
	nest.add_ant(ant)
	world.possessed_id = ant.id
	return world


# Advances the whole simulation by one tick, in the fixed order of DESIGN.md
# §3.3. Changing the order changes behaviour, so the steps not built yet are
# listed where they will go.
func tick(input: TickInput) -> void:
	_apply_input(input)
	# 1. Decay and diffuse both pheromone fields, in both scenes. Not built yet.
	# 2. Transfer pheromone across entrance links. Not built yet.
	# 3. Update terrain. Nothing to do yet: digging happens in step 6, as
	#    SceneSim.update_ants explains.
	# 4. Rebuild the distance field if terrain changed. Not built yet.
	# 5. Update worms. Not built yet.
	# 6. Update ants, in id order within each scene.
	for scene in scenes:
		scene.update_ants(_movement, tick_seconds, _events)
	# 7. Update colony. Not built yet.
	# 8. Check fail conditions. Not built yet.
	# 9. Emit events. Nothing to do: every step appends to _events as it goes,
	#    and game/ drains them between ticks with drain_events().
	tick_count += 1


# Takes new values from a whole parsed tuning.json, for the debug tuning overlay
# (DESIGN.md §12). Call it between ticks: they are in force from the next one.
# They are checked as from_dict() checks them, and taken all together or, after
# push_error, not at all. Returns which.
#
# What the world was built from stays as it is: the tick rate, the seed and the
# terrain grid. A change to one of those takes a new world, and is refused here
# rather than quietly ignored.
#
# From then on the run is no longer its seed and inputs alone (DESIGN.md §3.2).
func retune(tuning: Dictionary) -> bool:
	var sim_tuning: Dictionary = tuning.get("sim", {})
	if float(sim_tuning.get("tick_hz", tick_hz)) != tick_hz \
			or float(sim_tuning.get("default_seed", world_seed)) != world_seed:
		push_error("World: tick_hz and default_seed cannot change while the world runs.")
		return false
	var terrain_tuning: Dictionary = tuning.get("terrain", {})
	var movement := Movement.from_dict(tuning.get("movement", {}), terrain_tuning)
	if movement == null:
		return false  # Movement has already reported why.
	# Every scene's terrain is given the same values, so if one refuses them the
	# first does, before anything has changed.
	for scene in scenes:
		if not scene.terrain.retune(terrain_tuning):
			return false  # Terrain has already reported why.
	_movement = movement
	return true


# Every event since the last drain, oldest first; the list is then empty.
# game/ calls this once per frame (CLAUDE.md hard rule 2). Between two drains
# there may be no ticks or several, since frames and ticks run at different
# rates.
func drain_events() -> Array[SimEvent]:
	var drained := _events
	_events = []
	return drained


# The ant with this id in any scene, or null if there is none.
func find_ant(ant_id: int) -> Ant:
	for scene in scenes:
		var ant := scene.find_ant(ant_id)
		if ant != null:
			return ant
	return null


# Where the RNG's sequence has got to, for saving a run and for the
# determinism test. Reading it draws nothing.
func rng_state() -> int:
	return _rng.state()


# The radius of a dig bite, in tiles. A TILE_DUG event says only where the bite
# was centred (DESIGN.md §2.1); every cell it opened lies within this distance
# of that point, so game/ can redraw that patch of ground and no more.
func dig_bite_radius() -> float:
	return _movement.dig_bite_radius


# Movement reads intent from the ant itself (sim/ant.gd), so the tick's input
# is written onto the possessed ant before anything moves.
func _apply_input(input: TickInput) -> void:
	var ant := find_ant(possessed_id)
	if ant == null:
		return
	ant.move_intent = input.move
	ant.dig_intent = input.dig
	ant.dig_aim = input.aim


# Ids are handed out in sequence and never reused, so id order is the order
# ants came into the world.
func _take_ant_id() -> int:
	var ant_id := _next_ant_id
	_next_ant_id += 1
	return ant_id


static func _is_number(value) -> bool:
	return value is float or value is int
