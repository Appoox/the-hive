// tools/bark_pictures.gdshader
// Draws the bark of the two trees (Trunk, DESIGN.md §10.9) and the needles under the pine for tools/draw_art.gd. The game only uses the
// pictures that come of it.
//
// All of them go on without a seam at their edges, so the game lays them side by side. Bark runs from left to right, from the ground up the
// tree. Its colour has no light on it but in the cracks, and its alpha says how high a place is: trunk.gdshader lights it by that.
shader_type canvas_item;
render_mode blend_disabled;

// 0 is an oak, 1 a pine, and 2 are needles.
uniform int kind = 0;

const float TAU_ = 6.2831853;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p + 3.1), hash(p + 57.7));
}

// Noise that begins again after `period` steps each way.
float noise(vec2 p, vec2 period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(mod(i, period)), hash(mod(i + vec2(1.0, 0.0), period)), u.x),
		mix(hash(mod(i + vec2(0.0, 1.0), period)), hash(mod(i + vec2(1.0, 1.0), period)), u.x), u.y);
}

float rough(vec2 p, vec2 period) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += share * noise(p + float(i) * 17.0, period);
		p *= 2.0;
		period *= 2.0;
		share *= 0.5;
	}
	return sum / 0.97;
}

// The plate that a place belongs to, among plates strewn about: how far it is from the nearest crack (x), a number of its own (y), and where
// the place is, seen from the middle of the plate (zw).
vec4 plate(vec2 p, vec2 period, float jitter) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 nearest = vec2(0.0);
	vec2 to_it = vec2(8.0);
	float best = 64.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + 0.5 + jitter * (hash2(mod(cell + g, period)) - 0.5) - f;
			if (dot(r, r) < best) {
				best = dot(r, r);
				to_it = r;
				nearest = g;
			}
		}
	}
	float border = 8.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 g = nearest + vec2(float(x), float(y));
			vec2 r = g + 0.5 + jitter * (hash2(mod(cell + g, period)) - 0.5) - f;
			if (dot(to_it - r, to_it - r) > 0.0001) {
				border = min(border, dot(0.5 * (to_it + r), normalize(r - to_it)));
			}
		}
	}
	return vec4(border, hash(mod(cell + nearest, period) + 11.3), -to_it);
}

// Long ridges that run into each other, with deep furrows between them.
vec4 oak(vec2 uv) {
	vec2 bent = uv + vec2(0.06, 0.1) * (vec2(rough(uv * vec2(3.0, 4.0), vec2(3.0, 4.0)), rough(uv * vec2(4.0, 3.0) + 30.0, vec2(4.0, 3.0))) - 0.5)
		+ vec2(0.02, 0.022) * (vec2(rough(uv * vec2(12.0, 14.0) + 3.0, vec2(12.0, 14.0)), rough(uv * vec2(9.0, 16.0) + 60.0, vec2(9.0, 16.0))) - 0.5);
	vec4 of = plate(bent * vec2(3.0, 12.0), vec2(3.0, 12.0), 1.0);
	float ragged = 0.12 * (rough(uv * vec2(20.0, 46.0), vec2(20.0, 46.0)) - 0.5);
	// In some places a furrow closes, and two ridges are one.
	float wide = 0.1 * (rough(uv * vec2(5.0, 6.0) + 11.0, vec2(5.0, 6.0)) - 0.42) * 2.2;
	float far = of.x - wide + ragged;
	float ridge = smoothstep(-0.02, 0.3, far);
	float grain = rough(bent * vec2(12.0, 84.0), vec2(12.0, 84.0));
	// Finer cracks along it, each ridge its own, and short breaks across.
	vec4 finer = plate(bent * vec2(8.0, 40.0) + 0.4, vec2(8.0, 40.0), 1.0);
	float fine = smoothstep(0.0, 0.22, finer.x + ragged * 0.8 + 0.12 * (rough(uv * vec2(7.0, 9.0) + 80.0, vec2(7.0, 9.0)) - 0.35));
	float high = ridge * (0.6 + 0.24 * fine + 0.36 * (grain - 0.5) + 0.1 * of.y);
	float patch = rough(uv * vec2(4.0, 6.0) + 40.0, vec2(4.0, 6.0));
	vec3 colour = mix(vec3(0.42, 0.36, 0.29), vec3(0.62, 0.57, 0.49), clamp(smoothstep(0.2, 0.8, high) * 0.6 + 0.6 * (patch - 0.4) + 0.4 * (grain - 0.5) + 0.2 * of.y, 0.0, 1.0));
	// Pale lichen on the backs of the ridges, and moss in some places.
	float lichen = smoothstep(0.58, 0.68, rough(uv * vec2(7.0, 8.0) + 3.0, vec2(7.0, 8.0)) + 0.1 * (noise(uv * 90.0, vec2(90.0)) - 0.5)) * smoothstep(0.4, 0.62, high);
	colour = mix(colour, vec3(0.67, 0.69, 0.58), 0.5 * lichen);
	float moss = smoothstep(0.59, 0.72, rough(uv * vec2(4.0, 5.0) + 21.0, vec2(4.0, 5.0)) + 0.2 * (rough(uv * 60.0, vec2(60.0)) - 0.5));
	colour = mix(colour, mix(vec3(0.24, 0.29, 0.12), vec3(0.44, 0.49, 0.22), rough(uv * 70.0 + 2.0, vec2(70.0))), 0.7 * moss * smoothstep(0.1, 0.4, high));
	high = mix(high, high * 0.8 + 0.24 * rough(uv * 64.0, vec2(64.0)), moss * 0.6);
	colour *= mix(0.22, 1.0, smoothstep(0.0, 0.46, high)) * (0.84 + 0.32 * grain);
	return vec4(colour, clamp(0.1 + 0.9 * high, 0.1, 1.0));
}

