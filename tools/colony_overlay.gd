# tools/colony_overlay.gd
# Watching the whole colony live (DESIGN.md §12). A button beside Tune switches between
# the player's ant and a view of everything, in which that ant lives by itself too.
# There this shows how the colony is doing, says which of the two scenes to look at,
# lets time go faster, because a colony takes about an hour to grow up, and starts another
# colony in place of this one.
class_name ColonyOverlay
extends CanvasLayer

# The button for the other view was tapped.
signal switched
# Restart was tapped, and tapped again to be sure.
signal restarted
# The button for the other scene was tapped.
signal scene_chosen(scene_id: SceneSim.SceneId)

# What the time buttons offer (WorldDriver.speed). 0 is a pause.
const SPEEDS: Array[int] = [0, 1, 4, 20, 60]

# Sizes in design pixels, to go with the tuning overlay's.
const SWITCH_WIDTH := 160.0
const FONT_SIZE := 28
# Seconds between two looks at the numbers. Any faster and nobody can read them.
const READING_TIME := 0.25
# Seconds over which the speed that is really reached is measured.
const SPEED_TIME := 1.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver

var _switch_button: TouchButton
var _speed_buttons: Array[TouchButton] = []
# Leads to the scene that is not on screen, and says which that is.
var _scene_button: TouchButton
var _shown_scene := SceneSim.SceneId.NEST
var _restart_button: TouchButton
# Runs while Restart asks to be sure.
var _sure_timer: Timer
var _numbers: Label
# The buttons for the rivals, and what they are up to. Only if there are any.
var _rival_row: HBoxContainer
var _raid_reading: Label
var _panel: PanelContainer
# Seconds until the next look at the numbers.
var _until_reading := 0.0
# The speed reached lately, as a multiple of the game's, and since when and which
# tick it is being measured again.
var _reached_speed := 1.0
var _measured_for := 0.0
var _ticks_before := 0
var _ants_lost := 0
var _larvae_lost := 0


func _ready() -> void:
	_switch_button = _new_button("Colony", switched.emit)
	_switch_button.size = Vector2(SWITCH_WIDTH, TuningOverlay.BUTTON_SIZE.y)
	_switch_button.is_on_game = true
	add_child(_switch_button)
	_scene_button = _new_button("Surface", _choose_scene)
	_scene_button.size = TuningOverlay.BUTTON_SIZE
	_scene_button.is_on_game = true
	add_child(_scene_button)
	_build_panel()
	driver.events_drained.connect(_count_deaths)
	# The game's own button stops the world as well.
	driver.speed_changed.connect(_show_speed)
	_sure_timer = Timer.new()
	_sure_timer.one_shot = true
	_sure_timer.timeout.connect(func() -> void: _restart_button.text = "Restart")
	add_child(_sure_timer)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


# Which of the two views is on screen now, and which scene is in it.
func show_watching(is_watching: bool, shown_scene: SceneSim.SceneId) -> void:
	_switch_button.text = "Your ant" if is_watching else "Colony"
	_scene_button.visible = is_watching
	_panel.visible = is_watching
	set_process(is_watching)
	_shown_scene = shown_scene
	_name_scene_button()
	_show_speed()


func _new_button(text: String, on_tap: Callable) -> TouchButton:
	var button := TouchButton.new()
	button.text = text
	button.custom_minimum_size = TuningOverlay.BUTTON_SIZE
	button.tapped.connect(on_tap)
	return button


# The numbers and the time buttons, in the corner where the hand-made nest has
# nothing but soil.
func _build_panel() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = TuningOverlay.PANEL_COLOUR
	box.set_corner_radius_all(TouchButton.CORNER_RADIUS)
	box.set_content_margin_all(TuningOverlay.GAP)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", box)
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", TuningOverlay.GAP)
	_panel.add_child(column)
	_numbers = Label.new()
	_numbers.add_theme_font_size_override("font_size", FONT_SIZE)
	_numbers.add_theme_color_override("font_color", TouchControl.TEXT_COLOUR)
	column.add_child(_numbers)

	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", TuningOverlay.GAP)
	column.add_child(time_row)
	for speed in SPEEDS:
		var button := _new_button("%dx" % speed if speed > 0 else "Pause", _set_speed.bind(speed))
		time_row.add_child(button)
		_speed_buttons.append(button)
	_restart_button = _new_button("Restart", _restart)
	time_row.add_child(_restart_button)
	time_row.add_child(_new_button("Worm", driver.send_worm))
	time_row.add_child(_new_button("Rain", driver.send_rain))
	time_row.add_child(_new_button("Season", driver.send_season))
	time_row.add_child(_new_button("Queen", driver.send_queen))
	_rival_row = HBoxContainer.new()
	_rival_row.add_theme_constant_override("separation", TuningOverlay.GAP)
	column.add_child(_rival_row)
	_rival_row.add_child(_new_button("Scout", driver.send_scout))
	_rival_row.add_child(_new_button("Raid", driver.send_raid))
	_raid_reading = Label.new()
	_raid_reading.add_theme_font_size_override("font_size", FONT_SIZE)
	_raid_reading.add_theme_color_override("font_color", TouchControl.TEXT_COLOUR)
	_rival_row.add_child(_raid_reading)


