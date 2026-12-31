# game/nest_view/nest_layer.gd
# Everything that shows the nest of one colony, so that NestView can have two of them: that of the player's own colony, and that of the rivals (Rivals), into which the ant may go.
class_name NestLayer
extends RefCounted

# Whose nest it is, and the node that all of it hangs on.
var world: World
var node: Node2D
var terrain_renderer: TerrainRenderer
var pebbles_on_cut: PebbleRenderer
var roofs_on_cut: RoofRenderer
var colony_renderer: ColonyRenderer
var garden_renderer: GardenRenderer
var queen_renderer: QueenRenderer
var brood_renderer: BroodRenderer
var worm_renderer: WormRenderer
var ant_renderer: AntRenderer
var scent: ScentOverlay
var alarm: ScentOverlay
var worm_scent: ScentOverlay
