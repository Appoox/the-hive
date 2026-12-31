# sim/scene_sim.gd
# One simulated space (DESIGN.md §2.5, §10.1). There are two, each with its own
# coordinate space: the nest (NestSim) and the surface above it (SurfaceSim). What
# they have in common is here: the ants in them and the entrances that join them.
#
# A scene does not tick itself. World calls into every scene one step at a
# time, in the fixed order of DESIGN.md §3.3, so each step runs across both
# scenes before the next begins; a scene running its whole tick before the
# other would change what each sees of the other through the entrances.
#
# The spatial index and worms (§2.5) join it later.
class_name SceneSim
extends RefCounted

enum SceneId { NEST, SURFACE }
# What WorldState leaves out of every scene. It is told anew on every tick.
const NOT_KEPT_OF_OTHERS: Array[String] = ["others"]
# How far ahead of its middle an ant holds what it carries, in tiles.
const JAWS_AHEAD := 0.4
# What Lying keeps for this scene. Until v0.11 a scene had all of it itself, so a colony that was kept then has it here (WorldState).
const KEPT_BY_LYING: Array[String] = ["loose_crumbs", "loose_kinds", "loose_ages", "loose_yours", "loose_meat", "remains", "pebbles", "pebble_changes", "lumps"]

var id: SceneId
# What lies about here and is anybody's.
var lying := Lying.new()
# Every ant in this scene, in increasing id order. Ants update in this order
# (DESIGN.md §3.3 step 6), so keeping it sorted keeps the outcome stable.
var ants: Array[Ant] = []
# Where ants go from here to the other scene and come back. The same ones for both
# scenes, in one list that they share.
var entrances: Array[Entrance] = []
# The forage scent here (DESIGN.md §5). Null in a world without a colony.
var forage_scent: PheromoneField
# And the alarm scent, and that of the worm.
var alarm_scent: PheromoneField
var worm_scent: PheromoneField
# Crumbs that somebody has put down here on the way, in tiles, the oldest first. The food
# that lies in sources and in the granary is not among them.
var loose_crumbs: PackedVector2Array:
	get: return lying.crumbs
	set(to): lying.crumbs = to
# What each of them is of (Crumb.Kind).
var loose_kinds: PackedByteArray:
	get: return lying.kinds
	set(to): lying.kinds = to
# For how long each has lain there, in seconds, and whether the player has put it down (Plants). Only outside that matters.
var loose_ages: PackedFloat32Array:
	get: return lying.ages
	set(to): lying.ages = to
var loose_yours: PackedByteArray:
	get: return lying.yours
	set(to): lying.yours = to
# The same with pieces of meat.
var loose_meat: PackedVector2Array:
	get: return lying.meat
	set(to): lying.meat = to
# What has died here and has neither been carried off nor withered, the oldest first.
var remains: Array[Remains]:
	get: return lying.remains
	set(to): lying.remains = to
# Ants that are stiff from the cold (Snow). They are not among `ants`, because they do nothing.
var stiff: Array[Ant] = []
# Ants of other colonies: males that have come for a young queen (Swarming), and workers that hunt one (Founding). Their ids are below -1.
var strangers: Array[Ant] = []
# The ants of the other colony that are in this scene now, if there is one on this land (Rivals). It is the very list that they have, so nobody adds or takes away anything here.
var others: Array[Ant] = []
# Husks and the like that nobody has any use for (Waste).
var waste: Array[Waste.Piece] = []
# Where small stones lie about that ants can lay on a hill (Paving). Goes up whenever one has come or gone.
var pebbles: Array[Vector2]:
	get: return lying.pebbles
	set(to): lying.pebbles = to
var pebble_changes: int:
	get: return lying.pebble_changes
	set(to): lying.pebble_changes = to
# And where drops of resin lie that somebody has let go of (Resin).
var lumps: Array[Vector2]:
	get: return lying.lumps
	set(to): lying.lumps = to


func _init(scene_id: SceneId) -> void:
	id = scene_id


# Adds an ant in id order. Ants are mostly added in id order anyway (World
# hands out ids in sequence), but one coming in through an entrance is not, and
# appending it would make update order depend on arrival history.
func add_ant(ant: Ant) -> void:
	ant.scene_id = id
	var index := ants.size()
	while index > 0 and ants[index - 1].id > ant.id:
		index -= 1
	ants.insert(index, ant)


