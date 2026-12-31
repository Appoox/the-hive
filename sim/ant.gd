# sim/ant.gd
# One ant, as data (DESIGN.md §7.1, §15 item 6; CLAUDE.md hard rule 6). Minimal
# for v0.1: where it is on the surface, which way it faces, and what the player
# wants it to do. Movement moves it; nothing here moves itself.
#
# v0.2 adds what an ant of a colony needs: its caste, what it is doing, what it
# carries and how long it can go without food.
class_name Ant
extends RefCounted

# What it has in its jaws: one thing at a time (DESIGN.md §6.4). Larvae come with
# the workers that carry them.
enum Carried { NOTHING, FOOD, SPOIL, LARVA, MEAT, LEAF, STICK, ANT, WASTE, PEBBLE, RESIN, SNIPPET, APHID, APHID_EGGS, NEEDLES, FUNGUS }
# DESIGN.md §7.2. The queen is no ant here: she stays where she is and lays.
# WINGED is a young queen before she has flown off (Swarming), and until she has a nest of her own (Founding). A MALE has come from
# another nest to mate with her, and is none of this colony. A GARDENER is one of the tiny ones that leaf-cutters have: she stays in the nest, and looks after the garden (Garden) and the brood.
enum Caste { WORKER, SOLDIER, WINGED, MALE, GARDENER }
# What it is doing (DESIGN.md §7.3). An ant in one of the last ones, from CARRYING_BROOD on, does not go about its
# own business: Brood, Defence, Messenger, Nursing, Swarming, Eating, Foods, Wintering, Waste, Paving, Resin, Climbing, Sharing, Aphids and Roof say what
# it does.
enum State {
	IDLE,       # Nothing much: it wanders about the nest and rests.
	FORAGING,   # On its way out of the nest, and outside, looking for food.
	RETURNING,  # On its way home and to the granary, with food or without.
	DIGGING,        # Making room in the nest, or on its way there.
	HAULING_SPOIL,  # Fetching spoil, carrying it out, or on its way back for more.
	CLEARING,       # On its way to something that has died in the nest, to bring it to the store.
	CARRYING_BROOD,  # Fetching a larva, or taking it somewhere.
	FLEEING,         # Getting away from the worm.
	ATTACKING,       # On its way to the alarm, or biting the worm. Only soldiers do.
	CALLING,         # Running to the player's ant because there is alarm at home, and back with it.
	NURSING,         # Fetching a crumb for the larvae, or giving it to them.
	SWARMING,        # On her way out of the nest to fly off, and in the air.
	EATING,          # Hungry, and on its way to a store.
	PULLING,         # Dragging a dead insect home together with others, or biting a piece off it.
	BRINGING_MEAT,   # Taking a piece of one to the larder beside the brood.
	CLOSING_UP,      # Closing a shaft against the cold, or on its way there.
	TIDYING,         # Carrying waste out to the heap, or on its way to fetch it, or home again.
	PAVING,          # Laying small stones on a hill outside, or on its way there, or home again.
	BRINGING_RESIN,  # On its way to a drop of resin, or to the store with it.
	CLIMBING,        # On its way to a plant with ripe seeds, or up on it.
	COMING_TO_DRINK,  # On its way to one that has brought something sweet home.
	HERDING,          # Bringing aphids' eggs home, or young aphids out, or licking the eggs.
	ROOFING,          # Bringing something for the roof of an entrance, or covering its hole.
	MOVING_STORE,  # On its way to a heap, to carry a crumb from there to where everything goes (Hoarding).
	ESCORTING,  # With the queen, who is moving to another chamber (Queen).
	BRAWLING,  # At a stranger of another colony, or running from one (Brawl).
	WALLING,  # Bringing earth to where something is being built or filled up (Walling).
	FOLLOWING,  # Walking behind another ant, with others (Leading).
	ERRAND,  # On her way to the other colony on this land to count, to fill its hole or to lead others there (Raiding). Or on a round, to keep an eye on them (Patrol).
	GARDENING,  # Working in the garden, or bringing something there (Garden). What it does is `garden_job`.
	COMMUTING,  # On its way to another nest of its colony, where it lives from then on (Commuting).
}

# What `meal_kind` is when it eats meat.
const MEAT_MEAL := -1
# And when that is fungus from the garden.
const FUNGUS_MEAL := -2

