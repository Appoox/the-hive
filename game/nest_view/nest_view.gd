# game/nest_view/nest_view.gd
# The game's root. Loads the map and tuning, builds the sim World through a
# WorldDriver that also ticks it (DESIGN.md §3.1), and shows the World's two scenes,
# the nest from the side and the surface from above (§10.1), one at a time. Each is a
# layer of renderers created in code (scenes are mounting points, CLAUDE.md Godot
# file rule 1).
#
# In the game the view follows the player's ant, from one scene to the other when it
# goes through the entrance (§10.2). For the debug tools it can also show all of a
# scene at once, while the player's ant lives by itself like the others (§12,
# tools/colony_overlay.gd). It is the same World in both, and it never stops.
#
# The main scene since §15 item 11. main.tscn, the deploy sanity check, stays in
# the repo unused, so Project Settings > Application > Run > Main Scene can be
# pointed back at it.
extends Node2D

# The hand-made nest, for the checks: a game has one of its own (NestPlan).
const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# This file is there if the tools are to be seen on this device (_toggle_tools).
const TOOLS_PATH := "user://tools_shown"
# How much sky is shown over the whole nest, in tiles: enough for the entrance's mound.
const SKY_OVER_NEST := 1.5
# A picture of the nest takes up so much of the screen from the top, as a share, and there is so
# much ground around it, in tiles. Below it there is room for signs.
const PORTRAIT_HEIGHT := 0.68
const PORTRAIT_MARGIN := Vector2(6.0, 1.2)
# How far buttons keep from the edge of the screen, and from each other, in design pixels.
const SCREEN_MARGIN := 30.0
const BUTTON_GAP := 16.0
# How far the buttons for the free thumb keep from the corner that they are in.
const THUMB_MARGIN := 56.0
# What lies over what on the screen: the dark that the view fades in from, the game's
# own buttons, and the debug tools.
const FADE_LAYER := 1
const HUD_LAYER := 2
const TOOLS_LAYER := 3
const START_LAYER := 4
# While the view tips over the surface lies behind the nest, and the sky behind both.
const BEHIND_NEST := -8
const BEHIND_ALL := -9
# Larger than any map, in pixels at 1x zoom.
const EVERYWHERE := Rect2(-1e5, -1e5, 2e5, 2e5)
# How much air lies over the ground at the horizon, seen from the side.
const HAZE := 0.75
# While it leans over because the ant climbs a plant (Leaning) the sky is so much paler at the horizon, as a share, over so many tiles.
const PALER_AT_HORIZON := 0.35
const SKY_PALES_OVER := 3.5
# Where the jaws of an ant are, ahead of its middle and off the ground, in body lengths.
# A layer of earth that an ant has laid along a wall is no further than this from its middle, in tiles (Walling).
const LAYER_REACHES := 1.2
# From so far away the nest of the rivals is made ready to be shown, in tiles: that is four seconds' walk.
const PREPARES_FROM := 22.0
const JAWS_AHEAD := 0.55
const JAWS_HIGH := 0.24
# How far a load of dirt tumbles apart that somebody drops outside, in tiles, and one of the player's.
const LOAD_SPREADS := 0.4
const YOUR_LOAD_SPREADS := 0.75
# How much further away the view is when a young queen flies as high as she gets, as a share: on a phone 36 tiles of the land are to be seen across then.
const FROM_THE_AIR := 0.36
# So long it takes until it is dark when the colony goes to rest, in seconds.
const REST_FADES_IN := 1.2
# How much further toward the middle of the screen her button is than the one below it, in design pixels.
const WINGS_ASIDE := 24.0
# The colony is written to its file after every so many seconds, and whenever the app is left.
const KEEPS_EVERY := 60.0
# That takes a moment, the longer the more nests there are, and one sees it in an ant that is being steered. So for so many seconds it waits for the thumb to let go.
const WAITS_FOR_THUMB := 15.0

# Placeholder colours (DESIGN.md §11.3: coloured shapes, no final art), for the
# cross-section look. Exported so they can be changed in the Inspector on this
# scene's root node. Air is lighter than soil because ants are near-black.
@export var sky_colour := Color(0.725, 0.78, 0.76)
@export var night_sky_colour := Color(0.07, 0.09, 0.16)
@export var cloudy_sky_colour := Color(0.5, 0.56, 0.6)
# Water in the nest, how much of what is in it one sees, and what shines on it.
@export var water_colour := Color(0.16, 0.36, 0.5, 0.56)
@export var water_light_colour := Color(0.78, 0.92, 1.0)
@export var night_colour := Color(0.02, 0.03, 0.075)
@export var soil_colour := Color(0.42, 0.27, 0.157)
@export var soil_deep_colour := Color(0.149, 0.094, 0.055)
@export var open_colour := Color(0.72, 0.57, 0.37)
@export var open_deep_colour := Color(0.416, 0.298, 0.188)
@export var rim_colour := Color(0.12, 0.078, 0.043)
@export var rock_colour := Color(0.365, 0.337, 0.314)
@export var rock_edge_colour := Color(0.231, 0.212, 0.192)
@export var spoil_colour := Color(0.54, 0.415, 0.275)
# And as a lump in an ant's jaws, where it has to stand out against that.
@export var spoil_load_colour := Color(0.66, 0.46, 0.29)
# How far the packed-earth band reaches into the soil, and how strong the soil
# texture is. Look, not feel.
@export_range(0.0, 0.5) var rim_width := 0.2
@export_range(0.0, 1.0) var grain_strength := 0.18
@export_range(0.0, 1.0) var clump_strength := 0.22
# The ant (DESIGN.md §11.3: a near-black silhouette). Its length in tiles:
# 0.75 is the 12 px ant on a 16 px tile that §2.4 and §11.3 describe.
@export_range(0.1, 3.0) var ant_length_tiles := 0.75
@export var ant_colour := Color(0.07, 0.05, 0.04)
# How far the alarm button is from the one below it, in design pixels, of which there are about 15
# in a millimetre on the OnePlus 12. It is as much as a thumb is wide, so that one that only slides
# up a little from the lower button does not raise the alarm.
@export var alarm_button_gap := 150.0
# The same for the button that makes one go on as a soldier, which is beside the lower button.
@export var caste_button_gap := 110.0
# What marks the player's ant (§7.4). Nothing else in the game may have this colour.
@export var possessed_colour := Color(0.35, 0.93, 1.0)
# The surface, seen from above.
@export var ground_colour := Color(0.53, 0.58, 0.45)
@export var ground_dark_colour := Color(0.4, 0.47, 0.35)
@export var ground_dry_colour := Color(0.66, 0.64, 0.5)
@export var heap_colour := Color(0.56, 0.42, 0.28)
# Clay (sim/clay.gd): deep in the ground, dug up, on a wall that ants have coated, and in somebody's jaws.
@export var clay_colour := Color(0.52, 0.31, 0.215)
@export var loose_clay_colour := Color(0.7, 0.44, 0.32)
@export var clay_coat_colour := Color(0.74, 0.47, 0.35)
@export var clay_load_colour := Color(0.8, 0.48, 0.34)
@export var hole_colour := Color(0.06, 0.04, 0.03)
# And the stones and twigs on it.
@export var stone_colour := Color(0.6, 0.605, 0.575)
@export var lichen_colour := Color(0.6, 0.62, 0.4)
@export var twig_colour := Color(0.46, 0.345, 0.235)
@export var stick_colour := Color(0.52, 0.4, 0.27)
@export var fallen_leaf_colour := Color(0.76, 0.44, 0.16)
# What an ant turns to that is stiff from the cold, and the edge around the player's.
@export var frosty_colour := Color(0.7, 0.82, 0.93)
@export var shadow_colour := Color(0.05, 0.08, 0.04, 0.45)
# Forage scent: the strands of vapour, and the plain picture from weak to strong.
@export var scent_wisp_colour := Color(1.0, 1.0, 0.97)
@export var scent_weak_colour := Color(1.0, 0.97, 0.86)
@export var scent_strong_colour := Color(1.0, 0.8, 0.42)
# The queen: over twice as long as the others (Queen.LENGTH), and of another colour.
@export var queen_colour := Color(0.36, 0.13, 0.07)
@export var queen_stripe_colour := Color(0.86, 0.66, 0.4)
# What a colony has in its nest besides ants.
# Pieces of insects, and of whatever else has died.
@export var meat_colour := Color(0.82, 0.46, 0.37)
# Food that goes from mouth to mouth.
@export var drop_colour := Color(1.0, 0.82, 0.3, 0.95)
# What shines through the hind part of an ant that has drunk its fill.
@export var crop_colour := Color(1.0, 0.63, 0.2)
# Between the plates of an ant that has put on fat for the winter. The button with the moon, and how dark it gets while the colony rests until spring.
@export var fat_colour := Color(0.95, 0.88, 0.7)
@export var moon_colour := Color(0.95, 0.93, 0.8)
@export var rest_colour := Color(0.02, 0.03, 0.09, 0.42)
@export var food_smell_colour := Color(1.0, 0.84, 0.36)
@export var sweet_smell_colour := Color(0.76, 0.96, 0.5)
@export var meat_smell_colour := Color(1.0, 0.55, 0.4)
# What the wind blows over the ground.
@export var wind_colour := Color(0.98, 0.97, 0.88)
@export var larva_colour := Color(0.95, 0.91, 0.8)
# Alarm, as strands, in the plain picture and as the glow at an entrance. Nothing else in the
# game is this red (DESIGN.md §11.3).
@export var alarm_colour := Color(1.0, 0.27, 0.16)
# What an ant that has just come out of its pupa is coloured with. It gets darker with age.
@export var young_colour := Color(0.78, 0.5, 0.25)
@export var wing_colour := Color(0.93, 0.96, 1.0, 0.5)
# The notch beside the player's ant that points to the other nest.
@export var kin_colour := Color(1.0, 0.72, 0.3)
# Workers of other colonies, which hunt a young queen on the ground.
@export var stranger_colour := Color(0.42, 0.13, 0.06)
# Leaf-cutters where they are lit: rust brown, as the Texas leaf-cutting ant is.
@export var cutter_colour := Color(0.56, 0.24, 0.1)
# The haze around an ant of another colony, close by, and the trails of that colony, while scent is shown plainly.
@export var rival_colour := Color(0.42, 0.22, 1.0, 0.36)
# The ground of that colony, and the border, while scent is shown plainly.
@export var border_veil_colour := Color(0.42, 0.22, 1.0, 0.24)
@export var border_line_colour := Color(0.55, 0.36, 1.0, 0.85)
@export var thief_colour := Color(0.72, 0.42, 0.1)
@export var alarm_weak_colour := Color(1.0, 0.62, 0.45)
# The worm's scent: its strands, and the plain picture. Nothing else is violet.
@export var worm_scent_colour := Color(0.68, 0.36, 0.95)
@export var worm_scent_weak_colour := Color(0.86, 0.72, 1.0)
# The worm: its skin, what sets it off from the ground, where the light falls on it, and
# where it has been bitten.
@export var worm_colour := Color(0.8, 0.5, 0.45)
@export var worm_edge_colour := Color(0.33, 0.16, 0.15)
@export var worm_light_colour := Color(0.97, 0.78, 0.71)
@export var worm_bite_colour := Color(0.45, 0.07, 0.06)
# How often the front feet of an ant that goes on digging go round, in rounds a second. How
# its legs step when it walks follows from how far it goes (AntShape).
@export_range(0.0, 8.0) var rakes_per_second := 2.2
# When the view goes somewhere else at once, as to another ant or to the other nest, it fades in from
# the dark, in this many seconds.
@export_range(0.0, 2.0) var fade_time := 0.35
# How long the view takes to tip over from the nest to the surface and back, in seconds. With 0 it goes dark
# for a moment instead.
@export_range(0.0, 3.0) var tip_time := 1.1
@export var fade_colour := Color(0.06, 0.04, 0.03)
# The mist at the edge of the land, for a young queen who flies over it, and how long it takes to clear once she is through, in seconds.
@export var mist_colour := Color(0.93, 0.95, 0.96)
@export_range(0.0, 3.0) var mist_clears_in := 0.9
# How long one sees what has become of a queen alone who has died, before the next one is in the air, in seconds.
@export_range(0.0, 10.0) var tries_again_after := 2.5
# The debug tools (DESIGN.md §12): on by default until ship. Off, the game runs
# on tuning.json alone. On, they are still hidden until the numbers at the top have been
# held for a while (ColonyNumbers).
@export var debug_tools := true
# Goes straight into a new colony, always the same one, without the start picture and without
# keeping anything. For the checks (tools/checks/).
@export var begins_at_once := false

