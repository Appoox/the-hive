# game/start/start_picture.gd
# What there is to see when the game begins (DESIGN.md §15.5, §15.12): the nest of the colony that was
# kept, standing still and a little darker, and over it three signs: go on, a new colony, and one for which the player chooses what is in the game
# (ChoicePage, §15.9). All of them are always there.
#
# A new colony is begun one step after the other: first the ants, on three large pictures (AntsSign), and then a large nest, a small one, or a queen alone in the air. From every page but the first an arrow
# leads back, and so does the phone's own way back.
#
# A new colony takes the place of the old one. As long as that lives, the last of these signs has
# to be held, so that nobody loses a colony by a stray tap.
class_name StartPicture
extends CanvasLayer

signal goes_on
# The player wants a new colony, with a small nest or a large one or none yet, and with all of it or what has
# been chosen.
signal begins_anew(start: Start, whats_in: Choice)

enum Start { LARGE_NEST, SMALL_NEST, ALONE }
# FIRST comes when the game begins. SIGNS is where one chooses what is in the game.
enum Page { FIRST, SIGNS, ANTS, NESTS }

# How dark it is behind the signs, how long it takes to get so, in seconds, and how far apart the
# signs are, in design pixels.
const DARKNESS := Color(0.05, 0.035, 0.025, 0.22)
const DARKER := 0.55  # Behind every page but the first.
const FADES_IN := 0.5
const GAP := 90.0
# And from the lower edge of the screen, below the nest.
const FROM_BELOW := 48.0
# The ways to begin on the last page are so much larger than the signs of the first one. The arrow back is so much smaller, and stands this far from the first of the others.
const NEST_SCALE := 1.3
const ARROW_SCALE := 0.62
const ARROW_GAP := 70.0
const STARTS: Dictionary[StartSign.Kind, Start] = {StartSign.Kind.LARGE_NEST: Start.LARGE_NEST, StartSign.Kind.SMALL_NEST: Start.SMALL_NEST, StartSign.Kind.ALONE: Start.ALONE}

# Whether there is a colony to go on with. Set by the owning view before this enters the tree,
# as are the colours of the nests on the signs.
var has_colony := false
var soil_colour := Color.BLACK
var air_colour := Color.WHITE
var sky_colour := Color.WHITE
var ant_colour := Color.BLACK
var cutter_colour := Color.BROWN

# How the worm, the queen, a larva and meat look on the signs of the page where one chooses.
var signs := Signs.new()

var _dark := ColorRect.new()
# What is on the page that is shown.
var _page := Page.FIRST
var _signs: Array[TouchControl] = []
var _choice_page: ChoicePage
# What the player has chosen so far, and whether that was on the page of signs.
var _choice := Choice.new()
var _came_by_signs := false


