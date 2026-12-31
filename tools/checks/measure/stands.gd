# Who does not get on: ants that stand in one place for longer than 20 seconds although they are on their way somewhere, or that walk about for longer than 10 with something in their jaws and nothing in mind.
# While there is alarm many stand still for a reason, so nobody is counted then, nor is who sits up on a plant or swims. measure.sh player ... stands=1
#
# In a colony where all is well there are none. In 0.13.1 this look found nurses in front of loose dirt, ants that kept a load of it for good, and nurses that did not reach the queen.
extends RefCounted
const STANDS := 400; const WITH_LOAD := 200; const AGAIN := 1200; const SHOWN := 8
const FINE: Array[Ant.State] = [Ant.State.CLIMBING, Ant.State.CALLING, Ant.State.CLOSING_UP]
var count := 0
var lines: Array[String] = []
var _had := {}
var _told := {}
func note(world: World, tick: int) -> void:
	if tick % 10 > 0: return
	if world.nest.is_alarmed or world.raids().is_about(): _had.clear(); return
	for ant in world.living_ants():
		if ant.is_steered or ant.afloat or ant.is_in_water or ant.state in FINE: _had.erase(ant.id); continue
		var does := "%d %d %d" % [ant.state, ant.carried, ant.scene_id]; var place := ant.position.snappedf(0.5)
		var had: Array = _had.get(ant.id, ["", Vector2.ZERO, tick, tick])
		if had[0] != does: had = [does, place, tick, tick]
		if had[1] != place: had[1] = place; had[3] = tick
		_had[ant.id] = had
		var is_idle: bool = ant.state == Ant.State.IDLE
		if (not is_idle and tick - int(had[3]) > STANDS) or (is_idle and ant.carried != Ant.Carried.NOTHING and tick - int(had[2]) > WITH_LOAD):
			if tick - int(_told.get(ant.id, -AGAIN)) < AGAIN: continue
			_told[ant.id] = tick; count += 1
			if lines.size() < SHOWN: lines.append("%.1f min: %s %s with %s at %s, hunger %.2f" % [tick / 1200.0, Ant.Caste.keys()[ant.caste], Ant.State.keys()[ant.state], Ant.Carried.keys()[ant.carried], ant.position.snappedf(0.1), ant.hunger()])
func says() -> String:
	return "  [stood still for long: %d%s]" % [count, "" if lines.is_empty() else ": " + "; ".join(lines)]
