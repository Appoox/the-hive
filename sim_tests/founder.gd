# A young queen by a player's thumb, for the tests and for measuring: she flies over to the other land, lands, breaks the ground, digs a chamber, shuts
# herself in, and raises her first brood (Swarming, Founding).
extends RefCounted

# How deep down she digs her chamber, in tiles.
const CHAMBER_AT := 4.2

var kin: Kin
# How many eggs she lays, and where on the other land she wants to land, in tiles from the edge that she comes over and from the top.
var eggs := 5
var lands_at := Vector2(30.0, 40.0)
# What she has done so far, with the second when, for whoever wants to know.
var did: Array[String] = []
var _digs_for := 0
var _is_deep_enough := false
var _was_on_floor := false
var _was_held := false
var _way := 1.0
var _last_deed := Handling.Deed.NONE
# Which edge of the land she has come over: -1 for the left one, 1 for the right one, and 0 as long as she has not.
var _came_from := 0


func _init(family: Kin) -> void:
	kin = family


# A young queen who has mated, in the air close to the edge beyond which the other land lies.
static func at_edge(family: Kin) -> Ant:
	var world := family.world()
	var flyer := world._add_colony_ant(Ant.Caste.WINGED, world.nest.granary)
	flyer.mated = 1.0
	world.go_out(flyer)
	world.go_on_as(flyer)
	flyer.is_steered = true
	var way := family.side_from(family.here)
	flyer.position = Vector2(world.surface.size.x - 6.0 if way > 0 else 6.0, 30.0)
	flyer.bearing = 0.0 if way > 0 else PI
	world.swarming().take_off(flyer, world)
	return flyer


func queen() -> Ant:
	var ant := kin.world().find_ant(kin.world().possessed_id)
	return ant if ant != null and ant.caste == Ant.Caste.WINGED else null


# One tick. Returns whether there is still something for her to do.
func go_on() -> bool:
	var she := queen()
	if she == null:
		return false
	kin.tick(_what_next(she, kin.world()))
	return queen() != null


# Until she is through, or for so many seconds at most.
func run(seconds: float) -> void:
	for i in range(roundi(seconds * 20.0)):
		if not go_on():
			return


func _note(what: String) -> void:
	if did.is_empty() or not did[-1].begins_with(what):
		did.append("%s %.1f" % [what, kin.world().tick_count / 20.0])


func _press(input: TickInput) -> TickInput:
	input.act = not _was_held
	_was_held = input.act
	return input


func _what_next(she: Ant, world: World) -> TickInput:
	var input := TickInput.new()
	var way := float(kin.side_from(0))
	if world.founding == null:
		input.move = Vector2(way, 0.0)
		return input
	if _came_from == 0:
		_came_from = -1 if she.position.x < world.surface.size.x / 2.0 else 1
	var deed := world.deed()
	if deed != _last_deed:
		# The thumb lifts before it does something else.
		_last_deed = deed
		_was_held = false
		return input
	if she.altitude > 0.0:
		var goal := Vector2(lands_at.x if _came_from < 0 else world.surface.size.x - lands_at.x, lands_at.y)
		var to := goal - she.position
		input.move = to.normalized()
		if to.length() < 6.0 and deed == Handling.Deed.LAND:
			_note("lands")
			return _press(input)
		return input
	if she.scene_id == world.surface.id:
		if deed == Handling.Deed.SHED_WINGS:
			_note("sheds")
			return _press(input)
		if deed == Handling.Deed.BREAK_GROUND:
			_note("breaks")
			input.act = true
			_was_held = true
			return input
		_was_held = false
		input.move = (world.surface.size / 2.0 - she.position).normalized()
		return input
	return _below(she, world, deed, input)


func _below(she: Ant, world: World, deed: Handling.Deed, input: TickInput) -> TickInput:
	var founding := world.founding
	if not founding.is_shut_in(she, world) and deed == Handling.Deed.CLOSE_TUNNEL:
		_note("closes")
		input.act = true
		return input
	if world.colony.larvae.is_empty() and founding.floor_length(she, world) < Founding.FLOOR_TO_LAY + 1.0:
		_is_deep_enough = _is_deep_enough or she.position.y >= CHAMBER_AT
		if not _is_deep_enough:
			_note("digs down")
			# Down the shaft, and on into the ground at its end.
			if she.normal.y < -0.55 and she.position.y > 1.0:
				input.dig = true
				input.aim = Vector2.DOWN
			else:
				input.move = Vector2.DOWN
			return input
		_note("widens")
		if she.normal.y < -0.6:
			_was_on_floor = true
			input.move = Vector2(_way, 0.0)  # To the wall on that side.
		elif she.normal.y > 0.5:
			_was_on_floor = false
			input.move = Vector2(_way, 0.0)  # Along the ceiling.
		elif _was_on_floor and she.normal.x * _way < -0.5:
			input.dig = true
			input.aim = Vector2(_way, 0.0)
			_digs_for += 1
			if _digs_for > 70:
				_digs_for = 0
				_way = -_way  # On the other side for a while.
		else:
			input.move = Vector2.DOWN
		return input
	if deed == Handling.Deed.PLANT_FUNGUS:
		_note("plants")
		return _press(input)
	# The hungriest larva first, and an egg whenever there is nobody to feed.
	var wanted := world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return world.colony.is_due(larva, Founding.HUNGRY_FROM))
	if founding.hungry_larva_near(she, world) != null:
		_note("feeds")
		return _press(input)
	if not wanted.is_empty():
		var to: float = wanted[0].place.x - she.position.x
		input.move = Vector2(signf(to), 0.0) if she.normal.y < -0.6 else Vector2(signf(to), 1.0).normalized()
		_was_held = false
		return input
	if world.colony.larvae.size() < eggs and deed == Handling.Deed.LAY_EGG and world.tick_count % 12 == 0 and not did.any(func(line: String) -> bool: return line.begins_with("feeds")):
		_note("lays")
		_was_held = false
		return _press(input)
	if she.normal.y > -0.6:
		input.move = Vector2(0.0, 1.0)
	_was_held = false
	return input
