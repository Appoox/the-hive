# sim/handling.gd
# What the player's ant can do with its jaws where it is, at the touch of one button
# (DESIGN.md §6.4, §11.1, §15.4): take up a crumb or a larva, put it down, bring food to
# the store or to the queen, or close the tunnel that it is in.
#
# There is always one thing at most that the button does, and game/ shows a sign for it.
# Which that is follows from where the ant is and what it has, so the player never has to
# choose from a list.
class_name Handling
extends RefCounted

# What the button does now.
enum Deed {
	NONE,
	TAKE_FOOD,       # From a source, from the store, or a crumb that lies about.
	TAKE_LARVA,
	PUT_DOWN_FOOD,   # Anywhere but at the store and at the queen. It lies there.
	PUT_DOWN_LARVA,  # In the nursery it goes to bed.
	STORE_FOOD,
	FEED_QUEEN,
	CLOSE_TUNNEL,
	TAKE_DIRT,       # Loose dirt, which is in everybody's way.
	PUT_DOWN_DIRT,   # Anywhere: at the edge of a heap outside, or in somebody's way.
	PRESS_CLAY,      # Into the wall beside it, for as long as the button is held.
	FOUND_STORE,     # Putting a crumb down in a chamber that has room for a store of its own.
	FEED_LARVAE,     # Giving a crumb to the hungry larvae around it.
	CLOSE_GALLERY,   # Closing the hole that thief ants come through.
	BITE,            # A soldier bites the worm, and any ant a stranger of another colony (Brawl), for as long as the button is held.
	DRINK,           # Its fill of something sweet, to give to the others at home.
	TAKE_MEAT,       # A piece, from an insect, from whatever has died, or from the larder.
	PUT_DOWN_MEAT,
	STORE_MEAT,
	TAKE_HOLD,       # Of an insect, to drag it along. The thumb says where to.
	LET_GO,
	TAKE_LITTER,     # A leaf or a small stick, to clear the way.
	PUT_DOWN_LITTER,
	TAKE_ANT,        # One that is stiff from the cold, to carry it home.
	PUT_DOWN_ANT,
	TAKE_WASTE,      # A husk or whatever else nobody needs, to carry it out.
	PUT_DOWN_WASTE,  # Outside that is where the waste heap is from then on.
	TAKE_PEBBLE,     # A small stone, to lay on a hill.
	PUT_DOWN_PEBBLE,
	TAKE_RESIN,      # A drop of it, from the bark of the pine.
	PUT_DOWN_RESIN,
	STICK_RESIN,     # To the wall beside a store, where it keeps what is fresh good for longer.
	GIVE_SIP,        # Something sweet from its crop: to the queen, to larvae or to an ant beside it (Sharing).
	TAKE_SNIPPET,    # A piece of a leaf that has been cut off (Cutting).
	PUT_DOWN_SNIPPET,
	TAKE_APHID,      # To set it down on another plant (Aphids), or in the nest as food.
	PUT_DOWN_APHID,
	THROW_OFF,       # The larva of a ladybird, off the plant.
	TAKE_APHID_EGGS,
	PUT_DOWN_APHID_EGGS,
	TAKE_NEEDLES,    # A few, from under the pine.
	PUT_DOWN_NEEDLES,
	LAY_ROOF,        # Needles, a leaf or a piece of one, onto the hill around an entrance (Roof).
	FOUND_NURSERY,   # Laying a larva down in another chamber that has room for the brood. From then on all of it lies there.
	TAKE_OFF,        # For a young queen on her wings (Swarming).
	LAND,
	SHED_WINGS,      # And on land of her own (Founding).
	BREAK_GROUND,    # For as long as the button is held.
	LAY_EGG,
	RAISE_QUEEN,     # A whole piece of meat for one larva (Rearing).
	BUILD_WALL,      # Laying earth along the wall that it runs on, for as long as the button is held (Walling). A tap puts the load down.
	FILL_HOLE,       # The hole of another colony, with the earth around it for as long as the button is held, or with a load at a tap (Plugging).
	TAKE_ALONG,      # An ant that has nothing to do: it walks behind yours from now on (Leading). As long as the button is held every other one that yours comes past as well.
	SEND_HOME,       # Those that walk behind it, if the button is held for a while.
	LAY_LEAF,        # A piece of a leaf onto the garden (Garden).
	TAKE_FUNGUS,     # A piece out of a garden.
	PUT_DOWN_FUNGUS, # Back into one, or in another chamber.
	FOUND_GARDEN,    # The last piece that it takes for a garden there. The others go on with it.
	PLANT_FUNGUS,    # For a young queen in her first chamber (Founding).
	FOUND_LARDER,    # Putting a piece of meat down in a chamber that has room for a larder of its own.
}

# The keys this class reads from the "foraging" section of data/tuning.json.
const ABOVE_ZERO: Array[String] = ["food_reach", "granary_reach", "take_reach", "go_on_reach"]

# A new store needs so much floor, in tiles, and keeps so far away from any other in the same chamber and from the
# middle of the nursery. A floor goes on for so much beyond where it ends, and up and down.
const STORE_FLOOR := 3.0
const STORES_APART := 6.0
const FROM_BROOD := 4.0
const ALONG_FLOOR := 0.8
const MOST_STORES := 4
# A new larder is at least so far from any other one on the same floor, and from the middle of a heap of seeds, in tiles.
const LARDERS_APART := 4.0
const LARDER_FROM_STORE := 1.6
# A larva takes something from the player when what it has been given last is down to this share.
const HUNGRY_FROM := 0.8
# From so far beside a heap on, in tiles from its edge, the button takes up waste rather than food.
const BESIDE_HEAP := 0.25
# Whoever has not got further than this since the finger landed only wanted to put the earth down, in tiles.
const A_TAP := 0.9
# As which of them the player goes on, one after the other.
const IN_TURN: Array[Ant.Caste] = [Ant.Caste.WORKER, Ant.Caste.SOLDIER, Ant.Caste.GARDENER, Ant.Caste.WINGED]
# And whoever has let go of the button before this did not want to close the tunnel, in seconds.
const A_SHORT_TAP := 0.3

# From how close it takes a crumb from a source, in tiles from the source's middle, and from
# how close it gets at the store and at the queen's mouth. And from how close it takes up a
# single thing that lies about, a larva or a crumb.
var food_reach: float
var granary_reach: float
var take_reach: float
# How close an ant has to be that the player goes on as, in tiles.
var go_on_reach: float


