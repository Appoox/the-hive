// game/surface_view/trunk.gdshader
// Draws the foot of a tree (Trunk, DESIGN.md §10.9, §11.3): the wall of its bark, its roots, the shadows of both, the shade under its
// leaves, and the needles that lie under a pine. TrunkRenderer makes the shapes, and the bark comes from pictures that tools/draw_art.gd
// has drawn.
//
// COLOR.r says what it is, in fifths: 0 the wall, 1 a root, 2 a shadow, 3 the shade, 4 needles. What the rest means is said there.
shader_type canvas_item;

uniform sampler2D bark : filter_linear_mipmap, repeat_enable;
uniform sampler2D needles : filter_linear_mipmap, repeat_enable;
uniform vec4 shadow_colour : source_color = vec4(0.05, 0.08, 0.04, 0.45);
// How high the back of a root is, as a share of its half width, and how round (Trunk.HIGH, Trunk.EASED).
uniform float root_high = 0.85;
uniform float root_eased = 0.3;
// How many leaves the tree has now, from 0 to 1, how much snow lies, and the time that has gone by, for the wind.
uniform float leaves = 1.0;
uniform float snow = 0.0;
uniform float seconds = 0.0;

// While the view tips over (Tipping.relief) or leans (Leaning): how far up something is seen for every tile that it is high, and between which
// lines there is ground, in the ground's own squashed pixels. The colour of the air, how far the view has leaned over, from 0 to 1, and about
// which line. And where the trunk stands, how thick it is, and how large a tile is, all in pixels.
uniform float slant = 0.0;
uniform vec2 between = vec2(-1e9, 1e9);
uniform vec4 haze : source_color = vec4(0.0);
uniform float leaned = 0.0;
uniform float line_px = 0.0;
uniform vec2 middle_px = vec2(0.0);
uniform float radius_px = 1.0;
uniform float tile_px = 32.0;

const vec3 LIGHT_FROM = vec3(-0.46, -0.6, 0.65);
// The same for a wall that one looks at from the side.
const vec3 LIGHT_ON_WALL = vec3(-0.62, -0.42, 0.66);
// From how many tiles before the horizon to how many beyond it a tree goes over into the colour of the air, and how much of it is left then.
const vec2 HAZE_FROM = vec2(-3.0, 26.0);
const float LEAST_LEFT = 0.0;
// How many tiles the pictures are wide and high, how deep the bark is, in tiles, and how large a step in the picture is that tells how
// steep it is.
const float BARK_TILES = 6.0;
const float NEEDLE_TILES = 4.6;
const float DEEP = 0.11;
const float PIXEL = 1.4 / 1024.0;
const float WIDEST = 4.0;

varying flat float what;
varying float hazy;
varying float ground_px;

