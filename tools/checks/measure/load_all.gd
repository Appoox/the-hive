# Loads every script by itself, so that each says what is wrong with it (warnings.sh). args: a folder each
extends SceneTree
func _initialize() -> void:
	var count := 0
	for folder in OS.get_cmdline_user_args(): count += _walk("res://" + folder)
	print("LOADED ", count); quit()
func _walk(path: String) -> int:
	var count := 0
	for file in DirAccess.get_files_at(path): if file.ends_with(".gd"): count += 1; ResourceLoader.load(path + "/" + file, "", ResourceLoader.CACHE_MODE_IGNORE)
	for folder in DirAccess.get_directories_at(path): if folder != "checks": count += _walk(path + "/" + folder)
	return count