# Reads and checks what it needs of the "foraging" tuning section. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(foraging_tuning: Dictionary) -> Handling:
	if not TuningCheck.passes("Handling", foraging_tuning, ABOVE_ZERO, [], []):
		return null
	var handling := Handling.new()
	handling.food_reach = float(foraging_tuning["food_reach"])
	handling.granary_reach = float(foraging_tuning["granary_reach"])
	handling.take_reach = float(foraging_tuning["take_reach"])
	handling.go_on_reach = float(foraging_tuning["go_on_reach"])
	return handling


# What the button does for this ant now.
func deed_for(ant: Ant, world: World) -> Deed:
	var is_in_nest := ant.scene_id == SceneSim.SceneId.NEST
	if ant.insect_id >= 0:
		return Deed.LET_GO
	if ant.caste == Ant.Caste.WINGED:
		return _deed_for_queen(ant, world) if world.founding == null and ant == world.nest.queen.walker else world.swarming().deed_for(ant, world)
	if Brawl.stranger_in_reach(ant, _strangers_of(ant, world)) != null or Brawl.can_bite_queen(ant, world):
		return Deed.BITE
	if ant.is_abroad:
		return _deed_abroad(ant, world)
	if world.plugging != null and Plugging.hole_for(ant, world) != null:
		return Deed.FILL_HOLE
	if ant.caste == Ant.Caste.SOLDIER and (not ant.helps_out or world.raids_for(ant.scene_id).is_in_bite(ant)) and ant.carried == Ant.Carried.NOTHING:
		# A soldier carries nothing and closes nothing. It fights, and can pull. But if there are too few workers it does what they do (Colony.count_castes), and whatever it has in
		# its jaws from that it can still put down later.
		if world.aphids().larva_near(ant, world) != null:
			return Deed.THROW_OFF
		if world.raids_for(ant.scene_id).is_in_bite(ant):
			return Deed.BITE
		return Deed.TAKE_HOLD if _insect_to_pull(ant, world) != null else _deed_for_row(ant, world)
	if ant.caste == Ant.Caste.GARDENER and not is_in_nest and ant.carried == Ant.Carried.NOTHING:
		# She is too small for anything outside but for a drink, and a larva that somebody has lost there.
		if world.brood().nearest(world.colony, ant.scene_id, ant.position, take_reach) != null:
			return Deed.TAKE_LARVA
		return Deed.DRINK if ant.plant_id < 0 and world.surface.drop_near(ant.position, food_reach) != null and world.foods().is_thirsty(ant, world.colony) else Deed.NONE
	if is_in_nest and ant.position.distance_to(world.thieves().mouth()) <= Thieves.CLOSES_WITHIN:
		return Deed.CLOSE_GALLERY
	if ant.carried == Ant.Carried.LARVA:
		return Deed.FOUND_NURSERY if is_in_nest and world.brood().can_found_nursery(ant, world) else Deed.PUT_DOWN_LARVA
	if ant.carried == Ant.Carried.FOOD:
		if not is_in_nest or world.nest.lives_on_fungus:
			return Deed.PUT_DOWN_FOOD
		# If both are in reach it is the nearer one.
		var to_store := ant.position.distance_to(world.nest.store_near(ant.position).place)
		var to_queen := ant.position.distance_to(world.nest.queen.mouth()) if not world.colony.is_queen_dead else INF
		var to_larva := _to_hungry_larva(ant, world)
		if to_larva <= take_reach and to_larva < minf(to_store, to_queen):
			return Deed.FEED_LARVAE
		if minf(to_store, to_queen) > granary_reach:
			return Deed.FOUND_STORE if _can_found_store(ant, world.nest) else Deed.PUT_DOWN_FOOD
		return Deed.FEED_QUEEN if to_queen < to_store else Deed.STORE_FOOD
	if ant.carried == Ant.Carried.MEAT:
		return _where_meat_goes(ant, world)
	if ant.carried == Ant.Carried.FUNGUS:
		return _where_fungus_goes(ant, world)
	if ant.carried == Ant.Carried.SPOIL:
		if is_in_nest and world.clay().can_press(ant, world.nest):
			return Deed.PRESS_CLAY
		return Deed.BUILD_WALL if is_in_nest and world.walling().can_build(ant, world.nest) else Deed.PUT_DOWN_DIRT
	if not is_in_nest and not world.roof().gap_for(ant, world).is_empty():
		return Deed.LAY_ROOF
	if ant.carried == Ant.Carried.NEEDLES:
		return Deed.PUT_DOWN_NEEDLES
	if ant.carried == Ant.Carried.LEAF or ant.carried == Ant.Carried.STICK:
		return Deed.PUT_DOWN_LITTER
	if ant.carried == Ant.Carried.ANT:
		return Deed.PUT_DOWN_ANT
	if ant.carried == Ant.Carried.WASTE:
		return Deed.PUT_DOWN_WASTE
	if ant.carried == Ant.Carried.PEBBLE:
		return Deed.PUT_DOWN_PEBBLE
	if ant.carried == Ant.Carried.RESIN:
		return Deed.STICK_RESIN if is_in_nest and ant.position.distance_to(world.nest.store_near(ant.position).place) <= granary_reach else Deed.PUT_DOWN_RESIN
	if ant.carried == Ant.Carried.SNIPPET:
		var plot := world.garden().plot_at(ant, world.nest) if is_in_nest else null
		return Deed.LAY_LEAF if plot != null and plot.is_tended else Deed.PUT_DOWN_SNIPPET
	if ant.carried == Ant.Carried.APHID:
		return Deed.PUT_DOWN_APHID
	if ant.carried == Ant.Carried.APHID_EGGS:
		return Deed.PUT_DOWN_APHID_EGGS
	if ant.plant_id >= 0:
		# Up on a plant there is nothing but what hangs there. Whatever it has in its jaws it may let fall from up there.
		if world.aphids().larva_near(ant, world) != null:
			return Deed.THROW_OFF
		if world.climbing().seed_near(ant, world) >= 0:
			return Deed.TAKE_FOOD
		if world.nectar().near(ant, world) >= 0 and world.foods().is_thirsty(ant, world.colony):
			return Deed.DRINK
		return _at_herd(ant, world)
	if world.snow().stiff_near(world.scenes[ant.scene_id], ant.position, take_reach) != null:
		return Deed.TAKE_ANT
	if world.sharing().taker_for(ant, world) != Sharing.Taker.NOBODY:
		return Deed.GIVE_SIP
	if world.brood().nearest(world.colony, ant.scene_id, ant.position, take_reach) != null:
		return Deed.TAKE_LARVA
	var scene := world.scenes[ant.scene_id]
	if _insect_to_pull(ant, world) != null:
		return Deed.TAKE_HOLD
	if _meat_near(ant, world):
		return Deed.TAKE_MEAT
	# For leaf-cutters nothing of that is food. But a seed can be planted, and what grows from it has leaves.
	var is_any_good := not world.nest.lives_on_fungus
	if is_any_good and (scene.loose_crumb_near(ant.position, take_reach) >= 0 or scene.remains_near(ant.position, food_reach) != null):
		return Deed.TAKE_FOOD
	if not is_in_nest:
		var source := world.surface.food_near(ant.position, food_reach)
		if source != null and (is_any_good or Plant.from_crumb(source.kind) >= 0):
			return Deed.TAKE_FOOD
		if world.surface.drop_near(ant.position, food_reach) != null and world.foods().is_thirsty(ant, world.colony):
			return Deed.DRINK
		if world.waste().piece_near(world.surface, ant.position, take_reach) != null and world.seasons().snow < 0.5:
			return Deed.TAKE_WASTE
		if world.cutting().piece_near(world.surface, ant.position) != null and world.seasons().snow < 0.5:
			return Deed.TAKE_SNIPPET
		if Aphids.stray_near(ant.position, world.surface, take_reach) != null:
			return Deed.TAKE_APHID
		if world.resin().is_in_reach(world.surface, ant.position):
			return Deed.TAKE_RESIN
		if world.paving().has_one_at(ant.position, world.surface, take_reach) and world.seasons().snow < 0.5:
			return Deed.TAKE_PEBBLE
		# Under the snow nobody gets at it.
		var litter := world.surface.litter
		if litter != null and world.seasons().snow < 0.5 and litter.has_some_at(ant.position):
			return Deed.TAKE_LITTER
		return Deed.TAKE_NEEDLES if world.roof().has_needles_at(ant.position, world.surface) else _deed_for_row(ant, world)
	if _fungus_near(ant, world) and world.waste().piece_near(world.nest, ant.position, take_reach * 0.6) == null:
		return Deed.TAKE_FUNGUS
	var store := world.nest.store_near(ant.position)
	var is_at_food := ant.position.distance_to(store.place) <= granary_reach and world.colony.is_a_crumb(store.food)
	# What nobody needs lies mostly around the heap. Right at the heap it is the food that counts.
	if world.waste().piece_near(world.nest, ant.position, take_reach) != null \
			and (not is_at_food or ant.position.distance_to(world.nest.floor_below(store.place)) > world.nest.heap_edge(store) + BESIDE_HEAP):
		return Deed.TAKE_WASTE
	if is_at_food:
		return Deed.TAKE_FOOD
	if world.resin().is_in_reach(world.nest, ant.position):
		return Deed.TAKE_RESIN
	if world.paving().has_one_at(ant.position, world.nest, take_reach):
		return Deed.TAKE_PEBBLE
	var heap := Aphids.heap_near(world.nest, ant.position, granary_reach)
	if heap != null:
		return Deed.TAKE_APHID if heap.young > 0 else Deed.TAKE_APHID_EGGS
	var is_at_dirt := world.nest.has_dirt_near(NestSim.nose_of(ant), take_reach)
	# While there is danger, closing the tunnel is what matters.
	if is_at_dirt and not world.nest.is_alarmed and not world.raids().is_about():
		return Deed.TAKE_DIRT
	# Closing comes before taking somebody along. Some worker with nothing to do is nearly always about, and in v0.11.5 one often took that one along instead of closing the tunnel. A tap still does (act).
	if world.closing().plug_behind(ant, world) != null:
		return Deed.CLOSE_TUNNEL
	if world.leading().who_could_come(ant, world) != null:
		return Deed.TAKE_ALONG
	if is_at_dirt:
		return Deed.TAKE_DIRT
	return _deed_for_row(ant, world)


