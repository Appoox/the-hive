# tools/draw_book.gd
# Takes the pictures for the small book in the pause (game/book/, data/book.json, DESIGN.md §11.5). For each page it sets a scene up in the real game and photographs
# it, so whoever has changed how something looks runs it again (ART.md), and then lets the editor import the pictures:
#
#   "$GODOT" --path . --resolution 1120x630 --fixed-fps 60 -s res://tools/draw_book.gd -- all
#
# Instead of `all` the names of some pages do, as they are in data/book.json. It needs a screen, and takes a few seconds for each. Nothing in the game uses it.
extends SceneTree

const VIEW := "res://game/nest_view/nest_view.tscn"
const PAGES := "res://data/book.json"
const TO := "res://game/pictures/book/%s.webp"
const QUALITY := 0.86
const SMALL := Vector2i(320, 180)
# What a ring around something looks like, in design pixels.
const RING_WIDTH := 8.0
const RING_EDGE := 5.0
# Up on a plant and in the air the game's own camera looks on. Its picture is taken as it is.
const AS_PLAYED := 0.0

var view: Node
var world: World
var nest: NestSim
var surface: SurfaceSim
var yours: Ant
var home := Vector2.ZERO  # where the entrance is, outside
# What gets a ring: where, in design pixels of the screen, and how large (z).
var _rings: Array[Vector3] = []
var _marks: Node2D
# Up on a plant the picture is so many times as close as the game's own view.
var _closer := 1.6


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var wanted := OS.get_cmdline_user_args()
	var pages: Array = JSON.parse_string(FileAccess.get_file_as_string(PAGES))["pages"]
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	_marks = Node2D.new()
	_marks.draw.connect(_draw_marks)
	layer.add_child(_marks)
	for page: Dictionary in pages:
		var id: String = page["id"]
		if not ("all" in wanted or id in wanted):
			continue
		if not has_method("_" + id):
			push_error("draw_book: there is no scene for the page %s." % id)
			continue
		await _begin(Choice.Ants.LEAF_CUTTERS if id in OF_CUTTERS else Choice.Ants.BOTH)
		await call("_" + id)
		print("draw_book: ", id)
	_put_small_ones_together(pages)
	quit()


# All pictures once more, small, on one sheet in the order of the pages, for the overview (Book.SMALL). Those that are missing leave their place empty.
func _put_small_ones_together(pages: Array) -> void:
	var rows := ceili(pages.size() / float(Book.SMALL_ACROSS))
	var sheet := Image.create(SMALL.x * Book.SMALL_ACROSS, SMALL.y * rows, false, Image.FORMAT_RGB8)
	for i in range(pages.size()):
		var picture := Image.load_from_file(ProjectSettings.globalize_path(TO % pages[i]["id"]))
		if picture == null:
			continue
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(SMALL.x, SMALL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, SMALL), Vector2i(SMALL.x * (i % Book.SMALL_ACROSS), SMALL.y * floori(i / float(Book.SMALL_ACROSS))))
	sheet.save_webp(ProjectSettings.globalize_path(Book.SMALL), true, QUALITY)


# Those that are about leaf-cutters, and about a queen alone.
const OF_CUTTERS: Array[String] = ["cutters", "sizes", "bit"]


# A new game in which nothing happens by itself.
func _begin(ants := Choice.Ants.BOTH) -> void:
	RenderingServer.render_loop_enabled = false  # Only the picture itself is drawn: that is what takes time.
	if view != null:
		view.queue_free()
		await _frames(4)
	_rings.clear()
	_closer = 1.6
	view = (load(VIEW) as PackedScene).instantiate()
	view.begins_at_once = true
	root.add_child(view)
	await _frames(12)
	if ants != Choice.Ants.BOTH:
		var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
		view._clear()
		view._start(tuning, JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/handmade_colony.json")), null, Choice.with(ants))
		await _frames(6)
	world = view._driver.world
	nest = world.nest
	surface = world.surface
	yours = world.find_ant(world.possessed_id)
	home = surface.entrances[0].place
	world.raids().next_in = 1e9
	world.weather().next_in = 1e9
	world.thieves().next_in = 1e9
	world.climbing().fetchers = 0.0
	world.cutting().helpers = 0.0
	world._foraging.scout_chance = 0.0
	world._hauling.haul_chance = 0.0
	world.aphids().guards = 0.0
	world.aphids().hunters_every = 0.0
	world.roof().builders = 0.0
	world.paving()._until_look = 1e9
	world.daytime.hour = 0.3
	for ant in nest.ants:
		ant.reserve = ant.full_reserve
	view._hud.visible = false
	view._show_tools(false)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


# --- Setting up -------------------------------------------------------------------------------------

# Puts an ant on the floor of the nest below this place, facing left or right, with something in its jaws.
func _put(ant: Ant, at: Vector2, faces := 1, carries := Ant.Carried.NOTHING, kind := Crumb.Kind.SUNFLOWER_SEED) -> void:
	if ant.scene_id != nest.id:
		world.come_in(ant)
	world.movement().place(ant, nest.terrain, nest.floor_below(at))
	ant.facing_sign = faces
	ant.heading = 0.0 if faces > 0 else PI
	ant.carried = carries
	ant.load_kind = kind
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
	ant.rest_left = 100.0


# Puts an ant down outside.
func _put_out(ant: Ant, at: Vector2, bearing := 0.0, carries := Ant.Carried.NOTHING, kind := Crumb.Kind.SUNFLOWER_SEED) -> void:
	if ant.scene_id == nest.id:
		ant.entrance_id = 0
		world.go_out(ant)
	ant.position = at
	ant.bearing = bearing
	ant.wanted_bearing = bearing
	ant.carried = carries
	ant.load_kind = kind


# Nothing stands or lies within so many tiles of a place outside.
func _clear(place: Vector2, reach: float) -> void:
	for stone in surface.obstacles.duplicate():
		if stone.distance_to(place) < reach + 1.0:
			surface.obstacles.erase(stone)
	surface._note_all_tiles()
	for plant in surface.plants.all.duplicate():
		if plant.place.distance_to(place) < reach:
			surface.plants.all.erase(plant)
	surface.plants.changes += 1
	for things: Array in [surface.sources, surface.drops, surface.insects]:
		for thing: Variant in things.duplicate():
			if thing.position.distance_to(place) < reach:
				things.erase(thing)
	surface.litter.lying.assign(surface.litter.lying.filter(func(stick: Litter.Stick) -> bool: return stick.place.distance_to(place) >= reach))
	surface.litter.stick_changes += 1


func _others(count: int, caste := Ant.Caste.WORKER) -> Array[Ant]:
	var found: Array[Ant] = []
	for ant in nest.ants + surface.ants:
		if ant != yours and ant.caste == caste and found.size() < count:
			found.append(ant)
	return found


# Everybody else is somewhere that is not in the picture.
func _away(but: Array[Ant] = []) -> void:
	for ant: Ant in nest.ants.duplicate():
		if ant != yours and not ant in but:
			nest.ants.erase(ant)


func _larva(growth: float, at: Vector2, pieces := 0) -> Colony.Larva:
	var larva := Colony.Larva.new(900 + world.colony.larvae.size())
	larva.growth = growth
	larva.fed_for = 40.0
	larva.grows_for = 40.0
	larva.pieces = pieces
	larva.place = nest.floor_below(at)
	larva.yours_for = 1e6
	world.colony.larvae.append(larva)
	return larva


# The highest chamber of the nest: where its floor is, and how far that goes.
func _top_chamber() -> Vector3:
	var top: Digging.Chamber = nest.layout.chambers[0]
	for chamber in nest.layout.chambers:
		if chamber.floor_y < top.floor_y:
			top = chamber
	var there := nest.floor_below(top.middle())
	var ends := nest.floor_ends(there)
	return Vector3(ends.x, ends.y, there.y)


func _act(frames := 4) -> void:
	view._driver.act(true)
	await _frames(frames)
	view._driver.act(false)
	await _frames(3)


func _until(is_so: Callable, most: int) -> void:
	for i in range(most):
		if is_so.call():
			return
		await process_frame


# --- The picture ----------------------------------------------------------------------------------------

# Looks at a place, in tiles, so many times as close as at 1x. `rings` are places in tiles, with a radius in tiles. With AS_PLAYED it takes what the game shows.
# While the view tips over from the nest to the ground outside one sees both. That is what a few pictures are for: `is_tipping`.
func _photograph(id: String, scene_id := SceneSim.SceneId.NEST, at := Vector2.ZERO, zoom := AS_PLAYED, rings: Array[Vector3] = [], is_tipping := false) -> void:
	if zoom != AS_PLAYED:
		if not is_tipping:
			view._stop_tipping()
			view._show_scene(scene_id)
			await _frames(16)
		view._camera.is_following = false
		view._camera.zoom = Vector2.ONE * zoom
		view._camera.position = at * view._tile_size
		await _frames(2)
		view._camera.position = at * view._tile_size
		view._cover_view()
	view._fade.color.a = 0.0
	if view._tipping is Leaning:
		root.content_scale_factor = _closer
		await _frames(30)
	RenderingServer.render_loop_enabled = true
	await _frames(3)
	var to_screen := root.get_canvas_transform()
	for ring in rings:
		var middle: Vector2 = to_screen * (Vector2(ring.x, ring.y) * view._tile_size)
		_rings.append(Vector3(middle.x, middle.y, ring.z * view._tile_size * zoom))
	_marks.queue_redraw()
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TO.get_base_dir()))
	root.get_texture().get_image().save_webp(ProjectSettings.globalize_path(TO % id), true, QUALITY)
	_say_how_to_import(TO % id)
	_rings.clear()
	_marks.queue_redraw()
	root.content_scale_factor = 1.0


