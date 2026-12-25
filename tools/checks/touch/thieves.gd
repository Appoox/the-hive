# Thief ants: their gallery, how they carry larvae off, and closing it by the button. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func put(ant: Ant, at: Vector2) -> void: world._movement.place(ant, world.nest.terrain, at)
func touch(pressed: bool, index := 1) -> void:
	var pos: Vector2 = view._deed_button.global_position + view._deed_button.size / 2.0
	var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * root.size.y / root.get_visible_rect().size.y; Input.parse_input_event(e)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(30)
	world = view._driver.world; var nest := world.nest; world.raids().next_in = 1e9; world.colony.food = 900.0; var ant := world.find_ant(world.possessed_id); var thieves := world.thieves()
	for other in world.living_ants(): if other.caste == Ant.Caste.SOLDIER: world._die(other)
	while world.colony.larvae.size() < 6: var larva := Colony.Larva.new(700 + world.colony.larvae.size()); world.colony.larvae.append(larva); world.brood().put_to_bed(larva, world.colony, nest)
	for larva in world.colony.larvae: larva.growth = 130.0; larva.fed_for = 40.0
	thieves.next_in = 0.0; await frames(6); ok(not thieves.gallery.is_empty(), "they begin a gallery")
	thieves.dug = thieves._length() - 3.0; put(ant, thieves.gallery[-1] + (Vector2(2.5, -0.5) if thieves.gallery[0].x < 1.0 else Vector2(-2.5, -0.5))); view._camera.jump(); await frames(30); await shot("digging"); put(ant, nest.nursery + Vector2(1.0, -1.2))
	var i := 0
	while i < 2400 and not thieves.thieves.any(func(thief: Thieves.Thief) -> bool: return thief.is_leaving and thief.larva != null and thief.body.position.distance_to(thieves.mouth()) < 3.0): await process_frame; i += 1
	ok(i < 2400, "they come out and take larvae", i); await shot("stealing")
	put(ant, thieves.mouth()); await frames(8); ok(world.deed() == Handling.Deed.CLOSE_GALLERY and view._deed_button.visible, "at the hole the button closes it", world.deed()); await shot("close")
	touch(true); await frames(4); touch(false); await frames(8); ok(thieves.gallery.is_empty() and thieves.thieves.is_empty(), "a tap, and they are shut out"); await shot("closed")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
