# sim/snow.gd
# What the snow outside does (DESIGN.md §10.6). Whoever is out in it gets cold: slower and slower, and then stiff. That is
# not death yet. In the warm nest it wakes up again, if somebody carries it there, and by itself when the snow melts. But
# after a night outside it is dead. The player goes on as another ant meanwhile, and has to remember where the stiff one
# lies: there are only tracks that lead there, until new snow covers them.
#
# Seeds and nuts that nobody has fetched in autumn are still there under the snow. One smells them only from close by, and
# a few strokes of the thumb dig them out.
class_name Snow
extends RefCounted

# The keys this class reads from the "snow" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["lasts_out", "sun_helps", "dark_share", "wakes_in", "covers_in", "strokes", "burden_speed"]
const ZERO_OR_MORE: Array[String] = ["dies_after", "smells_from"]
# From how much snow on one can lie buried in it.
const LIES := 0.5
# An ant is as quick as ever down to this share of its warmth. When it is home again it is warm after so many seconds.
const QUICK_DOWN_TO := 0.65
const WARMS_UP_IN := 7.0
# When it wakes up it has got this share of its warmth back.
const WAKES_WITH := 0.4
# Every so many tiles an ant leaves another track, and so many are kept. If there are more the oldest are forgotten, so many
# at once.
const TRACK_STEP := 0.32
const MOST_TRACKS := 1200
const FORGETS := 150
# How often it is looked at what new snow has covered, in seconds.
const COVERS_EVERY := 0.5
# How far ahead of its middle an ant digs, how close it has to be to what lies there, and how long it is seen digging after
# a stroke, in tiles and in seconds.
const DIGS_AHEAD := 0.45
const DIG_REACH := 1.15
const DIGS_FOR := 0.35
# How large the pit in the snow is over something that has been dug out, half across, in tiles. And how many there can be.
const PIT := 1.05
const MOST_PITS := 16
# What new snow has covered down to this share of that is buried again.
const BURIED_AT := 0.6

# Whether there is any of this in this game: without the section snow is only there to look at, and nobody finds
# anything under it.
var is_on := false
# How long an ant lasts out there on a cloudy day, in seconds. How many times as long in the sun, and what share of that
# at night.
var lasts_out := 1.0
var sun_helps := 1.0
var dark_share := 1.0
# How long a stiff ant lies in the dark until it is dead, and how long it takes to wake up in the warm, in seconds.
var dies_after := 0.0
var wakes_in := 1.0
# How fast an ant is that carries another, as a share of one that carries anything else.
var burden_speed := 1.0
# How long it has to snow until tracks and pits are covered, in seconds.
var covers_in := 1.0
# From how far one smells what is buried, in tiles, and how many strokes it takes to dig that out.
var smells_from := 0.0
var strokes := 1.0

# Where ants have walked, the oldest first: the place in tiles, and how much of the track is still to be seen, from 0 to 1.
var tracks := PackedVector3Array()
# And where they have dug: the place, and how large the pit is, half across, in tiles.
var pits := PackedVector3Array()
# Go up whenever any of those have changed, so that whoever draws them can tell.
var track_changes := 0
var pit_changes := 0

var _until_covers := 0.0
var _digs_left := 0.0


# Reads and checks the "snow" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(snow_tuning: Dictionary) -> Snow:
	if not is_tuning_valid(snow_tuning):
		return null
	var snow := Snow.new()
	snow.retune(snow_tuning)
	return snow


static func is_tuning_valid(snow_tuning: Dictionary) -> bool:
	return snow_tuning.is_empty() or TuningCheck.passes("Snow", snow_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(snow_tuning: Dictionary) -> void:
	is_on = not snow_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(snow_tuning[key]))


# One tick of `dt` seconds, after everybody has moved.
func update(world: World, dt: float) -> void:
	if not is_on or not world.seasons().is_on:
		return
	var lies := does_it_lie(world)
	_chill(world, dt, lies)
	_look_after_stiff(world, dt, lies)
	if lies:
		_dig(world, dt)
		for ant in world.surface.ants:
			if ant.plant_id < 0:
				_leave_track(ant)
	_cover(world, dt, lies)


func does_it_lie(world: World) -> bool:
	return is_on and world.seasons().is_on and world.seasons().snow >= LIES


# --- Getting cold ---------------------------------------------------------------------------------

# How long an ant lasts out there now, in seconds.
func lasts(world: World) -> float:
	var dark := world.daytime.darkness()
	return lasts_out * lerpf(1.0, sun_helps, (1.0 - dark) * (1.0 - world.weather().clouds())) * lerpf(1.0, dark_share, dark)