# Small in the app, and with smaller copies of itself so that it does not flicker when it is drawn small. A picture that the editor has imported before keeps what is set there.
func _say_how_to_import(path: String) -> void:
	if FileAccess.file_exists(path + ".import"):
		return
	var file := FileAccess.open(path + ".import", FileAccess.WRITE)
	file.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=%s\nmipmaps/generate=true\n" % [path, QUALITY])


func _draw_marks() -> void:
	for ring in _rings:
		for part: Array in [[RING_WIDTH + RING_EDGE * 2.0, Color(0.1, 0.07, 0.05, 0.55)], [RING_WIDTH, TouchControl.TEXT_COLOUR]]:
			_marks.draw_arc(Vector2(ring.x, ring.y), ring.z, 0.0, TAU, 64, part[1], part[0], true)


# --- In the nest ----------------------------------------------------------------------------------------

func _food() -> void:
	world.colony.food = 230.0
	nest.share_out(230.0)
	var heap := nest.floor_below(nest.stores[0].place)
	var some := _others(3)
	_away(some)
	_put(yours, heap + Vector2(-1.9, -0.2), 1, Ant.Carried.FOOD, Crumb.Kind.NUT)
	_put(some[0], heap + Vector2(1.8, -0.2), -1)
	_put(some[1], heap + Vector2(4.4, -0.2), -1, Ant.Carried.FOOD, Crumb.Kind.BERRY)
	_put(some[2], heap + Vector2(3.1, -0.2), -1, Ant.Carried.FOOD)
	await _frames(24)
	await _photograph("food", nest.id, heap + Vector2(0.0, -1.0), 6.6)


func _larvae() -> void:
	world.colony.larvae.clear()
	var there := nest.floor_below(nest.nursery)
	var some := _others(2)
	_away(some)
	for i in range(6):
		_larva([20.0, 95.0, 130.0, 175.0, 155.0, 250.0][i], there + Vector2(-2.6 + i * 1.05, -0.2))
	_put(yours, there + Vector2(-1.0, -0.2), 1, Ant.Carried.MEAT)
	_put(some[0], there + Vector2(2.0, -0.2), -1, Ant.Carried.MEAT)
	nest.queen.place = there + Vector2(40.0, 0.0)
	await _frames(24)
	await _photograph("larvae", nest.id, there + Vector2(-0.1, -0.9), 7.6)


func _queen() -> void:
	world.colony.larvae.clear()
	var queen := nest.queen
	var some := _others(2)
	_away(some)
	queen.settle_at(nest.floor_below(queen.home), nest)
	queen.facing = -1.0
	queen.side = -1.0
	_put(yours, queen.place + Vector2(-1.9, -0.2), 1, Ant.Carried.MEAT)
	_put(some[0], queen.place + Vector2(1.7, -0.2), -1)
	_larva(6.0, queen.place + Vector2(1.15, -0.1))
	_larva(12.0, queen.place + Vector2(-3.0, -0.1))
	view._queen_renderer.queue_redraw()
	await _frames(4)
	await _photograph("queen", nest.id, queen.place + Vector2(-0.6, -0.9), 7.4)


# The player goes on as the queen, here in a chamber where she has laid some eggs.
func _as_queen() -> void:
	world.colony.larvae.clear()
	nest.plots.clear()
	var some := _others(2)
	var there := _top_chamber()
	_away(some)
	await _be_queen(Vector2(there.x + 4.2, there.z - 0.2), 1.0)
	nest.ants.erase(yours)
	for i in range(5):
		_larva([3.0, 7.0, 11.0, 16.0, 22.0][i], Vector2(there.x + 1.5 + i * 0.36, there.z - 0.2))
	_put(some[0], Vector2(there.x + 6.4, there.z - 0.2), -1, Ant.Carried.MEAT)
	await _frames(20)
	view._driver.speed = 0
	await _photograph("as_queen", nest.id, Vector2(there.x + 3.9, there.z - 1.0), 7.4)


# From now on the player is the queen, who stands here on the floor, as large as this share of one that has filled out.
func _be_queen(at: Vector2, filled_out: float) -> void:
	nest.queen.filled_out = filled_out
	view._driver.input = TickInput.new()
	world.go_on_as(nest.queen.as_ant())
	await _until(func() -> bool: return nest.queen.walker != null and nest.queen.is_led(), 60)
	var she := nest.queen.walker
	_put(she, at, 1)
	await _frames(6)


# A garden of so many tufts here, each of them full to this share, and nothing else that grows in the nest.
func _plot(at: Vector2, tufts: int, full := 0.9) -> Garden.Plot:
	nest.plots.clear()
	world.garden().mould_every = 1e9
	world.garden().tenders = 0
	world.garden().begin_with(nest.floor_below(at), tufts, nest)
	for tuft in nest.plots[0].tufts:
		tuft.fungus = world.garden().tuft_holds * full
		tuft.pulp = 0.4
	return nest.plots[0]


# A piece out of a hazel leaf, as an ant carries it.
func _leaf(size := 0.4, length := 1.1) -> Cutting.Snippet:
	var piece := Cutting.Snippet.new()
	piece.is_half_moon = true
	piece.species = Plant.Species.HAZEL
	piece.part = Limbs.Part.LEAF
	piece.year = 1.2
	piece.length = length
	piece.moon = Vector3(0.5, 1.0, size)
	return piece


func _with_leaf(ant: Ant, size := 0.4) -> void:
	ant.carried = Ant.Carried.SNIPPET
	ant.snippet = _leaf(size)


# The middle of the highest chamber, on its floor. There is room for a garden.
func _bed() -> Vector2:
	var there := _top_chamber()
	return Vector2((there.x + there.y) / 2.0, there.z)


func _cutters() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	var some := _others(2)
	var tiny := _others(1, Ant.Caste.GARDENER)
	_away([some[0], some[1], tiny[0]])
	_plot(there + Vector2(1.6, -0.2), 7)
	world.garden().lay_leaf(_leaf(), nest.plots[0], nest)
	_put(yours, there + Vector2(-2.6, -0.2), 1)
	_with_leaf(yours)
	_put(some[0], there + Vector2(-0.9, -0.2), 1)
	_with_leaf(some[0], 0.34)
	_put(tiny[0], nest.plots[0].tufts[2].place + Vector2(0.0, -0.2), -1)
	await _frames(24)
	await _photograph("cutters", nest.id, there + Vector2(0.0, -0.9), 7.0)


func _garden() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	var some := _others(1)
	_away(some)
	_plot(there + Vector2(-1.5, -0.2), 7)
	_put(yours, there + Vector2(0.75, -0.2), 1, Ant.Carried.FUNGUS)
	_larva(170.0, there + Vector2(1.75, -0.2))
	_larva(110.0, there + Vector2(2.75, -0.2))
	_put(some[0], nest.plots[0].tufts[1].place + Vector2(0.0, -0.2), -1)
	await _frames(24)
	await _photograph("garden", nest.id, there + Vector2(0.0, -0.9), 7.4)


func _leaves() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	var some := _others(1)
	_away(some)
	var plot := _plot(there + Vector2(0.9, -0.2), 6)
	world.garden().lay_leaf(_leaf(0.34), plot, nest)
	_put(yours, plot.tufts[1].place + Vector2(0.1, -0.2), 1)
	_with_leaf(yours, 0.42)
	_put(some[0], there + Vector2(-2.7, -0.2), 1)
	_with_leaf(some[0], 0.36)
	await _frames(24)
	await _photograph("leaves", nest.id, there + Vector2(-0.4, -1.0), 7.4)


