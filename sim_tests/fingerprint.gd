# sim_tests/fingerprint.gd
# What the determinism tests compare two worlds by. Not a test itself.
class_name Fingerprint
extends RefCounted


# Everything a world's outcome is made of, as bytes: the tick, the RNG, every
# ant field, the scent, every cell's material and dig progress, the food on the
# surface, the colony's food and brood, and the undrained events.
# Drains the events, so call it once, at the end.
static func of(world: World) -> PackedByteArray:
	var state := [world.tick_count, world.world_seed, world.rng_state(), world.possessed_id]
	for scene in world.scenes:
		state.append(scene.id)
		for ant in scene.ants:
			state.append(_ant(ant))
		state.append(scene.forage_scent.snapshot())
		state.append([scene.loose_crumbs, scene.loose_kinds])
		state.append(scene.alarm_scent.snapshot())
		state.append(scene.worm_scent.snapshot())
	var terrain := world.nest.terrain
	state.append(terrain.materials_snapshot())
	var progress := PackedFloat64Array()
	for y in range(terrain.height):
		for x in range(terrain.width):
			progress.append(terrain.dig_progress_at(Vector2i(x, y)))
	state.append(progress)
	for entrance in world.nest.entrances:
		state.append([entrance.id, entrance.x, entrance.place, entrance.radius, entrance.heap])
	for pile in world.nest.spoil:
		state.append([pile.place, pile.cells])
	for bite in world.nest.bites:
		state.append([bite.centre, bite.radius, bite.direction])
	state.append(world.surface.earth.heights)
	state.append([world.colony.meat, world.surface.loose_meat, world.nest.loose_meat])
	for drop in world.surface.drops:
		state.append([drop.position, drop.crumbs])
	for insect in world.surface.insects:
		state.append([insect.id, insect.position, insect.bearing, insect.pieces, insect.is_home])
	state.append([world.surface.regrowth, world.surface.wind, world.surface._wind_goal, world.surface._wind_left])
	for obstacle in world.surface.obstacles:
		state.append([obstacle.kind, obstacle.from, obstacle.to, obstacle.radius])
	for source in world.surface.sources:
		state.append([source.position, source.crumbs, source.kind])
	for store in world.nest.stores:
		state.append([store.place, store.food, store.kinds, store.ages])
	state.append([world.colony.food, world.colony.intake, world.colony.next_larva, world.colony.soldier_ratio,
		world.colony.is_dead, world.colony.gifts, world.colony.alert, world.colony.is_queen_dead])
	var queen := world.nest.queen
	state.append([queen.place, queen.side, queen.facing, queen.doing, queen.time_left, queen.left, queen.right, queen.crumbs, queen.larva_id,
		queen._goal, queen._meets_in])
	var chronicle := world.chronicle
	state.append([chronicle.seconds, chronicle.ants, chronicle.most_ants, chronicle.larvae_raised, chronicle.crumbs_brought, chronicle.worms_at,
		chronicle.worms_ended, chronicle.queen_died_at, chronicle.bites_at, chronicle.bites_until, chronicle.cells])
	state.append([world.nest.is_alarmed, world.nest.alarm_place, world.raids().next_in, world.raids().visits, world.alarm()._raised, world.alarm()._noted_ago,
		world.closing()._last.middle if world.closing()._last != null else Vector2.ZERO])
	for plug in world.nest.plugs:
		state.append([plug.middle, plug.ends])
	var worm := world.raids().worm
	if worm != null:
		state.append([worm.id, worm.state, worm.health, worm.eaten, worm.prey, worm.swallowing, worm.entrance_id, worm.path,
			worm.path_scenes, worm.sunk, _ant(worm.head)])
	for larva in world.colony.larvae:
		state.append([larva.id, larva.growth, larva.hunger, larva.place, larva.scene_id, larva.bed, larva.carrier_id, larva.is_carried])
	for event in world.drain_events():
		state.append([event.type, event.scene_id, event.position, event.subject_id])
	return var_to_bytes(state)


static func _ant(ant: Ant) -> Array:
	return [ant.id, ant.position, ant.square, ant.segment_index, ant.normal,
		ant.display_normal, ant.facing_sign, ant.heading, ant.move_intent, ant.dig_intent, ant.dig_aim, ant.digs_by_strokes, ant.strokes_due,
		ant.digging, ant.bite_centre, ant.dig_direction, ant.is_through, ant.crossing, ant.landing, ant.hole_distance,
		ant.roll, ant.followed_drag, ant.followed_normal, ant.facing_gap_time,
		ant.bearing, ant.wanted_bearing, ant.is_climbing, ant.stride_left, ant.search_left, ant.rest_left, ant.discouraged_left,
		ant.is_scouting, ant.is_steered, ant.drag_in, ant.entrance_id, ant.work_left, ant.drop_distance,
		ant.caste, ant.state, ant.carried, ant.reserve, ant.full_reserve,
		ant.larva.id if ant.larva != null else -1, ant.was_acting, ant.closing_time,
		ant.alarm_left, ant.roused_left, ant.has_passed_on, ant.is_passing_on, ant.health, ant.is_biting,
		ant.smelled_worm, ant.is_daring, ant.load_kind, ant.meal_kind]
