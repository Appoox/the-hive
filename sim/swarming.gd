# sim/swarming.gd
# Young queens with wings (DESIGN.md §8.7). A strong colony raises one or two. On a quiet day they
# walk out of the nest and fly off, and one of them founds a nest of her own (Kin).
class_name Swarming
extends RefCounted

# She stays in the nest for so long after she has come out of her pupa, in seconds.
const WAITS := 15.0
# She takes off so far from the entrance, in tiles, and is out of sight so many seconds later. She
# flies this fast at first, and gets faster by so much every second, in tiles.
const TAKES_OFF_AT := 2.4
const FLIGHT := 4.0
const FLIES_AT := 2.0
const FASTER := 2.5


# DESIGN.md §3.3 step 6, after Defence: she runs from the worm as workers do.
func update(world: World, dt: float) -> void:
	var is_time := world.daytime.darkness() == 0.0 and world.seasons().is_warm() and world.weather().rain == 0.0 and not world.nest.is_alarmed and not world.raids().is_about()
	for ant: Ant in world.nest.ants.duplicate():
		if ant.caste != Ant.Caste.WINGED:
			continue
		if ant.state == Ant.State.IDLE and is_time and ant.age > WAITS:
			ant.state = Ant.State.SWARMING
			ant.entrance_id = world.nest.nearest_entrance(ant).id
		elif ant.state == Ant.State.SWARMING and not is_time:
			ant.state = Ant.State.IDLE
			ant.stride_left = 0.0
		elif ant.state == Ant.State.SWARMING \
				and world.movement().follow(ant, world.nest.terrain, world.nest.entrance_of(ant).way, dt):
			world.go_out(ant)
	for ant: Ant in world.surface.ants.duplicate():
		if ant.caste == Ant.Caste.WINGED and ant.state == Ant.State.SWARMING:
			_fly(ant, world, dt)


func _fly(ant: Ant, world: World, dt: float) -> void:
	var from := world.surface.entrance_of(ant).place
	if ant.flight <= 0.0 and ant.position.distance_to(from) < TAKES_OFF_AT:
		ant.wanted_bearing = Vector2(world.kin_side, 0.35).angle()
		world.movement().walk(ant, 0.7, dt, world.surface)
		return
	ant.flight += dt
	ant.bearing = rotate_toward(ant.bearing, Vector2(world.kin_side, -0.5).angle(), 2.0 * dt)
	ant.position += Vector2.from_angle(ant.bearing) * (FLIES_AT + FASTER * ant.flight) * dt
	if ant.flight >= FLIGHT:
		world.surface.ants.erase(ant)
		world.flown += 1
		world.report(SimEvent.Type.QUEEN_FLEW, world.surface.id, ant.position, ant.id)
