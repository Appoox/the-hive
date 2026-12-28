# game/book/book.gd
# The small book in the pause (DESIGN.md §11.5). Each page has a picture and one or two short sentences, and is there from when the player has met what it is about: then
# nothing is given away. This class knows the pages of data/book.json, and remembers on this device which of them have been met and which have been read.
class_name Book
extends RefCounted

const PAGES := "res://data/book.json"
const PICTURES := "res://game/pictures/book/%s.webp"
# All pictures once more, small, side by side in the order of the pages. tools/draw_book.gd puts them together.
const SMALL := "res://game/pictures/book_small.webp"
const SMALL_ACROSS := 7
const MEMORY := "user://book.json"


class Page:
	var id := ""
	var text := ""
	var number := 0  # where its small picture is
	var is_met := false
	var is_read := false


var pages: Array[Page] = []


func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PAGES))
	if not parsed is Dictionary:
		push_error("Book: %s did not parse to a JSON object." % PAGES)
		return
	for entry: Dictionary in parsed["pages"]:
		var page := Page.new()
		page.id = entry["id"]
		page.text = entry["text"]
		page.number = pages.size()
		pages.append(page)
	_remember_what_was()


# Those that the player has met, in the order in which they are in the book.
func met() -> Array[Page]:
	return pages.filter(func(page: Page) -> bool: return page.is_met)


# How many of them nobody has looked at yet.
func unread() -> int:
	return pages.filter(func(page: Page) -> bool: return page.is_met and not page.is_read).size()


# The player has met what this page is about. It is in the book from now on, for good.
func meet(page: Page) -> void:
	page.is_met = true
	_keep()


func read(page: Page) -> void:
	if not page.is_read:
		page.is_read = true
		_keep()


func picture_of(page: Page) -> Texture2D:
	return load(PICTURES % page.id) as Texture2D


# --- What this device remembers -----------------------------------------------------------------------

func _keep() -> void:
	var file := FileAccess.open(MEMORY, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"met": _ids(func(page: Page) -> bool: return page.is_met), "read": _ids(func(page: Page) -> bool: return page.is_read)}))


func _ids(which: Callable) -> Array:
	return pages.filter(which).map(func(page: Page) -> String: return page.id)


# There is no such file at first, and one that nobody can read counts as none.
func _remember_what_was() -> void:
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEMORY)) if FileAccess.file_exists(MEMORY) else null
	if not kept is Dictionary:
		return
	for page in pages:
		page.is_met = page.id in kept.get("met", [])
		page.is_read = page.is_met and page.id in kept.get("read", [])
