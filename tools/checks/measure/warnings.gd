# For every scout and every raid of the rivals: whether the player was told of it before it was over, and how many seconds ahead. And what became of each round of the patrol.
# measure/player.gd asks it after every tick, with warnings=1 (scouts and raids are sent one after the other by day, and called off right before they go in, so that there are many) or warnings=2 (only those that come by themselves).
extends RefCounted
var world: World; var sends := true
var was := 0; var now := {}; var last := -100000; var next_is_raid := true
var scouts := [0, 0]; var ahead := {"scout": [], "raid": []}; var raids := [0, 0]; var rounds := {}; var ends := {}
func begins(kind: String, tick: int) -> void: now = {"kind": kind, "at": tick, "told": -1}
func ends_now(tick: int) -> void:
	if now.is_empty(): return
	var counts: Array = scouts if now["kind"] == "scout" else raids; counts[0] += 1
	if now["told"] >= 0: counts[1] += 1; ahead[now["kind"]].append(roundi((tick - now["told"]) / 20.0))
	now = {}; last = tick
func note(kin: Kin, tick: int) -> void:
	world = kin.worlds[0]; var r := kin.rivals.raiding; var theirs := kin.rivals.world; var m := world.messenger()
	_follow_patrol(kin)
	if r.stage != was:
		if r.stage == Raiding.Stage.SCOUT_COUNTS and was == Raiding.Stage.SCOUT_GOES: begins("scout", tick)
		elif was == Raiding.Stage.SCOUT_COUNTS: ends_now(tick)
		elif r.stage == Raiding.Stage.GATHERS: begins("raid", tick)
		elif was in [Raiding.Stage.GATHERS, Raiding.Stage.MARCHES] and r.stage == Raiding.Stage.NOTHING: now = {}; last = tick
		was = r.stage
	if not now.is_empty() and now["told"] < 0 and m.has_drummed and m.ant_id >= 0 and m.news == (Messenger.News.SCOUT if now["kind"] == "scout" else Messenger.News.TROOP): now["told"] = tick
	if r.stage == Raiding.Stage.MARCHES and not now.is_empty():
		var first := Leading.find(r.scout_id, theirs)
		if first != null and first.wants_in:
			ends_now(tick)
			if sends: first.wants_in = false; r._call_off(theirs); was = r.stage
	# Not while it rains or is about to: then nobody goes out, on either side.
	var is_dry := world.weather().rain <= 0.0 and world.weather().next_in > 110.0 and world.weather().clouds() <= 0.0
	if sends and is_dry and r.stage == Raiding.Stage.NOTHING and world.daytime.days in [1, 2] and world.daytime.hour > 0.1 and world.daytime.hour < 0.62 and tick - last > 20 * 25: last = tick; r.hurry(theirs, next_is_raid); next_is_raid = not next_is_raid
func _follow_patrol(kin: Kin) -> void:
	var out := {}
	for one: Patrol.Round in kin.rivals.patrol.rounds: out[one.ant_id] = one.next >= one.stops.size() - 1 and not one.stops.is_empty()
	for id: int in rounds.keys():
		if out.has(id): continue
		var ant := world.find_ant(id); var how := "dead" if ant == null else ("bitten" if ant.state == Ant.State.BRAWLING else ("brought news" if ant.state == Ant.State.CALLING else ("home again" if rounds[id] else "broken off")))
		ends[how] = ends.get(how, 0) + 1; rounds.erase(id)
	rounds.merge(out, true)
func says() -> String: return "  [warnings: told of %d of %d scouts, and of %d of %d raids, %s s before they went in. Patrol: %s]" % [scouts[1], scouts[0], raids[1], raids[0], ahead["raid"], ends]
