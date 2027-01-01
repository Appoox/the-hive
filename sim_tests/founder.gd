# A young queen by a player's thumb, for the tests and for measuring: she flies to where there is room for a nest, lands, breaks the ground, digs a chamber, shuts
# herself in, and raises her first brood (Swarming, Founding).
extends RefCounted

# How deep down she digs her chamber, in tiles.
const CHAMBER_AT := 4.2

var kin: Kin
# How many eggs she lays, and where on wild land she wants to land, in tiles from the edge that she comes over and from the top.
var eggs := 5
var lands_at := Vector2(30.0, 40.0)
# Where on the land of her own colony she wants to found one: the nearest place where there is room, unless somebody has said so already.
var founds_at := Vector2.INF
# How many she has laid, and how much wider than it has to be she makes her chamber, in tiles.
var laid := 0
var wider := 1.0
# What she has done so far, with the second when, for whoever wants to know.
var did: Array[String] = []
var _digs_for := 0
var _is_deep_enough := false
var _is_wide_enough := false
var _was_on_floor := false
var _was_held := false
var _way := 1.0
var _last_deed := Handling.Deed.NONE
# Which edge of the land she has come over: -1 for the left one, 1 for the right one, and 0 as long as she has not.
var _came_from := 0


func _init(family: Kin) -> void:
	kin = family


# A young queen who has mated and has just taken off from the hill of her nest.
static func in_the_air(family: Kin) -> Ant:
	var world := family.world()
	var flyer := world._add_colony_ant(Ant.Caste.WINGED, world.nest.granary)
	flyer.mated = 1.0
	world.go_out(flyer)
	world.go_on_as(flyer)
	flyer.is_steered = true
	flyer.position = world.surface.entrances[0].place + Vector2(0.0, 3.0)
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
	if world.founding == null:
		return _look_for_place(she, world, input)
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


# Over the land of her own colony: to the nearest place where there is room for another nest, and there she throws off her wings.
func _look_for_place(she: Ant, world: World, input: TickInput) -> TickInput:
	if founds_at == Vector2.INF:
		for y in range(6, int(world.surface.size.y) - 6, 2):
			for x in range(6, int(world.surface.size.x) - 6, 2):
				var place := Vector2(x, y)
				if place.distance_to(she.position) < founds_at.distance_to(she.position) and [Vector2.ZERO, Vector2(2.0, 0.0), Vector2(-2.0, 0.0), Vector2(0.0, 2.0), Vector2(0.0, -2.0)].all(
						func(off: Vector2) -> bool: return Founding.has_room_for_nest(place + off, world.surface)):
					founds_at = place
	var deed := world.deed()
	if deed != _last_deed:
		_last_deed = deed
		_was_held = false
		return input
	var to := founds_at - she.position
	if she.altitude <= 0.0 and deed == Handling.Deed.SHED_WINGS:
		_note("sheds")
		return _press(input)
	if deed == Handling.Deed.LAND and to.length() < 5.0:
		_note("lands")
		return _press(input)
	_was_held = false
	input.move = to.normalized()
	return input


func _below(she: Ant, world: World, deed: Handling.Deed, input: TickInput) -> TickInput:
	var founding := world.founding
	if she.carried == Ant.Carried.SPOIL:
		# Into the shaft with it, from right below.
		if deed == Handling.Deed.CLOSE_TUNNEL:
			_note("fills")
			return _press(input)
		input.move = _toward(she, Vector2(world.nest.entrances[0].x, 2.6), world)
		_was_held = false
		return input
	if founding.floor_length(she, world) >= Founding.FLOOR_TO_LAY + wider:
		_is_wide_enough = true
	if not _is_wide_enough and world.colony.larvae.is_empty():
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
	# What she has dug out lies all around her.
	var is_any_left := world.nest.spoil.any(func(pile: Hauling.Pile) -> bool: return not pile.is_in_shaft)
	if is_any_left and world.nest.plugs.is_empty():
		if deed == Handling.Deed.TAKE_DIRT:
			_note("takes")
			return _press(input)
		_was_held = false
		var nearest := Vector2.INF
		for pile in world.nest.spoil:
			for cell in pile.cells if not pile.is_in_shaft else ([] as Array[Vector2i]):
				var place := world.nest.terrain.cell_centre(cell)
				if place.distance_to(she.position) < nearest.distance_to(she.position):
					nearest = place
		input.move = _toward(she, nearest, world)
		return input
	if not world.nest.plugs.is_empty() and not founding.is_shut_in(she, world):
		return input  # It has only just been closed.
	if not founding.is_shut_in(she, world):
		# There was not enough of it. She digs a little more.
		_note("digs more")
		wider += 0.4
		_is_wide_enough = false
		return input
	if deed == Handling.Deed.PLANT_FUNGUS:
		_note("plants")
		return _press(input)
	# The hungriest larva first, and an egg whenever there is nobody to feed.
	var wanted := world.colony.larvae.filter(func(larva: Colony.Larva) -> bool: return world.colony.is_due(larva, Founding.HUNGRY_FROM))
	if founding.hungry_larva_near(she, world) != null:
		_note("feeds")
		return _press(input)
	if not wanted.is_empty() and founding.body_left >= 1.0:
		var to: float = wanted[0].place.x - she.position.x
		input.move = Vector2(signf(to), 0.0) if she.normal.y < -0.6 else Vector2(signf(to), 1.0).normalized()
		_was_held = false
		return input
	if laid < eggs and deed == Handling.Deed.LAY_EGG and not founding.is_short(world, founding.first_meals + 1):
		_note("lays")
		if not _was_held:
			laid += 1
		return _press(input)
	_was_held = false
	if she.normal.y > -0.6:
		input.move = Vector2(0.0, 1.0)
	elif founding.has_bit or (laid < eggs and founding.ripe_in <= 0.0 and world.nest.queen.doing == Queen.Doing.MOVING):
		# There is no room here. She goes to and fro.
		var ends := world.nest.floor_ends(world.nest.floor_below(she.position - Vector2(0.0, 0.2)))
		if she.position.x < ends.x + 0.8:
			_way = 1.0
		elif she.position.x > ends.y - 0.8:
			_way = -1.0
		input.move = Vector2(_way, 0.0)
	return input


# Which way the thumb has to point so that she gets to a place in the nest.
func _toward(she: Ant, place: Vector2, world: World) -> Vector2:
	if not she.is_on_surface():
		return Vector2.ZERO
	var way := world.nest.way_to_place(place.snapped(Vector2(0.5, 0.5)), world.movement())
	var segments := Surface.segments_in(world.nest.terrain, she.square)
	if she.segment_index >= segments.size():
		return Vector2.DOWN
	var segment: Surface.Segment = segments[she.segment_index]
	match way.way_from(she.square, she.segment_index):
		DistanceField.Way.FORWARD:
			return segment.direction()
		DistanceField.Way.BACKWARD:
			return -segment.direction()
		DistanceField.Way.ACROSS:
			return segment.normal()
	return (place - she.position).normalized()
