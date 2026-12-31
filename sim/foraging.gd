# sim/foraging.gd
# How workers find food (DESIGN.md §5, §6.3, §7.3, §15.2): what makes an idle one go
# out, which way it goes on the surface, by the smell of food, by scent or by chance,
# and how it finds home.
#
# Few go out by themselves, to scout. They pay no heed to trails, so that there is
# always somebody looking for new food. The others wait in the nest until they come
# across a trail, and follow it.
#
# Ants choose now and then rather than all the time: after every stride, and after
# every rest. In between they keep to the way they have chosen. Movement does the
# walking.
class_name Foraging
extends RefCounted

# The keys this class reads from the "foraging" section of data/tuning.json: those
# that must be above 0, and those that may be 0 too.
# In winter ants sit no further than this from the middle of the nursery, in tiles along the walls.
const HUDDLE := 5.0
# As long as there are no more of them than this they all sit on the floor.
const ON_THE_FLOOR_ONLY := 16
const ABOVE_ZERO: Array[String] = ["stride", "search_time", "food_reach", "scent_floor", "join_scent", "idle_walk", "idle_rest"]
const ZERO_OR_MORE: Array[String] = ["wander_noise", "scout_chance", "discouraged_time", "sniff_angle_deg",
	"trail_turn_deg", "trail_loyalty", "idle_speed_mult", "bend_share", "homeward_pull", "crosswind_pull"]
# And those it reads from the "pheromone" section.
const TRAIL_ABOVE_ZERO: Array[String] = ["gradient_sample_radius", "trail_full"]
const TRAIL_ZERO_OR_MORE: Array[String] = ["ai_trail_strength", "player_trail_strength"]

# An ant that comes out of the nest sniffs in this many directions all around, and this
# many times as far as it does on its way. Close to the entrance all trails run into
# each other.
const WAYS_OUT := 16
const WAYS_OUT_REACH := 2.0
# A way leads back home if it is no further off straight home than this: the cosine of 60
# degrees.
const HOMEWARD_COS := 0.5
# What an ant brings home from where there is more of it. A piece of a leaf is for the garden (Harvest).
const LAYS_TRAIL_WITH: Array[Ant.Carried] = [Ant.Carried.FOOD, Ant.Carried.MEAT, Ant.Carried.RESIN, Ant.Carried.SNIPPET]
# How far below the top of an entrance an ant that goes by the trail judges how strong
# that is there, in tiles. All that come in with food pass there.
const TRAIL_DEPTH := 1.0

# How far an ant walks before it chooses its way again, in tiles.
var stride: float
# How far it may turn at each choice while it is only wandering, in radians.
var wander_noise: float
# How long it looks for food before it goes home without any, in seconds: from half
# of this to half as much again, by chance.
var search_time: float
# From how close it picks up a crumb, in tiles from the middle of the source.
var food_reach: float
# How much scent an ant with food lays on every tile it walks, and the one that the
# player steers.
var ai_trail_strength: float
var player_trail_strength: float

# How far ahead an ant smells the ways it could go, in tiles, how far to either side
# of straight ahead, and how far it then turns that way, both in radians.
var sniff_distance: float
var sniff_angle: float
var trail_turn: float
# What it makes of what it smells (_pull): how much scent it takes to tell a trail
# from none, and how much more a stronger one counts than a weaker.
var scent_floor: float
var trail_loyalty: float
# How little it has to smell ahead, as a share of what it smells right where it is, to
# take it that the trail bends sharply there.
var bend_share: float
# How much a way that leads back home draws it, as a share of what any other would.
var homeward_pull: float
# How far a scout turns back to walking across the wind at each choice, as a share of how far
# it has strayed from that.
var crosswind_pull: float

