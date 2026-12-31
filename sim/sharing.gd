# sim/sharing.gd
# Sweet food that somebody brings home in her crop, and gives to the others from mouth to mouth (DESIGN.md §8.8). Ants at home come to her,
# hungry or not, and each takes a sip, until there is nothing left. So it gets about the nest, and everybody carries a little of it. That is how
# real ants do it: what all of them have in their crops together is what the colony has in store of it.
#
# To the player's ant they come when it stands still. As long as it runs it keeps what it has, and can take it to whom it likes: one press of
# the button is a sip for the queen, for larvae, or for an ant beside it (Handling).
class_name Sharing
extends RefCounted

# Who gets a sip from the player's ant where it is now.
enum Taker { NOBODY, QUEEN, LARVAE, ANT }

# The keys this class reads from the "foods" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["sips", "comes_from"]
const ZERO_OR_MORE: Array[String] = ["guests"]
# How often it is looked who could come, in seconds, and how many ways are worked out then at the most: that takes a while.
const LOOKS_EVERY := 0.25
const MOST_WAYS := 2
# How long the player's ant has to stand still until the others come, in seconds, and how long one tries to get to somebody.
const STANDS_FOR := 0.35
const PATIENCE := 8.0
# Two are together when there is this much between their middles, in tiles, and they stand on the same floor or wall: their normals agree by at
# least so much, as a cosine.
const TOGETHER := 0.86
const SAME_WALL := 0.7
# When somebody has moved this far, in tiles, those on their way to her look for the way again.
const LOOKS_AGAIN := 0.3
# Around the outline it may be so many times as far as straight there.
const ROUND := 2.0
# From how close the player's ant can give a sip to larvae and to an ant, in tiles.
const GIVES_WITHIN := 1.0

# How many sips there are in a full crop, from how far ants come for one, in tiles, and how many are on their way to the same ant at a time.
var sips := 1.0
var comes_from := 1.0
var guests := 0.0
var is_on := false

var _until_look := 0.0


# Reads and checks what it needs of the "foods" tuning section. Without one nobody drinks. Returns null after push_error if anything is missing
# or out of range.
static func from_dict(foods_tuning: Dictionary) -> Sharing:
	if not is_tuning_valid(foods_tuning):
		return null
	var sharing := Sharing.new()
	sharing.retune(foods_tuning)
	return sharing


static func is_tuning_valid(foods_tuning: Dictionary) -> bool:
	return foods_tuning.is_empty() or TuningCheck.passes("Sharing", foods_tuning, ABOVE_ZERO, ZERO_OR_MORE, [])


# Takes new values between ticks.
func retune(foods_tuning: Dictionary) -> void:
	is_on = not foods_tuning.is_empty()
	for key: String in ABOVE_ZERO + ZERO_OR_MORE if is_on else [] as Array[String]:
		set(key, float(foods_tuning[key]))


# One tick of `dt` seconds, after everybody whose business is more urgent has been told what to do.
func update(world: World, dt: float) -> void:
	if not is_on or not world.eating().is_on:
		return
	var yours := world.find_ant(world.possessed_id)
	if yours != null:
		yours.stands_for = yours.stands_for + dt if yours.move_intent == Vector2.ZERO else 0.0
	_until_look -= dt
	if _until_look <= 0.0:
		_until_look = LOOKS_EVERY
		_call_guests(world)
	for ant in world.nest.ants:
		ant.refuses_for = maxf(ant.refuses_for - dt, 0.0)
		if ant.state == Ant.State.COMING_TO_DRINK and not ant.is_steered:
			_come(ant, world, dt)


# How much there is in one sip.
func sip(world: World) -> float:
	return world.foods().drink_crumbs * world.colony.food_per_crumb() / sips


# Whether she has something for others that she has brought home. Less than half a sip she keeps.
func has_some(ant: Ant, world: World) -> bool:
	return ant.crop >= sip(world) * 0.5 and (ant.has_drunk or ant.has_brought) and ant.scene_id == SceneSim.SceneId.NEST and ant.is_on_surface()


# Whether others come to her now.
func _offers(ant: Ant, world: World) -> bool:
	return ant.roused_left <= 0.0 and ant.carried == Ant.Carried.NOTHING and has_some(ant, world) and (not ant.is_steered or ant.stands_for >= STANDS_FOR)


# --- Those who come -------------------------------------------------------------------------------------

func _call_guests(world: World) -> void:
	var ways_left := MOST_WAYS
	for host in world.nest.ants:
		if (host.has_brought or host.has_drunk) and not has_some(host, world):
			host.has_brought = false
		if not _offers(host, world) or (not host.is_steered and host.state != Ant.State.IDLE):
			continue
		var coming := world.nest.ants.filter(func(ant: Ant) -> bool: return ant.state == Ant.State.COMING_TO_DRINK and ant.drinks_from == host.id).size()
		if coming < roundi(guests) and ways_left > 0:
			var guest := SpatialIndex.nearest_of(world.nest.ants, host.position, comes_from, func(ant: Ant) -> bool: return _would_come(ant, host, world))
			if guest != null:
				ways_left -= 1
				guest.work_left = PATIENCE
				guest.drinks_from = host.id
				if _finds_way(guest, host, world.nest.terrain):
					guest.state = Ant.State.COMING_TO_DRINK
					coming += 1
				else:
					guest.refuses_for = PATIENCE  # She cannot get there, and somebody else had better come.
		if coming > 0 and not host.is_steered:
			host.busy_left = maxf(host.busy_left, LOOKS_EVERY * 1.5)  # She waits for them.