var terrain: Terrain
# The colony whose nest is in the layer for that, and so is `terrain`: the player's own, or the rivals' as long as the ant is there, and after that until it is in its own again.
var _nest_of: World
# What shows each nest that has been on the screen, by the colony that lives there (NestLayer).
var _nests := {}
# Whether all of a scene is shown instead of the player's ant.
var _is_watching := false
# Whether the colony rests until spring, and the time goes by quickly (MoonButton). How fast, as so many times the usual, is in tuning.json. And how dark it has got meanwhile.
var _is_resting := false
var _rest_speed := 1
var _shade: ColorRect
# Which scene is on screen, and what shows each: a node with all its renderers.
var _shown_scene := SceneSim.SceneId.NEST
var _layers: Dictionary[SceneSim.SceneId, Node2D] = {}
# How close the game's view is to the player's ant, from tuning.json.
var _follow_zoom := 1.0
var _driver: WorldDriver
var _tile_size := 1.0
var _terrain_renderer: TerrainRenderer
var _ground_renderer: GroundRenderer
var _obstacle_renderer: ObstacleRenderer
var _stem_over_worm: ObstacleRenderer
var _plant_renderer: PlantRenderer
# The small stones outside, and those on the hills that one sees from the nest.
var _pebble_renderer: PebbleRenderer
var _pebbles_on_cut: PebbleRenderer
var _roof_renderer: RoofRenderer
var _roofs_on_cut: RoofRenderer
var _scent_overlays: Array[ScentOverlay] = []
var _rival_scent: ScentOverlay
var _border_renderer: BorderRenderer
# The numbers that are in force.
var _tuning := {}
# Whether a new colony begins with a small nest. Rivals begin as yours does.
var _is_small := false
var _alarm_overlays: Array[ScentOverlay] = []
var _worm_scent_overlays: Array[ScentOverlay] = []
var _worm_smell_renderer: WormSmellRenderer
# That one, and the same for the worm while it is with the rivals, which has a renderer of its own outside.
var _worm_smells: Array[WormSmellRenderer] = []
var _their_worm_renderer: WormRenderer
var _worm_renderers: Dictionary[SceneSim.SceneId, WormRenderer] = {}
var _brood_renderers: Dictionary[int, BroodRenderer] = {}
var _colony_renderer: ColonyRenderer
var _food_smell_renderer: FoodSmellRenderer
var _buried_smell_renderer: BuriedSmellRenderer
var _snow_renderer: SnowRenderer
# For which of its changes the pits in the snow are drawn.
var _pits_show := 0
var _wind_renderer: WindRenderer
var _night_renderer: NightRenderer
var _trunk_renderer: TrunkRenderer
var _food_renderer: FoodRenderer
var _fall_renderer: FallRenderer
var _snippet_renderer: SnippetRenderer
var _buzz: Buzz
var _resin_outside: ResinRenderer
var _rain_above: RainRenderer
# What the sky has been drawn for last: how dark it is, how thick the clouds are, and how wet the ground is. How
# hard it has rained in that picture, and for how long.
var _sky_shows := Vector3(-1.0, 0.0, 0.0)
var _rain_shown := 0.0
# For which time of the year the ground has been drawn last, and with how much snow.
var _season_shows := Vector2(-1.0, -1.0)
var _rain_seconds := 0.0
var _queen_renderer: QueenRenderer
var _scent_button: ScentButton
var _pause_button: PauseButton
# The small book in the pause (DESIGN.md §11.5), its button there, and what puts new pages into it. Only in a game that has begun with the start picture, as the hands.
var _book: Book
var _book_button: BookButton
var _book_view: BookView
var _new_page: NewPage
var _colony_numbers: ColonyNumbers
var _deed_button: DeedButton
var _alarm_button: AlarmButton
var _caste_button: CasteButton
var _wings_button: WingsButton
var _moon_button: MoonButton
var _again_button: AgainButton
var _glow_renderer: GlowRenderer
var _thumb_buttons: Control
# What shows a new player the strokes.
var _hands: Hands
# Whether the buttons for the free thumb are on the left, because the other one steers with
# the right.
var _is_steered_on_right := false
var _thumb_input: ThumbInput
var _camera: CameraController
var _ant_renderers: Dictionary[SceneSim.SceneId, AntRenderer] = {}
# And the ants that are up on a plant outside.
var _climber_renderer: AntRenderer
# What of the surface ends at the horizon while the view tips over.
var _clipped: Dictionary[Node, bool] = {}
# For how far a lean of the view the crumbs on the ground were drawn last.
var _leaned_for := 1.0
# While the view tips over from one scene to the other: how, or null. And the ant that it follows, by its ID:
# it only tips over to go along with that one, and not to another one that you go on as.
var _tipping: Tipping
var _follows := -1
# The sky, for as long as there is something between that and the nest.
var _sky: Polygon2D
var _fade: ColorRect
# The mist right around her, and how much of what she has just come through is still left, from 1 to 0.
var _haze: ColorRect
var _haze_left := 0.0
# How long a queen alone has been dead, in seconds.
var _lost_for := 0.0
var _mist_renderer: MistRenderer
# How high the player's ant is in the air, as it was shown last, in tiles.
var _altitude := 0.0
# Whether the colony on the screen is only being founded (Founding).
var _is_founding := false
var _colony_overlay: ColonyOverlay
var _tuning_overlay: TuningOverlay
# Whether they are to be seen in the game.
var _has_tools := false
var _hud: CanvasLayer
# What the game begins with, for as long as that is on the screen. And whether there is a
# picture of the whole nest on the screen now, behind that or at the end of a colony.
var _start_picture: StartPicture
var _is_portrait := false
# What is shown when a colony has come to its end, and for that its nest as it was once, and how
# many of the bites that were dug since are to be seen in it.
var _end_picture: EndPicture
# The nest whose life is told, and what it was like then.
var _told_of: World
var _past: Terrain
var _past_bites := 0
# Seconds until the colony is written to its file again.
var _until_keep := KEEPS_EVERY


func _ready() -> void:
	# With the "expand" stretch aspect the visible width changes with the
	# screen (wider on the phone than on desktop), so re-fit on every resize.
	get_viewport().size_changed.connect(_fit_view)
	_has_tools = begins_at_once or FileAccess.file_exists(TOOLS_PATH)
	if begins_at_once:
		_start(_load_json(TUNING_PATH), _load_json(MAP_PATH))
	else:
		_open()


# When the app is left there may be no other chance to write the colony down.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_keep()


# --- Beginning, and keeping a colony ----------------------------------------------------------

# The start picture (DESIGN.md §15.5): signs, over the colony that was kept, or if there is none
# over the one that would be next.
func _open() -> void:
	_keep()  # If this one is dead, it is gone from the file now.
	var tuning := _load_json(TUNING_PATH)
	var kept := ColonyFile.read()
	_clear()
	_start(tuning, _new_nest(tuning, _new_seed()) if kept == null else {}, kept)
	_start_picture = StartPicture.new()
	_start_picture.layer = START_LAYER
	_start_picture.has_colony = kept != null
	_start_picture.soil_colour = soil_colour
	_start_picture.air_colour = open_colour
	_start_picture.sky_colour = sky_colour
	_start_picture.ant_colour = ant_colour
	_start_picture.cutter_colour = cutter_colour
	_start_picture.signs.larva_colour = larva_colour
	_start_picture.signs.meat_colour = meat_colour
	_start_picture.signs.worm_colour = worm_colour
	_start_picture.signs.queen_colour = queen_colour.lightened(0.45)
	_start_picture.goes_on.connect(_go_on)
	# Deferred, because the sign that was chosen is one of the things to go.
	_start_picture.begins_anew.connect(_begin_anew, CONNECT_DEFERRED)
	add_child(_start_picture)
	_driver.speed = 0
	_show_portrait()


func _go_on() -> void:
	_start_picture.queue_free()
	_start_picture = null
	_is_portrait = false
	_camera.is_free = false
	_driver.speed = 1
	_hud.visible = true
	_show_tools(true)
	_watch(false)
	_fade.color.a = 1.0


# Without a queen there is a button for another colony. And when the last ant is gone there is
# nothing left to do but to look back.
func _look_after_colony() -> void:
	var is_founding := _driver.home.founding != null
	if _is_founding != is_founding:
		_colony_numbers.fit()  # They are those of a colony from now on, or those of a young queen alone. Nothing else changes.
	_is_founding = is_founding
	_drop_what_is_gone()
	_again_button.visible = not _driver.kin.has_queen()
	# Nobody would hear a young queen who raises the alarm, nor an ant that is alone in the nest of others.
	var ant := _driver.possessed_ant()
	_alarm_button.visible = not is_founding and (ant == null or (ant.caste != Ant.Caste.WINGED and not ant.is_abroad))
	if _driver.kin.is_over() and _end_picture == null:
		_end()
	if _driver.kin.is_lost():
		_lost_for += _driver.world.tick_seconds
		if _lost_for >= tries_again_after:
			_try_again.call_deferred()  # The driver is one of the things to go.


# What shows a nest that is no more goes with it.
func _drop_what_is_gone() -> void:
	var rivals := _driver.rivals()
	for one: World in _nests.keys():
		if one != _nest_of and one != _driver.land and not one in _driver.kin.nests and not one in _driver.kin.worlds and (rivals == null or one != rivals.world):
			(_nests[one] as NestLayer).node.queue_free()
			_nests.erase(one)


# A game that began with a queen alone (DESIGN.md §15.12), and she is dead. Of a thousand young queens only a few ever have a nest, so the next one is in the air at once, over another land.
func _try_again() -> void:
	var whats_in := _driver.home.choice
	_begin_alone(_load_json(TUNING_PATH), _new_seed(), whats_in)


# Where another colony is chosen. For the checks it begins at once.
func _begin_again() -> void:
	if begins_at_once:
		_restart()
	else:
		_open()


# The life of a colony that is no more (EndPicture).
func _end() -> void:
	_keep()
	# If there have been several nests it is about the one that has been there for the longest.
	_told_of = _driver.home if _driver.home.chronicle.seconds >= _driver.land.chronicle.seconds else _driver.land
	_show_nest_of(_told_of)
	var nest := _told_of.nest
	_past = nest.terrain.as_it_was(_told_of.chronicle.first_ground)
	_past_bites = 0
	_terrain_renderer.terrain = _past
	_terrain_renderer.rebuild()
	for shown in _layers[SceneSim.SceneId.NEST].get_children():
		shown.visible = shown == _terrain_renderer
	_end_picture = EndPicture.new()
	_end_picture.layer = START_LAYER
	_end_picture.chronicle = _told_of.chronicle
	_end_picture.show_nest_at = _show_past
	_end_picture.signs.larva_colour = larva_colour
	_end_picture.signs.worm_colour = worm_colour
	_end_picture.signs.queen_colour = queen_colour.lightened(0.45)
	_end_picture.begins_anew.connect(_begin_again, CONNECT_DEFERRED)
	add_child(_end_picture)
	_show_portrait()
	_fade.color.a = 1.0


# Digs the nest again, up to what it was after so many seconds.
func _show_past(seconds: float) -> void:
	var chronicle := _told_of.chronicle
	var until := chronicle.bites_by(seconds)
	if until == _past_bites:
		return
	var first := chronicle.bites_until[_past_bites - 1] if _past_bites > 0 else 0
	var opened := chronicle.cells.slice(first, chronicle.bites_until[until - 1])
	_past_bites = until
	_past.show_open(opened)
	var area := Rect2i(opened[0] % _past.width, floori(float(opened[0]) / _past.width), 1, 1)
	for cell in opened:
		area = area.merge(Rect2i(cell % _past.width, floori(float(cell) / _past.width), 1, 1))
	_terrain_renderer.rebuild_cells(area)


