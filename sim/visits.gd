# sim/visits.gd
# Ants of one colony in the nest of the other (DESIGN.md §9.2). They go in by any of its holes and come out by any. Whatever they bring outside is theirs: a larva grows up with them then.
#
# As long as it is in there such an ant is none of those that live in that nest, but one of its visitors (NestSim.visitors), and its own colony goes on feeding it. The World of that nest steers the player's ant
# meanwhile, so it can do there whatever it can do at home: dig, close a tunnel behind it, take up food or a larva.
class_name Visits
extends RefCounted

# How many larvae, crumbs and pieces of meat ants of the first and of the second colony have carried off from the other so far.
var taken := PackedInt32Array([0, 0])


# Everybody of `guests` who is just walking down a hole of `host` comes in, whoever has got to a hole on the inside goes out, and those that have died are taken away. `which` of the two colonies `guests` are, for
# counting them. If they have several nests (Kin) each of those has its own turn, and the last of them clears `host.leaving`.
func update(guests: World, host: World, which: int, brawl: Brawl, is_last := true) -> void:
	for ant: Ant in guests.surface.ants.duplicate():
		if (_wants_in(ant) or guests.leading().goes_in(ant, guests)) and guests.surface.is_going_in_there(ant, host.nest.entrances):
			_let_in(ant, guests, host)
	for ant in host.leaving:
		if ant.is_abroad and ant.health > 0.0 and ant.guest_of == guests.nest_number:
			taken[which] += 1 if ant.carried in [Ant.Carried.LARVA, Ant.Carried.FOOD, Ant.Carried.MEAT, Ant.Carried.FUNGUS] else 0
			_let_out(ant, guests, host)
	if is_last:
		host.leaving.clear()
	for ant: Ant in host.nest.visitors.duplicate():
		if ant.health <= 0.0 and ant.guest_of == guests.nest_number:
			brawl.lost[which] += 0 if ant.was_eaten else 1
			_bury(ant, guests, host)


func _wants_in(ant: Ant) -> bool:
	return (ant.is_steered or ant.wants_in) and ant.altitude <= 0.0 and ant.plant_id < 0 and ant.caste <= Ant.Caste.SOLDIER and ant.insect_id < 0


func _let_in(ant: Ant, guests: World, host: World) -> void:
	var entrance := host.nest.entrances[ant.goes_into]
	guests.surface.ants.erase(ant)
	if guests.surface.litter != null and guests.surface.litter.is_dragging(ant):
		guests.surface.litter.let_go(ant)
	ant.left_by = ant.entrance_id
	ant.entrance_id = entrance.id
	ant.is_abroad = true
	ant.guest_of = guests.nest_number
	ant.wants_in = false
	ant.scene_id = SceneSim.SceneId.NEST
	entrance.passages += 1
	if guests.leading().leader_id == ant.id:
		guests.leading().went_in_at = entrance.place
	host.movement().place(ant, host.nest.terrain, host.nest.rim_toward(entrance, ant.position.x - entrance.place.x))
	host.movement().face_in(ant, host.nest.terrain)
	host.nest.visitors.append(ant)
	if ant.is_steered:
		ant.drag_in = ant.move_intent
	if ant.id == guests.possessed_id and not guests.is_rival():
		host.possessed_id = ant.id


func _let_out(ant: Ant, guests: World, host: World) -> void:
	var entrance := host.nest.entrances[ant.entrance_id]
	entrance.passages += 1
	_forget(ant, guests, host)
	host.movement().leave(ant)
	ant.drag_in = Vector2.ZERO
	host.surface.place_at_entrance(ant, ant.move_intent.angle() if ant.is_steered else guests.surface.nearest_entrance(entrance.place).place.angle_to_point(entrance.place) + PI)
	ant.entrance_id = ant.left_by
	guests.surface.add_ant(ant)
	if ant.carried == Ant.Carried.LARVA and ant.larva != null:
		host.colony.larvae.erase(ant.larva)
		guests.colony.adopt(ant.larva)
		ant.larva.carrier_id = ant.id
		ant.larva.scene_id = SceneSim.SceneId.SURFACE
		host.report(SimEvent.Type.LARVA_STOLEN, SceneSim.SceneId.SURFACE, ant.position, ant.larva.id)
	if not ant.is_steered and not (guests.leading().has(ant) and ant.carried == Ant.Carried.NOTHING):
		# It takes home what it has.
		guests.leading().leave_row(ant)
		guests.foraging().take_over(ant)
		if ant.carried == Ant.Carried.NOTHING:
			ant.state = Ant.State.RETURNING


# It lies in there, and is food for them.
func _bury(ant: Ant, guests: World, host: World) -> void:
	host.brood().let_go(ant)
	host.nest.visitors.erase(ant)
	if host.possessed_id == ant.id:
		host.possessed_id = -1
	var colony := host.colony
	if colony.crumbs_per_dead_ant > 0 and not ant.was_eaten:
		var body := Remains.new(Remains.Of.WORKER if ant.caste == Ant.Caste.WORKER or ant.caste == Ant.Caste.GARDENER else Remains.Of.SOLDIER, ant.id, ant.position + ant.normal * 0.2, colony.crumbs_per_dead_ant, colony.remains_last)
		body.falls = NestSim.JUST_FALLING
		body.bearing = ant.bearing
		body.facing_sign = ant.facing_sign if ant.facing_sign != 0 else 1
		host.nest.remains.append(body)
		host.nest.way_to_remains = null
	host.report(SimEvent.Type.ANT_DIED, SceneSim.SceneId.NEST, ant.position, ant.id)
	guests.go_on_after(ant)
	guests.leading().leave_row(ant)
	ant.is_abroad = false
	if host.nest.visitors.any(func(other: Ant) -> bool: return other.id == guests.possessed_id):
		# The player goes on in there, as another one that has come along.
		host.possessed_id = guests.possessed_id


# It is no visitor any more.
func _forget(ant: Ant, guests: World, host: World) -> void:
	host.nest.visitors.erase(ant)
	ant.is_abroad = false
	if host.possessed_id == ant.id:
		host.possessed_id = -1
		guests.possessed_id = ant.id
