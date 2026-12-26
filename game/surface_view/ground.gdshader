// game/surface_view/ground.gdshader
// Draws the surface from above (DESIGN.md §11.3): desaturated greens in soft
// patches, grainy, in plain daylight. Every entrance is a dark hole. The soil that the ants have
// brought up is brown, and lies in heaps that are lit from one side, wherever they have dropped it
// (EarthField).
shader_type canvas_item;

// The middle of each entrance's hole (x, y), and how far its edge is from there (z), in pixels at
// 1x zoom.
uniform vec3 entrances[16];
uniform int entrance_count = 0;
// How high the soil is that has been carried out, in tiles, over the whole ground. How large that
// is, and a tile, in pixels.
uniform sampler2D earth : filter_linear, repeat_disable;
uniform vec2 ground_size_px = vec2(1.0);
uniform float tile_px = 100.0;

uniform vec4 ground_colour : source_color;
uniform vec4 ground_dark_colour : source_color;   // damp, shaded patches
uniform vec4 ground_dry_colour : source_color;    // dry, bare patches
uniform vec4 soil_colour : source_color;          // what the ants have brought up
uniform vec4 hole_colour : source_color;
uniform float grain_strength = 0.16;
// How wet it is, from 0 to 1.
uniform float wet = 0.0;
// While the view tips over (Tipping): how far up something is seen for every tile that it is high, in the
// ground's own squashed pixels; between which lines there is any ground, from the horizon to the cut; the
// colour of the air, and how much of that lies over what is far away; and how flat it all is seen, as a share.
uniform float slant = 0.0;
uniform vec2 between = vec2(-1e9, 1e9);
uniform vec4 haze_colour : source_color = vec4(0.0);
uniform float flatness = 1.0;

// Look constants in pixels at 1x zoom: grain a pixel or two across, tufts about a
// tile across, and patches of many tiles. Art, not feel or balance, so they live
// here rather than in tuning.json.
const float GRAIN_SCALE_PX = 2.2;
const float FINE_GRAIN_SCALE_PX = 0.9;
const float TUFT_SCALE_PX = 26.0;
const float PATCH_SCALE_PX = 330.0;
// How raggedly a heap of soil ends, in tiles: tufts of grass stick out of it, and
// crumbs of it lie further out.
const float HEAP_RAGGED = 0.34;
// From how high on it covers the ground, in tiles.
const vec2 COVERS = vec2(0.015, 0.075);
// Where light falls the other way it is darker. How far apart it is felt how steep a heap is, in
// tiles, and how much that makes it lighter or darker.
const vec2 LIGHT_TO = vec2(0.61, 0.79);
const float FEELS = 0.16;
const float SHADES = 0.62;
// No heap is higher than this, in tiles. In how many steps it is looked for along a line that comes down from
// above, and from how far away at most, in tiles: seen almost from the side that line is so flat that it
// would step over whole hills otherwise.
const float HIGHEST = 1.4;
const int STEPS = 24;
const float LOOKS_AHEAD = 6.0;
// How far down from the horizon the haze reaches, in tiles of the picture.
const float HAZE_REACHES = 1.3;
// Around a hole the ground is trodden bare and full of crumbs, out to so many of its radii.
const float TRODDEN = 2.1;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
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

// Three octaves, normalised back to 0..1.
float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 3; i++) {
		total += value_noise(p) * amplitude;
		p = p * 2.03 + 17.3;
		amplitude *= 0.5;
	}
	return total / 0.875;
}

// Fine grain, around zero and mostly within -0.5 to 0.5, as in terrain.gdshader. The
// finer of its two layers is turned, or their common grid shows as squares.
float ground_grain(vec2 p) {
	vec2 turned = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
	return (value_noise(p / GRAIN_SCALE_PX) * 0.5 + value_noise(turned / FINE_GRAIN_SCALE_PX + 31.7) * 0.5 - 0.5) * 1.9;
}

float earth_at(vec2 p) {
	return texture(earth, p / ground_size_px).r;
}

