# game/hud/hands.gd
# Small moving hands that show what the thumb can do (DESIGN.md §15.5): walk, dig, use the
# button for taking up and putting down, climb a plant, drag an insect home, close a tunnel, raise the alarm, go on
# as a soldier, cut plants: a leaf by an arc, and a stem by strokes, pull mould out of the garden and chew leaves there, and as a young queen fly off and break the ground open. No words, and nothing that has to be tapped away. Each comes when there is a use for
# it, and only until it has been done once on this device.
class_name Hands
extends Control

enum Lesson { WALK, TAKE, GIVE, ALARM, CLOSE, DIG, SOLDIER, PULL, SLICE, GNAW, FLY, BREAK, REST, TUG, WEED, CHEW, CLIMB }
# How the hand moves: along with a finger on the glass, straight or in an arc, a tap, a finger that stays, or one that rubs to and fro.
enum Motion { SLIDE, TAP, HOLD, ARC, RUB }

# Which of them comes first if there is a use for several.
const ORDER: Array[Lesson] = [Lesson.TUG, Lesson.ALARM, Lesson.CLOSE, Lesson.BREAK, Lesson.FLY, Lesson.TAKE, Lesson.GIVE, Lesson.PULL, Lesson.WEED, Lesson.CHEW, Lesson.SLICE, Lesson.GNAW, Lesson.CLIMB, Lesson.WALK, Lesson.SOLDIER, Lesson.DIG, Lesson.REST]
# What the large button can do besides, and what is not easy to guess: for each of these a hand shows once that it can be pressed (since v0.11). Those lessons have a number of
# their own, which begins here, and are remembered by the name of the deed.
const DEEDS: Array[Handling.Deed] = [Handling.Deed.RAISE_QUEEN, Handling.Deed.FOUND_STORE, Handling.Deed.FOUND_NURSERY, Handling.Deed.PUT_DOWN_LARVA, Handling.Deed.TAKE_LARVA,
	Handling.Deed.FEED_LARVAE, Handling.Deed.GIVE_SIP, Handling.Deed.TAKE_APHID, Handling.Deed.PUT_DOWN_APHID, Handling.Deed.THROW_OFF, Handling.Deed.CLOSE_GALLERY, Handling.Deed.TAKE_ANT,
	Handling.Deed.PUT_DOWN_ANT, Handling.Deed.TAKE_RESIN, Handling.Deed.STICK_RESIN, Handling.Deed.TAKE_NEEDLES, Handling.Deed.LAY_ROOF, Handling.Deed.PRESS_CLAY, Handling.Deed.BITE,
	Handling.Deed.BUILD_WALL, Handling.Deed.FILL_HOLE, Handling.Deed.TAKE_ALONG, Handling.Deed.LAY_LEAF, Handling.Deed.TAKE_FUNGUS, Handling.Deed.PUT_DOWN_FUNGUS, Handling.Deed.FOUND_GARDEN,
	Handling.Deed.PLANT_FUNGUS, Handling.Deed.FOUND_LARDER, Handling.Deed.LAY_EGG, Handling.Deed.TAKE_DIRT]
