# tools/colony_overlay.gd
# Watching a whole colony live (DESIGN.md §12). A button beside Tune switches between
# the game, with its one ant, and a colony living by itself. Over the colony it shows
# how that is doing, lets its time go faster, because a colony takes 40 minutes to
# grow up, and says which of the two scenes to look at.
class_name ColonyOverlay
extends CanvasLayer

# The button for the other view was tapped.
signal switched
# The button for the other scene was tapped.
signal scene_chosen(scene_id: SceneSim.SceneId)

# What the time buttons offer (WorldDriver.speed). 0 is a pause.
const SPEEDS: Array[int] = [0, 1, 4, 20, 60]

# Sizes in design pixels, to go with the tuning overlay's.
const SWITCH_WIDTH := 150.0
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
var _numbers: Label
var _panel: PanelContainer
# Seconds until the next look at the numbers.
var _until_reading := 0.0
# The speed reached lately, as a multiple of the game's, and since when and which
# tick it is being measured again.
var _reached_speed := 1.0
var _measured_for := 0.0
var _ticks_before := 0
var _ants_starved := 0
var _larvae_starved := 0


func _ready() -> void:
	var has_colony := driver.world.colony != null
	_switch_button = TouchButton.new()
	_switch_button.text = "One ant" if has_colony else "Colony"
	_switch_button.size = Vector2(SWITCH_WIDTH, TuningOverlay.BUTTON_SIZE.y)
	_switch_button.tapped.connect(switched.emit)
	add_child(_switch_button)
	_scene_button = TouchButton.new()
	_scene_button.text = "Surface"
	_scene_button.size = TuningOverlay.BUTTON_SIZE
	_scene_button.tapped.connect(_choose_scene)
	_scene_button.visible = has_colony
	add_child(_scene_button)
	if has_colony:
		_build_panel()
		driver.events_drained.connect(_count_deaths)
	set_process(has_colony)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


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
		var button := TouchButton.new()
		button.text = "%dx" % speed if speed > 0 else "Pause"
		button.custom_minimum_size = TuningOverlay.BUTTON_SIZE
		button.tapped.connect(_set_speed.bind(speed))
		time_row.add_child(button)
		_speed_buttons.append(button)
	_set_speed(driver.speed)


func _fit_to_screen() -> void:
	var area := TouchControl.safe_area(get_viewport())
	# To the right of the tuning overlay's own button. Its open panel leaves this
	# place free.
	_switch_button.position = Vector2(area.position.x + TuningOverlay.MARGIN + TuningOverlay.BUTTON_SIZE.x + TuningOverlay.GAP,
		TuningOverlay.MARGIN)
	_scene_button.position = _switch_button.position + Vector2(SWITCH_WIDTH + TuningOverlay.GAP, 0.0)
	if _panel != null:
		# Both edges in one place: the panel grows to the left and up from there, to
		# the size that what is in it needs.
		var screen := get_viewport().get_visible_rect()
		_panel.offset_right = area.end.x - screen.end.x - TuningOverlay.MARGIN
		_panel.offset_left = _panel.offset_right
		_panel.offset_bottom = -TuningOverlay.MARGIN
		_panel.offset_top = _panel.offset_bottom


func _choose_scene() -> void:
	var is_nest := _shown_scene == SceneSim.SceneId.NEST
	_shown_scene = SceneSim.SceneId.SURFACE if is_nest else SceneSim.SceneId.NEST
	_scene_button.text = "Nest" if is_nest else "Surface"
	scene_chosen.emit(_shown_scene)


func _set_speed(speed: int) -> void:
	driver.speed = speed
	for i in range(SPEEDS.size()):
		_speed_buttons[i].is_chosen = SPEEDS[i] == speed
	# What was reached before says nothing about the new speed.
	_reached_speed = speed
	_measured_for = 0.0
	_ticks_before = driver.world.tick_count


func _count_deaths(events: Array[SimEvent]) -> void:
	for event in events:
		if event.type == SimEvent.Type.ANT_DIED:
			_ants_starved += 1
		elif event.type == SimEvent.Type.LARVA_DIED:
			_larvae_starved += 1


func _process(delta: float) -> void:
	_measured_for += delta
	if _measured_for >= SPEED_TIME:
		_reached_speed = (driver.world.tick_count - _ticks_before) / (_measured_for * driver.world.tick_hz)
		_measured_for = 0.0
		_ticks_before = driver.world.tick_count
	_until_reading -= delta
	if _until_reading <= 0.0:
		_until_reading = READING_TIME
		_numbers.text = _reading()


func _reading() -> String:
	var world := driver.world
	var ants := world.living_ants()
	var soldiers := ants.filter(func(ant: Ant) -> bool: return ant.caste == Ant.Caste.SOLDIER).size()
	var lines: Array[String] = [
		"minute %d    %d ants: %d outside, %d soldiers" % [floori(world.tick_count * world.tick_seconds / 60.0),
			ants.size(), world.surface.ants.size(), soldiers],
		"%d larvae    %d food    starved: %d ants, %d larvae" % [world.colony.larvae.size(), floori(world.colony.food),
			_ants_starved, _larvae_starved],
		# How the machine copes. If it cannot keep up with the speed asked for, that is
		# told too.
		"seed %d    %.2f ms a tick    %d fps%s" % [world.world_seed, driver.tick_msec, Engine.get_frames_per_second(),
			"    only %dx" % roundi(_reached_speed) if _reached_speed < driver.speed * 0.9 else ""],
	]
	return "\n".join(lines)