# A queen among her workers lays, and gives the first of her brood what she still has of her own. One that the player has steered ever since she founded the nest carries earth as well.
func _deed_for_queen(ant: Ant, world: World) -> Deed:
	if ant.carried == Ant.Carried.SPOIL:
		return Deed.PUT_DOWN_DIRT
	var alone := world.first_brood
	if alone != null:
		var deed := alone.deed_inside(ant, world)
		if deed != Deed.NONE and (deed != Deed.TAKE_DIRT or world.nest.queen.is_founder):
			return deed
	if world.can_queen_lay(ant):
		return Deed.LAY_EGG
	return Deed.TAKE_DIRT if world.nest.queen.is_founder and world.nest.has_dirt_near(NestSim.nose_of(ant), take_reach) else Deed.NONE


# Where there is nothing else to do it takes others along, or sends them home.
func _deed_for_row(ant: Ant, world: World) -> Deed:
	if world.leading().who_could_come(ant, world) != null:
		return Deed.TAKE_ALONG
	if ant.caste == Ant.Caste.WORKER and ant.scene_id == world.surface.id and Kin.can_begin_nest(ant, world):
		return Deed.BREAK_GROUND
	return Deed.SEND_HOME if world.leading().has_leader(ant) else Deed.NONE


# One tick with the button held or not. Whatever is done in one go is done as the finger
# lands. Nothing else happens until it has lifted, so that a crumb is not taken up and put
# down again by turns.
#
# Clay is pressed into walls for as long as the button is held, and the ant may run along them meanwhile (Clay).
#
# Closing a tunnel takes a while, so that nobody does it by mistake. While the button is held
# for that the ant may run on: the earth comes down wherever it has got to by then.
func act(ant: Ant, is_held: bool, world: World) -> void:
	ant.bites_strangers = is_held and (Brawl.stranger_in_reach(ant, _strangers_of(ant, world)) != null or Brawl.can_bite_queen(ant, world))
	ant.is_biting = is_held and (ant.bites_strangers or (ant.caste == Ant.Caste.SOLDIER and world.raids_for(ant.scene_id).is_in_bite(ant)))
	if not is_held:
		if ant.closing_time > 0.0 and ant.closing_time < A_SHORT_TAP and world.leading().who_could_come(ant, world) != null and deed_for(ant, world) == Deed.CLOSE_TUNNEL:
			_do(Deed.TAKE_ALONG, ant, world)
		ant.closing_time = 0.0
		ant.is_pressing = false
		ant.is_calling = false
		if ant.is_building:
			ant.is_building = false
			ant.wall_path.clear()
			if not ant.has_built and ant.carried == Ant.Carried.SPOIL and ant.position.distance_to(ant.pressed_at) < A_TAP:
				_do(Deed.PUT_DOWN_DIRT, ant, world)
	elif not ant.was_acting:
		var deed := deed_for(ant, world)
		if deed == Deed.TAKE_ALONG:
			ant.is_calling = true
		if (deed == Deed.CLOSE_TUNNEL and ant.caste != Ant.Caste.WINGED) or deed == Deed.BREAK_GROUND or deed == Deed.SEND_HOME or (deed == Deed.FILL_HOLE and ant.carried == Ant.Carried.NOTHING):
			ant.closing_time = 1e-6
		elif deed == Deed.FILL_HOLE:
			world.plugging.drop_in(ant, Plugging.hole_for(ant, world), world.hauling())
			world.report(SimEvent.Type.SPOIL_DROPPED, ant.scene_id, world.surface.nose_place(ant), ant.id)
		elif deed == Deed.BUILD_WALL:
			ant.is_building = true
			ant.has_built = false
			ant.pressed_at = ant.position
			ant.wall_path.clear()
		else:
			_do(deed, ant, world)
	elif ant.closing_time > 0.0 and ant.caste == Ant.Caste.WORKER and ant.scene_id == world.surface.id and deed_for(ant, world) == Deed.BREAK_GROUND:
		world.break_ground_on_foot(ant)
	elif ant.closing_time > 0.0 and ant.caste == Ant.Caste.WINGED:
		if deed_for(ant, world) == Deed.BREAK_GROUND:
			world.founding.break_ground(ant, world, world.tick_seconds)
	elif ant.is_calling:
		var other := world.leading().who_could_come(ant, world)
		if other != null:
			_do(Deed.TAKE_ALONG, ant, world)
	elif ant.closing_time > 0.0 and deed_for(ant, world) == Deed.SEND_HOME:
		ant.closing_time += world.tick_seconds
		if ant.closing_time >= world.closing().close_time:
			ant.closing_time = 0.0
			world.leading().disband(world)
	elif ant.closing_time > 0.0 and ant.scene_id == SceneSim.SceneId.SURFACE:
		var hole := Plugging.hole_for(ant, world) if world.plugging != null and ant.move_intent == Vector2.ZERO else null
		if hole != null:
			ant.digging = true
			world.plugging.scrape(hole, world.tick_seconds)
	elif ant.closing_time > 0.0:
		world.closing().press(ant, world, world.tick_seconds)
	ant.was_acting = is_held


