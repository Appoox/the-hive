# sim/frost.gd
# How cold it gets in the nest in winter (DESIGN.md §10.6). Frost creeps down from the top of the ground, slowly, so the
# deep chambers stay warm the longest. Cold air comes in much faster, through every shaft that is open, and gets as far
# as the tunnels go. A closed tunnel keeps it out (Closing). Where many ants sit close together it stays a little warmer.
#
# In the frost larvae stop growing, and die after a while. Ants only get stiff, and are quick again when it is warm.
class_name Frost
extends RefCounted

# What WorldState leaves out.
const NOT_KEPT: Array[String] = ["_air_tiles", "_air_from", "_air_by", "_air_is_for"]
# The keys this class reads from the "frost" section of data/tuning.json: those that must be above 0, and
# those that may be 0 too.
const ABOVE_ZERO: Array[String] = ["draught_takes", "thaws_in", "gone_in", "larva_dies_in", "stiff_speed", "closes_in"]
const ZERO_OR_MORE: Array[String] = ["creeps_down", "draught_loses", "ant_warms", "closes_after"]
# It is worked out anew once in so many seconds.
const LOOKS_EVERY := 1.0
# From this on it is frozen, on a scale from 0, which is as warm as ever, to 1, as cold as outside. And from this on it is
# too cold for the brood to stay, a little earlier.
const FROZEN := 0.5
const TOO_COLD := 0.4
# In the ground, the way from where it is as cold as outside to where nothing is to be felt of it, in tiles. And below which share of the cold of winter
# outside it goes away again: that is when the sign at the top changes to spring.
const SOFT := 2.0
const THAWS_BELOW := 0.55
# An ant warms every place that is no further from it than this, in tiles, and all of them together by no more than that.
const WARMS := 2.0
const MOST_WARMTH := 0.5
# Between these an ant gets stiffer and stiffer.
const STIFF_FROM := 0.35
const STIFF_AT := 0.85
# What comes in through a shaft counts as inside once it has got so deep, in tiles, in so many of them.
const INSIDE := 4.0
const INSIDE_TILES := 6

# Whether there is any frost at all in this game: without the section there is none.
var is_on := false
# How cold it is in each tile, open or not, as Terrain.open_tiles counts them, from 0 to 1. Whether it is cold anywhere,
# and a number that goes up whenever that has changed, so that whoever draws it can tell.
var cold := PackedFloat32Array()
# The same, but a wall is as cold as the air beside it. That is what somebody on it feels, and where hoarfrost grows.
var felt := PackedFloat32Array()
var is_any := false
var changes := 0
# How deep the frost has got in the ground, in tiles, and how deep it was at most in this winter.
var front := 0.0
var deepest := 0.0
# In how many tiles inside the nest it is frozen because of each entrance, by its ID. And whether the air from there gets
# to the brood, the queen or a store, 1 or 0.
var let_in := PackedInt32Array()
var gets_to_them := PackedByteArray()

# How many tiles deeper the frost in the ground gets in a minute.
var creeps_down := 0.0
# How many seconds cold air takes for each tile of its way, and how much warmer it is after that.
var draught_takes := 1.0
var draught_loses := 0.0
# How much one ant warms the place around it. How long it takes until a chamber is warm again, in seconds.
var ant_warms := 0.0
var thaws_in := 1.0
# How long it takes in spring until there is no frost left in the ground, in seconds, however deep it is.
var gone_in := 1.0
# How long a larva lives in the frost, in seconds, and how fast an ant is that is quite stiff, as a share.
var larva_dies_in := 1.0
var stiff_speed := 1.0
# For how many seconds it has to be frozen inside until workers begin to close the shafts, and how long one of them
# takes for each (Wintering).
var closes_after := 0.0
var closes_in := 1.0

var _width := 0
var _until_look := 0.0
# The tiles that air from outside gets to (Terrain.tiles_with_air), and by which entrance, by its ID. And how often the
# ground had changed when that was looked at.
var _air_tiles := PackedInt32Array()
var _air_from := PackedInt32Array()
var _air_by := PackedInt32Array()
var _air_is_for := -1