# The scent at which an idle worker is as likely to go out and follow it as not, each
# time it sniffs.
var join_scent: float
# How likely an idle worker is to go out by itself after a rest, if it is not hungry.
var scout_chance: float
# How long a worker that has come home with nothing stays there, in seconds: from
# half of this to half as much again, by chance.
var discouraged_time: float
# How far an idle ant wanders on average before it rests, in tiles, for how long it
# rests, in seconds, and its speed as a share of its full speed.
var idle_walk: float
var idle_rest: float
var idle_speed_share: float
# Whether whatever has died is meat, and not just any food (Foods). World says so. And how many times
# as much scent an ant lays that comes from an insect: it takes several to bring that home.
var has_meat := false
var calls_for_help := 1.0
# Whether seeds, insects and what has died are of any use to them. To leaf-cutters they are not (Garden).
var takes_food := true
# Whether they bring home pieces of leaves for a garden (Harvest).
var cuts_leaves := false
# Nobody adds anything to a trail that is as strong as this.
var trail_full := 1.0


# Reads and checks the "foraging" and "pheromone" tuning sections. Returns null after
# push_error if anything is missing or out of range.
static func from_dict(foraging_tuning: Dictionary, pheromone_tuning: Dictionary) -> Foraging:
	if not (TuningCheck.passes("Foraging", foraging_tuning, ABOVE_ZERO, ZERO_OR_MORE, []) \
			and TuningCheck.passes("Foraging", pheromone_tuning, TRAIL_ABOVE_ZERO, TRAIL_ZERO_OR_MORE, [])):
		return null
	if float(foraging_tuning["scout_chance"]) > 1.0:
		push_error("Foraging: scout_chance must be at most 1, got %s." % float(foraging_tuning["scout_chance"]))
		return null
	var foraging := Foraging.new()
	foraging.stride = float(foraging_tuning["stride"])
	foraging.wander_noise = float(foraging_tuning["wander_noise"])
	foraging.search_time = float(foraging_tuning["search_time"])
	foraging.food_reach = float(foraging_tuning["food_reach"])
	foraging.sniff_angle = deg_to_rad(float(foraging_tuning["sniff_angle_deg"]))
	foraging.trail_turn = deg_to_rad(float(foraging_tuning["trail_turn_deg"]))
	foraging.scent_floor = float(foraging_tuning["scent_floor"])
	foraging.trail_loyalty = float(foraging_tuning["trail_loyalty"])
	foraging.bend_share = float(foraging_tuning["bend_share"])
	foraging.homeward_pull = float(foraging_tuning["homeward_pull"])
	foraging.crosswind_pull = float(foraging_tuning["crosswind_pull"])
	foraging.join_scent = float(foraging_tuning["join_scent"])
	foraging.scout_chance = float(foraging_tuning["scout_chance"])
	foraging.discouraged_time = float(foraging_tuning["discouraged_time"])
	foraging.idle_walk = float(foraging_tuning["idle_walk"])
	foraging.idle_rest = float(foraging_tuning["idle_rest"])
	foraging.idle_speed_share = float(foraging_tuning["idle_speed_mult"])
	foraging.ai_trail_strength = float(pheromone_tuning["ai_trail_strength"])
	foraging.player_trail_strength = float(pheromone_tuning["player_trail_strength"])
	foraging.sniff_distance = float(pheromone_tuning["gradient_sample_radius"])
	foraging.trail_full = float(pheromone_tuning["trail_full"])
	return foraging


# --- In the nest ----------------------------------------------------------------

