# sim/weather.gd
# Rain (DESIGN.md §10.5). It washes scent off the ground outside, soaks into the soil, which is easier to
# dig then, keeps most ants at home, and runs into every entrance that has no wall of earth around it
# (Water). The sky clouds over a while before, so that there is time to get ready for it.
class_name Weather
extends RefCounted

# The keys this class reads from the "weather" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["rain_every", "rain_lasts", "dries_in", "scent_in_rain", "wall", "softens", "in_water"]
const ZERO_OR_MORE: Array[String] = ["first_rain", "clouds_before", "soaks_down", "outings_in_rain", "runs_in", "seeps", "drowns_in", "rots",
	"washes_off", "overgrown_in", "keeps_bare", "puddles", "in_puddle", "falls_in"]
# It rains so much shorter or longer than usual, and the time between two rains is as uneven.
const UNEVEN := Vector2(0.65, 1.35)
# How long rain takes to get as hard as it gets, and to stop, and until the ground is soaked, in seconds.
const SWELLS_IN := 5.0
const SOAKS_IN := 14.0
# How often it is looked how high the earth lies around each entrance, in seconds, and in how many
# directions; and how far out from the hole's edge that is, in tiles, and in what steps.
const LOOKS_EVERY := 1.0
# The same when it has stopped, for as long as there are gaps to close: from so much on it is one.
const LOOKS_AFTERWARD := 5.0
const GAP := 0.15
const DIRECTIONS := 16
const WALL_REACHES := 2.2
const WALL_STEP := 0.2
# A worm's hole is in use if so many ants have gone through it since the last rain. And it is an entrance for good if the
# wall around it leaves no more open than this, as a share.
const IN_USE := 6
const WALLED := 0.4
# How often the ground outside changes, in seconds.
const SHAPES_EVERY := 2.0
# In how many seconds of hard rain the hollows are full. And they are empty again so many times as fast as the
# ground is dry.
const FILLS_IN := 30.0
const EMPTIES := 0.8
# What falls straight into the hole gets in in any case, as a share of what runs in where there is no wall.
const FALLS_IN := 0.05
# While it pours the soil around the nest is soaked too, and water seeps away only so fast, as a share.
const SEEPS_IN_RAIN := 0.3

# Whether there is any weather at all: without the section it never rains.
var is_on := false
# How hard it rains now, from 0 to 1, for how much longer, and how long it is until the next rain, in seconds.
var rain := 0.0
var left := 0.0
var next_in := 0.0
# How wet the ground is outside, from 0 to 1.
var wet := 0.0
# Whether it snows instead of raining (Seasons), and how much melting snow is like rain now, from 0 to 1.
var snows := false
var melts := 0.0

var rain_every := 1.0
var rain_lasts := 1.0
var clouds_before := 0.0
var dries_in := 1.0
# In how many seconds half of the scent outside is gone while it rains.
var scent_in_rain := 1.0
# How long it takes to dig through soaked soil at the top, as a share of the usual time, and how far down that
# gets any easier, in tiles.
var softens := 1.0
var soaks_down := 0.0
# How many ants go out in the rain, as a share of the others.
var outings_in_rain := 1.0
# How much water runs into an entrance without a wall, in square tiles of the nest in a second, and how high a
# wall has to be to keep it out, in tiles.
var runs_in := 0.0
var wall := 1.0
# How fast the water in the nest sinks, in tiles a minute; how fast ants are in it, as a share; and how long a
# larva lives under water, in seconds.
var seeps := 0.0
var in_water := 1.0
var drowns_in := 0.0
# How many crumbs rot in a second in each store that is under water.
var rots := 0.0
# How much of every heap of earth outside a rain washes off that lasts as long as usual, as a share. And in how
# many seconds grass has grown over one that nobody drops anything on.
var washes_off := 0.0
var overgrown_in := 0.0
# How far around an entrance in use no grass comes up, in tiles from the edge of the hole.
var keeps_bare := 0.0
# How many hollows there are outside in which water stands after a rain, and how fast one walks through them, as a
# share.
var puddles := 0.0
var in_puddle := 1.0
# After how many rains of the usual length a hole that a worm has left falls in, if nobody uses it, or 0 for never.
var falls_in := 0.0

