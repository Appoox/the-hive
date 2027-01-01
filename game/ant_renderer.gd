# game/ant_renderer.gd
# Draws the ants of one scene (DESIGN.md §15 item 10, §11.3): near-black silhouettes whose
# legs step, turned to the surface they stand on. Each frame blends between the last two
# ticks, so ants move smoothly at any frame rate (§3.1).
#
# In the nest ants are seen from the side, on the surface from above. What they look like is
# in AntShape. Here it is decided what each of them is doing, as far as that can be seen:
# walking, standing, digging, turning round.
#
# One node draws every ant of its scene, rather than a node per ant: ants are
# data (CLAUDE.md hard rule 6), and a colony of 80 is 80 small drawings, not 80
# nodes. Each silhouette is made once for the size it has on screen, as one mesh
# (Silhouette), and then drawn wherever an ant is. Ants out of view are not drawn.
class_name AntRenderer
extends Node2D

# WALKING. An ant that moves more slowly than this, in tiles a second, stands still, and is
# only drawn standing after so many seconds of that: it hardly moves while it sets off.
const STANDS_BELOW := 0.12
# In how many seconds an ant on a plant gets most of the way when it goes over to another leaf, or round to the other side of one.
const GOES_OVER_IN := 0.055
const STANDS_AFTER := 0.09
# When it turns on the spot its legs step as if it went round in a circle of this radius, in
# tiles.
const TURN_RADIUS := 0.16
# STANDING. How often its feelers go round, in times a second. That is uneven, or they would
# look like clockwork: they are ahead or behind by up to so many times, and in what rhythm.
const FEELS_PER_SECOND := 0.4
const FEELS_UNEVENLY := 0.42
const UNEVEN_RHYTHM := 0.9
# DIGGING. It is still drawn digging this long after it has taken a bite, in seconds, or it
# would straighten up between two strokes of the thumb. It turns to whatever it bites, so
# fast, in radians a second, unless that is less than this much to one side, as a share.
const DIGS_ON_FOR := 0.35
const TURNS_TO_BITE := 14.0
const IS_TO_ONE_SIDE := 0.15
# How fast its front feet can go, in rounds a second. One stroke of the thumb is half a round:
# one foot rakes, and then the other.
const FASTEST_RAKE := 4.0
const ROUNDS_PER_STROKE := 0.5
# The lumps of earth that each of its front feet rakes back: how many, how large, half across,
# and from where to where, first along the ground and then through the air, in body lengths.
const LUMPS := 4
const LUMP_RADIUS := 0.045
const RAKED_FROM := 0.66
const RAKED_TO := 0.2
const THROWN_TO := -0.8
const THROWN_HIGH := 0.34
# Fresh from the ground it is this much darker than spoil that lies about, which is as light
# as the air behind it.
const FRESH_EARTH_SHADE := 0.45
# What it has in its jaws, in body lengths: how large a crumb or a lump of spoil is, half
# across. A larva is as large as where it lies (BroodPictures).
const CRUMB_RADIUS := 0.13
# WET. Rain leaves drops on the player's ant (Shower): where each sits, in body lengths from its middle to its head and to its right, and how large it gets. They
# come one after the other as it gets wetter. Colours of a drop, of its edge, and of the light in it.
const WET_AT: Array[Vector3] = [Vector3(-0.31, 0.05, 0.06), Vector3(0.06, -0.03, 0.045), Vector3(-0.2, -0.06, 0.042), Vector3(0.31, 0.04, 0.036), Vector3(-0.41, -0.03, 0.038)]
const WET := Color(0.62, 0.8, 0.94, 0.62)
const WET_EDGE := Color(0.16, 0.26, 0.36, 0.75)
const WET_LIGHT := Color(1.0, 1.0, 1.0, 0.92)
# AFLOAT on water in the nest (Swimming): how fast its legs paddle, in tiles of walking a second.
const PADDLES := 0.6
# A larva does not hold its head up while it is carried: so much less, in radians.
const CARRIED_BENT := -0.4
# The player's ant is marked in a colour that nothing else has (DESIGN.md §7.4): an
# edge all round it, so wide in body lengths but never less than so many pixels, and,
# if it is drawn too small for that to be seen, a ring of this many pixels.
const MARK_WIDTH := 0.035
const MIN_MARK_PX := 2.5
const RING_BELOW_PX := 45.0
const RING_RADIUS_PX := 26.0
const RING_WIDTH_PX := 4.0
const RING_POINTS := 40
# On the surface a notch beside that edge points home, to the nearest entrance: ants keep
# track of where their nest lies (DESIGN.md §7.4). Where it starts and ends, from the
# ant's middle, how far its back is dented, and half its width, in body lengths. It is
# beyond the feet and whatever the ant carries, so that nothing hides it, and much
# longer than it is wide, so that there is no doubt which way it points.
const NOTCH_FROM := 0.72
const NOTCH_TO := 1.08
const NOTCH_DENT := 0.1
const NOTCH_HALF_WIDTH := 0.115
# It is for when that entrance is out of sight. It fades in while that goes this far off
# the screen, in tiles.
const NOTCH_FADE := 1.0
# DANGER that the player has been told of (Messenger). Beyond that notch arrowheads point to where it is, in the colour of the waves round the head of the ant that has told of it: one for a scout of the
# rivals, and three in a row for a whole troop, or for alarm at home. Where the first begins, how long each is, how far its back is dented, half its width, how far it is from one to the next, and how wide the dark
# edge is that sets them off from any ground, in body lengths. They light up one after the other, so often in a second, and in between they are this much dimmer.
const DANGER_FROM := 1.25
const DANGER_LONG := 0.36
const DANGER_DENT := 0.12
const DANGER_HALF_WIDTH := 0.2
const DANGER_APART := 0.27
const DANGER_EDGE := 0.045
const DANGER_EDGE_COLOUR := Color(0.05, 0.03, 0.06, 0.6)
const DANGER_BEATS := 1.4
const DANGER_DIMMER := 0.45
# CALLING. The ant that comes to fetch the player's has waves round its head, as the sign on the
# alarm button has: so many, how far out they go, in body lengths, how wide they are open, in
# radians, and how many there are in a second.
const CALLS := 2
const CALL_FROM := 0.5
const CALL_TO := 1.25
const CALL_OPEN := 0.75
const CALLS_PER_SECOND := 1.6
const CALL_WIDTH := 0.075
# THE DEAD. They are paler than the living, lie on their backs in the nest, so high in body
# lengths, and fade away in their last seconds.
const DEAD_PALER := 0.38
const LIES_HIGH := 0.56
const DEAD_FADE_FOR := 6.0
# WINGED. Her wings: how long and how wide they are,
# half across, how far apart they stand and how far they swing when she flies, in radians, and how
# often in a second.
#
# In the air she is drawn so far up for every tile that she is high, in tiles, and larger by this share for each, because she is closer to whoever looks on.
# A young queen is as long as in the nest, where QueenRenderer draws her, and has the same body and stripes, which are bowed by so much. A male is smaller than a worker. And she has a little of the queen's colour.
const STRIPE_POINTS := 10
const STRIPES_BOW := 0.07
const WING_ROOT := Vector2(0.26, 0.32)
const MALES_WING_ROOT := Vector2(0.08, 0.36)
const WING := Vector2(0.52, 0.12)
const WINGS_APART := 0.42
const WINGS_SWING := 0.5
const WINGBEATS := 11.0
const UP_PER_TILE := 0.32
const LARGER_PER_TILE := 0.09
const MALE_SMALLER := 0.8
# Her wings where she has thrown them off, as [where, which way, how long], and the lumps around the hole that she breaks open.
const FALLEN_WINGS: Array[Array] = [[Vector2(-0.1, 0.34), 0.7, 0.98], [Vector2(-0.35, -0.26), -2.2, 0.98], [Vector2(-0.55, 0.3), 2.5, 0.72], [Vector2(0.12, -0.34), -0.5, 0.72]]
const LOOSE_LUMPS := 40
# STRANGERS. The haze around an ant that smells wrong: so many puffs, how large, how far they get from its middle, along it and across, in body lengths, how fast they
# drift, and in how many seconds it is there.
const HAZE_PUFFS := 5
const HAZE_RADIUS := 0.62
const HAZE_REACHES := Vector2(0.42, 0.26)
# Seen from the side the middle of an ant is so far above its feet, in body lengths.
const HAZE_HIGH := 0.3
const HAZE_DRIFTS := 0.9
const HAZE_COMES_IN := 0.25
# Ants that have hold of each other shake and swing about: so far, in tiles, and in radians, and how fast, in radians a second.
const WRESTLES_FAR := 0.055
const WRESTLES_TURNED := 0.16
const WRESTLES_FAST := Vector2(23.0, 17.0)
# How much larger the notch is in the air that points to the other land.
const NOTCH_IN_AIR := 1.7
# Those that point to other nests of the colony have their full size up to so far away, in tiles, and are never smaller than this share of it.
const KIN_IS_NEAR := 45.0
const KIN_SMALLEST := 0.7
# And they are so much further out than the one that points home, in body lengths, because that may be the same way.
const KIN_FURTHER_OUT := 0.34
# No further away than this the place for a nest is right below, and it is looked for again when she has got so much further, in tiles.
const ROOM_IS_HERE := 0.6
const ROOM_AGAIN_AFTER := 1.5
const QUEENLY := 0.4
# AGE. An ant that has just come out of its pupa is still this pale for so many seconds, and gets
# darker all the while. One that is old gets a little greyer from this share of its life on.
const YOUNG_FOR := 75.0
const YOUNG_PALER := 0.62
const OLD_FROM := 0.75
const OLD_GREYER := 0.3
# TAKING UP AND PUTTING DOWN. An ant bows for it, for so many seconds and so deep, in radians, over
# its front feet: they are so far ahead of its middle, in body lengths. What it takes up comes into
# its jaws between so many and so many seconds later.
const BOWS_FOR := 0.36
const BOW := 0.17
const FRONT_FEET := 0.34
const TAKES_IN := Vector2(0.08, 0.26)
# The player's ant can have more dirt in its jaws than the others: the lump is up to so many times as
# large.
const LARGEST_LOAD := 1.9
# A piece of meat is so much larger than a crumb.
const MEAT_LARGER := 1.35
# And a piece of fungus: its picture has some room around it.
const FUNGUS_LARGER := 1.75
# STIFF. So much paler than the living, and where snow lies on its back: ahead of its middle, aside, and how large, in
# body lengths.
const STIFF_PALER := 0.5
const SNOWED_ON: Array[Vector3] = [Vector3(-0.3, 0.03, 0.15), Vector3(-0.13, -0.05, 0.07), Vector3(0.05, 0.01, 0.08), Vector3(0.22, -0.02, 0.07), Vector3(-0.37, -0.07, 0.07)]
# With how many points the outline of a leaf is drawn that an ant drags.
const LEAF_POINTS := 14
# How large a small stone is in its jaws, from the middle to the side, in tiles.
const PEBBLE_RADIUS := 0.14
# A piece of a leaf stands up over the ant like a sail, and leans back and to one side: which way up is on it, as ahead, height and to the side. How
# far back from the jaws its middle is, and how high above them, as shares of how large it is.
const SAIL_UP := Vector3(-0.3, 0.86, 0.42)
const SAIL_BACK := 0.55
const SAIL_HIGH := 0.8
# What has been cut off as a whole trails over the back instead, and rises toward its end by so much of its length.
const TRAILS_UP := 0.3
const RESIN_RADIUS := 0.15
# From how full on its crop shows, as a share, between how many plates of its hind part, and how often
# it sips in a second while it drinks.
const SHOWS_FROM := 0.12
const PLATES := 4
const SWELLS := 0.16
const GETS_FAT := Vector2(0.24, 0.62)  # along its body and across it: it gets round rather than long
const SHOWS_THE_MATTER_FOR := 6.0
# In how many steps it fills, for the eye.
const CROP_STEPS := 8
const ROUND_IN := 12.0
const SIPS := 1.6
# EATING. An ant bites off its crumb in so many bites, and nods with each by so much, in radians.
const BITES := 5
const NODS := 0.07
# Half of how long the needles are that it carries, in tiles. And one that pushes through what lies over a hole nods like this, in radians, so fast.
const NEEDLES_HALF := 0.36
const PUSHES := 0.14
const PUSHES_FAST := 22.0
# One that has bitten a ladybird wipes its mouth on whatever it stands on: it puts its head down by so much and swings it to either side, both in radians, so
# fast.
const WIPES := 0.13
const WIPES_ASIDE := 0.2
const WIPES_FAST := 13.0
# MOUTH TO MOUTH. Two ants that share food step up to each other until their middles are so far
# apart, in body lengths, by at most so many tiles each, and back again at the end: each in this
# share of the time. Then there is a drop between their mouths, of this size, in body lengths, that
# swells and is drunk so often. And they stroke each other with their feelers, so much faster than
# they feel about at other times.
const HEADS_TOUCH := 1.2
const STEPS_UP := 0.3
const STEPS_UP_IN := 0.22
const DROP_RADIUS := 0.075
const DROPS := 3
const FEELS_FASTER := 4.0
# HUNGER. The edge of the player's ant fades down to this when it is about to starve.
const FAINT_MARK := 0.12
# Ants this far off the screen are not even looked at, in tiles. It is more than any of them
# goes in one tick, or the view in one frame.
const OUT_OF_VIEW := 2.0