# The entrance that an ant is on its way out by, or came out of.
func entrance_of(ant: Ant) -> Entrance:
	return entrances[ant.entrance_id]


# Somebody lets go of a crumb here.
func drop_crumb(place: Vector2, kind := Crumb.Kind.GRASS_SEED, is_yours := false) -> void:
	_note_loose_crumbs()
	loose_crumbs.append(place)
	loose_kinds.append(kind)
	loose_ages.append(0.0)
	loose_yours.append(1 if is_yours else 0)


# Somebody takes the crumb with this number up, and gets to know what it is of.
func take_loose_crumb(index: int) -> Crumb.Kind:
	_note_loose_crumbs()
	var kind := loose_kinds[index] as Crumb.Kind
	loose_crumbs.remove_at(index)
	loose_kinds.remove_at(index)
	loose_ages.remove_at(index)
	loose_yours.remove_at(index)
	return kind


# In a colony from before there were kinds, or ages, they had none.
func _note_loose_crumbs() -> void:
	loose_kinds.resize(loose_crumbs.size())
	loose_ages.resize(loose_crumbs.size())
	loose_yours.resize(loose_crumbs.size())


func age_loose_crumbs(seconds: float) -> void:
	_note_loose_crumbs()
	for i in range(loose_ages.size()):
		loose_ages[i] += seconds


# An ant lets go of the crumb or the piece of meat in its jaws, wherever it is.
func let_fall(ant: Ant) -> void:
	if ant.carried == Ant.Carried.FOOD:
		drop_crumb(jaws_place(ant), ant.load_kind)
	elif ant.carried == Ant.Carried.MEAT:
		drop_meat(jaws_place(ant))
	else:
		return
	ant.carried = Ant.Carried.NOTHING


func drop_meat(place: Vector2) -> void:
	loose_meat.append(place)


# The nearest crumb that lies about within `reach` tiles: its place in loose_crumbs, or -1.
func loose_crumb_near(place: Vector2, reach: float) -> int:
	var crumbs := lying.crumbs
	var found := -1
	for number in lying.where_crumbs_lie.numbers_near(crumbs, place, reach):
		if crumbs[number].distance_to(place) <= reach:
			reach = crumbs[number].distance_to(place)
			found = number
	return found


# The same with a piece of meat, in loose_meat.
func loose_meat_near(place: Vector2, reach: float) -> int:
	return _nearest_of(loose_meat, place, reach)


static func _nearest_of(places: PackedVector2Array, place: Vector2, reach: float) -> int:
	var found := -1
	for i in range(places.size()):
		if places[i].distance_to(place) <= reach:
			reach = places[i].distance_to(place)
			found = i
	return found


# The nearest of what has died here, within `reach` tiles, or null.
func remains_near(place: Vector2, reach: float) -> Remains:
	var nearest: Remains = null
	for body in remains:
		if body.crumbs > 0 and body.distance_to(place) <= reach:
			reach = body.distance_to(place)
			nearest = body
	return nearest


# Lets what lies here grow old, for `dt` seconds. What is used up or withered is gone.
func wither(dt: float) -> void:
	var is_any_gone := false
	for body in remains:
		body.left_for -= dt
		is_any_gone = is_any_gone or body.crumbs <= 0 or body.left_for <= 0.0
	if is_any_gone:
		remains = remains.filter(func(body: Remains) -> bool: return body.crumbs > 0 and body.left_for > 0.0)


# Where the jaws of an ant are, in tiles: that is where it puts things down, and where it
# smells and lays scent.
func nose_place(ant: Ant) -> Vector2:
	return ant.position


# Where an ant lets go of what it puts down, in tiles: a little ahead of its middle.
func jaws_place(ant: Ant) -> Vector2:
	return ant.position + Vector2.from_angle(ant.bearing) * JAWS_AHEAD


# The ant with this id, or null if it is not in this scene.
func find_ant(ant_id: int) -> Ant:
	for ant in ants:
		if ant.id == ant_id:
			return ant
	return null
