# sim/clay.gd
# Clay from deep ground, and the walls that ants coat with it (DESIGN.md §4.9).
#
# The lowest part of the ground is clay. Whoever digs there gets clay instead of loose dirt. Workers carry it up as they do any other, and on
# their way they press some of it into the walls beside them. The player's ant can press hers against any wall, for as long as the button is
# held. Where a wall is coated a digging worm takes longer to break through, and a shaft whose top is coated lets less water in.
#
# Which cells are clay is the ground's to know (Terrain.clay). Here is what is done with them.
class_name Clay
extends RefCounted

# The keys this class reads from the "clay" section of data/tuning.json: those that must be above 0, and those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["covers", "press_speed"]
const ZERO_OR_MORE: Array[String] = ["share_of_ground", "pressed", "holds_water", "worm_takes", "next_takes"]
# How far around its nose an ant presses it into the walls, in tiles: a worker on its way, and the player's.
const BESIDE_WORKER := 0.5
const BESIDE_YOURS := 0.75
# Workers look at the walls beside them only every so many ticks.
const LOOKS_EVERY := 3
# How far down the top of a shaft goes that keeps water out, and how far to both sides of its middle it is looked for walls, in tiles.
const TOP_OF_SHAFT := 3.0
const SHAFT_REACH := 1.6
# So much of the wall in front of a worm has to be coated to hold it up at all, as a share.
const HOLDS_FROM := 0.3
# The clay does not begin at the same depth everywhere: how far that goes up and down, in tiles, and how long these waves are, in tiles for
# one radian.
const WAVES := Vector2(0.8, 0.4)
const WAVE_LENGTHS := Vector2(4.7, 1.9)
# What `clay_to_press` is until it is clear how much of its load an ant keeps.
const NOT_DECIDED := -1

# How much of the ground's height it takes up, from the bottom, as a share.
var share_of_ground := 0.0
# How much of its load a worker presses into walls on its way up, as a share. For each cell of clay that many cells of wall are coated, and so
# many tiles of wall in a second at most.
var pressed := 0.0
var covers := 1.0
var press_speed := 1.0
# How much of the water that would run in the coated top of a shaft keeps out, as a share, and how long a worm takes to break through a coated
# wall, in seconds.
var holds_water := 0.0
var worm_takes := 0.0
# And each further wall takes it this share of the time that the one before has taken.
var next_takes := 1.0
var is_on := false

# How much of the top of each shaft is coated, by the entrance's ID, and how much of the ground had changed when that was looked at.
var _tops := PackedFloat32Array()
var _tops_hold_for := -1
var _ticks := 0


# Reads and checks the "clay" tuning section. Without one there is no clay. Returns null after push_error if anything is missing or out of
# range.
static func from_dict(clay_tuning: Dictionary) -> Clay:
	if not is_tuning_valid(clay_tuning):
		return null
	var clay := Clay.new()
	clay.retune(clay_tuning)
	return clay


static func is_tuning_valid(clay_tuning: Dictionary) -> bool:
	return clay_tuning.is_empty() or TuningCheck.passes("Clay", clay_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(clay_tuning: Dictionary) -> void:
	is_on = not clay_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(clay_tuning[key]))


# Says where the clay begins in this ground. It goes up and down a little, another way in every nest.
func lay_down(terrain: Terrain, seed_number: int) -> void:
	terrain.clay_from.clear()
	if not is_on or share_of_ground <= 0.0:
		return
	if terrain.clay.size() != terrain.width * terrain.height:
		terrain.clay.resize(terrain.width * terrain.height)
	for x in range(terrain.width):
		terrain.clay_from.append(roundi(depth_at(float(x) / terrain.cells_per_tile, terrain.height_tiles(), seed_number) * terrain.cells_per_tile))
	terrain.clay_changes += 1


# How deep the clay begins at this place, in tiles, in a ground that is so deep.
func depth_at(x: float, ground: float, seed_number: int) -> float:
	var turned := float(posmod(seed_number * 37, 628)) / 100.0
	return ground * (1.0 - share_of_ground) + WAVES.x * sin(x / WAVE_LENGTHS.x + turned) + WAVES.y * sin(x / WAVE_LENGTHS.y + turned * 2.0)


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	if not is_on:
		return
	_ticks += 1
	for ant in world.nest.ants:
		if ant.is_steered:
			if ant.is_pressing:
				_press(ant, world.nest, BESIDE_YOURS, ant.load_clay, dt)
				ant.is_pressing = ant.carried == Ant.Carried.SPOIL and ant.load_clay > 0
		elif ant.carried == Ant.Carried.SPOIL and ant.clay_to_press != 0 and (_ticks + ant.id) % LOOKS_EVERY == 0:
			if ant.clay_to_press == NOT_DECIDED:
				ant.clay_to_press = roundi(ant.load_clay * pressed)
			if ant.clay_to_press > 0 and _is_above(ant.position, world.nest.terrain):
				_press(ant, world.nest, BESIDE_WORKER, ant.clay_to_press, dt * LOOKS_EVERY)


