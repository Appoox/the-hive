# game/nest_view/nest_view.gd
# The nest scene's root. Loads the map and tuning, builds the sim World through
# a WorldDriver that also ticks it (DESIGN.md §3.1), and shows the World's nest
# Terrain through a TerrainRenderer created in code (scenes are mounting
# points, CLAUDE.md Godot file rule 1).
#
# For the debug tools it can show another World in the same nest: one with a whole
# colony living in it by itself (DESIGN.md §12, tools/colony_overlay.gd).
#
# The main scene since §15 item 11. main.tscn, the deploy sanity check, stays in
# the repo unused, so Project Settings > Application > Run > Main Scene can be
# pointed back at it.
extends Node2D

const MAP_PATH := "res://data/maps/handmade_colony.json"
const TUNING_PATH := "res://data/tuning.json"
# How much sky is shown over a colony's nest, in tiles: enough for the entrance's
# mound.
const SKY_OVER_COLONY := 1.5

# Placeholder colours (DESIGN.md §11.3: coloured shapes, no final art), for the
# cross-section look. Exported so they can be changed in the Inspector on this
# scene's root node. Air is lighter than soil because ants are near-black.
@export var sky_colour := Color(0.725, 0.78, 0.76)
@export var soil_colour := Color(0.42, 0.27, 0.157)
@export var soil_deep_colour := Color(0.149, 0.094, 0.055)
@export var open_colour := Color(0.72, 0.57, 0.37)
@export var open_deep_colour := Color(0.416, 0.298, 0.188)
@export var rim_colour := Color(0.12, 0.078, 0.043)
@export var rock_colour := Color(0.365, 0.337, 0.314)
@export var rock_edge_colour := Color(0.231, 0.212, 0.192)
@export var spoil_colour := Color(0.54, 0.415, 0.275)
# How far the packed-earth band reaches into the soil, and how strong the soil
# texture is. Look, not feel.
@export_range(0.0, 0.5) var rim_width := 0.2
@export_range(0.0, 1.0) var grain_strength := 0.18
@export_range(0.0, 1.0) var clump_strength := 0.22
# The ant (DESIGN.md §11.3: a near-black silhouette). Its length in tiles:
# 0.75 is the 12 px ant on a 16 px tile that §2.4 and §11.3 describe.
@export_range(0.1, 3.0) var ant_length_tiles := 0.75
@export var ant_colour := Color(0.07, 0.05, 0.04)
# What a colony has in its nest besides ants.
@export var crumb_colour := Color(0.93, 0.78, 0.38)
@export var larva_colour := Color(0.95, 0.91, 0.8)
# The two-frame leg flicker and the body bob (DESIGN.md §11.3). The legs
# switch frame every leg_flicker_stride tiles crawled (0 turns both off). The
# body rises by up to bob_height tiles between switches, in proportion to
# speed, and reaches the full height at bob_full_speed tiles per second. That
# is set by hand to crawl_speed's starting value, because game/ may not read
# the "movement" section of tuning.json.
@export_range(0.0, 2.0) var leg_flicker_stride := 0.3
@export_range(0.0, 0.5) var bob_height := 0.04
@export_range(0.1, 20.0) var bob_full_speed := 5.2
# A digging ant works on the spot: its legs and body move as if it were crawling
# at this many tiles per second. 0 keeps it still.
@export_range(0.0, 20.0) var dig_work_speed := 2.0
# The debug tools (DESIGN.md §12): on by default until ship. Off, the game runs
# on tuning.json alone.
@export var debug_tools := true

var terrain: Terrain
# Whether a whole colony is shown instead of the game's one ant.
var _shows_colony := false
# How close the game's view is to its one ant, from tuning.json.
var _follow_zoom := 1.0
var _driver: WorldDriver
var _terrain_renderer: TerrainRenderer
var _ant_renderer: AntRenderer
var _thumb_input: ThumbInput
var _camera: CameraController


func _ready() -> void:
	# With the "expand" stretch aspect the visible width changes with the
	# screen (wider on the phone than on desktop), so re-fit on every resize.
	get_viewport().size_changed.connect(_fit_view)
	_start()


# Switches between the game's one ant and a whole colony. Each starts afresh.
func _switch_world() -> void:
	_shows_colony = not _shows_colony
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_start()


