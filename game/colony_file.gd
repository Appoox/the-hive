# game/colony_file.gd
# Keeps the player's colony in a file on this device, and that of a daughter if there is one, so
# that they are still there the next time (DESIGN.md §15.5). What has to be kept is up to the sim
# (WorldState).
#
# There is only one. Whoever begins another colony writes over it.
class_name ColonyFile
extends RefCounted

const PATH := "user://colony.save"
# It is written here first and then put in place of the old one. So if the phone goes off in the
# middle of it, the old one is still whole.
const UNFINISHED := "user://colony.new"


static func write(kin: Kin) -> void:
	var file := FileAccess.open_compressed(UNFINISHED, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		push_error("ColonyFile: cannot write %s: %s." % [UNFINISHED, error_string(FileAccess.get_open_error())])
		return
	var bytes := WorldState.keep(kin)
	file.store_32(bytes.size())
	file.store_buffer(bytes)
	file.close()
	DirAccess.rename_absolute(UNFINISHED, PATH)


# The colony as it was when it was last written. Null if there is none, or none that this
# version can make anything of.
static func read() -> Kin:
	if not FileAccess.file_exists(PATH):
		return null
	var file := FileAccess.open_compressed(PATH, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	return WorldState.give_back_kin(file.get_buffer(file.get_32()))


static func erase() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
