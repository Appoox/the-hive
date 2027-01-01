# sim/chronicle.gd
# What is remembered of a colony's life, to be shown when it is over (DESIGN.md §15.5): how many
# ants it had when, which worms came, and how its nest grew, bite by bite.
#
# Nothing in the simulation goes by it.
class_name Chronicle
extends RefCounted

# How the visit of a worm has ended.
enum Visit { STILL_HERE, LEFT, KILLED }
# The ants are counted once in so many seconds.
const COUNTS_EVERY := 10.0
const LONGEST_VISIT := 300

# How long the colony has lived, in seconds.
var seconds := 0.0
# How many ants there were, once in COUNTS_EVERY seconds from the start.
var ants := PackedInt32Array()
var most_ants := 0
var larvae_raised := 0
# Crumbs, and pieces of meat (Foods).
var crumbs_brought := 0
# When each worm came, in seconds, and how its visit ended (Visit).
var worms_at := PackedInt32Array()
var worms_ended := PackedInt32Array()
# When the queen died, in seconds, or -1 as long as she lives.
var queen_died_at := -1
# What each cell of the ground was made of at the start (Terrain.materials_snapshot). And what
# has been dug since: when each bite was, in seconds, and up to where its cells go in `cells`.
# There each cell is noted by its place in the grid.
var first_ground := PackedByteArray()
var bites_at := PackedInt32Array()
var bites_until := PackedInt32Array()
var cells := PackedInt32Array()

var _until_count := 0.0


# One tick of `dt` seconds has gone by, with so many ants alive at the end of it.
func live(dt: float, ant_count: int) -> void:
	_until_count -= dt
	if _until_count <= 0.0 or ant_count == 0:
		_until_count = COUNTS_EVERY
		ants.append(ant_count)
	most_ants = maxi(most_ants, ant_count)
	seconds += dt


func hear(event: SimEvent) -> void:
	match event.type:
		SimEvent.Type.LARVA_MATURED:
			larvae_raised += 1
		SimEvent.Type.FOOD_DEPOSITED, SimEvent.Type.MEAT_CUT:
			crumbs_brought += 1
		SimEvent.Type.QUEEN_DIED:
			queen_died_at = roundi(seconds)
		SimEvent.Type.WORM_SPAWNED:
			worms_at.append(roundi(seconds))
			worms_ended.append(Visit.STILL_HERE)
		SimEvent.Type.WORM_DIED:
			_note_end_of_visit(Visit.KILLED)
		SimEvent.Type.WORM_LEFT:
			_note_end_of_visit(Visit.LEFT)


func _note_end_of_visit(how: Visit) -> void:
	if worms_ended.is_empty() or worms_ended[-1] != Visit.STILL_HERE:
		# It came before there was anything to tell here: a young queen was still digging this nest.
		worms_at.append(roundi(seconds))
		worms_ended.append(how)
		return
	worms_ended[-1] = how


# A bite has opened these cells of a grid that is `width` cells wide.
func note_bite(opened: Array[Vector2i], width: int) -> void:
	for cell in opened:
		cells.append(cell.y * width + cell.x)
	bites_at.append(roundi(seconds))
	bites_until.append(cells.size())


# How many bites had been taken by then.
func bites_by(second: float) -> int:
	return bites_at.bsearch(floori(second), false)


# When this cell was dug for the first time, in seconds, or -1 if it has been open from the start.
func dug_at(cell: Vector2i, width: int) -> int:
	var i := cells.find(cell.y * width + cell.x)
	return bites_at[bites_until.bsearch(i, false)] if i >= 0 else -1


# Whether there was a worm at that time. How long each stayed is not noted, but none does for longer than this.
func was_worm_there(second: int) -> bool:
	return second >= 0 and Array(worms_at).any(func(came: int) -> bool: return second >= came and second <= came + LONGEST_VISIT)


func worms_killed() -> int:
	return worms_ended.count(Visit.KILLED)