const HELD_DEEDS: Array[Handling.Deed] = [Handling.Deed.PRESS_CLAY, Handling.Deed.BITE, Handling.Deed.BUILD_WALL, Handling.Deed.FILL_HOLE, Handling.Deed.TAKE_ALONG]
const FIRST_DEED := 100
const MEMORY_PATH := "user://hands.json"
# There has to be a use for it for so long before a hand comes, in seconds. And nobody is shown
# how to dig before they have played for so long, unless the nest is crowded.
const COMES_AFTER := 1.2
const DIGS_AFTER := 75.0
# Nor that they can go on as a soldier.
const GOES_ON_AFTER := 45.0
# From so many ants on the hand shows a worker that is far out that it could begin another nest there, and for no longer than this in all, in seconds.
const FOUNDS_FROM := 25
const SHOWN_LONG_ENOUGH := 20.0
# How long one round of it takes, in seconds, and so many of them before the hand rests for a
# while.
const ROUND := 2.3
const ROUNDS := 3
const RESTS := 4.0
# When in a round the finger lands, when it has got to the end of its way, and when it is gone.
const LANDS := 0.45
const ARRIVES := 1.35
const GONE := 1.9
# It walks somewhere at the lower left, where a thumb rests, as shares of the screen, and
# slides this far, in design pixels. To dig it sets off from the ant.
const WALKS_AT := Vector2(0.2, 0.66)
const WALKS := 190.0
const DIGS := 170.0
# The arc that it draws on a leaf: how large, in design pixels, and how far round, in radians.
const ARC_RADIUS := 95.0
const ARC_TURNS := PI * 1.1
# To get loose from a stranger (Brawl) it rubs so far to and fro, in design pixels, and so often in a round. There is no time to wait for it, so it comes at once.
const RUBS := 130.0
const RUBS_OFTEN := 3.0
# One has understood it after so many tugs.
const TUGGED_OFTEN := 5
# And chewing, after rubbing over a leaf so often.
const CHEWED_OFTEN := 6
# It shows how to climb a plant from so far away, in tiles.
const CLIMBS_FROM := 2.2
# Walking has been done once the thumb has steered for so long, in seconds, and dragging an insect too.
const WALKED_FOR := 0.8
# The hand, with the tip of its finger at the origin, as pieces with two round ends: from, to and
# radius, in design pixels. And how far it leans.
const PIECES: Array[Array] = [
	[Vector2(0, 15), Vector2(0, 84), 15.0], [Vector2(27, 66), Vector2(27, 96), 14.0], [Vector2(52, 72), Vector2(52, 98), 13.0],
	[Vector2(74, 82), Vector2(74, 100), 11.0], [Vector2(6, 104), Vector2(66, 106), 25.0], [Vector2(12, 134), Vector2(58, 134), 28.0],
	[Vector2(-10, 116), Vector2(-40, 90), 13.0],
]
const LEANS := -0.28
const EDGE := 4.0
const RIPPLE := 52.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var tile_render_size := 0.0
var deed_button: DeedButton
var alarm_button: AlarmButton
var caste_button: CasteButton
var wings_button: WingsButton
var moon_button: MoonButton

# What has been done once, by the name of the lesson.
var _done := {}
var _lesson := -1
# How long there has been a use for that, how long its hand has been there, how long the player
# has played, and for how long the thumb has steered so far, all in seconds.
var _useful_for := 0.0
var _shown_for := 0.0
var _played_for := 0.0
var _steered_for := 0.0
var _pulled_for := 0.0
var _was_held := false
var _tugged := 0
var _chewed := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # The thumb goes right through it.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEMORY_PATH)) if FileAccess.file_exists(MEMORY_PATH) else null
	if kept is Array:
		for lesson_name: Variant in kept:
			_done[lesson_name] = true
	driver.events_drained.connect(_hear)
	# While the colony rests the hands are not there, so this one is told.
	moon_button.rests.connect(_learn.bind(Lesson.REST))


func is_done(lesson: Lesson) -> bool:
	return _done.has(Lesson.keys()[lesson])


# What the hand shows now, by the name of the lesson or of the deed, or "". For the checks.
func shown() -> String:
	if _lesson < 0 or _useful_for < COMES_AFTER:
		return ""
	return Handling.Deed.keys()[_lesson - FIRST_DEED] if _lesson >= FIRST_DEED else Lesson.keys()[_lesson]


func is_deed_done(deed: Handling.Deed) -> bool:
	return _done.has(Handling.Deed.keys()[deed])


func _learn(lesson: Lesson) -> void:
	_note(Lesson.keys()[lesson])


func _note(lesson_name: String) -> void:
	if _done.has(lesson_name):
		return
	_done[lesson_name] = true
	var file := FileAccess.open(MEMORY_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_done.keys()))


