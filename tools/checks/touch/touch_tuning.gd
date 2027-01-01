# Works the tuning overlay with touch and mouse events, sent as
# the OS would, while the game runs.
extends SceneTree
var _file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
var _crawl: float = _file["movement"]["crawl_speed"]
var _turn: float = _file["movement"]["turn_rate"]
var _zoom: float = _file["presentation"]["default_zoom"]
const MEMORY := "user://tuning_overlay.json"
var _view; var _driver; var _ant; var _overlay
var _fails := 0
var _k := 1.0   # design pixels per window pixel: events come in window pixels
var _part := ""
var _checks := 0

func _initialize(): _run()
func _ok(what: String, passed: bool, seen = "") -> void:
	_checks += 1
	if not passed: _fails += 1
	print("%s  %s%s" % ["ok  " if passed else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
# What the value of a slider comes to in the game. On the wider land of the rivals there is more of some things, and some come back sooner (Rivals).
func _meant(slider: TouchSlider, value: float) -> float:
	if _driver.rivals() == null: return value
	var all: Dictionary = _overlay._tuning.duplicate(true); all[slider.section][slider.value_name] = value
	return float(Rivals.widened(all)[slider.section][slider.value_name])
func _frames(n: int):
	for i in range(n): await process_frame
func _touch(index: int, pressed: bool, pos: Vector2, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index; e.pressed = pressed; e.canceled = canceled; e.position = pos / _k
	Input.parse_input_event(e)
func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index; e.position = pos / _k
	Input.parse_input_event(e)
func _button(pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.device = InputEvent.DEVICE_ID_MOUSE; e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed
	e.position = pos / _k; e.global_position = pos / _k
	Input.parse_input_event(e)
func _motion(pos: Vector2, mask := MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.device = InputEvent.DEVICE_ID_MOUSE; e.button_mask = mask; e.position = pos / _k; e.global_position = pos / _k
	Input.parse_input_event(e)
func _middle(control) -> Vector2: return control.get_global_transform_with_canvas() * (control.size * 0.5)
func _tap(control, index := 4):
	_touch(index, true, _middle(control)); await _frames(2)
	_touch(index, false, _middle(control)); await _frames(2)
func _slider(key: String):
	for section in _overlay._sliders:
		for slider in _overlay._sliders[section]:
			if slider.value_name == key: return slider
func _pull(slider, by: float, index := 4):
	var from := _middle(slider)
	_touch(index, true, from); await _frames(1)
	var way := signf(by)
	_drag(index, from + Vector2(way * 12.0, 0)); await _frames(1)   # past the slack; the handle follows from here
	_drag(index, from + Vector2(way * 12.0 + by, 0)); await _frames(1)
	_touch(index, false, from + Vector2(way * 12.0 + by, 0)); await _frames(1)
func _start(ants := Choice.Ants.BOTH):
	if _view != null:
		_view.free()
	_view = load("res://game/nest_view/nest_view.tscn").instantiate(); _view.begins_at_once = true
	root.add_child(_view)
	await _frames(3)
	if ants != Choice.Ants.BOTH:
		_view._clear(); _view._start(_file.duplicate(true), JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json")), null, Choice.with(ants)); await _frames(3)
	_driver = _view._driver
	_ant = _driver.world.find_ant(_driver.world.possessed_id)
	_overlay = null
	for child in _view.get_children():
		if child is TuningOverlay: _overlay = child
func _speed_of(index: int) -> float:  # tiles crawled in half a second of a steady drag that is already down
	var from: Vector2 = _ant.position
	await _frames(30)
	return _ant.position.distance_to(from) * 2.0
func _memory() -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(MEMORY))
func _write(text: String) -> void:
	var f := FileAccess.open(MEMORY, FileAccess.WRITE); f.store_string(text); f.close()

func _run():
	await process_frame
	if FileAccess.file_exists(MEMORY): DirAccess.remove_absolute(MEMORY)
	await _start()
	_k = root.get_visible_rect().size.y / float(root.size.y)
	_part = OS.get_cmdline_user_args()[0]
	print("window ", root.size, " design ", root.get_visible_rect().size, " part ", _part)
	if _part == "touch": await _touches()
	else: await _values()
	print("%d checks, %d failed" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)

func _touches():
	var c := Vector2(1400, 540)
	print("--- opening")
	_ok("starts closed, nothing marked", not _overlay._panel.visible and not _overlay._corner_button.is_marked)
	await _tap(_overlay._corner_button, 0)
	_ok("a tap opens it", _overlay._panel.visible and _overlay._corner_button.text == "Close")
	_ok("the ant was told nothing", _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_ok("copy and reset are off with nothing changed", not _overlay._copy_button.is_enabled and not _overlay._reset_button.is_enabled)
	await _tap(_overlay._corner_button, 0)
	_ok("another closes it", not _overlay._panel.visible and _overlay._corner_button.text == "Tune")
	_touch(0, true, _middle(_overlay._corner_button)); await _frames(1); _drag(0, Vector2(900, 600)); await _frames(1)
	_touch(0, false, Vector2(900, 600)); await _frames(1)
	_ok("landing on it and lifting elsewhere does not", not _overlay._panel.visible and _driver.input.move == Vector2.ZERO)
	_touch(0, true, _middle(_overlay._corner_button)); await _frames(1); _touch(0, false, _middle(_overlay._corner_button), true); await _frames(1)
	_ok("nor does a touch the phone takes over", not _overlay._panel.visible)
	_button(true, _middle(_overlay._corner_button)); await _frames(1); _button(false, _middle(_overlay._corner_button)); await _frames(1)
	_ok("a mouse click opens it", _overlay._panel.visible)
	_button(true, _middle(_overlay._corner_button)); await _frames(1); _button(false, _middle(_overlay._corner_button)); await _frames(1)
	_ok("and closes it", not _overlay._panel.visible)

	print("--- both thumbs at once")
	_touch(0, true, c); await _frames(1); _drag(0, c + Vector2(-200, 0)); await _frames(40)
	var slow: float = await _speed_of(0)
	_ok("steering left at crawl_speed", absf(slow - _crawl) < 0.12 * _crawl, "%.2f" % slow)
	await _tap(_overlay._corner_button, 1)
	_ok("the other thumb opens the panel meanwhile", _overlay._panel.visible and _driver.input.move.is_equal_approx(Vector2(-1, 0)))
	var speed_slider = _slider("crawl_speed")
	var px_per_tile: float = speed_slider._track_length() / 9.0
	await _pull(speed_slider, px_per_tile * -2.0, 1)
	_ok("and drags crawl_speed down by 2", is_equal_approx(speed_slider.value, _crawl - 2.0) and _driver.world._movement.crawl_speed == speed_slider.value, speed_slider.value)
	# Back to the right end of the top chamber's floor: it has reached the shaft meanwhile.
	_driver.world._movement.place(_driver.world.find_ant(0), _driver.world.nest.terrain, Vector2(39.0, 5.3)); await _frames(6)
	var slower: float = await _speed_of(0)
	_ok("the ant goes on at that speed, still steered", absf(slower - (_crawl - 2.0)) < 0.15 * _crawl and _driver.input.move.is_equal_approx(Vector2(-1, 0)), "%.2f" % slower)
	_ok("tab, corner button, copy and reset show it", _overlay._tabs["move"].is_marked and not _overlay._tabs["thumb"].is_marked and _overlay._corner_button.is_marked and _overlay._copy_button.is_enabled and _overlay._reset_button.is_enabled)
	await _tap(_overlay._tabs["thumb"], 1)
	_ok("the other thumb changes tabs", _overlay._pages["thumb"].visible and not _overlay._pages["move"].visible and _driver.input.move.is_equal_approx(Vector2(-1, 0)))
	_touch(0, false, c); await _frames(1)
	# thumb on a slider first, then steering
	var hold = _slider("stroke_length")
	_touch(0, true, _middle(hold)); await _frames(1)
	_touch(1, true, c); await _frames(1); _drag(1, c + Vector2(-200, 0)); await _frames(1)
	_ok("a slider held first does not stop the other thumb from steering", _driver.input.move.is_equal_approx(Vector2(-1, 0)), _driver.input.move)
	_drag(0, _middle(hold) + Vector2(12, 0)); await _frames(1); _drag(0, _middle(hold) + Vector2(12 + 100, 0)); await _frames(1)
	_ok("and still moves", hold.value > 45.0 and _view._thumb_input.stroke_length == hold.value and _driver.input.move.is_equal_approx(Vector2(-1, 0)), hold.value)
	_touch(1, false, c); _touch(0, false, c); await _frames(2)
	_ok("both lifted: the ant stops", _driver.input.move == Vector2.ZERO and not _driver.input.dig)

	print("--- the slider itself")
	var dead = _slider("drag_deadzone")
	var at := _middle(dead)
	_touch(0, true, at + Vector2(200, 0)); await _frames(1); _drag(0, at + Vector2(208, 6)); await _frames(20); _drag(0, at + Vector2(190, -6)); await _frames(1)
	_touch(0, false, at + Vector2(190, -6)); await _frames(1)
	_ok("a touch that wobbles by 10 px changes nothing", dead.value == 15.0 and not _driver.input.dig, dead.value)
	await _pull(dead, 5000.0)
	_ok("pulled far right: the top of its range", dead.value == 60.0 and _view._thumb_input.drag_deadzone == 60.0, dead.value)
	await _pull(dead, -5000.0)
	_ok("pulled far left, off the screen: the bottom", dead.value == 0.0 and _view._thumb_input.drag_deadzone == 0.0, dead.value)
	_touch(0, true, at); await _frames(1); _drag(0, at + Vector2(12, 0)); await _frames(1); _drag(0, Vector2(1500, 700)); await _frames(30)
	_ok("a pull that runs onto the game stays with the slider", dead.value == 60.0 and _driver.input.move == Vector2.ZERO and not _driver.input.dig)
	_touch(0, false, Vector2(1500, 700)); await _frames(1)
	_touch(0, true, at); await _frames(1)
	_touch(1, true, at + Vector2(80, 0)); await _frames(1); _drag(1, at + Vector2(-300, 0)); await _frames(30)
	_ok("a second finger on the same slider does nothing at all", dead.value == 60.0 and _driver.input.move == Vector2.ZERO and not _driver.input.dig, _driver.input.move)
	_touch(1, false, at); _touch(0, false, at); await _frames(1)
	var full = _slider("full_speed_drag")
	_touch(0, true, _middle(full)); _touch(1, true, _middle(dead)); await _frames(1)
	_drag(0, _middle(full) + Vector2(12, 0)); _drag(1, _middle(dead) + Vector2(-12, 0)); await _frames(1)
	_drag(0, _middle(full) + Vector2(112, 0)); _drag(1, _middle(dead) + Vector2(-112, 0)); await _frames(1)
	_ok("two sliders at once, one finger each", full.value == 160.0 and dead.value == 51.0, [full.value, dead.value])
	_touch(0, false, _middle(full)); _touch(1, false, _middle(dead)); await _frames(1)
	_button(true, _middle(full)); await _frames(1); _motion(_middle(full) + Vector2(-12, 0)); await _frames(1); _motion(_middle(full) + Vector2(-112, 0)); await _frames(1)
	_button(false, _middle(full) + Vector2(-112, 0)); await _frames(1)
	_ok("the mouse pulls one too", full.value == 120.0, full.value)
	_touch(0, true, at); await _frames(1); _drag(0, at + Vector2(12, 0)); await _frames(1)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await _frames(1)
	_drag(0, at + Vector2(-300, 0)); await _frames(1)
	_ok("the app loses focus: the slider lets go", dead.value == 51.0 and not dead._is_held, dead.value)
	_touch(0, false, at); await _frames(1)

	print("--- the panel keeps stray touches from the ant")
	var leaks := []
	for x in range(4, 790, 60):
		for y in range(4, 1080, 60):
			for index in [0]:
				var p := Vector2(x, y)
				if _overlay._corner_button.get_global_rect().has_point(p) or _overlay._reset_button.get_global_rect().has_point(p): continue
				_touch(index, true, p); await _frames(1)
				if _driver.input.move != Vector2.ZERO or _view._thumb_input._gesture != 0: leaks.append(p)
				_touch(index, false, p, true); await _frames(1)
	_ok("nowhere on it does a touch reach the game", leaks.is_empty(), leaks)
	_touch(0, true, Vector2(400, 1000)); await _frames(40)
	_ok("not even held", not _driver.input.dig)
	_drag(0, Vector2(1200, 1000)); await _frames(2)
	_ok("nor dragged off it", _driver.input.move == Vector2.ZERO)
	_touch(0, false, Vector2(1200, 1000)); await _frames(1)
	_button(true, Vector2(400, 1000)); await _frames(40)
	_ok("nor the mouse", not _driver.input.dig)
	_button(false, Vector2(400, 1000)); await _frames(1)
	await _tap(_overlay._reset_button); await _tap(_overlay._reset_button)
	print("--- a steering drag crosses the panel")
	var before = _overlay._changes().duplicate(true)
	_touch(0, true, Vector2(900, 500)); await _frames(1)
	var steered := []
	for to in [Vector2(700, 500), Vector2(400, 324), Vector2(400, 474), Vector2(95, 75), Vector2(500, 180), Vector2(30, 900)]:
		_drag(0, to); await _frames(1)
		steered.append(_driver.input.move.is_equal_approx((to - Vector2(900, 500)).normalized()))
	_ok("and steers all the way, over sliders and buttons", steered.count(false) == 0, steered)
	_touch(0, false, Vector2(95, 75)); await _frames(1)
	_ok("lifting over a button stops the ant and taps nothing", _driver.input.move == Vector2.ZERO and _overlay._panel.visible and _overlay._changes() == before)
	_button(true, Vector2(900, 500)); await _frames(1); _motion(Vector2(400, 324)); await _frames(1)
	_ok("the same with the mouse", _driver.input.move.is_equal_approx((Vector2(400, 324) - Vector2(900, 500)).normalized()), _driver.input.move)
	_button(false, Vector2(400, 324)); await _frames(1)
	_ok("and it stops", _driver.input.move == Vector2.ZERO)

func _values():
	await _tap(_overlay._corner_button)
	print("--- every slider reaches what uses it")
	var movement = func(): return _driver.world._movement
	var users := {
		"crawl_speed": func(): return movement.call().crawl_speed,
		"turn_rate": func(): return movement.call().turn_rate,
		"perpendicular_deadzone_deg": func(): return snappedf(rad_to_deg(asin(movement.call().keep_going_below)), 0.001),
		"step_across_reach": func(): return movement.call().step_across_reach,
		"lets_go_in": func(): return movement.call().lets_go_in,
		"gravity": func(): return movement.call().gravity,
		"corner_ease": func(): return movement.call().corner_ease,
		"dig_time_base": func(): return _view.terrain.dig_time_at(Vector2i.ZERO),
		"dig_bite_radius": func(): return movement.call().dig_bite_radius,
		"dig_bite_overlap": func(): return movement.call().dig_bite_overlap,
		"dig_aim_limit_deg": func(): return snappedf(rad_to_deg(acos(movement.call().aim_limit_cos)), 0.001),
		"full_speed_drag": func(): return _view._thumb_input.full_speed_drag,
		"drag_deadzone": func(): return _view._thumb_input.drag_deadzone,
		"dig_aim_step_deg": func(): return _view._thumb_input.dig_aim_step_deg,
		"default_zoom": func(): return _view._camera.zoom.x,
		"camera_smoothing": func(): return _view._camera.smoothing,
		"scent_wisp_opacity": func(): return _view._scent_overlays[0].wisp_opacity,
		"scent_heatmap_opacity": func(): return _view._scent_overlays[1].plain_opacity,
		"food_smell_opacity": func(): return _view._food_smell_renderer.opacity,
		"food_smell_reach": func(): return _driver.world.surface.food_smell_reach,
		"carry_speed_mult": func(): return movement.call().carry_speed_share,
		"carry_turn_penalty": func(): return 1.0 - movement.call().carry_turn_share,
		"loose_dirt_speed": func(): return movement.call().loose_dirt_share,
		"climb_speed": func(): return movement.call().climb_share,
		"player_load": func(): return _driver.world.hauling().player_load,
		"tunnel_width_most": func(): return _driver.world.closing().tunnel_width_most,
		"dirt_reach": func(): return _driver.world.closing().dirt_reach,
		"scrape_rate": func(): return _driver.world.closing().scrape_rate,
		"forage_half_life": func(): return -1.0 / (log(_driver.world.surface.forage_scent._kept) / log(2.0)),
		"forage_half_life_in_nest": func(): return -1.0 / (log(_driver.world.nest.forage_scent._kept) / log(2.0)),
		"trail_full": func(): return _driver.world.foraging().trail_full,
		"diffusion_rate": func(): return _driver.world.surface.forage_scent._share * 4.0,
		"sniff_angle_deg": func(): return rad_to_deg(_driver.world._foraging.sniff_angle),
		"trail_turn_deg": func(): return rad_to_deg(_driver.world._foraging.trail_turn),
		"gradient_sample_radius": func(): return _driver.world._foraging.sniff_distance,
		"idle_speed_mult": func(): return _driver.world._foraging.idle_speed_share,
		"soldier_ratio_default": func(): return _driver.world.colony.soldier_ratio,
		"still_held_deg": func(): return rad_to_deg(movement.call().still_held),
		"food_smell_widening": func(): return _driver.world.surface.food_smell_widening,
		"food_smell_near": func(): return _driver.world.surface.food_smell_near,
		"wind_turn_interval": func(): return _driver.world.surface._wind_turn_interval,
		"wind_turn_deg": func(): return rad_to_deg(_driver.world.surface._wind_turn),
		"wind_opacity": func(): return _view._wind_renderer.opacity,
		"worm_scent_opacity": func(): return _view._worm_smell_renderer.opacity,
		"smell_reach": func(): return _driver.world.raids().smell_reach(),
		"scent_strength": func(): return _driver.world.raids()._tuning["scent_strength"],
		"digs_from": func(): return _driver.world.raids()._tuning["digs_from"],
		"digs_chance": func(): return _driver.world.raids()._tuning["digs_chance"],
		"searches_for": func(): return _driver.world.raids()._tuning["searches_for"],
		"dig_speed": func(): return _driver.world.raids()._tuning["dig_speed"],
		"through_time": func(): return _driver.world.raids()._tuning["through_time"],
		"crumbs_most": func(): return _driver.world.raids()._tuning["crumbs_most"],
		"worm_felt": func(): return _driver.world.raids().felt,
		"messenger_speed": func(): return _driver.world.messenger().speed,
		"messenger_rest": func(): return _driver.world.messenger().rest,
		"messenger_felt_from": func(): return _driver.world.messenger().felt_from,
		"crumbs_per_dead_ant": func(): return _driver.world.colony.crumbs_per_dead_ant,
		"remains_last": func(): return _driver.world.colony.remains_last,
		"egg_share": func(): return _driver.world.colony._egg_share,
		"queens_from": func(): return _driver.world.queens_from,
		"queens": func(): return _driver.world.queens_wanted,
		"founding_time": func(): return _driver.kin._tuning["kin"]["founding_time"],
		"interval": func(): return _driver.world.thieves()._tuning["interval"],
		"gallery_speed": func(): return _driver.world.thieves()._tuning["gallery_speed"],
		"party": func(): return _driver.world.thieves()._tuning["party"],
		"party_every": func(): return _driver.world.thieves()._tuning["party_every"],
		"takes_most": func(): return _driver.world.thieves()._tuning["takes_most"],
		"length": func(): return _driver.world.daytime.length,
		"night_share": func(): return _driver.world.daytime.night_share,
		"outings_at_night": func(): return _driver.world.daytime.outings_at_night,
		"sight_at_night": func(): return _driver.world.daytime.sight_at_night,
		"worms_at_night": func(): return _driver.world.daytime.worms_at_night,
		"night_opacity": func(): return _view._night_renderer.opacity,
		"pupa_share": func(): return _driver.world.colony._pupa_share,
		"fed_lasts": func(): return _driver.world.colony._fed_lasts,
		"life_min": func(): return _driver.world.colony._life_min,
		"life_max": func(): return _driver.world.colony._life_max,
		"worm_half_life": func(): return snappedf(-0.2 / (log(_driver.world.nest.worm_scent._kept) / log(2.0)), 0.001),
		"worm_diffusion_rate": func(): return _driver.world.nest.worm_scent._share * 4.0 / 0.2,
		"dares_from": func(): return _driver.world.defence().dares_from,
		"stroll_speed": func(): return _driver.world.nest.queen.stroll_speed,
		"hurry_speed": func(): return _driver.world.nest.queen.hurry_speed,
		"rest_time": func(): return _driver.world.nest.queen.rest_time,
		"sees_worm_from": func(): return _driver.world.nest.queen.sees_worm_from,
		"sees_crumb_from": func(): return _driver.world.nest.queen.sees_crumb_from,
		"moves_speed": func(): return _driver.world.nest.queen.moves_speed,
		"led_pace": func(): return _driver.world.nest.queen.led_pace,
		"fills_out_in": func(): return _driver.world.nest.queen.fills_out_in,
		"crosswind_pull": func(): return _driver.world._foraging.crosswind_pull,
		"stroke_length": func(): return _view._thumb_input.stroke_length,
		"stroke_angle_deg": func(): return rad_to_deg(_view._thumb_input.stroke_angle),
		"stroke_dig_time": func(): return _driver.world._movement.stroke_dig_time,
		"entrance_glow_scale": func(): return _view._glow_renderer.brightness,
		"soldier_attack_range": func(): return _driver.world.raids().attack_range,
		"take_reach": func(): return _driver.world._handling.take_reach,
		"go_on_reach": func(): return _driver.world._handling.go_on_reach,
		"granary_reach": func(): return _driver.world._handling.granary_reach,
		"player_alarm_strength": func(): return _driver.world.alarm().player_strength,
		"ant_alarm_strength": func(): return _driver.world.alarm().ant_strength,
		"alarm_lay_time": func(): return _driver.world.alarm().lay_time,
		"alarm_threshold": func(): return _driver.world.alarm().threshold,
		"death_alarm_burst": func(): return _driver.world.alarm().death_burst,
		"entrance_transfer_rate": func(): return _driver.world.alarm().transfer,
		"alarm_half_life": func(): return -0.1 / (log(_driver.world.nest.alarm_scent._kept) / log(2.0)),
		"alarm_diffusion_rate": func(): return _driver.world.nest.alarm_scent._share * 4.0 / 0.1,
		"alarm_wisp_opacity": func(): return _view._alarm_overlays[0].wisp_opacity,
		"roused_time": func(): return _driver.world.defence().roused_time,
		"buzz": func(): return _view._buzz.strength,
		"rest_speed": func(): return float(_view._rest_speed),
		"soldier_heal_time": func(): return _driver.world.defence().heal_time,
		"soldier_ratio_most": func(): return _driver.world.colony.soldier_ratio_most,
		"soldier_health": func(): return _driver.world.raids().soldier_health,
		"uproar_from": func(): return _driver.world.alarm().uproar_from,
		"worm_sight": func(): return _driver.world.raids().sight,
		"soldier_damage_per_second": func(): return _driver.world.raids()._combat["soldier_damage_per_second"],
		"soldier_holds": func(): return _driver.world.raids()._combat["soldier_holds"],
	}
	for name in ["spawn_interval", "spawn_interval_min", "spawn_interval_decay", "health_first", "first_few", "weakest", "health_per_ant", "health_most", "move_speed", "meal", "bite_time", "bite_reach", "nest_speed_mult", "snap_rest", "crumbs_per_bite", "crumbs_fill", "ant_fill", "damage_per_second", "retreat_health_pct", "patience", "starve_time", "comes_back_after", "hungry_vigour"]:
		users[name] = func(): return _driver.world.raids()._tuning[name]
	for name in ["yours_lasts", "faint_from", "faint_speed", "meal_time", "share_time", "eats_from", "begs_from", "queen_starve_time", "queen_due_from", "eggs_per_crumb"]:
		users[name] = func(): return _driver.world.eating().get(name)
	for name in ["drop_count", "drop_drinks", "drop_interval", "drink_crumbs", "drink_time", "insect_count", "insect_interval", "insect_pieces", "insect_pieces_far", "pieces_per_ant", "meat_per_larva", "eggs_per_piece", "enough_meat", "drag_speed", "cut_time", "your_pull", "waits_for_help", "calls_for_help", "fresh_lasts", "fresh_fills"]:
		users[name] = func(): return float(_driver.world.foods().get(name))
	for name in ["rain_every", "rain_lasts", "clouds_before", "scent_in_rain", "outings_in_rain", "softens", "soaks_down", "dries_in", "runs_in", "wall", "seeps", "drowns_in", "rots", "washes_off", "overgrown_in", "keeps_bare", "puddles", "in_puddle", "falls_in"]:
		users[name] = func(): return float(_driver.world.weather().get(name))
	for name in Swarming.ABOVE_ZERO + Swarming.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.swarming().get(name))
	for name in Founding.ABOVE_ZERO + Founding.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.kin._tuning["founding"][name])
	for name in Commuting.ABOVE_ZERO + Commuting.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.kin.commuting.get(name))
	for name in ["yields_least", "yields_most", "trails_smell"]:
		users[name] = func(): return float(_driver.rivals().get(name))
	for name in Border.ABOVE_ZERO + Border.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.rivals().border.get(name))
	for name in Raiding.ABOVE_ZERO + Raiding.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.rivals().raiding.get(name))
	for name in Patrol.ABOVE_ZERO + Patrol.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.rivals().patrol.get(name))
	for name in Garden.ABOVE_ZERO + Garden.ZERO_OR_MORE:
		if not name.begins_with("starting"): users[name] = func(): return float(_driver.world.garden().get(name))
	for name in Harvest.ABOVE_ZERO + Harvest.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.harvest().get(name))
	for name in ["gardener_ratio", "soldiers_per_worker_most", "soldiers_help_below"]:
		users[name] = func(): return float(_driver.world.colony.get(name))
	for name in Leading.ABOVE_ZERO + Leading.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.leading().get(name))
	for name in ["worms_sooner", "settles_in", "settles_without_seasons"]:
		users[name] = func(): return float(_driver.rivals()._tuning["rivals"][name])
	for name in [["fill_time", "fill_time"], ["fill_by_tile", "by_tile"], ["fill_slides_in", "slides_in"], ["fill_holds", "holds"]]:
		users[name[0]] = func(): return float(_driver.rivals().plugging.get(name[1]))
	for name in ["smelled_from", "calls_from", "brawls_from", "soldier_counts", "bolder_at_home", "runs_below", "worker_bite", "soldier_bite", "heals_in", "held_speed", "tugs_to_free", "dazed_for", "queen_lasts", "dares_inside"]:
		users[name] = func(): return float(_driver.rivals().brawl.get(name))
	for name in Frost.ABOVE_ZERO + Frost.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.frost().get(name))
	for name in Waste.ABOVE_ZERO + Waste.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.waste().get(name))
	for name in Snow.ABOVE_ZERO + Snow.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.snow().get(name))
	for name in ["leaves_fall_in", "leaves_rot_in", "leaves_pace", "sticks", "sticks_pace", "busy", "traffic_lasts", "tidies", "twigs_last"]:
		users[name] = func(): return float(_driver.world.surface.litter.get(name))
	for name in ["roots_in", "grows_in", "widest", "dies_below", "withers_in", "carries", "seeds_differ", "rich_ground", "enriches", "survives_winter", "loses", "young_ones", "draws_insects", "violet_fills"]:
		users[name] = func(): return float(_driver.world.surface.plants.get(name))
	for name in ["goes_every", "fetches_from", "washed_free", "holds", "buried_by"]:
		users[name] = func(): return float(_driver.world.paving().get(name))
	for name in Walling.ABOVE_ZERO:
		users[name] = func(): return float(_driver.world.walling().get(name))
	for name in ["share_of_ground", "pressed", "covers", "press_speed", "holds_water", "worm_takes", "next_takes"]:
		users[name] = func(): return float(_driver.world.clay().get(name))
	for name in ["wounds", "oozes_in", "bleeds_for", "lasts", "ages_by", "wanted"]:
		users[name] = func(): return float(_driver.world.resin().get(name))
	for name in Sharing.ABOVE_ZERO + Sharing.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.sharing().get(name))
	for name in Climbing.ABOVE_ZERO + Climbing.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.climbing().get(name))
	for name in Cutting.ABOVE_ZERO + Cutting.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.cutting().get(name))
	for name in Nectar.ABOVE_ZERO:
		users[name] = func(): return float(_driver.world.nectar().get(name))
	for name in Shower.ABOVE_ZERO + Shower.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.shower().get(name))
	for name in Fat.ABOVE_ZERO + Fat.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.fat().get(name))
	for name in Rearing.ABOVE_ZERO + Rearing.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.rearing().get(name))
	for name in Hoarding.ABOVE_ZERO + Hoarding.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.hoarding().get(name))
	for name in Swimming.ABOVE_ZERO + Swimming.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.swimming().get(name))
	for name in Aphids.ABOVE_ZERO + Aphids.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.aphids().get(name))
	for name in Roof.ABOVE_ZERO + Roof.ZERO_OR_MORE:
		users[name] = func(): return float(_driver.world.roof().get(name))
	for name in ["crown", "falls_near", "shade", "leaves_far"]:
		users[name] = func(): return float(_driver.world.surface.get(name))
	for name in ["days", "spring_rain", "summer_rain", "autumn_rain", "winter_snow", "spring_growth", "summer_insects", "autumn_growth", "winter_hunger", "cold_drains", "winter_speed", "winter_growth", "winter_ages"]:
		users[name] = func(): return float(_driver.world.seasons().get(name))
	for name in ["close_time", "tunnel_width_max", "plug_radius"]:
		users[name] = func(): return _driver.world.closing().get(name)
	for name in ["food_reach", "player_trail_strength", "ai_trail_strength", "join_scent", "scout_chance", "discouraged_time", "search_time", "scent_floor", "trail_loyalty", "bend_share", "homeward_pull", "stride", "wander_noise", "idle_walk", "idle_rest"]:
		users[name] = func(): return _driver.world._foraging.get(name)
	users["earth_steepness"] = func(): return _driver.world.surface.earth.steepness
	for name in ["haul_chance", "spoil_load", "spoil_haul_time", "heap_spread", "heap_share"]:
		users[name] = func(): return _driver.world._hauling.get(name)
	for name in ["room_per_ant", "dig_chance", "worker_dig_speed", "chamber_width_max", "chamber_spacing"]:
		users[name] = func(): return _driver.world._digging.get(name)
	for name in ["food_respawn_interval", "food_per_source", "food_per_source_far", "food_distance_min"]:
		users[name] = func(): return float(_driver.world.surface.get("_" + name))
	for name in ["food_per_crumb", "egg_interval", "intake_time", "intake_trusted", "food_per_larva", "larva_maturation_time", "larva_starve_time", "food_upkeep_per_ant", "ant_starve_time_min", "ant_starve_time_max", "alert_alarm", "alert_time"]:
		users[name] = func(): return _driver.world.colony.get("_" + name)
	var wrong := []
	var n := 0
	for section in _overlay._sliders:
		await _open(section)
		for slider in _overlay._sliders[section]:
			n += 1
			var was: float = users[slider.value_name].call()
			if absf(was - _meant(slider, slider.file_value)) > 1e-3: wrong.append("%s started at %s" % [slider.value_name, was])
			# At least one step, and the other way if it is at its end already.
			var way := -1.0 if slider.file_value >= slider.highest else 1.0
			await _pull(slider, way * maxf(90.0, slider.step / (slider.highest - slider.lowest) * slider._track_length() * 1.2))
			var now: float = users[slider.value_name].call()
			if (slider.value - slider.file_value) * way <= 0.0 or absf(now - _meant(slider, slider.value)) > 1e-3 * maxf(1.0, slider.value): wrong.append("%s shows %s, in force %s" % [slider.value_name, slider.value, now])
			if float(JSON.stringify(slider.value)) != slider.value: wrong.append("%s is %s" % [slider.value_name, var_to_str(slider.value)])
	_ok("all %d of them" % n, wrong.is_empty() and n == users.size() and n > 45, wrong)
	var text := JSON.stringify(_overlay._changes(), "  ", false)
	print(text)

	print("--- memory")
	var set_to = _overlay._changes().duplicate(true)
	_ok("written as each finger lifts", _memory()["movement"]["crawl_speed"] == {"value": set_to["movement"]["crawl_speed"], "file_value": _crawl})
	await _start()
	_ok("after a restart every value is back", _overlay._changes() == set_to and not _overlay._panel.visible and _overlay._corner_button.is_marked)
	wrong = []
	for section in _overlay._sliders:
		for slider in _overlay._sliders[section]:
			if absf(users[slider.value_name].call() - _meant(slider, slider.value)) > 1e-3 * maxf(1.0, slider.value): wrong.append(slider.value_name)
	_ok("and in force", wrong.is_empty(), wrong)
	_write(JSON.stringify({"movement": {"crawl_speed": {"value": 6.0, "file_value": 3.0}, "turn_rate": {"value": 12.0, "file_value": _turn}, "corner_ease": {"value": 9.0, "file_value": 0.15}, "gone": {"value": 1.0, "file_value": 1.0}}, "nowhere": {"x": 1}}))
	await _start()
	_ok("a value changed in the file since wins; one out of range or unknown is dropped", _overlay._changes() == {"movement": {"turn_rate": 12.0}}, _overlay._changes())
	_ok("and those are forgotten for good", _memory() == {"movement": {"turn_rate": {"value": 12.0, "file_value": _turn}}}, _memory())
	print("(the next error is expected)")
	_write("{\"movement\": {\"cra")
	await _start()
	_ok("a half-written memory is dropped, and the game starts", _overlay._changes().is_empty() and _driver.world._movement.crawl_speed == _crawl and _memory() == {})

	print("--- leaf-cutters have numbers of their own")
	var own: Dictionary = _file["leafcutters_start"]["harvest"]
	_write(JSON.stringify({"harvest": {"cutters": {"value": 3.0, "file_value": _file["harvest"]["cutters"]}}}))
	await _start(Choice.Ants.LEAF_CUTTERS)
	var cutters = _slider("cutters")
	_ok("a slider stands for theirs", cutters.value == own["cutters"] and _driver.world.harvest().cutters == own["cutters"] and _overlay._changes().is_empty(), cutters.value)
	await _tap(_overlay._corner_button); await _open("for leaves"); await _pull(cutters, -90.0)
	_ok("and changes that", cutters.value < own["cutters"] and _driver.world.harvest().cutters == cutters.value and _overlay._changes() == {"leafcutters_start": {"harvest": {"cutters": cutters.value}}}, _overlay._changes())
	var theirs: float = cutters.value
	_ok("what the device remembers for the other ants stays", _memory().get("harvest", {}).get("cutters", {}).get("value") == 3.0 and _memory().get("leafcutters_start/harvest", {}).get("cutters", {}).get("value") == theirs, _memory())
	await _start()
	_ok("those have their own back", _slider("cutters").value == 3.0 and _driver.world.harvest().cutters == 3.0, _slider("cutters").value)
	await _start(Choice.Ants.LEAF_CUTTERS)
	_ok("and so have the leaf-cutters", _slider("cutters").value == theirs and _driver.world.harvest().cutters == theirs, _slider("cutters").value)
	DirAccess.remove_absolute(MEMORY); await _start()

	print("--- reset")
	await _tap(_overlay._corner_button)
	await _pull(_slider("crawl_speed"), 90.0); await _open("view"); await _pull(_slider("default_zoom"), 90.0)
	_ok("two values changed", _overlay._changes().size() == 2)
	await _tap(_overlay._reset_button)
	_ok("one tap only asks", _overlay._reset_button.text == "Sure?" and _overlay._changes().size() == 2)
	await create_timer(2.2).timeout
	_ok("and stops asking after two seconds", _overlay._reset_button.text == "Reset" and _overlay._changes().size() == 2)
	await _tap(_overlay._reset_button); await _tap(_overlay._corner_button); await _tap(_overlay._corner_button); await _tap(_overlay._reset_button)
	_ok("closing the panel takes the question back", _overlay._reset_button.text == "Sure?" and _overlay._changes().size() == 2)
	await _tap(_overlay._reset_button)
	_ok("two taps reset: the file's values, in force, and nothing remembered", _overlay._changes().is_empty() and _driver.world._movement.crawl_speed == _crawl and is_equal_approx(_view._camera.zoom.x, _zoom) and _memory() == {} and not _overlay._corner_button.is_marked)
	_ok("and reset is off", not _overlay._reset_button.is_enabled)
	await _tap(_overlay._reset_button)
	_ok("so a tap on it does nothing", _overlay._reset_button.text == "Reset")

	print("--- a value the World refuses (the next error is expected)")
	var turn = _slider("turn_rate")
	_overlay._change(0.0, turn)
	_ok("is not shown as in force", turn.value == _turn and _driver.world._movement.turn_rate == _turn and _overlay._tuning["movement"]["turn_rate"] == _turn and _overlay._changes().is_empty())

	print("--- the debug flag")
	_write(JSON.stringify({"movement": {"turn_rate": {"value": 12.0, "file_value": _turn}}}))
	_view.free()
	_view = load("res://game/nest_view/nest_view.tscn").instantiate(); _view.begins_at_once = true
	_ok("the tools are on by default", _view.debug_tools)
	_view.debug_tools = false
	root.add_child(_view); await _frames(3)
	var overlays := 0
	for child in _view.get_children(): if child is TuningOverlay: overlays += 1
	_ok("what the device remembers is left alone meanwhile", _memory() == {"movement": {"turn_rate": {"value": 12.0, "file_value": _turn}}}, _memory())
	_ok("off: no overlay, and tuning.json alone", overlays == 0 and _view._driver.world._movement.turn_rate == _turn)
	DirAccess.remove_absolute(MEMORY)

func _open(page: String) -> void:
	for group in TuningOverlay.SLIDERS:
		if TuningOverlay.SLIDERS[group].has(page):
			while not _overlay._group_tabs[group].visible: await _tap(_overlay._next_tab)
			await _tap(_overlay._group_tabs[group])
			while not _overlay._tabs[page].visible: await _tap(_overlay._next_pages[group])
			await _tap(_overlay._tabs[page])
