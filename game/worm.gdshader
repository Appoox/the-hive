// game/worm.gdshader
// The skin of the worm (DESIGN.md §9, §11.3): smooth, shiny scales on a round body, as a real
// blind snake has them. WormRenderer gives it the body as a band of triangles.
//
// UV.x runs along the body in tiles, from the snout, and UV.y across it from -1 to 1. COLOR.rg
// is the direction in which UV.y grows on the screen, from 0 to 1 instead of from -1 to 1, and
// COLOR.b how thick the body is there, from its middle to its side, in tiles. COLOR.a is how much light falls on
// it there: outside there is less and less where it goes down a hole. In the nest it is how much one sees of it.
shader_type canvas_item;

uniform vec4 back_colour : source_color;
uniform vec4 belly_colour : source_color;
uniform vec4 edge_colour : source_color;
// Outside it is seen from above, and in the nest from the side.
uniform bool is_from_above = false;
// How far it has withered, from 0 to 1, once it is dead.
uniform float withered = 0.0;

// How long a scale is, in tiles, and how many rows of them there are on the half that shows.
const float SCALE_LENGTH = 0.13;
const float ROWS = 7.0;
const float SEAM = 0.3;
// The light comes from the top left.
const vec3 LIGHT_FROM = vec3(-0.42, -0.62, 0.66);
const float SHINE = 0.55;
const float EDGE_WIDTH = 0.045;

void fragment() {
	float across = UV.y;
	vec2 side = normalize(COLOR.rg * 2.0 - 1.0 + vec2(1e-4, 0.0));
	float facing_us = sqrt(max(1.0 - across * across, 0.0));

	// The seams between the scales are two sets of lines that cross. Toward the sides they lie
	// closer together, because the body is round.
	float along = UV.x / SCALE_LENGTH;
	float row = asin(clamp(across, -1.0, 1.0)) / PI * ROWS;
	float first = abs(fract(along * 0.5 + row) - 0.5) * 2.0;
	float second = abs(fract(along * 0.5 - row) - 0.5) * 2.0;
	float fine = 1.0 - smoothstep(0.2, 0.7, fwidth(along));  // Too small to be seen.
	float seam = smoothstep(0.7, 1.0, max(first, second)) * fine;
	// Every scale is a little lighter toward its hinder end.
	float tilt = (fract(along * 0.5 + row) + fract(along * 0.5 - row) - 1.0) * fine;

	// Its belly is paler: on the side of the ground, or from above, along both sides.
	float to_ground = is_from_above ? abs(across) * 1.1 - 0.25 : across * side.y;
	vec3 skin = mix(back_colour.rgb, belly_colour.rgb, smoothstep(0.05, 0.85, to_ground));
	skin *= 1.0 - SEAM * seam + 0.07 * tilt;

	vec3 facing = vec3(side * across, facing_us);
	vec3 light = normalize(LIGHT_FROM);
	float lit = max(dot(facing, light), 0.0);
	skin *= 0.52 + 0.62 * lit;
	float shine = pow(max(dot(facing, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 34.0);
	skin += SHINE * shine * (1.0 - seam) * (0.75 + 0.5 * tilt);

	skin = mix(skin, vec3(0.47, 0.44, 0.41) * (0.5 + 0.6 * lit), withered);
	float edge = EDGE_WIDTH / max(COLOR.b, 0.02);
	skin = mix(skin, edge_colour.rgb, smoothstep(1.0 - edge * 1.6, 1.0 - edge * 0.6, abs(across)));
	float faded = 1.0 - smoothstep(1.0 - fwidth(across) * 1.3, 1.0, abs(across));
	if (is_from_above) {
		skin *= mix(0.05, 1.0, smoothstep(0.05, 1.0, COLOR.a));
		COLOR = vec4(skin, faded * smoothstep(0.0, 0.18, COLOR.a));
	} else {
		COLOR = vec4(skin, faded * COLOR.a);
	}
}