# A picture of the whole nest, without any buttons, and with room below it.
func _show_portrait() -> void:
	_is_portrait = true
	_thumb_input.is_steering = false
	_camera.is_following = false
	_camera.is_free = true
	_hud.visible = false
	_show_tools(false)
	_show_scene(SceneSim.SceneId.NEST)


# What a picture of the nest has to show, in tiles: from the sky down to the lowest place that is
# open, and from the leftmost to the rightmost.
func _nest_extent() -> Rect2:
	var ground := _nest_of.nest.terrain
	var extent := Rect2(_nest_of.nest.entrances[0].x, 0.0, 0.0, 0.0)
	# Hollows that nobody has dug into yet are no part of it.
	var pockets := {}
	for pocket in _nest_of.nest.pockets:
		for cell in ground.hollow_around(Vector2(pocket.x, pocket.y)):
			pockets[floori(float(cell) / ground.width / ground.cells_per_tile) * ground.width_tiles() \
				+ floori(float(cell % ground.width) / ground.cells_per_tile)] = true
	for i in range(ground.open_tiles.size()):
		if ground.open_tiles[i] == 1 and not pockets.has(i):
			extent = extent.merge(Rect2(i % ground.width_tiles(), floori(float(i) / ground.width_tiles()), 1.0, 1.0))
	return Rect2(extent.position.x - PORTRAIT_MARGIN.x, -SKY_OVER_NEST, extent.size.x + PORTRAIT_MARGIN.x * 2.0, extent.end.y + SKY_OVER_NEST + PORTRAIT_MARGIN.y)


# Begins another colony in place of the old one.
func _begin_anew(start: StartPicture.Start, whats_in: Choice = null) -> void:
	var is_small := start == StartPicture.Start.SMALL_NEST
	_is_small = is_small
	var tuning := _load_json(TUNING_PATH)
	# The nest that is behind the signs is the one that you get, unless somebody lives there.
	var world_seed := _new_seed() if _start_picture == null or _start_picture.has_colony else _driver.home.world_seed
	if start == StartPicture.Start.ALONE:
		_begin_alone(tuning, world_seed, whats_in)
		return
	if is_small:
		for section: String in tuning["small_start"]:
			if tuning["small_start"][section] is Dictionary:
				tuning[section].merge(tuning["small_start"][section], true)
	_clear()
	_start(tuning, _new_nest(tuning, world_seed, is_small, whats_in), null, whats_in)
	_fade.color.a = 1.0
	_keep()


# With a young queen who comes flying over land where nobody lives yet (Kin.begin_alone).
func _begin_alone(tuning: Dictionary, world_seed: int, whats_in: Choice) -> void:
	tuning["sim"]["default_seed"] = world_seed
	var kin := Kin.begin_alone(tuning, whats_in)
	if kin == null:
		return  # It has been reported.
	_clear()
	_start(tuning, {}, kin)
	_fade.color.a = 1.0
	_haze_left = 1.0
	_fly_along(0.0)
	_keep()


# The map of a nest that nobody has lived in yet (NestPlan), for a colony with this seed.
func _new_nest(tuning: Dictionary, world_seed: int, is_small := false, whats_in: Choice = null) -> Dictionary:
	tuning["sim"]["default_seed"] = world_seed
	return NestPlan.draw_up(world_seed, is_small, tuning["nest_plan"], (whats_in if whats_in != null else Choice.new()).has_garden())


# Every colony is another one. The Colony panel says which seed it has.
func _new_seed() -> int:
	return int(Time.get_unix_time_from_system()) % 1_000_000


# Writes the colony to its file, unless it is only the picture behind the signs. A dead one is
# not kept: there is nothing left to go on with.
func _keep() -> void:
	_until_keep = KEEPS_EVERY
	if begins_at_once or _start_picture != null or not is_instance_valid(_driver) or _driver.world == null:
		return
	if _driver.kin.is_over() or _driver.kin.is_lost():
		ColonyFile.erase()
	else:
		ColonyFile.write(_driver.kin)


func _show_tools(are_shown: bool) -> void:
	if _colony_overlay != null:
		_colony_overlay.visible = are_shown and _has_tools
	if _tuning_overlay != null:
		_tuning_overlay.visible = are_shown and _has_tools