# One tick of `dt` seconds in the life of an idle ant: it wanders along the walls
# and rests by turns (DESIGN.md §7.3). A worker may decide to go out. Its state is
# FORAGING from then on. Or it takes up work in the nest.
func idle(ant: Ant, nest: NestSim, movement: Movement, hauling: Hauling, digging: Digging, dt: float, rng: Rng,
		closing: Closing = null) -> void:
	if ant.carried == Ant.Carried.FOOD and ant.is_on_surface() and nest.way_in.distance_from(ant.square, ant.segment_index) < INF:
		# The way to the store was closed, and is open again.
		ant.state = Ant.State.RETURNING
		return
	if ant.carried == Ant.Carried.SPOIL and ant.roused_left <= 0.0:
		# Something has sent it home before it could drop its load outside: a worm, strangers or the rain. Until v0.13 it kept that in its jaws for good, could not eat, and starved beside a full store.
		# In winter nobody goes out, and it presses it into the wall.
		if nest.is_winter:
			ant.carried = Ant.Carried.NOTHING
			ant.load_cells = 0
		else:
			ant.state = Ant.State.HAULING_SPOIL
			ant.work_left = hauling.spoil_haul_time
		return
	ant.discouraged_left = maxf(ant.discouraged_left - dt, 0.0)
	if nest.is_winter and _huddles(ant, nest, movement, dt):
		return
	if ant.rest_left > 0.0:
		ant.rest_left -= dt
		movement.amble(ant, nest.terrain, 0.0, dt)
		if ant.rest_left <= 0.0:
			_get_up(ant, nest, hauling, digging, rng, closing)
		return
	movement.amble(ant, nest.terrain, idle_speed_share, dt)
	if ant.stride_left > 0.0:
		return
	ant.stride_left = stride
	if _takes_loose_crumb(ant, nest):
		return
	if _joins(ant, nest, rng):
		_leave_by_trail(ant, nest, rng)
	elif rng.next_float() < stride / idle_walk:
		ant.rest_left = idle_rest * rng.float_between(0.5, 1.5)


# In winter they all sit close together around the brood, and warm it (Frost). Each has a place of its own there, on the
# floor, or if there are many on the walls and under the ceiling. Returns whether an ant is still on its way there.
func _huddles(ant: Ant, nest: NestSim, movement: Movement, dt: float) -> bool:
	if not ant.is_on_surface():
		return false
	var way := nest.way_to_brood.distance_from(ant.square, ant.segment_index)
	if way == INF:
		return false
	var own := fposmod(ant.id * 0.618034, 1.0)
	if ant.id % 3 == 2 and nest.ants.size() > ON_THE_FLOOR_ONLY:
		if way <= 1.0 + own * HUDDLE:
			return false
	elif way <= HUDDLE and ant.normal.y < -0.7 and absf(ant.position.y - nest.floor_below(nest.nursery).y) < 0.5:
		var off := lerpf(nest.huddle.x, nest.huddle.y, own) - ant.position.x
		if absf(off) < 0.2 or nest.huddle.y <= nest.huddle.x:
			return false
		ant.move_intent = Vector2(signf(off), 0.0)
		movement.step(ant, nest.terrain, dt)
		ant.move_intent = Vector2.ZERO
		return true
	movement.follow(ant, nest.terrain, nest.way_to_brood, dt)
	return true


# An idle worker that comes across a crumb that somebody has put down takes it to the store.
# Returns whether it does.
func _takes_loose_crumb(ant: Ant, scene: SceneSim) -> bool:
	if not takes_food or not ant.forages() or ant.carried != Ant.Carried.NOTHING:
		return false
	var crumb := -1
	if not scene.loose_crumbs.is_empty():
		crumb = (scene as SurfaceSim).crumb_for_worker(ant.position, food_reach) if scene is SurfaceSim else scene.loose_crumb_near(ant.position, food_reach)
	var piece := scene.loose_meat_near(ant.position, food_reach) if crumb < 0 and not scene.loose_meat.is_empty() else -1
	if piece >= 0:
		scene.loose_meat.remove_at(piece)
		ant.carried = Ant.Carried.MEAT
		ant.state = Ant.State.RETURNING
		return true
	if crumb < 0:
		return takes_from_remains(ant, scene)
	ant.load_kind = scene.take_loose_crumb(crumb)
	ant.carried = Ant.Carried.FOOD
	ant.state = Ant.State.RETURNING
	return true


