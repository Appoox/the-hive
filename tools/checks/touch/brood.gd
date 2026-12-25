# Eggs, larvae and pupae, nurses, feeding larvae by the button, and how ants look at their age. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func touch(pressed: bool, pos: Vector2, index := 0) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * root.size.y / root.get_visible_rect().size.y; Input.parse_input_event(e)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 900.0; var ant := world.find_ant(world.possessed_id)
	while world.colony.larvae.size() < 7:
		var larva := Colony.Larva.new(700 + world.colony.larvae.size()); world.colony.larvae.append(larva); world.brood().put_to_bed(larva, world.colony, nest)
	for i in range(7): world.colony.larvae[i].growth = [5.0, 60.0, 85.0, 130.0, 180.0, 215.0, 290.0][i]; world.colony.larvae[i].fed_for = 20.0
	var ages := [0.0, 40.0, 900.0]; var k := 0
	for other in nest.ants: if other.id != ant.id and k < 3: other.age = ages[k]; other.life = 1000.0; put(other, nest.nursery + Vector2(-1.6 + k * 1.5, 0.3)); other.state = Ant.State.IDLE; other.rest_left = 60.0; k += 1
	put(ant, nest.nursery + Vector2(0.4, -1.0)); view._camera.jump(); await frames(20); await shot("stages")
	var hungry: Colony.Larva = world.colony.larvae[2]; for larva in world.colony.larvae: larva.fed_for = 0.0
	put(ant, hungry.place); ant.carried = Ant.Carried.FOOD; await frames(12)
	ok(world.deed() == Handling.Deed.FEED_LARVAE and view._deed_button.visible, "with a crumb at a hungry larva: feed it", world.deed()); await shot("feed")
	var middle: Vector2 = view._deed_button.global_position + view._deed_button.size / 2.0
	touch(true, middle, 1); await frames(4); touch(false, middle, 1); await frames(8)
	ok(hungry.fed_for > 40.0 and ant.carried == Ant.Carried.NOTHING, "the button gives it to them", hungry.fed_for)
	for larva in world.colony.larvae: larva.fed_for = 0.0
	put(ant, nest.nursery + Vector2(0.4, -1.0)); var nursed := false
	for other in nest.ants: other.rest_left = minf(other.rest_left, 0.5); other.age = 10.0
	for i in range(1500):
		await process_frame
		if nest.ants.any(func(a: Ant) -> bool: return a.state == Ant.State.NURSING and a.carried == Ant.Carried.FOOD and a.position.distance_to(nest.nursery) < 3.0): nursed = true; await shot("nurse"); break
	ok(nursed, "a nurse comes with a crumb")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