# --- Loads --------------------------------------------------------------------------------------

# How much of what an ant has in its jaws is clay, as a share.
static func share_of(ant: Ant) -> float:
	return ant.load_clay / float(ant.load_cells) if ant.carried == Ant.Carried.SPOIL and ant.load_cells > 0 else 0.0


# Whether an ant with clay in its jaws could press some into the wall where it is.
func can_press(ant: Ant, nest: NestSim) -> bool:
	return is_on and ant.carried == Ant.Carried.SPOIL and ant.load_clay > 0 and not nest.terrain.bare_wall_near(NestSim.nose_of(ant), BESIDE_YOURS, 1).is_empty()


# It presses some of its load into the walls around its nose: no more than so many cells of clay, and no faster than it can.
func _press(ant: Ant, nest: NestSim, reach: float, most: int, dt: float) -> void:
	if ant.is_on_surface():
		ant.wall_due = minf(ant.wall_due + press_speed * nest.terrain.cells_per_tile * dt, press_speed * nest.terrain.cells_per_tile * 0.5)
	var wanted := mini(floori(ant.wall_due), floori(most * covers))
	if wanted < 1:
		return
	var walls := nest.terrain.bare_wall_near(NestSim.nose_of(ant), reach, wanted)
	if walls.is_empty():
		return
	nest.terrain.coat(walls)
	ant.wall_due -= walls.size()
	# What is left of a cell stays between its jaws until it is used up as well.
	ant.wall_owed += walls.size() / covers
	var used := mini(floori(ant.wall_owed), ant.load_clay)
	ant.wall_owed -= used
	ant.load_clay -= used
	ant.load_cells -= used
	ant.clay_to_press = maxi(ant.clay_to_press - used, 0)
	if ant.load_cells <= 0:
		ant.carried = Ant.Carried.NOTHING


# Whether this place is above where the clay begins. Further down there is no need to coat anything on the way.
func _is_above(place: Vector2, terrain: Terrain) -> bool:
	var column := clampi(floori(place.x * terrain.cells_per_tile), 0, terrain.width - 1)
	return terrain.clay_from.is_empty() or place.y * terrain.cells_per_tile < terrain.clay_from[column]


# --- What it is good for ------------------------------------------------------------------------

# How much of the water that would run in at an entrance is kept out, as a share.
func keeps_out(nest: NestSim, entrance: Entrance) -> float:
	if not is_on or holds_water <= 0.0:
		return 0.0
	var terrain := nest.terrain
	if _tops_hold_for != terrain.changes() + terrain.clay_changes or _tops.size() != nest.entrances.size():
		_tops_hold_for = terrain.changes() + terrain.clay_changes
		_tops.resize(nest.entrances.size())
		for one in nest.entrances:
			var reach := one.radius + SHAFT_REACH
			_tops[one.id] = terrain.coated_share(Rect2(one.x - reach, 0.0, reach * 2.0, TOP_OF_SHAFT))
	return holds_water * _tops[entrance.id]


# How long a worm that digs is held up by the wall right in front of it, in seconds. 0 if there is none, or it is hardly coated.
#
# `walls` is how many it has broken through already. Until v0.13 each held it up as long as the first. If its way lay along a coated shaft that began again every few steps, once for over two minutes, and all
# the while the whole nest was in alarm.
func holds_worm(terrain: Terrain, place: Vector2, way: float, radius: float, walls := 0) -> float:
	if not is_on or terrain.clay.is_empty():
		return 0.0
	var share := terrain.coated_share(_in_front(place, way, radius))
	return worm_takes * share * pow(next_takes, walls) if share >= HOLDS_FROM else 0.0


# It has broken through. The clay crumbles off there.
func break_wall(terrain: Terrain, place: Vector2, way: float, radius: float) -> void:
	terrain.uncoat(_in_front(place, way, radius))


static func _in_front(place: Vector2, way: float, radius: float) -> Rect2:
	var middle := place + Vector2.from_angle(way) * radius
	return Rect2(middle - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