# The numbers at the top have been held for a while: the tools come, or go again. This device
# remembers it, so that the same app has them on one phone and not on another.
func _toggle_tools() -> void:
	_has_tools = not _has_tools
	if _has_tools:
		var file := FileAccess.open(TOOLS_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string("The tools are shown on this device.")
	else:
		DirAccess.remove_absolute(TOOLS_PATH)
		if _is_watching:
			_watch(false)  # The way back to the ant is one of the tools.
	_show_tools(true)


# Starts another colony in place of this one, from the next seed, so that it is not the
# same again. For the debug tools.
func _restart() -> void:
	var tuning := _load_json(TUNING_PATH)
	var whats_in := _driver.home.choice
	var nest_map := _new_nest(tuning, _driver.home.world_seed + 1, false, whats_in) if not begins_at_once else _load_json(MAP_PATH)
	tuning["sim"]["default_seed"] = _driver.home.world_seed + 1
	_clear()
	_start(tuning, nest_map, null, whats_in)


# The player has walked over to the other nest, or lives on there because everybody here is dead. Or a young queen has flown over, through the mist.
func _show_other_nest(is_elsewhere := true) -> void:
	var kin := _driver.kin
	var thumb_before := _thumb_input
	_clear()
	_start(_load_json(TUNING_PATH), {}, kin)
	_thumb_input.go_on_from(thumb_before)
	var ant := _driver.possessed_ant()
	if ant != null and ant.altitude > 0.0:
		_haze_left = 1.0
		_fly_along(0.0)
	elif is_elsewhere:
		_fade.color.a = 1.0
	_keep()


# Takes away everything there is.
func _clear() -> void:
	_layers.clear()
	_nests.clear()
	_scent_overlays.clear()
	_rival_scent = null
	_border_renderer = null
	_alarm_overlays.clear()
	_worm_scent_overlays.clear()
	_worm_renderers.clear()
	_worm_smells.clear()
	_their_worm_renderer = null
	_brood_renderers.clear()
	_ant_renderers.clear()
	_tipping = null
	_follows = -1
	_start_picture = null
	_end_picture = null
	_told_of = null
	_hands = null
	_is_portrait = false
	_is_resting = false
	_book_button = null
	_book_view = null
	_new_page = null
	_lost_for = 0.0
	for child in get_children():
		remove_child(child)
		child.queue_free()


# Builds everything there is to see, and starts the World: a new one, or one that was kept. What is
# in a new one can be chosen (Choice).
func _start(tuning: Dictionary, nest_map: Dictionary, kept: Kin = null, whats_in: Choice = null) -> void:
	if kept != null:
		tuning["sim"]["default_seed"] = kept.home().world_seed

	# sim/ reads no files, so this side parses them. The sim's sections are passed
	# through to the World unread; "presentation" and "input" are the only sections
	# game/ uses itself.
	_driver = WorldDriver.new()
	_buzz = Buzz.new()
	_buzz.driver = _driver
	add_child(_driver)
	if not (_driver.take_up(kept, tuning) if kept != null else _driver.start(nest_map, tuning, whats_in, _is_small)):
		return  # The World has already reported why.
	_nest_of = _driver.world
	terrain = _nest_of.nest.terrain
	_tile_size = float(tuning["presentation"]["tile_render_size"])
	_sky = Polygon2D.new()
	_sky.visible = false
	_sky.z_index = BEHIND_ALL
	add_child(_sky)
	_nests.clear()
	_take_nest(_build_nest(_nest_of))
	_build_surface()
	_driver.events_drained.connect(_show_events)
	_driver.ticked.connect(_show_digging)
	_driver.ticked.connect(_go_along)
	_driver.ticked.connect(_look_after_colony)
	# Deferred, because the driver is one of the things to go.
	_driver.gone_over.connect(_show_other_nest, CONNECT_DEFERRED)
	_driver.nest_changed.connect(_go_along)
	_driver.others_have_settled.connect(_show_other_nest.bind(false), CONNECT_DEFERRED)

	_thumb_input = ThumbInput.new()
	_thumb_input.driver = _driver
	_thumb_input.landed.connect(_make_way_for_thumb)
	add_child(_thumb_input)
	_camera = CameraController.new()
	_camera.driver = _driver
	_camera.tile_render_size = _tile_size
	add_child(_camera)
	_build_hud()
	if debug_tools:
		_build_tools()
	_use_tuning(tuning)
	_watch(_is_watching)
	# Last, because it may change the tuning as soon as it is there: it
	# remembers what its sliders were set to before.
	if debug_tools:
		_tuning_overlay = TuningOverlay.new()
		_tuning_overlay.layer = TOOLS_LAYER
		_tuning_overlay.file_tuning = tuning
		_tuning_overlay.is_for_leaf_cutters = _driver.home.choice.ants == Choice.Ants.LEAF_CUTTERS
		_tuning_overlay.apply = _change_tuning
		add_child(_tuning_overlay)
	_show_tools(true)


func _build_tools() -> void:
	_colony_overlay = ColonyOverlay.new()
	_colony_overlay.layer = TOOLS_LAYER
	_colony_overlay.driver = _driver
	_colony_overlay.switched.connect(func() -> void: _watch(not _is_watching))
	_colony_overlay.scene_chosen.connect(_show_scene)
	# Deferred, because the button that was tapped is one of the things to go.
	_colony_overlay.restarted.connect(_restart, CONNECT_DEFERRED)
	add_child(_colony_overlay)


# Shows all of a scene and leaves the player's ant to itself, or goes back to the ant.
func _watch(is_watching: bool) -> void:
	_rest(false)
	_is_watching = is_watching
	_night_renderer.is_watching = is_watching
	_thumb_input.is_steering = not is_watching
	_thumb_buttons.visible = not is_watching
	if _hands != null:
		_hands.visible = not is_watching
	_driver.input = TickInput.away() if is_watching else TickInput.new()
	if not is_watching:
		_driver.go_at_game_speed()
	_camera.is_following = not is_watching
	var ant := _driver.possessed_ant()
	_show_scene(_shown_scene if is_watching or ant == null else ant.scene_id)
	if _colony_overlay != null:
		_colony_overlay.show_watching(is_watching, _shown_scene)


# Lets the winter go by quickly while all is well, with the player's ant among the others, or stops doing so.
func _rest(is_resting: bool) -> void:
	if is_resting == _is_resting or (is_resting and _is_watching):
		return
	_is_resting = is_resting
	_moon_button.is_resting = is_resting
	_thumb_input.is_steering = not is_resting
	_thumb_buttons.visible = not is_resting
	if _hands != null:
		_hands.visible = not is_resting
	_driver.input = TickInput.away() if is_resting else TickInput.new()
	if is_resting:
		_show_what_is_the_matter(false)
		_driver.speed = _rest_speed
	else:
		_driver.go_at_game_speed()


# It wakes up at once if something happens, or when spring has come. Meanwhile the screen is darker.
func _look_after_rest(delta: float) -> void:
	if _is_resting and _driver.speed > 0 and _driver.kin.matter(true) != Rest.Matter.NONE:
		_rest(false)
	_shade.color.a = move_toward(_shade.color.a, rest_colour.a if _is_resting else 0.0, delta * rest_colour.a / REST_FADES_IN)


# A notch beside the player's ant points for a while to where that is, or no longer.
func _show_what_is_the_matter(is_shown := true) -> void:
	for id in _ant_renderers:
		_ant_renderers[id].show_the_matter(is_shown)


# The view goes where the player's ant is. When that has gone through the entrance, or
# has died and the nearest worker is in the other scene, that is the other scene.
func _go_along() -> void:
	# There is one worm on this land. Outside it looks the same whichever nest of the colony it is after.
	_worm_smell_renderer.worm_renderer.world = _driver.kin.with_worm()
	var ant := _driver.possessed_ant()
	if _is_watching or ant == null:
		return
	var is_the_same := ant.id == _follows
	_follows = ant.id
	if ant.scene_id == _shown_scene:
		return
	if is_the_same and tip_time > 0.0:
		_tip_over(ant.scene_id)
	else:
		_show_scene(ant.scene_id)
		_fade.color.a = 1.0


# The nest on the screen is that of this colony from now on. The ground outside stays as it is.
func _show_nest_of(world: World) -> void:
	if world == _nest_of:
		return
	var before: NestLayer = _nests[_nest_of]
	before.node.visible = false
	before.node.process_mode = Node.PROCESS_MODE_DISABLED
	var place := before.node.get_index()
	if not _nests.has(world):
		_nests[world] = _build_nest(world, true)
	var now: NestLayer = _nests[world]
	now.terrain_renderer.catch_up()
	move_child(now.node, place)
	_nest_of = world
	terrain = world.nest.terrain
	_take_nest(now)
	# It has seen nothing yet of the weather and the time of the year.
	_season_shows = Vector2(-1.0, -1.0)
	_sky_shows = Vector3(-1.0, -1.0, -1.0)
	_rain_shown = -1.0
	_use_tuning(_tuning)
	_show_only(_shown_scene)


# Whatever shows a nest is that of this one from now on.
func _take_nest(shown: NestLayer) -> void:
	_nests[shown.world] = shown
	_layers[SceneSim.SceneId.NEST] = shown.node
	_terrain_renderer = shown.terrain_renderer
	_pebbles_on_cut = shown.pebbles_on_cut
	_roofs_on_cut = shown.roofs_on_cut
	_colony_renderer = shown.colony_renderer
	_queen_renderer = shown.queen_renderer
	_brood_renderers[SceneSim.SceneId.NEST] = shown.brood_renderer
	_worm_renderers[SceneSim.SceneId.NEST] = shown.worm_renderer
	_ant_renderers[SceneSim.SceneId.NEST] = shown.ant_renderer


# On the way to another hill, one of its own colony or that of the rivals, that nest is made ready, a piece in every frame, so that nothing stutters when the ant goes in.
func _prepare_nest() -> void:
	var ant := _driver.possessed_ant()
	if ant == null or ant.scene_id != SceneSim.SceneId.SURFACE:
		return
	var next := _nest_ahead(ant)
	if next == null:
		return
	if not _nests.has(next):
		var made := _build_nest(next, true)
		made.node.visible = false
		made.node.process_mode = Node.PROCESS_MODE_DISABLED
		_nests[next] = made
		_take_nest(_nests[_nest_of])  # The one on the screen is still the other one.
		return
	(_nests[next] as NestLayer).terrain_renderer.rebuild_a_piece()


# The nest that the ant is close to and that is not on the screen when it goes in, or null. A young queen who is alone will have hers right where she is.
func _nest_ahead(ant: Ant) -> World:
	if _driver.home.surface.is_wild:
		return _driver.home if _driver.home != _nest_of else null
	var all: Array[World] = _driver.kin.all_here() if _driver.kin.here == 0 else [_driver.home] as Array[World]
	if _driver.rivals() != null:
		all.append(_driver.rivals().world)
	var nearest: World = null
	var closest := PREPARES_FROM
	for one in all:
		var far := one.surface.nearest_entrance(ant.position).place.distance_to(ant.position)
		if far <= closest and not one.surface.is_wild:
			closest = far
			nearest = one
	return nearest if nearest != _nest_of else null


# --- The view that tips over (Tipping) ----------------------------------------------------------

# From where it is now, and that may be halfway.
func _tip_over(scene_id: SceneSim.SceneId) -> void:
	if _tipping is Leaning:
		_stop_tipping()  # It has only just come down from a plant.
	if scene_id == SceneSim.SceneId.NEST and _nest_of != _driver.world:
		if _tipping != null:
			_stop_tipping()
		_show_nest_of(_driver.world)
	if _tipping == null:
		_tipping = Tipping.new()
		var entrance := _nest_of.surface.entrances[0]
		_tipping.line_y = entrance.place.y
		_tipping.offset_x = entrance.place.x - entrance.x
		_tipping.share = 1.0 if _shown_scene == SceneSim.SceneId.SURFACE else 0.0
		_tipping.is_surface_shown = _shown_scene == SceneSim.SceneId.SURFACE
		_tipping.inward = _tipping.share
		# How the ant was seen last, so that it goes on from there.
		var was := _ant_renderers[_shown_scene].last_marked()
		if was != null:
			_tipping.come_over(Tipping.turned_in(was.pose, was.yaw, was.footing), _tipping.in_space(_shown_scene, was.pose.position, was.footing.height if was.footing != null else 0.0))
		for id in _layers:
			_layers[id].visible = true
			_layers[id].process_mode = Node.PROCESS_MODE_INHERIT
			_ant_renderers[id].tipping = _tipping
		_camera.tipping = _tipping
		_sky.visible = true
		_layers[SceneSim.SceneId.SURFACE].z_index = BEHIND_NEST
		# The ants outside stand up over the edge of the slice.
		_ant_renderers[SceneSim.SceneId.SURFACE].z_index = -BEHIND_NEST + 1
	_tipping.change_scene()
	# The same place in the other scene.
	var across := Vector2(_tipping.offset_x, _tipping.line_y) * _tile_size
	_camera.position += across if scene_id == SceneSim.SceneId.SURFACE else -across
	_shown_scene = scene_id
	_tipping.is_surface_shown = scene_id == SceneSim.SceneId.SURFACE
	_camera.has_sky = scene_id == SceneSim.SceneId.NEST
	_camera.map_size = _map_size()
	_cover_view()
	_lay_out()


# One frame further. In a pause it stands still like everything else.
func _tip_on(delta: float) -> void:
	if _tipping == null or _driver.speed == 0:
		return
	var goal := _tipping.goal(_shown_scene)
	_tipping.go_on(delta)
	_tipping.share = move_toward(_tipping.share, goal, delta / tip_time) if tip_time > 0.0 else goal
	if _tipping.share == goal and not _tipping.stays():
		_stop_tipping()
	else:
		_camera.zoom = _zoom()
		_lay_out()


# Whatever is drawn again forgets that it is clipped.
func _clip_again(shown: CanvasItem) -> void:
	if _clipped.has(shown):
		RenderingServer.canvas_item_set_clip(shown.get_canvas_item(), true)


# When the player's ant climbs a plant the view leans over (Leaning), and rises again when it is down.
func _lean_along() -> void:
	var ant := _driver.possessed_ant() if not _is_watching else null
	var plants := _driver.world.surface.plants
	var plant := plants.find(ant.plant_id) if ant != null and plants != null and ant.plant_id >= 0 else null
	var leaning := _tipping as Leaning
	if leaning != null:
		if leaning.is_up != (plant != null):
			leaning.is_up = plant != null
			leaning.change_scene()  # It does not jump from the stem to the ground, or back.
		leaning.is_slicing = plant != null and ant.is_slicing and ant.limb_side > 0
		leaning.is_at_herd = plant != null and _driver.world.aphids().near(ant, _driver.world) != null
		if plant != null:
			leaning.foot = plant.place
	if plant == null or _tipping != null or _shown_scene != SceneSim.SceneId.SURFACE:
		return
	leaning = Leaning.new()
	leaning.share = 1.0
	leaning.is_surface_shown = true
	leaning.foot = plant.place
	leaning.line_y = plant.place.y
	_tipping = leaning
	var was := _ant_renderers[SceneSim.SceneId.SURFACE].last_marked()
	if was != null:
		leaning.come_over(Tipping.turned_in(was.pose, was.yaw, was.footing), leaning.in_space(SceneSim.SceneId.SURFACE, was.pose.position, was.footing.height if was.footing != null else 0.0))
		leaning.change_scene()
	_ant_renderers[SceneSim.SceneId.SURFACE].tipping = leaning
	_climber_renderer.tipping = leaning
	_camera.tipping = leaning
	_tell_leaning(leaning)
	_sky.visible = true
	_lay_out()


# Those that look different then, or null when the view is as always again.
func _tell_leaning(leaning: Leaning) -> void:
	_plant_renderer.leaning = leaning
	_night_renderer.leaning = leaning
	_fall_renderer.leaning = leaning
	_rain_above.leaning = leaning
	_worm_renderers[SceneSim.SceneId.SURFACE].leaning = leaning
	if _their_worm_renderer != null:
		_their_worm_renderer.leaning = leaning


# Lays both scenes out as they are seen now.
func _lay_out() -> void:
	_sky.color = _sky_now()
	var leaning := _tipping as Leaning
	var half := _camera.view_size().y / 2.0
	var line := _tipping.line_at().y * _tile_size
	_tipping.reach_up = (line - _camera.position.y + half) / _tile_size + 0.5
	_tipping.reach_down = (_camera.position.y + half - line) / _tile_size + 0.5
	for id in _layers:
		_layers[id].transform = _tipping.layout(id, _tile_size)
	# Of the surface one sees what lies between the horizon and the cut. The ants stand up from it, and so do hills,
	# stones and twigs.
	var shows := _tipping.surface_shows(_tile_size)
	var stands_up := _tipping.surface_shows(_tile_size, Tipping.HIGHEST)
	# These see to it themselves, or are not on the ground.
	var see_to_it: Array[Node] = [_ant_renderers[SceneSim.SceneId.SURFACE], _climber_renderer, _plant_renderer, _plant_renderer.front, _plant_renderer.slit,
		_snippet_renderer.air]
	if leaning != null:
		see_to_it.append_array([_trunk_renderer, _rain_above, _wind_renderer, _night_renderer, _fall_renderer])
	_clipped.clear()
	for shown in _layers[SceneSim.SceneId.SURFACE].get_children():
		if shown not in see_to_it:
			_clipped[shown] = true
			RenderingServer.canvas_item_set_custom_rect(shown.get_canvas_item(), true, stands_up if shown in [_ground_renderer, _obstacle_renderer, _stem_over_worm, _pebble_renderer, _roof_renderer] else shows)
			RenderingServer.canvas_item_set_clip(shown.get_canvas_item(), true)
	var relief := _tipping.relief(_tile_size)
	_obstacle_renderer.set_look(relief)
	_stem_over_worm.set_look(relief)
	_pebble_renderer.set_look(relief)
	_roof_renderer.set_look(relief)
	relief["flatness"] = _tipping.squash(SceneSim.SceneId.SURFACE)
	var standing := relief.duplicate()
	if leaning != null:
		var air := _sky.color.lerp(Color.WHITE, PALER_AT_HORIZON)
		standing.merge(leaning.distance(_tile_size, air))
		standing.merge({"leaned": leaning.leaned(), "line_px": leaning.line_y * _tile_size})
		# What hangs on the bark is flat, and so is not to be seen from the side.
		_resin_outside.modulate.a = 1.0 - leaning.leaned()
		if leaning.share != _leaned_for:
			_leaned_for = leaning.share
			_food_renderer.queue_redraw()  # Crumbs do not get flat (FoodPictures).
	_plant_renderer.set_look(standing)
	_snippet_renderer.set_look(standing)
	_trunk_renderer.set_look(standing)
	relief["haze_colour"] = Color(_sky.color if leaning == null else standing["haze"], HAZE * cos(_tipping.angle()))
	_ground_renderer.set_look(relief)
	for shown in _layers[SceneSim.SceneId.NEST].get_children():
		if shown != _terrain_renderer and shown != _ant_renderers[SceneSim.SceneId.NEST]:
			shown.modulate.a = _tipping.nest_shows()
	_terrain_renderer.set_look({"sky_opacity": 0.0, "closes": 1.0 - _tipping.nest_shows()})
	_worm_renderers[SceneSim.SceneId.NEST].rim_shows = 1.0 - smoothstep(0.0, 0.15, _tipping.share)
	var view := Rect2(_camera.position - _camera.view_size(), _camera.view_size() * 2.0)
	_sky.polygon = PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)])
	if leaning != null:
		# Toward the horizon it is paler.
		var horizon: float = standing["horizon"]
		var high := minf(view.position.y, horizon - SKY_PALES_OVER * _tile_size)
		_sky.polygon = PackedVector2Array([Vector2(view.position.x, high), Vector2(view.end.x, high), Vector2(view.end.x, horizon - SKY_PALES_OVER * _tile_size),
			Vector2(view.end.x, horizon + 2.0), Vector2(view.position.x, horizon + 2.0), Vector2(view.position.x, horizon - SKY_PALES_OVER * _tile_size)])
		var pale := Color(standing["haze"], 1.0)
		_sky.vertex_colors = PackedColorArray([_sky.color, _sky.color, _sky.color, pale, pale, _sky.color])
		_sky.color = Color.WHITE