# The same with what an ant or a worm has left that died here (DESIGN.md §7.5).
func takes_from_remains(ant: Ant, scene: SceneSim) -> bool:
	if scene.remains.is_empty():
		return false
	var body := scene.remains_near(ant.position, food_reach)
	if body == null:
		return false
	body.crumbs -= 1
	ant.carried = Ant.Carried.MEAT if has_meat and body.is_meat() else Ant.Carried.FOOD
	ant.load_kind = body.kind
	ant.state = Ant.State.RETURNING
	return true


# Whether an idle worker goes to bring in what has died in the nest. If it cannot get there it
# does not.
func _goes_to_remains(ant: Ant, nest: NestSim) -> bool:
	if not takes_food or nest.remains.is_empty() or nest.way_to_remains == null or not ant.forages() or not ant.is_on_surface() \
			or nest.way_to_remains.distance_from(ant.square, ant.segment_index) == INF:
		return false
	ant.state = Ant.State.CLEARING
	return true


# An idle ant's rest is over. It goes out, or takes up work in the nest, or sets off along
# the wall, whichever of the two ways it likes better. Food comes first.
func _get_up(ant: Ant, nest: NestSim, hauling: Hauling, digging: Digging, rng: Rng, closing: Closing) -> void:
	ant.stride_left = stride
	if not nest.plugs.is_empty() and digging.takes_up(ant, nest, rng, closing):
		return
	if nest.is_cut_off(ant) and hauling.takes_up(ant, nest, rng):
		return
	if Nursing.takes_up(ant, nest) or _goes_to_remains(ant, nest):
		return
	if rng.next_float() < _chance_to_scout(ant, nest):
		ant.state = Ant.State.FORAGING
		ant.is_scouting = true
		ant.entrance_id = nest.nearest_entrance(ant).id
		return
	if _joins(ant, nest, rng):
		_leave_by_trail(ant, nest, rng)
		return
	if digging.takes_up(ant, nest, rng) or hauling.takes_up(ant, nest, rng):
		return
	var along := Vector2(-ant.normal.y, ant.normal.x)
	var nose := NestSim.nose_of(ant)
	var pulls: Array[float] = [1.0, 1.0]
	if ant.forages():
		pulls = [_pull(nest.forage_scent.at(nose + along * sniff_distance)),
			_pull(nest.forage_scent.at(nose - along * sniff_distance))]
	ant.facing_sign = 1 if rng.pick(pulls) == 0 else -1


# How likely an idle ant is to go out by itself now. The hungrier it is the likelier,
# even if it has only just come home with nothing. As long as there is food in the store it goes
# and eats there instead, so this is what a colony does when that has run out.
#
# In the dark hardly anybody goes, unless it is hungry.
func _chance_to_scout(ant: Ant, nest: NestSim) -> float:
	if not ant.forages() or nest.is_winter:
		return 0.0
	var need := ant.hunger() if nest.hungry_from <= 0.0 or nest.crumbs_to_spare <= 0 else 0.0
	return need + (maxf(scout_chance, nest.calls_for_leaves) * nest.outings if ant.discouraged_left <= 0.0 else 0.0)


# Whether what a worker smells where it is makes it go out and follow the trail. The
# stronger the scent, the likelier.
func _joins(ant: Ant, nest: NestSim, rng: Rng) -> bool:
	if not ant.forages() or ant.discouraged_left > 0.0:
		return false
	var scent := nest.forage_scent.at(NestSim.nose_of(ant))
	if scent <= 0.0:
		return false
	return rng.next_float() < scent * scent / (scent * scent + join_scent * join_scent) * nest.outings


# What comes of a worker that has come home with nothing: it is idle, and for a while
# only hunger makes it go out again. Without that, the trail to a source that is used
# up would keep sending the whole colony there for as long as it smells. Real
# foragers that keep failing go out less, too.
func settle(ant: Ant, rng: Rng) -> void:
	ant.state = Ant.State.IDLE
	ant.stride_left = stride
	# Rain says nothing about whether there is any food.
	ant.discouraged_left = discouraged_time * rng.float_between(0.5, 1.5) if not ant.fled_rain else 0.0
	ant.fled_rain = false


