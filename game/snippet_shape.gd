# game/snippet_shape.gd
# What a piece of a plant looks like that has been cut off (Cutting.Snippet, DESIGN.md §10.11, §11.3): a leaf or a part of it, a blossom or a
# half-moon, cut out of the same picture that it had on the plant.
#
# Everything is measured in tiles from its middle, with the tip of the leaf along x.
class_name SnippetShape
extends RefCounted

# How much smaller it is when it has wilted, as a share, and in how many steps it does.
const SHRINKS := 0.16
const WILTS_IN_STEPS := 10
# The middle of a half-moon is so far from its straight side, as a share of its size.
const MIDDLE_OF_MOON := 0.42
# So many of them are kept at a time.
const MOST_KEPT := 160

# Three corners for each triangle, and for each corner its place in PlantPictures.PICTURE and its colour.
var corners := PackedVector2Array()
var places := PackedVector2Array()
var colours := PackedColorArray()
# How far it reaches from its middle, along x and across.
var half := Vector2.ZERO

static var _kept: Dictionary[int, SnippetShape] = {}


# `wilted` goes from 0 to 1.
static func of(snippet: Cutting.Snippet, wilted := 0.0) -> SnippetShape:
	var step := roundi(clampf(wilted, 0.0, 1.0) * WILTS_IN_STEPS)
	var key := snippet.get_instance_id() * 16 + step
	if not _kept.has(key):
		if _kept.size() >= MOST_KEPT:
			_kept.clear()
		_kept[key] = _make(snippet, step / float(WILTS_IN_STEPS))
	return _kept[key]


static func _make(snippet: Cutting.Snippet, wilted: float) -> SnippetShape:
	var made := SnippetShape.new()
	var piece := PlantShape.of_snippet(snippet, wilted)
	var aspect := piece.half.y / maxf(piece.half.x, 0.001)
	var species := snippet.species
	var edge := func(along: float) -> float: return Limbs.edge_of_leaf(species, along)
	var middle := Vector2((snippet.from + snippet.to) / 2.0, 0.5)
	var where := PackedVector2Array()
	var rim := PackedVector2Array()
	if snippet.is_half_moon:
		var its: float = edge.call(snippet.moon.x)
		where = CutShapes.half_moon(snippet.moon, aspect, its)
		rim = CutShapes.along_arc(snippet.moon, aspect, its, 1.0 - CutShapes.RIM, 1.0)
		middle = CutShapes.middle_of(snippet.moon, aspect, its) + Vector2(0.0, snippet.moon.y * snippet.moon.z * MIDDLE_OF_MOON / aspect)
	else:
		where = CutShapes.left_of(snippet.from, snippet.to, snippet.moons, aspect, edge)
		if snippet.from > 0.0:
			rim = CutShapes.across(snippet.from + 0.03, 0.03)
	var smaller := piece.half * 2.0 * (1.0 - SHRINKS * wilted)
	var region := PlantPictures.region(piece.part, piece.number)
	var whole := PlantPictures.PICTURE.get_size()
	var tint := piece.tint
	if PlantPictures.LEAVES_ARE_PAINTED and piece.part not in PlantPictures.BLOSSOMS:
		tint = tint / PlantShape.GREEN[species]
	var fresh := tint.lerp(PlantRenderer.FRESH_EDGE, 0.7 * (1.0 - wilted))
	for part: Array in [[where, tint], [rim, fresh]]:
		for there: Vector2 in part[0]:
			var corner := (there - middle) * smaller
			made.corners.append(corner)
			made.places.append((region.position + region.size * there) / whole)
			made.colours.append(Color(part[1], 0.0))
			made.half = made.half.max(corner.abs())
	return made