void vertex() {
	what = floor(COLOR.r * 5.0 + 0.5);
	hazy = 0.0;
	ground_px = VERTEX.y;
	if (what < 0.5 && middle_px.y < line_px) {
		// From above its bark draws together further up. From the side it goes straight up from the ground, or from the horizon.
		vec2 from = VERTEX - middle_px;
		float out_from = length(from);
		VERTEX = mix(VERTEX, middle_px + from / out_from * max(out_from, radius_px), leaned);
		float beyond = (between.x - VERTEX.y) / tile_px;
		hazy = leaned * (1.0 - LEAST_LEFT) * smoothstep(HAZE_FROM.x, HAZE_FROM.y, beyond);
		VERTEX.y = max(VERTEX.y, between.x) - UV.x * tile_px * slant;
		COLOR.a = mix(COLOR.a, 1.0, leaned);
	} else if (what > 0.5 && what < 1.5) {
		// As high as the back of the root is there.
		VERTEX.y -= sqrt(max(1.0 - UV.y * UV.y, 0.0)) * root_high * COLOR.b * 4.0 * COLOR.a * tile_px * slant;
	}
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

// Bark in the light. `at` is the place on it in tiles, along the wood and across, `steep` how the wood itself goes down there in the same
// directions, and `way` where along points on the ground.
vec4 lit_bark(vec2 at, vec2 steep, vec2 way, out float flat_there) {
	vec2 uv = at / BARK_TILES;
	vec4 here = texture(bark, uv);
	vec2 rises = vec2(texture(bark, uv + vec2(PIXEL, 0.0)).a, texture(bark, uv + vec2(0.0, PIXEL)).a) - here.a;
	vec2 lean = steep - rises * DEEP / (PIXEL * BARK_TILES);
	vec3 normal = normalize(vec3(lean.x * way + lean.y * vec2(-way.y, way.x), 1.0));
	flat_there = normal.z;
	return vec4(here.rgb * (0.36 + 1.0 * max(dot(normal, LIGHT_FROM), 0.0)), here.a);
}

// Bark that goes straight up, seen from the side. `out_of` is which way out of the tree is there, on the ground.
vec3 standing_bark(vec2 at, vec2 out_of) {
	vec2 uv = at / BARK_TILES;
	vec4 here = texture(bark, uv);
	vec2 lean = (here.a - vec2(texture(bark, uv + vec2(PIXEL, 0.0)).a, texture(bark, uv + vec2(0.0, PIXEL)).a)) * DEEP / (PIXEL * BARK_TILES);
	// In the picture up the tree is up, and further round it is further to the left.
	vec3 normal = normalize(vec3(out_of.x - lean.y, 0.4 * out_of.y - lean.x, 0.92 * abs(out_of.y) + 0.08));
	return here.rgb * (0.34 + 0.95 * max(dot(normal, LIGHT_ON_WALL), 0.0));
}

vec3 snowed(vec3 colour, float flat_there, vec2 at) {
	float lies = smoothstep(0.62, 0.9, flat_there + 0.22 * (value_noise(at * 2.3) - 0.5) + 0.12 * (value_noise(at * 9.0) - 0.5));
	return mix(colour, vec3(0.9, 0.93, 0.98) * (0.72 + 0.3 * flat_there), lies * smoothstep(0.15, 0.8, snow));
}

void fragment() {
	vec4 told = COLOR;
	float pixel_across = fwidth(UV.y);
	if (what < 0.5) {
		// UV is the place on the bark in tiles, up the tree and round it. g is where up the tree points, as a share of a full turn, b how
		// steep it is there, and a how much light gets there.
		float turn = told.g * 6.2831853;
		vec2 way = vec2(cos(turn), sin(turn));
		float flat_there;
		vec4 seen = lit_bark(UV, vec2(-told.b * 2.4, 0.0), way, flat_there);
		vec3 colour = snowed(seen.rgb, flat_there * (1.0 - told.b * 0.5), UV) * mix(0.1, 1.0, told.a);
		// Where it meets the ground it is dark, and its edge is ragged.
		float ragged = UV.x - 0.34 * value_noise(vec2(UV.y * 1.7, 3.0)) - 0.2 * (1.0 - seen.a);
		float shows = smoothstep(0.0, 0.1, ragged);
		if (leaned > 0.0) {
			if (middle_px.y < line_px) {
				colour = mix(mix(colour, standing_bark(UV, -way), leaned), haze.rgb, hazy);
				shows = mix(shows, 1.0 - smoothstep(0.75, 1.0, hazy), leaned);
			} else {
				// The one in front would hide everything, so it stays as it is, and fades.
				shows *= 1.0 - smoothstep(0.0, 0.5, leaned);
			}
		}
		COLOR = vec4(colour * mix(0.5, 1.0, max(smoothstep(0.0, 0.7, ragged), hazy)), shows);
	} else if (what < 1.5) {
		// UV.x is how far along the root it is, in tiles, and UV.y how far out from its middle, as a share. g is where the root points, b how
		// wide it is, and a how much of it is above the ground.
		float half_width = told.b * WIDEST;
		float out_from = UV.y;
		float turn = told.g * 6.2831853;
		vec2 way = vec2(cos(turn), sin(turn));
		float up = sqrt(max(1.0 - out_from * out_from, 0.0));
		float flat_there;
		vec4 seen = lit_bark(vec2(-UV.x, out_from * half_width), vec2(0.12, root_high * out_from / (up + root_eased)), way, flat_there);
		vec3 colour = snowed(seen.rgb, flat_there, UV);
		colour *= mix(1.0, 0.42, smoothstep(0.62, 1.0, abs(out_from)));
		// Where it comes out of the bark it is as dark as that. A branch begins inside another root, and nobody sees that.
		colour *= mix(0.4, 1.0, smoothstep(0.2, 3.4, UV.x));
		float inside = (1.0 - abs(out_from)) * half_width - 0.1 * (1.0 - seen.a) - 0.05 * value_noise(vec2(UV.x * 5.0, sign(out_from) * 7.0));
		COLOR = vec4(colour, told.a * smoothstep(0.0, max(pixel_across * half_width, 0.03), inside));
	} else if (what < 2.5) {
		// a is how dark it is there.
		COLOR = vec4(shadow_colour.rgb, shadow_colour.a * told.a);
	} else if (what < 3.5) {
		// UV is the place on the ground in tiles, and a how much of the leaves is above it. The light falls through in spots.
		vec2 sways = vec2(sin(seconds * 0.7), cos(seconds * 0.53)) * 0.12;
		float spots = value_noise(UV * 0.9 + sways) * 0.6 + value_noise(UV * 2.3 - sways * 2.0 + 9.0) * 0.4;
		float dark = mix(0.42, 1.0, 1.0 - smoothstep(0.5, 0.68, spots));
		COLOR = vec4(0.02, 0.05, 0.03, told.a * dark * 0.34 * leaves * (1.0 - 0.55 * snow));
	} else {
		// The same for needles. There are two layers of them, and further out the upper one gets thin.
		vec4 upper = texture(needles, UV / NEEDLE_TILES);
		vec4 lower = texture(needles, vec2(UV.x * 0.77 - UV.y * 0.64, UV.x * 0.64 + UV.y * 0.77) / (NEEDLE_TILES * 0.87) + 0.37);
		float thick = told.a * 1.5 + 0.5 * (value_noise(UV * 0.6) - 0.5) + 0.3 * (value_noise(UV * 1.9 + 5.0) - 0.5);
		float first = upper.a * smoothstep(0.16, 0.34, thick);
		float second = lower.a * smoothstep(0.62, 0.9, thick);
		float cover = first + second * (1.0 - first);
		vec3 colour = cover > 0.001 ? (upper.rgb * first + lower.rgb * 0.8 * second * (1.0 - first)) / cover : vec3(0.0);
		COLOR = vec4(colour * 0.92, cover * (1.0 - smoothstep(0.1, 0.6, snow)));
	}
	if (what > 0.5 && ground_px < between.x) {
		COLOR.a = 0.0;  // Beyond the horizon there is no ground to be seen.
	}
}