# Only one of them is to be seen again, just as it always is.
func _stop_tipping() -> void:
	if _tipping == null:
		return
	_tipping = null
	_camera.tipping = null
	_climber_renderer.tipping = null
	_tell_leaning(null)
	_food_renderer.queue_redraw()
	_resin_outside.modulate.a = 1.0
	_sky.visible = false
	_sky.vertex_colors = PackedColorArray()
	for id in _layers:
		_layers[id].transform = Transform2D.IDENTITY
		_layers[id].z_index = 0
		_ant_renderers[id].tipping = null
		_ant_renderers[id].z_index = 0
	for shown: CanvasItem in _clipped:
		RenderingServer.canvas_item_set_clip(shown.get_canvas_item(), false)
		# Not none at all: until it is drawn anew the engine would take what it covers for nothing, and leave it out. So stones, twigs and roofs were
		# gone for a while after one had come out of the nest, until v0.11.
		RenderingServer.canvas_item_set_custom_rect(shown.get_canvas_item(), true, EVERYWHERE)
	_clipped.clear()
	_camera.zoom = _zoom()
	var from_above := {"slant": 0.0, "between": Vector2(-1e9, 1e9), "flatness": 1.0}
	_obstacle_renderer.set_look(from_above)
	_stem_over_worm.set_look(from_above)
	_pebble_renderer.set_look(from_above)
	_roof_renderer.set_look(from_above)
	_plant_renderer.set_look(from_above)
	_snippet_renderer.set_look(from_above)
	_trunk_renderer.set_look(from_above.merged({"leaned": 0.0, "haze": Color(0.0, 0.0, 0.0, 0.0)}))
	from_above["haze_colour"] = Color(0.0, 0.0, 0.0, 0.0)
	_ground_renderer.set_look(from_above)
	for shown in _layers[SceneSim.SceneId.NEST].get_children():
		shown.modulate.a = 1.0
	_terrain_renderer.set_look({"sky_opacity": 1.0, "closes": 0.0})
	_worm_renderers[SceneSim.SceneId.NEST].rim_shows = 1.0
	_show_only(_shown_scene)
	_cover_view()


# The higher the player's ant flies the more of the land there is to see. And close to where the other land begins there is mist all around it.
func _fly_along(delta: float) -> void:
	var ant := _driver.possessed_ant() if not _is_watching and not _is_portrait else null
	var pose := _driver.drawn_pose(ant) if ant != null else null
	var altitude := pose.altitude if pose != null else 0.0
	if altitude != _altitude:
		_altitude = altitude
		if _tipping == null and not _is_watching and not _is_portrait:
			_camera.zoom = _zoom()
			_cover_view()
	_haze_left = maxf(_haze_left - delta / mist_clears_in, 0.0) if mist_clears_in > 0.0 else 0.0
	# Beyond the edge there is only something in a family from before v0.14.
	_mist_renderer.share = altitude / Swarming.HIGH if ant != null and ant.mated >= 1.0 and _driver.kin.worlds.size() > 1 else 0.0
	_haze.color.a = maxf(_mist_renderer.depth_at(pose.position) * _mist_renderer.share if pose != null else 0.0, smoothstep(0.0, 1.0, _haze_left))


func _process(delta: float) -> void:
	if is_instance_valid(_driver) and _climber_renderer != null:
		_prepare_nest()
		_lean_along()
		_fly_along(delta)
		_buzz.go_on(delta)
	_tip_on(delta)
	_until_keep -= delta
	if _until_keep <= 0.0 and (_until_keep <= -WAITS_FOR_THUMB or not is_instance_valid(_thumb_input) or not _thumb_input.is_down()):
		_keep()
	if is_instance_valid(_terrain_renderer) and is_instance_valid(_driver):
		_show_weather(delta)
	if is_instance_valid(_shade):
		_look_after_rest(delta)
	if is_instance_valid(_fade) and _fade.color.a > 0.0:
		_fade.color.a = maxf(_fade.color.a - delta / fade_time, 0.0) if fade_time > 0.0 else 0.0


# What the sky is like: by day and at night, with clouds and without. And how wet the ground is.
func _show_weather(delta: float) -> void:
	var weather := _driver.world.weather()
	_show_season()
	_terrain_renderer.take_frost(_nest_of.frost(), delta * _driver.speed)
	_pebble_renderer.go_on(delta * _driver.speed)
	_pebbles_on_cut.go_on(delta * _driver.speed)
	_roof_renderer.go_on(delta * _driver.speed)
	_roofs_on_cut.go_on(delta * _driver.speed)
	if _driver.land.snow().pit_changes != _pits_show:
		_pits_show = _driver.land.snow().pit_changes
		_ground_renderer.take_pits(_driver.land.snow().pits)
	var shows := Vector3(_driver.world.daytime.darkness(), weather.clouds(), weather.wet)
	if (shows - _sky_shows).length() > 0.01 or (shows != _sky_shows and shows.y * shows.z == 0.0):
		_sky_shows = shows
		_terrain_renderer.set_look({"sky_colour": _sky_now(), "wet": weather.wet, "soaks_px": maxf(weather.soaks_down, 0.1) * _tile_size})
		_ground_renderer.set_look({"wet": weather.wet, "mirror_colour": _sky_now()})
	if weather.rain > 0.0 and _driver.speed > 0:
		_rain_seconds += delta
	if weather.rain != _rain_shown or weather.rain > 0.0:
		_rain_shown = weather.rain
		_terrain_renderer.set_look({"rain": weather.rain, "rain_seconds": _rain_seconds, "snows": weather.snows})


# What the ground looks like at this time of the year.
func _show_season() -> void:
	var seasons := _driver.world.seasons()
	if not seasons.is_on or (seasons.year == _season_shows.x and seasons.snow == _season_shows.y):
		return
	_season_shows = Vector2(seasons.year, seasons.snow)
	_ground_renderer.set_look({"season": Vector3(seasons.share(Seasons.Season.SPRING), seasons.share(Seasons.Season.SUMMER), seasons.share(Seasons.Season.AUTUMN)),
		"snow": seasons.snow})
	_obstacle_renderer.set_look({"snow": seasons.snow})
	_pebble_renderer.set_look({"snow": seasons.snow})
	_pebbles_on_cut.set_look({"snow": seasons.snow})
	_roof_renderer.set_look({"snow": seasons.snow})
	_roofs_on_cut.set_look({"snow": seasons.snow})
	_terrain_renderer.set_look({"snow": seasons.snow})


func _sky_now() -> Color:
	return sky_colour.lerp(cloudy_sky_colour, clampf(_sky_shows.y, 0.0, 1.0)).lerp(night_sky_colour, clampf(_sky_shows.x, 0.0, 1.0))


