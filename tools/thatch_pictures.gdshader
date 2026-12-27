// tools/thatch_pictures.gdshader
// Draws what ants make their roofs of (Roof, DESIGN.md §4.10) for tools/draw_art.gd. The game only uses the picture that comes of it (ThatchPictures).
//
// UV runs over all of it: four cells beside each other and four below each other. Row 0: needles, a few that point down the hill, which is to the right.
// Row 1: leaves that have fallen. Row 2: pieces that have been cut out of a leaf, wilted. Row 3: needles that lie over the hole, any way round. Lit from the
// upper left, and each throws a little shade on what lies below it.
shader_type canvas_item;

const float ACROSS = 4.0;
const vec3 LIGHT_FROM = vec3(-0.45, -0.6, 0.66);
const float PIXEL = 0.01;
const int NEEDLES = 26;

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

float rough(vec2 p) {
	return value_noise(p) * 0.55 + value_noise(p * 2.1 + 7.3) * 0.3 + value_noise(p * 4.3 + 1.7) * 0.15;
}

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

// One needle, a little bent, from this place on this way.
vec4 needle(vec2 p, vec2 from, float way, float long, float bow, float thick, float own) {
	vec2 along = vec2(cos(way), sin(way));
	vec2 across = vec2(-along.y, along.x);
	vec2 off = p - from;
	float t = clamp(dot(off, along) / long, 0.0, 1.0);
	float bent = bow * sin(t * PI);
	float beside = dot(off, across) - bent;
	float gap = abs(beside) + max(max(-dot(off, along), dot(off, along) - long), 0.0);
	float wide = thick * (1.0 - 0.6 * t);
	// Dry ones are light brown, some are bleached, and a few have fallen green.
	vec3 colour = mix(vec3(0.83, 0.64, 0.41), vec3(0.58, 0.42, 0.28), hash(vec2(own, 3.0)));
	colour = mix(colour, vec3(0.78, 0.72, 0.6), 0.8 * step(0.78, hash(vec2(own, 5.0))));
	colour = mix(colour, vec3(0.6, 0.6, 0.34), step(0.9, hash(vec2(own, 9.0))));
	colour *= 0.78 + 0.5 * smoothstep(wide, -wide, beside * (along.x > 0.0 ? 1.0 : -1.0)) + 0.14 * (1.0 - t);
	return vec4(colour, 1.0 - smoothstep(wide - PIXEL, wide + PIXEL, gap));
}

vec4 needles(vec2 p, float own, bool is_over_hole) {
	vec4 seen = vec4(0.0);
	for (int i = 0; i < NEEDLES; i++) {
		float n = float(i) + own * 57.0;
		vec2 from;
		float way;
		float long;
		if (is_over_hole) {
			way = (hash(vec2(n, 1.0)) - 0.5) * 1.9 + (hash(vec2(n, 8.0)) > 0.5 ? PI : 0.0);
			from = vec2(hash(vec2(n, 2.0)) - 0.5, hash(vec2(n, 4.0)) - 0.5) * 0.95 - 0.55 * vec2(cos(way), sin(way));
			long = 0.95 + 0.4 * hash(vec2(n, 5.0));
		} else {
			// They come from the upper end, and spread out down the hill.
			from = vec2(-0.95 + 0.75 * hash(vec2(n, 2.0)), (hash(vec2(n, 4.0)) - 0.5) * 0.85);
			way = (hash(vec2(n, 1.0)) - 0.5) * 0.5 + from.y * 0.35;
			long = min(0.95 + 0.55 * hash(vec2(n, 5.0)), 0.93 - from.x);
		}
		float bow = (hash(vec2(n, 6.0)) - 0.5) * 0.14;
		vec4 shade = needle(p - vec2(0.03, 0.045), from, way, long, bow, 0.036, n);
		seen = over(seen, vec4(0.16, 0.1, 0.05, shade.a * 0.3));
		seen = over(seen, needle(p, from, way, long, bow, 0.026, n));
		// Needles of a pine come in pairs.
		seen = over(seen, needle(p, from, way + 0.09 + 0.06 * hash(vec2(n, 7.0)), long * 0.94, -bow, 0.024, n + 0.4));
	}
	return seen;
}

