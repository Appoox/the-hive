// game/surface_view/food_smell.gdshader
// Shows how far the food of one source can be smelled (DESIGN.md §5.5, §6.3): strands that
// the wind carries off it, wider and thinner the further they get, until ants cannot smell
// it any more. They all come from the food, so whoever goes against the wind along them gets
// there. Close to the food it smells a little all round: that is a haze.
//
// UV.x runs along the wind in tiles, with the food at 0, and UV.y across it.
shader_type canvas_item;

uniform vec4 smell_colour : source_color;
// Of something sweet, and of meat (DESIGN.md §8.8), so that one can tell from afar what is there.
uniform vec4 sweet_colour : source_color;
uniform vec4 meat_colour : source_color;
uniform float opacity = 0.5;
// How far the smell reaches with the wind and all round, how wide it is at the food, to
// either side, and by how much more after every tile, all in tiles: as SurfaceSim has it.
uniform float reach = 12.0;
uniform float near = 1.2;
uniform float half_width = 0.8;
uniform float widening = 0.22;

// How many strands there are side by side, how long they are before they change, and how
// fast they drift, in tiles a second.
const float STRANDS = 5.0;
const float STRAND_LENGTH = 3.4;
const float DRIFT_SPEED = 1.7;
// How far they are bent to the side, as a share of the smell's width, and how often.
const float BEND = 0.5;
const float BEND_LENGTH = 2.8;
const float THIN = 5.0;
// How thick the haze is close to the food. The food itself is not behind it.
const float HAZE = 0.42;
const float CLEAR_MIDDLE = 0.55;

// So every source has strands of its own.
varying flat vec2 own;
varying flat vec3 tint;

void vertex() {
	own = COLOR.rg * 57.0;
	tint = COLOR.b < 0.25 ? smell_colour.rgb : (COLOR.b < 0.75 ? sweet_colour.rgb : meat_colour.rgb);
}

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float along = UV.x;
	float wide = half_width + max(along, 0.0) * widening;
	float across = UV.y / wide;
	// As strong as ants smell it (SurfaceSim.smell_of): what the wind carries, and what there is
	// all round.
	float carried = along > 0.0 ? max(1.0 - along / reach, 0.0) * max(1.0 - across * across, 0.0) : 0.0;
	float distance_out = length(UV);
	float all_round = max(1.0 - distance_out / near, 0.0);
	if (max(carried, all_round) <= 0.0) {
		discard;
	}
	float drift = along - TIME * DRIFT_SPEED;
	float bend = (value_noise(vec2(drift / BEND_LENGTH, own.x)) - 0.5) * BEND;
	// As in game/scent.gdshader: strands are where noise is one half.
	float noise = value_noise(vec2((across + bend) * STRANDS + own.y, drift / STRAND_LENGTH + own.x * 3.0));
	float strand = pow(1.0 - abs(2.0 * noise - 1.0), THIN);
	float shown = (0.12 + 0.88 * strand) * smoothstep(0.0, 0.45, carried);
	// The haze is uneven too, and drifts, so that it is not a disc.
	float uneven = 0.65 + 0.7 * value_noise(UV * 1.6 + vec2(-TIME * DRIFT_SPEED * 0.5, own.y));
	shown = max(shown, HAZE * uneven * smoothstep(0.0, 0.9, all_round));
	shown *= smoothstep(CLEAR_MIDDLE * 0.5, CLEAR_MIDDLE, distance_out);
	COLOR = vec4(tint, shown * opacity);
}
