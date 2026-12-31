# game/surface_view/rain_renderer.gd
# Rain on the surface (DESIGN.md §10.5), with rain.gdshader. There are two of these: one on the ground, for the
# rings that drops make and for the water that runs into entrances, and one over everything, for the drops and
# the shade of the clouds.
class_name RainRenderer
extends Node2D

const RAIN_SHADER := preload("res://game/surface_view/rain.gdshader")
# How water runs in where there is no wall: from so far out from the edge of the hole, in tiles, with so many
# corners, how far it winds, how wide it is where nothing keeps it out, and how fast it goes, in tiles a second.
const RUNS_FROM := 2.0
const RUN_CORNERS := 7
const WINDS := 0.2
const RUN_WIDTH := 0.17
const RUN_SPEED := 2.2
# Less than this of an opening is not worth a rill.
const LEAST_OPENING := 0.12

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SurfaceSim
var tile_render_size: float = 0.0
# Whether this is the one that is over everything.
var are_drops := false
var water_colour := Color.WHITE
var light_colour := Color.WHITE

# How the view leans over now, or null. Set by the view.
var leaning: Leaning

var _rain := ShaderMaterial.new()
var _seconds := 0.0
var _rills := Node2D.new()


func _ready() -> void:
	_rain.shader = RAIN_SHADER
	_rain.set_shader_parameter("are_drops", are_drops)
	material = _rain
	if not are_drops:
		_rills.draw.connect(_draw_rills)
		add_child(_rills)


func _process(delta: float) -> void:
	var weather := driver.world.weather()
	visible = weather.rain > 0.0 or (are_drops and weather.clouds() > 0.0) or (not are_drops and weather.pours() > 0.0)
	if not visible or driver.speed == 0:
		return
	_seconds += delta
	_rain.set_shader_parameter("rain", weather.rain)
	_rain.set_shader_parameter("clouds", weather.clouds())
	_rain.set_shader_parameter("seconds", _seconds)
	_rain.set_shader_parameter("snows", weather.snows)
	_rain.set_shader_parameter("leaned", leaning.leaned() if leaning != null else 0.0)
	_rain.set_shader_parameter("flatness", leaning.squash(SceneSim.SceneId.SURFACE) if leaning != null else 1.0)
	queue_redraw()
	_rills.queue_redraw()


# All of the screen, and a little more.
func _draw() -> void:
	var view := (get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()).grow(tile_render_size)
	var corners := PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)])
	var places := PackedVector2Array()
	for corner in corners:
		places.append(corner / tile_render_size)
	draw_polygon(corners, PackedColorArray([Color.WHITE]), places)


# Where there is a gap in the wall around a hole water runs in through that, so that one sees where earth is
# missing.
func _draw_rills() -> void:
	var weather := driver.world.weather()
	var pours := weather.pours()
	if pours <= 0.0:
		return
	# Each nest of the colony knows how open its own holes are.
	for one in driver.kin.all_here() if driver.kin.here == 0 else [driver.land] as Array[World]:
		_draw_rills_into(one.surface.entrances, one.weather(), pours)


func _draw_rills_into(entrances: Array[Entrance], weather: Weather, pours: float) -> void:
	for entrance in entrances:
		if entrance.is_fallen_in:
			continue
		for i in range(Weather.DIRECTIONS):
			var index := entrance.id * Weather.DIRECTIONS + i
			var opening: float = weather.openings[index] if index < weather.openings.size() else 0.0
			if opening < LEAST_OPENING:
				continue
			var way := Vector2.from_angle(TAU * i / Weather.DIRECTIONS)
			var corners := PackedVector2Array()
			for k in range(RUN_CORNERS):
				var share := k / float(RUN_CORNERS - 1)
				var out := lerpf(entrance.radius + RUNS_FROM * (0.7 + 0.3 * sin(i * 2.6 + entrance.id)), entrance.radius * 0.6, share)
				var aside := sin(share * 5.0 + i * 1.9) * WINDS * (1.0 - share)
				corners.append(entrance.place + way * out + way.orthogonal() * aside)
			Rill.draw(_rills, corners, tile_render_size, RUN_WIDTH * (0.5 + 0.5 * opening), water_colour, light_colour, minf(pours * 1.5, 1.0) * opening, _seconds, RUN_SPEED, 1.4)