# Set by the owning view before this enters the tree.
var driver: WorldDriver
var scene_sim: SceneSim
# Pixels per tile at 1x zoom, from the "presentation" section of tuning.json.
var tile_render_size: float = 0.0
# While the view tips over from one scene to the other: how, or null.
var tipping: Tipping
# The ant's length in tiles, and its colour: the owning view's exports.
var body_length: float = 0.0
var colour := Color.BLACK
var stick_colour := Color.WHITE
var leaf_colour := Color.WHITE
var frosty_colour := Color.WHITE
var drop_colour := Color.WHITE  # of food that goes from mouth to mouth
var meat_colour := Color.WHITE
var crop_colour := Color.WHITE
var _crop_meshes: Dictionary[int, ArrayMesh] = {}
# One that has put on fat for the winter (Fat) gets round behind as well, and is pale between its plates.
var fat_colour := Color.WHITE
var _fat_meshes: Dictionary[int, ArrayMesh] = {}
# For how much longer the notch is there that points to what keeps the colony from resting (Rest), in seconds.
var _matter_for := 0.0
var spoil_colour := Color.WHITE
var clay_colour := Color.WHITE
var mark_colour := Color.WHITE
var alarm_colour := Color.RED
var young_colour := Color.WHITE
var wing_colour := Color(1.0, 1.0, 1.0, 0.5)
var shadow_colour := Color(0.0, 0.0, 0.0, 0.3)
# That of the notch that points to the other nest (Kin).
var kin_colour := Color.WHITE
# What young queens have something of, and what ants of other colonies look like (Founding).
var queen_colour := Color.BLACK
var stripe_colour := Color.WHITE
var stranger_colour := Color.BLACK
# Of leaf-cutters (Choice.Ants), where they are lit.
var cutter_colour := Color.BROWN
# The same scene as another colony has it that lives on the same land, or null: its stiff ants lie there as well. All other ants of theirs the scene knows (SceneSim.others).
# They are as black as yours, but there is a haze of this colour around those that the player's ant can smell, which is from so close, in tiles.
var others: SceneSim
var haze_colour := Color.MAGENTA
var smelled_from := 0.0
var loose_earth_colour := Color.BLACK
# How often the front feet of an ant go round that goes on digging, in rounds a second.
# Another export.
var rakes_per_second: float = 0.0

# What each ant has been doing, as drawn, by ant id. Presentation state only: it never
# reaches the sim.
var _gaits: Dictionary[int, Gait] = {}
# This frame's ants, worked out in _process and drawn in _draw.
var _drawn: Array[DrawnAnt] = []
var _shape := AntShape.new()
# The pieces of leaves that they carry have a picture and a shader of their own (SnippetShape), so they go onto something else that is over all
# the ants here: three corners for each triangle, in pixels.
var _sails := RID()
var _sail_skin: ShaderMaterial
var _sail_corners := PackedVector2Array()
var _sail_places := PackedVector2Array()
var _sail_colours := PackedColorArray()
# What it draws from now (_set_out_from).
var _placed := Transform2D.IDENTITY
var _brood := BroodPictures.new()
var _notch: ArrayMesh
var _notch_length_px := 0.0
# An arrowhead that points to danger, and its edge, for ants of this length.
var _danger: ArrayMesh
var _danger_edge: ArrayMesh
var _danger_length_px := 0.0
# How long it has been drawing, without the pauses.
var _seconds := 0.0
# Where a young queen would find room for her nest, and from where that was looked for (_room_for_nest).
var _room_at := Vector2.INF
var _room_from := Vector2.INF


class Gait:
	# As it was drawn in the last frame.
	var pose: AntPose
	# How round it is as drawn (Fat), from 0 to 1, or -1 before the first time.
	var fat := -1.0
	# How plain it is that it smells wrong, from 0 to 1.
	var strange := 0.0
	# Which way it faces as drawn: from 0, along the outline, to PI, against it.
	var yaw := 0.0
	# How far it has walked, in tiles, with the steps that it makes when it turns. And how long
	# it has made none, and has not come any further, both in seconds: they differ while it
	# turns on the spot.
	var walked := 0.0
	var still_for := INF
	var here_for := INF
	# While it digs or bites: how much longer it is drawn doing that, in seconds, which way it
	# faces for it, as yaw, and how steeply it bites, from 0 to 1. And how often its front feet
	# have gone round, and how often they are to.
	var works_for := 0.0
	var work_yaw := 0.0
	var work_lean := 0.0
	var raked := 0.0
	var rake_to := 0.0
	var was_digging := false
	# What it has in its jaws, for how long, and how much longer it bows, both in seconds.
	var carried := Ant.Carried.NOTHING
	var carried_for := INF
	var bows_for := 0.0
	# Up on a plant while the view leans over: how it was drawn last, in space.
	var is_perched := false
	var perched := Transform3D.IDENTITY

	func _init(first: AntPose) -> void:
		pose = first
		yaw = facing_of(first)

	# Nobody digs while going somewhere, as into the hole that it has just dug.
	func is_working() -> bool:
		return works_for > 0.0 and here_for > 0.0

	static func facing_of(ant_pose: AntPose) -> float:
		return acos(clampf(ant_pose.facing, -1.0, 1.0))


# Which ants of the scene it draws: all of them, only those that are below the leaves of plants, or only those above. Seen from above those are
# the ones on top of a leaf, and while the view leans over (Leaning) all that are up on a plant (Climbing).
enum Shows { ALL, ON_GROUND, UP }

var shows := Shows.ALL
# The gardens in this nest, which ants walk over, or null.
var garden: GardenRenderer


