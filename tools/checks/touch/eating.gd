# Ants that eat at the heap, feed each other, the larvae and the queen, and yours that gets faint. args: out=<dir> for pictures: strips of frames
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func put(ant: Ant, at: Vector2, facing := 1) -> void: world._movement.place(ant, world.nest.terrain, at); ant.facing_sign = facing; ant.heading = 0.0 if facing > 0 else PI
func seconds(n: float) -> void:
	var until := world.tick_count + n * 20
	while world.tick_count < until: await process_frame
# Waits until it is so, for so many seconds at most.
func wait_for(what: Callable, n: float) -> bool:
	var until := world.tick_count + n * 20
	while not what.call() and world.tick_count < until: await process_frame
	return what.call()
# So many pictures of the middle of the screen, one every so many ticks, side by side. `half` is for a screen 810 pixels high.
func strip(name: String, count: int, every: int, half: Vector2i, at := Vector2.INF) -> void:
	var all: Image = null; half = Vector2i(Vector2(half) * root.size.y / 810.0)
	for i in range(count):
		await seconds(every / 20.0)
		if out == "": continue
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var middle := image.get_size() / 2 if at == Vector2.INF else Vector2i(root.get_final_transform() * view.get_canvas_transform() * (at * view._tile_size))
		if all == null: all = Image.create(half.x * 2 * count, half.y * 2, false, image.get_format())
		all.blit_rect(image, Rect2i(middle - half, half * 2), Vector2i(half.x * 2 * i, 0))
	if all != null: all.save_png("%s/%s.png" % [out, name])
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; var queen := nest.queen; world.raids().next_in = 1e9; world.waste().tidiers = 0.0; world.colony.food = 200.0; var ant := world.find_ant(world.possessed_id)
	var others := world.living_ants().filter(func(a): return a != ant); var far: Vector2 = nest.nursery
	for other: Ant in others: other.rest_left = 1e6; put(other, far)
	for larva in world.colony.larvae: larva.fed_for = 1e6
	# At the heap
	var eater: Ant = others[0]; put(ant, nest.granary + Vector2(2.6, 0.3), -1); put(eater, nest.granary + Vector2(2.0, 0.3), -1); eater.reserve = eater.full_reserve * 0.5; ant.reserve = ant.full_reserve; view._camera.jump()
	var food := world.colony.food
	ok(await wait_for(func(): return eater.meal_left > 0.0, 8.0), "a hungry ant goes to the heap and eats", eater.position - nest.granary)
	await strip("heap", 7, 5, Vector2i(150, 95), eater.position + Vector2(0.0, -0.4))
	ok(world.colony.food == food - 10.0 and eater.hunger() < 0.05 and eater.crop > 4.0, "a crumb is gone, and what it does not need is in its crop", eater.crop)
	# Mouth to mouth
	var taker: Ant = others[1]; await seconds(1.5); eater.rest_left = 1e6; eater.state = Ant.State.IDLE; put(eater, Vector2(33.0, 5.3)); put(taker, Vector2(33.0 + 1.05, 5.3), 1); taker.rest_left = 1e6; taker.reserve = taker.full_reserve * 0.6; put(ant, Vector2(33.5, 5.3) + Vector2(-2.6, 0.0)); view._camera.jump()
	ok(await wait_for(func(): return taker.share_left > 0.0, 2.0), "it feeds another that it meets", [taker.shares_with, eater.id])
	await strip("share", 7, 4, Vector2i(150, 95), (eater.position + taker.position) / 2.0 + Vector2(0.0, -0.4))
	ok(taker.hunger() < 0.05 and eater.crop < 9.0, "and has less in its crop now", eater.crop)
	# A larva
	var larva := world.colony.larvae[0]; larva.growth = 130.0; larva.fed_for = 0.0; put(ant, larva.place + Vector2(2.2, -0.2), -1); var nurse: Ant = others[2]; put(nurse, larva.place + Vector2(1.0, -0.2), -1); nurse.carried = Ant.Carried.FOOD; nurse.state = Ant.State.NURSING; nurse.ward = larva; nurse.work_left = 40.0; view._camera.jump()
	ok(await wait_for(func(): return larva.fed_for > 10.0, 12.0), "a larva is fed", larva.fed_for)
	await strip("larva", 7, 6, Vector2i(150, 95), larva.place + Vector2(0.35, -0.3))
	# The queen, fed by a nurse
	queen.reserve = queen.lasts * 0.02; put(nurse, queen.mouth() + Vector2(signf(queen.facing) * 1.6, 0.0)); put(ant, queen.place + Vector2(-signf(queen.facing) * 3.0, -0.2)); view._camera.jump(); await seconds(0.3); nurse.state = Ant.State.NURSING; nurse.serves_queen = true; nurse.carried = Ant.Carried.MEAT; nurse.work_left = 40.0; nest.queen_nurse_id = nurse.id
	await strip("queen_thin", 1, 2, Vector2i(230, 130), queen.place + Vector2(0.0, -0.4))
	ok(await wait_for(func(): return queen.doing == Queen.Doing.EATING, 15.0), "a nurse feeds the queen")
	await strip("queen_eats", 5, 6, Vector2i(180, 110), queen.place + Vector2(0.0, -0.4))
	await seconds(1.0); ok(queen.hunger() < 0.05 and queen.eggs + (1 if queen.doing == Queen.Doing.LAYING else 0) >= 1, "and she can lay for it", [queen.hunger(), queen.eggs])
	# Yours
	put(ant, Vector2(33.0, 5.3)); view._camera.jump()
	for other: Ant in others: put(other, far)
	for hunger: float in [0.5, 0.8, 0.97]:
		ant.reserve = ant.full_reserve * (1.0 - hunger); await seconds(0.3); await strip("faint_%d" % roundi(hunger * 100), 1, 2, Vector2i(150, 95), ant.position + Vector2(0.0, -0.4))
	ok(ant.vigour < 0.6, "yours gets slower when it is faint", ant.vigour)
	# The queen starves
	queen.reserve = 0.5; put(ant, queen.place + Vector2(-2.6, -0.2)); view._camera.jump(); nest.is_queen_due = false
	ok(await wait_for(func(): return world.colony.is_queen_dead, 3.0), "without food the queen dies"); await strip("queen_dead", 4, 12, Vector2i(230, 130), queen.place + Vector2(0.0, -0.4))
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