var id: int
var caste := Caste.WORKER
var state := State.IDLE
# Whether the player's thumb moves it. Then nothing else does, whatever its state.
var is_steered := false
# Whether this soldier does the work of workers now, because there are too few of those (Colony.count_castes).
var helps_out := false

# The other nest of its colony that it is on its way to, or null, what it is to take along (Commuting.Cargo), and for how long it has been at that, in seconds.
var bound_for: World
var fetches := 0
var commutes_for := 0.0

# Which scene it is in. Set by the scene it is added to.
var scene_id := SceneSim.SceneId.NEST
# The entrance that it is on its way out by, or came out of and goes home by (DESIGN.md
# §10.3): its id.
var entrance_id := 0

# Where it is, in tiles. In the nest that is a point on the terrain's outline
# (Surface), and these say which piece of outline it lies on. segment_index is -1
# until Movement has placed the ant there, and out on the surface.
var position := Vector2.ZERO
var square := Vector2i.ZERO
var segment_index := -1

# The surface normal under the ant, out of the ground (DESIGN.md §6.1).
var normal := Vector2(0, -1)
# The normal the body is drawn with. It swings toward `normal` at a rate set by
# corner_ease, so corners read as curves rather than snaps (DESIGN.md §6.1).
var display_normal := Vector2(0, -1)

# Which way along the surface the ant faces: +1 along the outline's pointing
# direction (ground on its right), -1 against it. Turning round takes time:
# heading goes from 0 (facing +1) to PI (facing -1) at turn_rate.
var facing_sign := 1
var heading := 0.0

# Whether loose dirt fills the way where it is. Set by Movement.
var is_in_dirt := false
# Whether it is in water (Water), and slow because of that.
var is_in_water := false
# How stiff it is from the cold, from 0 to 1, and so how slow (Frost, Snow). How warm it still is after a while in the snow,
# from 1 to 0. Once that is used up it is quite stiff, and lies in SceneSim.stiff: how long it has done so in the dark, and
# how long it has been warm again, in seconds.
var chill := 0.0
var warmth := 1.0
var dark_for := 0.0
var wakes_for := 0.0
# The stiff ant that it carries home, or null. And where it left its last track in the snow.
var burden: Ant
# The piece of waste that it has in its jaws, or is going to fetch, or null (Waste). And whether what it carries for the
# larvae is not meat, but a seed that has sprouted: what `load_kind` is of.
var piece: Waste.Piece
var is_load_sprouted := false
var last_track := Vector2.INF
# If it drags a leaf or a stick off a path (Litter): where to, for how many seconds more it tries, and how long the
# stick is, in tiles.
var drags_to := Vector2.ZERO
var drags_for := 0.0
var stick_length := 0.0
# How many small stones it has laid since it came out for that (Paving).
var stones_laid := 0

# What the player wants, set by input and read by Movement. move_intent is a
# direction in tile space, length 0 to 1, where the length scales speed.
# dig_intent digs under the ant's feet while it is standing still, toward
# dig_aim if that is not zero (TickInput.aim).
var move_intent := Vector2.ZERO
var dig_intent := false
var dig_aim := Vector2.ZERO
# The drag with which the player took it into the entrance on the surface, for as long
# as the thumb goes on pointing that way; else zero (World._held_on).
var drag_in := Vector2.ZERO

# On the surface, where it can go any way it likes (DESIGN.md §10.1): the way it
# faces and the way it is turning to, in radians clockwise from the right.
var bearing := 0.0
var wanted_bearing := 0.0
# Whether it is on top of a stone or a twig. Set by Movement.
var is_climbing := false
# How much longer it looks for food, in seconds, and whether it does so by itself or
# goes by the trails of others (Foraging).
var search_left := 0.0
var is_scouting := false

# In both scenes: how much further it goes before it chooses its way again, in tiles.
var stride_left := 0.0
# When it is idle: how much longer it rests, and how much longer it stays at home
# because it has come back with nothing, both in seconds (Foraging).
var rest_left := 0.0
var discouraged_left := 0.0

# Whether it dug soil on the latest tick, and the centre of the bite it was
# taking, in tiles. Set by Movement, for presentation to show the work. An ant
# told to dig rock is not digging: nothing there gives way.
var digging := false
var bite_centre := Vector2.ZERO
# The way its last bite went, as a unit vector, for as long as it goes on
# digging; zero before the first. Set by Movement, so that a held dig carries
# straight on.
var dig_direction := Vector2.ZERO
# The middle of the last bite that the player's ant has taken, and which way it went, so that the next one goes on in line with it (Movement).
var last_bite := Vector2.INF
var last_way := Vector2.ZERO
# Whether its dig has broken through, into a chamber, a tunnel or the outside. It
# digs no further then until it has been told to stop digging: until the thumb has
# lifted. Set by Movement.
var is_through := false