# How much of the way around each entrance is open to water, from 0 to 1, by its ID. And the same for each
# direction, one entrance after the other, for showing it.
var open_shares := PackedFloat32Array()
var openings := PackedFloat32Array()
var has_gaps := false
var _until_look := 0.0
var _rot_due := 0.0
var _until_shape := SHAPES_EVERY
# Whether it was raining when it looked at the holes last.
var _has_poured := false
# Whether another one says when it rains (follow).
var _is_led := false


# Reads and checks the "weather" tuning section. Returns null after push_error if anything is missing or out of
# range.
static func from_dict(weather_tuning: Dictionary) -> Weather:
	if not is_tuning_valid(weather_tuning):
		return null
	var weather := Weather.new()
	weather.retune(weather_tuning)
	weather.next_in = float(weather_tuning.get("first_rain", 0.0))
	return weather


static func is_tuning_valid(weather_tuning: Dictionary) -> bool:
	return weather_tuning.is_empty() or TuningCheck.passes("Weather", weather_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks. Whatever the weather is, it stays for now.
func retune(weather_tuning: Dictionary) -> void:
	is_on = not weather_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on and key != "first_rain":
			set(key, float(weather_tuning[key]))


# One tick of `dt` seconds. A number is drawn only when it begins or stops raining.
func update(world: World, dt: float, rng: Rng) -> void:
	if not is_on:
		return
	if not _is_led:
		_go_by(world, dt, rng)
	_get_everything_wet(world)
	_until_look -= dt
	var is_time := _until_look <= 0.0 and (pours() > 0.0 or has_gaps)
	if is_time or (pours() > 0.0 and open_shares.size() < world.nest.entrances.size()):
		_until_look = LOOKS_EVERY if pours() > 0.0 else LOOKS_AFTERWARD
		has_gaps = false
		open_shares.resize(world.nest.entrances.size())
		openings.resize(world.nest.entrances.size() * DIRECTIONS)
		for entrance in world.nest.entrances:
			for i in range(DIRECTIONS):
				openings[entrance.id * DIRECTIONS + i] = opening(entrance, i, world.surface.earth) if not entrance.is_fallen_in else 0.0
				has_gaps = has_gaps or openings[entrance.id * DIRECTIONS + i] > GAP
			open_shares[entrance.id] = open_share(entrance, world.surface.earth) if not entrance.is_fallen_in else 0.0
	_run_in(world, dt)
	_let_rot(world, dt)
	_shape(world, dt)


# What it does to the ground outside, once in a while, because that is much to work out.
func _shape(world: World, dt: float) -> void:
	var surface := world.surface
	if world.is_guest:
		_until_shape -= dt
		if _until_shape <= 0.0:
			_until_shape = SHAPES_EVERY
			_close_old_holes(world)
		return  # The rest is the same ground for both, and happens only once.
	if pours() > 0.0:
		surface.puddle_level = minf(surface.puddle_level + pours() * dt / FILLS_IN, 1.0)
	elif not world.seasons().is_winter():  # Then they are frozen.
		surface.puddle_level = maxf(surface.puddle_level - dt / dries_in * EMPTIES, 0.0)
	surface.puddle_pace = 1.0 if world.seasons().is_winter() else in_puddle
	surface.lay_out_puddles(roundi(puddles), world.world_seed)
	_until_shape -= dt
	if _until_shape > 0.0:
		return
	_until_shape = SHAPES_EVERY
	_close_old_holes(world)
	if pours() > 0.0 and washes_off > 0.0:
		surface.earth.wash(washes_off * pours() * SHAPES_EVERY / rain_lasts, surface.land.holes)
		world.report(SimEvent.Type.EARTH_WASHED, surface.id, surface.size / 2.0, -1)
	elif overgrown_in > 0.0 and world.seasons().growth() > 0.0:
		surface.earth.grow(SHAPES_EVERY / overgrown_in, _kept_bare(world))


# The ground around each entrance that ants use: harvester ants keep that bare. Until v0.11 grass came up right at the hole, and the hill around it
# disappeared patch by patch.
func _kept_bare(world: World) -> Array[Vector3]:
	var bare: Array[Vector3] = []
	for entrance in world.surface.land.holes:
		if not entrance.is_fallen_in and (not entrance.is_worms or entrance.passages >= IN_USE):
			bare.append(Vector3(entrance.place.x, entrance.place.y, entrance.radius + keeps_bare))
	return bare


# Every rain washes some earth into a hole that a worm has left (Raids). Ants that use it keep it clear, and with a wall of
# earth around it it is an entrance like any other.
func _close_old_holes(world: World) -> void:
	var nest := world.nest
	var is_over := _has_poured and pours() <= 0.0
	_has_poured = pours() > 0.0
	for entrance in nest.entrances:
		if is_over:
			entrance.passages = 0  # Now they have until the next one to show that they need it.
		if entrance.is_fallen_in:
			if nest.is_open_again(entrance):
				entrance.is_fallen_in = false
				entrance.fallen = 0.0
			continue
		if not entrance.is_worms or falls_in <= 0.0:
			continue
		if open_share(entrance, world.surface.earth) <= WALLED:
			entrance.is_worms = false
			entrance.fallen = 0.0
			continue
		if entrance.passages >= IN_USE:
			entrance.fallen = 0.0
			continue
		entrance.fallen = minf(entrance.fallen + pours() * SHAPES_EVERY / (falls_in * rain_lasts), 1.0)
		if entrance.fallen >= 1.0 and not nest.is_anybody_in_shaft(entrance):
			nest.cave_in(entrance)
			world.report(SimEvent.Type.TILE_COLLAPSED, nest.id, Vector2(entrance.x, NestSim.FALLS_IN_TO / 2.0))
			for ant in world.surface.ants:
				if ant.entrance_id == entrance.id:
					ant.entrance_id = world.surface.nearest_entrance(ant.position).id


# The rain comes and goes.
func _go_by(world: World, dt: float, rng: Rng) -> void:
	if left > 0.0:
		left -= dt
		if left <= 0.0:
			left = 0.0
			next_in = rain_every * rng.float_between(UNEVEN.x, UNEVEN.y)
			world.report(SimEvent.Type.RAIN_ENDED, SceneSim.SceneId.SURFACE, world.surface.size / 2.0, -1)
	else:
		# The season says how often. But once there are clouds, everybody has the usual time to get ready.
		next_in -= dt * (world.seasons().rain() if next_in > clouds_before else 1.0)
		if next_in <= 0.0:
			begin(world, rng)
	rain = move_toward(rain, 1.0 if left > 0.0 else 0.0, dt / SWELLS_IN)
	snows = world.seasons().is_winter()
	melts = world.seasons().melt()
	var comes_down := pours()
	wet = minf(wet + comes_down * dt / SOAKS_IN, 1.0) if comes_down > 0.0 else maxf(wet - dt / dries_in, 0.0)


# It begins to rain now.
func begin(world: World, rng: Rng) -> void:
	if not is_on or left > 0.0:
		return
	next_in = 0.0
	left = rain_lasts * rng.float_between(UNEVEN.x, UNEVEN.y)
	world.report(SimEvent.Type.RAIN_BEGAN, SceneSim.SceneId.SURFACE, world.surface.size / 2.0, -1)


# How thick the clouds are, from 0 to 1. They come before the rain, and go with it.
func clouds() -> float:
	if not is_on:
		return 0.0
	var coming := 1.0 - next_in / clouds_before if clouds_before > 0.0 and left <= 0.0 else 0.0
	return clampf(maxf(coming, rain), 0.0, 1.0)


# How much water comes down or runs along the ground now, as a share of what a hard rain brings. Snow is none.
func pours() -> float:
	return maxf(0.0 if snows else rain, melts)


# How many ants go out now, as a share of those that do when it is dry.
func outings() -> float:
	return lerpf(1.0, outings_in_rain, rain)


# How much of the way around an entrance is open to water that runs along the ground, from 0 to 1.
func open_share(entrance: Entrance, earth: EarthField) -> float:
	var open := 0.0
	for i in range(DIRECTIONS):
		open += opening(entrance, i, earth)
	return open / DIRECTIONS


# The same for one direction. The highest earth counts that lies there, and `wall` tiles of it keep everything
# out.
func opening(entrance: Entrance, direction: int, earth: EarthField) -> float:
	var way := Vector2.from_angle(TAU * direction / DIRECTIONS)
	var highest := 0.0
	var out := entrance.radius + WALL_STEP
	while out <= entrance.radius + WALL_REACHES and highest < wall:
		highest = maxf(highest, earth.height_at(entrance.place + way * out))
		out += WALL_STEP
	return 1.0 - minf(highest / wall, 1.0)


# In which directions there are gaps in the wall around an entrance, as far as anybody knows: water has run in
# there. How open each of them is, or nothing if there are none.
func gaps_at(entrance_id: int) -> PackedFloat32Array:
	if not has_gaps or openings.size() < (entrance_id + 1) * DIRECTIONS:
		return PackedFloat32Array()
	var gaps := openings.slice(entrance_id * DIRECTIONS, (entrance_id + 1) * DIRECTIONS)
	for i in range(gaps.size()):
		if gaps[i] > GAP:
			return gaps
	return PackedFloat32Array()


# --- What it does -------------------------------------------------------------------------------

func _get_everything_wet(world: World) -> void:
	var surface := world.surface
	for scent: PheromoneField in [surface.forage_scent, surface.alarm_scent, surface.worm_scent]:
		scent.rained_on = pow(0.5, pours() * PheromoneField.ROUND_TIME[scent.kind] / scent_in_rain)
	world.nest.terrain.soak(wet, softens, soaks_down)


func _run_in(world: World, dt: float) -> void:
	var nest := world.nest
	if nest.terrain.water == null:
		if pours() <= 0.0:
			return
		nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	var water := nest.terrain.water
	for entrance in nest.entrances:
		if entrance.is_fallen_in:
			continue
		var share := maxf(open_shares[entrance.id], FALLS_IN) if entrance.id < open_shares.size() else 0.0
		share *= 1.0 - world.roof().keeps_out(entrance)
		water.run_in(nest.terrain, entrance, share * (1.0 - world.clay().keeps_out(nest, entrance)) * runs_in * pours() * dt)
	water.update(nest.terrain, seeps * lerpf(1.0, SEEPS_IN_RAIN, pours()), dt)


# What is stored under water rots, whatever it is.
func _let_rot(world: World, dt: float) -> void:
	if world.nest.terrain.water == null or world.nest.terrain.water.count == 0:
		_rot_due = 0.0
		return
	for store in world.nest.stores:
		if world.colony.crumbs_in(store.food) == 0 or not world.nest.terrain.is_under_water(world.nest.floor_below(store.place)):
			continue
		_rot_due += rots * dt
		if _rot_due >= 1.0:
			_rot_due -= 1.0
			world.report(SimEvent.Type.CRUMB_SPOILED, world.nest.id, store.place, world.colony.take_crumb(store))


# The same sky as over another nest (Kin), whose weather this one goes by from now on.
func follow(other: Weather) -> void:
	_is_led = true
	rain = other.rain
	left = other.left
	next_in = other.next_in
	wet = other.wet
	snows = other.snows
	melts = other.melts