func _process(delta: float) -> void:
	if driver.speed == 0 or not is_visible_in_tree():
		return
	_played_for += delta
	_notice(delta)
	var next := _next_lesson()
	if next != _lesson:
		_lesson = next
		_useful_for = 0.0
		_shown_for = 0.0
		queue_redraw()
	if _lesson < 0:
		return
	_useful_for += delta if _lesson != Lesson.TUG else COMES_AFTER
	if _useful_for >= COMES_AFTER:
		_shown_for += delta
		queue_redraw()
		var ant := driver.possessed_ant()
		if _lesson == Lesson.BREAK and _shown_for >= SHOWN_LONG_ENOUGH and ant != null and ant.caste == Ant.Caste.WORKER:
			_learn(Lesson.BREAK)  # Nobody has to found another nest.


# --- What has been done, and what there is a use for ------------------------------------------

func _notice(delta: float) -> void:
	if driver.input.move != Vector2.ZERO:
		_steered_for += delta
		if _steered_for >= WALKED_FOR:
			_learn(Lesson.WALK)
	var ant := driver.possessed_ant()
	if ant != null and ant.alarm_left > 0.0:
		_learn(Lesson.ALARM)
	if ant != null and ant.caste == Ant.Caste.SOLDIER:
		_learn(Lesson.SOLDIER)
	if ant != null and ant.plant_id >= 0:
		_learn(Lesson.CLIMB)
	if wings_button.is_held():
		_learn(Lesson.FLY)
	if ant != null and ant.insect_id >= 0 and driver.input.move != Vector2.ZERO:
		_pulled_for += delta
		if _pulled_for >= WALKED_FOR:
			_learn(Lesson.PULL)
	if deed_button.is_held() and not _was_held:
		if _is_a_tap(deed_button.shown_deed()):
			_note(Handling.Deed.keys()[deed_button.shown_deed()])
		match deed_button.shown_deed():
			Handling.Deed.TAKE_FOOD, Handling.Deed.TAKE_LARVA, Handling.Deed.TAKE_MEAT, Handling.Deed.DRINK:
				_learn(Lesson.TAKE)
			Handling.Deed.STORE_FOOD, Handling.Deed.FOUND_STORE, Handling.Deed.FEED_QUEEN, Handling.Deed.FEED_LARVAE, Handling.Deed.PUT_DOWN_FOOD, Handling.Deed.PUT_DOWN_LARVA, \
					Handling.Deed.STORE_MEAT, Handling.Deed.PUT_DOWN_MEAT, Handling.Deed.FOUND_LARDER:
				_learn(Lesson.GIVE)
	_was_held = deed_button.is_held()


func _hear(events: Array[SimEvent]) -> void:
	for event in events:
		if event.subject_id != driver.world.possessed_id:
			continue
		if event.type == SimEvent.Type.TILE_DUG:
			_learn(Lesson.DIG)
		elif event.type == SimEvent.Type.LEAF_CUT:
			_learn(Lesson.SLICE)
		elif event.type == SimEvent.Type.MOULD_PULLED:
			_learn(Lesson.WEED)
		elif event.type == SimEvent.Type.LEAF_CHEWED:
			_chewed += 1
			if _chewed >= CHEWED_OFTEN:
				_learn(Lesson.CHEW)
		elif event.type == SimEvent.Type.STEM_GNAWED:
			var ant := driver.possessed_ant()
			var plant := driver.world.surface.plants.find(ant.plant_id) if ant != null and ant.plant_id >= 0 else null
			if plant == null or Cutting.notch_to_go_on_with(plant) >= 0:
				_learn(Lesson.GNAW)  # One stroke may have been an accident.
		elif event.type == SimEvent.Type.TILE_COLLAPSED and driver.world.founding == null:
			_learn(Lesson.CLOSE)
		elif event.type == SimEvent.Type.GROUND_BROKEN:
			_learn(Lesson.BREAK)
		elif event.type == SimEvent.Type.ANT_TUGGED:
			_tugged += 1
			if _tugged >= TUGGED_OFTEN:
				_learn(Lesson.TUG)