func _ready() -> void:
	_dark.color = Color(DARKNESS, 0.0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing behind it can be touched.
	add_child(_dark)
	get_viewport().size_changed.connect(_fit_to_screen)
	show_page(Page.FIRST)


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _page != Page.FIRST:
		_go_back.call_deferred()  # While that is being passed on nothing can be added.


# The sign of this kind on the page that is shown, or null. For the checks, and for whoever has a picture to take.
func sign_of(kind: StartSign.Kind) -> StartSign:
	for one in _signs + (_choice_page._lowest as Array if _choice_page != null else []):
		if one is StartSign and (one as StartSign).kind == kind:
			return one
	return null


func ants_sign(ants: Choice.Ants) -> AntsSign:
	for one in _signs:
		if one is AntsSign and (one as AntsSign).ants == ants:
			return one
	return null


func page() -> Page:
	return _page


func choice_page() -> ChoicePage:
	return _choice_page


func show_page(next: Page) -> void:
	_page = next
	# On a phone the way back leads to the page before from here, and not out of the game.
	get_tree().quit_on_go_back = next == Page.FIRST
	for one in _signs:
		one.queue_free()
	_signs.clear()
	if _choice_page != null:
		_choice_page.queue_free()
		_choice_page = null
	match next:
		Page.FIRST:
			_choice = Choice.new()
			_came_by_signs = false
			for kind: StartSign.Kind in [StartSign.Kind.GO_ON, StartSign.Kind.NEW, StartSign.Kind.CHOOSE]:
				_add_sign(kind)
		Page.SIGNS:
			_open_signs()
		Page.ANTS:
			_add_sign(StartSign.Kind.GO_BACK)
			for ants: Choice.Ants in [Choice.Ants.BOTH, Choice.Ants.HARVESTERS, Choice.Ants.LEAF_CUTTERS]:
				_add_ants(ants)
		Page.NESTS:
			for kind: StartSign.Kind in [StartSign.Kind.GO_BACK, StartSign.Kind.LARGE_NEST, StartSign.Kind.SMALL_NEST, StartSign.Kind.ALONE]:
				_add_sign(kind)
	_fit_to_screen()


func _go_back() -> void:
	match _page:
		Page.NESTS:
			show_page(Page.ANTS)
		Page.ANTS when _came_by_signs:
			show_page(Page.SIGNS)
		_:
			show_page(Page.FIRST)


func _add_sign(kind: StartSign.Kind) -> void:
	var one := StartSign.new()
	one.kind = kind
	one.soil_colour = soil_colour
	one.air_colour = air_colour
	one.sky_colour = sky_colour
	one.queen_colour = signs.queen_colour
	one.signs = signs
	if kind == StartSign.Kind.GO_ON:
		one.is_there = has_colony
		one.chosen.connect(func() -> void: goes_on.emit())
	elif kind == StartSign.Kind.GO_BACK:
		one.scale = Vector2.ONE * ARROW_SCALE
		one.chosen.connect(_go_back)
	elif kind == StartSign.Kind.NEW:
		one.chosen.connect(show_page.bind(Page.ANTS))  # Nothing is lost by that yet.
	elif kind == StartSign.Kind.CHOOSE:
		one.chosen.connect(show_page.bind(Page.SIGNS))
	else:
		one.scale = Vector2.ONE * NEST_SCALE
		one.has_to_be_held = has_colony
		one.chosen.connect(func() -> void: begins_anew.emit(STARTS[kind], _choice))
	add_child(one)
	_signs.append(one)


func _add_ants(ants: Choice.Ants) -> void:
	var one := AntsSign.new()
	one.ants = ants
	one.soil_colour = soil_colour
	one.air_colour = air_colour
	one.ant_colour = ant_colour
	one.cutter_colour = cutter_colour
	one.chosen.connect(func() -> void:
		_choice.ants = ants
		show_page(Page.NESTS))
	add_child(one)
	_signs.append(one)


# The page where the player chooses comes instead of the signs, and goes again.
func _open_signs() -> void:
	_choice_page = ChoicePage.new()
	_choice_page.soil_colour = soil_colour
	_choice_page.air_colour = air_colour
	_choice_page.sky_colour = sky_colour
	_choice_page.signs = signs
	_choice_page.goes_back.connect(_go_back)
	_choice_page.goes_further.connect(func(whats_in: Choice) -> void:
		_choice = Choice.without(whats_in.left_out)
		_came_by_signs = true
		show_page(Page.ANTS))
	add_child(_choice_page)


func _process(delta: float) -> void:
	var goal := DARKNESS.a if _page == Page.FIRST else DARKER
	_dark.color.a = move_toward(_dark.color.a, goal, DARKER / FADES_IN * delta)


func _fit_to_screen() -> void:
	if _signs.is_empty():
		return
	var area := TouchControl.safe_area(get_viewport())
	# Those of the first page stand below the nest, and all others in the middle.
	var is_first := _page == Page.FIRST
	var arrow := _signs[0] if not is_first else null
	var others := _signs.slice(0 if is_first else 1)
	var wide := GAP * (others.size() - 1)
	for one in others:
		wide += one.size.x * one.scale.x
	var x := area.get_center().x - wide / 2.0
	if arrow != null:
		# The others stand in the middle of the screen, unless there is too little room for the arrow beside them.
		x = maxf(x, area.position.x + arrow.size.x * ARROW_SCALE + ARROW_GAP + GAP * 0.4)
		arrow.position = Vector2(x - ARROW_GAP - arrow.size.x * ARROW_SCALE, area.get_center().y - arrow.size.y * ARROW_SCALE / 2.0)
	for one in others:
		# The round part stands in the middle, whether there is a word below it or not.
		one.position = Vector2(x, area.end.y - one.size.y - FROM_BELOW if is_first else area.get_center().y - one.size.x * one.scale.y / 2.0)
		x += one.size.x * one.scale.x + GAP