// The soil that lies here, over the ground's own `colour`.
vec3 with_earth(vec2 p, vec3 colour, float tufts, float grain) {
	// Over most of the ground there is none anywhere near, and nothing more to work out.
	float r = HEAP_RAGGED * tile_px;
	if (earth_at(p) + earth_at(p + vec2(r, 0.0)) + earth_at(p - vec2(r, 0.0)) + earth_at(p + vec2(0.0, r)) + earth_at(p - vec2(0.0, r)) <= 0.0) {
		return colour;
	}
	float crumbs = value_noise(p / 5.0) * 0.6 + value_noise(p / 2.3 + 9.1) * 0.4;
	float clods = value_noise(p / 13.0 + 3.7);
	vec2 ragged = vec2(crumbs + tufts - 1.0, clods + crumbs - 1.0) * HEAP_RAGGED * tile_px;
	float cover = smoothstep(COVERS.x, COVERS.y, earth_at(p + ragged) + (crumbs - 0.5) * 0.05);
	if (cover <= 0.0) {
		return colour;
	}
	float e = FEELS * tile_px;
	vec2 up = vec2(earth_at(p + vec2(e, 0.0)) - earth_at(p - vec2(e, 0.0)), earth_at(p + vec2(0.0, e)) - earth_at(p - vec2(0.0, e))) / (2.0 * FEELS);
	// Clods have a light and a dark side of their own.
	float clod_up = value_noise((p + LIGHT_TO * 3.0) / 13.0 + 3.7) - clods + (value_noise((p + LIGHT_TO * 1.4) / 5.0) - value_noise(p / 5.0)) * 0.7;
	float light = 1.0 + (dot(up, LIGHT_TO) + clod_up * 0.55) * SHADES;
	vec3 heap = soil_colour.rgb * (0.82 + 0.2 * crumbs + 0.16 * clods) * (1.0 + grain) * light;
	return mix(colour, heap, cover);
}

// The hole of an entrance, darkest where it is deepest. `out_from` is how far this is from its middle,
// in radii.
vec3 with_hole(vec2 p, vec3 colour, float out_from, float edge) {
	float crumbs = value_noise(p / 5.0) * 0.6 + value_noise(p / 2.3 + 9.1) * 0.4;
	// Crumbs that they lose on the way lie all around it.
	float lost = smoothstep(TRODDEN, 1.05, out_from + (value_noise(p / 9.0) - 0.5) * 0.5);
	colour = mix(colour, soil_colour.rgb * (0.62 + 0.3 * crumbs), smoothstep(0.62, 0.42, crumbs - lost * 0.42) * lost * 0.9);
	float rim = 1.0 + (crumbs - 0.5) * 0.22;
	float hole = 1.0 - smoothstep(rim - edge, rim + edge, out_from);
	return mix(colour, mix(hole_colour.rgb, soil_colour.rgb * 0.45, smoothstep(0.55, 1.0, out_from)), hole);
}

// Which place on the ground is seen here, if one looks at it aslant: the first that a line from whoever looks on
// meets, and that comes down from the front.
vec2 met_by(vec2 p) {
	float step_high = min(HIGHEST, LOOKS_AHEAD / slant) / float(STEPS);
	float above = 0.0;
	for (int i = STEPS; i > 0; i--) {
		float high = step_high * float(i);
		vec2 there = p + vec2(0.0, high * slant * tile_px);
		// What lies in front of the cut is not there.
		float over = there.y > between.y ? high : high - earth_at(there);
		if (over <= 0.0) {
			// Between this step and the one before.
			float back = i < STEPS ? step_high * -over / max(above - over, 1e-4) : 0.0;
			return p + vec2(0.0, (high + back) * slant * tile_px);
		}
		above = over;
	}
	return p;
}

void fragment() {
	vec2 p = slant > 0.0 ? met_by(local_px) : local_px;
	// How large a pixel of the screen is here. Asked outside the loop below: inside one,
	// what neighbouring pixels do cannot be compared.
	float pixel_size = max(length(vec2(dFdx(p.x), dFdy(p.y))) * 0.7071, 1e-4);
	float grain = ground_grain(p) * grain_strength;
	float tufts = fbm(p / TUFT_SCALE_PX);
	float patches = fbm(p / PATCH_SCALE_PX + 5.0);

	vec3 colour = mix(ground_colour.rgb, ground_dark_colour.rgb, smoothstep(0.45, 0.75, tufts) * 0.55);
	colour = mix(colour, ground_dry_colour.rgb, smoothstep(0.5, 0.72, patches) * (0.75 - 0.35 * tufts));
	colour = mix(colour, ground_dark_colour.rgb, smoothstep(0.52, 0.3, patches) * 0.4);

	colour *= 1.0 + grain;
	colour = with_earth(p, colour, tufts, grain);
	for (int i = 0; i < entrance_count; i++) {
		float out_from = distance(p, entrances[i].xy) / entrances[i].z;
		if (out_from < TRODDEN + 0.3) {
			colour = with_hole(p, colour, out_from, max(pixel_size / entrances[i].z, 1e-4));
		}
	}
	if (wet > 0.0) {
		// Darker, and here and there a film of water that shows the sky.
		colour *= 1.0 - 0.3 * wet;
		colour = mix(colour, vec3(0.62, 0.7, 0.75), smoothstep(0.6, 0.82, fbm(p / 19.0 + 31.0)) * 0.2 * wet);
	}
	float down = (p.y - between.x) / tile_px * flatness;
	colour = mix(colour, haze_colour.rgb, haze_colour.a * (1.0 - smoothstep(0.0, HAZE_REACHES, down)));
	COLOR = vec4(colour, step(between.x, p.y));
}