func _next_lesson() -> int:
	for lesson in ORDER:
		if not is_done(lesson) and _is_useful(lesson):
			return lesson
	var deed := driver.world.deed()
	if _is_a_tap(deed) and not is_deed_done(deed) and deed_button.visible and driver.input.move == Vector2.ZERO:
		return FIRST_DEED + deed
	return -1


# Whether this deed has a lesson of its own. A young queen closes her shaft load by load, each with a tap, and only later on that takes a while (Closing).
func _is_a_tap(deed: Handling.Deed) -> bool:
	return deed in DEEDS or (deed == Handling.Deed.CLOSE_TUNNEL and driver.world.founding != null)


func _is_useful(lesson: Lesson) -> bool:
	var world := driver.world
	var ant := driver.possessed_ant()
	if ant == null:
		return false
	var raids := world.raids_for(ant.scene_id)
	var worm := raids.worm
	var is_worm_about := raids.is_about() and not worm.is_in_ground() and worm.state != Worm.State.LEAVING and worm.state != Worm.State.SINKING
	var deed := world.deed()
	match lesson:
		Lesson.TUG:
			return ant.was_held
		Lesson.WEED:
			return driver.input.move == Vector2.ZERO and not ant.is_abroad and ant.scene_id == SceneSim.SceneId.NEST and world.garden().is_on and world.garden().mouldy_near(world.nest, ant.position) != null
		Lesson.CLIMB:
			return driver.input.move == Vector2.ZERO and _plant_beside(ant) != null
		Lesson.CHEW:
			return driver.input.move == Vector2.ZERO and world.garden().can_rub(ant, world.nest)
		Lesson.WALK:
			return driver.input.move == Vector2.ZERO
		Lesson.TAKE:
			return deed in [Handling.Deed.TAKE_FOOD, Handling.Deed.TAKE_MEAT, Handling.Deed.DRINK] and ant.scene_id == SceneSim.SceneId.SURFACE
		Lesson.GIVE:
			return deed in [Handling.Deed.STORE_FOOD, Handling.Deed.STORE_MEAT, Handling.Deed.FEED_QUEEN]
		Lesson.SLICE:
			return driver.input.move == Vector2.ZERO and ant.carried == Ant.Carried.NOTHING and world.cutting().can_slice(ant, world)
		Lesson.GNAW:
			return driver.input.move == Vector2.ZERO and deed == Handling.Deed.NONE and world.cutting().way_to_gnaw(ant, world) != Vector2.ZERO
		Lesson.PULL:
			return deed == Handling.Deed.TAKE_HOLD or (ant.insect_id >= 0 and driver.input.move == Vector2.ZERO)
		Lesson.ALARM:
			# As soon as the player could know of it: by its smell, or because it is close.
			return is_worm_about and (raids.is_seen_from(ant.position, ant.scene_id) or world.nest.is_alarmed \
				or (ant.scene_id == SceneSim.SceneId.SURFACE and raids.is_smelled_from(ant.position, world.surface)))
		Lesson.CLOSE:
			return deed == Handling.Deed.CLOSE_TUNNEL and is_worm_about and is_done(Lesson.ALARM)
		Lesson.FLY:
			return wings_button.visible
		Lesson.REST:
			return moon_button.visible and moon_button.shown_matter() == Rest.Matter.NONE
		Lesson.BREAK:
			# A worker could do that wherever there is room for another nest, but it takes a colony that has some ants to spare.
			return deed == Handling.Deed.BREAK_GROUND and not deed_button.is_held() and driver.input.move == Vector2.ZERO and (ant.caste == Ant.Caste.WINGED or world.living_ants().size() >= FOUNDS_FROM)
		Lesson.SOLDIER:
			return caste_button.shows_soldier() and _played_for >= GOES_ON_AFTER and deed == Handling.Deed.NONE and not is_worm_about
		Lesson.DIG:
			return is_done(Lesson.WALK) and ant.scene_id == SceneSim.SceneId.NEST and ant.is_on_surface() and driver.input.move == Vector2.ZERO \
				and not is_worm_about and ant.carried == Ant.Carried.NOTHING and (_played_for >= DIGS_AFTER or world.nest.is_crowded)
	return false