func _chill(world: World, dt: float, lies: bool) -> void:
	var is_freezing := lies and world.seasons().is_winter()
	var share := dt / lasts(world)
	# A copy, because those that get stiff are taken out.
	for ant: Ant in world.surface.ants.duplicate():
		ant.warmth = ant.warmth - share if is_freezing else minf(ant.warmth + dt / WARMS_UP_IN, 1.0)
		ant.chill = _slowed_by(ant.warmth)
		if ant.warmth <= 0.0:
			get_stiff(ant, world)
	for ant in world.nest.ants:
		if ant.warmth < 1.0:
			ant.warmth = minf(ant.warmth + dt / WARMS_UP_IN * (1.0 - ant.chill), 1.0)
			ant.chill = maxf(ant.chill, _slowed_by(ant.warmth))


static func _slowed_by(warmth: float) -> float:
	return 1.0 - smoothstep(0.0, QUICK_DOWN_TO, warmth)


# An ant cannot move any more. Whatever it had lies beside it. If it was the player's, the player goes on as another.
func get_stiff(ant: Ant, world: World) -> void:
	var scene := world.scenes[ant.scene_id]
	let_go(ant, world)
	scene.let_fall(ant)
	world.brood().let_go(ant)
	if world.surface.litter != null and world.surface.litter.is_dragging(ant):
		world.surface.litter.let_go(ant)
	ant.insect_id = -1
	ant.warmth = 0.0
	ant.dark_for = 0.0
	ant.wakes_for = 0.0
	ant.is_steered = false
	ant.was_acting = false
	scene.ants.erase(ant)
	scene.stiff.append(ant)
	world.report(SimEvent.Type.ANT_GOT_STIFF, scene.id, ant.position, ant.id)
	world.go_on_after(ant)


func _look_after_stiff(world: World, dt: float, lies: bool) -> void:
	for scene in world.scenes:
		for ant: Ant in scene.stiff.duplicate():
			if scene == world.nest:
				if not world.frost().is_frozen(ant.position):
					ant.wakes_for += dt
			elif not lies:
				ant.wakes_for += dt
			else:
				ant.dark_for += dt * world.daytime.darkness()
			if ant.wakes_for >= wakes_in:
				scene.stiff.erase(ant)
				ant.warmth = WAKES_WITH
				world.wake(ant, scene)
			elif dies_after > 0.0 and ant.dark_for >= dies_after:
				scene.stiff.erase(ant)
				world.bury(ant, scene)


# --- Carrying one home ----------------------------------------------------------------------------

# The nearest stiff ant within `reach` tiles, or null.
func stiff_near(scene: SceneSim, place: Vector2, reach: float) -> Ant:
	var found: Ant = null
	for ant in scene.stiff:
		if ant.position.distance_to(place) <= reach:
			reach = ant.position.distance_to(place)
			found = ant
	# Outside one from another nest of the colony will do as well (Kin).
	if scene is SurfaceSim:
		for other in (scene as SurfaceSim).friends:
			for ant in other.stiff:
				if ant.position.distance_to(place) <= reach:
					reach = ant.position.distance_to(place)
					found = ant
	return found


func take(ant: Ant, stiff: Ant, scene: SceneSim) -> void:
	scene.stiff.erase(stiff)
	if scene is SurfaceSim:
		for other in (scene as SurfaceSim).friends:
			other.stiff.erase(stiff)
	ant.burden = stiff
	ant.carried = Ant.Carried.ANT


# It puts down the one that it carries, right where it is.
func let_go(ant: Ant, world: World) -> void:
	if ant.burden == null:
		return
	var scene := world.scenes[ant.scene_id]
	var stiff := ant.burden
	stiff.scene_id = scene.id
	stiff.entrance_id = ant.entrance_id
	stiff.position = scene.jaws_place(ant)
	stiff.normal = ant.normal
	if scene == world.nest:
		stiff.position = world.nest.floor_below(stiff.position)
		stiff.normal = Vector2.UP
	stiff.bearing = ant.bearing + PI / 2.0
	scene.stiff.append(stiff)
	ant.burden = null
	ant.carried = Ant.Carried.NOTHING


# --- Digging for what is buried --------------------------------------------------------------------

# Which way something lies buried that this ant could dig out from here, as a unit vector, or zero if there is nothing.
func way_to_dig(ant: Ant, world: World) -> Vector2:
	if ant.scene_id != SceneSim.SceneId.SURFACE or ant.caste != Ant.Caste.WORKER or not does_it_lie(world):
		return Vector2.ZERO
	var source := _buried_near(ant.position, DIG_REACH, world.surface)
	if source == null:
		return Vector2.ZERO
	var way := source.position - ant.position
	return way.normalized() if way.length() > 0.15 else Vector2.from_angle(ant.bearing)


