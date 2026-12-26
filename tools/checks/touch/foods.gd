# The three kinds of food by touch (DESIGN.md §8.8): drinking, biting a piece off an insect, pulling it
# along with others, the larder, and an insect that falls into the nest. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void: if out != "": await frames(2); root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func press() -> void:
	for pressed: bool in [true, false]:
		var e := InputEventScreenTouch.new(); e.index = 1; e.pressed = pressed; e.position = (view._deed_button.global_position + view._deed_button.size / 2.0) * root.size.y / root.get_visible_rect().size.y
		Input.parse_input_event(e); await frames(5)
# A thumb that drags this way, or lets go for Vector2.ZERO.
func thumb(way: Vector2) -> void:
	var from := Vector2(root.size) * Vector2(0.25, 0.6)
	if way == Vector2.ZERO:
		var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = false; e.position = from; Input.parse_input_event(e); return
	var down := InputEventScreenTouch.new(); down.index = 0; down.pressed = true; down.position = from; Input.parse_input_event(down); await frames(1)
	var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = from + way * 200.0; Input.parse_input_event(drag)
func insect(place: Vector2, kind: Insect.Kind, pieces: int, share: float) -> Insect:
	var one := Insect.new(90 + world.surface.insects.size(), kind, place, pieces, share); world.surface.insects.append(one); return one