class DrawnAnt:
	var pose: AntPose
	# If it is up on a plant and the view leans over: how it is turned in space, and where it is.
	var perched := Transform3D.IDENTITY
	var look: Vector3i  # Which mesh it is (AntShape.look).
	var carried: Ant.Carried
	var stick_length := 0.0  # Of the stick that it drags, in tiles.
	var burden: Ant = null  # The stiff one that it carries.
	var piece: Waste.Piece = null  # What it carries to the waste heap.
	var snippet: Cutting.Snippet = null  # And what it has cut off a plant.
	var is_sprout := false  # Whether what it has for the larvae is a seed that has sprouted.
	var kind := 0  # Of the crumb that it carries or eats (Crumb.Kind, Ant.MEAT_MEAL).
	var number := 0  # And which picture of it.
	var wet := 0.0  # From rain, from 0 to 1.
	var brood: BroodPictures.Look = null  # Of the larva that it carries, or the egg or the pupa.
	var is_marked: bool  # the player's
	# Whether it rakes back earth now, how far round its front feet are, and whether it faces
	# along the outline or against it, as 1 or -1.
	var is_raking := false
	var raked := 0.0
	var side := 1.0
	var is_calling := false  # the player's ant (Messenger)
	var tint := Color.BLACK  # by its age
	# How much of its load has come into its jaws, from 0 to 1, and how far it bows, in radians.
	var load_share := 1.0
	var bow := 0.0
	var load_size := 1.0  # how much larger its load of dirt is than a worker's
	var clay_share := 0.0  # and how much of that is clay
	var mark := Color.WHITE  # of the player's
	# How much of the crumb is left that it eats, from 0 to 1, and how large the drop is that it gives
	# to another, as a share.
	var meal := 0.0
	var drop := 0.0
	# How full its crop is, from 0 to 1. And how round it is for the winter.
	var full := 0.0
	var fat := 0.0
	var footing: Footing = null  # on the surface: how it stands there
	var yaw := 0.0  # How far it has turned round, as Gait has it.
	var seen: AntShape.Seen = null  # How it lies to whoever looks on, while the view tips over.
	# Whether it has wings, and for how long it has been in the air, in seconds.
	var is_winged := false
	var is_queen := false  # A young one, who has another body.
	var flight := 0.0
	# How large it is, as a share of others of its caste.
	var size := 1.0
	# Whether the meat in its jaws is a whole aphid, and whether that is a black one.
	var is_aphid := false
	var is_dark := false
	# How far it swings to its side, in radians.
	var sways := 0.0
	var strange := 0.0  # How much haze there is around it.

	func _init(ant_pose: AntPose, ant_look: Vector3i, in_its_jaws: Ant.Carried, is_possessed: bool) -> void:
		pose = ant_pose
		look = ant_look
		carried = in_its_jaws
		is_marked = is_possessed


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # For the crumbs.
	_sail_skin = SnippetRenderer.skin(tile_render_size)
	_sails = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_sails, get_canvas_item())
	RenderingServer.canvas_item_set_material(_sails, _sail_skin.get_rid())
	RenderingServer.canvas_item_set_default_texture_filter(_sails, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _sails.is_valid():
		RenderingServer.free_rid(_sails)


# Works out what each ant looks like in this frame. Ants move every tick and are blended every
# frame, so the drawing is out of date every frame.
func _process(delta: float) -> void:
	_drawn.clear()
	if scene_sim == null:
		return
	var is_paused := driver.speed == 0
	if not is_paused:
		_seconds += delta
		_matter_for = maxf(_matter_for - delta, 0.0)
	var marked: DrawnAnt = null
	# Rebuilt each frame, so an ant that has gone, or that nobody sees, leaves nothing behind.
	var gaits: Dictionary[int, Gait] = {}
	var view := _view().grow(OUT_OF_VIEW)
	# Those of other colonies first, so that they are below the player's in a crowd.
	var yours := driver.possessed_ant()
	for ant: Ant in _strangers() + scene_sim.others + _ants():
		if not view.has_point(ant.position) and (tipping == null or ant.id != driver.world.possessed_id):
			continue
		if shows != Shows.ALL and (ant.altitude > 0.0 or (ant.plant_id >= 0 and (tipping != null or Climbing.is_on_top(ant)))) != (shows == Shows.UP):
			continue
		var pose := driver.drawn_pose(ant)
		if ant.was_held or (ant.is_biting and ant.foe_id >= 0):
			pose.position += Vector2(sin(_seconds * WRESTLES_FAST.x + ant.id), cos(_seconds * WRESTLES_FAST.y + ant.id * 1.7)) * WRESTLES_FAR
			pose.bearing += sin(_seconds * WRESTLES_FAST.y + ant.id * 2.3) * WRESTLES_TURNED
		var drop := _step_up_to_the_other(ant, pose)
		if garden != null and pose.normal.y < -0.7:
			pose.position.y -= garden.height_at(pose.position)
		if ant.afloat:
			pose.position.y += WaterRenderer.bobs(pose.position.x, _seconds)
		var gait: Gait = _gaits.get(ant.id)
		if gait == null:
			gait = Gait.new(pose)
			gait.carried = ant.carried
		var footing := Footing.on(scene_sim, pose.position, pose.bearing, body_length) if scene_sim is SurfaceSim and pose.altitude <= 0.0 else null
		if not is_paused:
			_go_on(gait, ant, pose, delta, cos(footing.pitch) if footing != null else 1.0)
		gaits[ant.id] = gait
		var drawn := DrawnAnt.new(pose, _look(gait, ant), ant.carried, ant.id == driver.world.possessed_id)
		if ant.carried == Ant.Carried.LARVA:
			drawn.brood = BroodPictures.Look.of(ant.larva, driver.world.colony, driver.world.rearing().share_of(ant.larva))
		drawn.wet = ant.wet if drawn.is_marked else 0.0
		drawn.kind = ant.meal_kind if ant.meal_left > 0.0 else ant.load_kind as int
		drawn.number = ant.id
		drawn.stick_length = ant.stick_length
		drawn.burden = ant.burden
		drawn.piece = ant.piece
		drawn.snippet = ant.snippet
		drawn.is_sprout = ant.is_load_sprouted
		drawn.is_aphid = ant.is_load_aphid
		drawn.is_dark = ant.is_load_dark
		drawn.footing = footing
		drawn.is_raking = gait.is_working() and not ant.is_biting
		drawn.raked = gait.raked
		drawn.side = 1.0 if gait.yaw < PI / 2.0 else -1.0
		drawn.yaw = gait.yaw
		if pose.is_up and tipping != null:
			drawn.perched = _ease_over(gait, pose, delta)
		drawn.is_calling = ant.state == Ant.State.CALLING and not drawn.is_marked
		drawn.tint = _tint(ant)
		if ant.id >= World.FIRST_OF_GUESTS:
			var is_smelled := yours != null and yours.scene_id == scene_sim.id and yours.altitude <= 0.0 and yours.position.distance_to(ant.position) <= smelled_from
			gait.strange = move_toward(gait.strange, 1.0 if is_smelled else 0.0, delta / HAZE_COMES_IN)
			drawn.strange = gait.strange
		drawn.load_share = smoothstep(TAKES_IN.x, TAKES_IN.y, gait.carried_for)
		if ant.carried == Ant.Carried.SPOIL:
			drawn.clay_share = Clay.share_of(ant)
			drawn.load_size = clampf(sqrt(ant.load_cells / float(driver.world.hauling().cells_per_load(driver.world.nest.terrain))), 0.8, LARGEST_LOAD)
		drawn.bow = BOW * sin(PI * gait.bows_for / BOWS_FOR) * drawn.side
		drawn.drop = drop
		drawn.full = clampf(ant.crop / (Eating.CROP_HOLDS * driver.world.colony.food_per_crumb()), 0.0, 1.0)
		# It does not get round all at once.
		gait.fat = move_toward(gait.fat, driver.world.fat().share(ant, driver.world.colony), delta * driver.speed / ROUND_IN) if gait.fat >= 0.0 else driver.world.fat().share(ant, driver.world.colony)
		drawn.fat = gait.fat
		if ant.drinks_left > 0.0:
			drawn.bow += NODS * absf(sin(ant.drinks_left * SIPS * PI)) * drawn.side
		if ant.pushes_for > 0.0:
			drawn.bow += PUSHES * (0.5 + 0.5 * sin(_seconds * PUSHES_FAST)) * drawn.side
		if ant.wipes_left > 0.0:
			var share := minf(ant.wipes_left * 3.0, 1.0)
			drawn.bow += WIPES * share * drawn.side
			drawn.sways = WIPES_ASIDE * share * sin(ant.wipes_left * WIPES_FAST)
		if ant.meal_left > 0.0:
			drawn.meal = ant.meal_left / driver.world.eating().meal_time
			drawn.bow += NODS * absf(sin(drawn.meal * BITES * PI)) * drawn.side
		drawn.is_winged = (ant.caste == Ant.Caste.WINGED or ant.caste == Ant.Caste.MALE) and not ant.is_wingless
		drawn.is_queen = ant.caste == Ant.Caste.WINGED
		drawn.flight = ant.flight
		drawn.size = _size_of(ant)
		if drawn.is_marked:
			marked = drawn
			# The more it is hurt, by the worm or by strangers, the more its edge has the colour of alarm. It has no other bar.
			var full := driver.world.raids().soldier_health
			drawn.mark = mark_colour.lerp(alarm_colour, clampf(1.0 - ant.health / full, 0.0, 1.0)) if ant.caste != Ant.Caste.WINGED else mark_colour
			if driver.world.founding == null and drawn.is_winged and ant.mated >= 1.0 and not driver.is_abroad() and Founding.has_room_for_nest(ant.position, driver.home.surface):
				drawn.mark = kin_colour  # Here she could found her nest.
			if driver.world.founding != null and ant.caste == Ant.Caste.WINGED:
				drawn.mark = mark_colour.lerp(alarm_colour, clampf(1.0 - driver.world.founding.health, 0.0, 1.0))
			drawn.mark.a *= lerpf(1.0, FAINT_MARK, driver.world.eating().faintness(ant))
			drawn.mark = drawn.mark.lerp(Color(frosty_colour, drawn.mark.a * 0.75), ant.chill)
		else:
			_drawn.append(drawn)
	# Over all the others, so that no crowd hides it.
	if marked != null:
		_drawn.append(marked)
	_gaits = gaits
	queue_redraw()


# Everybody of the player's colony who is in this scene: outside those from its other nests as well (Kin). And whoever belongs to nobody here.
func _ants() -> Array[Ant]:
	return (scene_sim as SurfaceSim).ants_of_colony() if scene_sim is SurfaceSim else scene_sim.ants


func _strangers() -> Array[Ant]:
	if not scene_sim is SurfaceSim or (scene_sim as SurfaceSim).friends.is_empty():
		return scene_sim.strangers
	var all: Array[Ant] = scene_sim.strangers.duplicate()
	for other in (scene_sim as SurfaceSim).friends:
		all.append_array(other.strangers)
	return all


# Those that the cold has made stiff, of whatever colony.
func _stiff() -> Array[Ant]:
	var all: Array[Ant] = scene_sim.stiff.duplicate()
	if others != null:
		all.append_array(others.stiff)
	if scene_sim is SurfaceSim:
		for other in (scene_sim as SurfaceSim).friends:
			all.append_array(other.stiff)
	return all


func _waste() -> Array[Waste.Piece]:
	return (scene_sim as SurfaceSim).waste_of_colony() if scene_sim is SurfaceSim else scene_sim.waste


# One frame further. How far an ant has gone is measured on the drawn, blended position, which
# moves evenly from frame to frame, rather than on the sim's, which jumps once a tick.
#
# `level` is how much of a way up or down a slope is seen from above, as a share: it makes the steps
# for all of it.
func _go_on(gait: Gait, ant: Ant, pose: AntPose, delta: float, level := 1.0) -> void:
	var before := gait.pose
	gait.pose = pose
	if before.normal.dot(pose.normal) < 0.0 and before.height * pose.height < 0.0:
		# It has set off to roll over. From here on it is told from the surface it is making for
		# (AntPose.blended_to), and there it faces the other way along the outline.
		gait.yaw = PI - gait.yaw
	gait.carried_for += delta
	gait.bows_for = maxf(gait.bows_for - delta, 0.0)
	if ant.carried != gait.carried:
		gait.carried = ant.carried
		gait.carried_for = 0.0
		gait.bows_for = BOWS_FOR
	var yaw_before := gait.yaw
	_work(gait, ant, pose, delta)
	# The sim says which way it faces, and how fast it turns. It does not say that an ant turns
	# to what it bites, because that makes no difference there.
	var turn_rate := maxf(TURNS_TO_BITE, driver.world.movement().turn_rate * driver.speed)
	gait.yaw = move_toward(gait.yaw, gait.work_yaw if gait.is_working() else Gait.facing_of(pose), turn_rate * delta)
	var turned := absf(gait.yaw - yaw_before)
	if pose.scene_id == SceneSim.SceneId.SURFACE:
		turned = absf(angle_difference(before.bearing, pose.bearing))
	var moved := Vector2(before.position.distance_to(pose.position), pose.high - before.high).length() / level
	var stepped := maxf(moved, turned * TURN_RADIUS)
	# One that drags something walks backward.
	var goes_back := pose.scene_id == SceneSim.SceneId.SURFACE and moved >= turned * TURN_RADIUS \
		and (pose.position - before.position).dot(Vector2.from_angle(pose.bearing)) < 0.0
	if ant.afloat:
		stepped = maxf(stepped, PADDLES * delta)  # With all six legs, whether it gets anywhere or not.
	gait.walked += -stepped if goes_back else stepped
	gait.still_for = 0.0 if stepped > STANDS_BELOW * delta else gait.still_for + delta
	gait.here_for = 0.0 if moved > STANDS_BELOW * delta else gait.here_for + delta


# Two ants that stand mouth to mouth in the sim have a little room between them. Here they step up
# to each other. Moves `pose` for that, and returns how large the drop is that this one gives, as a
# share: 0 if it gives none. The player's ant goes wherever the thumb takes it.
func _step_up_to_the_other(ant: Ant, pose: AntPose) -> float:
	if ant.share_left <= 0.0:
		return 0.0
	var other := scene_sim.find_ant(ant.shares_with)
	if other == null:
		return 0.0
	var share := 1.0 - ant.share_left / driver.world.eating().share_time
	var close := smoothstep(0.0, STEPS_UP_IN, share) * (1.0 - smoothstep(1.0 - STEPS_UP_IN, 1.0, share))
	var gap := ant.position.distance_to(other.position)
	var too_far := gap - HEADS_TOUCH * body_length
	if not ant.is_steered:
		pose.position += ant.position.direction_to(other.position) * clampf(too_far / (1.0 if other.is_steered else 2.0), -STEPS_UP, STEPS_UP) * close
	if not ant.is_giving or too_far > STEPS_UP * 2.0:
		return 0.0
	return close * (0.55 + 0.45 * absf(sin(share * DROPS * PI)))


# What an ant does that digs, or that bites the worm.
func _work(gait: Gait, ant: Ant, pose: AntPose, delta: float) -> void:
	gait.works_for = maxf(gait.works_for - delta, 0.0)
	if ant.digging or ant.is_biting:
		gait.works_for = DIGS_ON_FOR
		_turn_to_work(gait, ant, pose)
		if not ant.digs_by_strokes:
			gait.rake_to = gait.raked + rakes_per_second * delta
		elif not gait.was_digging:
			gait.rake_to += ROUNDS_PER_STROKE
	gait.was_digging = ant.digging
	gait.raked = move_toward(gait.raked, gait.rake_to, FASTEST_RAKE * delta)


func _turn_to_work(gait: Gait, ant: Ant, pose: AntPose) -> void:
	var worm := driver.world.raids().worm
	if pose.scene_id == SceneSim.SceneId.SURFACE or (ant.is_biting and worm == null):
		return  # Outside the sim turns it to the worm.
	var at := worm.nearest_part(ant.position, ant.scene_id) if ant.is_biting else ant.bite_centre
	var way := ant.position.direction_to(at)
	var along := way.dot(Vector2(-pose.normal.y, pose.normal.x))
	if absf(along) > IS_TO_ONE_SIDE:
		gait.work_yaw = 0.0 if along > 0.0 else PI
	else:
		gait.work_yaw = 0.0 if gait.yaw < PI / 2.0 else PI
	gait.work_lean = clampf(asin(clampf(-way.dot(pose.normal), -1.0, 1.0)) / (PI / 2.0), 0.0, 1.0)


# Which silhouette an ant has now.
func _look(gait: Gait, ant: Ant) -> Vector3i:
	var pose := AntShape.Pose.REST
	var round_share := 0.0  # how far it is through whatever goes round and round
	if gait.is_working():
		pose = AntShape.Pose.DIG
		round_share = gait.raked
	elif gait.still_for < STANDS_AFTER:
		pose = AntShape.Pose.WALK
		round_share = gait.walked / AntShape.CYCLE
	else:
		# Each ant in a rhythm of its own.
		round_share = _seconds * FEELS_PER_SECOND * (FEELS_FASTER if ant.share_left > 0.0 else 1.0) + sin(_seconds * UNEVEN_RHYTHM + ant.id * 1.7) * FEELS_UNEVENLY + ant.id * 0.37
	var frame := floori(fposmod(round_share, 1.0) * AntShape.frames_in(pose))
	return AntShape.look(scene_sim.id == SceneSim.SceneId.SURFACE, ant.caste == Ant.Caste.SOLDIER, pose, frame,
		gait.yaw, acos(clampf(gait.pose.height, -1.0, 1.0)), gait.work_lean, _is_cutter(ant), ant.caste == Ant.Caste.WINGED)


# Whether it is a leaf-cutter, and so looks different: one of yours, or of the rivals (Choice.Ants).
func _is_cutter(ant: Ant) -> bool:
	if ant.id < 0:
		return false
	var rivals := driver.rivals()
	return rivals != null and rivals.world.nest.lives_on_fungus if ant.id >= World.FIRST_OF_GUESTS else driver.home.nest.lives_on_fungus


func _draw() -> void:
	RenderingServer.canvas_item_clear(_sails)
	_draw_all()
	if not _sail_corners.is_empty():
		SnippetRenderer.put(_sails, _sail_corners, _sail_places, _sail_colours)
		_sail_corners.clear()
		_sail_places.clear()
		_sail_colours.clear()


func _draw_all() -> void:
	# How much the camera magnifies this drawing. Silhouettes are made at the size
	# they have on screen, then scaled back down by this when they are drawn.
	var zoom := get_canvas_transform().get_scale().x
	var length_px := body_length * tile_render_size * zoom
	if length_px <= 0.0 or (_drawn.is_empty() and scene_sim.remains.is_empty() and _stiff().is_empty() and _waste().is_empty() and driver.world.founding == null):
		return
	_shape.length_tiles = body_length
	_shape.length_px = length_px
	_shape.begin_frame()
	_draw_the_dead(zoom)
	_draw_dead_waste(zoom)
	_draw_the_stiff(zoom, length_px)
	if _drawn.is_empty():
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var last := _drawn[_drawn.size() - 1]
	var edge_px := _edge_of(last, length_px)  # Only the last one can have one.
	if last.is_marked:
		# The player's own ant is the one that is looked at, so it goes first if there are more
		# new meshes to make than there is time for in one frame.
		_shape.mesh(last.look, edge_px)
		_shape.mesh(last.look)
	var view := _view()
	_draw_what_she_leaves(length_px, zoom)
	if tipping != null:
		_draw_tipping(length_px, edge_px, zoom)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	if scene_sim.id == SceneSim.SceneId.SURFACE:
		# All the shadows first, so that none falls on another ant.
		for drawn in _drawn:
			if view.grow(body_length).has_point(drawn.pose.position) and drawn.pose.altitude <= 0.0 and not drawn.pose.is_up:
				_place(drawn, zoom)
				_draw_shadow(drawn, length_px, zoom)
	for drawn in _drawn:
		if drawn.strange > 0.0:
			_place(drawn, zoom)
			_draw_haze(drawn, length_px)
	for drawn in _drawn:
		if not view.grow(body_length).has_point(drawn.pose.position):
			continue
		_place(drawn, zoom, drawn.bow)
		if drawn.is_winged:
			_draw_winged(drawn, length_px, edge_px, zoom)
			if drawn.is_marked and drawn.pose.scene_id == SceneSim.SceneId.SURFACE:
				_draw_notches_to_kin(drawn, view, zoom, length_px)
			continue
		if drawn.is_marked:
			# First the same shape a little fatter, which shows all round it.
			_draw_ant(drawn, length_px, drawn.mark, edge_px)
			if length_px < RING_BELOW_PX:
				draw_arc(Vector2.ZERO, RING_RADIUS_PX, 0.0, TAU, RING_POINTS, Color(mark_colour, drawn.mark.a), RING_WIDTH_PX, true)
		_draw_ant(drawn, length_px, drawn.tint)
		if drawn.is_queen:
			_draw_stripes(drawn, length_px)
		if maxf(drawn.full, drawn.fat) > SHOWS_FROM:
			_draw_crop(drawn, length_px, edge_px)
		if drawn.wet > 0.0:
			_draw_wet(drawn, length_px)
		if drawn.is_raking:
			_draw_raked_earth(drawn, length_px)
		if drawn.carried != Ant.Carried.NOTHING:
			_draw_load(drawn, length_px, edge_px)
		elif drawn.meal > 0.0:
			_draw_meal(drawn, length_px)
		if drawn.drop > 0.0:
			var drop := CrumbTexture.rect(_held(drawn), DROP_RADIUS * drawn.drop * length_px)
			draw_texture_rect(CrumbTexture.get_texture(), drop, false, drop_colour)
		if drawn.is_calling:
			_draw_calls(drawn, length_px)
		if drawn.is_marked and drawn.pose.scene_id == SceneSim.SceneId.SURFACE:
			_draw_notch(drawn.pose, view, zoom, length_px)
			_draw_notches_to_kin(drawn, view, zoom, length_px)
		if drawn.is_marked:
			var towards := _way_to_danger(drawn, view)
			if towards != Vector2.ZERO:
				draw_set_transform(drawn.pose.position * tile_render_size, towards.angle(), Vector2.ONE / zoom)
				_draw_danger(length_px, towards.length())
		if drawn.is_marked and _matter_for > 0.0:
			_draw_notch_to_matter(drawn, zoom, length_px)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# All of them while the view tips over (Tipping). Everything flat in this scene is squashed then, but an ant is
# not flat: each is drawn as it is seen from there, so that it stands up as one comes down to its side.
func _draw_tipping(length_px: float, edge_px: float, zoom: float) -> void:
	var is_outside := scene_sim.id == SceneSim.SceneId.SURFACE
	var unsquashed := tipping.layout(scene_sim.id, tile_render_size).affine_inverse()
	var seen_ants: Array[DrawnAnt] = []
	for drawn in _drawn:
		var below := tipping.seen(tipping.in_space(scene_sim.id, drawn.pose.position)).y - tipping.line_at().y
		if drawn.pose.is_up:
			seen_ants.append(drawn)
			continue
		# Beyond the horizon, or in front of the cut, there is no ground to see for it to stand on.
		if drawn.is_marked or (below > -tipping.horizon() and below < tipping.cut() if is_outside else tipping.nest_shows() > 0.0):
			seen_ants.append(drawn)
	if is_outside:
		for drawn in seen_ants:
			if drawn.pose.altitude <= 0.0 and not drawn.pose.is_up:
				# On whatever it stands on.
				var high := drawn.footing.height * cos(tipping.angle()) / tipping.squash(scene_sim.id)
				draw_set_transform((drawn.pose.position - Vector2(0.0, high)) * tile_render_size, drawn.pose.bearing, Vector2.ONE / zoom)
				_draw_shadow(drawn, length_px, zoom)
	for drawn in seen_ants:
		if drawn.pose.altitude > 0.0:
			_place(drawn, zoom)
			_draw_winged(drawn, length_px, edge_px, zoom)
			continue
		var turned := Tipping.turned_in(drawn.pose, drawn.yaw, drawn.footing)
		var at := tipping.in_space(scene_sim.id, drawn.pose.position, drawn.footing.height if drawn.footing != null else 0.0)
		if drawn.pose.is_up:
			# Up there it nods and swings its head as well.
			turned = drawn.perched.basis * Basis(Vector3.UP, drawn.sways) * Basis(Vector3.BACK, -absf(drawn.bow))
			at = drawn.perched.origin
		if drawn.is_marked:
			var come := tipping.come_over(turned, at)
			turned = come.basis
			at = come.origin
		var place := tipping.seen(at)
		var tint := drawn.tint
		if not is_outside and not drawn.is_marked:
			# It goes along with the slice through the nest, and fades with that.
			place.y += tipping.cut()
			tint.a *= tipping.nest_shows()
		_placed = unsquashed * Transform2D(0.0, Vector2.ONE / zoom, 0.0, place * tile_render_size)
		draw_set_transform_matrix(_placed)
		drawn.seen = tipping.lies(turned, _shape.size_of(drawn.look) * drawn.size, drawn.footing.larger() if drawn.footing != null else 1.0)
		if drawn.is_winged:
			_draw_winged(drawn, length_px * drawn.size, edge_px, zoom)
			continue
		if drawn.strange > 0.0:
			_draw_haze(drawn, length_px)
		if drawn.is_marked:
			_shape.draw_from(self, drawn.look, drawn.seen, drawn.mark, edge_px)
		_shape.draw_from(self, drawn.look, drawn.seen, tint)
		if drawn.is_queen:
			_draw_stripes(drawn, length_px * drawn.size, tint.a)
		if tint.a < 1.0:
			continue
		if maxf(drawn.full, drawn.fat) > SHOWS_FROM:
			_draw_crop(drawn, length_px, edge_px)
		if drawn.carried != Ant.Carried.NOTHING:
			_draw_load(drawn, length_px, edge_px)
		elif drawn.meal > 0.0:
			_draw_meal(drawn, length_px)
		if drawn.is_marked and drawn.pose.is_up:
			# The ground is seen from the side then, so what is far behind it is only a little further up.
			var towards := _way_to_danger(drawn, Rect2(drawn.pose.position, Vector2.ZERO))
			if towards != Vector2.ZERO:
				var on_screen := Vector2(towards.x, towards.y * tipping.squash(scene_sim.id))
				draw_set_transform_matrix(unsquashed * Transform2D(on_screen.angle(), Vector2.ONE / zoom, 0.0, place * tile_render_size))
				_draw_danger(length_px, 1.0)


# What an ant that smells wrong gives off, for whoever is close enough to smell it: puffs that drift around it, slowly and never twice the same way.
func _draw_haze(drawn: DrawnAnt, length_px: float) -> void:
	for i in range(HAZE_PUFFS):
		var turn := _seconds * HAZE_DRIFTS * (1.0 + 0.17 * i) + drawn.number * 1.7 + i * 2.4
		var middle := Vector2(cos(turn) * HAZE_REACHES.x, sin(turn * 1.3 + i) * HAZE_REACHES.y - (HAZE_HIGH if drawn.pose.scene_id == SceneSim.SceneId.NEST else 0.0)) * length_px
		var half := length_px * HAZE_RADIUS * (1.0 + 0.2 * sin(turn * 0.7 + i))
		draw_texture_rect(HazeTexture.get_texture(), Rect2(middle - Vector2(half, half), Vector2(half, half) * 2.0), false, Color(haze_colour, haze_colour.a * drawn.strange))


# How an ant up on a plant is turned in space, and where it is. Where it goes over to another leaf, or round to the other side of one, that takes
# it a moment.
func _ease_over(gait: Gait, pose: AntPose, delta: float) -> Transform3D:
	var now := Transform3D(Tipping.turned_in(pose, 0.0, null), tipping.in_space(scene_sim.id, pose.position, pose.high))
	if not gait.is_perched:
		gait.is_perched = true
		gait.perched = now
	else:
		var share := 1.0 - exp(-delta / GOES_OVER_IN)
		var turned := gait.perched.basis.get_rotation_quaternion().slerp(now.basis.get_rotation_quaternion(), share)
		gait.perched = Transform3D(Basis(turned), gait.perched.origin.lerp(now.origin, share))
	return gait.perched


# The player's ant as it was drawn last, or null if it was not in this scene.
func last_marked() -> DrawnAnt:
	return _drawn[-1] if not _drawn.is_empty() and _drawn[-1].is_marked else null


# An ant, or with `edge_px` the edge that shows all round it. On a slope its legs are drawn one by
# one: its feet are where the ground is, while its body leans.
func _draw_ant(drawn: DrawnAnt, length_px: float, tint: Color, edge_px := 0.0) -> void:
	var footing := drawn.footing
	if footing == null or footing.is_level():
		var larger := Vector2.ONE * (footing.larger() if footing != null else 1.0)
		draw_mesh(_shape.mesh(drawn.look, edge_px), null, Transform2D(0.0, larger, 0.0, Vector2.ZERO), tint)
		return
	for leg in _shape.legs(drawn.look):
		var points := PackedVector2Array()
		for point in leg:
			points.append(footing.seen(point))
		draw_polyline(points, tint, _shape.leg_width(edge_px) * footing.larger(), true)
	draw_mesh(_shape.mesh(AntShape.without_legs(drawn.look), edge_px), null, footing.of_body(length_px), tint)


# Drops of rain on its back.
func _draw_wet(drawn: DrawnAnt, length_px: float) -> void:
	var on := drawn.footing.of_body(length_px) if drawn.footing != null and not drawn.footing.is_level() else Transform2D.IDENTITY
	for i in range(WET_AT.size()):
		var large := WET_AT[i].z * length_px * smoothstep(0.0, 1.0, drawn.wet * WET_AT.size() - i)
		if large < 0.4:
			continue
		var at := on * (Vector2(WET_AT[i].x, WET_AT[i].y) * length_px)
		draw_circle(at, large, WET_EDGE, true, -1.0, true)
		draw_circle(at, large * 0.84, WET, true, -1.0, true)
		draw_circle(at + Vector2(-0.28, -0.32) * large, large * 0.3, WET_LIGHT, true, -1.0, true)


# The shadow of an ant on the surface. It begins at its feet, and is the further off the higher that
# is which throws it.
func _draw_shadow(drawn: DrawnAnt, length_px: float, zoom: float) -> void:
	var footing := drawn.footing
	var of_body := footing.shadow * tile_render_size * zoom
	var per_height := of_body / (Footing.BODY_HEIGHT * length_px)
	var lines := PackedVector2Array()
	for leg in _shape.legs(drawn.look):
		for i in range(2):
			lines.append(footing.seen(leg[i]) + per_height * leg[i].y)
			lines.append(footing.seen(leg[i + 1]) + per_height * leg[i + 1].y)
	draw_multiline(lines, shadow_colour, _shape.leg_width(), true)
	draw_mesh(_shape.mesh(AntShape.without_legs(drawn.look)), null, footing.of_body(length_px).translated(of_body), shadow_colour)
	if drawn.carried == Ant.Carried.FOOD:
		FoodPictures.draw(self, drawn.kind, drawn.number, _held(drawn) + of_body, CRUMB_RADIUS * length_px * drawn.load_share, shadow_colour)
	elif drawn.carried != Ant.Carried.NOTHING and drawn.carried != Ant.Carried.SNIPPET:
		var place := _held(drawn) + of_body
		draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(place, CRUMB_RADIUS * length_px * drawn.load_share * drawn.load_size), false, shadow_colour)