func _buried_near(place: Vector2, reach: float, surface: SurfaceSim) -> SurfaceSim.FoodSource:
	var found: SurfaceSim.FoodSource = null
	for source in surface.sources:
		if source.is_buried and source.crumbs > 0 and source.position.distance_to(place) <= reach:
			reach = source.position.distance_to(place)
			found = source
	return found


# The strokes that the player has made since the last tick.
func _dig(world: World, dt: float) -> void:
	var ant := world.find_ant(world.possessed_id) if world.possessed_id >= 0 else null
	if ant == null:
		return  # The player is in another nest of this colony, and the snow is the same for all of them (Kin).
	_digs_left = maxf(_digs_left - dt, 0.0)
	if ant.scene_id != SceneSim.SceneId.SURFACE or ant.plant_id >= 0:
		return
	var way := way_to_dig(ant, world)
	if way == Vector2.ZERO:
		ant.strokes_due = 0
	while ant.strokes_due > 0:
		ant.strokes_due -= 1
		_digs_left = DIGS_FOR
		var source := _buried_near(ant.position, DIG_REACH, world.surface)
		if source != null:
			_make_pit(source)
			world.report(SimEvent.Type.SNOW_DUG, SceneSim.SceneId.SURFACE, ant.position + way * DIGS_AHEAD, ant.id)
	if _digs_left > 0.0 and way != Vector2.ZERO:
		ant.wanted_bearing = way.angle()
		ant.bearing = rotate_toward(ant.bearing, ant.wanted_bearing, dt * 14.0)
	ant.digging = _digs_left > 0.0
	ant.bite_centre = ant.position + Vector2.from_angle(ant.bearing) * DIGS_AHEAD


func _make_pit(source: SurfaceSim.FoodSource) -> void:
	var index := _pit_at(source.position)
	if index < 0:
		if pits.size() >= MOST_PITS:
			pits.remove_at(0)
		pits.append(Vector3(source.position.x, source.position.y, 0.0))
		index = pits.size() - 1
	pits[index].z = minf(pits[index].z + PIT / strokes, PIT)
	pit_changes += 1
	if pits[index].z >= PIT * 0.98:
		source.is_buried = false


func _pit_at(place: Vector2) -> int:
	for i in range(pits.size()):
		if Vector2(pits[i].x, pits[i].y).distance_to(place) < 0.1:
			return i
	return -1


# --- Tracks, and new snow ---------------------------------------------------------------------------

func _leave_track(ant: Ant) -> void:
	if ant.position.distance_to(ant.last_track) < TRACK_STEP:
		return
	ant.last_track = ant.position
	tracks.append(Vector3(ant.position.x, ant.position.y, 1.0))
	if tracks.size() > MOST_TRACKS:
		tracks = tracks.slice(FORGETS)
	track_changes += 1


# New snow covers tracks and pits bit by bit, and what lies in the pits as well. When the snow has melted everything that
# is left comes to light.
func _cover(world: World, dt: float, lies: bool) -> void:
	if world.is_guest:
		return  # What lies under the snow is the same for both.
	_until_covers -= dt
	if _until_covers > 0.0:
		return
	_until_covers = COVERS_EVERY
	if not lies:
		if not tracks.is_empty() or not pits.is_empty():
			tracks.clear()
			pits.clear()
			track_changes += 1
			pit_changes += 1
		for source in world.surface.sources:
			source.is_buried = false
		return
	var falls := world.weather().rain if world.weather().snows else 0.0
	if falls > 0.0:
		_snow_on(falls * COVERS_EVERY / covers_in)
	for source in world.surface.sources:
		if source.crumbs > 0 and not source.is_buried and world.seasons().snow >= 1.0:
			var pit := _pit_at(source.position)
			source.is_buried = pit < 0 or pits[pit].z < PIT * BURIED_AT


func _snow_on(share: float) -> void:
	if not tracks.is_empty():
		var left := PackedVector3Array()
		for track in tracks:
			if track.z > share:
				left.append(Vector3(track.x, track.y, track.z - share))
		tracks = left
		track_changes += 1
	if not pits.is_empty():
		var left := PackedVector3Array()
		for pit in pits:
			if pit.z > share * PIT:
				left.append(Vector3(pit.x, pit.y, pit.z - share * PIT))
		pits = left
		pit_changes += 1