func _fit_to_screen() -> void:
	var area := TouchControl.safe_area(get_viewport())
	# To the right of the tuning overlay's own button. Its open panel leaves this
	# place free.
	_switch_button.position = Vector2(area.position.x + TuningOverlay.MARGIN + TuningOverlay.BUTTON_SIZE.x + TuningOverlay.GAP,
		TuningOverlay.MARGIN)
	_scene_button.position = _switch_button.position + Vector2(SWITCH_WIDTH + TuningOverlay.GAP, 0.0)
	# Both edges in one place: the panel grows to the left and up from there, to
	# the size that what is in it needs.
	var screen := get_viewport().get_visible_rect()
	_panel.offset_right = area.end.x - screen.end.x - TuningOverlay.MARGIN
	_panel.offset_left = _panel.offset_right
	_panel.offset_bottom = -TuningOverlay.MARGIN
	_panel.offset_top = _panel.offset_bottom


func _choose_scene() -> void:
	_shown_scene = SceneSim.SceneId.SURFACE if _shown_scene == SceneSim.SceneId.NEST else SceneSim.SceneId.NEST
	_name_scene_button()
	scene_chosen.emit(_shown_scene)


func _name_scene_button() -> void:
	_scene_button.text = "Surface" if _shown_scene == SceneSim.SceneId.NEST else "Nest"


# Takes a second tap, because there is no way back.
func _restart() -> void:
	if _sure_timer.is_stopped():
		_restart_button.text = "Sure?"
		_sure_timer.start(TuningOverlay.NOTICE_TIME)
	else:
		restarted.emit()


func _set_speed(speed: int) -> void:
	driver.speed = speed


func _show_speed() -> void:
	for i in range(SPEEDS.size()):
		_speed_buttons[i].is_chosen = SPEEDS[i] == driver.speed
	# What was reached before says nothing about the new speed.
	_reached_speed = driver.speed
	_measured_for = 0.0
	_ticks_before = driver.home.tick_count


func _count_deaths(events: Array[SimEvent]) -> void:
	for event in events:
		if event.type == SimEvent.Type.ANT_DIED:
			_ants_lost += 1
		elif event.type == SimEvent.Type.LARVA_DIED:
			_larvae_lost += 1


func _process(delta: float) -> void:
	_measured_for += delta
	if _measured_for >= SPEED_TIME:
		_reached_speed = (driver.home.tick_count - _ticks_before) / (_measured_for * driver.home.tick_hz)
		_measured_for = 0.0
		_ticks_before = driver.home.tick_count
	_until_reading -= delta
	if _until_reading <= 0.0:
		_until_reading = READING_TIME
		_numbers.text = _reading()


func _reading() -> String:
	var world := driver.home
	var ants := world.living_ants()
	var soldiers := ants.filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER).size()
	var lines: Array[String] = [
		"minute %d    %d ants: %d outside, %d soldiers" % [floori(world.tick_count / float(world.tick_hz) / 60.0),
			ants.size(), world.surface.ants.size(), soldiers],
		"%d larvae    %d food    room for %d    lost: %d ants, %d larvae" % [world.colony.larvae.size(),
			floori(world.colony.food), world.room(), _ants_lost, _larvae_lost],
		_worm_reading(world),
		# How the machine copes. If it cannot keep up with the speed asked for, that is
		# told too.
		"seed %d    %.2f ms a tick    %d fps%s" % [world.world_seed, driver.tick_msec, Engine.get_frames_per_second(),
			"    only %dx" % roundi(_reached_speed) if _reached_speed < driver.speed * 0.9 else ""],
	]
	if world.garden().is_on:
		lines.append(_garden_reading(world))
	if driver.kin.rivals != null:
		var rivals := driver.kin.rivals
		lines.append("rivals: %d ants    strength %d of 10    fallen: %d of yours, %d of theirs" % [rivals.world.living_ants().size(), roundi(rivals.luck * 10.0), rivals.brawl.lost[0], rivals.brawl.lost[1]])
		_raid_reading.text = _reading_of_raids(rivals.raiding, rivals.patrol)
	_rival_row.visible = driver.kin.rivals != null
	return "\n".join(lines)


# What the rivals are up to, what they have seen of you, and how many of yours are on patrol. In two lines, or the panel would get wider than its buttons and reach under the other one.
func _reading_of_raids(raiding: Raiding, patrol: Patrol) -> String:
	return "%s, for %s%s    patrol %d\nreckoned with %d of yours    raids %d    scouts %d back, %d lost" % [Raiding.Stage.keys()[raiding.stage].to_lower().replace("_", " "), Raiding.Want.keys()[raiding.want].to_lower(),
		"    you are weak" if raiding.weak_for > 0.0 else "", patrol.rounds.size(), roundi(raiding.reckoned), raiding.raids, raiding.scouts_home, raiding.scouts_lost]


# How much fungus there is to be had, how many leaves wait to be chewed, and where there is mould.
func _garden_reading(world: World) -> String:
	var tufts := 0
	var mouldy := 0
	var leaves := 0
	for plot in world.nest.plots:
		tufts += plot.tufts.size()
		leaves += plot.leaves.size()
		mouldy += plot.tufts.filter(func(tuft: Garden.Tuft) -> bool: return not tuft.is_healthy()).size()
	return "garden: %d to eat    %d leaves to chew    mould on %d of %d" % [world.garden().to_spare, leaves, mouldy, tufts]


func _worm_reading(world: World) -> String:
	var worm := world.raids().worm
	var share := roundi(world.colony.soldier_share() * 100.0)
	if worm == null:
		return "next worm in %d s    %d%% soldiers among new ants" % [ceili(world.raids().next_in), share]
	return "worm %s, %d of %d health    %d%% soldiers among new ants" % [Worm.State.keys()[worm.state].to_lower(),
		ceili(maxf(worm.health, 0.0)), roundi(worm.full_health), share]