# Where it holds what it has in its jaws, in pixels.
func _held(drawn: DrawnAnt) -> Vector2:
	if drawn.seen != null:
		return drawn.seen.at(_shape.held_in_space(drawn.look) / _shape.size_of(drawn.look))
	return _shape.held_at(drawn.look) if drawn.footing == null else drawn.footing.seen(_shape.held_in_space(drawn.look))


# How large an ant is, as a share of what one of its caste measures as a rule.
func _size_of(ant: Ant) -> float:
	if ant.caste == Ant.Caste.MALE:
		return MALE_SMALLER
	return ant.build if ant.caste != Ant.Caste.WINGED else _queens_size()


# The same for a young queen: what she measures in the nest (Queen), in body lengths of a worker.
func _queens_size() -> float:
	return Queen.LENGTH * Queen.SLENDER / body_length


# How wide the edge of the player's ant is, in pixels of her own size. That of a young queen is as thin as in the nest.
func _edge_of(drawn: DrawnAnt, length_px: float) -> float:
	return maxf(MARK_WIDTH * length_px, MIN_MARK_PX) if not drawn.is_queen else maxf(QueenRenderer.MARK_WIDTH * length_px * 0.5, MIN_MARK_PX / drawn.size)


# The pale stripes across the hind part of a young queen, where its plates have been pushed apart.
func _draw_stripes(drawn: DrawnAnt, length_px: float, opacity := 1.0) -> void:
	var there := _shape.hind_part(drawn.look) if drawn.seen == null else _shape.hind_part_from(drawn.look, drawn.seen)
	if drawn.footing != null and drawn.seen == null:
		there = drawn.footing.of_body(length_px) * there
	for along in QueenRenderer.STRIPES:
		var half := sqrt(1.0 - along * along) * 0.97
		var points := PackedVector2Array()
		for i in range(STRIPE_POINTS + 1):
			var across := i / float(STRIPE_POINTS) * 2.0 - 1.0
			points.append(there * Vector2(along + STRIPES_BOW * (1.0 - across * across), across * half))
		draw_polyline(points, Color(stripe_colour, stripe_colour.a * opacity), maxf(QueenRenderer.STRIPE_WIDTH * length_px, AntShape.MIN_LINE_PX), true)