# Sends an idle ant out along a trail. If there are several entrances it goes by how
# strong the trail through each of them is, as at any fork: a stronger one is likelier,
# but never certain.
func _leave_by_trail(ant: Ant, nest: NestSim, rng: Rng) -> void:
	ant.state = Ant.State.FORAGING
	ant.is_scouting = false
	ant.entrance_id = nest.nearest_entrance(ant).id
	if nest.entrances.size() == 1:
		return
	var pulls: Array[float] = []
	var strongest := 0.0
	for entrance in nest.entrances:
		var scent := nest.forage_scent.at(Vector2(entrance.x, TRAIL_DEPTH))
		var is_in_reach := nest.distance_to(entrance, ant) < INF
		strongest = maxf(strongest, scent if is_in_reach else 0.0)
		pulls.append(_pull(scent) if is_in_reach else 0.0)
	if strongest > 0.0:
		ant.entrance_id = rng.pick(pulls)


# --- On the surface -------------------------------------------------------------

# Puts an ant that has just come out of the nest at the edge of its entrance, facing
# away from it, with a search ahead of it. A scout goes whichever way chance has it.
# Any other sniffs all around first.
func set_out(ant: Ant, surface: SurfaceSim, rng: Rng) -> void:
	var bearing := rng.float_between(-PI, PI)
	if not ant.is_scouting:
		var pulls: Array[float] = []
		var middle := surface.entrance_of(ant).place
		for i in range(WAYS_OUT):
			var way := Vector2.from_angle(bearing + TAU * i / WAYS_OUT)
			pulls.append(_pull(surface.forage_scent.at(middle + way * WAYS_OUT_REACH * sniff_distance)))
		bearing = wrapf(bearing + TAU * rng.pick(pulls) / WAYS_OUT, -PI, PI)
	surface.place_at_entrance(ant, bearing)
	ant.stride_left = stride
	ant.search_left = search_time * rng.float_between(0.5, 1.5)


# Decides which way an ant goes for the next `dt` seconds, if it is time to choose
# again.
func choose_way(ant: Ant, surface: SurfaceSim, dt: float, rng: Rng) -> void:
	if ant.state == Ant.State.FORAGING:
		ant.search_left -= dt
		if ant.search_left <= 0.0 or surface.is_winter:
			ant.state = Ant.State.RETURNING
	if ant.state == Ant.State.RETURNING:
		# Ants find home without a trail: they keep track of where it lies. Home is the
		# entrance that they came out of (DESIGN.md §10.3).
		ant.wanted_bearing = (surface.entrance_of(ant).place - ant.position).angle()
		return
	if ant.stride_left > 0.0:
		return
	ant.stride_left = stride
	# Food that it smells comes before any trail, and for scouts too. The closer it is, the
	# likelier the ant turns that way (DESIGN.md §6.3).
	var food := surface.smelliest_near(ant.position, ant)
	if food != Vector2.INF and rng.next_float() < surface.food_smell_at(food, ant.position):
		ant.wanted_bearing = (food - ant.position).angle()
		return
	ant.wanted_bearing = _away_from_edge(ant, surface, ant.bearing + _turn_by_scent(ant, surface, rng) \
		+ _turn_across_wind(ant, surface) + rng.float_between(-wander_noise, wander_noise))


# A scout that smells nothing walks across the wind, to either side, as desert ants do: the
# smell of food lies in long strips, and that is how to come across most of them. Any other
# goes by trails.
func _turn_across_wind(ant: Ant, surface: SurfaceSim) -> float:
	if not ant.is_scouting:
		return 0.0
	var to_one_side := angle_difference(ant.bearing, surface.wind + PI / 2.0)
	var to_other := angle_difference(ant.bearing, surface.wind - PI / 2.0)
	return (to_one_side if absf(to_one_side) < absf(to_other) else to_other) * crosswind_pull


