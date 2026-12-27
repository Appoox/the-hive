# game/start/start_picture.gd
# What there is to see when the game begins (DESIGN.md §15.5): the nest of the colony that was
# kept, standing still and a little darker, and over it four signs: go on, a new colony with a
# large nest, one with a small nest, and one for which the player chooses what is in the game
# (ChoicePage, §15.9). All of them are always there.
#
# A new colony takes the place of the old one. As long as that lives, the sign for a new one has
# to be held, so that nobody loses a colony by a stray tap.
class_name StartPicture
extends CanvasLayer

signal goes_on
# The player wants a new colony, with a small nest or a large one, and with all of it or what has
# been chosen.
signal begins_anew(is_small: bool, whats_in: Choice)

# How dark it is behind the signs, how long it takes to get so, in seconds, and how far apart the
# signs are, in design pixels.
const DARKNESS := Color(0.05, 0.035, 0.025, 0.22)
const DARKER := 0.55  # Behind the page with the many signs.
const FADES_IN := 0.5
const GAP := 90.0
# And from the lower edge of the screen, below the nest.
const FROM_BELOW := 48.0

# Whether there is a colony to go on with. Set by the owning view before this enters the tree,
# as are the colours of the nests on the signs.
var has_colony := false
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var sky_colour := Color.WHITE

# How the worm, the queen, a larva and meat look on the signs of the page where one chooses.
var signs := Signs.new()

var _dark := ColorRect.new()
var _signs: Array[StartSign] = []
var _page: ChoicePage


func _ready() -> void:
	_dark.color = Color(DARKNESS, 0.0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing behind it can be touched.
	add_child(_dark)
	for kind: StartSign.Kind in [StartSign.Kind.GO_ON, StartSign.Kind.LARGE_NEST, StartSign.Kind.SMALL_NEST, StartSign.Kind.CHOOSE]:
		var one := StartSign.new()
		one.kind = kind
		one.soil_colour = soil_colour
		one.air_colour = air_colour
		one.sky_colour = sky_colour
		one.signs = signs
		if kind == StartSign.Kind.GO_ON:
			one.is_there = has_colony
			one.chosen.connect(func() -> void: goes_on.emit())
		elif kind == StartSign.Kind.CHOOSE:
			one.chosen.connect(_choose)  # Nothing is lost by that yet.
		else:
			one.has_to_be_held = has_colony
			one.chosen.connect(func() -> void: begins_anew.emit(kind == StartSign.Kind.SMALL_NEST, null))
		add_child(one)
		_signs.append(one)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


# The page where the player chooses comes instead of the signs, and goes again.
func _choose() -> void:
	for one in _signs:
		one.visible = false
	_page = ChoicePage.new()
	_page.has_colony = has_colony
	_page.soil_colour = soil_colour
	_page.air_colour = air_colour
	_page.sky_colour = sky_colour
	_page.signs = signs
	_page.goes_back.connect(_go_back)
	_page.begins_anew.connect(func(is_small: bool, whats_in: Choice) -> void: begins_anew.emit(is_small, whats_in))
	add_child(_page)


func _go_back() -> void:
	_page.queue_free()
	_page = null
	for one in _signs:
		one.visible = true


func _process(delta: float) -> void:
	var goal := DARKNESS.a if _page == null else DARKER
	_dark.color.a = move_toward(_dark.color.a, goal, DARKER / FADES_IN * delta)


func _fit_to_screen() -> void:
	var area := TouchControl.safe_area(get_viewport())
	var left := area.get_center().x - (StartSign.SIZE * _signs.size() + GAP * (_signs.size() - 1)) / 2.0
	for i in range(_signs.size()):
		_signs[i].position = Vector2(left + i * (StartSign.SIZE + GAP), area.end.y - StartSign.SIZE - FROM_BELOW)