# Whether it digs by strokes, as the player's thumb makes them, rather than steadily
# (TickInput), and how many are still to be done. One that is made while the ant is on its way into the hole
# that it has just opened is not lost.
var digs_by_strokes := false
var strokes_due := 0

# Its way over to another surface: across a gap (DESIGN.md §6.1), or into the
# hole it has just dug (§4.2). While `crossing`, there is no ground under it and
# it is making for `landing`, a place on that surface. In a hole that is a place
# on its wall, and from there it is `hole_distance` tiles along the wall to the
# hole's far end. Set and followed by Movement.
var crossing := false
var landing := Vector2.ZERO
var hole_distance := 0.0
# How far it still has to roll over, in radians: PI as it sets off for a surface
# that faces the one it is on, to go on the same way there, and 0 when settled.
var roll := 0.0

# The last drag that ran along the surface it was on, as a unit vector, and that
# surface's normal. Zero if the drag it has now never did. Kept by Movement, to
# tell a thumb that turned away from the surface from a surface that turned away
# from the thumb.
var followed_drag := Vector2.ZERO
var followed_normal := Vector2(0, -1)
# How long it has been turning to face a gap, in seconds.
var facing_gap_time := 0.0
# For how long the thumb has pulled it away from the ceiling that it hangs from, in seconds. And how fast it falls, in tiles a second, or 0 if
# it does not: from a ceiling in the nest, or from a plant.
var lets_go_for := 0.0
var fall_speed := 0.0

# How much longer it lays alarm, in seconds (Alarm). And how much longer it does what alarm
# or the sight of the worm made it do, now that there is neither where it is (Defence).
var alarm_left := 0.0
var roused_left := 0.0
# Whether it has passed on the alarm that it smells (Alarm.pass_on), and whether that is what
# it is laying now.
var has_passed_on := false
var is_passing_on := false
# The last worm whose scent it has come across, and where: each only alarms it once in either
# scene (Raids.scent_number). -1 for none.
var smelled_worm := -1
# How much a soldier can still take from the worm, whether there has been alarm enough for it to
# dare to bite (Defence), and whether it is biting now.
var health := 0.0
var is_daring := false
var is_biting := false

# The stranger of another colony that it is after or has hold of (Brawl): its id, or -1. How much of its hold it has lost already, from 0 to 1, and for how much longer it does nothing after
# it has lost all of it, in seconds.
var foe_id := -1
var loosened := 0.0
var dazed_left := 0.0
# How many strangers have hold of this one, whether one had on the tick before, and how fast it still is with that, as a share. For how much longer it runs from them, in seconds.
var holders := 0
var was_held := false
var held_share := 1.0
var runs_for := 0.0
# Whether it is in the nest of the other colony now, which of the entrances there it is just going into, or -1, and by which it left its own nest (Rivals).
var is_abroad := false
# From which nest of its colony it has come there (World.nest_number).
var guest_of := 0
var goes_into := -1
var left_by := 0
# Whether the worm of the others has swallowed it, so that nothing is left of it.
var was_eaten := false
# Whether it goes in if it comes to a hole of the others.
var wants_in := false
# Whether the player takes others along now, as long as the button is held (Leading).
var is_calling := false
# What the thumb says about that: whether it bites them, and how many tugs it has made that have not counted yet.
var bites_strangers := false
var tugs_due := 0

# What a worker brings its load of earth to (Walling), or null. Of the player's ant: whether the button is held so that it lays that along the wall it runs on, whether it has laid any since then, and where
# it has been meanwhile: places, each with the way out of the wall there.
var site: Walling.Site
var is_building := false
var has_built := false
var wall_path := PackedVector2Array()
# Where it was when the finger landed on the button.
var pressed_at := Vector2.ZERO