func _chewing() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	_away()
	var plot := _plot(there + Vector2(0.0, -0.2), 7, 0.62)
	for i in range(3):
		world.garden().lay_leaf(_leaf([0.44, 0.36, 0.4][i]), plot, nest)
	plot.leaves[0].chewed = 0.45
	_put(yours, plot.leaves[0].place + Vector2(-0.5, -0.2), 1)
	await _frames(24)
	var leaf := plot.leaves[0]
	await _photograph("chewing", nest.id, there + Vector2(0.0, -0.8), 9.0, [Vector3(leaf.place.x, leaf.place.y - 0.3, 0.62)])


func _mould() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	var some := _others(1)
	_away(some)
	var plot := _plot(there + Vector2(0.0, -0.2), 8)
	plot.tufts[2].mould = 0.95
	plot.tufts[3].mould = 0.6
	plot.tufts[4].mould = 0.3
	_put(yours, plot.tufts[2].place + Vector2(-0.25, -0.2), 1)
	_put(some[0], there + Vector2(3.1, -0.2), 1, Ant.Carried.WASTE)
	some[0].piece = Waste.Piece.new(Waste.Of.MOULD, some[0].position)
	await _frames(24)
	await _photograph("mould", nest.id, there + Vector2(0.2, -0.8), 8.6, [Vector3(plot.tufts[3].place.x - 0.15, plot.tufts[3].place.y - 0.25, 0.8)])


func _new_garden() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	_away()
	nest.plots.clear()
	_put(yours, there + Vector2(0.0, -0.2), 1)
	await _frames(4)
	for i in range(2):
		yours.carried = Ant.Carried.FUNGUS
		await _frames(4)
		await _act()
	_put(yours, there + Vector2(-1.25, -0.2), 1, Ant.Carried.FUNGUS)
	await _frames(40)
	await _photograph("new_garden", nest.id, there + Vector2(-0.3, -1.0), 7.4, [Vector3(nest.plots[0].place.x, there.y - 0.2, 0.85)])


# The three sizes of leaf-cutters beside each other, in front of their garden.
func _sizes() -> void:
	world.colony.larvae.clear()
	var there := _bed()
	var some := _others(1)
	var tiny := _others(1, Ant.Caste.GARDENER)
	var soldier := _others(1, Ant.Caste.SOLDIER)
	_away([some[0], tiny[0], soldier[0]])
	_plot(there + Vector2(-2.3, -0.2), 5)
	yours.scene_id = nest.id
	_put(yours, nest.granary)
	nest.ants.erase(yours)
	world.possessed_id = some[0].id
	_put(tiny[0], there + Vector2(-0.75, -0.2), 1)
	_put(some[0], there + Vector2(0.55, -0.2), 1)
	_put(soldier[0], there + Vector2(2.25, -0.2), 1)
	await _frames(24)
	await _photograph("sizes", nest.id, there + Vector2(0.0, -0.9), 7.8)


func _helping() -> void:
	world.colony.larvae.clear()
	var there := nest.floor_below(nest.nursery)
	var soldiers := _others(2, Ant.Caste.SOLDIER)
	_away(soldiers)
	nest.queen.place = there + Vector2(40.0, 0.0)
	_larva(150.0, there + Vector2(-0.9, -0.2))
	_larva(110.0, there + Vector2(0.25, -0.2))
	_larva(180.0, there + Vector2(2.6, -0.2))
	_put(soldiers[0], there + Vector2(-2.2, -0.2), 1, Ant.Carried.MEAT)
	_put(yours, there + Vector2(1.45, -0.2), 1)
	_put(soldiers[1], there + Vector2(4.2, -0.2), -1, Ant.Carried.FOOD, Crumb.Kind.NUT)
	await _frames(12)
	await _photograph("helping", nest.id, there + Vector2(0.6, -0.9), 7.0)


func _store() -> void:
	var there := _top_chamber()
	var middle := (there.x + there.y) / 2.0
	var some := _others(2)
	_away(some)
	nest.stores.append(NestSim.Store.new(Vector2(middle, there.z - 0.4)))
	nest.stores[1].food = 20.0
	nest.stores[1].yours = 2
	nest.stores[1].tidy(2)
	_put(yours, Vector2(middle - 1.4, there.z - 0.2), 1, Ant.Carried.FOOD, Crumb.Kind.NUT)
	await _frames(3)
	await _photograph("store", nest.id, Vector2(middle - 0.3, there.z - 1.0), 7.0, [Vector3(middle, there.z - 0.3, 0.75)])


func _nursery() -> void:
	world.colony.larvae.clear()
	var there := _top_chamber()
	var middle := (there.x + there.y) / 2.0
	_away()
	var carried := _larva(150.0, Vector2(middle, there.z - 0.2))
	_larva(120.0, Vector2(middle - 0.2, there.z - 0.2))
	_larva(165.0, Vector2(middle + 0.75, there.z - 0.2))
	_put(yours, Vector2(middle - 1.5, there.z - 0.2), 1)
	world.brood().take(yours, carried)
	await _frames(3)
	await _photograph("nursery", nest.id, Vector2(middle - 0.3, there.z - 1.0), 7.0, [Vector3(middle + 0.27, there.z - 0.3, 0.95)])


func _raise() -> void:
	world.colony.larvae.clear()
	var there := nest.floor_below(nest.nursery)
	_away()
	nest.queen.place = there + Vector2(40.0, 0.0)
	_larva(150.0, there + Vector2(-2.2, -0.2))
	_larva(170.0, there + Vector2(0.35, -0.2), 4)
	_larva(140.0, there + Vector2(2.0, -0.2))
	_put(yours, there + Vector2(-0.85, -0.2), 1, Ant.Carried.MEAT)
	await _frames(4)
	await _photograph("raise", nest.id, there + Vector2(0.0, -0.9), 8.2, [Vector3(there.x + 0.35, there.y - 0.3, 0.75)])


func _dig() -> void:
	var there := _top_chamber()
	_away()
	_put(yours, Vector2(there.y - 1.6, there.z - 0.2), 1)
	await _frames(4)
	var dig := TickInput.new(Vector2.ZERO, true, Vector2(0.5, 0.86))
	dig.strokes = TickInput.STEADILY
	view._driver.input = dig
	await _frames(200)
	await _photograph("dig", nest.id, yours.position + Vector2(-0.6, -0.7), 7.0)


func _closing() -> void:
	_away()
	var entrance := nest.entrances[0]
	for i in range(24):
		world.movement().place(yours, nest.terrain, Vector2(entrance.x + (0.6 if i % 2 == 0 else -0.6), 6.0 + 0.3 * i))
		await _frames(4)
		if world.deed() == Handling.Deed.CLOSE_TUNNEL:
			break
	var plug: Closing.Plug = null
	for i in range(24):
		plug = world.closing().plug_in_shaft(entrance, 6.2 + 0.25 * i, world)
		if plug != null:
			break
	world.movement().place(yours, nest.terrain, plug.middle + Vector2(0.7, 1.7))
	world.closing().close(plug, world)
	await _frames(20)
	await _photograph("closing", nest.id, plug.middle + Vector2(0.4, 0.6), 6.6, [Vector3(plug.middle.x, plug.middle.y, 1.5)])


# A shaft four tiles wide, away from the rest of the nest: where its left wall is, half way down.
func _wide_shaft() -> Vector2:
	for y in range(40):
		for x in range(17):
			nest.terrain.hollow_out(Vector2(39.4 + 3.2 * x / 16.0, 4.6 + y * 0.34), 0.4)
	world._digging.dig_chance = 0.0
	return Vector2(39.0, 9.7)


# What is being built from this wall outward has got so far, as a share.
func _site(from: Vector2, is_fill: bool, share: float) -> void:
	var site := Walling.Site.new()
	site.root = from
	site.across = Vector2.RIGHT
	site.width = 4.0
	site.is_fill = is_fill
	site.is_begun = true
	nest.sites.append(site)
	var open := world.walling()._still_open(site, nest.terrain)
	nest.terrain.fill_cells(open.slice(0, roundi(open.size() * share)))
	view._terrain_renderer.rebuild()


func _on_wall(ant: Ant, at: Vector2, goes_down: bool, carries := Ant.Carried.NOTHING) -> void:
	if ant.scene_id != nest.id:
		world.come_in(ant)
	world.movement().place(ant, nest.terrain, at)
	var along := Vector2(-ant.normal.y, ant.normal.x)
	ant.facing_sign = 1 if (along.y > 0.0) == goes_down else -1
	ant.heading = 0.0 if ant.facing_sign > 0 else PI
	ant.carried = carries
	ant.load_cells = 60 if carries == Ant.Carried.SPOIL else 0
	ant.state = Ant.State.IDLE
	ant.stride_left = 0.0
	ant.rest_left = 100.0