# How far an ant turns because of what it smells: a little to one side, or not at all.
# It sniffs ahead and to both sides, and the more scent there is somewhere, the
# likelier it goes there, but never for certain (DESIGN.md §6.3). So at a fork most
# ants take the stronger trail and some the other.
#
# If there is much less ahead than where it is, the trail bends sharply, as it does round
# the end of a twig. Then it sniffs straight to its left and right too, and turns all the
# way at once.
func _turn_by_scent(ant: Ant, surface: SurfaceSim, rng: Rng) -> float:
	if ant.is_scouting:
		return 0.0
	var turns: Array[float] = [-sniff_angle, 0.0, sniff_angle]
	var strongest := 0.0
	for turn in turns:
		strongest = maxf(strongest, _scent_toward(ant, surface, turn))
	var here := surface.forage_scent.at(ant.position)
	var is_at_bend := here > scent_floor and strongest < here * bend_share
	if is_at_bend:
		turns.append_array([-PI / 2.0, PI / 2.0])
	elif strongest <= 0.0:
		return 0.0
	# It is on its way out, and knows where home is. So where a trail leads both ways it
	# hardly ever goes back.
	var home := (surface.entrance_of(ant).place - ant.position).normalized()
	var pulls: Array[float] = []
	for turn in turns:
		var leads_home := Vector2.from_angle(ant.bearing + turn).dot(home) > HOMEWARD_COS
		pulls.append(_pull(_scent_toward(ant, surface, turn)) * (homeward_pull if leads_home else 1.0))
	var taken := turns[rng.pick(pulls)]
	return taken if is_at_bend else signf(taken) * trail_turn


# What an ant smells this far round from the way it faces.
func _scent_toward(ant: Ant, surface: SurfaceSim, turn: float) -> float:
	return surface.forage_scent.at(ant.position + Vector2.from_angle(ant.bearing + turn) * sniff_distance)


# Takes a crumb from the food an ant has got to, if it is looking for some. Then it
# is on its way home, and its search is over: next time it goes by the trail it lays.
# The player's ant only does so at the touch of a button (Handling).
func pick_up(ant: Ant, surface: SurfaceSim) -> void:
	if ant.carried != Ant.Carried.NOTHING or ant.is_steered or ant.state != Ant.State.FORAGING or not takes_food:
		return
	if _takes_loose_crumb(ant, surface):
		ant.is_scouting = false
		return
	var food := surface.food_near(ant.position, food_reach)
	if food != null:
		food.crumbs -= 1
		ant.carried = Ant.Carried.FOOD
		ant.load_kind = food.kind
		ant.state = Ant.State.RETURNING
		ant.is_scouting = false


# An ant that carries food or resin lays scent along its way, in the nest too (DESIGN.md
# §5.2). `nose` is where it has got to, `walked` tiles from where it was.
func lay_trail(ant: Ant, scene: SceneSim, nose: Vector2, walked: float) -> void:
	# The player may look for something else after a drink. That makes a trail only on the way home.
	var strays := ant.is_steered and ant.carried == Ant.Carried.NOTHING and scene is SurfaceSim \
		and ant.move_intent.dot((scene as SurfaceSim).nearest_entrance(ant.position).place - ant.position) <= 0.0
	# Nor does a crumb that only goes from one store to another say that there is any food outside.
	# Fungus only goes from one place to another in the nest, or comes from strangers.
	if ((ant.carried in LAYS_TRAIL_WITH and (cuts_leaves or ant.carried != Ant.Carried.SNIPPET)) or ant.has_drunk) and not strays and not ant.moves_store:
		var strength := player_trail_strength if ant.is_steered else ai_trail_strength
		if ant.carried == Ant.Carried.MEAT and not ant.is_steered:
			strength *= calls_for_help
		# The stronger a trail is already the less an ant adds to it. So it is gone soon once nobody uses it any more, however many have been there. Until v0.11
		# there was no end to it, and a busy one lasted for a quarter of an hour.
		strength *= clampf(1.0 - scene.forage_scent.at(nose) / trail_full, 0.0, 1.0)
		scene.forage_scent.lay(nose, strength * walked)


