# The numbers and the pause on the screen, tried as a finger would. args: out=<dir>
extends SceneTree
var checks := 0
var failed := 0
var view
var k := 1.0
var arg := {}
func ok(what: bool, name: String) -> void:
	checks += 1
	if not what: failed += 1
	print(("  ok    " if what else "  FAIL  ") + name)
func frames(n: int) -> void:
	for i in range(n): await process_frame
func touch(index, pressed, pos) -> void:
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos; Input.parse_input_event(e)
func slide(index, pos) -> void:
	var e := InputEventScreenDrag.new(); e.index = index; e.position = pos; Input.parse_input_event(e)
func tap(control: Control) -> void:
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	touch(3, true, at / k); await frames(2); touch(3, false, at / k); await frames(3)
func shot(name: String) -> void:
	if arg.has("out"): await frames(3); root.get_texture().get_image().save_png("%s/%s.png" % [arg["out"], name])
func rect_of(c: Control) -> Rect2: return Rect2(c.global_position, c.size)
# So that the colony grows: seeds in the store, and meat in the larder.
func feed(world: World) -> void:
	world.colony.intake = 1.0; world.colony.food = maxf(world.colony.food, 200.0); var larder := world.foods().larder_of(world.nest)
	if larder.food < 100.0: larder.food += 200.0; world.colony.meat += 200.0
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	if FileAccess.file_exists("user://tuning_overlay.json"): DirAccess.remove_absolute("user://tuning_overlay.json")
	run()
# The longest and the total way that an ant as drawn goes in n frames.
func glide(ant: Ant, n: int) -> Array:
	var last: Vector2 = view._driver.drawn_pose(ant).position; var longest := 0.0; var total := 0.0
	for i in range(n):
		await process_frame
		var now: Vector2 = view._driver.drawn_pose(ant).position
		longest = maxf(longest, last.distance_to(now)); total += last.distance_to(now); last = now
	return [longest, total]
func run() -> void:
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	k = root.get_visible_rect().size.y / float(root.size.y)
	var driver: WorldDriver = view._driver; var world: World = driver.world; var numbers: ColonyNumbers = view._colony_numbers
	var ant := driver.possessed_ant(); var overlay: ColonyOverlay = view._colony_overlay; var button: PauseButton = view._pause_button
	ok(numbers._said.slice(0, 7) == [world.colony.crumbs_stored(), world.living_ants().size(), world.colony.larvae.size(), 0, false, false, false], "it says %s: crumbs, ants, larvae, and an empty jaw" % [numbers._said])
	var screen := root.get_visible_rect()
	var rects := [rect_of(numbers), rect_of(button), rect_of(view._scent_button), rect_of(overlay._switch_button), rect_of(overlay._scene_button)]
	for c in view.get_children(): if c is TuningOverlay: rects.append(rect_of(c._corner_button))
	var apart := true
	for i in range(rects.size()):
		if not screen.encloses(rects[i]): apart = false
		for j in range(i): if rects[i].intersects(rects[j]): apart = false
	ok(apart, "nothing at the top of the screen lies over anything else, at %d x %d: numbers %s" % [screen.size.x, screen.size.y, rects[0]])
	await shot("hud_nest")
	# Drag from right on the numbers: they do not stop the thumb.
	var from := numbers.global_position + numbers.size / 2.0
	touch(0, true, from / k); await frames(2)
	for i in range(8): slide(0, (from + Vector2(20 * (i + 1), 0)) / k); await frames(1)
	await frames(12)
	ok(ant.move_intent.x > 0.5, "a drag that begins on the numbers steers the ant")
	var going: Array = await glide(ant, 40)
	ok(going[1] > 1.0, "it is on its way: %.2f tiles in 40 frames, at most %.3f in one" % [going[1], going[0]])
	# Pause while it crawls. Where it is drawn must not jump, now or when it goes on.
	var stopping := func() -> Array: return await glide(ant, 6)
	var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	touch(3, true, at / k); await frames(2); touch(3, false, at / k)
	var stop: Array = await glide(ant, 10)
	ok(driver.speed == 0 and button.is_paused, "a tap on the button stops the world")
	ok(stop[0] < going[0] * 1.3, "without a jump: %.3f at most" % stop[0])
	var tick := world.tick_count; var still: Array = await glide(ant, 60)
	ok(world.tick_count == tick and still[1] == 0.0, "and nothing moves for a second")
	await shot("hud_paused")
	touch(3, true, at / k); await frames(2); touch(3, false, at / k)
	var start: Array = await glide(ant, 12)
	ok(driver.speed == 1 and not button.is_paused, "another tap and it goes on")
	ok(start[0] < going[0] * 1.6 and start[1] > 0.05, "without a jump: %.3f at most, %.2f in all" % [start[0], start[1]])
	touch(0, false, from / k); await frames(3)
	# With the colony's panel.
	await tap(button); await tap(overlay._switch_button)
	ok(driver.speed == 0 and overlay._speed_buttons[0].is_chosen and overlay._panel.visible, "paused, then the colony's view: still paused, and its Pause is lit")
	await tap(overlay._speed_buttons[3])
	ok(driver.speed == 20 and not button.is_paused, "20x there, and the game's button knows")
	await tap(button)
	ok(driver.speed == 0 and overlay._speed_buttons[0].is_chosen, "the game's button stops it")
	await tap(button)
	ok(driver.speed == 20 and overlay._speed_buttons[3].is_chosen, "and it goes on at 20x")
	await tap(button); await tap(overlay._switch_button)
	ok(driver.speed == 0 and button.is_paused, "back to your ant while it is paused: it stays paused")
	await tap(button)
	ok(driver.speed == 1, "and then the game goes on at its own speed: %d" % driver.speed)
	# What the numbers do.
	driver.speed = 1; world.raids().next_in = 1e9
	while world.living_ants().size() < 14: feed(world); world.tick(TickInput.new())
	await frames(8)
	ok(numbers._said[1] == world.living_ants().size() and numbers._said[2] == world.colony.larvae.size() and numbers._said[0] == world.colony.crumbs_stored(), "later: %s" % [numbers._said])
	while not world.nest.is_crowded: feed(world); world.tick(TickInput.new())
	await frames(8)
	ok(numbers._said[5] or not world.nest.is_crowded, "and it says when it is crowded: %d ants, room for %d" % [world.living_ants().size(), world.room()])
	ant = driver.possessed_ant()  # The first one may have died meanwhile, of a worm or of old age.
	world.colony.food = 0.0; world.colony.intake = 0.0; ant.carried = Ant.Carried.FOOD
	await frames(6)
	ok(numbers._said[4] and numbers._said[3], "that there is no food left, and that your ant has a crumb: %s" % [numbers._said])
	await shot("hud_lack")
	if ant.scene_id == 0: world.go_out(ant)
	await frames(30)
	await shot("hud_surface")
	print("%d checks, %d failed" % [checks, failed]); quit()