func _walls() -> void:
	var there := _wide_shaft()
	var some := _others(2)
	_away(some)
	_site(there, false, 0.75)
	_on_wall(yours, there + Vector2(1.6, -0.9), true, Ant.Carried.SPOIL)
	_on_wall(some[0], there + Vector2(0.0, 1.9), false, Ant.Carried.SPOIL)
	_on_wall(some[1], there + Vector2(4.0, -1.6), true)
	await _frames(24)
	await _photograph("walls", nest.id, there + Vector2(1.7, 0.1), 6.6)


func _filling() -> void:
	var there := _wide_shaft()
	var some := _others(2)
	_away(some)
	_site(there, true, 0.72)
	_on_wall(yours, there + Vector2(1.6, -0.9), true, Ant.Carried.SPOIL)
	_on_wall(some[0], there + Vector2(0.0, -2.2), true, Ant.Carried.SPOIL)
	_on_wall(some[1], there + Vector2(4.0, 1.9), false)
	await _frames(24)
	await _photograph("filling", nest.id, there + Vector2(1.7, -0.2), 6.6)


func _soldier() -> void:
	var there := _top_chamber()
	var some := _others(2)
	var soldier: Ant = _others(1, Ant.Caste.SOLDIER)[0]
	_away([some[0], some[1], soldier])
	_put(some[0], Vector2(there.x + 2.0, there.z - 0.2), 1)
	_put(some[1], Vector2(there.x + 6.0, there.z - 0.2), -1)
	_put(yours, Vector2(there.x + 5.0, there.z - 0.2), -1)
	_put(soldier, Vector2(there.x + 3.5, there.z - 0.2), 1)
	world.possessed_id = soldier.id
	await _frames(4)
	await _photograph("soldier", nest.id, soldier.position + Vector2(0.4, -0.7), 8.0)


func _thieves() -> void:
	var thieves := world.thieves()
	_away()
	world.colony.larvae.clear()
	for i in range(6):
		var larva := _larva(120.0 + i * 8.0, nest.nursery)
		world.brood().put_to_bed(larva, world.colony, nest)
	nest.queen.place = nest.queen.home
	thieves.next_in = 0.0
	await _frames(8)
	thieves.dug = thieves._length() - 0.5
	_put(yours, nest.nursery + Vector2(1.0, -0.2), -1)
	await _until(func() -> bool: return thieves.thieves.any(func(one: Thieves.Thief) -> bool: return one.larva != null and one.is_leaving), 2400)
	await _frames(20)
	var hole := thieves.mouth()
	await _until(func() -> bool: return thieves.thieves.filter(func(one: Thieves.Thief) -> bool: return one.larva != null and one.body.position.distance_to(hole) < 2.4).size() > 0, 600)
	view._driver.speed = 0
	var thief: Thieves.Thief = thieves.nearest(hole, 9.0)
	var around: Array[Vector3] = [Vector3(thief.body.position.x, thief.body.position.y - 0.1, 0.55)]
	await _photograph("thieves", nest.id, hole + Vector2(signf(nest.nursery.x - hole.x) * 1.5, -0.5), 11.0, around)


func _water() -> void:
	var there := nest.floor_below(nest.nursery)
	world.weather().seeps = 0.0
	world.colony.larvae.clear()
	var some := _others(4)
	_away(some)
	for i in range(4):
		_put(some[i], nest.nursery + Vector2(-0.6 + i * 0.55, 0.0))
	_put(yours, nest.nursery + Vector2(3.4, 0.0))
	for i in range(8):
		_larva(40.0 + i * 12.0, nest.nursery + Vector2(-1.0 + i * 0.45, 0.0)).yours_for = 0.0
	nest.terrain.water = Water.new(nest.terrain.width * nest.terrain.height)
	for i in range(4000):
		if nest.terrain.is_wet(nest.terrain.cell_at(there - Vector2(0.0, 0.88))):
			break
		nest.terrain.water.run_in(nest.terrain, nest.entrances[0], 0.2)
		nest.terrain.water.let_rest(nest.terrain)
	nest.terrain.water.changes += 1
	await _frames(330)
	await _photograph("water", nest.id, there + Vector2(0.4, -0.9), 7.4)


func _aphid_eggs() -> void:
	var there := nest.floor_below(nest.nursery)
	world.daytime.days = 2
	world.colony.larvae.clear()
	nest.queen.place = there + Vector2(40.0, 0.0)
	var some := _others(1)
	_away(some)
	_larva(110.0, there + Vector2(-2.3, -0.2))
	_larva(160.0, there + Vector2(-1.2, -0.2))
	var heap := Aphids.Heap.new()
	heap.place = there + Vector2(0.6, 0.0)
	heap.eggs = 18
	heap.is_dark = true
	nest.egg_heaps.append(heap)
	_put(yours, there + Vector2(-0.5, -0.2), 1)
	_put(some[0], there + Vector2(2.0, -0.2), -1, Ant.Carried.APHID_EGGS)
	some[0].load_eggs = 4
	some[0].is_load_dark = true
	await _frames(4)
	await _photograph("aphid_eggs", nest.id, there + Vector2(0.0, -0.8), 8.2, [Vector3(there.x + 0.6, there.y - 0.15, 0.7)])


func _clay() -> void:
	_away()
	var deep := Vector2(nest.layout.shaft[-1].x, 27.0)
	for step in range(9):
		var cells := nest.terrain.apply_bite(deep + Vector2(-2.4 + step * 0.6, 0.0), 0.62, 1e6)
		nest.terrain.clear_spoil(cells)
	view._terrain_renderer.rebuild()
	world.movement().place(yours, nest.terrain, deep + Vector2(0.0, 0.5))
	yours.carried = Ant.Carried.SPOIL
	yours.load_cells = 90
	yours.load_clay = 90
	await _frames(8)
	view._driver.input = TickInput.new(Vector2(1.0, 0.0))
	view._driver.act(true)
	await _frames(60)
	await _photograph("clay", nest.id, yours.position + Vector2(-0.6, -0.4), 7.0)
	view._driver.act(false)


func _fresh() -> void:
	var store := nest.stores[0]
	world.colony.food = 170.0
	nest.share_out(170.0)
	var kinds: Array[int] = [Crumb.Kind.BERRY, Crumb.Kind.MUSHROOM, Crumb.Kind.BREAD, Crumb.Kind.STRAWBERRY, Crumb.Kind.RASPBERRY]
	for i in range(store.kinds.size()):
		store.kinds[i] = kinds[i % kinds.size()]
	var heap := nest.floor_below(store.place)
	_away()
	_put(yours, heap + Vector2(-1.8, -0.2), 1, Ant.Carried.FOOD, Crumb.Kind.STRAWBERRY)
	await _frames(4)
	await _photograph("fresh", nest.id, heap + Vector2(-0.2, -0.8), 8.0)


func _buried() -> void:
	_away()
	var find := Remains.new(Remains.Of.SEEDS, 7, Vector2(nest.entrances[0].x + 12.0, 20.0), 14, 1e9)
	find.kind = Crumb.Kind.WHEAT
	nest.buried.append(find)
	# A tunnel that comes close to them.
	for step in range(9):
		nest.terrain.clear_spoil(nest.terrain.apply_bite(find.position + Vector2(-6.2 + step * 0.6, 0.15), 0.62, 1e6))
	view._terrain_renderer.rebuild()
	world.movement().place(yours, nest.terrain, find.position + Vector2(-1.9, 0.7))
	yours.facing_sign = 1
	yours.heading = 0.0
	await _frames(8)
	await _photograph("buried", nest.id, find.position + Vector2(-1.4, -0.1), 7.2, [Vector3(find.position.x, find.position.y, 0.8)])


func _autumn() -> void:
	world.seasons().skipped = 2
	world.colony.food = 260.0
	nest.share_out(260.0)
	var heap := nest.floor_below(nest.stores[0].place)
	var some := _others(4)
	_away(some)
	_put(yours, heap + Vector2(-1.6, -0.2), 1)
	yours.fat = 9.0
	for i in range(4):
		_put(some[i], heap + Vector2([1.7, 3.0, 4.3, 5.6][i], -0.2), -1)
		some[i].fat = [10.0, 10.0, 6.0, 3.0][i]
	await _frames(6)
	await _photograph("autumn", nest.id, heap + Vector2(0.7, -0.9), 7.2)