func _do(deed: Deed, ant: Ant, world: World) -> void:
	var scene := world.scenes[ant.scene_id]
	match deed:
		Deed.TAKE_OFF:
			world.swarming().take_off(ant, world)
		Deed.LAND:
			world.swarming().land(ant)
		Deed.TAKE_ALONG:
			var other := world.leading().who_could_come(ant, world)
			world.leading().take_along(other, ant)
			world.report(SimEvent.Type.ANT_CALLED, ant.scene_id, other.position, other.id)
		Deed.SHED_WINGS when world.founding == null:
			world.wants_nest = ant.id  # Kin sees to that.
		Deed.SHED_WINGS:
			world.founding.shed_wings(ant, world)
		Deed.LAY_EGG:
			world.let_queen_lay(ant)
		Deed.FEED_LARVAE when ant.caste == Ant.Caste.WINGED:
			world.founder().feed(ant, world)
		Deed.CLOSE_TUNNEL when ant.caste == Ant.Caste.WINGED:
			world.founding.fill_shaft(ant, world)
		Deed.TAKE_LARVA:
			var larva := world.brood().nearest(world.colony, ant.scene_id, ant.position, take_reach)
			world.brood().take(ant, larva)
		Deed.FOUND_NURSERY:
			var first := ant.larva
			world.brood().let_go(ant)
			world.brood().found_nursery(ant, world)
			first.place = scene.nose_place(ant)
			world.brood().put_to_bed(first, world.colony, world.nest)
		Deed.TAKE_NEEDLES:
			ant.carried = Ant.Carried.NEEDLES
		Deed.PUT_DOWN_NEEDLES:
			world.roof().let_go(ant, world)
		Deed.LAY_ROOF:
			var gap := world.roof().gap_for(ant, world)
			world.roof().lay_what_it_has(ant, gap[0], gap[1], world)
		Deed.PUT_DOWN_LARVA:
			var larva := ant.larva
			world.brood().let_go(ant)
			larva.place = scene.nose_place(ant)
			if scene == world.nest and Brood.is_in_nursery(larva.place, world.nest):
				world.brood().put_to_bed(larva, world.colony, world.nest)
			else:
				world.brood().leave_yours(larva, world)
		Deed.TAKE_FOOD:
			_take_crumb(ant, world)
			ant.carried = Ant.Carried.FOOD
			ant.is_scouting = false
		Deed.GIVE_SIP:
			world.sharing().give_by_hand(ant, world)
		Deed.LAY_LEAF:
			world.garden().lay_leaf(ant.snippet, world.garden().plot_at(ant, world.nest), world.nest)
			ant.carried = Ant.Carried.NOTHING
			ant.snippet = null
			world.report(SimEvent.Type.LEAF_LAID, ant.scene_id, NestSim.nose_of(ant), ant.id)
		Deed.TAKE_FUNGUS:
			world.garden().take_bit(world.garden().plot_at(ant, world.nest), world.nest)
			ant.carried = Ant.Carried.FUNGUS
			world.report(SimEvent.Type.FUNGUS_TAKEN, ant.scene_id, NestSim.nose_of(ant), ant.id)
		Deed.PUT_DOWN_FUNGUS, Deed.FOUND_GARDEN:
			ant.carried = Ant.Carried.NOTHING
			# On a wall or outside it withers at once.
			if scene == world.nest and (world.garden().plot_at(ant, world.nest) != null or world.garden().laid_here(ant, world.nest) >= 0):
				world.garden().lay_down(ant, world.nest, _pieces_for_garden(world))
				if deed == Deed.FOUND_GARDEN:
					world.report(SimEvent.Type.GARDEN_BEGUN, ant.scene_id, NestSim.nose_of(ant), ant.id)
			world.report(SimEvent.Type.FUNGUS_LAID, ant.scene_id, scene.nose_place(ant), ant.id)
		Deed.PLANT_FUNGUS:
			world.founder().plant(ant, world)
		Deed.TAKE_SNIPPET:
			world.cutting().take(ant, world.surface)
		Deed.PUT_DOWN_SNIPPET:
			world.cutting().let_go(ant, world)
		Deed.DRINK when ant.plant_id >= 0 and world.nectar().near(ant, world) < 0:
			world.aphids().tap(ant, world.aphids().near(ant, world), world)
		Deed.DRINK when ant.plant_id >= 0:
			world.nectar().drink(ant, world.nectar().near(ant, world), world)
		Deed.TAKE_APHID when ant.plant_id >= 0:
			world.aphids().take(ant, world.aphids().near(ant, world))
		Deed.TAKE_APHID when scene == world.nest:
			world.aphids().take_young(ant, Aphids.heap_near(world.nest, ant.position, granary_reach))
		Deed.TAKE_APHID:
			world.aphids().take_stray(ant, Aphids.stray_near(ant.position, world.surface, take_reach), world.surface)
		Deed.PUT_DOWN_APHID when scene == world.surface:
			world.aphids().settle(ant, world)
		Deed.PUT_DOWN_APHID, Deed.PUT_DOWN_APHID_EGGS:
			world.aphids().let_go(ant, world)
		Deed.THROW_OFF:
			world.aphids().throw_off(world.aphids().larva_near(ant, world), ant, world)
		Deed.TAKE_APHID_EGGS when ant.plant_id >= 0:
			world.aphids().take_eggs(ant, world.aphids().near(ant, world))
		Deed.TAKE_APHID_EGGS:
			world.aphids().take_from_heap(ant, Aphids.heap_near(world.nest, ant.position, granary_reach))
		Deed.DRINK:
			world.foods().drink(ant, world.surface.drop_near(ant.position, food_reach), world.colony)
		Deed.TAKE_HOLD:
			world.foods().take_hold(ant, _insect_to_pull(ant, world), world.surface)
		Deed.LET_GO:
			ant.insect_id = -1
		Deed.TAKE_LITTER:
			world.surface.litter.take(ant)
		Deed.PUT_DOWN_LITTER:
			world.surface.litter.let_go(ant)
		Deed.TAKE_ANT:
			world.snow().take(ant, world.snow().stiff_near(scene, ant.position, take_reach), scene)
		Deed.PUT_DOWN_ANT:
			world.snow().let_go(ant, world)
		Deed.TAKE_WASTE:
			world.waste().take(ant, world.waste().piece_near(scene, ant.position, take_reach), scene)
		Deed.PUT_DOWN_WASTE:
			world.waste().put_down(ant, world)
		Deed.TAKE_PEBBLE:
			world.paving().take(ant, scene)
		Deed.PUT_DOWN_PEBBLE:
			world.paving().let_go(ant, world)
		Deed.TAKE_RESIN:
			world.resin().take(ant, scene)
			ant.is_scouting = false
		Deed.PUT_DOWN_RESIN:
			world.resin().let_go(ant, world)
		Deed.STICK_RESIN:
			world.resin().stick(ant, world.nest)
		Deed.TAKE_MEAT:
			_take_piece(ant, world)
		Deed.PUT_DOWN_MEAT:
			world.report(SimEvent.Type.CRUMB_DROPPED, ant.scene_id, scene.jaws_place(ant), ant.id)
			scene.let_fall(ant)
		Deed.STORE_MEAT:
			var larder := _nearest_larder(ant, world)
			world.foods().store_piece(ant, world, larder)
			world.hoarding().lay_your_meat(larder, world)
		Deed.FOUND_LARDER:
			var floor_goes := world.nest.floor_ends(ant.position)
			var its_place := world.nest.floor_below(Vector2(clampf(ant.position.x, floor_goes.x + STORE_FLOOR / 3.0, floor_goes.y - STORE_FLOOR / 3.0), ant.position.y - 0.4))
			if world.nest.larders.size() >= MOST_STORES:
				world.foods().give_up_larder(_larder_to_give_up(world), world.nest)
			var new_larder := NestSim.Store.new(its_place)
			world.nest.larders.append(new_larder)
			world.foods().store_piece(ant, world, new_larder)
			world.hoarding().lay_your_meat(new_larder, world)
		Deed.PUT_DOWN_FOOD:
			ant.carried = Ant.Carried.NOTHING
			if ant.plant_id >= 0:
				world.climbing().let_fall(scene.jaws_place(ant), ant.perch.z, ant.load_kind, world, true)
				return
			if scene == world.nest and world.nest.lives_on_fungus and world.waste().is_on:
				# Nobody needs it here. It goes to the waste heap, and grows there.
				world.waste().add(Waste.Of.SEED, scene, world.nest.floor_below(scene.jaws_place(ant)), ant.load_kind)
				return
			scene.drop_crumb(scene.jaws_place(ant), ant.load_kind, true)
			world.report(SimEvent.Type.CRUMB_DROPPED, ant.scene_id, scene.jaws_place(ant), ant.id)
		Deed.TAKE_DIRT:
			var taken := world.nest.take_dirt(NestSim.nose_of(ant), world.hauling().cells_per_load(world.nest.terrain, true),
				Hauling.GRASP if world.founding == null else Founding.GATHERS_WITHIN, true, world.founding == null)
			if not taken.is_empty():
				ant.carried = Ant.Carried.SPOIL
				ant.load_cells = taken.size()
				ant.load_clay = world.nest.clay_taken
				world.report(SimEvent.Type.SPOIL_TAKEN, ant.scene_id, NestSim.nose_of(ant), ant.id)
		Deed.PRESS_CLAY:
			ant.is_pressing = true
		Deed.PUT_DOWN_DIRT:
			if scene == world.nest:
				if world.walling().put_down(ant, world):
					return  # It is part of what is being built there.
				world.nest.put_dirt(NestSim.nose_of(ant), ant.load_cells, ant.load_clay)
				if world.walling().laid_here(ant, world.nest) > 0:
					world.nest.spoil.back().is_yours = true
				world.report(SimEvent.Type.DIRT_PUT_DOWN, ant.scene_id, NestSim.nose_of(ant), ant.id)
			else:
				world.hauling().drop_by_hand(ant, world.surface)
				world.report(SimEvent.Type.SPOIL_DROPPED, ant.scene_id, world.surface.jaws_place(ant), ant.id)
			ant.carried = Ant.Carried.NOTHING
		Deed.CLOSE_GALLERY:
			world.thieves().close(world)
		Deed.FEED_LARVAE:
			world.nursing().feed(ant, ant.position, world)
		Deed.RAISE_QUEEN:
			world.rearing().give(ant, world.rearing().larva_for(ant, world), world)
		Deed.FOUND_STORE:
			ant.carried = Ant.Carried.NOTHING
			var ends := world.nest.floor_ends(ant.position)
			# Not right at a wall, so that there is room for a heap.
			var middle := Vector2(clampf(ant.position.x, ends.x + STORE_FLOOR / 3.0, ends.y - STORE_FLOOR / 3.0), ant.position.y - 0.4)
			world.nest.share_out(world.colony.food)
			_make_room_for_store(world)
			var begun := NestSim.Store.new(middle)
			world.nest.stores.append(begun)
			world.nest.way_in = world.nest.way_to_store(world.movement())
			world.store_crumb(ant)
			world.hoarding().lay_yours(begun, world)
		Deed.STORE_FOOD:
			ant.carried = Ant.Carried.NOTHING
			var store := world.nest.store_near(ant.position)
			world.store_crumb(ant)
			world.hoarding().lay_yours(store, world)
		Deed.FEED_QUEEN:
			world.nest.queen.take_crumb(ant.carried == Ant.Carried.MEAT or ant.carried == Ant.Carried.FUNGUS or not world.foods().is_on, ant.load_kind)
			ant.carried = Ant.Carried.NOTHING
			if not world.eating().is_on:
				world.colony.feed_queen()
			world.report(SimEvent.Type.QUEEN_FED, ant.scene_id, scene.nose_place(ant), ant.id)


