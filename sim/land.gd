# sim/land.gd
# The ground outside that belongs to nobody (DESIGN.md §15.10): earth, stones and twigs, plants and trees, the food that lies about, insects, aphids, puddles and the
# wind. A rival colony lives on the same land, so there are two Worlds then with one Land between them. Each has a nest of its own, ants, entrances and trails.
#
# SurfaceSim asks here for all of that, and whoever asks a surface does not have to know. So a colony that lives alone has a Land as well, and shares it with nobody.
class_name Land
extends RefCounted

var size := Vector2.ZERO
# Every hole that there is in it, whoever's it is. No earth stays there.
var holes: Array[Entrance] = []
var obstacles: Array[Obstacle] = []
# For each tile, indexed y * width + x, which of the obstacles is near it, or -1.
var obstacle_near := PackedInt32Array()
var obstacle_changes := 0
# Goes up whenever a roof over any hole has changed.
var roof_changes := 0
var twigs := {}
var earth: EarthField
var sources: Array[SurfaceSim.FoodSource] = []
var regrowth := 0.0
var drops: Array[SurfaceSim.FoodSource] = []
var insects: Array[Insect] = []
var snippets: Array[Cutting.Snippet] = []
var snippet_changes := 0
var has_kinds := false
var wind := 0.0
var wind_goal := 0.0
var wind_left := 0.0
var puddles: Array[Vector3] = []
var puddles_for := -1
var puddle_level := 0.0
var puddle_pace := 1.0
var pace := 1.0
var is_winter := false
var pulls := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
var fewer := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
var wounds: Array[Resin.Wound] = []
var wounds_opened := 0
var herds: Array[Aphids.Herd] = []
var hunters: Array[Aphids.Hunter] = []
var strays: Array[Aphids.Stray] = []
var trunks: Array[Trunk] = []
var crown := 0.0
var falls_near := 0.0
var shade := 0.0
var leaves_far := 1.0
var litter: Litter
var plants: Plants
