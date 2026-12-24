// game/surface_view/ground.gdshader
// Draws the surface from above (DESIGN.md §11.3): desaturated greens in soft
// patches, grainy, in plain daylight. Every entrance is a dark hole, and around it
// lies the soil the ants have brought up.
shader_type canvas_item;

// The middle of each entrance's hole (x, y), how far its edge is from there (z), and how
// far the heap of soil around it goes (w), all in pixels at 1x zoom.
uniform vec4 entrances[16];
uniform int entrance_count = 0;

uniform vec4 ground_colour : source_color;
uniform vec4 ground_dark_colour : source_color;   // damp, shaded patches
uniform vec4 ground_dry_colour : source_color;    // dry, bare patches
uniform vec4 soil_colour : source_color;          // what the ants have brought up
uniform vec4 hole_colour : source_color;
uniform float grain_strength = 0.16;

// Look constants in pixels at 1x zoom: grain a pixel or two across, tufts about a
// tile across, and patches of many tiles. Art, not feel or balance, so they live
// here rather than in tuning.json.
const float GRAIN_SCALE_PX = 2.2;
const float FINE_GRAIN_SCALE_PX = 0.9;
const float TUFT_SCALE_PX = 26.0;
const float PATCH_SCALE_PX = 330.0;
// How raggedly a heap of soil ends, in pixels: tufts of grass stick out of it, and
// crumbs of it lie further out.
const float HEAP_RAGGED_PX = 38.0;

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

// An entrance and what lies around it, over the ground's own `colour`. The heap of
// soil thins out raggedly: the further from the entrance, the fewer crumbs of it lie
// there. `out_from` is how far that is, in radii of the entrance.
vec3 around_entrance(vec2 p, vec4 entrance, vec3 colour, float out_from, float tufts, float grain, float edge) {
	float cover = 1.0 - smoothstep(entrance.z * 1.6, max(entrance.w, entrance.z * 1.7), out_from * entrance.z + (tufts - 0.5) * HEAP_RAGGED_PX);
	float crumbs = value_noise(p / 5.0) * 0.6 + value_noise(p / 2.3 + 9.1) * 0.4;
	vec3 heap = soil_colour.rgb * (0.85 + 0.3 * crumbs) * (1.0 + grain);
	// Lighter on the side the light comes from, so that it reads as raised.
	vec2 slope = (p - entrance.xy) / entrance.z;
	heap *= 1.0 - 0.09 * clamp(slope.x + slope.y, -2.0, 2.0) * (1.0 - smoothstep(1.0, 3.5, out_from));
	colour = mix(colour, heap, smoothstep(0.42, 0.58, cover * 0.75 + crumbs * 0.5));
	// The hole, darkest where it is deepest.
	float rim = 1.0 + (crumbs - 0.5) * 0.22;
	float hole = 1.0 - smoothstep(rim - edge, rim + edge, out_from);
	return mix(colour, mix(hole_colour.rgb, soil_colour.rgb * 0.45, smoothstep(0.55, 1.0, out_from)), hole);
}

void fragment() {
	vec2 p = local_px;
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
	// One after the other, so that where two heaps meet the later one lies on top.
	for (int i = 0; i < entrance_count; i++) {
		float distance_px = distance(p, entrances[i].xy);
		if (distance_px < max(entrances[i].w, entrances[i].z * 1.7) + HEAP_RAGGED_PX) {
			float out_from = distance_px / entrances[i].z;
			colour = around_entrance(p, entrances[i], colour, out_from, tufts, grain, max(pixel_size / entrances[i].z, 1e-4));
		}
	}
	COLOR = vec4(colour, 1.0);
}