# What the button does with a piece of fungus: it is as good as meat, and goes back to where it grows, or into another chamber.
func _where_fungus_goes(ant: Ant, world: World) -> Deed:
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		return Deed.PUT_DOWN_FUNGUS
	var to_larva := _to_hungry_larva(ant, world)
	var to_queen := ant.position.distance_to(world.nest.queen.mouth()) if not world.colony.is_queen_dead else INF
	var raised := world.rearing().larva_for(ant, world)
	if raised != null and (raised.pieces > 0 or raised.place.distance_to(ant.position) < to_queen):
		return Deed.RAISE_QUEEN
	if to_larva <= take_reach and to_larva < to_queen:
		return Deed.FEED_LARVAE
	if to_queen <= granary_reach:
		return Deed.FEED_QUEEN
	if world.garden().laid_here(ant, world.nest) >= _pieces_for_garden(world) - 1:
		return Deed.FOUND_GARDEN
	return Deed.PUT_DOWN_FUNGUS


# So many pieces laid down in another chamber are a garden: as many as it takes crumbs for a store (Hoarding).
static func _pieces_for_garden(world: World) -> int:
	return maxi(int(world.hoarding().tips_from), 1) if world.hoarding().is_on else 1


# Whether there is a piece of it to be had where the ant is.
func _fungus_near(ant: Ant, world: World) -> bool:
	if not world.garden().is_on or ant.scene_id != SceneSim.SceneId.NEST:
		return false
	var plot := world.garden().plot_at(ant, world.nest)
	return plot != null and world.garden().spare_in(plot) > 0


