# game/start/start_picture.gd
# What there is to see when the game begins (DESIGN.md §15.5): the nest of the colony that was
# kept, standing still and a little darker, and over it three signs: go on, a new colony with a
# large nest, and one with a small nest. All of them are always there.
#
# A new colony takes the place of the old one. As long as that lives, the sign for a new one has
# to be held, so that nobody loses a colony by a stray tap.
class_name StartPicture
extends CanvasLayer

signal goes_on
# The player wants a new colony, with a small nest or a large one.
signal begins_anew(is_small: bool)

# How dark it is behind the signs, how long it takes to get so, in seconds, and how far apart the
# signs are, in design pixels.
const DARKNESS := Color(0.05, 0.035, 0.025, 0.22)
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

var _dark := ColorRect.new()
var _signs: Array[StartSign] = []


func _ready() -> void:
	_dark.color = Color(DARKNESS, 0.0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing behind it can be touched.
	add_child(_dark)
	for kind: StartSign.Kind in [StartSign.Kind.GO_ON, StartSign.Kind.LARGE_NEST, StartSign.Kind.SMALL_NEST]:
		var one := StartSign.new()
		one.kind = kind
		one.soil_colour = soil_colour
		one.air_colour = air_colour
		one.sky_colour = sky_colour
		if kind == StartSign.Kind.GO_ON:
			one.is_there = has_colony
			one.chosen.connect(func() -> void: goes_on.emit())
		else:
			one.has_to_be_held = has_colony
			one.chosen.connect(func() -> void: begins_anew.emit(kind == StartSign.Kind.SMALL_NEST))
		add_child(one)
		_signs.append(one)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


func _process(delta: float) -> void:
	_dark.color.a = move_toward(_dark.color.a, DARKNESS.a, DARKNESS.a / FADES_IN * delta)


func _fit_to_screen() -> void:
	var area := TouchControl.safe_area(get_viewport())
	var left := area.get_center().x - (StartSign.SIZE * _signs.size() + GAP * (_signs.size() - 1)) / 2.0
	for i in range(_signs.size()):
		_signs[i].position = Vector2(left + i * (StartSign.SIZE + GAP), area.end.y - StartSign.SIZE - FROM_BELOW)