func helpers(count: int, place: Vector2) -> void:
	for other: Ant in world.nest.ants.duplicate():
		if count > 0 and other.id != world.possessed_id and other.caste == Ant.Caste.WORKER:
			other.entrance_id = 0; other.state = Ant.State.FORAGING; other.carried = Ant.Carried.NOTHING; world.go_out(other); other.position = place + Vector2.from_angle(count * 1.4 + 0.5) * 1.2; other.search_left = 1e6; count -= 1
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	await process_frame
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20)
	world = view._driver.world; world.raids().next_in = 1e9; var surface := world.surface; var ant := world.find_ant(world.possessed_id); var home := surface.entrances[0].place; var numbers = view._colony_numbers
	surface.insects.clear(); surface.drops.clear(); surface.sources.clear(); world.foods().insect_count = 0; world.foods().drop_count = 0
	for stone in surface.obstacles.duplicate(): if stone.distance_to(home + Vector2(11.0, 0.0)) < 12.0: surface.obstacles.erase(stone)
	surface._obstacle_near.fill(-1); for i in range(surface.obstacles.size()): surface._note_tiles(i)
	print("--- a drop"); ok(numbers.has_foods and numbers._said[9] == world.colony.pieces_stored() and numbers._said[9] > 0, "the top shows the pieces of meat", numbers._said[9])
	var drop := SurfaceSim.FoodSource.new(); drop.position = home + Vector2(14.0, -1.0); drop.crumbs = 2; surface.drops.append(drop); world.nest.ants.erase(ant); ant.entrance_id = 0; world.go_out(ant); ant.position = drop.position + Vector2(-0.6, 0.6); ant.crop = 0.0; ant.reserve = ant.full_reserve; view._camera.jump(); await frames(10)
	ok(view._deed_button.shown_deed() == Handling.Deed.DRINK and view._deed_button.visible, "beside a drop the button shows one"); await shot("drop")
	await press(); await frames(20); ok(ant.has_drunk and drop.crumbs == 1 and ant.crop > 0.0, "a tap, and it drinks", [ant.crop, drop.crumbs]); await shot("drinks")
	drop.position += Vector2(40.0, 0.0); await frames(40); await shot("leaf_blown_away")
	print("--- for the others"); var crops: int = numbers._said[16]; ok(crops >= 2, "the top counts what all have in their crops", crops); world.surface.ants.erase(ant); var hall := world.nest.floor_below(world.nest.stores[0].place + Vector2(-1.6, 0.0)); world._enter_nest(ant, hall)
	var k := 0
	for other in world.nest.ants:
		if other != ant: other.crop = 0.0; other.reserve = other.full_reserve; other.state = Ant.State.IDLE; other.rest_left = 100.0; world.movement().place(other, world.nest.terrain, hall + Vector2(1.2 + 0.4 * k, -0.1)); k += 1
	view._show_scene(0); view._camera.jump(); await frames(6); await shot("home_full"); var most := 0
	for i in range(24): await frames(10); most = maxi(most, world.nest.ants.filter(func(one): return one.state == Ant.State.COMING_TO_DRINK or one.share_left > 0.0).size()); if i in [4, 9, 14]: await shot("sips%d" % i)
	ok(most >= 2, "at home others come to it", most); await frames(200); ok(ant.crop < 0.6 * world.sharing().sip(world), "until its crop is empty", ant.crop); ok(world.nest.ants.filter(func(one): return one != ant and one.crop > 0.0).size() >= 3, "and they have some of it"); await shot("shared")
	ant.crop = 2.0 * world.colony.food_per_crumb(); ant.has_brought = true
	for other in world.nest.ants: if other != ant: other.refuses_for = 60.0; other.crop = 0.0
	var queen := world.nest.queen; queen.place = queen.home; world.movement().place(ant, world.nest.terrain, queen.home + Vector2(-3.2, -0.1)); queen.reserve = queen.lasts * 0.4; view._camera.jump(); await frames(240)
	ok(view._deed_button.shown_deed() == Handling.Deed.GIVE_SIP and view._deed_button._taker == Sharing.Taker.QUEEN, "beside the queen the button gives her a sip", view._deed_button.shown_deed()); await shot("queen_sip"); await press(); ok(world.nest.queen.reserve > world.nest.queen.lasts * 0.8, "a tap, and she has had some", world.nest.queen.reserve / world.nest.queen.lasts)
	for other in world.nest.ants: other.busy_left = 0.0; other.share_left = 0.0
	ant.crop = 0.0; ant.has_brought = false; world.nest.ants.erase(ant); ant.entrance_id = 0; world.go_out(ant); view._show_scene(1); view._camera.jump(); await frames(4)
	print("--- an insect"); var beetle := insect(home + Vector2(12.0, 0.5), Insect.Kind.BEETLE, 30, 0.6); ant.position = beetle.position + Vector2(-0.2, 1.3); await frames(10)
	ok(view._deed_button.shown_deed() == Handling.Deed.TAKE_MEAT, "alone at one that is too heavy: a piece of it", view._deed_button.shown_deed()); await press(); ok(ant.carried == Ant.Carried.MEAT and beetle.pieces == 29 and numbers._said[3] == Ant.Carried.MEAT, "a tap, and it has one in its jaws"); await shot("piece")
	ant.carried = Ant.Carried.NOTHING; helpers(3, beetle.position); await frames(40); ok(beetle.holders == 3, "three others have come and pull", beetle.holders); ant.position = beetle.position + Vector2(-0.2, 1.3); await frames(8)
	ok(view._deed_button.shown_deed() == Handling.Deed.TAKE_HOLD, "now it can take hold as well", view._deed_button.shown_deed()); await press(); ok(ant.insect_id == beetle.id and beetle.holders == 4, "and does")
	var before := beetle.position; await thumb(Vector2.DOWN); await frames(80); await shot("pulls"); ok(beetle.position.y > before.y + 0.3, "it goes where the thumb points", beetle.position - before); await thumb(Vector2.ZERO)
	ok(view._deed_button.shown_deed() == Handling.Deed.LET_GO, "the button lets go again"); await press(); ok(ant.insect_id < 0, "a tap, and it is free")
	print("--- into the nest"); surface.insects.clear(); var small := insect(home + Vector2(2.0, 0.0), Insect.Kind.FLY, 8, 0.0); helpers(4, small.position); await frames(200)
	surface.ants.erase(ant); ant.carried = Ant.Carried.NOTHING; world._enter_nest(ant, world.foods().larder_of(world.nest).place + Vector2(-0.8, -0.3)); view._camera.jump(); await frames(60)
	ok(surface.insects.is_empty() and world.nest.remains.any(func(body: Remains) -> bool: return body.of == Remains.Of.INSECT and body.falls == 0.0 and body.position.y > 3.0), "a small one falls in, and comes to lie on a floor")
	for body in world.nest.remains: if body.of == Remains.Of.INSECT: ant.position = body.position + Vector2(-1.5, -0.1); view._camera.jump(); await shot("fallen_in")
	world.nest.remains.clear(); world._movement.place(ant, world.nest.terrain, world.foods().larder_of(world.nest).place + Vector2(-0.6, -0.3)); for other in world.nest.ants: if other != ant: other.position = Vector2(34.0, 5.3); other.rest_left = 100.0; other.state = Ant.State.IDLE
	for larva in world.colony.larvae: larva.fed_for = 1000.0; larva.grows_for = 1000.0
	world.nest.queen.place.x -= 5.0; ant.carried = Ant.Carried.MEAT; view._camera.jump(); await frames(6); var had := world.colony.pieces_stored(); ok(view._deed_button.shown_deed() == Handling.Deed.STORE_MEAT, "beside the brood is the larder", view._deed_button.shown_deed()); await shot("larder")
	await press(); ok(ant.carried == Ant.Carried.NOTHING and world.colony.pieces_stored() == had + 1 and numbers._said[9] == had + 1, "a tap, and the piece lies there", [had, world.colony.pieces_stored()])
	world.colony.meat = 0.0; for larder in world.nest.larders: larder.food = 0.0
	await frames(6); ok(numbers._said[9] == 0, "none left, and the number turns amber"); await shot("no_meat")
	print("%d checks, %d failed" % [checks, failed]); quit(failed)
