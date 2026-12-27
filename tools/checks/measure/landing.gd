# How a young queen fares who lands and breaks the ground open, with strangers after her (sim/founding.gd). -- tries=300 late=0.8 (how long she takes before each press of the button, in seconds) runs=0 (or 1: from
# strangers who are close before she is half done) wet=1 founding.key=value
extends SceneTree
func _init() -> void:
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tuning.json")); var tries := 300; var late := 0.8; var runs := false; var wet := 1.0; var world_seed := 3
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0); var v := a.get_slice("=", 1)
		match key:
			"tries": tries = int(v)
			"late": late = float(v)
			"runs": runs = v == "1"
			"wet": wet = float(v)
			"seed": world_seed = int(v)
			_: tuning[key.get_slice(".", 0)][key.get_slice(".", 1)] = float(v)
	tuning["sim"]["default_seed"] = world_seed
	var world := World.wild(NestPlan.draw_up_wild(world_seed, tuning["nest_plan"]), tuning); var rng := Rng.new(5); var said := {}
	for i in range(tries):
		var place := Vector2.ZERO
		while place == Vector2.ZERO or not Founding.has_room_for_nest(place, world.surface): place = Vector2(rng.float_between(10.0, world.surface.size.x - 10.0), rng.float_between(8.0, world.surface.size.y - 8.0))
		var how := Founding.from_dict(tuning["founding"]); world.founding = how; world.surface.strangers.clear(); world.weather().wet = wet
		var queen := Ant.new(9000 + i); queen.caste = Ant.Caste.WINGED; queen.is_steered = true; queen.mated = 1.0; queen.position = place; queen.reserve = 1e6; queen.full_reserve = 1e6; world.surface.ants.clear(); world.surface.add_ant(queen); how.queen_id = queen.id
		var rich := world.surface.plants.soil.at(place); var needs := how.takes_to_break(place, world); var t := 0.0; var bitten := INF; var is_running := false
		while how.broken < 0.94 and how.health > 0.0 and t < 60.0:
			t += 0.05; queen.move_intent = Vector2.ZERO; queen.digging = false
			var nearest := INF
			for one: Ant in world.surface.strangers: nearest = minf(nearest, one.position.distance_to(queen.position))
			is_running = runs and how.broken < 0.5 and nearest < (9.5 if is_running else 2.5)
			if t > late and not queen.is_wingless: how.shed_wings(queen, world)
			if is_running:
				var way := (world.surface.size / 2.0 - queen.position) * 0.01
				for one: Ant in world.surface.strangers: way += (queen.position - one.position).normalized() / one.position.distance_to(queen.position)
				queen.move_intent = way.normalized(); queen.wanted_bearing = way.angle(); world.movement().walk(queen, 1.0, 0.05, world.surface)
			elif t > late * 2.0 and Founding.has_room_for_nest(queen.position, world.surface): how.break_ground(queen, world, 0.05) if how.broken < 0.94 else null
			how.update(world, 0.05, rng)
			if how.health < 1.0: bitten = minf(bitten, t)
			if not queen in world.surface.ants: break
		var kind := "rich" if rich > 0.4 else ("some" if rich > 0.1 else "poor")
		if not said.has(kind): said[kind] = {"n": 0, "dead": 0, "health": 0.0, "needs": 0.0, "bitten": 0, "in": 0.0}
		var d: Dictionary = said[kind]; d.n += 1; d.needs += needs
		if how.health <= 0.0 or not queen in world.surface.ants: d.dead += 1
		else: d.health += how.health; d.in += t
		d.bitten += 1 if how.health < 1.0 else 0
	for kind: String in ["poor", "some", "rich"]:
		if said.has(kind): var d: Dictionary = said[kind]; var alive := maxi(d.n - d.dead, 1); print("%s: %d landings, needs %.1f s, bitten %d%%, dead %d%%, the others in after %.1f s with health %.2f" % [kind, d.n, d.needs / d.n, d.bitten * 100 / d.n, d.dead * 100 / d.n, d.in / alive, d.health / alive])
	quit()