vec3 lit(vec3 colour, vec2 facing) {
	vec3 normal = normalize(vec3(facing, 1.0));
	return colour * (0.5 + 0.72 * max(dot(normal, normalize(LIGHT_FROM)), 0.0));
}

// A dry leaf, its stalk on the left, curled up at the edges.
vec4 leaf(vec2 p, float own) {
	p = vec2(p.x, p.y + 0.12 * (own - 0.5) * p.x * p.x);
	float t = clamp((p.x + 0.72) / 1.6, 0.0, 1.0);
	float half_wide = 0.6 * pow(sin(PI * pow(t, 0.82)), 0.75) * (0.85 + 0.25 * own) * (1.0 + 0.1 * sin(t * 34.0 + own * 6.0)) + 0.02 * (rough(p * 9.0 + own * 5.0) - 0.5);
	float inside = half_wide - abs(p.y);
	float cover = smoothstep(-PIXEL, PIXEL, inside) * step(-0.72, p.x) * step(p.x, 0.88);
	float vein = abs(fract((p.x - 0.75 * abs(p.y)) / 0.19 + own) - 0.5) * 0.19;
	vec3 colour = own < 0.3 ? vec3(0.8, 0.58, 0.2) : own < 0.55 ? vec3(0.72, 0.4, 0.16) : own < 0.8 ? vec3(0.56, 0.37, 0.2) : vec3(0.62, 0.27, 0.14);
	colour *= 0.82 + 0.36 * rough(p * 5.0 + own * 17.0);
	colour = mix(colour, colour * 0.55, smoothstep(0.62, 0.75, rough(p * 3.4 + own * 31.0)));
	colour = mix(colour, colour * 1.35, 0.7 * (1.0 - smoothstep(0.012, 0.026, min(vein, abs(p.y) * 0.8))));
	float side = p.y < 0.0 ? -1.0 : 1.0;
	vec2 facing = vec2(0.25 * (rough(p * 6.0) - 0.5), side * (0.35 - 0.9 * smoothstep(0.16, 0.0, inside)));
	vec4 seen = vec4(lit(colour, facing) * (0.7 + 0.3 * smoothstep(0.0, 0.05, inside)), cover);
	float stalk = max(abs(p.y) - 0.022, max(-0.97 - p.x, p.x + 0.66));
	seen = over(vec4(0.42, 0.28, 0.15, 1.0 - smoothstep(0.0, PIXEL * 2.0, stalk)), seen);
	return seen;
}

// A half-moon out of a leaf: round where it has been cut, and nearly straight where the edge of the leaf was.
vec4 cut_piece(vec2 p, float own) {
	vec2 q = p - vec2(0.0, -0.36);
	float r = length(q * vec2(1.0, 0.92)) + 0.02 * (rough(p * 11.0 + own * 3.0) - 0.5);
	float inside = min(0.88 - r, q.y + 0.03 * sin(p.x * 13.0 + own * 9.0));
	float cover = smoothstep(-PIXEL, PIXEL, inside);
	float vein = abs(fract((p.x * 0.7 + p.y) / 0.24 + own) - 0.5) * 0.24;
	vec3 colour = mix(vec3(0.44, 0.52, 0.2), vec3(0.6, 0.5, 0.22), own) * (0.82 + 0.36 * rough(p * 5.0 + own * 13.0));
	colour = mix(colour, vec3(0.5, 0.36, 0.17), smoothstep(0.16, 0.0, inside) * 0.75);
	colour = mix(colour, colour * 1.35, 0.7 * (1.0 - smoothstep(0.01, 0.024, vein)));
	vec2 facing = normalize(q + 0.001) * 0.55 * smoothstep(0.2, 0.0, inside) + 0.3 * vec2(rough(p * 4.0 + 3.0) - 0.5, rough(p * 4.0 + 23.0) - 0.5);
	return vec4(lit(colour, facing) * (0.72 + 0.28 * smoothstep(0.0, 0.04, inside)), cover);
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = fract(UV * ACROSS) * 2.0 - 1.0;
	float own = (cell.x + 0.5) / ACROSS;
	if (cell.y < 0.5) {
		COLOR = needles(p, cell.x + 1.0, false);
	} else if (cell.y < 1.5) {
		COLOR = leaf(p, own);
	} else if (cell.y < 2.5) {
		COLOR = cut_piece(p, own);
	} else {
		COLOR = needles(p, cell.x + 7.0, true);
	}
}