# What colour an ant has at its age, and when it is cold.
func _tint(ant: Ant) -> Color:
	if ant.id < 0:
		return colour if ant.caste == Ant.Caste.MALE else stranger_colour
	var own := cutter_colour if _is_cutter(ant) else colour
	if ant.caste == Ant.Caste.WINGED:
		return own.lerp(queen_colour, QUEENLY)
	var tint := own
	if ant.life > 0.0 and ant.age < YOUNG_FOR:
		tint = own.lerp(young_colour, YOUNG_PALER * (1.0 - ant.age / YOUNG_FOR))
	elif ant.life > 0.0:
		tint = own.lerp(spoil_colour, OLD_GREYER * smoothstep(OLD_FROM, 1.0, ant.age_share()))
	return tint.lerp(frosty_colour, STIFF_PALER * 0.75 * ant.chill) if ant.chill > 0.0 else tint


# Ants that have died and that nobody has carried off yet. What is left of a worm WormRenderer
# draws, seeds BroodRenderer does, and insects FindsRenderer.
func _draw_the_dead(zoom: float) -> void:
	var view := _view().grow(body_length)
	var is_from_above := scene_sim.id == SceneSim.SceneId.SURFACE
	for body in scene_sim.remains:
		if body.of in [Remains.Of.WORM, Remains.Of.SEEDS, Remains.Of.INSECT] or not view.has_point(body.position):
			continue
		var place := body.position - (Vector2.ZERO if is_from_above else Vector2(0.0, LIES_HIGH * body_length))
		draw_set_transform(place * tile_render_size, body.bearing if is_from_above else 0.0, Vector2.ONE / zoom)
		var look := AntShape.look(is_from_above, body.of == Remains.Of.SOLDIER, AntShape.Pose.REST, 0, 0.0 if body.facing_sign > 0 else PI, 0.0 if is_from_above else PI)
		draw_mesh(_shape.mesh(look), null, Transform2D.IDENTITY, Color(colour.lerp(spoil_colour, DEAD_PALER), clampf(body.left_for / DEAD_FADE_FOR, 0.0, 1.0)))


# And those that lie about until somebody carries them out (Waste).
func _draw_dead_waste(zoom: float) -> void:
	var view := _view().grow(body_length)
	var is_from_above := scene_sim.id == SceneSim.SceneId.SURFACE
	for piece in _waste():
		if piece.of != Waste.Of.DEAD_ANT or not view.has_point(piece.place):
			continue
		var place := piece.place - (Vector2.ZERO if is_from_above else Vector2(0.0, LIES_HIGH * body_length))
		draw_set_transform(place * tile_render_size, piece.bearing if is_from_above else 0.0, Vector2.ONE / zoom)
		_draw_dead(piece, is_from_above, Transform2D.IDENTITY)


func _draw_dead(piece: Waste.Piece, is_from_above: bool, there: Transform2D) -> void:
	var look := AntShape.look(is_from_above, piece.is_soldier, AntShape.Pose.REST, 0, 0.0 if piece.facing_sign > 0 else PI, 0.0 if is_from_above else PI)
	draw_mesh(_shape.mesh(look), null, there, colour.lerp(spoil_colour, DEAD_PALER))