# The ants of the other colony that are where this one is (Rivals): in their nest everybody who lives there.
static func _strangers_of(ant: Ant, world: World) -> Array[Ant]:
	return world.nest.ants if ant.is_abroad else world.scenes[ant.scene_id].others


# In the nest of another colony one takes what there is, and puts down what one has. Nobody helps there with the brood or with the stores.
func _deed_abroad(ant: Ant, world: World) -> Deed:
	match ant.carried:
		Ant.Carried.LARVA:
			return Deed.PUT_DOWN_LARVA
		Ant.Carried.FOOD:
			return Deed.PUT_DOWN_FOOD
		Ant.Carried.MEAT:
			return Deed.PUT_DOWN_MEAT
		Ant.Carried.SPOIL:
			return Deed.PUT_DOWN_DIRT
		Ant.Carried.FUNGUS:
			return Deed.PUT_DOWN_FUNGUS
		Ant.Carried.NOTHING when ant.caste == Ant.Caste.WORKER:
			if world.brood().nearest(world.colony, ant.scene_id, ant.position, take_reach) != null:
				return Deed.TAKE_LARVA
			if _meat_near(ant, world):
				return Deed.TAKE_MEAT
			var store := world.nest.store_near(ant.position)
			if world.nest.loose_crumb_near(ant.position, take_reach) >= 0 or (ant.position.distance_to(store.place) <= granary_reach and world.colony.is_a_crumb(store.food)):
				return Deed.TAKE_FOOD
			if _fungus_near(ant, world):
				return Deed.TAKE_FUNGUS
			if world.closing().plug_behind(ant, world) != null:
				return Deed.CLOSE_TUNNEL
	return Deed.NONE


# The ant that the player could go on as now, or null: for a worker the nearest soldier that is close
# enough, and for a soldier the nearest worker. That has a button of its own (CasteButton). Whoever
# has something in its jaws is left alone, the player's ant as well. Among leaf-cutters it is a worker, a soldier and a tiny one in turn, and whichever of them is not there is left out.
func other_to_go_on_as(ant: Ant, world: World) -> Ant:
	if ant.carried != Ant.Carried.NOTHING or ant.altitude > 0.0:
		return null
	if ant == world.nest.queen.walker:
		return _next_after_queen(ant, world) if world.founding == null else null
	if ant.caste == Ant.Caste.WINGED:
		return _nearest_of_caste(Ant.Caste.WORKER, ant, world)
	for i in range(1, IN_TURN.size()):
		var caste := IN_TURN[(IN_TURN.find(ant.caste) + i) % IN_TURN.size()]
		# Their queen is there for them from anywhere in the nest.
		var other := _nearest_of_caste(caste, ant, world) if caste != Ant.Caste.WINGED else _queen_for(ant, world)
		if other != null:
			return other
	return null


# The queen of the nest that an ant is in, or null.
func _queen_for(ant: Ant, world: World) -> Ant:
	if ant.scene_id != world.nest.id or ant.is_abroad or world.founding != null or world.colony.is_queen_dead or world.nest.queen.doing == Queen.Doing.BITTEN:
		return null
	return world.nest.queen.as_ant()


