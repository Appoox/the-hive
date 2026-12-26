// game/surface_view/obstacle.gdshader
// Draws the stones and twigs on the surface (DESIGN.md §11.3), and their shadows. The
// light comes from the top left, as it does on the heaps around the entrances.
//
// UV says where on the thing a pixel is, seen from its middle line: which way out from
// it, and how far, from 0 on that line to 1 at the edge. COLOR says what it is: r is
// 0 for a stone, 0.5 for a twig and 1 for a shadow, g is which way a twig points, from
// 0 to 1 for half a turn, b is how light this one is among its kind, and a how high this place on it is, as a
// share of HIGHEST tiles.
shader_type canvas_item;

uniform vec4 stone_colour : source_color;
uniform vec4 lichen_colour : source_color;
uniform vec4 twig_colour : source_color;
// Of the stem of a plant that somebody has cut (Cutting), as long as that is green.
uniform vec4 stem_colour : source_color = vec4(0.36, 0.55, 0.2, 1.0);
uniform vec4 shadow_colour : source_color;
// While the view tips over (Tipping), as in ground.gdshader.
uniform float slant = 0.0;
uniform vec2 between = vec2(-1e9, 1e9);
uniform float tile_px = 100.0;
// How much snow lies, from 0 to 1.
uniform float snow = 0.0;

const vec3 LIGHT_FROM = vec3(-0.46, -0.6, 0.65);
// Look constants in pixels at 1x zoom: how large the facets of a stone are, its bumps
// and its grains, and how long and how wide the streaks in bark.
const float FACET_PX = 46.0;
const float BUMP_PX = 17.0;
const float GRAIN_PX = 1.6;
const float LICHEN_PX = 30.0;
const vec2 STREAK_PX = vec2(34.0, 2.6);

const float HIGHEST = 4.0;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
	VERTEX.y -= COLOR.a * HIGHEST * tile_px * slant;
}

// As in terrain.gdshader: no sin(), which breaks up on mobile GPUs at large
// coordinates.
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

// Every finer layer is turned, or their common grid shows as squares close up.
vec2 turned(vec2 p) {
	return vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
}

float fbm(vec2 p) {
	vec2 finer = turned(p) * 2.1 + 11.7;
	return value_noise(p) * 0.56 + value_noise(finer) * 0.28 + value_noise(turned(finer) * 2.1 + 5.1) * 0.16;
}

// Around zero, and mostly within -0.5 to 0.5.
float fine_grain(vec2 p) {
	return (value_noise(p / GRAIN_PX) + value_noise(turned(p) / (GRAIN_PX * 0.45) + 31.7) - 1.0) * 0.85;
}

// Which way the facet leans that a place on a stone belongs to: a stone is not round, but
// broken into flat faces, one around each of some points strewn about.
vec2 facet_lean(vec2 p) {
	vec2 cell = floor(p);
	float nearest = 10.0;
	vec2 lean = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 other = cell + vec2(float(x), float(y));
			vec2 off = other + vec2(hash(other), hash(other + 19.7)) - p;
			float far = dot(off, off);
			if (far < nearest) {
				nearest = far;
				lean = vec2(hash(other + 7.3), hash(other + 41.9)) - 0.5;
			}
		}
	}
	return lean;
}

vec3 stone(vec2 p, vec2 out_from, float rim, float lightness) {
	// The faces wander a little, so that their borders are not ruled lines.
	vec2 lean = facet_lean(p / FACET_PX + (vec2(value_noise(p / 9.0), value_noise(p / 9.0 + 3.7)) - 0.5) * 0.16);
	vec3 normal = normalize(vec3(out_from * 0.95 + lean * 0.62, sqrt(max(1.0 - rim * rim, 0.0)) + 0.4));
	float light = max(dot(normal, LIGHT_FROM), 0.0);
	// A bump is lighter where it rises away from the light.
	float relief = fbm((p + vec2(2.0, 2.6)) / BUMP_PX) - fbm(p / BUMP_PX);
	float grain = fine_grain(p);
	vec3 colour = stone_colour.rgb * mix(0.8, 1.15, lightness);
	float lichen = smoothstep(0.6, 0.72, fbm(p / LICHEN_PX + 40.0) + (value_noise(p / 3.0) - 0.5) * 0.14);
	colour = mix(colour, lichen_colour.rgb, lichen * 0.45);
	return colour * (0.42 + 0.82 * light + relief * 1.4 + grain * 0.2);
}

vec3 twig(vec2 p, vec2 out_from, float rim, float turn, float lightness, float green) {
	vec2 along = vec2(cos(turn), sin(turn));
	vec2 on_bark = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
	float streaks = fbm(on_bark / STREAK_PX);
	vec3 normal = normalize(vec3(out_from, sqrt(max(1.0 - rim * rim, 0.0)) + 0.12));
	float light = max(dot(normal, LIGHT_FROM), 0.0);
	float grain = fine_grain(p);
	vec3 colour = mix(twig_colour.rgb * mix(0.62, 1.3, streaks), stem_colour.rgb * mix(0.84, 1.16, streaks), green) * mix(0.82, 1.18, lightness);
	return colour * (0.42 + 0.92 * light + grain * 0.12);
}

void fragment() {
	float rim = length(UV);
	// How much of the way out a pixel of the screen is. Asked before any branch: inside
	// one, what neighbouring pixels do cannot be compared.
	float pixel_size = max(fwidth(rim), 1e-4);
	vec4 what = COLOR;
	if (what.r > 0.75) {
		COLOR = vec4(shadow_colour.rgb, shadow_colour.a * (1.0 - smoothstep(0.72, 1.0, rim)));
	} else {
		vec3 colour = what.r > 0.25 ? twig(local_px, UV, rim, what.g * PI, what.b, clamp((0.5 - what.r) / 0.125, 0.0, 1.0)) : stone(local_px, UV, rim, what.b);
		if (snow > 0.0) {
			// On top, and not where it is steep.
			float lies = rim * 0.95 + (value_noise(local_px / 11.0) - 0.5) * 0.5 + (value_noise(local_px / 3.7) - 0.5) * 0.16;
			float light = 0.95 + 0.12 * dot(normalize(vec3(UV, 0.9)), LIGHT_FROM);
			colour = mix(colour, vec3(0.88, 0.92, 0.97) * light, 1.0 - smoothstep(snow * 0.8 - 0.1, snow * 0.8 + 0.03, lies));
		}
		// Darker where it meets the ground.
		colour *= 1.0 - 0.35 * smoothstep(0.86, 1.0, rim);
		COLOR = vec4(colour, clamp((1.0 - rim) / pixel_size, 0.0, 1.0));
	}
	COLOR.a *= step(between.x, local_px.y) * step(local_px.y, between.y);
}