# The plant beside it that carries an ant and has something up there that is of use, or null: leaves for the garden, or ripe seeds.
func _plant_beside(ant: Ant) -> Plant:
	var world := driver.world
	if ant.scene_id != SceneSim.SceneId.SURFACE or world.surface.plants == null or ant.plant_id >= 0 or ant.altitude > 0.0 or ant.carried != Ant.Carried.NOTHING or ant.caste != Ant.Caste.WORKER:
		return null
	var found: Plant = null
	for plant: Plant in world.surface.plants.near(ant.position, CLIMBS_FROM):
		if Climbing.carries(plant) and (world.garden().is_on or plant.seeds > 0) and (found == null or plant.place.distance_to(ant.position) < found.place.distance_to(ant.position)):
			found = plant
	return found


# --- Drawing the hand -------------------------------------------------------------------------

func _draw() -> void:
	if _lesson < 0 or _useful_for < COMES_AFTER:
		return
	var cycle := ROUND * ROUNDS + RESTS
	var in_cycle := fposmod(_shown_for, cycle)
	if in_cycle >= ROUND * ROUNDS:
		return
	var at := fposmod(in_cycle, ROUND)
	var motion := Motion.TAP
	var from := Vector2.ZERO
	var way := Vector2.ZERO
	match _lesson:
		Lesson.TUG:
			motion = Motion.RUB
			from = size * WALKS_AT
			way = Vector2.RIGHT * RUBS
		Lesson.WALK:
			motion = Motion.SLIDE
			from = size * WALKS_AT
			way = _along_the_ground() * WALKS
		Lesson.CHEW:
			motion = Motion.RUB
			var ant := driver.possessed_ant()
			from = get_viewport().get_canvas_transform() * (driver.drawn_pose(ant).position * tile_render_size) - Vector2(RUBS * 0.5, 0.0)
			way = Vector2.RIGHT * RUBS
		Lesson.CLIMB when _plant_beside(driver.possessed_ant()) != null:
			motion = Motion.SLIDE
			var ant := driver.possessed_ant()
			from = get_viewport().get_canvas_transform() * (driver.drawn_pose(ant).position * tile_render_size)
			way = ant.position.direction_to(_plant_beside(ant).place) * WALKS
		Lesson.DIG, Lesson.WEED:
			motion = Motion.SLIDE
			var ant := driver.possessed_ant()
			from = get_viewport().get_canvas_transform() * (driver.drawn_pose(ant).position * tile_render_size)
			way = -ant.normal * DIGS
		Lesson.SLICE:
			motion = Motion.ARC
			from = size * WALKS_AT + Vector2(0.0, -ARC_RADIUS)
		Lesson.GNAW:
			motion = Motion.SLIDE
			from = size * WALKS_AT
			way = driver.world.cutting().way_to_gnaw(driver.possessed_ant(), driver.world) * DIGS
		Lesson.PULL when driver.possessed_ant().insect_id >= 0:
			motion = Motion.SLIDE
			var ant := driver.possessed_ant()
			from = get_viewport().get_canvas_transform() * (driver.drawn_pose(ant).position * tile_render_size)
			way = ant.position.direction_to(driver.world.surface.nearest_entrance(ant.position).place) * WALKS
		Lesson.ALARM:
			from = alarm_button.global_position + alarm_button.size / 2.0
		Lesson.SOLDIER:
			from = caste_button.global_position + caste_button.size / 2.0
		Lesson.FLY:
			from = wings_button.global_position + wings_button.size / 2.0
		Lesson.REST:
			from = moon_button.global_position + moon_button.size / 2.0
		Lesson.CLOSE, Lesson.BREAK:
			motion = Motion.HOLD
			from = deed_button.global_position + deed_button.size / 2.0
		_:
			if _lesson >= FIRST_DEED and ((_lesson - FIRST_DEED) as Handling.Deed) in HELD_DEEDS:
				motion = Motion.HOLD
			from = deed_button.global_position + deed_button.size / 2.0
	_draw_round(at, motion, from, way)