# After the queen it is the worker again that the player was before, wherever she has got to. If that was a soldier, or a tiny one, it is the nearest to where that one is. And if
# there was nobody before her, or nobody is left of that, it is the nearest to her, however far away: rather somebody with nothing in her jaws, and rather one that is at home.
func _next_after_queen(her: Ant, world: World) -> Ant:
	var before := world.find_ant(world.left_for_queen) if world.left_for_queen >= 0 else null
	if before != null and before.caste == Ant.Caste.WORKER and not before.is_abroad:
		return before
	var near := before.position if before != null and before.scene_id == world.nest.id and not before.is_abroad else her.position
	for scene: SceneSim in world.scenes:
		for caste: Ant.Caste in [Ant.Caste.WORKER, Ant.Caste.GARDENER, Ant.Caste.SOLDIER]:
			for is_free: bool in [true, false]:
				var place := near if scene == world.nest else (scene as SurfaceSim).entrances[0].place
				var other := SpatialIndex.nearest_of(scene.ants, place, INF, func(one: Ant) -> bool: return one.caste == caste and (not is_free or one.carried == Ant.Carried.NOTHING))
				if other != null:
					return other
	return null


func _nearest_of_caste(caste: Ant.Caste, ant: Ant, world: World) -> Ant:
	return SpatialIndex.nearest_of(world.nest.visitors if ant.is_abroad else world.scenes[ant.scene_id].ants, ant.position, go_on_reach,
		func(other: Ant) -> bool: return other != ant and other.caste == caste and other.carried == Ant.Carried.NOTHING)


# How far it is to the nearest larva that would take something to eat, in tiles, or INF.
func _to_hungry_larva(ant: Ant, world: World) -> float:
	var nearest := INF
	for larva in world.colony.larvae:
		if larva.scene_id == ant.scene_id and world.colony.is_due(larva, HUNGRY_FROM):
			nearest = minf(nearest, larva.place.distance_to(ant.position))
	return nearest


# The insect beside the ant, if it is of any use to take hold of that: if the ant can drag it all by
# itself, or if there are others who pull as well. Else null: whoever finds one alone bites off a piece
# and goes for help.
func _insect_to_pull(ant: Ant, world: World) -> Insect:
	if ant.scene_id != SceneSim.SceneId.SURFACE or world.nest.lives_on_fungus:
		return null
	var insect := world.surface.insect_near(ant.position, take_reach)
	if insect != null and Foods.is_others(insect, world):
		return null
	if insect == null or insect.is_home or insect.holders >= insect.places():
		return null
	return insect if insect.holders > 0 or world.foods().is_light_enough(insect) else null


# Whether there is a piece of meat to be had here: from an insect, from something that has died, one
# that lies about, or from the larder.
func _meat_near(ant: Ant, world: World) -> bool:
	if not world.foods().is_on or world.nest.lives_on_fungus:
		return false
	var scene := world.scenes[ant.scene_id]
	var body := scene.remains_near(ant.position, food_reach)
	if scene.loose_meat_near(ant.position, take_reach) >= 0 or (body != null and body.is_meat()):
		return true
	if scene == world.surface:
		return world.surface.insect_near(ant.position, take_reach) != null
	return _larder_near(ant, world) != null


func _larder_near(ant: Ant, world: World) -> NestSim.Store:
	for larder in world.nest.larders:
		if larder.place.distance_to(ant.position) <= granary_reach and world.colony.is_a_crumb(larder.food):
			return larder
	return null


func _take_piece(ant: Ant, world: World) -> void:
	var scene := world.scenes[ant.scene_id]
	var loose := scene.loose_meat_near(ant.position, take_reach)
	var body := scene.remains_near(ant.position, food_reach)
	if loose >= 0:
		scene.loose_meat.remove_at(loose)
	elif body != null and body.is_meat():
		body.crumbs -= 1
		world.report(SimEvent.Type.MEAT_CUT, scene.id, ant.position, ant.id)
	elif scene == world.surface:
		world.foods().cut(ant, world.surface.insect_near(ant.position, take_reach), world)
		return
	else:
		world.foods().take_piece(_larder_near(ant, world), ant, world)
	ant.carried = Ant.Carried.MEAT


# What the button does with a piece of meat: larvae, the queen and the larder are often close together,
# so it is whatever is nearest.
func _where_meat_goes(ant: Ant, world: World) -> Deed:
	if ant.scene_id == SceneSim.SceneId.SURFACE:
		return Deed.PUT_DOWN_MEAT
	var to_larva := _to_hungry_larva(ant, world)
	var to_queen := ant.position.distance_to(world.nest.queen.mouth()) if not world.colony.is_queen_dead else INF
	var to_larder := ant.position.distance_to(_nearest_larder(ant, world).place)
	var raised := world.rearing().larva_for(ant, world)
	# She who has had some already gets the next, even if the queen strolls by.
	if raised != null and (raised.pieces > 0 or raised.place.distance_to(ant.position) < minf(to_larder, to_queen)):
		return Deed.RAISE_QUEEN
	if to_larva <= take_reach and to_larva < minf(to_larder, to_queen):
		return Deed.FEED_LARVAE
	if minf(to_larder, to_queen) > granary_reach:
		return Deed.FOUND_LARDER if _can_found_larder(ant, world) else Deed.PUT_DOWN_MEAT
	return Deed.FEED_QUEEN if to_queen < to_larder else Deed.STORE_MEAT


# The larder that a piece of meat would go into here: whichever is nearest.
func _nearest_larder(ant: Ant, world: World) -> NestSim.Store:
	var nearest := world.foods().larder_of(world.nest)
	for larder in world.nest.larders:
		if larder.place.distance_to(ant.position) < nearest.place.distance_to(ant.position):
			nearest = larder
	return nearest


# Whether a piece of meat that the ant puts down here is the first of a new larder. The brood is not in its way: meat lies beside that anyway.
func _can_found_larder(ant: Ant, world: World) -> bool:
	var nest := world.nest
	if not world.hoarding().is_on or (nest.larders.size() >= MOST_STORES and _larder_to_give_up(world) == null) or ant.is_in_dirt or ant.normal.y > -0.7:
		return false
	var ends := nest.floor_ends(ant.position)
	if ends.y - ends.x < STORE_FLOOR or ant.position.y < Hoarding.BELOW_TOP:
		return false
	for larder in nest.larders:
		if larder.place.distance_to(ant.position) < LARDERS_APART and _is_on_floor(larder.place, ends, ant, nest):
			return false
	return not nest.stores.any(func(store: NestSim.Store) -> bool: return store.place.distance_to(ant.position) < LARDER_FROM_STORE and _is_on_floor(store.place, ends, ant, nest))