# Ants that are stiff from the cold (Snow). They stand as they stopped, pale with frost, and outside snow lies on their
# backs, the more the longer they have been there. One that is waking up trembles.
func _draw_the_stiff(zoom: float, length_px: float) -> void:
	var view := _view().grow(body_length)
	var is_from_above := scene_sim.id == SceneSim.SceneId.SURFACE
	for ant in _stiff():
		if not view.has_point(ant.position):
			continue
		var trembles := sin(_seconds * 61.0 + ant.id) * 0.035 if ant.wakes_for > 0.0 else 0.0
		draw_set_transform(ant.position * tile_render_size, (ant.bearing if is_from_above else 0.0) + trembles, Vector2.ONE / zoom)
		_draw_stiff(ant, is_from_above, length_px, clampf(0.35 + ant.dark_for / 60.0, 0.0, 1.0) if is_from_above else 0.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# One of them around the origin, or `there`. `snowed_on` is how much snow lies on it, from 0 to 1.
func _draw_stiff(ant: Ant, is_from_above: bool, length_px: float, snowed_on: float, there := Transform2D.IDENTITY) -> void:
	var look := AntShape.look(is_from_above, ant.caste == Ant.Caste.SOLDIER, AntShape.Pose.REST, 0, 0.0 if ant.facing_sign > 0 else PI, 0.0, 0.0, _is_cutter(ant))
	draw_mesh(_shape.mesh(look), null, there, colour.lerp(frosty_colour, STIFF_PALER))
	for flake: Vector3 in SNOWED_ON if snowed_on > 0.0 else []:
		var half := Vector2(flake.z, flake.z * 0.72) * length_px * snowed_on
		draw_texture_rect(CrumbTexture.get_texture(), Rect2(Vector2(flake.x, flake.y) * length_px - half, half * 2.0), false, Color(0.95, 0.97, 1.0))


# The waves of alarm round the head of an ant that calls the player's.
func _draw_calls(drawn: DrawnAnt, length_px: float) -> void:
	var head := _shape.held_at(drawn.look)
	var way := head.angle() if drawn.pose.scene_id == SceneSim.SceneId.SURFACE else (0.0 if head.x > 0.0 else PI)
	for i in range(CALLS):
		var share := fposmod(_seconds * CALLS_PER_SECOND / CALLS + i / float(CALLS), 1.0)
		draw_arc(Vector2.ZERO, lerpf(CALL_FROM, CALL_TO, share) * length_px, way - CALL_OPEN, way + CALL_OPEN, 16,
			Color(Color(haze_colour, 1.0) if driver.world.messenger().is_about_strangers() else alarm_colour, 1.0 - share * share), CALL_WIDTH * length_px, true)


# What is on the screen, in tiles. While the view tips over this scene is squashed, and more of it is there.
func _view() -> Rect2:
	var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	return Rect2(view.position / tile_render_size, view.size / tile_render_size)


# Local space has the ant's feet at the origin, in pixels.
#
# In the nest -y is away from the ground (screen y grows downward). Turning screen-up
# onto the normal makes +x the outline's own direction, because the outline keeps the
# ground on its right (sim/surface.gd). Which way along it the ant faces, and whether it
# is rolling over, is in its silhouette.
#
# On the surface, seen from above, there is no ground to stand on: the ant is only
# turned the way it goes, which is +x.
#
# Shapes are in pixels and not scaled up by the transform, because their edges fade out
# over a pixel of their own local space: a transform scaled up to body size would blur
# every edge. The camera's zoom is such a scale too, so it is divided out here and is
# in the shapes' size instead.
#
# `bow` is how far it is tipped forward over its feet, in radians. That is only seen from the side.
func _place(drawn: DrawnAnt, zoom: float, bow := 0.0) -> void:
	var pose := drawn.pose
	if pose.scene_id == SceneSim.SceneId.SURFACE:
		_set_out_from(pose.position * tile_render_size, pose.bearing, zoom, drawn.size)
		return
	var turned := pose.normal.angle() + PI / 2.0
	# Its front feet stay where they are, and the rest of it comes up behind them.
	var feet := Vector2.from_angle(turned) * FRONT_FEET * body_length * drawn.size * signf(bow)
	_set_out_from((pose.position + feet - feet.rotated(bow)) * tile_render_size, turned + bow, zoom, drawn.size)


# From now on everything is drawn from here, turned like this, in pixels on the screen, and so much larger. Whoever draws something that is
# turned in itself needs to know that.
func _set_out_from(place: Vector2, turned: float, zoom: float, larger := 1.0) -> void:
	_placed = Transform2D(turned, Vector2.ONE * larger / zoom, 0.0, place)
	draw_set_transform_matrix(_placed)


# The earth that an ant rakes back under its body while it digs: along the ground with each
# of its front feet, and then thrown on behind it.
func _draw_raked_earth(drawn: DrawnAnt, length_px: float) -> void:
	var earth := spoil_colour.darkened(FRESH_EARTH_SHADE)
	for foot in range(2):
		var rounds := drawn.raked + foot * 0.5
		var share := fposmod(rounds, 1.0)
		for i in range(LUMPS):
			# Each lump lags a little behind the one before, and no two rounds look alike. That is
			# made up, but always the same (CLAUDE.md hard rule 3 keeps chance to the sim).
			var chance := (hash(Vector3i(floori(rounds), foot, i)) % 1000) / 1000.0
			var late := maxf(share - i * 0.05, 0.0)
			var place := Vector2(lerpf(RAKED_FROM, RAKED_TO, smoothstep(0.0, 0.5, late)), LUMP_RADIUS)
			var opacity := smoothstep(0.02, 0.12, late)
			if late > 0.5:
				var flown := (late - 0.5) * 2.0
				place.x = lerpf(RAKED_TO, THROWN_TO - chance * 0.15, flown)
				place.y += THROWN_HIGH * (0.6 + chance * 0.8) * sin(PI * flown)
				opacity = 1.0 - smoothstep(0.75, 1.0, flown)
			var radius := LUMP_RADIUS * (0.55 + chance)
			place = Vector2(place.x * drawn.side, -place.y if drawn.pose.scene_id == SceneSim.SceneId.NEST else (foot * 2 - 1) * 0.15) * length_px
			draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(place, radius * length_px), false, Color(earth, opacity))


# Points from an ant on the surface to the nearest entrance, unless that is on the
# screen. `view` is what is, in tiles.
func _draw_notch(pose: AntPose, view: Rect2, zoom: float, length_px: float) -> void:
	if driver.home.surface.is_wild:
		return  # She has no home here yet.
	var home := driver.home.surface.nearest_entrance(pose.position).place
	var out_of_sight := home.distance_to(home.clamp(view.position, view.end))
	if out_of_sight <= 0.0:
		return
	draw_set_transform(pose.position * tile_render_size, (home - pose.position).angle(), Vector2.ONE / zoom)
	draw_mesh(_notch_mesh(length_px), null, Transform2D.IDENTITY, Color(mark_colour, minf(out_of_sight / NOTCH_FADE, 1.0)))


func _notch_mesh(length_px: float) -> ArrayMesh:
	if _notch == null or _notch_length_px != length_px:
		_notch_length_px = length_px
		var from := NOTCH_FROM * length_px
		var to := NOTCH_TO * length_px
		var half_width := NOTCH_HALF_WIDTH * length_px
		var dent := from + NOTCH_DENT * length_px
		var arrowhead := PackedVector2Array([Vector2(from, -half_width), Vector2(to, 0.0), Vector2(from, half_width), Vector2(dent, 0.0)])
		var shape := Silhouette.new()
		shape.add_shape(arrowhead, Vector2(lerpf(dent, to, 0.2), 0.0))
		_notch = shape.to_mesh()
	return _notch


# Which way there is danger that the player has been told of (Messenger), as long as that is not on the screen, or zero. How long that is says how plainly to show it, from 0 to 1. `view` is what is on the screen, in tiles.
func _way_to_danger(drawn: DrawnAnt, view: Rect2) -> Vector2:
	var who := driver.kin.who_told()
	var there := who.messenger().points_to(who) if who != null else Vector2.INF
	if there == Vector2.INF:
		return Vector2.ZERO
	var out_of_sight := there.distance_to(there.clamp(view.position, view.end))
	return drawn.pose.position.direction_to(there) * minf(out_of_sight / NOTCH_FADE, 1.0)


# The arrowheads for it, to the right of the ant's middle, which is where the transform has been set.
func _draw_danger(length_px: float, plain: float) -> void:
	if _danger == null or _danger_length_px != length_px:
		_danger_length_px = length_px
		_danger = _arrowhead(length_px, 0.0)
		_danger_edge = _arrowhead(length_px, DANGER_EDGE)
	var news := driver.kin.who_told().messenger().told
	var tint := alarm_colour if news == Messenger.News.ALARM else Color(haze_colour, 1.0)
	var heads := 1 if news == Messenger.News.SCOUT else 3
	for i in range(heads):
		var beat := 0.5 + 0.5 * sin((_seconds * DANGER_BEATS - i / 4.0) * TAU)
		var off := Transform2D(0.0, Vector2((DANGER_FROM + DANGER_APART * i) * length_px, 0.0))
		draw_mesh(_danger_edge, null, off, Color(DANGER_EDGE_COLOUR, DANGER_EDGE_COLOUR.a * plain))
		draw_mesh(_danger, null, off, Color(tint.lightened(0.25 * beat), plain * lerpf(1.0 - DANGER_DIMMER, 1.0, beat)))


static func _arrowhead(length_px: float, wider: float) -> ArrayMesh:
	var back := -wider * 1.2 * length_px
	var tip := (DANGER_LONG + wider * 2.0) * length_px
	var half := (DANGER_HALF_WIDTH + wider * 1.3) * length_px
	var dent := (DANGER_DENT - wider) * length_px
	var shape := Silhouette.new()
	shape.add_shape(PackedVector2Array([Vector2(back, -half), Vector2(tip, 0.0), Vector2(back, half), Vector2(dent, 0.0)]), Vector2(lerpf(dent, tip, 0.2), 0.0))
	return shape.to_mesh()


# For a while a notch points to what keeps the colony from resting until spring (MoonButton).
func show_the_matter(is_shown: bool) -> void:
	_matter_for = SHOWS_THE_MATTER_FOR if is_shown else 0.0


func _draw_notch_to_matter(drawn: DrawnAnt, zoom: float, length_px: float) -> void:
	# That may be in another nest of the colony (Kin).
	var where := driver.kin.matters_in if driver.kin.matters_in != null else driver.home
	var rest := where.rest()
	var to := rest.place
	if rest.scene_id != scene_sim.id or (scene_sim is NestSim and where != driver.home):
		# One gets there through the nearest entrance.
		var ant := driver.possessed_ant()
		to = where.surface.nearest_entrance(ant.position).place if scene_sim is SurfaceSim else Vector2((scene_sim as NestSim).nearest_entrance(ant).x, 0.0)
	draw_set_transform(drawn.pose.position * tile_render_size, (to - drawn.pose.position).angle(), Vector2.ONE * 1.3 / zoom)
	draw_mesh(_notch_mesh(length_px), null, Transform2D.IDENTITY, Color(frosty_colour, minf(_matter_for, 1.0) * (0.75 + 0.25 * sin(_seconds * 7.0))))