func _winter() -> void:
	world.seasons().skipped = 3
	world.daytime.hour = 0.4
	world.frost().is_on = false
	for ant in nest.ants + surface.ants:
		ant.fat = 9.0
	view._driver.input = TickInput.away()
	await _until(func() -> bool: return yours.scene_id == nest.id and yours.position.distance_to(nest.nursery) < 3.0, 2400)
	await _frames(400)
	view._shade.color.a = view.rest_colour.a * 0.5
	var there := nest.floor_below(nest.nursery)
	await _photograph("winter", nest.id, there + Vector2(0.6, -1.0), 6.4)


func _cold() -> void:
	_away()
	world.daytime.days = 3
	world.seasons().snow = 1.0
	world.frost().closes_after = 1e9
	view._driver.speed = 10
	await _frames(500)
	view._driver.speed = 1
	var there := _top_chamber()
	world.colony.larvae.clear()
	_larva(150.0, Vector2(there.x + 3.4, there.z - 0.2)).frozen_for = 20.0
	_larva(120.0, Vector2(there.x + 4.4, there.z - 0.2)).frozen_for = 20.0
	_put(yours, Vector2(there.x + 2.4, there.z - 0.2), 1)
	await _frames(8)
	await _photograph("cold", nest.id, Vector2(there.x + 2.2, there.z - 1.4), 5.8)


# --- Outside --------------------------------------------------------------------------------------------

func _trail() -> void:
	var from := home + Vector2(8.5, -2.6)
	_clear(home + Vector2(4.0, -1.0), 7.0)
	var source := SurfaceSim.FoodSource.new()
	source.position = from
	source.kind = Crumb.Kind.SUNFLOWER_SEED
	source.crumbs = 12
	source.full = 12
	surface.sources.append(source)
	var way := func(share: float) -> Vector2:
		return from.lerp(home, share) + Vector2(0.0, sin(share * PI) * 1.1)
	for i in range(60):
		surface.forage_scent.lay(way.call(i / 59.0), 1.6)
	var some := _others(4)
	_away(some)
	for i in range(4):
		var share: float = [0.2, 0.44, 0.6, 0.84][i]
		var ahead: Vector2 = way.call(share + 0.02) - way.call(share)
		_put_out(some[i], way.call(share), ahead.angle() if i % 2 == 0 else (-ahead).angle(), Ant.Carried.FOOD if i % 2 == 0 else Ant.Carried.NOTHING)
		some[i].state = Ant.State.RETURNING if i % 2 == 0 else Ant.State.FORAGING
	var ahead_of_yours: Vector2 = way.call(0.34) - way.call(0.32)
	_put_out(yours, way.call(0.32), ahead_of_yours.angle(), Ant.Carried.FOOD)
	some[1].position = way.call(0.52)
	some[2].position = way.call(0.68)
	view._show_scent_plainly(true)
	await _frames(6)
	await _photograph("trail", surface.id, home + Vector2(4.0, -0.9), 5.0)


func _dirt() -> void:
	_clear(home, 6.0)
	_away()
	_put_out(yours, home + Vector2(-4.7, 0.9), 0.0, Ant.Carried.SPOIL)
	yours.load_cells = 60
	for i in range(26):
		var place := home + Vector2.from_angle(i * 2.4) * (2.5 + 0.05 * i)
		surface.earth.pour(place, 0.35, surface.entrances)
	await _frames(8)
	await _photograph("dirt", surface.id, home + Vector2(-0.6, 0.1), 5.2)


# One of the other colony, that stands there and does nothing by itself.
func _stranger(at: Vector2, bearing: float) -> Ant:
	var theirs: World = view._driver.rivals().world
	var ant := theirs._add_colony_ant(Ant.Caste.WORKER, theirs.nest.granary)
	ant.age = ant.life * 0.4
	ant.entrance_id = 0
	theirs.go_out(ant)
	ant.position = at
	ant.bearing = bearing
	ant.wanted_bearing = bearing
	ant.busy_left = 1e6
	return ant


func _rivals() -> void:
	var rivals: Rivals = view._driver.rivals()
	var hole := rivals.world.surface.entrances[0].place
	rivals.world._foraging.scout_chance = 0.0
	rivals.brawl.smelled_from = 0.01
	_clear(hole + Vector2(-4.0, 0.0), 6.0)
	_away()
	_stranger(hole + Vector2(-2.7, 0.2), PI - 0.3)
	_stranger(hole + Vector2(-0.6, 2.2), 2.0)
	_stranger(hole + Vector2(1.9, -0.6), -0.6)
	_put_out(yours, hole + Vector2(-4.2, 0.7), -0.25)
	await _frames(40)
	await _photograph("rivals", surface.id, hole + Vector2(-1.9, 0.5), 6.2)


# In their nest, with a larva in the jaws, and one of them has just noticed.
func _theft() -> void:
	var rivals: Rivals = view._driver.rivals()
	var theirs := rivals.world
	var entrance := theirs.surface.entrances[0]
	entrance.roof.clear()
	entrance.lid = 0.0
	theirs.nest.queen.stroll_speed = 0.0
	theirs._foraging.scout_chance = 0.0
	for ant: Ant in theirs.nest.ants.duplicate():
		theirs.nest.ants.erase(ant)
	_away()
	_put_out(yours, entrance.place + Vector2(-entrance.radius - 0.2, 0.0), 0.0)
	view._driver.input = TickInput.new(Vector2.RIGHT)
	await _until(func() -> bool: return yours.is_abroad, 200)
	view._driver.input = TickInput.new()
	var larva: Colony.Larva = theirs.colony.larvae.filter(func(one: Colony.Larva) -> bool: return theirs.colony.stage_of(one) == Colony.Stage.LARVA and not one.is_carried)[0]
	var there := theirs.nest.floor_below(larva.place)
	var side := -1.0 if theirs.nest.floor_ends(there).x < there.x - 3.0 else 1.0
	rivals.brawl.smelled_from = 0.01
	theirs.movement().place(yours, theirs.nest.terrain, there + Vector2(side * 0.9, -0.2))
	theirs.brood().take(yours, larva)
	yours.facing_sign = int(side)
	yours.heading = 0.0 if side > 0.0 else PI
	var other := theirs._add_colony_ant(Ant.Caste.WORKER, there + Vector2(-side * 0.7, -0.2))
	other.age = other.life * 0.4
	other.rest_left = 1e6
	other.facing_sign = int(side)
	other.heading = yours.heading
	while view._tipping != null:
		await process_frame
	await _frames(30)
	await _photograph("theft", nest.id, there + Vector2(0.0, -0.9), 7.4)


# Five of yours behind it, on their way over the meadow.
func _row() -> void:
	var there := home + Vector2(9.0, 7.0)
	_clear(there, 7.0)
	_away()
	_put_out(yours, there + Vector2(2.6, -0.9), -0.32)
	yours.digging = false
	for i in range(5):
		var one := world._add_colony_ant(Ant.Caste.SOLDIER if i in [1, 3] else Ant.Caste.WORKER, nest.granary)
		one.age = one.life * 0.3
		world.leading().take_along(one, yours)
		_put_out(one, there + Vector2(1.45 - i * 1.15, -0.62 + 0.13 * i * i * 0.55), -0.32 + 0.12 * i)
	await _frames(4)
	await _photograph("row", surface.id, there + Vector2(-0.2, -0.1), 6.4)


# At their hole, which is half full of earth already.
func _shut() -> void:
	var theirs: World = view._driver.rivals().world
	var entrance := theirs.surface.entrances[0]
	entrance.roof.clear()
	entrance.lid = 0.0
	theirs._foraging.scout_chance = 0.0
	theirs.surface.ants.clear()
	_away()
	_put_out(yours, entrance.place + Vector2(-entrance.radius - 0.55, 0.0), 0.0)
	entrance.filled = 0.42
	await _frames(12)
	yours.digging = true
	await _photograph("shut", surface.id, entrance.place + Vector2(-0.5, 0.1), 7.4)


# Their scout on your hill, among some of yours.
# One of yours, who looks at their hill from a distance.
func _patrol() -> void:
	var theirs: World = view._driver.rivals().world
	var entrance := theirs.surface.entrances[0]
	entrance.roof.clear()
	entrance.lid = 0.0
	theirs._foraging.scout_chance = 0.0
	_clear(entrance.place + Vector2(-4.0, 1.0), 7.0)
	var some := _others(1)
	_away(some)
	_put_out(yours, entrance.place + Vector2(-20.0, 6.0))  # The view goes where that one is, so it has to be outside too.
	_put_out(some[0], entrance.place + Vector2(-5.5, 1.3), -0.25)
	some[0].state = Ant.State.ERRAND  # Whoever has that state stays where it is.
	for there: Vector3 in [Vector3(-1.5, -1.5, 0.5), Vector3(-1.9, 1.3, -2.2), Vector3(0.9, 1.9, 2.4)]:
		_stranger(entrance.place + Vector2(there.x, there.y), there.z).state = Ant.State.ERRAND
	await _frames(30)
	await _photograph("patrol", surface.id, entrance.place + Vector2(-2.6, 0.2), 7.4, [Vector3(some[0].position.x, some[0].position.y, 1.05)])