# One that is empty and not in use any more, or null.
func _larder_to_give_up(world: World) -> NestSim.Store:
	for larder in world.nest.larders:
		if larder != world.nest.chosen_larder and larder != world.foods().larder_of(world.nest) and larder.food < world.nest.crumb_size:
			return larder
	return null


# How many of the three crumbs or larvae lie here already that the player has to lay in a chamber before the others bring theirs, if what the player's ant has in its
# jaws now would be the next of them, or else -1. For the button's sign.
func laid_here(deed: Deed, ant: Ant, world: World) -> int:
	if ant != null and (deed == Deed.PUT_DOWN_DIRT or deed == Deed.BUILD_WALL):
		var loads := world.walling().laid_here(ant, world.nest)
		return loads if loads > 0 else -1
	if ant == null or not world.hoarding().is_on:
		return -1
	match deed:
		Deed.PUT_DOWN_FUNGUS, Deed.FOUND_GARDEN:
			return world.garden().laid_here(ant, world.nest) if ant.scene_id == SceneSim.SceneId.NEST else -1
		Deed.PUT_DOWN_LARVA, Deed.FOUND_NURSERY:
			return world.brood().laid_here(ant, world) if ant.scene_id == SceneSim.SceneId.NEST else -1
		Deed.FOUND_STORE, Deed.FOUND_LARDER:
			return 0
		Deed.STORE_MEAT:
			var larder := _nearest_larder(ant, world)
			return larder.yours if world.hoarding().meat_still_to_come(larder, world) > 0 else -1
		Deed.STORE_FOOD:
			var store := world.nest.store_near(ant.position)
			return store.yours if world.hoarding().still_to_come(store, world.nest) > 0 else -1
	return -1


# Whether a crumb that the ant puts down here is the first of a new store.
func _can_found_store(ant: Ant, nest: NestSim) -> bool:
	if (nest.stores.size() >= MOST_STORES and _store_to_give_up(nest) == null) or ant.is_in_dirt or ant.normal.y > -0.7:
		return false
	var ends := nest.floor_ends(ant.position)
	if ends.y - ends.x < STORE_FLOOR or ant.position.y < Hoarding.BELOW_TOP:
		return false  # Nor at the rim of an entrance: what lies beside that is the ground outside.
	# What lies in another chamber does not matter, however close that is through the earth. Until v0.11 it did, and in every third nest the empty chamber was no good.
	for store in nest.stores:
		if store.place.distance_to(ant.position) < STORES_APART and _is_on_floor(store.place, ends, ant, nest):
			return false
	return nest.nursery.distance_to(ant.position) >= FROM_BROOD or not _is_on_floor(nest.nursery, ends, ant, nest)


# Whether a place is above the same floor as the ant is on, which goes from `ends`.x to `ends`.y.
func _is_on_floor(place: Vector2, ends: Vector2, ant: Ant, nest: NestSim) -> bool:
	return place.x > ends.x - ALONG_FLOOR and place.x < ends.y + ALONG_FLOOR and absf(nest.floor_below(place).y - nest.floor_below(ant.position + ant.normal * 0.2).y) < ALONG_FLOOR


# One that is empty, because everything has been carried over to another one (Hoarding), or null.
func _store_to_give_up(nest: NestSim) -> NestSim.Store:
	for store in nest.stores:
		if nest.main_store != null and store != nest.main_store and store != nest.chosen_store and store.food < nest.crumb_size:
			return store
	return null


func _make_room_for_store(world: World) -> void:
	if world.nest.stores.size() >= MOST_STORES:
		world.nest.stores.erase(_store_to_give_up(world.nest))


# What the button does at a herd of aphids: the ant drinks until its crop is full, or until none has a drop left. Then it takes up some of their
# eggs, if there are any, or one of them.
func _at_herd(ant: Ant, world: World) -> Deed:
	var herd := world.aphids().near(ant, world)
	if herd == null:
		return Deed.NONE
	if world.aphids().has_drop_for(ant, herd, world):
		return Deed.DRINK
	if herd.eggs > 0:
		return Deed.TAKE_APHID_EGGS
	return Deed.TAKE_APHID if herd.count >= 1.0 else Deed.NONE


# What the crumb is of that the ant would take up here, for the button's sign.
func kind_here(ant: Ant, world: World) -> Crumb.Kind:
	if ant.plant_id >= 0:
		return world.surface.plants.find(ant.plant_id).crumb() as Crumb.Kind
	var scene := world.scenes[ant.scene_id]
	var loose := scene.loose_crumb_near(ant.position, take_reach)
	if loose >= 0:
		return (scene.loose_kinds[loose] if loose < scene.loose_kinds.size() else 0) as Crumb.Kind
	var body := scene.remains_near(ant.position, food_reach)
	if body != null:
		return body.kind
	if scene == world.surface:
		var source := world.surface.food_near(ant.position, food_reach)
		return source.kind if source != null else Crumb.Kind.GRASS_SEED
	return world.nest.store_near(ant.position).next()


# Takes the crumb away from wherever the ant has found it: deed_for() has made sure that
# there is one.
func _take_crumb(ant: Ant, world: World) -> void:
	if ant.plant_id >= 0:
		ant.load_kind = world.climbing().pick(ant, world.climbing().seed_near(ant, world), world) as Crumb.Kind
		return
	var scene := world.scenes[ant.scene_id]
	var loose := scene.loose_crumb_near(ant.position, take_reach)
	var body := scene.remains_near(ant.position, food_reach)
	if loose >= 0:
		ant.load_kind = scene.take_loose_crumb(loose)
	elif body != null:
		body.crumbs -= 1
		ant.load_kind = body.kind
	elif scene == world.surface:
		var source := world.surface.food_near(ant.position, food_reach)
		source.crumbs -= 1
		ant.load_kind = source.kind
	else:
		ant.load_kind = world.colony.take_crumb(world.nest.store_near(ant.position))
		world.report(SimEvent.Type.FOOD_TAKEN, scene.id, ant.position, ant.id)