# What lies over the game on the screen (DESIGN.md §11.2): how the colony is doing, two
# buttons, and the dark that a new scene fades in from.
func _build_hud() -> void:
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = FADE_LAYER
	add_child(fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(fade_colour, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE  # The thumb goes on steering through it.
	fade_layer.add_child(_fade)
	_shade = ColorRect.new()
	_shade.color = Color(rest_colour, 0.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(_shade)
	_haze = ColorRect.new()
	_haze.color = Color(mist_colour, 0.0)
	_haze.set_anchors_preset(Control.PRESET_FULL_RECT)
	_haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(_haze)
	_hud = CanvasLayer.new()
	_hud.layer = HUD_LAYER
	add_child(_hud)
	var hud := _hud
	_scent_button = ScentButton.new()
	_scent_button.toggled.connect(_show_scent_plainly)
	hud.add_child(_scent_button)
	_pause_button = PauseButton.new()
	_pause_button.tapped.connect(_driver.toggle_pause)
	_driver.speed_changed.connect(func() -> void:
		_pause_button.is_paused = _driver.speed == 0
		_offer_book())
	hud.add_child(_pause_button)
	_colony_numbers = ColonyNumbers.new()
	_colony_numbers.driver = _driver
	_colony_numbers.meat_colour = meat_colour
	_colony_numbers.drop_colour = drop_colour
	_colony_numbers.larva_colour = larva_colour
	_colony_numbers.soil_colour = spoil_load_colour
	_colony_numbers.clay_colour = clay_load_colour
	_colony_numbers.leaf_colour = fallen_leaf_colour
	_colony_numbers.frosty_colour = frosty_colour
	_colony_numbers.fat_colour = fat_colour
	_colony_numbers.stick_colour = stick_colour.lightened(0.35)
	_colony_numbers.held_long.connect(_toggle_tools)
	hud.add_child(_colony_numbers)
	_deed_button = DeedButton.new()
	_deed_button.driver = _driver
	_deed_button.meat_colour = meat_colour
	_deed_button.larva_colour = larva_colour
	_deed_button.drop_colour = Color(drop_colour, 1.0)
	_deed_button.queen_colour = queen_colour.lightened(0.25)
	_deed_button.soil_colour = spoil_load_colour
	_deed_button.clay_colour = clay_load_colour
	_deed_button.leaf_colour = fallen_leaf_colour
	_deed_button.frosty_colour = frosty_colour
	_deed_button.mark_colour = possessed_colour
	_deed_button.stick_colour = stick_colour.lightened(0.35)
	_deed_button.thief_colour = thief_colour.lightened(0.35)
	_thumb_buttons = Control.new()
	_thumb_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_thumb_buttons)
	_thumb_buttons.add_child(_deed_button)
	_caste_button = CasteButton.new()
	_caste_button.driver = _driver
	_caste_button.mark_colour = possessed_colour
	_thumb_buttons.add_child(_caste_button)
	_wings_button = WingsButton.new()
	_wings_button.driver = _driver
	_wings_button.queen_colour = ant_colour.lerp(queen_colour, 0.7).lightened(0.32)
	_wings_button.mark_colour = possessed_colour
	_thumb_buttons.add_child(_wings_button)
	_moon_button = MoonButton.new()
	_moon_button.driver = _driver
	_moon_button.moon_colour = moon_colour
	_moon_button.frosty_colour = frosty_colour
	_moon_button.larva_colour = larva_colour
	_moon_button.soil_colour = spoil_load_colour
	_moon_button.rests.connect(_rest.bind(true))
	_moon_button.wakes.connect(_rest.bind(false))
	_moon_button.asks.connect(_show_what_is_the_matter)
	hud.add_child(_moon_button)
	_alarm_button = AlarmButton.new()
	_alarm_button.driver = _driver
	_alarm_button.colour = alarm_colour
	_thumb_buttons.add_child(_alarm_button)
	if not begins_at_once:
		_hands = Hands.new()
		_hands.driver = _driver
		_hands.tile_render_size = _tile_size
		_hands.deed_button = _deed_button
		_hands.alarm_button = _alarm_button
		_hands.caste_button = _caste_button
		_hands.wings_button = _wings_button
		_hands.moon_button = _moon_button
		hud.add_child(_hands)
		_build_book()
	_again_button = AgainButton.new()
	_again_button.visible = false
	# Deferred, because the button that was tapped is one of the things to go.
	_again_button.tapped.connect(_begin_again, CONNECT_DEFERRED)
	hud.add_child(_again_button)


func _build_book() -> void:
	_book = Book.new()
	_book_button = BookButton.new()
	_book_button.visible = false
	_book_button.tapped.connect(_open_book)
	_hud.add_child(_book_button)
	_new_page = NewPage.new()
	_new_page.driver = _driver
	_new_page.book = _book
	_new_page.pause_button = _pause_button
	_new_page.tile_render_size = _tile_size
	_hud.add_child(_new_page)


# Its button is there during a pause, if there is anything in it yet.
func _offer_book() -> void:
	if _book_button != null:
		_fit_view()  # Whether there is a button between it and the pause may have changed.
		_book_button.news = _book.unread()
		_book_button.visible = _driver.speed == 0 and not _book.met().is_empty()


func _open_book() -> void:
	if _book_view != null or _driver.speed != 0:
		return
	_book_view = BookView.new()
	_book_view.book = _book
	_book_view.closed.connect(_close_book, CONNECT_DEFERRED)
	_hud.add_child(_book_view)


func _close_book() -> void:
	if _book_view != null:
		_book_view.queue_free()
		_book_view = null
		_new_page.show_news()
		_offer_book()


# The buttons for the free thumb are always on the side of the thumb that does not steer.
# They change over when the other one starts to, but not from under a finger.
func _make_way_for_thumb(at: Vector2) -> void:
	var is_on_right := at.x > get_viewport_rect().size.x / 2.0
	if is_on_right != _is_steered_on_right and not _deed_button.is_held() and not _alarm_button.is_held() and not _caste_button.is_held() and not _wings_button.is_held() and not _moon_button.is_held():
		_is_steered_on_right = is_on_right
		_place_thumb_buttons()


func _place_thumb_buttons() -> void:
	var area := TouchControl.safe_area(get_viewport())
	var left := area.position.x + THUMB_MARGIN if _is_steered_on_right else area.end.x - THUMB_MARGIN - DeedButton.SIZE.x
	_deed_button.position = Vector2(left, area.end.y - THUMB_MARGIN - DeedButton.SIZE.y)
	# Toward the middle of the screen, also well away from where the thumb rests.
	var aside := DeedButton.SIZE.x + caste_button_gap if _is_steered_on_right else -caste_button_gap - CasteButton.SIZE.x
	_caste_button.position = _deed_button.position + Vector2(aside, (DeedButton.SIZE.y - CasteButton.SIZE.y) / 2.0)
	# Above that one, and as far from the alarm as from the edge of the screen.
	_wings_button.position = Vector2(_caste_button.position.x + (WINGS_ASIDE if _is_steered_on_right else CasteButton.SIZE.x - WingsButton.SIZE.x - WINGS_ASIDE),
		_caste_button.position.y - WingsButton.SIZE.y - alarm_button_gap)
	_moon_button.position = _wings_button.position
	_alarm_button.position = _deed_button.position + Vector2((DeedButton.SIZE.x - AlarmButton.SIZE.x) / 2.0, -AlarmButton.SIZE.y - alarm_button_gap)


func _show_scent_plainly(is_plain: bool) -> void:
	if _rival_scent != null:
		_rival_scent.is_plain = is_plain
	if _border_renderer != null:
		_border_renderer.visible = is_plain
	for overlay in _scent_overlays + _alarm_overlays + _worm_scent_overlays:
		overlay.is_plain = is_plain


# Everything there is to see in a nest, from the back to the front: in the one that the player's ant is in, or was in last.
#
# `in_pieces` leaves out what takes long: the picture of the ground (_prepare_nest).
func _build_nest(world: World, in_pieces := false) -> NestLayer:
	var nest := world.nest
	var made := NestLayer.new()
	made.world = world
	made.node = Node2D.new()
	var layer := made.node
	add_child(layer)
	var terrain_renderer := TerrainRenderer.new()
	made.terrain_renderer = terrain_renderer
	terrain_renderer.terrain = nest.terrain
	terrain_renderer.tile_render_size = _tile_size
	terrain_renderer.set_look({
		"sky_colour": sky_colour,
		"soil_colour": soil_colour,
		"soil_deep_colour": soil_deep_colour,
		"open_colour": open_colour,
		"open_deep_colour": open_deep_colour,
		"rim_colour": rim_colour,
		"rock_colour": rock_colour,
		"rock_edge_colour": rock_edge_colour,
		"spoil_colour": spoil_colour,
		"heap_colour": heap_colour,
		"clay_colour": clay_colour,
		"loose_clay_colour": loose_clay_colour,
		"coat_colour": clay_coat_colour,
		"rim_width": rim_width,
		"grain_strength": grain_strength,
		"clump_strength": clump_strength,
	})
	terrain_renderer.surface = world.surface
	layer.add_child(terrain_renderer)
	if in_pieces:
		terrain_renderer.rebuild_a_piece()
	else:
		terrain_renderer.rebuild()
	made.pebbles_on_cut = _add_pebbles(layer, world.surface)
	made.pebbles_on_cut.nest = nest
	made.roofs_on_cut = _add_roofs(layer, world.surface)
	made.roofs_on_cut.nest = nest
	made.scent = _add_scent(layer, nest)
	made.alarm = _add_alarm(layer, nest)
	made.worm_scent = _add_worm_scent(layer, nest)
	for overlay: ScentOverlay in [made.scent, made.alarm, made.worm_scent]:
		overlay.keep_to_open(terrain_renderer.texture())
	made.colony_renderer = ColonyRenderer.new()
	made.colony_renderer.driver = _driver
	made.colony_renderer.world = world
	made.colony_renderer.scene_sim = nest
	made.colony_renderer.tile_render_size = _tile_size
	made.colony_renderer.meat_colour = meat_colour
	layer.add_child(made.colony_renderer)
	made.garden_renderer = GardenRenderer.new()
	made.garden_renderer.driver = _driver
	made.garden_renderer.world = world
	made.garden_renderer.scene_sim = nest
	made.garden_renderer.tile_render_size = _tile_size
	layer.add_child(made.garden_renderer)
	_add_resin(layer, nest)
	_add_waste(layer, nest, world)
	var queen_renderer := QueenRenderer.new()
	made.queen_renderer = queen_renderer
	made.brood_renderer = _add_brood(layer, nest, world)
	made.brood_renderer.queen_renderer = queen_renderer
	queen_renderer.driver = _driver
	queen_renderer.world = world
	queen_renderer.tile_render_size = _tile_size
	queen_renderer.colour = queen_colour
	queen_renderer.stripe_colour = queen_stripe_colour
	queen_renderer.meat_colour = meat_colour
	queen_renderer.dead_colour = spoil_load_colour
	queen_renderer.wound_colour = worm_bite_colour.darkened(0.75)
	queen_renderer.young_colour = (cutter_colour if world.choice.ants == Choice.Ants.LEAF_CUTTERS else ant_colour).lerp(queen_colour, AntRenderer.QUEENLY)
	queen_renderer.spoil_colour = spoil_load_colour
	queen_renderer.mark_colour = possessed_colour
	queen_renderer.alarm_colour = alarm_colour
	layer.add_child(queen_renderer)
	var thief_renderer := ThiefRenderer.new()
	thief_renderer.driver = _driver
	thief_renderer.world = world
	thief_renderer.tile_render_size = _tile_size
	thief_renderer.ant_length = ant_length_tiles
	thief_renderer.colour = thief_colour
	thief_renderer.gallery_colour = open_deep_colour
	thief_renderer.edge_colour = rim_colour
	thief_renderer.soil_colour = spoil_colour
	layer.add_child(thief_renderer)
	_add_finds(layer, nest)
	made.worm_renderer = _add_worm(layer, nest, world)
	made.ant_renderer = _add_ants(layer, nest)
	made.ant_renderer.garden = made.garden_renderer
	var water_renderer := WaterRenderer.new()
	water_renderer.driver = _driver
	water_renderer.scene_sim = nest
	water_renderer.tile_render_size = _tile_size
	water_renderer.ground = terrain_renderer.texture()
	water_renderer.water_colour = water_colour
	water_renderer.light_colour = water_light_colour
	layer.add_child(water_renderer)
	return made


# And on the surface.
func _build_surface() -> void:
	var surface := _driver.land.surface
	var layer := _add_layer(surface)
	_ground_renderer = GroundRenderer.new()
	_ground_renderer.scene_sim = surface
	_ground_renderer.tile_render_size = _tile_size
	_ground_renderer.set_look({
		"ground_colour": ground_colour,
		"ground_dark_colour": ground_dark_colour,
		"ground_dry_colour": ground_dry_colour,
		"soil_colour": heap_colour,
		"clay_colour": loose_clay_colour,
		"hole_colour": hole_colour,
	})
	_ground_renderer.load_colour = heap_colour.lightened(0.12)
	layer.add_child(_ground_renderer)
	if _driver.rivals() != null and _driver.rivals().border.is_on:
		_border_renderer = BorderRenderer.new()
		_border_renderer.border = _driver.rivals().border
		_border_renderer.land_size = surface.size
		_border_renderer.tile_render_size = _tile_size
		_border_renderer.veil_colour = border_veil_colour
		_border_renderer.line_colour = border_line_colour
		layer.add_child(_border_renderer)
	_add_scent(layer, surface)
	if _driver.rivals() != null:
		_add_rival_scent(layer)
	_add_alarm(layer, surface)
	_add_worm_scent(layer, surface)
	_glow_renderer = GlowRenderer.new()
	_glow_renderer.scene_sim = surface
	_glow_renderer.tile_render_size = _tile_size
	_glow_renderer.colour = alarm_colour
	layer.add_child(_glow_renderer)
	_obstacle_renderer = ObstacleRenderer.new()
	_stem_over_worm = ObstacleRenderer.new()
	_stem_over_worm.driver = _driver
	for renderer: ObstacleRenderer in [_obstacle_renderer, _stem_over_worm]:
		renderer.scene_sim = surface
		renderer.tile_render_size = _tile_size
		renderer.set_look({
			"stone_colour": stone_colour,
			"lichen_colour": lichen_colour,
			"twig_colour": twig_colour,
			"shadow_colour": shadow_colour,
		})
	layer.add_child(_obstacle_renderer)
	_trunk_renderer = TrunkRenderer.new()
	_trunk_renderer.driver = _driver
	_trunk_renderer.scene_sim = surface
	_trunk_renderer.tile_render_size = _tile_size
	_trunk_renderer.shadow_colour = shadow_colour
	layer.add_child(_trunk_renderer)
	_pebble_renderer = _add_pebbles(layer, surface)
	_roof_renderer = _add_roofs(layer, surface)
	_resin_outside = _add_resin(layer, surface)
	_food_smell_renderer = FoodSmellRenderer.new()
	_food_smell_renderer.scene_sim = surface
	_food_smell_renderer.tile_render_size = _tile_size
	_food_smell_renderer.set_look({"smell_colour": food_smell_colour, "sweet_colour": sweet_smell_colour, "meat_colour": meat_smell_colour})
	layer.add_child(_food_smell_renderer)
	_worm_smell_renderer = _add_worm_smell(layer, surface)
	var their_worm_smell := _add_worm_smell(layer, _driver.rivals().world.surface) if _driver.rivals() != null else null
	_wind_renderer = WindRenderer.new()
	_wind_renderer.driver = _driver
	_wind_renderer.scene_sim = surface
	_wind_renderer.tile_render_size = _tile_size
	_wind_renderer.colour = wind_colour
	layer.add_child(_wind_renderer)
	_food_renderer = FoodRenderer.new()
	_food_renderer.scene_sim = surface
	_food_renderer.tile_render_size = _tile_size
	layer.add_child(_food_renderer)
	_buried_smell_renderer = BuriedSmellRenderer.new()
	_buried_smell_renderer.scene_sim = surface
	_buried_smell_renderer.driver = _driver
	_buried_smell_renderer.tile_render_size = _tile_size
	_buried_smell_renderer.set_look({"smell_colour": food_smell_colour})
	layer.add_child(_buried_smell_renderer)
	_snow_renderer = SnowRenderer.new()
	_snow_renderer.driver = _driver
	_snow_renderer.tile_render_size = _tile_size
	layer.add_child(_snow_renderer)
	_add_rain(layer, false)
	var litter_renderer := LitterRenderer.new()
	litter_renderer.scene_sim = surface
	litter_renderer.tile_render_size = _tile_size
	litter_renderer.colour = stick_colour
	litter_renderer.shadow_colour = shadow_colour
	layer.add_child(litter_renderer)
	_plant_renderer = PlantRenderer.new()
	_plant_renderer.driver = _driver
	_plant_renderer.scene_sim = surface
	_plant_renderer.tile_render_size = _tile_size
	layer.add_child(_plant_renderer.ground)
	_snippet_renderer = SnippetRenderer.new()
	_snippet_renderer.driver = _driver
	_snippet_renderer.scene_sim = surface
	_snippet_renderer.tile_render_size = _tile_size
	layer.add_child(_snippet_renderer)
	_add_waste(layer, surface)
	if _driver.rivals() != null:
		_add_waste(layer, _driver.rivals().world.surface, _driver.rivals().world)
	_add_finds(layer, surface)
	_fall_renderer = FallRenderer.new()
	_fall_renderer.driver = _driver
	_fall_renderer.scene_sim = surface
	_fall_renderer.tile_render_size = _tile_size
	_add_brood(layer, surface).fall_renderer = _fall_renderer
	_worm_smell_renderer.worm_renderer = _add_worm(layer, surface)
	if their_worm_smell != null:
		# There is only one worm on this land, and it may be with the others now.
		_their_worm_renderer = _add_worm(layer, _driver.rivals().world.surface, _driver.rivals().world)
		their_worm_smell.worm_renderer = _their_worm_renderer
		_worm_renderers[surface.id] = _worm_smell_renderer.worm_renderer
	layer.add_child(_stem_over_worm)
	_ant_renderers[surface.id] = _add_ants(layer, surface)
	_ant_renderers[surface.id].shows = AntRenderer.Shows.ON_GROUND
	layer.add_child(_plant_renderer)
	layer.add_child(_plant_renderer.slit)
	var bird_renderer := BirdRenderer.new()
	bird_renderer.driver = _driver
	bird_renderer.tile_render_size = _tile_size
	bird_renderer.shadow_colour = Color(shadow_colour, 1.0)
	bird_renderer.alarm_colour = alarm_colour
	layer.add_child(bird_renderer)
	# Those that are up on a plant, before the leaves behind them and behind those before them.
	_climber_renderer = _add_ants(layer, surface)
	_climber_renderer.shows = AntRenderer.Shows.UP
	layer.add_child(_plant_renderer.front)
	layer.add_child(_snippet_renderer.air)
	layer.add_child(_fall_renderer)
	_rain_above = _add_rain(layer, true)
	_mist_renderer = MistRenderer.new()
	_mist_renderer.driver = _driver
	_mist_renderer.tile_render_size = _tile_size
	_mist_renderer.colour = mist_colour
	layer.add_child(_mist_renderer)
	_night_renderer = NightRenderer.new()
	_night_renderer.driver = _driver
	_night_renderer.tile_render_size = _tile_size
	_night_renderer.colour = night_colour
	_night_renderer.scents = [_scent_overlays[-1], _alarm_overlays[-1], _worm_scent_overlays[-1], _glow_renderer, _food_smell_renderer, _buried_smell_renderer]
	_night_renderer.scents.append_array(_worm_smells)
	if _border_renderer != null:
		_night_renderer.scents.append(_border_renderer)
	layer.add_child(_night_renderer)
	for shown: CanvasItem in layer.get_children():
		shown.draw.connect(_clip_again.bind(shown))


func _add_rain(layer: Node2D, are_drops: bool) -> RainRenderer:
	var renderer := RainRenderer.new()
	renderer.driver = _driver
	renderer.scene_sim = _driver.land.surface
	renderer.tile_render_size = _tile_size
	renderer.are_drops = are_drops
	renderer.water_colour = water_colour
	renderer.light_colour = water_light_colour
	layer.add_child(renderer)
	return renderer


func _add_resin(layer: Node2D, scene_sim: SceneSim) -> ResinRenderer:
	var renderer := ResinRenderer.new()
	renderer.scene_sim = scene_sim
	renderer.tile_render_size = _tile_size
	layer.add_child(renderer)
	return renderer


func _add_pebbles(layer: Node2D, surface: SurfaceSim) -> PebbleRenderer:
	var renderer := PebbleRenderer.new()
	renderer.scene_sim = surface
	renderer.tile_render_size = _tile_size
	layer.add_child(renderer)
	return renderer


func _add_roofs(layer: Node2D, surface: SurfaceSim) -> RoofRenderer:
	var renderer := RoofRenderer.new()
	renderer.driver = _driver
	renderer.scene_sim = surface
	renderer.tile_render_size = _tile_size
	layer.add_child(renderer)
	return renderer


func _add_layer(scene_sim: SceneSim) -> Node2D:
	var layer := Node2D.new()
	_layers[scene_sim.id] = layer
	add_child(layer)
	return layer


func _add_scent(layer: Node2D, scene_sim: SceneSim) -> ScentOverlay:
	var overlay := ScentOverlay.new()
	overlay.driver = _driver
	overlay.field = scene_sim.forage_scent
	overlay.tile_render_size = _tile_size
	overlay.set_look({"wisp_colour": scent_wisp_colour, "weak_colour": scent_weak_colour, "strong_colour": scent_strong_colour})
	layer.add_child(overlay)
	_scent_overlays.append(overlay)
	return overlay


# The trails of the other colony. One sees them only while scent is shown plainly.
func _add_rival_scent(layer: Node2D) -> void:
	_rival_scent = _add_scent(layer, _driver.rivals().world.surface)
	_scent_overlays.erase(_rival_scent)
	var plain := Color(rival_colour, 1.0)
	_rival_scent.set_look({"wisp_colour": plain, "weak_colour": plain.lightened(0.35), "strong_colour": plain})


func _add_alarm(layer: Node2D, scene_sim: SceneSim) -> ScentOverlay:
	var overlay := ScentOverlay.new()
	overlay.driver = _driver
	overlay.field = scene_sim.alarm_scent
	overlay.tile_render_size = _tile_size
	overlay.set_look({"wisp_colour": alarm_colour, "weak_colour": alarm_weak_colour, "strong_colour": alarm_colour, "half_shown": 0.9})
	layer.add_child(overlay)
	_alarm_overlays.append(overlay)
	return overlay


# The scent that the worm leaves where it has been.
func _add_worm_scent(layer: Node2D, scene_sim: SceneSim) -> ScentOverlay:
	var overlay := ScentOverlay.new()
	overlay.driver = _driver
	overlay.field = scene_sim.worm_scent
	overlay.tile_render_size = _tile_size
	overlay.set_look({"wisp_colour": worm_scent_colour, "weak_colour": worm_scent_weak_colour, "strong_colour": worm_scent_colour, "half_shown": 1.8})
	layer.add_child(overlay)
	_worm_scent_overlays.append(overlay)
	return overlay


func _add_worm_smell(layer: Node2D, surface: SurfaceSim) -> WormSmellRenderer:
	var renderer := WormSmellRenderer.new()
	renderer.scene_sim = surface
	renderer.tile_render_size = _tile_size
	renderer.set_look({"smell_colour": worm_scent_colour})
	layer.add_child(renderer)
	_worm_smells.append(renderer)
	return renderer


func _add_worm(layer: Node2D, scene_sim: SceneSim, world: World = null) -> WormRenderer:
	var renderer := WormRenderer.new()
	renderer.driver = _driver
	renderer.world = world if world != null else _driver.land
	renderer.scene_sim = scene_sim
	renderer.tile_render_size = _tile_size
	renderer.colour = worm_colour
	renderer.edge_colour = worm_edge_colour
	renderer.belly_colour = worm_light_colour
	renderer.bite_colour = worm_bite_colour
	renderer.hole_colour = hole_colour
	renderer.soil_colour = heap_colour
	renderer.shadow_colour = shadow_colour
	renderer.ant_colour = ant_colour
	renderer.ant_length = ant_length_tiles
	layer.add_child(renderer)
	_worm_renderers[scene_sim.id] = renderer
	return renderer


func _add_finds(layer: Node2D, scene_sim: SceneSim) -> void:
	var renderer := FindsRenderer.new()
	renderer.driver = _driver
	renderer.scene_sim = scene_sim
	renderer.tile_render_size = _tile_size
	renderer.sap_colour = crop_colour
	layer.add_child(renderer)


func _add_waste(layer: Node2D, scene_sim: SceneSim, world: World = null) -> void:
	var renderer := WasteRenderer.new()
	renderer.scene_sim = scene_sim
	renderer.world = world if world != null else _driver.land
	renderer.tile_render_size = _tile_size
	layer.add_child(renderer)


func _add_brood(layer: Node2D, scene_sim: SceneSim, world: World = null) -> BroodRenderer:
	var renderer := BroodRenderer.new()
	renderer.driver = _driver
	renderer.world = world if world != null else _driver.land
	renderer.scene_sim = scene_sim
	renderer.tile_render_size = _tile_size
	renderer.meat_colour = meat_colour
	renderer.drop_colour = drop_colour
	renderer.soil_colour = soil_colour
	layer.add_child(renderer)
	_brood_renderers[scene_sim.id] = renderer
	return renderer


func _add_ants(layer: Node2D, scene_sim: SceneSim) -> AntRenderer:
	var renderer := AntRenderer.new()
	renderer.driver = _driver
	renderer.scene_sim = scene_sim
	renderer.tile_render_size = _tile_size
	renderer.body_length = ant_length_tiles
	renderer.colour = ant_colour
	renderer.meat_colour = meat_colour
	renderer.crop_colour = crop_colour
	renderer.fat_colour = fat_colour
	renderer.drop_colour = drop_colour
	renderer.spoil_colour = spoil_load_colour
	renderer.clay_colour = clay_load_colour
	renderer.stick_colour = stick_colour
	renderer.leaf_colour = fallen_leaf_colour
	renderer.frosty_colour = frosty_colour
	renderer.mark_colour = possessed_colour
	renderer.alarm_colour = alarm_colour
	renderer.young_colour = young_colour
	renderer.wing_colour = wing_colour
	renderer.shadow_colour = shadow_colour
	renderer.kin_colour = kin_colour
	renderer.queen_colour = queen_colour
	renderer.stripe_colour = queen_stripe_colour
	renderer.stranger_colour = stranger_colour
	renderer.cutter_colour = cutter_colour
	if _driver.rivals() != null and scene_sim == _driver.land.surface:
		renderer.others = _driver.rivals().world.surface
	renderer.haze_colour = rival_colour
	renderer.loose_earth_colour = heap_colour
	renderer.rakes_per_second = rakes_per_second
	layer.add_child(renderer)
	return renderer


# Puts one of the two scenes on screen.
func _show_scene(scene_id: SceneSim.SceneId) -> void:
	_stop_tipping()
	if scene_id == SceneSim.SceneId.NEST:
		# A picture of the whole nest is always one of the player's own.
		_show_nest_of(_told_of if _told_of != null else _driver.home if _is_portrait or _is_watching else _driver.world)
	_shown_scene = scene_id
	_show_only(scene_id)
	_camera.has_sky = scene_id == SceneSim.SceneId.NEST
	_camera.map_size = _map_size()
	_fit_view()
	# If there is no ant to go to, the middle will do.
	_camera.position = _map_size() / 2.0
	if _is_portrait:
		var extent := _nest_extent()
		_camera.position = Vector2(extent.get_center().x * _tile_size, extent.position.y * _tile_size + _camera.view_size().y / 2.0)
	_camera.jump()


func _show_only(scene_id: SceneSim.SceneId) -> void:
	for id in _layers:
		_layers[id].visible = id == scene_id
		# A layer that nobody sees need not work out what it looks like.
		_layers[id].process_mode = Node.PROCESS_MODE_INHERIT if id == scene_id else Node.PROCESS_MODE_DISABLED


# The size of the scene on screen, in pixels at 1x zoom.
func _map_size() -> Vector2:
	return _terrain_renderer.pixel_size() if _shown_scene == SceneSim.SceneId.NEST else _ground_renderer.pixel_size()


# Takes the values that game/ uses itself and that can change while it runs.
func _use_tuning(tuning: Dictionary) -> void:
	_tuning = tuning
	var input_tuning: Dictionary = tuning.get("input", {})
	_thumb_input.full_speed_drag = float(input_tuning["full_speed_drag"])
	_thumb_input.drag_deadzone = float(input_tuning["drag_deadzone"])
	_thumb_input.dig_aim_step_deg = float(input_tuning["dig_aim_step_deg"])
	_thumb_input.stroke_length = float(input_tuning["stroke_length"])
	_thumb_input.stroke_angle = deg_to_rad(float(input_tuning["stroke_angle_deg"]))
	var presentation: Dictionary = tuning.get("presentation", {})
	_camera.smoothing = float(presentation["camera_smoothing"])
	_follow_zoom = float(presentation["default_zoom"])
	for overlay in _scent_overlays:
		overlay.wisp_opacity = float(presentation["scent_wisp_opacity"])
		overlay.plain_opacity = float(presentation["scent_heatmap_opacity"])
	if _rival_scent != null:
		_rival_scent.wisp_opacity = 0.0
		_rival_scent.plain_opacity = float(presentation["scent_heatmap_opacity"])
	for overlay in _alarm_overlays:
		overlay.wisp_opacity = float(presentation["alarm_wisp_opacity"])
		overlay.plain_opacity = float(presentation["scent_heatmap_opacity"])
	for overlay in _worm_scent_overlays:
		overlay.wisp_opacity = float(presentation["worm_scent_opacity"])
		overlay.plain_opacity = float(presentation["scent_heatmap_opacity"])
	for smell in _worm_smells:
		smell.opacity = float(presentation["worm_scent_opacity"])
	_glow_renderer.brightness = float(presentation["entrance_glow_scale"])
	_food_smell_renderer.opacity = float(presentation["food_smell_opacity"])
	_buried_smell_renderer.opacity = _food_smell_renderer.opacity
	_wind_renderer.opacity = float(presentation["wind_opacity"])
	_night_renderer.opacity = float(presentation["night_opacity"])
	_buzz.strength = float(presentation["buzz"])
	_rest_speed = maxi(roundi(float(presentation["rest_speed"])), 1)
	for renderer: AntRenderer in _ant_renderers.values() + [_climber_renderer]:
		renderer.smelled_from = float(tuning.get("rivals", {}).get("smelled_from", 0.0))


# Puts a whole new tuning in force while the game runs. Returns whether it is:
# if the World refuses it, nothing changes on this side either.
func _change_tuning(tuning: Dictionary) -> bool:
	if not _driver.retune(tuning):
		return false
	_use_tuning(tuning)
	_fit_view()
	return true


# Shows what the sim reported since the last frame: ground that has been dug, filled in or
# cleared of spoil, what the queen does, and that the player goes on as another ant.
func _show_events(events: Array[SimEvent]) -> void:
	for event in events:
		_buzz.feel(event)
		if event.type == SimEvent.Type.TILE_DUG or event.type == SimEvent.Type.SPOIL_TAKEN \
				or event.type == SimEvent.Type.DIRT_PUT_DOWN:
			_terrain_renderer.rebuild_around(event.position, _driver.world.dig_bite_radius())
		elif event.type == SimEvent.Type.WORM_BROKE_GROUND:
			_ground_renderer.show_burst(event.position)
			_terrain_renderer.earth_has_moved()
		elif event.type == SimEvent.Type.WORM_DUG:
			_terrain_renderer.rebuild_around(event.position, Worm.RADIUS.y + Raids.WIDER)
		elif event.type == SimEvent.Type.GROUND_BROKEN:
			_ground_renderer.show_burst(event.position)
			_ground_renderer.earth_has_moved()
			_terrain_renderer.earth_has_moved()
		elif event.type == SimEvent.Type.SPOIL_DROPPED:
			var is_yours := event.subject_id == _driver.world.possessed_id
			_ground_renderer.show_drop(_jaws_of(event), YOUR_LOAD_SPREADS if is_yours else LOAD_SPREADS)
			_terrain_renderer.earth_has_moved()
		elif event.type == SimEvent.Type.EARTH_WASHED:
			_ground_renderer.earth_has_moved()
			_terrain_renderer.earth_has_moved()
		elif event.type == SimEvent.Type.SNOW_DUG:
			var digger := _driver.world.find_ant(event.subject_id)
			_snow_renderer.show_stroke(event.position, digger.bearing if digger != null else 0.0)
		elif event.type == SimEvent.Type.TILE_COLLAPSED:
			_terrain_renderer.rebuild_around(event.position, _driver.world.plug_reach())
		elif event.type == SimEvent.Type.EARTH_LAID:
			_terrain_renderer.rebuild_around(event.position, LAYER_REACHES)
		elif event.type == SimEvent.Type.QUEEN_FED:
			_queen_renderer.take_crumb(event.position)
		elif event.type == SimEvent.Type.FOOD_DEPOSITED or event.type == SimEvent.Type.FOOD_TAKEN:
			var bearer := _driver.world.find_ant(event.subject_id)
			var kind := 0
			if bearer != null:
				kind = bearer.load_kind if event.type == SimEvent.Type.FOOD_DEPOSITED or bearer.carried == Ant.Carried.FOOD else maxi(bearer.meal_kind, 0) as Crumb.Kind
			_colony_renderer.show_crumb(_jaws_of(event), event.type == SimEvent.Type.FOOD_TAKEN, kind)
		elif event.type == SimEvent.Type.MEAT_STORED or event.type == SimEvent.Type.MEAT_TAKEN:
			_colony_renderer.show_piece(_jaws_of(event), event.type == SimEvent.Type.MEAT_TAKEN)
		elif event.type == SimEvent.Type.SEED_FELL:
			_fall_renderer.show_fall(event.position, event.subject_id / 100.0)
		elif event.type == SimEvent.Type.STEM_GNAWED:
			var biter := _driver.world.find_ant(event.subject_id)
			if biter != null:
				_plant_renderer.tremble(biter.plant_id)
		elif event.type == SimEvent.Type.APHID_TAPPED:
			var tapper := _driver.world.find_ant(event.subject_id)
			if tapper != null:
				_plant_renderer.tap(tapper)
		elif event.type == SimEvent.Type.SNIPPET_FELL:
			_snippet_renderer.show_fall(event.position, event.subject_id / 100.0)
		elif event.type == SimEvent.Type.CRUMB_DROPPED:
			_brood_renderers[event.scene_id].show_drop(_jaws_of(event))
		elif event.type == SimEvent.Type.LARVA_FED:
			_show_larva_fed(event)
		elif event.type == SimEvent.Type.LARVA_ROYAL:
			_brood_renderers[event.scene_id].show_royal(event.position)
		elif event.type == SimEvent.Type.ANT_DIED:
			_worm_renderers[event.scene_id].show_death(event.position)
		elif event.type == SimEvent.Type.POSSESSED_ANT_DIED and not _is_watching:
			# The next one is somewhere else, so the view does not glide there.
			_stop_tipping()
			_fade.color.a = 1.0
			_camera.jump()


# The nurse is whoever stands there.
func _show_larva_fed(event: SimEvent) -> void:
	var nurse := SpatialIndex.nearest_of(_driver.world.scenes[event.scene_id].ants, event.position, Nursing.FEEDS_WITHIN + 0.5,
		func(ant: Ant) -> bool: return ant.busy_left > 0.0 or ant.is_steered)
	# A queen who raises her first brood gives something from her own body, which looks the same.
	if nurse == null and _driver.world.founder() != null:
		_queen_renderer.feed()
		_brood_renderers[event.scene_id].show_meal(event.subject_id, _driver.world.nest.queen.mouth(), true, false, Crumb.Kind.GRASS_SEED)
		return
	var is_from_crop := nurse != null and nurse.is_giving and nurse.share_left > 0.0
	# If it has just had meat it has enough of that.
	var has_meat := not is_from_crop and _driver.world.foods().is_on and _driver.world.colony.larvae.any(func(larva: Colony.Larva) -> bool:
		return larva.id == event.subject_id and not _driver.world.colony.lacks_meat(larva, 0.9))
	_brood_renderers[event.scene_id].show_meal(event.subject_id, _jaws(nurse) if nurse != null else event.position, is_from_crop, has_meat,
		nurse.load_kind if nurse != null else Crumb.Kind.GRASS_SEED)


# Where the ant that an event is about has its jaws, as it is drawn, in tiles.
func _jaws_of(event: SimEvent) -> Vector2:
	var ant := _driver.world.find_ant(event.subject_id)
	return _jaws(ant) if ant != null else event.position


func _jaws(ant: Ant) -> Vector2:
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		return ant.position + Vector2.from_angle(ant.bearing) * JAWS_AHEAD * ant_length_tiles
	return ant.position + (ant.along() * JAWS_AHEAD + ant.normal * JAWS_HIGH) * ant_length_tiles


# Shows the soil coming loose under each ant that dug on this tick, so a dig can
# be seen to have started, and where its hole will be, before the hole opens.
func _show_digging() -> void:
	for ant in _nest_of.nest.ants + _nest_of.nest.visitors:
		if ant.digging:
			_terrain_renderer.rebuild_around(ant.bite_centre, _driver.world.dig_bite_radius())


func _fit_view() -> void:
	if not is_instance_valid(_camera):
		return  # Nothing is shown, because the World could not be built.
	_camera.zoom = _zoom()
	_cover_view()  # The zoom decides how much there is to cover.
	if is_instance_valid(_scent_button):
		# The buttons in the top right corner, away from where a thumb rests, and the
		# numbers in the middle at the top.
		var area := TouchControl.safe_area(get_viewport())
		_scent_button.position = Vector2(area.end.x - SCREEN_MARGIN - ScentButton.SIZE.x, SCREEN_MARGIN)
		_pause_button.position = _scent_button.position - Vector2(PauseButton.SIZE.x + BUTTON_GAP, 0.0)
		_again_button.position = _pause_button.position - Vector2(AgainButton.SMALL.x + BUTTON_GAP, 0.0)
		_colony_numbers.position = Vector2(area.get_center().x - _colony_numbers.size.x / 2.0,
			SCREEN_MARGIN + (ScentButton.SIZE.y - _colony_numbers.size.y) / 2.0)
		_place_thumb_buttons()
	if _book_button != null:
		var further := 2.0 if _again_button.visible and not _again_button.is_large else 1.0
		_book_button.position = _pause_button.position - Vector2((BookButton.SIZE.x + BUTTON_GAP) * further, 0.0)


# How close the view is: to the player's ant as tuning.json has it, closer while that cuts a leaf (Leaning) and further away while it flies, or so far away that
# all of the scene is on screen, whatever the screen's shape.
func _zoom() -> Vector2:
	if _is_portrait:
		var extent := _nest_extent().size * _tile_size
		var room := get_viewport_rect().size
		return Vector2.ONE * minf(room.x / extent.x, room.y * PORTRAIT_HEIGHT / extent.y)
	if not _is_watching:
		var leaning := _tipping as Leaning
		return Vector2.ONE * _follow_zoom * (lerpf(1.0, Leaning.CLOSER, leaning.nearness_to_leaf()) if leaning != null else 1.0) \
			* lerpf(1.0, FROM_THE_AIR, smoothstep(0.0, 1.0, _altitude / Swarming.HIGH))
	var all := _map_size()
	if _shown_scene == SceneSim.SceneId.NEST:
		all.y += SKY_OVER_NEST * _tile_size
	var screen := get_viewport_rect().size
	return Vector2.ONE * minf(screen.x / all.x, screen.y / all.y)


# Paints the map and one whole view beyond it on every side. That is further
# than the camera ever goes, so sky, soil or ground always fills the screen without
# following the camera about. A map's top left is at the origin; ants are
# drawn in the same tile-to-pixel space as the terrain, so they share it.
func _cover_view() -> void:
	var view := _camera.view_size()
	var cover := Rect2(-view, _map_size() + view * 2.0)
	if _tipping != null:
		# Both are to be seen.
		_terrain_renderer.cover_rect = Rect2(-view, _terrain_renderer.pixel_size() + view * 2.0)
		_ground_renderer.cover_rect = Rect2(-view, _ground_renderer.pixel_size() + view * 2.0)
		_terrain_renderer.queue_redraw()
		_ground_renderer.queue_redraw()
	elif _shown_scene == SceneSim.SceneId.NEST:
		_terrain_renderer.cover_rect = cover
		_terrain_renderer.queue_redraw()
	else:
		_ground_renderer.cover_rect = cover
		_ground_renderer.queue_redraw()


func _load_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("NestView: %s did not parse to a JSON object." % path)
		return {}
	return parsed