# What it is carrying, which slows it down (Movement).
var carried := Carried.NOTHING
# And if that is a crumb, what it is of.
var load_kind := Crumb.Kind.GRASS_SEED
# How far it gets with a seed until it loses it on the way home, in tiles, or INF if it does not (Plants).
var loses_after := INF
# If that is loose dirt: how many cells of ground it was.
var load_cells := 0
# How often it has reached for some in vain (Hauling).
var missed := 0
# For how long it has not got any further on its way to a larva or another place in the nest, in seconds (Brood.go_to).
var held_for := 0.0
# How many of those are clay, and how many it still wants to press into the walls on its way (Clay). How many cells of wall it could coat by
# now, and how much of a cell of clay it has used for that and not taken off its load yet. And whether the player's ant does so now.
var load_clay := 0
var clay_to_press := 0
var wall_due := 0.0
var wall_owed := 0.0
var is_pressing := false
# If it is up on a plant (Climbing): on which, by its id, or -1. On which of its limbs (Limbs), how far along that, as a share, on which side
# of it, 1 for the upper or the right one and -1 for the other, and which way it goes there, 1 toward the tip.
var plant_id := -1
var limb := 0
var limb_at := 0.0
var limb_side := 1
var limb_way := 1
# Where that is in space, in tiles from where the plant stands, and which way is ahead and up for it there.
var perch := Vector3.ZERO
var perch_ahead := Vector3(0.0, 0.0, 1.0)
var perch_up := Vector3(1.0, 0.0, 0.0)
# For how long the thumb has pushed it against its limb, and for how long more it keeps to the one that it has just gone over to, both in
# seconds. And the drag that it got onto the plant with, until the thumb turns or lifts.
var goes_round_for := 0.0
var keeps_to_it := 0.0
var drag_on := Vector2.ZERO
# If it climbs for seeds by itself: which plant, which of its seeds, or -1, and on which limb and how far along that it gets at it.
var climbs_for := -1
var seed_wanted := -1
var climbs_to := -1
var climbs_along := 0.0
# What it climbs for, and at a herd of aphids what it does there (Aphids).
var errand := Climbing.Errand.SEED
var shift := Aphids.Shift.DRINKS
# What it does about a roof (Roof), what it is on its way to fetch for that, and where that lies, in tiles. And for how long it has been pushing through
# what lies over a hole, in seconds, and from where.
var roof_job := Roof.Job.BRINGS
var roof_of := Roof.Of.NOTHING
var fetches_at := Vector2.ZERO
# What it does in a garden, in which one, and at which tuft or leaf of it, or null (Garden).
var garden_job := Garden.Job.LICKS
var plot: Garden.Plot
var tuft: Garden.Tuft
var leaf: Garden.Leaf
# For how much longer the player's ant stands still because the thumb rubs over a leaf there, and does not dig because it has just pulled out mould, in seconds.
var chews_for := 0.0
var weeds_for := 0.0
var pushes_for := 0.0
var pushes_at := Vector2.ZERO
# How many of their eggs it carries, whether the meat in its jaws is a whole aphid, whether that is a black one, and for how long more it wipes its mouth because it has bitten a
# ladybird, in seconds.
var load_eggs := 0
var is_load_aphid := false
var is_load_dark := false
var wipes_left := 0.0
# While it slices through a leaf (Cutting): how far the thumb has gone round that the ant has not followed yet, in radians, above 0 for clockwise,
# for how long there has been nothing of that, in seconds, how far round the ant has cut, in radians, and whether it goes from back along the leaf
# to ahead, 1, or the other way round, -1. Where that is on the leaf, as a share of its length, and at which edge, or 0 if it cuts right across.
var arc_due := 0.0
var arc_way := 0.0  # and which way round that is: 1, -1, or 0 before it has begun
var arc_rest := 0.0
var is_slicing := false
var sliced := 0.0
var slice_way := 1.0
var slice_at := 0.0
var slice_side := 0
# The piece of a plant that it has in its jaws, if that is what it carries.
var snippet: Cutting.Snippet
# The dead insect that it has hold of: its id, or -1, and at which place around its edge.
var insect_id := -1
var hold := 0
# Whether it has filled its crop with something sweet and is on its way home with that, and how much
# longer it is still drinking, in seconds.
var has_drunk := false
# Whether it has come home with that and still has some for others (Sharing). For how long the player's ant has stood still, in seconds.
var has_brought := false
var stands_for := 0.0
# If it is on its way to such a one: to whom, by its id, and where she was when it looked for the way. And for how much longer it does not try
# again because there was none, in seconds.
var drinks_from := -1
var looked_at := Vector2.ZERO
var refuses_for := 0.0
var drinks_left := 0.0
# The larva that it has in its jaws, or is on its way to fetch (Brood). Else null.
var larva: Colony.Larva
# The larva that it is going to feed (Nursing). Else null.
var ward: Colony.Larva
# Whether the player's button for taking up and putting down was held on the last tick
# already, and for how long it has been held to close a tunnel, in seconds (Handling).
var was_acting := false
var closing_time := 0.0