func _scout() -> void:
	var rivals: Rivals = view._driver.rivals()
	_clear(home + Vector2(2.0, 1.0), 6.0)
	rivals.brawl.brawls_from = 0.0
	rivals.brawl.smelled_from = 0.01
	var some := _others(3)
	_away(some)
	_put_out(yours, home + Vector2(-0.4, 2.0), -0.3)
	_put_out(some[0], home + Vector2(1.6, -1.6), 2.2)
	_put_out(some[1], home + Vector2(4.4, 2.3), 2.6)
	_put_out(some[2], home + Vector2(-2.0, -0.9), 0.4)
	for one in some:
		one.state = Ant.State.ERRAND  # Whoever has that state stays where it is.
	var scout := _stranger(home + Vector2(2.9, 0.7), 2.7)
	view._ant_renderers[1].smelled_from = 4.0
	await _frames(40)
	await _photograph("scout", surface.id, home + Vector2(1.2, 0.5), 6.6, [Vector3(scout.position.x, scout.position.y, 1.05)])
	for one in some:
		one.state = Ant.State.IDLE


# On their hill, in a row round the hole.
func _raid() -> void:
	var rivals: Rivals = view._driver.rivals()
	var theirs := rivals.world
	var entrance := theirs.surface.entrances[0]
	entrance.roof.clear()
	entrance.lid = 0.0
	theirs._foraging.scout_chance = 0.0
	theirs.surface.ants.clear()
	_away()
	_put_out(yours, entrance.place + Vector2(-4.4, 1.6), 0.0)
	var all: Array[Ant] = []
	for i in range(7):
		var one := theirs._add_colony_ant(Ant.Caste.SOLDIER if i % 3 == 1 else Ant.Caste.WORKER, theirs.nest.granary)
		one.age = one.life * 0.4
		theirs.go_out(one)
		var turn := 2.5 - i * 0.36
		one.position = entrance.place + Vector2.from_angle(turn) * 3.1
		one.bearing = turn + PI / 2.0 + 0.15
		one.state = Ant.State.ERRAND
		all.append(one)
	await _frames(4)
	await _photograph("raid", surface.id, entrance.place + Vector2(-0.6, 0.9), 6.4)


func _border() -> void:
	var border: Border = view._driver.rivals().border
	var there := home.lerp(view._driver.rivals().world.surface.entrances[0].place, 0.5)
	_clear(there, 7.0)
	_away()
	_put_out(yours, there + Vector2(-2.4, 0.6), 0.1)
	border.win(there + Vector2(3.0, 4.0), true, 0.45)
	border.win(there + Vector2(-3.0, -9.0), false, 0.45)
	view._show_scent_plainly(true)
	await _frames(30)
	await _photograph("border", surface.id, there + Vector2(2.2, 0.2), 5.0)


func _held() -> void:
	var there := home + Vector2(14.0, 3.0)
	_clear(there, 6.0)
	_away()
	var rivals: Rivals = view._driver.rivals()
	rivals.brawl.worker_bite = 0.0
	var other := _stranger(there + Vector2(0.9, 0.0), PI)
	_put_out(yours, there, 0.5)
	other.busy_left = 0.0
	other.state = Ant.State.BRAWLING
	other.foe_id = yours.id
	await _frames(40)
	await _photograph("held", surface.id, there + Vector2(0.45, 0.1), 10.0)


func _insect() -> void:
	var there := home + Vector2(9.0, 1.0)
	_clear(there, 5.0)
	var beetle := Insect.new(91, Insect.Kind.BEETLE, there, 30, 0.7)
	surface.insects.append(beetle)
	var some := _others(3)
	_away(some)
	for i in range(3):
		_put_out(some[i], there + Vector2.from_angle(i * 2.1 + 0.4) * 1.5, i * 2.1 + 0.4 + PI)
		some[i].state = Ant.State.FORAGING
		some[i].search_left = 1e6
	await _frames(60)
	_put_out(yours, beetle.position + Vector2(-0.2, 1.3), -PI / 2.0)
	await _frames(8)
	await _act()
	view._driver.input = TickInput.new(Vector2.LEFT)
	await _frames(70)
	await _photograph("insect", surface.id, beetle.position + Vector2(-0.2, 0.0), 6.2)


func _sweet() -> void:
	var there := home + Vector2(9.0, 1.0)
	_clear(there, 4.0)
	var drop := SurfaceSim.FoodSource.new()
	drop.position = there
	drop.crumbs = 14
	drop.full = 14
	surface.drops.append(drop)
	var some := _others(2)
	_away(some)
	for i in range(2):
		_put_out(some[i], there + Vector2.from_angle(i * 1.9 - 0.7) * 1.05, i * 1.9 - 0.7 + PI)
		some[i].drinks_left = 1e3
		some[i].busy_left = 1e3
	_put_out(yours, there + Vector2(-1.0, 0.25), -0.2)
	yours.crop = 0.0
	await _frames(6)
	await _act()
	await _frames(30)
	await _photograph("sweet", surface.id, there + Vector2(-0.1, 0.1), 8.0)


func _worm() -> void:
	_clear(home, 7.0)
	world.raids().comes = true
	view._driver.speed = 10
	view._driver.send_worm()
	await _until(func() -> bool:
		var coming := world.raids().worm
		return coming != null and coming.head.scene_id == surface.id and coming.head.position.distance_to(home) < 5.0, 4000)
	view._driver.speed = 1
	var worm := world.raids().worm
	var soldiers := _others(3, Ant.Caste.SOLDIER)
	for i in range(soldiers.size()):
		var at := home + (worm.head.position - home).normalized().rotated(-0.5 + 0.5 * i) * 2.6
		_put_out(soldiers[i], at, (worm.head.position - at).angle())
	_put_out(yours, home + Vector2(-1.8, 1.6), PI * 0.75)
	await _frames(12)
	await _photograph("worm", surface.id, (worm.head.position + home) / 2.0, 5.0, [], true)


func _rain() -> void:
	_clear(home + Vector2(9.0, 2.0), 4.0)
	_away()
	_put_out(yours, home + Vector2(9.0, 2.0), PI + 0.2)
	world.weather().begin(world, world._rng)
	view._driver.speed = 2
	await _frames(500)
	view._driver.speed = 1
	yours.position = home + Vector2(9.0, 2.0)
	await _frames(30)
	await _photograph("rain", surface.id, yours.position + Vector2(-0.6, -0.4), 6.4)


func _night() -> void:
	world.daytime.hour = 0.86
	var from := home + Vector2(9.0, 2.0)
	_clear(from, 3.0)
	_away()
	for i in range(70):
		surface.forage_scent.lay(home + Vector2(i * 0.24, 1.0 + sin(i * 0.12) * 0.9), 1.6)
	_put_out(yours, home + Vector2(7.6, 1.7), PI)
	view._stop_tipping()
	view._show_scene(surface.id)
	view._camera.jump()
	await _frames(40)
	await _photograph("night", surface.id)


func _stones() -> void:
	_clear(home, 6.0)
	_away()
	surface.pebbles.clear()
	var paving := world.paving()
	_put_out(yours, home + Vector2(0.0, 4.0), -PI / 2.0)
	for i in range(34):
		var place := paving.bare_place(surface.entrances[0], surface)
		if place == Vector2.INF:
			break
		yours.position = place
		yours.carried = Ant.Carried.PEBBLE
		paving.let_go(yours, world)
	var last := paving.bare_place(surface.entrances[0], surface)
	last = last if last != Vector2.INF else home + Vector2(2.0, 1.6)
	var outward := (last - home).normalized()
	_put_out(yours, last + outward * 0.9, (-outward).angle(), Ant.Carried.PEBBLE)
	await _frames(100)
	await _photograph("stones", surface.id, home, 6.0)


func _resin() -> void:
	var wound: Resin.Wound = null
	for one in surface.wounds:
		if one.is_open() and (wound == null or absf(one.place.y - surface.size.y / 2.0) < absf(wound.place.y - surface.size.y / 2.0)):
			wound = one
	_away()
	wound.by = Resin.By.BRANCH
	wound.drop = 1.0
	var beside := surface.beside_trunks(wound.place, 0.0)
	_put_out(yours, beside + (beside - wound.place).normalized() * 0.2, (wound.place - beside).angle())
	view._stop_tipping()
	view._show_scene(surface.id)
	view._camera.jump()
	await _frames(60)
	await _photograph("resin", surface.id)