# The player has let go of an ant, which goes on by itself from where it is: home with
# what it carries, or else looking for food if it is out, or idle in the nest.
func take_over(ant: Ant) -> void:
	ant.is_steered = false
	ant.is_biting = false
	ant.is_scouting = false
	ant.stride_left = stride
	ant.search_left = search_time
	ant.rest_left = 0.0
	if ant.plant_id >= 0:
		# Down from there first (Climbing).
		ant.state = Ant.State.CLIMBING
		ant.climbs_for = ant.plant_id
		ant.seed_wanted = -1
		ant.work_left = Climbing.PATIENCE
	elif ant.insect_id >= 0:
		ant.state = Ant.State.PULLING
	elif ant.has_food() or ant.carried == Ant.Carried.SNIPPET or (ant.has_drunk and ant.scene_id == SceneSim.SceneId.SURFACE):
		ant.state = Ant.State.RETURNING
	elif ant.carried == Ant.Carried.LARVA:
		ant.state = Ant.State.CARRYING_BROOD
	elif ant.carried == Ant.Carried.SPOIL:
		ant.state = Ant.State.HAULING_SPOIL
	elif ant.carried == Ant.Carried.WASTE:
		ant.state = Ant.State.TIDYING
		ant.work_left = Waste.PATIENCE
	elif ant.carried == Ant.Carried.PEBBLE and ant.scene_id == SceneSim.SceneId.SURFACE:
		ant.state = Ant.State.PAVING
		ant.work_left = Paving.PATIENCE
		ant.stones_laid = 0
	elif ant.carried == Ant.Carried.RESIN:
		ant.state = Ant.State.BRINGING_RESIN
		ant.work_left = Resin.PATIENCE
	elif ant.carried == Ant.Carried.NEEDLES and ant.scene_id == SceneSim.SceneId.SURFACE:
		ant.state = Ant.State.ROOFING
		ant.roof_job = Roof.Job.BRINGS
		ant.roof_of = Roof.Of.NOTHING
		ant.work_left = Roof.PATIENCE
		ant.stones_laid = Roof.LAYS_MOST - 1
	elif ant.carried == Ant.Carried.APHID or ant.carried == Ant.Carried.APHID_EGGS:
		ant.state = Ant.State.HERDING
		ant.work_left = Aphids.PATIENCE
	elif ant.scene_id == SceneSim.SceneId.NEST:
		ant.state = Ant.State.IDLE
	else:
		# Soldiers have no business outside but to fight.
		ant.state = Ant.State.FORAGING if ant.forages() else Ant.State.RETURNING


# --- Choosing -------------------------------------------------------------------

# How much a way with this much scent draws an ant, against one with another amount.
# This is how the paths of real ants are described: each way is taken in proportion
# to (k + its scent) to the power of n.
func _pull(scent: float) -> float:
	return pow(scent_floor + scent, trail_loyalty)


# This bearing, or, if it would soon lead off the map, the one it bounces back in.
func _away_from_edge(ant: Ant, surface: SurfaceSim, bearing: float) -> float:
	var way := Vector2.from_angle(bearing)
	var ahead := ant.position + way * stride * 2.0
	if (ahead.x < 0.0 and way.x < 0.0) or (ahead.x > surface.size.x and way.x > 0.0):
		way.x = -way.x
	if (ahead.y < 0.0 and way.y < 0.0) or (ahead.y > surface.size.y and way.y > 0.0):
		way.y = -way.y
	return way.angle()