# A way to walk on whatever the ant stands on: rather to the right than to the left.
func _along_the_ground() -> Vector2:
	var ant := driver.possessed_ant()
	if ant == null or ant.scene_id == SceneSim.SceneId.SURFACE:
		return Vector2.RIGHT
	var along := Vector2(-ant.normal.y, ant.normal.x)
	return along if along.x >= 0.0 else -along


func _draw_round(at: float, motion: Motion, from: Vector2, way: Vector2) -> void:
	var opacity := smoothstep(0.0, 0.3, at) * (1.0 - smoothstep(GONE - 0.3, GONE, at))
	if opacity <= 0.0:
		return
	var lifts := ARRIVES if motion != Motion.TAP else LANDS + 0.28
	var is_down := at >= LANDS and at < lifts
	var gone := smoothstep(LANDS + 0.1, ARRIVES, at)
	var tip := from + way * gone if motion != Motion.ARC else _on_arc(from, gone)
	if motion == Motion.RUB:
		tip = from + way * (0.5 - 0.5 * cos(gone * TAU * RUBS_OFTEN))
	# It comes down onto the glass, and goes up from it again.
	var above := 26.0 * (1.0 - smoothstep(LANDS - 0.2, LANDS, at) + smoothstep(lifts, lifts + 0.2, at))
	if (motion == Motion.SLIDE or motion == Motion.RUB) and at >= LANDS:
		_draw_capsule(from, tip if motion == Motion.SLIDE else from + way, 11.0, Color(TouchControl.TEXT_COLOUR, 0.4 * opacity))
	if motion == Motion.ARC and gone > 0.02:
		var trail := PackedVector2Array()
		for i in range(25):
			trail.append(_on_arc(from, gone * i / 24.0))
		draw_polyline(trail, Color(TouchControl.TEXT_COLOUR, 0.4 * opacity), 22.0, true)
	if at >= LANDS:
		var spread := smoothstep(LANDS, LANDS + 0.5, at)
		draw_arc(from if motion == Motion.SLIDE or motion == Motion.ARC else tip, RIPPLE * (0.4 + 0.6 * spread), 0.0, TAU, 40, Color(TouchControl.TEXT_COLOUR, (1.0 - spread) * opacity), 5.0, true)
	if motion == Motion.HOLD and is_down:
		draw_arc(tip, RIPPLE, -PI / 2.0, -PI / 2.0 + TAU * inverse_lerp(LANDS, ARRIVES, at), 40, Color(TouchControl.TEXT_COLOUR, opacity), 7.0, true)
	for edge: float in [EDGE, 0.0]:
		var colour := Color(0.1, 0.07, 0.05, opacity) if edge > 0.0 else Color(TouchControl.TEXT_COLOUR, opacity)
		for piece in PIECES:
			_draw_capsule(tip + (piece[0] + Vector2(above * 0.4, above)).rotated(LEANS), tip + (piece[1] + Vector2(above * 0.4, above)).rotated(LEANS), piece[2] + edge, colour)


# So far along an arc that begins here and goes round to the right and down.
func _on_arc(from: Vector2, gone: float) -> Vector2:
	return from + Vector2(0.0, ARC_RADIUS) + Vector2.from_angle(-PI / 2.0 + ARC_TURNS * gone) * ARC_RADIUS


func _draw_capsule(from: Vector2, to: Vector2, radius: float, colour: Color) -> void:
	var points := PackedVector2Array()
	var along := (to - from).normalized() if to.distance_to(from) > 0.1 else Vector2.RIGHT
	for i in range(13):
		points.append(to + along.rotated(PI * i / 12.0 - PI / 2.0) * radius)
	for i in range(13):
		points.append(from - along.rotated(PI * i / 12.0 - PI / 2.0) * radius)
	draw_colored_polygon(points, colour)
