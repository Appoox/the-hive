# The small book: new pages that come by themselves, the book that flies to the pause button, opening it in the pause, turning pages, the overview, closing it, and what is remembered. args: out=<dir> for pictures
extends SceneTree
var checks := 0; var failed := 0; var out := ""; var view; var world: World
func ok(yes: bool, what: String, seen = "") -> void:
	checks += 1; failed += 0 if yes else 1
	print("%s  %s%s" % ["ok  " if yes else "FAIL", what, "" if str(seen) == "" else "   [%s]" % str(seen)])
func frames(n: int) -> void: for i in range(n): await process_frame
func shot(name: String) -> void:
	if out != "": RenderingServer.render_loop_enabled = true; await frames(4); root.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false
func k() -> float: return root.size.y / root.get_visible_rect().size.y
func touch(pressed: bool, pos: Vector2, index := 3) -> void: var e := InputEventScreenTouch.new(); e.index = index; e.pressed = pressed; e.position = pos * k(); Input.parse_input_event(e)
func tap(at: Vector2) -> void: touch(true, at); await frames(4); touch(false, at); await frames(20)
func swipe(from: Vector2, way: Vector2) -> void:
	touch(true, from); await frames(2)
	for i in range(1, 6): var e := InputEventScreenDrag.new(); e.index = 3; e.position = (from + way * i / 5.0) * k(); Input.parse_input_event(e); await frames(1)
	touch(false, from + way); await frames(20)
func until(is_so: Callable, most: int) -> bool:
	for i in range(most):
		if is_so.call(): return true
		await process_frame
	return is_so.call()
func begin() -> void:
	if view != null: view.queue_free(); await frames(4)
	view = load("res://game/nest_view/nest_view.tscn").instantiate(); view.begins_at_once = true; root.add_child(view); await frames(20); world = view._driver.world; world.raids().next_in = 1e9; world.weather().next_in = 1e9; world.thieves().next_in = 1e9; view._build_book(); view._fit_view(); await frames(4)
func _initialize() -> void: run()
func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("out="): out = a.trim_prefix("out=")
	if FileAccess.file_exists(Book.MEMORY): DirAccess.remove_absolute(Book.MEMORY)
	await process_frame; RenderingServer.render_loop_enabled = false; await begin(); var book: Book = view._book
	print("--- the pages"); ok(book.pages.size() >= 40 and book.met().is_empty(), "many pages, and none of them is there yet", book.pages.size())
	var wrong := []; for page in book.pages: if page.text.length() > 135 or page.text.count(". ") > 2 or book.picture_of(page) == null: wrong.append(page.id)
	ok(wrong.is_empty(), "each has a picture and a short text", wrong); var small: Texture2D = load(Book.SMALL); ok(small != null and small.get_width() == 320 * Book.SMALL_ACROSS and small.get_height() == 180 * ceili(book.pages.size() / float(Book.SMALL_ACROSS)), "and there is a small picture of each", small.get_size() if small != null else null)
	await tap(view._pause_button.get_global_rect().get_center()); ok(view._driver.speed == 0 and not view._book_button.visible, "in a pause there is no book as long as it is empty"); await tap(view._pause_button.get_global_rect().get_center())
	print("--- the first ones"); ok(await until(func() -> bool: return book.met().size() == 1, 60 * 12), "after a few seconds there is a page", book.met().map(func(page): return page.id)); await frames(40); await shot("1_flies"); ok(view._new_page._flown >= 0.0, "a small book flies up"); await frames(80)
	ok(view._pause_button.news == 1, "and the pause button says that there is a new one", view._pause_button.news); await shot("2_news"); await frames(200); ok(book.met().size() == 1, "the next one takes its time")
	ok(await until(func() -> bool: return book.met().size() >= 2, 60 * 90), "but it comes", book.met().map(func(page): return page.id)); await frames(120)
	print("--- something is met"); var met := func(id: String) -> bool: return book.pages.any(func(page): return page.id == id and page.is_met)
	ok(not met.call("aphids") and not met.call("winter"), "nothing is given away"); world.seasons().skipped = 3; world.daytime.hour = 0.3
	ok(await until(func() -> bool: return met.call("winter"), 60 * 40), "in winter there is the page on the winter"); await frames(120)
	print("--- opening it"); await tap(view._pause_button.get_global_rect().get_center()); ok(view._book_button.visible and view._book_button.news == book.unread(), "in the pause there is the book", view._book_button.news); await shot("3_pause")
	var new_before := book.unread(); await tap(view._book_button.get_global_rect().get_center()); var open: BookView = view._book_view; ok(open != null and open.shown() == book.met()[0].id, "a tap opens the first page that is new", open.shown() if open != null else ""); await shot("4_page"); ok(book.unread() == new_before - 1, "which is not new any more")
	var first := open.shown(); await tap(open._middle_of(BookView.Hit.NEXT)); ok(open.shown() == book.met()[1].id, "the arrow goes to the next", open.shown()); await swipe(Vector2(1000, 500), Vector2(300, 10)); ok(open.shown() == first, "a swipe goes back", open.shown())
	ok(not open._is_there(BookView.Hit.LAST), "before the first there is none"); await swipe(Vector2(1300, 500), Vector2(-300, 10)); await tap(open._middle_of(BookView.Hit.OVERVIEW)); ok(open.shown() == "", "the squares lead to the overview"); await shot("5_overview")
	await tap(open._place_of(book.met().size() - 1).get_center()); ok(open.shown() == book.met()[-1].id, "a tap on a small picture opens that page", open.shown()); await shot("6_last"); ok(view._driver.speed == 0, "the game stands still all the while")
	var at: Vector2 = world.find_ant(world.possessed_id).position; await tap(open._middle_of(BookView.Hit.CLOSE)); await frames(4); ok(view._book_view == null and view._driver.speed == 0, "the cross closes it, and the pause goes on"); await tap(view._pause_button.get_global_rect().get_center()); ok(view._driver.speed == 1 and not view._book_button.visible, "after the pause its button is gone")
	ok(world.find_ant(world.possessed_id).position.distance_to(at) < 0.3, "no swipe has moved the ant")
	print("--- all of them"); for page in book.pages: page.is_met = true
	await tap(view._pause_button.get_global_rect().get_center()); await tap(view._book_button.get_global_rect().get_center()); open = view._book_view; await tap(open._middle_of(BookView.Hit.OVERVIEW)); await shot("7_all"); var last := open._place_of(book.pages.size() - 1); ok(open._sheet().encloses(last) and last.size.x > 150.0, "all pages fit into the overview", last)
	for id: String in ["aphids", "nursery", "store", "flight", "ladybird"]: open._open(book.pages.map(func(page): return page.id).find(id)); await frames(20); await shot("page_" + id)
	await tap(open._middle_of(BookView.Hit.CLOSE)); book._keep()
	print("--- the next day"); await begin(); ok(view._book.met().size() == view._book.pages.size() and view._book.pages.any(func(page): return page.is_read), "it remembers what was met and read", view._book.met().size())
	print("%d checks, %d failed" % [checks, failed]); DirAccess.remove_absolute(Book.MEMORY); quit()
