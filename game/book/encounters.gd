# game/book/encounters.gd
# Says for each page of the small book (Book) whether the player meets now what it is about: whether it is close to their ant, or whether the button offers it. It only reads
# the World, and changes nothing there.
class_name Encounters
extends RefCounted

# What is no further away than this counts as seen, in tiles: outside, in the nest, and things that are small. About a third of what a phone shows.
const SEES := 6.5
const SEES_IN_NEST := 4.0
const NEAR := 2.2
# Ground is theirs as soon as it is this much of theirs (Border).
const THEIRS_FROM := 0.25
# The first pages do not come all at once: these need so many seconds since the player's first step.
const DIGS_AFTER := 40.0
# And that they could be the queen before this.
const KNOWS_ITS_WAY_AFTER := 240.0


# `played` is for how long this device has been playing in this sitting, in seconds.
static func has_met(id: String, driver: WorldDriver, played: float) -> bool:
	var world := driver.world
	var ant := driver.possessed_ant()
	if ant == null:
		return false
	var nest := world.nest
	var surface := world.surface
	var is_outside := ant.scene_id == surface.id
	var at := ant.position
	var deed := world.deed()
	if world.founding != null:
		match id:
			"arrival":
				return ant.altitude > 0.0 and driver.home == driver.land  # Whoever comes from a colony has read about flying.
			"founding":
				return ant.altitude <= 0.0
			"bit":
				return world.founding.has_bit and not is_outside
		return false
	var garden := world.garden()
	# Seeds and insects are of no use to leaf-cutters.
	if nest.lives_on_fungus and id in ["insect", "plants", "fresh", "buried", "snow", "store"]:
		return false
	match id:
		"food":
			return not is_outside and not nest.lives_on_fungus
		"cutters":
			return not is_outside and nest.lives_on_fungus
		"as_queen":
			# Whoever has begun as one hears of it when there is somebody else to go on as, and anybody else once they know their way about.
			return nest.queen.is_led() or (world.first_brood != null and not is_outside) or (played > KNOWS_ITS_WAY_AFTER and not is_outside and nest.queen.place.distance_to(at) < SEES_IN_NEST and not world.colony.is_queen_dead)
		"trail":
			return is_outside and ant.carried in [Ant.Carried.FOOD, Ant.Carried.MEAT, Ant.Carried.SNIPPET]
		"garden":
			return not is_outside and garden.is_on and nest.plots.any(func(plot: Garden.Plot) -> bool: return plot.place.distance_to(at) < SEES_IN_NEST)
		"leaves":
			return garden.is_on and not ant.is_abroad and ant.carried == Ant.Carried.SNIPPET
		"chewing":
			return not is_outside and garden.is_on and garden.leaf_near(nest, at, SEES_IN_NEST) != null
		"mould":
			return not is_outside and garden.is_on and garden.mouldy_near(nest, at, SEES_IN_NEST) != null
		"new_garden":
			return deed == Handling.Deed.FOUND_GARDEN or (not is_outside and ant.carried == Ant.Carried.FUNGUS and played > DIGS_AFTER)
		"sizes":
			return nest.has_gardeners and not is_outside and played >= DIGS_AFTER * 0.5
		"helping":
			return world.colony.do_soldiers_help and nest.ants.any(func(one: Ant) -> bool: return one.helps_out and one.position.distance_to(at) < SEES_IN_NEST)
		"dig":
			return played >= DIGS_AFTER and not is_outside
		"dirt":
			return not is_outside and (ant.carried == Ant.Carried.SPOIL or deed == Handling.Deed.TAKE_DIRT)
		"larvae":
			return not is_outside and world.colony.larvae.any(func(larva: Colony.Larva) -> bool: return larva.is_at_home() and larva.place.distance_to(at) < NEAR)
		"queen":
			return not is_outside and not world.colony.is_queen_dead and nest.queen.place.distance_to(at) < SEES_IN_NEST
		"store":
			return deed == Handling.Deed.FOUND_STORE or deed == Handling.Deed.FOUND_LARDER or (not is_outside and (ant.carried == Ant.Carried.FOOD or ant.carried == Ant.Carried.MEAT) and played > DIGS_AFTER)
		"nursery":
			return not is_outside and ant.carried == Ant.Carried.LARVA
		"raise":
			return deed == Handling.Deed.RAISE_QUEEN
		"flight":
			return world.swarming().offered(world) != null
		"room":
			return ant.caste == Ant.Caste.WINGED and ant.altitude > 0.0 and ant.mated >= 1.0
		"second":
			return is_outside and not ant.is_abroad and (driver.kin.worlds.size() > 1 or not surface.friends_entrances.is_empty())
		"on_foot":
			return deed == Handling.Deed.BREAK_GROUND and ant.caste == Ant.Caste.WORKER and world.living_ants().size() >= Hands.FOUNDS_FROM
		"insect":
			return is_outside and surface.insects.any(func(insect: Insect) -> bool: return insect.position.distance_to(at) < SEES)
		"sweet":
			return is_outside and surface.drops.any(func(drop: SurfaceSim.FoodSource) -> bool: return drop.crumbs > 0 and drop.position.distance_to(at) < SEES)
		"worm":
			var raids := world.raids_for(ant.scene_id)
			return raids.is_about() and (nest.is_alarmed or raids.is_seen_from(at, ant.scene_id) or (is_outside and raids.is_smelled_from(at, surface)))
		"closing":
			return deed == Handling.Deed.CLOSE_TUNNEL
		"walls":
			return deed == Handling.Deed.BUILD_WALL
		"filling":
			return nest.sites.any(func(site: Walling.Site) -> bool: return site.is_fill) or (played > DIGS_AFTER * 6.0 and deed == Handling.Deed.BUILD_WALL)
		"soldier":
			var other := world.other_to_go_on_as()
			return other != null and other.caste == Ant.Caste.SOLDIER
		"rivals":
			return is_outside and surface.others.any(func(other: Ant) -> bool: return other.position.distance_to(at) <= NEAR)
		"held":
			return ant.was_held
		"row":
			return deed == Handling.Deed.TAKE_ALONG or not world.leading().row.is_empty()
		"shut":
			return deed == Handling.Deed.FILL_HOLE
		"scout":
			var scout := _sent_by_rivals(driver, Raiding.Stage.SCOUT_GOES, Raiding.Stage.SCOUT_COUNTS)
			return _told(driver) == Messenger.News.SCOUT or (is_outside and _is_near(scout, ant) and scout.position.distance_to(surface.nearest_entrance(at).place) < SEES)
		"raid":
			return nest.visitors.size() > 3 or _told(driver) == Messenger.News.TROOP or (is_outside and _is_near(_sent_by_rivals(driver, Raiding.Stage.GATHERS, Raiding.Stage.MARCHES), ant))
		"patrol":
			return is_outside and driver.rivals() != null and not driver.is_abroad() and surface.ants_of_colony().any(func(one: Ant) -> bool: return _is_near(one, ant) and driver.rivals().patrol.has(one))
		"border":
			return is_outside and driver.rivals() != null and not driver.is_abroad() and driver.rivals().border.is_on and driver.rivals().border.at(at) < -THEIRS_FROM
		"theft":
			return ant.is_abroad or (is_outside and surface.others_entrances.any(func(entrance: Entrance) -> bool: return not entrance.is_fallen_in and entrance.place.distance_to(at) < SEES))
		"messenger":
			return world.messenger().ant_id >= 0 and is_outside and _is_near(world.find_ant(world.messenger().ant_id), ant)
		"thieves":
			return not is_outside and world.thieves().nearest(at, SEES) != null
		"faint":
			return world.eating().faintness(ant) > 0.0
		"fresh":
			return ant.carried == Ant.Carried.FOOD and Crumb.is_fresh(ant.load_kind)
		"buried":
			return not is_outside and nest.buried.any(func(find: Remains) -> bool: return find.position.distance_to(at) < NEAR + 1.0)
		"plants":
			return ant.plant_id >= 0 or (is_outside and surface.plants != null and surface.plants.all.any(func(plant: Plant) -> bool: return plant.seeds > 0 and plant.place.distance_to(at) < SEES))
		"cutting":
			return ant.plant_id >= 0
		"nectar":
			return ant.plant_id >= 0 and world.nectar().has_some(surface.plants.find(ant.plant_id))
		"aphids":
			return is_outside and surface.herds.any(func(herd: Aphids.Herd) -> bool: return herd.count >= 1.0 and _is_plant_near(herd.plant_id, surface, at))
		"herding":
			return deed == Handling.Deed.TAKE_APHID or ant.carried == Ant.Carried.APHID
		"ladybird":
			return is_outside and surface.hunters.any(func(hunter: Aphids.Hunter) -> bool: return _is_plant_near(hunter.plant_id, surface, at))
		"aphid_eggs":
			return not is_outside and nest.egg_heaps.any(func(heap: Aphids.Heap) -> bool: return heap.place.distance_to(at) < SEES_IN_NEST)
		"stones":
			return deed == Handling.Deed.TAKE_PEBBLE or ant.carried == Ant.Carried.PEBBLE
		"roof":
			return ant.carried == Ant.Carried.NEEDLES or (is_outside and surface.entrances.any(func(entrance: Entrance) -> bool: return Roof.cover(entrance) > 0.0 and entrance.place.distance_to(at) < SEES))
		"clay":
			return not is_outside and Clay.share_of(ant) > 0.5
		"resin":
			return is_outside and surface.wounds.any(func(wound: Resin.Wound) -> bool: return wound.place.distance_to(at) < SEES)
		"litter":
			return deed == Handling.Deed.TAKE_LITTER
		"waste":
			return deed == Handling.Deed.TAKE_WASTE or ant.carried == Ant.Carried.WASTE
		"night":
			return is_outside and world.daytime.darkness() > 0.5
		"rain":
			return is_outside and world.weather().pours() > 0.0 and not world.seasons().is_winter()
		"water":
			return not is_outside and nest.terrain.water != null and nest.terrain.water.count > 30
		"autumn":
			return world.fat().autumn >= 0.0
		"winter":
			return world.rest().look(world) != Rest.Matter.NOT_WINTER
		"cold":
			return not is_outside and world.frost().is_frozen(at)
		"stiff":
			return is_outside and surface.stiff.any(func(other: Ant) -> bool: return other.position.distance_to(at) < SEES)
		"snow":
			return is_outside and world.seasons().is_winter() and world.seasons().snow > 0.7
	return false


# The one that the rivals have sent, if she is doing something between these two, or null.
static func _sent_by_rivals(driver: WorldDriver, from: Raiding.Stage, to: Raiding.Stage) -> Ant:
	var rivals := driver.rivals()
	if rivals == null or rivals.raiding.stage < from or rivals.raiding.stage > to:
		return null
	return Leading.find(rivals.raiding.scout_id, rivals.world)


# What the player has been told that is not over yet, from whichever nest that came (Messenger).
static func _told(driver: WorldDriver) -> Messenger.News:
	var who := driver.kin.who_told()
	return who.messenger().told if who != null else Messenger.News.NOTHING


static func _is_near(other: Ant, ant: Ant) -> bool:
	return other != null and other.scene_id == ant.scene_id and other.position.distance_to(ant.position) < SEES


static func _is_plant_near(plant_id: int, surface: SurfaceSim, at: Vector2) -> bool:
	var plant := surface.plants.find(plant_id) if surface.plants != null else null
	return plant != null and plant.place.distance_to(at) < SEES