# Builds everything there is to see, and starts its World.
func _start() -> void:
	var tuning := _load_json(TUNING_PATH)
	var map := _load_json(MAP_PATH)

	# sim/ reads no files, so this side parses them. The sim's sections
	# ("sim", "terrain", "movement") are passed through to the World unread;
	# "presentation" and "input" are the only sections game/ uses itself.
	_driver = WorldDriver.new()
	add_child(_driver)
	if not _driver.start(map, tuning, _shows_colony):
		return  # The World has already reported why.
	terrain = _driver.scene(SceneSim.SceneId.NEST).terrain
	var presentation: Dictionary = tuning.get("presentation", {})

	_terrain_renderer = TerrainRenderer.new()
	_terrain_renderer.terrain = terrain
	_terrain_renderer.tile_render_size = float(presentation["tile_render_size"])
	_terrain_renderer.set_look({
		"sky_colour": sky_colour,
		"soil_colour": soil_colour,
		"soil_deep_colour": soil_deep_colour,
		"open_colour": open_colour,
		"open_deep_colour": open_deep_colour,
		"rim_colour": rim_colour,
		"rock_colour": rock_colour,
		"rock_edge_colour": rock_edge_colour,
		"spoil_colour": spoil_colour,
		"rim_width": rim_width,
		"grain_strength": grain_strength,
		"clump_strength": clump_strength,
	})
	# The map file's entrance_x only places the mound; the sim ignores it.
	_terrain_renderer.set_entrance_x(float(map.get("entrance_x", -1000.0)))
	add_child(_terrain_renderer)
	_terrain_renderer.rebuild()
	_driver.events_drained.connect(_show_events)
	_driver.ticked.connect(_show_digging)

	if _shows_colony:
		var colony_renderer := ColonyRenderer.new()
		colony_renderer.world = _driver.world
		colony_renderer.scene_sim = _driver.scene(SceneSim.SceneId.NEST)
		colony_renderer.tile_render_size = _terrain_renderer.tile_render_size
		colony_renderer.crumb_colour = crumb_colour
		colony_renderer.larva_colour = larva_colour
		add_child(colony_renderer)

	_ant_renderer = AntRenderer.new()
	_ant_renderer.driver = _driver
	_ant_renderer.scene_sim = _driver.scene(SceneSim.SceneId.NEST)
	_ant_renderer.tile_render_size = _terrain_renderer.tile_render_size
	_ant_renderer.body_length = ant_length_tiles
	_ant_renderer.colour = ant_colour
	_ant_renderer.crumb_colour = crumb_colour
	_ant_renderer.leg_flicker_stride = leg_flicker_stride
	_ant_renderer.bob_height = bob_height
	_ant_renderer.bob_full_speed = bob_full_speed
	_ant_renderer.dig_work_speed = dig_work_speed
	# Added after the terrain, so ants are drawn over it, and over food and brood.
	add_child(_ant_renderer)

	_thumb_input = ThumbInput.new()
	_thumb_input.driver = _driver
	_camera = CameraController.new()
	_camera.driver = _driver
	_camera.ant_id = _driver.world.possessed_id
	_camera.tile_render_size = _terrain_renderer.tile_render_size
	_camera.map_size = _terrain_renderer.pixel_size()
	# Before they enter the tree: where the camera starts depends on its zoom.
	_use_tuning(tuning)
	_camera.zoom = _zoom()
	add_child(_thumb_input)
	add_child(_camera)
	_cover_view()

	# Last, because it may change the tuning as soon as it is there: it
	# remembers what its sliders were set to before.
	if debug_tools:
		var overlay := TuningOverlay.new()
		overlay.file_tuning = tuning
		overlay.sliders = TuningOverlay.COLONY_SLIDERS if _shows_colony else TuningOverlay.GAME_SLIDERS
		overlay.apply = _change_tuning
		add_child(overlay)
		var colony_overlay := ColonyOverlay.new()
		colony_overlay.driver = _driver
		# Deferred, because the button that was tapped is one of the things to go.
		colony_overlay.switched.connect(_switch_world, CONNECT_DEFERRED)
		add_child(colony_overlay)


# Takes the values that game/ uses itself and that can change while it runs.
func _use_tuning(tuning: Dictionary) -> void:
	var input_tuning: Dictionary = tuning.get("input", {})
	_thumb_input.full_speed_drag = float(input_tuning["full_speed_drag"])
	_thumb_input.drag_deadzone = float(input_tuning["drag_deadzone"])
	_thumb_input.dig_hold_time = float(input_tuning["dig_hold_time"])
	_thumb_input.dig_aim_distance = float(input_tuning["dig_aim_distance"])
	_thumb_input.dig_aim_step_deg = float(input_tuning["dig_aim_step_deg"])
	var presentation: Dictionary = tuning.get("presentation", {})
	_camera.smoothing = float(presentation["camera_smoothing"])
	_follow_zoom = float(presentation["default_zoom"])


# Puts a whole new tuning in force while the game runs. Returns whether it is:
# if the World refuses it, nothing changes on this side either.
func _change_tuning(tuning: Dictionary) -> bool:
	if not _driver.retune(tuning):
		return false
	_use_tuning(tuning)
	_fit_view()
	return true


# Shows what the sim reported since the last frame. Dug ground is the only
# thing reported so far (v0.1).
func _show_events(events: Array[SimEvent]) -> void:
	for event in events:
		if event.type == SimEvent.Type.TILE_DUG and event.scene_id == SceneSim.SceneId.NEST:
			_terrain_renderer.rebuild_around(event.position, _driver.world.dig_bite_radius())


# Shows the soil coming loose under each ant that dug on this tick, so a dig can
# be seen to have started, and where its hole will be, before the hole opens.
func _show_digging() -> void:
	for ant in _driver.scene(SceneSim.SceneId.NEST).ants:
		if ant.digging:
			_terrain_renderer.rebuild_around(ant.bite_centre, _driver.world.dig_bite_radius())


func _fit_view() -> void:
	if not is_instance_valid(_camera):
		return  # Nothing is shown, because the World could not be built.
	_camera.zoom = _zoom()
	_cover_view()  # The zoom decides how much there is to cover.


# How close the view is: to the one ant as tuning.json has it, and so far from a
# colony that all of its nest is on screen, whatever the screen's shape.
func _zoom() -> Vector2:
	if not _shows_colony:
		return Vector2.ONE * _follow_zoom
	var nest := _terrain_renderer.pixel_size() + Vector2(0.0, SKY_OVER_COLONY * _terrain_renderer.tile_render_size)
	var screen := get_viewport_rect().size
	return Vector2.ONE * minf(screen.x / nest.x, screen.y / nest.y)


# Paints the map and one whole view beyond it on every side. That is further
# than the camera ever goes, so sky or soil always fills the screen without
# following the camera about. The map's top left is at the origin; ants are
# drawn in the same tile-to-pixel space as the terrain, so they share it.
func _cover_view() -> void:
	var view := _camera.view_size()
	_terrain_renderer.cover_rect = Rect2(-view, _terrain_renderer.pixel_size() + view * 2.0)
	_terrain_renderer.queue_redraw()


func _load_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("NestView: %s did not parse to a JSON object." % path)
		return {}
	return parsed