# Reads and checks the "frost" tuning section. Returns null after push_error if anything is missing or out of range.
static func from_dict(frost_tuning: Dictionary) -> Frost:
	if not is_tuning_valid(frost_tuning):
		return null
	var frost := Frost.new()
	frost.retune(frost_tuning)
	return frost


static func is_tuning_valid(frost_tuning: Dictionary) -> bool:
	return frost_tuning.is_empty() or TuningCheck.passes("Frost", frost_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(frost_tuning: Dictionary) -> void:
	is_on = not frost_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE:
		if is_on:
			set(key, float(frost_tuning[key]))


# One tick of `dt` seconds.
func update(world: World, dt: float) -> void:
	if not is_on:
		return
	var outside := world.seasons().cold()
	if outside >= THAWS_BELOW or (outside > 0.0 and world.seasons().current() != Seasons.Season.SPRING):
		front += creeps_down / 60.0 * dt * outside
		deepest = front
	else:
		# Until v0.11 it went as slowly as it had come, and four of the ten minutes of spring were over before the last chamber was warm.
		outside = 0.0
		front = maxf(front - maxf(deepest, front) / gone_in * dt, 0.0)
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_EVERY
		_spread(world.nest, outside)
	for ant in world.nest.everybody():
		ant.chill = smoothstep(STIFF_FROM, STIFF_AT, at(ant.position)) if is_any else 0.0


# How cold it is at a place in the nest, from 0 to 1. Whoever is on a wall or a floor feels the air beside it.
func at(place: Vector2) -> float:
	if not is_any:
		return 0.0
	var x := floori(place.x)
	var index := floori(place.y) * _width + x
	if x < 0 or x >= _width or index < 0 or index >= felt.size():
		return 0.0
	return felt[index]


# Whether it is frozen there, and whether it is getting too cold for the brood.
func is_frozen(place: Vector2) -> bool:
	return is_any and at(place) >= FROZEN


func is_too_cold(place: Vector2) -> bool:
	return is_any and at(place) >= TOO_COLD


# The larvae that have been in the frost for too long, in their beds or in somebody's jaws. They are gone from the
# colony then. One that is brought away in time gets over it as fast.
func take_frozen(world: World, dt: float) -> Array[Colony.Larva]:
	var dead: Array[Colony.Larva] = []
	if not is_on:
		return dead
	for larva in world.colony.larvae:
		if larva.scene_id == world.nest.id and is_frozen(larva.place):
			larva.frozen_for += dt
			if larva.frozen_for >= larva_dies_in:
				dead.append(larva)
		elif larva.frozen_for > 0.0:
			larva.frozen_for = maxf(larva.frozen_for - dt, 0.0)
	for larva in dead:
		world.colony.larvae.erase(larva)
	return dead


# --- How it spreads -----------------------------------------------------------------------------

# Works out how cold it is everywhere, one look later. Air comes in at every entrance and gets from tile to tile, by the
# shortest way. So a tile gets cold only after the one that the air comes from, and as soon as that is cut off it gets
# warm again.
func _spread(nest: NestSim, outside: float) -> void:
	var terrain := nest.terrain
	_width = terrain.width_tiles()
	if cold.size() != terrain.open_tiles.size():
		cold.resize(terrain.open_tiles.size())
	if outside <= 0.0 and front <= 0.0 and not is_any:
		return
	if outside > 0.0 and _air_is_for != terrain.changes():
		_find_ways_of_air(nest)
	let_in.resize(nest.entrances.size())
	let_in.fill(0)
	var warmth := _warmth_of(nest.ants)
	var getting_cold := 1.0 - exp(-LOOKS_EVERY / draught_takes)
	var getting_warm := 1.0 - exp(-LOOKS_EVERY / thaws_in)
	is_any = false
	var has_air := PackedByteArray()
	has_air.resize(cold.size())
	for i in range(_air_tiles.size() if outside > 0.0 else 0):
		var index := _air_tiles[i]
		has_air[index] = 1
		# A roof keeps most of the cold out (Roof).
		var air := outside * nest.entrances[_air_by[i]].draught if _air_from[i] < 0 else cold[_air_from[i]] - draught_loses
		_take(index, maxf(air, _in_ground(index)) - float(warmth.get(index, 0.0)), getting_cold, getting_warm)
		if cold[index] >= FROZEN and index >= INSIDE * _width:
			let_in[_air_by[i]] += 1
	for index in range(cold.size()):
		if has_air[index] == 0 and (cold[index] > 0.0 or index < (front + 1.0) * _width):
			_take(index, _in_ground(index) - float(warmth.get(index, 0.0)), getting_cold, getting_warm)
	_feel(terrain.open_tiles)
	changes += 1


# Makes every wall as cold as the coldest air beside it.
func _feel(open: PackedByteArray) -> void:
	felt = cold.duplicate()
	for index in range(open.size()):
		if open[index] == 0 or cold[index] <= 0.0:
			continue
		var x := index % _width
		for other: int in [index - _width, index + _width, index - 1 if x > 0 else -1, index + 1 if x < _width - 1 else -1]:
			if other >= 0 and other < open.size() and open[other] == 0 and felt[other] < cold[index]:
				felt[other] = cold[index]


# Where air from outside gets to now, and by which entrance.
func _find_ways_of_air(nest: NestSim) -> void:
	_air_is_for = nest.terrain.changes()
	var ways := nest.terrain.tiles_with_air()
	_air_tiles = ways[0]
	_air_from = ways[1]
	_air_by.resize(_air_tiles.size())
	var by: Dictionary[int, int] = {}
	for i in range(_air_tiles.size()):
		by[_air_tiles[i]] = _entrance_at(nest, _air_tiles[i] + 0.5) if _air_from[i] < 0 else by[_air_from[i]]
		_air_by[i] = by[_air_tiles[i]]
	gets_to_them.resize(nest.entrances.size())
	gets_to_them.fill(0)
	var places := PackedVector2Array([nest.nursery, nest.queen.place])
	for store in nest.stores:
		places.append(store.place)
	for place in places:
		var tile := floori(place.y) * _width + floori(place.x)
		if by.has(tile):
			gets_to_them[by[tile]] = 1


func _take(index: int, target: float, getting_cold: float, getting_warm: float) -> void:
	var before := cold[index]
	target = maxf(target, 0.0)
	var now := before + (target - before) * (getting_cold if target > before else getting_warm)
	cold[index] = now if now > 0.005 else 0.0
	is_any = is_any or cold[index] > 0.0


# How cold the ground itself is at this depth.
func _in_ground(index: int) -> float:
	return clampf((front - floorf(index / float(_width)) - 0.5) / SOFT, 0.0, 1.0)


# How much warmer the ants make each tile, by its place in open_tiles.
func _warmth_of(ants: Array[Ant]) -> Dictionary[int, float]:
	var warmth: Dictionary[int, float] = {}
	if ant_warms <= 0.0:
		return warmth
	var reach := floori(WARMS)
	for ant in ants:
		var tile := Vector2i(floori(ant.position.x), floori(ant.position.y))
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				if Vector2(x, y).length() <= WARMS and tile.x + x >= 0 and tile.x + x < _width:
					var index := (tile.y + y) * _width + tile.x + x
					warmth[index] = minf(float(warmth.get(index, 0.0)) + ant_warms, MOST_WARMTH)
	return warmth


# The entrance that this place at the top of the ground belongs to: its ID.
func _entrance_at(nest: NestSim, x: float) -> int:
	var nearest := 0
	for entrance in nest.entrances:
		if absf(entrance.x - x) < absf(nest.entrances[nearest].x - x):
			nearest = entrance.id
	return nearest