# When it works in the nest: how much longer it takes over what it is doing, in seconds.
# And when it carries spoil out, how far from the entrance it drops it, in tiles
# (Hauling).
var work_left := 0.0
var drop_distance := 0.0

# How long it can still go without food, in seconds, and how long it can when it
# has eaten its fill. Each ant has its own full_reserve for life (Colony.new_ant).
var reserve := 0.0
var full_reserve := 0.0
# How much food it has in its crop, for others or for later (Eating).
var crop := 0.0
# How much food it has put on for the winter (Fat).
var fat := 0.0
# How much longer it stands still because it is eating, giving or taking food, or putting something
# down. How much longer it has a crumb between its jaws that it eats, and how much longer it is
# mouth to mouth with another: that one's id, and whether it is the one that gives. In seconds.
var busy_left := 0.0
var meal_left := 0.0
# What it eats then: a kind of crumb, or meat.
var meal_kind := 0
var share_left := 0.0
var shares_with := -1
var is_giving := false
# How fast it is, as a share of what it can do: less than 1 when it is faint with hunger.
var vigour := 1.0
# How fast it walks outside because of rain, as a share: faster if it runs home, and slower if it is the player's and wet. How wet that is, from 0 to 1. And whether
# it was the rain that sent it home, so that it goes out again afterward (Shower).
var rushes := 1.0
var wet := 0.0
var fled_rain := false
# Whether it floats on water in the nest, and which way it paddles there: to the left, -1, or to the right, 1, or 0 for wherever it is nearer (Swimming).
var afloat := false
var paddles_to := 0.0
# Whether the crumb that it carries comes from another store (Hoarding).
var moves_store := false
# Whether it is the queen that it is going to feed (Nursing).
var serves_queen := false
# How old it is, and how old it gets if nothing happens to it, both in seconds. 0 if it does not
# die of age.
var age := 0.0
var life := 0.0
# How long a young queen has been in the air, in seconds.
var flight := 0.0
# How high up she is, in tiles, and a male too: 0 on the ground. How fast she flies, in tiles a second, how much strength her wings still have, from 1 to 0,
# whether she is on her way down, and how far she has got with mating, from 0 to 1 (Swarming).
var altitude := 0.0
var air_speed := 0.0
var wing_strength := 1.0
var is_landing := false
var mated := 0.0
# Whether she has thrown off her wings (Founding). And how large a worker is: the first ones of a young queen are smaller, and do not live as long.
var is_wingless := false
var build := 1.0


func _init(ant_id: int) -> void:
	id = ant_id


# The way it faces along the surface it is on, in the nest, as a unit vector.
func along() -> Vector2:
	return Vector2(-normal.y, normal.x) * facing_sign


# DESIGN.md §6.1's facing: +1 or -1 when settled, passing through 0 while
# turning round, so presentation can use it directly as a horizontal flip.
func facing() -> float:
	return cos(heading)


# How upright it is drawn on the surface of display_normal: 1 when settled,
# passing through 0 to there from -1, upside down, while it rolls over.
func height() -> float:
	return cos(roll)


# How hungry it is: 0 when it has eaten its fill, 1 when it starves.
func hunger() -> float:
	return clampf(1.0 - reserve / full_reserve, 0.0, 1.0) if full_reserve > 0.0 else 0.0


# Whether it goes out for food, and whether it looks after larvae and the queen: workers do, and soldiers when there are too few of them.
func forages() -> bool:
	return caste == Caste.WORKER or helps_out


func nurses() -> bool:
	return caste == Caste.WORKER or caste == Caste.GARDENER or helps_out


# Whether it has something in its jaws that somebody can eat.
func has_food() -> bool:
	return carried == Carried.FOOD or carried == Carried.MEAT or carried == Carried.FUNGUS


# How much of its life is over, from 0 to 1.
func age_share() -> float:
	return clampf(age / life, 0.0, 1.0) if life > 0.0 else 0.0


func is_on_surface() -> bool:
	return segment_index >= 0


# Whether it is on its way somewhere by itself, whatever the thumb is doing:
# across a gap, or into the hole it has dug.
func is_on_its_way() -> bool:
	return crossing or hole_distance > 0.0