func _roof() -> void:
	_clear(home, 6.0)
	_away()
	var entrance := surface.entrances[0]
	for number in range(Roof.PIECES):
		if number % 9 != 4:
			world.roof().lay(entrance, number, [Roof.Of.NEEDLES, Roof.Of.NEEDLES, Roof.Of.LEAF][number % 3], surface)
	_put_out(yours, home + Vector2(2.7, 1.7), PI + 0.55, Ant.Carried.NEEDLES)
	await _frames(60)
	await _photograph("roof", surface.id, home, 6.0)


func _litter() -> void:
	world.daytime.days = 2
	var there := home + Vector2(9.0, 2.0)
	_clear(there, 4.0)
	_away()
	for y in range(-4, 5):
		for x in range(-7, 8):
			var tile := surface.litter._tile(there + Vector2(x, y))
			if tile >= 0:
				surface.litter.leaves[tile] = 0.0 if y == 0 else 0.75 + 0.25 * sin(x * 3.1 + y * 1.7)
	surface.litter.leaf_changes += 1
	_put_out(yours, there + Vector2(-0.6, 0.45), 0.5, Ant.Carried.LEAF)
	await _frames(20)
	await _photograph("litter", surface.id, there, 6.0)


func _waste() -> void:
	var there := home + Vector2(9.0, -3.0)
	_clear(there, 4.0)
	_away()
	var waste := world.waste()
	waste.tidiers = 0.0
	waste.heap = there
	for i in range(18):
		waste.add([Waste.Of.HUSK, Waste.Of.HUSK, Waste.Of.BAD_FOOD, Waste.Of.SPROUT][i % 4], surface, there + Vector2.from_angle(i * 2.4) * 0.24 * sqrt(i), [Crumb.Kind.SUNFLOWER_SEED, Crumb.Kind.NUT, Crumb.Kind.BERRY, Crumb.Kind.NUT][i % 4]).age = 1000.0
	_put_out(yours, there + Vector2(-1.9, 0.5), -0.25, Ant.Carried.WASTE)
	yours.piece = Waste.Piece.new(Waste.Of.HUSK, there, Crumb.Kind.NUT)
	await _frames(20)
	await _photograph("waste", surface.id, there + Vector2(-0.4, 0.1), 7.4)


func _stiff() -> void:
	world.daytime.days = 3
	world.seasons().snow = 1.0
	var there := home + Vector2(7.0, 2.0)
	_clear(there, 4.0)
	var some := _others(1)
	_away(some)
	_put_out(some[0], there, 0.3)
	_put_out(yours, there + Vector2(-0.4, 0.0), PI)
	yours.warmth = 1.0
	await _frames(6)
	world.snow().get_stiff(some[0], world)
	await _frames(6)
	world.snow().take(yours, some[0], surface)
	view._driver.input = TickInput.new(Vector2.LEFT)
	await _frames(60)
	await _photograph("stiff", surface.id, yours.position + Vector2(-0.4, -0.2), 6.6)


func _snow() -> void:
	world.daytime.days = 3
	world.seasons().snow = 1.0
	var source := surface.sources[0]
	source.position = home + Vector2(7.0, 2.0)
	_clear(source.position + Vector2(0.01, 0.0), 0.0)
	source.kind = Crumb.Kind.NUT
	source.crumbs = 9
	source.full = 9
	source.is_buried = true
	_away()
	_put_out(yours, source.position + Vector2(-0.85, 0.0), 0.0)
	yours.warmth = 1.0
	await _frames(10)
	var dig := TickInput.new(Vector2.ZERO, true, Vector2.RIGHT)
	dig.strokes = 1
	view._driver.input = dig
	for i in range(4):
		view._driver.stroke()
		await _frames(24)
	view._driver.input = TickInput.new()
	await _frames(10)
	await _photograph("snow", surface.id, source.position + Vector2(-0.3, -0.1), 7.2)


func _messenger() -> void:
	var there := home + Vector2(9.0, 2.0)
	_clear(there, 4.0)
	var some := _others(1)
	_away(some)
	_put_out(yours, there, 0.4)
	_put_out(some[0], there + Vector2(-1.3, -0.7), 0.5)
	some[0].state = Ant.State.CALLING
	world.messenger().ant_id = some[0].id
	world.messenger().news = Messenger.News.ALARM
	await _frames(14)
	view._driver.speed = 0  # All is quiet at home, so with the next tick it would be over.
	world.messenger().told = Messenger.News.ALARM
	await _photograph("messenger", surface.id, there + Vector2(-0.6, -0.3), 7.4)


# Another nest on the same land, whose golden arrow the player's ant follows with something to eat, and somebody else with a larva.
func _second() -> void:
	var kin: Kin = view._driver.kin
	kin.commuting.is_on = false
	kin._found()
	await _frames(10)
	var there: Vector2 = kin.nests[0].surface.entrances[0].place
	var way := home.direction_to(there)
	var at := home + way * 12.0
	_clear(at, 5.0)
	var some := _others(1)
	_away(some)
	_put_out(yours, at, way.angle(), Ant.Carried.FOOD)
	var larva := _larva(200.0, nest.nursery)
	_put_out(some[0], at - way.rotated(0.35) * 2.6, way.angle())
	world.brood().take(some[0], larva)
	larva.scene_id = surface.id
	some[0].state = Ant.State.CARRYING_BROOD
	await _frames(14)
	view._driver.speed = 0
	await _photograph("second", surface.id, at - way * 0.6, 7.4, [Vector3(at.x + way.x * 0.98, at.y + way.y * 0.98, 0.34)])


# A hole that a worker has dug far from home, with three larvae at the bottom, and others who are coming in.
func _on_foot() -> void:
	var kin: Kin = view._driver.kin
	kin.commuting.is_on = false
	var place := Founding.nearest_room(home, surface)
	_clear(place, 4.0)
	var some := _others(2)
	_put_out(yours, place, 0.0)
	kin.introduce()
	kin._begin_nest(yours, world)
	await _frames(40)
	var first := world
	world = kin.nests[0]
	nest = world.nest
	var hole := nest.entrances[0]
	for one in some:
		first.go_out(one)
		kin._move(one, first, world, hole)
	var deep := nest.floor_below(Vector2(hole.x, 1.0))
	for i in range(3):
		_larva([190.0, 120.0, 230.0][i], Vector2(hole.x - 0.32 + i * 0.32, 1.0)).place.y -= 0.12 * (i % 2)
	world.movement().place(yours, nest.terrain, Vector2(hole.x - 0.5, deep.y - 1.0))
	world.movement().place(some[0], nest.terrain, Vector2(hole.x + 0.5, 0.7))
	some[0].facing_sign = -some[0].facing_sign if some[0].along().y < 0.0 else some[0].facing_sign
	await _frames(4)
	view._driver.speed = 0
	await _photograph("on_foot", nest.id, Vector2(hole.x, 1.0), 7.6)


func _faint() -> void:
	var there := home + Vector2(9.0, 2.0)
	_clear(there, 4.0)
	var some := _others(1)
	_away(some)
	_put_out(yours, there, 0.2)
	yours.full_reserve = 500.0
	yours.reserve = 20.0
	await _frames(20)
	await _photograph("faint", surface.id, there, 7.4)


# --- Up on plants, and in the air -------------------------------------------------------------------------

# A plant that is alone and full grown, with the player's ant on one of its limbs. The game's own view leans over to it.
func _climb(species: Plant.Species, seeds := 0) -> Plant:
	await _frames(6)  # Until the season is the one that was asked for.
	surface.obstacles.clear()
	surface._note_all_tiles()
	surface.plants.all.clear()
	_away()
	var plant := surface.plants.add(species, home + Vector2(9.0, 5.0))
	plant.grown = 1.0
	plant.leaves = 1.0
	plant.full = seeds
	plant.seeds = seeds
	plant.has_carried = seeds > 0
	surface.plants.changes += 1
	_put_out(yours, plant.place + Vector2(0.0, 1.5), -PI / 2.0)
	view._show_scene(surface.id)
	view._camera.jump()
	await _frames(20)
	return plant


func _perch(plant: Plant, limb: int, at: float, side := 1) -> void:
	yours.plant_id = plant.id
	yours.limb = limb
	yours.limb_at = at
	yours.limb_side = side
	yours.limb_way = 1
	yours.fall_speed = 0.0
	yours.position = plant.place
	await _frames(8)


