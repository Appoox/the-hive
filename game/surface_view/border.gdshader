// game/surface_view/border.gdshader
// Shows whose ground it is outside (DESIGN.md §9.2) while the player asks for scent: a veil over that of the others, and a line where the two meet.
//
// It arrives as a texture with one texel for each square of the sim's Border: -1 is all theirs, 1 all yours.
shader_type canvas_item;

uniform sampler2D ground : filter_nearest, repeat_disable;
uniform vec2 squares = vec2(1.0);
uniform vec2 map_size_px = vec2(1.0);
uniform vec4 veil_colour : source_color;
uniform vec4 line_colour : source_color;
// How wide the line is, in pixels at 1x zoom, and how much of that is the soft edge.
uniform float line_width_px = 5.0;
const float SOFT = 0.25;
// Where it is only a little theirs the veil is thinner. From this much on it is as thick as it gets.
const float FULL_FROM = 0.3;
// The line winds a little: so far from one bend to the next, in pixels at 1x zoom, and by so much ground.
const float WINDS_PX = 130.0;
const float WINDS_BY = 0.07;
// It is thicker here and thinner there: so far from one to the next, in pixels at 1x zoom.
const float UNEVEN_PX = 21.0;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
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
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// What each of four squares in a row counts for (a cubic B-spline).
vec4 weights(float f) {
	float g = 1.0 - f;
	return vec4(g * g * g, 3.0 * f * f * f - 6.0 * f * f + 4.0, 3.0 * g * g * g - 6.0 * g * g + 4.0, f * f * f) / 6.0;
}

// Squares are many tiles wide. Weighing sixteen of them makes the line round. The weights are worked out here, because what a graphics chip does between two texels goes in steps, and those would show as lines.
float ground_at(vec2 place) {
	vec2 corner = floor(place - 0.5);
	vec2 part = place - 0.5 - corner;
	vec4 across = weights(part.x);
	vec4 down = weights(part.y);
	float value = 0.0;
	for (int y = 0; y < 4; y++) {
		for (int x = 0; x < 4; x++) {
			ivec2 square = ivec2(clamp(corner + vec2(float(x - 1), float(y - 1)), vec2(0.0), squares - 1.0));
			value += texelFetch(ground, square, 0).r * across[x] * down[y];
		}
	}
	return value;
}

void fragment() {
	float ours = ground_at(local_px / map_size_px * squares);
	// Nobody draws it with a ruler.
	ours += (value_noise(local_px / WINDS_PX) - 0.5) * WINDS_BY;
	// How far it is to the line, in pixels at 1x zoom.
	float per_px = length(vec2(dFdx(ours), dFdy(ours))) / max(length(vec2(dFdx(local_px.x), dFdy(local_px.x))), 1e-5);
	float off = abs(ours) / max(per_px, 1e-5);
	// It is a smell, and here and there it is stronger.
	float wide = line_width_px * (0.55 + 0.9 * value_noise(local_px / UNEVEN_PX));
	float line = (1.0 - smoothstep(wide * SOFT, wide, off)) * (0.45 + 0.55 * value_noise(local_px / (UNEVEN_PX * 0.6) + 7.3));
	float veil = smoothstep(0.0, FULL_FROM, -ours);
	float shown = mix(veil * veil_colour.a, line_colour.a, line);
	if (shown < 0.004) {
		discard;
	}
	COLOR = vec4(mix(veil_colour.rgb, line_colour.rgb, line), shown);
}