# Outside a golden notch points to each other nest of the colony that is not on the screen, a smaller one the further away it is. A young queen who has mated has a single one: that is where the nearest place is at which she could found hers,
# unless she is over one already. Once she has begun it would only lead her back. And in a family from before v0.14 there is one toward the edge of the ground beyond which the other land lies.
#
# `view` is what is on the screen, in tiles.
func _draw_notches_to_kin(drawn: DrawnAnt, view: Rect2, zoom: float, length_px: float) -> void:
	var kin := driver.kin
	if driver.world.founding != null or driver.is_abroad():
		return
	var at := drawn.pose.position
	if drawn.is_winged and driver.possessed_ant() != null and driver.possessed_ant().mated >= 1.0:
		var room := _room_for_nest(at)
		if room != Vector2.INF and room.distance_to(at) > ROOM_IS_HERE:
			_draw_notch_to_kin(drawn, (room - at).angle(), 1.0, 1.0, zoom, length_px)
		return
	if kin.worlds.size() > 1:
		_draw_notch_to_kin(drawn, 0.0 if kin.side_from(kin.here) > 0 else PI, 1.0, 1.0, zoom, length_px)
	for one in kin.all_here() if kin.here == 0 and not kin.nests.is_empty() else [] as Array[World]:
		if one == driver.home or one.surface.is_wild or one.colony.is_dead:
			continue
		var there := one.surface.nearest_entrance(at).place
		var out_of_sight := there.distance_to(there.clamp(view.position, view.end))
		if out_of_sight > 0.0:
			_draw_notch_to_kin(drawn, (there - at).angle(), clampf(KIN_IS_NEAR / there.distance_to(at), KIN_SMALLEST, 1.0), minf(out_of_sight / NOTCH_FADE, 1.0), zoom, length_px)


func _draw_notch_to_kin(drawn: DrawnAnt, way: float, share: float, opacity: float, zoom: float, length_px: float) -> void:
	# From the air everything looks small, but that has to be seen.
	var size := drawn.size * share * lerpf(1.0, NOTCH_IN_AIR, drawn.pose.altitude / Swarming.HIGH)
	# The tip stays where it is, however small it gets.
	var out := ((1.0 - share) * NOTCH_TO + KIN_FURTHER_OUT) * length_px / zoom
	draw_set_transform(_seen_at(drawn) * tile_render_size + Vector2.from_angle(way) * out, way, Vector2.ONE * size / zoom)
	draw_mesh(_notch_mesh(length_px), null, Transform2D.IDENTITY, Color(kin_colour, kin_colour.a * opacity))


# The nearest place where a young queen could found a nest, seen from here, or Vector2.INF. That is much to work out, so it is only done again when she has got somewhere else.
func _room_for_nest(from: Vector2) -> Vector2:
	if _room_from.distance_to(from) > ROOM_AGAIN_AFTER:
		_room_from = from
		_room_at = Founding.nearest_room(from, driver.home.surface)
	return _room_at


# Where an ant is seen, in tiles: in the air that is above its place on the ground.
static func _seen_at(drawn: DrawnAnt) -> Vector2:
	return drawn.pose.position - Vector2(0.0, drawn.pose.altitude * UP_PER_TILE)


# The wings that a young queen has thrown off, and the ground that she has begun to break open (Founding).
func _draw_what_she_leaves(length_px: float, zoom: float) -> void:
	var founding := driver.world.founding
	if founding == null or scene_sim.id != SceneSim.SceneId.SURFACE or shows == Shows.UP:
		return
	if founding.broken > 0.0 and not founding.is_open:
		_set_out_from(founding.broken_at * tile_render_size, 0.0, zoom)
		var large := lerpf(0.2, Founding.HOLE_RADIUS, sqrt(founding.broken)) / body_length * length_px
		# Loose earth, and in the middle of it the hole, which gets larger and darker.
		draw_colored_polygon(_uneven(large * 1.3, 0.16, 3), Color(loose_earth_colour.darkened(0.12), 0.85))
		draw_colored_polygon(_uneven(large * 1.08, 0.14, 11), loose_earth_colour.darkened(0.3))
		draw_colored_polygon(_uneven(large * lerpf(0.3, 0.85, founding.broken), 0.1, 7), loose_earth_colour.darkened(lerpf(0.55, 0.9, founding.broken)))
		for i in range(ceili(LOOSE_LUMPS * founding.broken)):
			# What she has thrown out lies in a ring around it, more and more of it.
			var one := hash(i * 6151)
			var at := Vector2.from_angle(i * 2.4) * large * (1.0 + (one % 60) / 100.0)
			draw_texture_rect(CrumbTexture.get_texture(), CrumbTexture.rect(at, length_px * (0.035 + (one >> 9) % 60 / 1000.0)), false, loose_earth_colour.darkened(0.25 * ((one >> 4) % 10) / 10.0))
	if founding.wings_at == Vector3.INF:
		return
	_set_out_from(Vector2(founding.wings_at.x, founding.wings_at.y) * tile_render_size, founding.wings_at.z, zoom, _queens_size())
	for wing: Array in FALLEN_WINGS:
		Signs.draw_wing(self, wing[0] * length_px, Vector2.from_angle(wing[1]), wing[2] * length_px, wing[2] * 0.21 * length_px)


# A round patch in pixels around the origin, whose edge goes in and out by so much of its radius. `which` makes one unlike the other.
static func _uneven(radius: float, by: float, which: int) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in range(26):
		var way := TAU * i / 26.0
		outline.append(Vector2.from_angle(way) * radius * (1.0 + by * (0.6 * sin(way * 3.0 + which) + 0.4 * sin(way * 7.0 + which * 1.7))))
	return outline


# A young queen or a male with their wings folded over the back, or beating them. In the air the shadow stays on the ground below.
func _draw_winged(drawn: DrawnAnt, length_px: float, edge_px: float, zoom: float) -> void:
	var is_from_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE and drawn.seen == null
	var fades := 1.0 - smoothstep(0.75, 1.0, drawn.flight / Swarming.FLIGHT)
	var size := drawn.size * (1.0 + LARGER_PER_TILE * drawn.pose.altitude)
	if drawn.pose.altitude > 0.0:
		var high := drawn.pose.altitude * UP_PER_TILE
		draw_set_transform(drawn.pose.position * tile_render_size, drawn.pose.bearing, Vector2.ONE * drawn.size / zoom)
		draw_colored_polygon(AntShape.ellipse(Vector2.ZERO, Vector2(0.44, 0.17) * length_px), Color(shadow_colour, shadow_colour.a * fades))
		_set_out_from(drawn.pose.position * tile_render_size - Vector2(0.0, high * tile_render_size), drawn.pose.bearing, zoom, size)
	if drawn.seen != null:
		if drawn.is_marked:
			_shape.draw_from(self, drawn.look, drawn.seen, drawn.mark, edge_px)
		_shape.draw_from(self, drawn.look, drawn.seen, Color(drawn.tint, fades))
	else:
		if drawn.is_marked:
			_draw_ant(drawn, length_px, drawn.mark, edge_px)
		_draw_ant(drawn, length_px, Color(drawn.tint, fades))
	if drawn.is_queen:
		_draw_stripes(drawn, length_px, fades)
	var is_flying := drawn.pose.altitude > 0.0
	var beat := sin(_seconds * WINGBEATS * TAU + drawn.number) * WINGS_SWING if is_flying else 0.0
	var facing := 1.0 if is_from_above or drawn.side > 0.0 else -1.0
	var joint := WING_ROOT if drawn.is_queen else MALES_WING_ROOT
	var root := Vector2(joint.x * facing, 0.0 if is_from_above else -joint.y) * length_px
	for side: float in [1.0, -1.0]:
		var way := PI + side * ((1.15 if is_flying else WINGS_APART) + beat) if is_from_above else PI + 0.18 + side * 0.09 + beat * 0.6
		var outline := PackedVector2Array()
		for point in AntShape.ellipse(Vector2(WING.x, 0.0), WING):
			var at := point.rotated(way) * length_px
			outline.append(root + Vector2(at.x * facing, at.y))
		draw_colored_polygon(outline, Color(wing_colour, wing_colour.a * fades))
		outline.append(outline[0])
		draw_polyline(outline, Color(wing_colour.darkened(0.45), fades * 0.8), 0.02 * length_px, true)


# What it has in its jaws, a crumb or a lump of spoil: in front of the head, with an edge
# too if the ant has one.
func _draw_load(drawn: DrawnAnt, length_px: float, edge_px: float) -> void:
	var centre := _held(drawn)
	if drawn.carried == Ant.Carried.FOOD:
		FoodPictures.draw(self, drawn.kind, drawn.number, centre, CRUMB_RADIUS * length_px * drawn.load_share)
		return
	if drawn.carried == Ant.Carried.STICK or drawn.carried == Ant.Carried.LEAF:
		_draw_litter(drawn, centre, length_px)
		return
	if drawn.carried == Ant.Carried.WASTE:
		_draw_waste(drawn, centre, length_px)
		return
	if drawn.carried == Ant.Carried.SNIPPET:
		_raise_sail(drawn)
		return
	if drawn.carried == Ant.Carried.FUNGUS:
		GardenPictures.draw(self, GardenPictures.Cell.PIECE, centre, Vector2.ONE * CRUMB_RADIUS * FUNGUS_LARGER * length_px * drawn.load_share)
		return
	if drawn.carried == Ant.Carried.RESIN:
		ResinShape.draw(self, centre, RESIN_RADIUS / body_length * length_px, Vector2.RIGHT * (signf(centre.x) if centre.x != 0.0 else 1.0))
		return
	if drawn.carried == Ant.Carried.NEEDLES:
		# A few of them, held across by their middle.
		var is_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE and drawn.seen == null
		ThatchPictures.draw(self, Roof.Of.NEEDLES, drawn.number, centre + Vector2(0.06 * (signf(centre.x) if centre.x != 0.0 else 1.0) * length_px, 0.0), NEEDLES_HALF / body_length * length_px, PI / 2.0 if is_above else 0.12)
		return
	if drawn.carried == Ant.Carried.PEBBLE:
		PebblePictures.draw(self, drawn.number, centre, PEBBLE_RADIUS / body_length * length_px)
		return
	if drawn.carried == Ant.Carried.APHID or drawn.carried == Ant.Carried.APHID_EGGS or (drawn.carried == Ant.Carried.MEAT and drawn.is_aphid):
		_draw_aphid(drawn, centre, length_px)
		return
	if drawn.carried == Ant.Carried.MEAT and drawn.is_sprout:
		var sprout := Waste.Piece.new(Waste.Of.SPROUT, Vector2.ZERO, drawn.kind)
		WasteRenderer.draw_piece(self, sprout, centre, 0.0, CRUMB_RADIUS * length_px, 0.0, false, _placed)
		draw_set_transform_matrix(_placed)
		return
	if drawn.carried == Ant.Carried.ANT:
		if drawn.burden != null:
			# Held by its middle, across the way that it goes.
			var is_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE
			var ahead := signf(centre.x) if centre.x != 0.0 else 1.0
			_draw_stiff(drawn.burden, is_above, length_px, 0.0, Transform2D(PI / 2.0 if is_above else -0.45 * ahead, Vector2.ONE * 0.92, 0.0,
				centre + Vector2(0.14 * ahead, 0.0 if is_above else 0.1) * length_px))
		return
	var half := Vector2.ONE * CRUMB_RADIUS * length_px * drawn.load_share * drawn.load_size
	var load_colour := spoil_colour.lerp(clay_colour, drawn.clay_share) if drawn.carried == Ant.Carried.SPOIL else spoil_colour
	var picture: Texture2D = CrumbTexture.get_texture()
	if drawn.carried == Ant.Carried.MEAT:
		half *= MEAT_LARGER
		load_colour = meat_colour
		picture = MorselTexture.get_texture()
	if drawn.carried == Ant.Carried.LARVA:
		_draw_brood(drawn, centre, length_px, edge_px)
		return
	if drawn.is_marked:
		var edge := Vector2.ONE * edge_px
		draw_texture_rect(CrumbTexture.get_texture(), Rect2(centre - half - edge, (half + edge) * 2.0), false, Color(mark_colour, drawn.mark.a))
	draw_texture_rect(picture, Rect2(centre - half, half * 2.0), false, load_colour)


