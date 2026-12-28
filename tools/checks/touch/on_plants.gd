# Your ant up on plants, by touch: up a sunflower, out onto a leaf and round to its lower side, a ripe seed that is let fall, down again, and what the view does meanwhile. And that nothing of the leaning view is left afterwards. Then letting go: from below a leaf, and from the ceiling of a chamber. args: out=<dir>
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out != "": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func k() -> float: return root.get_visible_rect().size.y / root.size.y
func finger(index: int, pressed: bool, at: Vector2) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = at; Input.parse_input_event(e)
func on_button() -> Vector2: return view._deed_button.get_global_rect().get_center() / k()
func press_button(n := 5) -> void: finger(1, true, on_button()); await frames(n); finger(1, false, on_button()); await frames(6)
func says() -> String: return Handling.Deed.keys()[view._deed_button.shown_deed()] if view._deed_button.visible else "nothing"
# The thumb pulls `way` until this is so, or for so many frames at the most. Returns for how many. `each` is called on every frame.
func pull(way: Vector2, n: int, until := func() -> bool: return false, each := func() -> void: pass) -> int:
	var from := Vector2(root.size) * Vector2(0.25, 0.65); finger(0, true, from); await frames(2); var took := n
	for i in range(n):
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * minf(i * 12.0, 90.0); drag.relative = way * 12.0; Input.parse_input_event(drag); await frames(1); each.call()
		if until.call(): took = i; break
	finger(0, false, from + way * 90.0); await frames(3); return took
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(10)
	world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.climbing().fetchers = 0.0; var s := world.surface; var p := s.plants; s.obstacles.clear(); s._note_all_tiles(); s.litter.lying.clear(); p.all.clear(); p.changes += 1
	for source in s.sources: source.crumbs = 0
	var ant: Ant = view._driver.possessed_ant(); var home: Vector2 = s.entrances[0].place; world.daytime.days = 2; world.daytime.hour = 0.3; await frames(5)
	var plant := p.add(Plant.Species.SUNFLOWER, home + Vector2(9.0, 5.0)); plant.grown = 1.0; plant.leaves = 1.0; plant.full = 14; plant.seeds = 14; plant.has_carried = true
	ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); ant.position = plant.place + Vector2(0.0, 1.6); ant.bearing = -PI / 2.0; view._camera.jump(); await frames(20)
	ok(view._tipping == null, "on the ground one looks from above")
	print("--- up"); var seen := {"jump": 0.0, "at": Vector2.INF}; var watch := func() -> void:
		var drawn = view._climber_renderer.last_marked() if view._climber_renderer.last_marked() != null else view._ant_renderers[1].last_marked()
		if drawn == null: return
		var at: Vector2 = (view._tipping.seen(view._tipping._at) if view._tipping != null and view._tipping._is_known else drawn.pose.position) - view._camera.position / view._tile_size
		if seen["at"] != Vector2.INF: seen["jump"] = maxf(seen["jump"], at.distance_to(seen["at"]))
		seen["at"] = at
	await pull(Vector2.UP, 90, func() -> bool: return ant.plant_id >= 0 and ant.perch.z > 1.2, watch)
	ok(ant.plant_id == plant.id and ant.perch.z > 1.2, "pulled against the stem it climbs up", ant.perch); await frames(50); await shot("stem"); var leaning = view._tipping
	ok(leaning is Leaning and leaning.share == 0.0, "the view has leaned over"); ok(seen["jump"] < 0.35, "and the ant did not jump on the way", seen["jump"])
	ok(view._ant_renderers[1].last_marked() == null and view._climber_renderer.last_marked() != null, "it is drawn between the leaves")
	print("--- a leaf"); var limbs := world.climbing().limbs_of(plant, world); var leaf: Limbs.Limb = null
	for one in limbs.of_part(Limbs.Part.LEAF): if one.at > ant.limb_at + 0.05 and absf(one.way_at(0.5).x) > 0.75 and (leaf == null or one.at < leaf.at): leaf = one
	await pull(Vector2.UP, 90, func() -> bool: return ant.limb_at > leaf.at - 0.02); var side := Vector2(signf(leaf.way_at(0.5).x), 0.0); await pull(side, 40, func() -> bool: return ant.limb == leaf.id and ant.limb_at > 0.6)
	ok(ant.limb == leaf.id and ant.limb_side == 1, "to the side it goes out onto a leaf", [ant.limb, leaf.id]); await frames(10); await shot("leaf")
	await pull(Vector2.DOWN, 30, func() -> bool: return ant.limb_side == -1); await frames(20); await shot("below"); ok(ant.limb == leaf.id and ant.limb_side == -1 and ant.perch_up.z < 0.0, "pulled down it goes round to the lower side", ant.perch_up)
	await pull(-side, 90, func() -> bool: return ant.limb == 0); ok(ant.limb == 0, "and back to the stem", ant.limb)
	print("--- a seed"); await pull(Vector2.UP, 150, func() -> bool: return world.climbing().seed_near(ant, world) >= 0); await frames(4)
	ok(says() == "TAKE_FOOD" and view._deed_button.visible, "near the ripe disc the button offers a seed", [says(), ant.perch.z]); await shot("seed"); await press_button()
	ok(ant.carried == Ant.Carried.FOOD and plant.seeds == 13, "a tap takes it", plant.seeds); ok(says() == "PUT_DOWN_FOOD", "another would let it fall", says()); finger(1, true, on_button()); await frames(5); finger(1, false, on_button()); await frames(3)
	ok(view._fall_renderer._falls.size() == 1 and s.loose_crumbs.size() == 1, "one sees it fall", view._fall_renderer._falls.size()); await shot("falls"); await frames(40); ok(view._fall_renderer._falls.is_empty(), "and it lies below"); await shot("lies")
	print("--- down"); seen["jump"] = 0.0; seen["at"] = Vector2.INF; await pull(Vector2.DOWN, 300, func() -> bool: return ant.plant_id < 0 and ant.position.y > plant.place.y + 1.0, watch); ok(ant.plant_id == -1 and ant.position.y > plant.place.y + 0.8, "down the stem it gets to the ground", ant.position - plant.place)
	ok(seen["jump"] < 0.45, "without a jump", seen["jump"]); await frames(60); await shot("ground"); ok(view._tipping == null and not view._sky.visible, "and one looks from above again")
	var layer: Node2D = view._layers[1]; ok(layer.transform == Transform2D.IDENTITY and view._clipped.is_empty() and view._plant_renderer.leaning == null, "nothing of it is left"); ok(view._ant_renderers[1].last_marked() != null, "the ant is drawn below the leaves again")
	print("--- letting go"); ant.position = plant.place + Vector2(0.0, 1.4); ant.bearing = -PI / 2.0; ant.wanted_bearing = ant.bearing; await frames(4); await pull(Vector2.UP, 90, func() -> bool: return ant.plant_id >= 0 and ant.limb_at > leaf.at - 0.02); await pull(side, 40, func() -> bool: return ant.limb == leaf.id and ant.limb_at > 0.5); await frames(60)
	ok(ant.limb == leaf.id, "out on the leaf once more", ant.limb); var highest := ant.perch.z; seen["jump"] = 0.0; seen["at"] = Vector2.INF; var took := await pull(Vector2.DOWN, 120, func() -> bool: return ant.fall_speed > 0.0); ok(ant.fall_speed > 0.0, "pulled down for longer it lets go", took); await frames(9); await shot("falling")
	ok(ant.plant_id >= 0 and ant.perch.z < highest - 0.15, "one sees it fall", ant.perch.z); await frames(40); ok(ant.plant_id == -1, "and it lands"); await shot("landed"); await frames(60)
	world.come_in(ant); ant.is_steered = true; view._show_scene(0); var nest := world.nest; var hall: Vector2 = nest.stores[0].place; world.movement().place(ant, nest.terrain, Surface.first_hit(nest.terrain, hall + Vector2(0.0, -0.6), Vector2.UP, 12.0)["point"]); await frames(20); view._camera.jump(); await frames(4); var from := ant.position; await shot("ceiling")
	ok(ant.normal.y > 0.8, "in the nest it hangs from the ceiling of a chamber", [ant.position, ant.normal]); took = await pull(Vector2.DOWN, 120, func() -> bool: return ant.crossing); await frames(5); await shot("drops"); await frames(60)
	ok(ant.position.y > from.y + 1.0 and ant.normal.y < -0.5, "pulled down it drops to the floor", ant.position - from); await shot("floor")
	print("--- nectar"); world.go_out(ant); view._show_scene(1); world.daytime.days = 1; world.daytime.hour = 0.3; var sweet := p.add(Plant.Species.SUNFLOWER, home + Vector2(-9.0, 5.0)); sweet.grown = 1.0; sweet.leaves = 1.0; await frames(80); sweet.nectar.fill(1.0); ant.crop = 0.0; ant.carried = Ant.Carried.NOTHING; ant.plant_id = sweet.id; ant.limb = 0; ant.limb_at = 0.85; ant.limb_side = 1; ant.fall_speed = 0.0; ant.position = sweet.place; await frames(50)
	var has := 0; for at: Vector3 in world.climbing().limbs_of(sweet, world).nectaries: has += 1 if at.x >= 0.0 else 0  # One with a leaf less has a drop less.
	ok(has >= 3 and view._plant_renderer._drawn[sweet.id].shape.drops.size() == has, "one sees its drops of nectar", [has, view._plant_renderer._drawn[sweet.id].shape.drops.size()]); ok(says() == "DRINK", "and the button offers the one below the blossom", says()); await shot("nectar"); await press_button(); ok(ant.has_drunk and minf(sweet.nectar[0], sweet.nectar[1]) < 0.2, "a tap drinks it", sweet.nectar); await frames(30); await shot("drunk"); ok(view._plant_renderer._drawn[sweet.id].shape.drops.size() == has - 1, "and it is gone")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