# Anybody who has nothing to do and room for a sip.
func _would_come(ant: Ant, host: Ant, world: World) -> bool:
	return ant != host and not ant.is_steered and ant.state == Ant.State.IDLE and ant.busy_left <= 0.0 and ant.roused_left <= 0.0 and ant.refuses_for <= 0.0 \
		and ant.carried == Ant.Carried.NOTHING and ant.is_on_surface() and ant.crop < sip(world) * 0.5 and ant.caste != Ant.Caste.WINGED


# Turns an ant to where the outline leads to the other one soonest. Returns whether it does at all, without going a long way round.
func _finds_way(ant: Ant, host: Ant, terrain: Terrain) -> bool:
	if not host.is_on_surface() or host.segment_index >= Surface.segments_in(terrain, host.square).size():
		return false  # Somebody has just dug away the ground that she stands on. She will be on the new one in a moment.
	var goal := {"square": host.square, "index": host.segment_index, "point": host.position}
	var nearest := INF
	for forward: bool in [true, false]:
		var way := Surface.way_to(terrain, goal, ant.position, comes_from * ROUND, forward)
		if way["distance"] < 0.01 and way["to_go"] < nearest:
			nearest = way["to_go"]
			ant.facing_sign = 1 if forward else -1
	ant.looked_at = host.position
	return nearest < INF


func _come(ant: Ant, world: World, dt: float) -> void:
	var host := world.nest.find_ant(ant.drinks_from)
	ant.work_left -= dt
	if host == null or not _offers(host, world) or ant.work_left <= 0.0:
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	if host.position.distance_to(ant.looked_at) > LOOKS_AGAIN and not _finds_way(ant, host, world.nest.terrain):
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		return
	if ant.is_on_surface() and ant.position.distance_to(host.position) <= TOGETHER and ant.normal.dot(host.normal) >= SAME_WALL:
		ant.state = Ant.State.IDLE
		ant.stride_left = 0.0
		give(host, ant, world)
		return
	world.movement().amble(ant, world.nest.terrain, 1.0, dt)


# One gives another a sip.
func give(host: Ant, ant: Ant, world: World) -> void:
	var amount := _take_sip(host, world)
	world.eating().swallow(ant, amount, world.colony)
	world.eating().stand_together(host, ant)


# Takes a sip out of her crop. Whatever has come home like that counts as food that has come in, once.
func _take_sip(host: Ant, world: World) -> float:
	var amount := minf(host.crop, sip(world))
	host.crop -= amount
	if host.has_drunk:
		world.colony.count_intake(amount)
	return amount


# --- By the button --------------------------------------------------------------------------------------

# Who would get a sip from the player's ant now: the queen first, then larvae, then an ant.
func taker_for(ant: Ant, world: World) -> Taker:
	if not is_on or not has_some(ant, world) or ant.carried != Ant.Carried.NOTHING:
		return Taker.NOBODY
	var queen := world.nest.queen
	if not world.colony.is_queen_dead and ant.position.distance_to(queen.mouth()) <= world.handling().granary_reach and queen.crumbs == 0:
		return Taker.QUEEN
	if _larvae_near(ant, world).size() > 0:
		return Taker.LARVAE
	return Taker.ANT if _ant_beside(ant, world) != null else Taker.NOBODY


func give_by_hand(ant: Ant, world: World) -> void:
	match taker_for(ant, world):
		Taker.QUEEN:
			_take_sip(ant, world)
			world.eating().give_from_crop(ant)
			world.nest.queen.take_sip(1.0 / sips * world.foods().drink_crumbs)
			world.report(SimEvent.Type.QUEEN_FED, ant.scene_id, NestSim.nose_of(ant), ant.id)
		Taker.LARVAE:
			world.nursing().give_sip(ant, _larvae_near(ant, world), _take_sip(ant, world), world)
		Taker.ANT:
			give(ant, _ant_beside(ant, world), world)


func _larvae_near(ant: Ant, world: World) -> Array[Colony.Larva]:
	var near: Array[Colony.Larva] = []
	for larva in world.colony.larvae:
		if not larva.is_carried and larva.scene_id == ant.scene_id and larva.place.distance_to(ant.position) <= GIVES_WITHIN + 0.4 and world.colony.could_eat(larva):
			near.append(larva)
	return near


func _ant_beside(ant: Ant, world: World) -> Ant:
	return SpatialIndex.nearest_of(world.nest.ants, ant.position, GIVES_WITHIN, func(other: Ant) -> bool: return other != ant and other.busy_left <= 0.0 \
		and other.is_on_surface() and other.crop < sip(world) and other.normal.dot(ant.normal) >= SAME_WALL)