# An egg, a larva or a pupa, held by its middle, and across the way that the ant goes as seen from above.
func _draw_brood(drawn: DrawnAnt, centre: Vector2, length_px: float, edge_px: float) -> void:
	var look := drawn.brood
	if look == null:
		return
	var is_from_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE
	var half := look.half / body_length * length_px * drawn.load_share
	var ahead := Vector2.DOWN if is_from_above else Vector2(-1.0 if centre.x < 0.0 else 1.0, 0.0)
	var down := Vector2.LEFT if is_from_above else Vector2.DOWN
	if drawn.is_marked:
		_brood.draw_edge(self, look, centre, ahead * half, down * half, CARRIED_BENT, edge_px, Color(mark_colour, drawn.mark.a))
	_brood.add(look, centre, ahead * half, down * half, CARRIED_BENT, 0.0, false)
	_brood.put(self)


# An aphid, held by its back, so that it looks the way that the ant goes. Or a few of their eggs.
func _draw_aphid(drawn: DrawnAnt, centre: Vector2, length_px: float) -> void:
	var is_eggs := drawn.carried == Ant.Carried.APHID_EGGS
	var half := (AphidPictures.EGGS if is_eggs else AphidPictures.APHID) / body_length * length_px * drawn.load_share
	var ahead := Vector2(signf(centre.x), 0.0) if centre.x != 0.0 else Vector2.RIGHT
	var is_from_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE and drawn.seen == null
	var cell := AphidPictures.Cell.EGGS if is_eggs else (AphidPictures.Cell.ABOVE if is_from_above else AphidPictures.Cell.SIDE)
	AphidPictures.draw(self, AphidPictures.in_colour(cell, drawn.is_dark), centre + ahead * half * 0.5, half, ahead, ahead.x < 0.0, AphidPictures.DEAD if drawn.carried == Ant.Carried.MEAT else Color.WHITE)


# A piece of a leaf, held up over it as leaf-cutting ants do.
func _raise_sail(drawn: DrawnAnt) -> void:
	if drawn.snippet == null:
		return
	var shape := SnippetShape.of(drawn.snippet)
	# It leans to the right, or, while one looks on from the side, away from there, so that one sees the leaf and not its edge.
	var leans := SAIL_UP
	if drawn.seen != null:
		leans.z *= clampf(-drawn.seen.nearer.z * 4.0, -1.0, 1.0)
	var up := leans.normalized()
	var jaws := _shape.held_in_space(drawn.look) / _shape.size_of(drawn.look)
	var middle := Vector3(-shape.half.x * SAIL_BACK, 0.0, 0.0) + up * shape.half.y * SAIL_HIGH
	var back := Vector3.LEFT
	var round_side := drawn.snippet.moon.y
	if not drawn.snippet.is_half_moon:
		middle = Vector3(-shape.half.x * 0.94, shape.half.x * TRAILS_UP, 0.0)
		back = Vector3(-1.0, TRAILS_UP, 0.0)
		round_side = 1.0
	for i in range(shape.corners.size()):
		var corner := shape.corners[i]
		_sail_corners.append(_placed * _spot(drawn, jaws + (middle + back * corner.x + up * corner.y * round_side) / body_length))
		_sail_colours.append(shape.colours[i])
	_sail_places.append_array(shape.places)


# Where a point of an ant is seen, in pixels from where it stands: ahead, height, and to the side, in body lengths.
func _spot(drawn: DrawnAnt, point: Vector3) -> Vector2:
	if drawn.seen != null:
		return drawn.seen.at(point)
	return drawn.footing.seen(point * _shape.size_of(drawn.look)) if drawn.footing != null else _shape.place_of(point, drawn.look)


# Something that it carries out to the waste heap.
func _draw_waste(drawn: DrawnAnt, centre: Vector2, length_px: float) -> void:
	if drawn.piece == null:
		return
	var is_above := drawn.pose.scene_id == SceneSim.SceneId.SURFACE
	if drawn.piece.of == Waste.Of.DEAD_ANT:
		var ahead := signf(centre.x) if centre.x != 0.0 else 1.0
		_draw_dead(drawn.piece, is_above, Transform2D(PI / 2.0 if is_above else -0.45 * ahead, Vector2.ONE * 0.92, 0.0, centre + Vector2(0.14 * ahead, 0.0 if is_above else 0.1) * length_px))
		return
	WasteRenderer.draw_piece(self, drawn.piece, centre, 0.0, CRUMB_RADIUS * length_px, 0.0, false, _placed)
	draw_set_transform_matrix(_placed)


# A stick across its jaws, or a leaf that it pulls along by its stalk (Litter). That is only seen outside, from above.
func _draw_litter(drawn: DrawnAnt, centre: Vector2, length_px: float) -> void:
	if drawn.carried == Ant.Carried.STICK:
		var length := drawn.stick_length / body_length * length_px
		var points := PackedVector2Array()
		for point: Vector2 in [Vector2(0.02, -0.5), Vector2(-0.03, -0.1), Vector2(0.03, 0.2), Vector2(0.0, 0.5)]:
			points.append(centre + point * length)
		var thickness := LitterRenderer.THICKNESS / body_length * length_px
		draw_polyline(points, stick_colour.darkened(0.45), thickness * 1.25, true)
		draw_polyline(points, stick_colour, thickness * 0.85, true)
		return
	var outline := PackedVector2Array()
	for i in range(LEAF_POINTS):
		var round_it := TAU * i / LEAF_POINTS
		outline.append(centre + Vector2(0.32 + 0.34 * cos(round_it), 0.17 * sin(round_it) * (1.0 - 0.25 * cos(round_it))) * length_px)
	draw_colored_polygon(outline, leaf_colour)
	outline.append(outline[0])
	draw_polyline(outline, leaf_colour.darkened(0.35), 0.02 * length_px, true)
	draw_line(centre, centre + Vector2(0.64, 0.0) * length_px, leaf_colour.darkened(0.3), 0.016 * length_px, true)


# What it has drunk shines through its hind part, between the dark plates on that: in real ants these
# come apart as it fills, and one sees through the skin in between.
func _draw_crop(drawn: DrawnAnt, length_px: float, edge_px: float) -> void:
	var there := _shape.hind_part(drawn.look) if drawn.seen == null else _shape.hind_part_from(drawn.look, drawn.seen)
	if drawn.footing != null and drawn.seen == null:
		there = drawn.footing.of_body(length_px) * there
	# Fat goes on a scale of its own, and whatever is in the crop is seen through it.
	var fat := roundi(smoothstep(SHOWS_FROM, 1.0, drawn.fat) * (CROP_STEPS - 1)) if drawn.fat > SHOWS_FROM else -1
	var large := Vector2.ONE + GETS_FAT * maxf(fat, 0.0) / (CROP_STEPS - 1)
	if fat >= 0 and drawn.is_marked:
		# The edge of the player's ant has to go round all of it.
		var half := Vector2(there.x.length(), there.y.length())
		draw_mesh(_crop_mesh(CROP_STEPS, true), null, there * Transform2D(0.0, (half * large + Vector2.ONE * edge_px) / half, 0.0, Vector2.ZERO), drawn.mark)
	if fat >= 0:
		draw_mesh(_crop_mesh(fat, true), null, there * Transform2D(0.0, large, 0.0, Vector2.ZERO))
	if drawn.full <= SHOWS_FROM:
		return
	var step := roundi(smoothstep(SHOWS_FROM, 1.0, drawn.full) * (CROP_STEPS - 1))
	draw_mesh(_crop_mesh(step), null, there * Transform2D(0.0, large.max(Vector2.ONE * (1.0 + SWELLS * step / (CROP_STEPS - 1))), 0.0, Vector2.ZERO))


# How that looks when it is so far full, as part of a circle with a radius of 1. It is one mesh and not
# several pieces, because in a colony that has drunk there are dozens of them, and a phone minds that.
#
# One step beyond the last there is only the shape, in white.
func _crop_mesh(step: int, is_fat := false) -> ArrayMesh:
	var meshes := _fat_meshes if is_fat else _crop_meshes
	if meshes.has(step):
		return meshes[step]
	var share := step / float(CROP_STEPS - 1)
	var light := fat_colour if is_fat else crop_colour
	var points := PackedVector2Array([Vector2.ZERO])
	# The plates of one that has got round are as dark as before, and lie apart now.
	var skin := Color(light.darkened(0.88), 0.97) if is_fat else Color(light.darkened(0.45), 0.35 + 0.5 * share)
	if step == CROP_STEPS:
		skin = Color.WHITE
	var colours := PackedColorArray([skin])
	var corners := PackedInt32Array()
	var rim := AntShape.ellipse(Vector2.ZERO, Vector2.ONE * 0.96)
	for i in range(rim.size()):
		points.append(rim[i])
		colours.append(skin)
		corners.append_array([0, i + 1, (i + 1) % rim.size() + 1])
	for i in range(PLATES if step < CROP_STEPS else 0):
		var at := (i + 0.5) / PLATES * 2.0 - 1.0
		var half := sqrt(1.0 - at * at) * 0.8
		var wide := (0.4 + 0.45 * share) / PLATES * 0.7
		var first := points.size()
		for corner: Vector2 in [Vector2(at - wide, -half * 0.96), Vector2(at + wide, -half * 0.9), Vector2(at + wide * 1.5, 0.0), Vector2(at + wide, half * 0.9),
				Vector2(at - wide, half * 0.96), Vector2(at - wide * 0.6, 0.0)]:
			points.append(corner)
			colours.append(Color(light, lerpf(0.25, 0.95 if is_fat else 0.75, share)))
		for corner: int in [0, 1, 2, 0, 2, 5, 5, 2, 3, 5, 3, 4]:
			corners.append(first + corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	meshes[step] = mesh
	return mesh


# The crumb that an ant eats. It has just come into its jaws, and gets smaller with every bite.
func _draw_meal(drawn: DrawnAnt, length_px: float) -> void:
	var gone := 1.0 - drawn.meal
	var in_jaws := smoothstep(TAKES_IN.x, TAKES_IN.y, gone * driver.world.eating().meal_time)
	var left := 1.0 - floorf(gone * BITES) / BITES
	var radius := CRUMB_RADIUS * length_px * sqrt(left) * in_jaws
	if drawn.kind == Ant.FUNGUS_MEAL:
		GardenPictures.draw(self, GardenPictures.Cell.PIECE, _held(drawn), Vector2.ONE * radius * FUNGUS_LARGER)
	elif drawn.kind == Ant.MEAT_MEAL:
		draw_texture_rect(MorselTexture.get_texture(), MorselTexture.rect(_held(drawn), radius * MEAT_LARGER), false, meat_colour)
	else:
		FoodPictures.draw(self, drawn.kind, drawn.number, _held(drawn), radius)
