// game/surface_view/night.gdshader
// The dark over the surface at night (DESIGN.md §10.4): deep blue, and thinner around the player's
// ant, which feels and smells its way there.
shader_type canvas_item;

uniform vec4 night_colour : source_color;
uniform float opacity;
// Where the ant is, in tiles, and from how far to how far away it gets dark there. A radius below 0
// means that nobody is there to see anything.
uniform vec2 seen_from;
uniform vec2 radii;
// How flat the ground is seen while the view leans over (Leaning), as a share: what it is dark around stays round in the picture.
uniform float flatness = 1.0;
varying vec2 place;

void vertex() {
	place = UV;  // The quad says for each corner where that is in tiles.
}

void fragment() {
	float away = length((place - seen_from) * vec2(1.0, flatness));
	float dark = radii.y < 0.0 ? 1.0 : smoothstep(radii.x, radii.y, away);
	COLOR = vec4(night_colour.rgb, opacity * dark);
}