// Thick plates that flake off in layers, reddish where they are fresh, with dark cracks round each.
vec4 pine(vec2 uv) {
	vec2 bent = uv + vec2(0.07, 0.05) * (vec2(rough(uv * 4.0, vec2(4.0)), rough(uv * 4.0 + 30.0, vec2(4.0))) - 0.5) + 0.018 * (vec2(rough(uv * 15.0 + 3.0, vec2(15.0)), rough(uv * 15.0 + 60.0, vec2(15.0))) - 0.5);
	vec4 of = plate(bent * vec2(4.0, 9.0), vec2(4.0, 9.0), 0.92);
	float ragged = 0.1 * (rough(uv * vec2(26.0, 38.0), vec2(26.0, 38.0)) - 0.5);
	// Cracks are wide in some places, and hardly there in others.
	float wide = 0.085 * smoothstep(0.25, 0.75, rough(uv * vec2(5.0, 7.0) + 11.0, vec2(5.0, 7.0)));
	float far = of.x - wide + ragged;
	float on_it = smoothstep(-0.01, 0.07, far);
	// Flakes lie over each other. Where one ends has little to do with the plate.
	vec2 flake_at = bent * vec2(9.0, 16.0) + of.y * 5.0;
	float first = rough(uv * vec2(7.0, 12.0) + of.y * 13.0, vec2(7.0, 12.0));
	float layers = far * 3.2 + first * 5.5;
	float layer = clamp(floor(layers) + smoothstep(0.0, 0.12, fract(layers)), 0.0, 5.0) / 5.0;
	float grain = rough(uv * vec2(20.0, 66.0), vec2(20.0, 66.0));
	float high = on_it * (0.34 + 0.52 * layer + 0.16 * (grain - 0.5) + 0.05 * noise(flake_at, vec2(9.0, 16.0)));
	vec3 fresh = mix(vec3(0.64, 0.37, 0.23), vec3(0.53, 0.31, 0.21), of.y);
	vec3 old = mix(vec3(0.58, 0.47, 0.4), vec3(0.46, 0.4, 0.37), rough(uv * 5.0 + 50.0, vec2(5.0)));
	vec3 colour = mix(fresh, old, smoothstep(0.3, 0.8, layer + 0.5 * (rough(uv * 11.0, vec2(11.0)) - 0.5)));
	// The rim of every flake throws a thin shade, in some places more than in others.
	colour *= 1.0 - 0.3 * smoothstep(0.24, 0.0, fract(layers)) * step(0.1, layer) * smoothstep(0.35, 0.6, rough(uv * 8.0 + 70.0, vec2(8.0)));
	colour *= mix(0.2, 1.0, smoothstep(0.02, 0.32, high)) * (0.8 + 0.4 * grain);
	return vec4(colour, clamp(0.1 + 0.9 * high, 0.1, 1.0));
}

// Pairs of dry needles, which lie over each other. Its alpha is how much of the ground they cover.
vec4 needles(vec2 uv, float pixel) {
	const float CELLS = 9.0;
	vec2 p = uv * CELLS;
	vec2 cell = floor(p);
	vec4 seen = vec4(0.0);
	float top = -1.0;
	float shadow = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			for (int k = 0; k < 2; k++) {
				vec2 g = cell + vec2(float(x), float(y));
				vec2 id = mod(g, vec2(CELLS)) + float(k) * 31.0;
				vec2 base = g + hash2(id);
				float way = hash(id + 5.0) * TAU_;
				float long = 1.25 + 0.55 * hash(id + 9.0);
				float order = hash(id + 13.0);
				for (int side = 0; side < 2; side++) {
					float spread = way + (side == 0 ? 0.1 : -0.1) * (0.6 + hash(id + 21.0));
					vec2 along = vec2(cos(spread), sin(spread));
					vec2 off = p - base;
					float t = clamp(dot(off, along) / long, 0.0, 1.0);
					float bow = (side == 0 ? 1.0 : -1.0) * 0.09 * sin(t * 3.14159);
					float gap = abs(dot(off, vec2(-along.y, along.x)) - bow) + max(max(-dot(off, along), dot(off, along) - long), 0.0);
					float thick = 0.034 * (1.0 - 0.55 * t);
					float covers = smoothstep(thick + pixel * CELLS, thick - pixel * CELLS, gap);
					vec2 fallen = off - vec2(0.045, 0.06);
					float shade = abs(dot(fallen, vec2(-along.y, along.x)) - bow) + max(max(-dot(fallen, along), dot(fallen, along) - long), 0.0);
					shadow = max(shadow, 0.42 * smoothstep(thick * 1.8, thick * 0.4, shade));
					if (covers > 0.02 && order > top) {
						vec3 of = mix(vec3(0.68, 0.43, 0.2), vec3(0.45, 0.27, 0.13), hash(id + 17.0));
						of = mix(of, vec3(0.5, 0.53, 0.24), step(0.86, hash(id + 27.0)));
						of *= 0.8 + 0.45 * smoothstep(thick, -thick, dot(off, vec2(-along.y, along.x)) - bow) * (along.x > 0.0 ? 1.0 : 0.4) + 0.16 * (1.0 - t);
						seen = vec4(mix(seen.rgb, of, covers), max(seen.a, covers));
						top = covers > 0.6 ? order : top;
					}
				}
			}
		}
	}
	float all = seen.a + shadow * (1.0 - seen.a);
	return vec4(all > 0.0 ? seen.rgb * seen.a / all : vec3(0.0), all);
}

void fragment() {
	COLOR = kind == 0 ? oak(UV) : kind == 1 ? pine(UV) : needles(UV, fwidth(UV.x));
}
