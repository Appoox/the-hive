# sim/lying.gd
# What lies about in a scene and is anybody's: crumbs and pieces of meat that somebody has let go of, the dead, small stones and drops of resin. The nest has one of
# these, and so has the surface. Two colonies that live on the same land share that of the surface, as they share the Land.
#
# SceneSim asks here for all of it, so whoever asks a scene does not have to know.
class_name Lying
extends RefCounted

var crumbs := PackedVector2Array()
var kinds := PackedByteArray()
var ages := PackedFloat32Array()
var yours := PackedByteArray()
var meat := PackedVector2Array()
var remains: Array[Remains] = []
var pebbles: Array[Vector2] = []
var pebble_changes := 0
var lumps: Array[Vector2] = []
