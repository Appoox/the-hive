# game/start/choice_page.gd
# The third way to begin (DESIGN.md §15.9): the player chooses what is in the game. A page of signs that are tapped on and off, each
# with a word below it, over the picture of the nest. The two signs for a large and a small nest below them begin the game, and the
# arrow beside them goes back.
#
# What was chosen last is lit when the page opens again, also the next day.
class_name ChoicePage
extends Control

signal goes_back
signal begins_anew(is_small: bool, whats_in: Choice)

# Where this device remembers what was chosen last.
const PATH := "user://choice.save"
# Which signs stand together, by what they are about: dangers, the weather and the year, plants and small animals, and one's own
# colony. The first two are in one row, and the others in the next.
const GROUPS: Array[Array] = [
	[Choice.Of.WORM, Choice.Of.THIEVES, Choice.Of.RIVALS], [Choice.Of.RAIN, Choice.Of.NIGHT, Choice.Of.SEASONS],
	[Choice.Of.PLANTS, Choice.Of.TREES, Choice.Of.APHIDS, Choice.Of.LEAVES], [Choice.Of.OLD_AGE, Choice.Of.HUNGRY_QUEEN, Choice.Of.SECOND_NEST]]
const ROWS := 2
# In design pixels: how far two signs are apart, two groups, two rows, and how much room there is around a group.
const GAP := 0.0
const GROUP_GAP := 40.0
const ROW_GAP := 26.0
const PADDING := Vector2(8.0, 18.0)
const CORNER_RADIUS := 40
const GROUP_COLOUR := Color(0.06, 0.04, 0.03, 0.42)
# How large the signs in the lowest row are next to those on the start picture, and how far apart.
const LOWEST_SCALE := 0.8
const LOWEST_GAP := 64.0
const LOWEST_FROM_GROUPS := 32.0

# Set by the owner before this enters the tree: whether there is a colony that would be lost, and the colours for the signs.
var has_colony := false
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var sky_colour := Color.WHITE
var signs: Signs

var _choice := Choice.new()
var _signs: Array[ChoiceSign] = []
var _lowest: Array[StartSign] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	get_tree().quit_on_go_back = false  # On a phone that leads to the start picture from here, not out of the game.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice.left_out.assign(_remembered())
	for group: Array in GROUPS:
		for of: Choice.Of in group:
			var one := ChoiceSign.new()
			one.of = of
			one.is_lit = _choice.has(of)
			one.soil_colour = soil_colour
			one.air_colour = air_colour
			one.signs = signs
			one.tapped.connect(_turn.bind(of))
			add_child(one)
			_signs.append(one)
	for kind: StartSign.Kind in [StartSign.Kind.GO_BACK, StartSign.Kind.LARGE_NEST, StartSign.Kind.SMALL_NEST]:
		var one := StartSign.new()
		one.kind = kind
		one.soil_colour = soil_colour
		one.air_colour = air_colour
		one.sky_colour = sky_colour
		one.scale = Vector2.ONE * LOWEST_SCALE
		if kind == StartSign.Kind.GO_BACK:
			one.chosen.connect(func() -> void: goes_back.emit())
		else:
			one.has_to_be_held = has_colony
			one.chosen.connect(func() -> void: begins_anew.emit(kind == StartSign.Kind.SMALL_NEST, _choice))
		add_child(one)
		_lowest.append(one)
	resized.connect(_lay_out)
	_lay_out()


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		goes_back.emit()


# What is in the game now, for the checks.
func choice() -> Choice:
	return _choice


# Turns one of them on or off. What needs it goes with it, and what it needs comes with it.
func _turn(of: Choice.Of) -> void:
	if _choice.has(of):
		_choice.left_out.append(of)
	else:
		_choice.left_out.erase(of)
		if Choice.NEEDS.has(of):
			_choice.left_out.erase(Choice.NEEDS[of])
	for one in _signs:
		one.is_lit = _choice.has(one.of)
	_remember()


func _lay_out() -> void:
	var area := TouchControl.safe_area(get_viewport())
	var high := ChoiceSign.SIZE + ChoiceSign.WORD_ROOM + PADDING.y * 2.0
	var lowest := StartSign.SIZE * LOWEST_SCALE
	var top := area.get_center().y - (high * ROWS + ROW_GAP + LOWEST_FROM_GROUPS + lowest) / 2.0
	var next := 0
	for row in range(ROWS):
		var in_row := GROUPS.slice(row * 2, row * 2 + 2)
		var wide := GROUP_GAP * (in_row.size() - 1)
		for group: Array in in_row:
			wide += _width_of(group)
		var x := area.get_center().x - wide / 2.0
		for group: Array in in_row:
			for i in range(group.size()):
				_signs[next].position = Vector2(x + PADDING.x + i * (ChoiceSign.WIDTH + GAP), top + row * (high + ROW_GAP) + PADDING.y)
				next += 1
			x += _width_of(group) + GROUP_GAP
	var from := area.get_center().x - (lowest * _lowest.size() + LOWEST_GAP * (_lowest.size() - 1)) / 2.0
	for i in range(_lowest.size()):
		_lowest[i].position = Vector2(from + i * (lowest + LOWEST_GAP), top + high * ROWS + ROW_GAP + LOWEST_FROM_GROUPS)
	queue_redraw()


static func _width_of(group: Array) -> float:
	return PADDING.x * 2.0 + ChoiceSign.WIDTH * group.size() + GAP * (group.size() - 1)


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = GROUP_COLOUR
	box.set_corner_radius_all(CORNER_RADIUS)
	var next := 0
	for group: Array in GROUPS:
		draw_style_box(box, Rect2(_signs[next].position - PADDING, Vector2(_width_of(group), ChoiceSign.SIZE + ChoiceSign.WORD_ROOM + PADDING.y * 2.0)))
		next += group.size()


# --- What was chosen last ------------------------------------------------------------------------------

func _remember() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_var(_choice.left_out)


# Nothing is left out if there is no such file yet, or one that nobody can read.
static func _remembered() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var file := FileAccess.open(PATH, FileAccess.READ)
	var kept: Variant = file.get_var() if file != null else null
	return (kept as Array).filter(func(of: Variant) -> bool: return of is int and of in Choice.Of.values()) if kept is Array else []