func _plants() -> void:
	world.daytime.days = 2
	world.nectar().is_on = false
	world.aphids().is_on = false
	var plant: Plant = await _climb(Plant.Species.SUNFLOWER, 14)
	view._driver.input = TickInput.new(Vector2.UP)
	await _until(func() -> bool: return world.climbing().seed_near(yours, world) >= 0, 900)
	view._driver.input = TickInput.new()
	await _frames(70)
	if plant != null:
		await _photograph("plants", surface.id)


func _cutting() -> void:
	world.daytime.days = 1
	world.nectar().is_on = false
	world.aphids().is_on = false
	var plant: Plant = await _climb(Plant.Species.SUNFLOWER)
	var leaf: Limbs.Limb = null
	for one in world.climbing().limbs_of(plant, world).of_part(Limbs.Part.LEAF):
		if one.way_at(0.6).x > 0.75 and one.points[-1].z > 1.0 and (leaf == null or one.points[-1].z < leaf.points[-1].z):
			leaf = one
	await _perch(plant, leaf.id, 0.42)
	for i in range(2):
		await _frames(50)
		for step in range(14):
			view._driver.arc(PI / 12.0)
			await _frames(2)
		await _until(func() -> bool: return yours.carried == Ant.Carried.SNIPPET, 200)
		if i == 0:
			yours.carried = Ant.Carried.NOTHING
			yours.snippet = null
			await _perch(plant, leaf.id, 0.66)
	await _frames(12)
	await _photograph("cutting", surface.id)


func _nectar() -> void:
	world.daytime.days = 1
	world.aphids().is_on = false
	var plant: Plant = await _climb(Plant.Species.SUNFLOWER)
	await _frames(40)
	for i in range(plant.nectar.size()):
		plant.nectar[i] = 1.0
	view._driver.input = TickInput.new(Vector2.UP)
	yours.crop = 0.0
	await _until(func() -> bool: return world.nectar().near(yours, world) >= 0, 900)
	view._driver.input = TickInput.new()
	await _frames(60)
	await _photograph("nectar", surface.id)


# With a herd on it, and the player's ant beside that.
func _to_herd(count: float) -> Aphids.Herd:
	_closer = 1.25
	world.daytime.days = 1
	world.nectar().is_on = false
	world.aphids().wild = 0.0
	world.aphids().eaten = 0.0
	surface.herds.clear()
	var plant: Plant = await _climb(Plant.Species.SUNFLOWER)
	world.aphids()._join(plant, count, true, world)
	var herd := Aphids.herd_on(plant.id, surface)
	herd.ready = 6.0
	yours.crop = 0.0
	view._driver.input = TickInput.new(Vector2.UP)
	await _until(func() -> bool: return world.aphids().near(yours, world) != null, 900)
	view._driver.input = TickInput.new()
	await _frames(50)
	return herd


func _aphids() -> void:
	await _to_herd(12.0)
	await _act()
	await _frames(6)
	await _photograph("aphids", surface.id)


func _herding() -> void:
	var herd: Aphids.Herd = await _to_herd(10.0)
	world.aphids().take(yours, herd)
	await _frames(20)
	await _photograph("herding", surface.id)


func _ladybird() -> void:
	var herd: Aphids.Herd = await _to_herd(10.0)
	view._driver.input = TickInput.new(Vector2.DOWN)
	await _until(func() -> bool: return yours.limb_at < 0.16 or yours.plant_id < 0, 200)
	view._driver.input = TickInput.new()
	var bird := world.aphids().send_hunter(herd, surface.plants.all[0], false, world)
	await _until(func() -> bool: return bird.lands_in <= 0.0, 400)
	var larva := world.aphids().send_hunter(herd, surface.plants.all[0], true, world)
	await _until(func() -> bool: return larva.place.z > 1.25, 600)
	herd.count = 9.0
	await _photograph("ladybird", surface.id)


func _flight() -> void:
	world.daytime.days = 1
	view._driver.send_queen()
	await _until(func() -> bool: return world.swarming().offered(world) != null, 600)
	view._driver.fly()
	await _frames(10)
	var queen := world.find_ant(world.possessed_id)
	queen.mated = 1.0
	world.swarming().take_off(queen, world)
	world.swarming().bird_in = 1e9
	# Not too close to the edge of the ground, where the view would stop.
	queen.position = surface.size * Vector2(0.42, 0.45)
	view._driver.input = TickInput.new(Vector2(0.9, 0.4))
	await _frames(40)
	world.swarming().bird_in = 0.01
	await _until(func() -> bool: return world.swarming().bird != null and world.swarming().bird.position.distance_to(queen.position) < 8.0, 500)
	view._driver.speed = 0
	await _photograph("flight", surface.id, (queen.position + world.swarming().bird.position) / 2.0 + Vector2(0.0, -1.2), 3.6, [], true)


# A young queen in the air over her own land, with the golden arrow.
func _room() -> void:
	world.daytime.days = 1
	view._driver.send_queen()
	await _until(func() -> bool: return world.swarming().offered(world) != null, 600)
	view._driver.fly()
	await _frames(10)
	var queen := world.find_ant(world.possessed_id)
	queen.mated = 1.0
	world.swarming().take_off(queen, world)
	world.swarming().bird_in = 1e9
	queen.position = home + Vector2(4.0, 1.5)
	var to := Founding.nearest_room(queen.position, surface) - queen.position
	queen.bearing = to.angle()
	view._driver.input = TickInput.new(to.normalized() * 0.6)
	await _frames(44)
	view._driver.speed = 0
	await _photograph("room", surface.id, queen.position + Vector2(-1.6, -0.4), 3.8, [], true)


# A queen alone comes in over land where nobody lives.
func _arrival() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json"))
	tuning["sim"]["default_seed"] = 4
	view._clear()
	view._start(tuning, {}, Kin.begin_alone(tuning, Choice.without([Choice.Of.RIVALS])))
	await _frames(6)
	view._hud.visible = false
	view._show_tools(false)
	world = view._driver.world
	surface = world.surface
	world.swarming().bird_in = 1e9
	world.weather().next_in = 1e9
	var queen := world.find_ant(world.possessed_id)
	# Over a place with something to see: a plant and food close to each other.
	var best := surface.size / 2.0
	var most := 0
	for plant in surface.plants.all:
		var there := plant.place.clamp(Vector2(24.0, 16.0), surface.size - Vector2(24.0, 16.0))
		if surface.trunks.any(func(trunk: Trunk) -> bool: return not trunk.is_clear(there, 24.0)):
			continue  # Under a tree it is too dark for a picture.
		var things := surface.plants.all.filter(func(other: Plant) -> bool: return other.place.distance_to(there) < 9.0).size() + surface.sources.filter(func(source: SurfaceSim.FoodSource) -> bool: return source.crumbs > 0 and source.position.distance_to(there) < 9.0).size() * 3
		if things > most:
			most = things
			best = there
	queen.position = best + Vector2(-2.0, 1.0)
	queen.bearing = -0.5
	view._driver.input = TickInput.new(Vector2.from_angle(-0.5))
	await _frames(20)
	view._driver.speed = 0
	view._haze_left = 0.0
	view._haze.color.a = 0.0
	await _photograph("arrival", surface.id, queen.position + Vector2(1.0, -1.0), 3.4, [], true)


func _bit() -> void:
	var there := _top_chamber()
	var some := _others(1)  # Without anybody the colony would be at its end.
	_away(some)
	_put(some[0], nest.granary)
	world.colony.larvae.clear()
	nest.plots.clear()
	var middle := (there.x + there.y) / 2.0
	await _be_queen(Vector2(middle - 1.4, there.z - 0.2), 0.0)
	nest.ants.erase(yours)
	world.garden().begin_with(nest.floor_below(Vector2(middle + 0.7, there.z - 0.2)), 2, nest)
	nest.plots[0].tufts[0].fungus = 1.5
	nest.plots[0].tufts[1].fungus = 0.7
	await _frames(40)
	await _photograph("bit", nest.id, Vector2(middle, there.z - 1.0), 7.4, [Vector3(nest.plots[0].place.x, there.z - 0.25, 0.8)])


func _founding() -> void:
	var there := _top_chamber()
	var some := _others(1)  # Without anybody the colony would be at its end.
	_away(some)
	_put(some[0], nest.granary)
	world.colony.larvae.clear()
	nest.plots.clear()
	await _be_queen(Vector2(there.x + 3.4, there.z - 0.2), 0.0)
	nest.ants.erase(yours)
	for i in range(6):
		_larva([8.0, 14.0, 60.0, 120.0, 90.0, 20.0][i], Vector2(there.x + 4.6 + i * 0.5, there.z - 0.2))
	await _frames(6)
	await _photograph("founding", nest.id, Vector2(there.x + 4.4, there.z - 1.0), 7.0)
