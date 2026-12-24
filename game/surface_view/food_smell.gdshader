// game/surface_view/food_smell.gdshader
// Shows how far the food of one source can be smelled (DESIGN.md §5.5, §6.3): strands
// that rise from it, drift outward and are gone where ants cannot smell it any more. They
// all lead to the food, so they show where it is before it can be seen.
//
// UV runs from -1 to 1 across the square that is drawn, with the food in its middle. So
// its length is 1 where the smell ends.
shader_type canvas_item;

uniform vec4 smell_colour : source_color;
uniform float opacity = 0.5;
// How far the smell reaches, in pixels at 1x zoom.
uniform float reach_px = 100.0;

// How close together the strands are: a full turn round the food is this large in the
// noise that they are made of, times TAU. A little more of it further out, so that some
// strands fork.
const float STRANDS = 4.2;
const float FORKING = 1.1;
// How thin they are next to the food, and as far out as they go. They run apart like the
// spokes of a wheel, and would get wider and wider if they were not drawn thinner.
const float THIN = 4.0;
const float THIN_FAR_OUT = 15.0;
// Where the noise hardly changes, a strand spreads out into a patch. If it changes by less
// than this across the whole reach, the strand is drawn that much fainter.
const float PATCHY_BELOW = 3.5;
// How much they change on their way out, and how fast they drift there.
const float CHANGE = 1.5;
const float DRIFT_SPEED = 0.2;
// How far they are bent to either side on their way, in radians, and how often.
const float BEND = 1.6;
const float BEND_CHANGE = 2.6;
// They fade over this last part of their way.
const float FADING = 0.35;
// The food itself is not behind a haze: strands begin a little away from its middle.
const float CLEAR_MIDDLE = 0.16;

// Where the food is, on the scale of the noise. So every source has strands of its own.
varying flat vec2 middle;

void vertex() {
	middle = (VERTEX - UV * reach_px) * 0.137;
}

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(0.0, 1.0);
	float near = mix(mix(hash(i), hash(i + e.yxx), u.x), mix(hash(i + e.xyx), hash(i + e.yyx), u.x), u.y);
	float far = mix(mix(hash(i + e.xxy), hash(i + e.yxy), u.x), mix(hash(i + e.xyy), hash(i + e.yyy), u.x), u.y);
	return mix(near, far, u.z);
}

void fragment() {
	float distance_out = length(UV);
	if (distance_out >= 1.0) {
		discard;
	}
	vec2 way_out = UV / max(distance_out, 0.001);
	float drift = TIME * DRIFT_SPEED;
	// Bent to and fro on the way out.
	float bend = (value_noise(vec3(middle + way_out * 1.3, distance_out * BEND_CHANGE - drift)) - 0.5) * BEND * distance_out;
	way_out = mat2(vec2(cos(bend), sin(bend)), vec2(-sin(bend), cos(bend))) * way_out;
	// As in game/scent.gdshader: strands are where noise is one half.
	float noise = value_noise(vec3(middle - way_out * (STRANDS + FORKING * distance_out), distance_out * CHANGE - drift));
	float strand = pow(1.0 - abs(2.0 * noise - 1.0), mix(THIN, THIN_FAR_OUT, distance_out));
	float change = length(vec2(dFdx(noise), dFdy(noise))) / max(length(dFdx(UV)), 0.000001);
	strand *= smoothstep(0.0, PATCHY_BELOW, change);
	// Between the strands there is a little of it too.
	float shown = (0.1 + 0.9 * strand) * smoothstep(0.0, FADING, 1.0 - distance_out)
			* smoothstep(CLEAR_MIDDLE * 0.5, CLEAR_MIDDLE, distance_out);
	COLOR = vec4(smell_colour.rgb, shown * opacity);
}
