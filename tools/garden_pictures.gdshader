// tools/garden_pictures.gdshader
// Draws what grows in a garden (Garden, DESIGN.md §8.10, §11.3) for tools/draw_art.gd. The game only uses the picture that comes of it (GardenPictures).
//
// UV runs over all of it: four cells beside each other and four below each other, lit from the upper left, as everything in the game. Whatever stands on the floor has its foot a tenth of the cell above
// its lower edge.
// Row 0: four tufts of fungus. Row 1: four clumps of chewed leaves. Row 2: four patches of mould, to be laid over a tuft. Row 3: a piece of fungus in the jaws of an ant, a piece of mould that has
// been pulled out, the small swollen ends of the threads that ants eat, and thin threads that begin to grow over a clump.
shader_type canvas_item;
// What it paints is taken as it is, and not laid over nothing first, which would make everything darker that one sees through.
render_mode blend_disabled;

const float ACROSS = 4.0;
const vec3 LIGHT_FROM = vec3(-0.42, -0.6, 0.68);
const float FLOOR = 0.8;

const vec3 WHITE = vec3(0.985, 0.98, 0.955);
const vec3 SHADE = vec3(0.6, 0.63, 0.59);
const vec3 LEAF = vec3(0.25, 0.36, 0.11);
const vec3 LEAF_DRY = vec3(0.3, 0.27, 0.12);
const vec3 LEAF_DARK = vec3(0.1, 0.13, 0.05);
const vec3 MOULD = vec3(0.45, 0.52, 0.36);
const vec3 MOULD_PALE = vec3(0.7, 0.74, 0.6);
const vec3 MOULD_DARK = vec3(0.2, 0.25, 0.17);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float rough(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.3) * 0.28 + noise(p * 4.3 + 3.1) * 0.15 + noise(p * 8.7 + 1.7) * 0.07;
}

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

// One of many small soft balls that a tuft is made of. xy is its middle, z how large it is and w how far in front.
vec4 ball_of(float i, float count, float own, vec2 wide, float top, float size) {
	float up = (i + 0.5) / count;
	float side = fract(i * 0.61803 + own * 0.37) * 2.0 - 1.0;
	float reach = mix(wide.x, wide.y, up * up) * (0.86 + 0.28 * hash(vec2(own, floor(up * 5.0))));
	vec2 middle = vec2(side * reach, mix(FLOOR - 0.1, top, up)) + (vec2(hash(vec2(i, own)), hash(vec2(own, i))) - 0.5) * 0.12;
	return vec4(middle, size * (0.75 + 0.5 * hash(vec2(i + 9.0, own))), sqrt(max(1.0 - side * side, 0.0)) * 0.24 + 0.1 * hash(vec2(i, 7.0)));
}

// Soft and white, as if made of wool, with fine threads all around. `stands` says whether it is cut off by the floor.
vec4 fungus(vec2 p, float own, float count, vec2 wide, float top, float size, float stands) {
	float ground = 1.0 - smoothstep(FLOOR - 0.03, FLOOR + 0.02, p.y) * stands;
	// It has no sharp edge anywhere.
	vec2 q = p + (vec2(rough(p * 9.0 + own), rough(p * 9.0 + 11.0 + own)) - 0.5) * 0.07;
	float best = -1.0;
	float near = 9.0;
	vec2 slope = vec2(0.0);
	float edge = 0.0;
	for (float i = 0.0; i < count; i += 1.0) {
		vec4 one = ball_of(i, count, own, wide, top, size);
		vec2 off = (q - one.xy) / one.z;
		float d = length(off);
		near = min(near, (d - 1.0) * one.z);
		if (d < 1.0) {
			float high = sqrt(1.0 - d * d) * one.z + one.w;
			if (high > best) {
				best = high;
				slope = off;
				edge = d;
			}
		}
	}
	if (best < 0.0) {
		float hairs = smoothstep(0.45, 0.75, noise(p * 26.0 + own) * 0.5 + noise(vec2(atan(p.y - 0.2, p.x) * 30.0, length(p) * 3.0) + own) * 0.55);
		return vec4(mix(SHADE, WHITE, 0.85), smoothstep(0.1, 0.0, near) * (0.12 + 0.5 * hairs) * ground);
	}
	// Each ball is round, and all of them together are.
	vec2 whole = vec2(p.x / wide.x, (p.y - 0.15) / 0.75) * 0.45;
	vec3 normal = normalize(vec3(slope * 0.95 + whole, sqrt(max(1.0 - edge * edge, 0.0)) + 0.35));
	normal = normalize(normal + vec3((vec2(rough(p * 20.0 + own), rough(p * 20.0 + 5.0 + own)) - 0.5) * 0.7, 0.0));
	float bright = clamp((dot(normal, normalize(LIGHT_FROM)) + 0.6) / 1.6, 0.0, 1.0);
	vec3 colour = mix(SHADE, WHITE, smoothstep(0.2, 0.86, bright));
	// Between the balls less light gets in.
	colour *= mix(0.8, 1.0, smoothstep(1.0, 0.62, edge));
	colour = mix(colour, WHITE, 0.18 * smoothstep(0.6, 0.85, noise(p * 42.0 + own)));
	// The lower it is the less light there is.
	colour *= mix(0.76, 1.0, smoothstep(FLOOR + 0.1, FLOOR - 0.85, p.y));
	return vec4(colour, ground);
}

// Chewed leaves: small wet crumbs close together, dark green and brown.
vec4 pulp(vec2 p, float own) {
	float edge = 0.86 - 0.1 * noise(vec2(p.x * 3.0, own));
	float high = mix(FLOOR - 0.5, FLOOR - 0.12, smoothstep(0.2, 0.95, abs(p.x) + 0.12 * (noise(vec2(p.x * 5.0, own + 4.0)) - 0.5)));
	vec4 c = vec4(0.0);
	for (float layer = 0.0; layer < 3.0; layer += 1.0) {
		float fine = 12.0 + layer * 2.6;
		vec2 grid = p * fine + layer * 3.7 + own * 5.0;
		vec2 cell = floor(grid);
		for (float y = -1.0; y <= 1.0; y += 1.0) {
			for (float x = -1.0; x <= 1.0; x += 1.0) {
				vec2 at = cell + vec2(x, y);
				vec2 middle = at + 0.5 + (vec2(hash(at + layer), hash(at + 17.0 + layer)) - 0.5) * 0.8;
				float r = 0.42 + 0.28 * hash(at + 5.0);
				vec2 place = (middle - layer * 3.7 - own * 5.0) / fine;
				if (place.y < high || place.y > FLOOR - 0.03 || abs(place.x) > edge) {
					continue;
				}
				vec2 off = (grid - middle) / r;
				// Shreds, longer than wide, that lie every way.
				float turn = hash(at) * 6.28;
				vec2 lies = vec2(off.x * cos(turn) + off.y * sin(turn), (-off.x * sin(turn) + off.y * cos(turn)) * 1.7);
				float d = length(lies) * (0.86 + 0.3 * noise(grid * 3.0));
				if (d >= 1.0) {
					continue;
				}
				vec3 normal = vec3(off, sqrt(max(1.0 - d * d, 0.0)));
				float bright = clamp(dot(normal, normalize(LIGHT_FROM)), 0.0, 1.0);
				vec3 colour = mix(LEAF, LEAF_DRY, hash(at + 31.0));
				colour = mix(LEAF_DARK, colour * 1.25, 0.25 + 0.75 * bright) + vec3(0.9, 1.0, 0.8) * pow(max(dot(normalize(normal), normalize(normalize(LIGHT_FROM) + vec3(0.0, 0.0, 1.0))), 0.0), 40.0) * 0.1;
				c = over(c, vec4(colour, smoothstep(1.0, 0.86, d)));
			}
		}
	}
	return c;
}

// A patch that is powdery and darker in its middle, where its spores are.
vec4 mould(vec2 p, float own) {
	float at = length((p - vec2(0.0, 0.12)) * vec2(1.0, 1.02)) + (rough(p * 3.2 + own * 7.0) - 0.5) * 0.75;
	float there = smoothstep(0.86, 0.5, at);
	float powder = rough(p * 24.0 + own);
	float bright = clamp(0.62 + (rough(p * 9.0 + own) - rough(p * 9.0 + own + vec2(0.3, 0.42))) * 2.4, 0.0, 1.0);
	vec3 colour = mix(MOULD_PALE, MOULD, smoothstep(0.75, 0.35, at + (powder - 0.5) * 0.5));
	colour = mix(colour, MOULD_DARK, smoothstep(0.46, 0.12, at + (noise(p * 11.0 + own * 2.0) - 0.5) * 0.7));
	colour *= 0.62 + 0.55 * bright;
	float spots = smoothstep(0.7, 0.78, noise(p * 15.0 + own * 5.0)) * smoothstep(0.8, 0.5, at);
	colour = mix(colour, MOULD_DARK * 0.7, spots * 0.7);
	return vec4(colour, there * smoothstep(0.18, 0.5, powder + there * 0.42));
}

// The swollen ends of its threads, in small clusters: like tiny drops.
vec4 beads(vec2 p) {
	vec4 c = vec4(0.0);
	for (float i = 0.0; i < 26.0; i += 1.0) {
		vec2 middle = vec2(hash(vec2(i, 1.0)) - 0.5, hash(vec2(i, 2.0)) - 0.5) * 1.1;
		float r = 0.09 + 0.05 * hash(vec2(i, 3.0));
		vec2 off = (p - middle) / r;
		float d = length(off);
		if (d >= 1.0) {
			continue;
		}
		vec3 normal = vec3(off, sqrt(1.0 - d * d));
		float bright = clamp(dot(normal, normalize(LIGHT_FROM)), 0.0, 1.0);
		vec3 colour = mix(SHADE * 1.1, vec3(0.97, 0.985, 0.96), 0.3 + 0.7 * bright) + pow(max(dot(normalize(normal), normalize(normalize(LIGHT_FROM) + vec3(0.0, 0.0, 1.0))), 0.0), 60.0) * 0.5;
		c = over(c, vec4(min(colour, vec3(1.0)), smoothstep(1.0, 0.82, d)));
	}
	return c;
}

// Thin threads that creep over something from its foot.
vec4 threads(vec2 p) {
	float here = smoothstep(0.95, 0.3, length(vec2(p.x, (p.y - 0.35) * 1.4)) + (rough(p * 4.0) - 0.5) * 0.5);
	float lines = 0.0;
	for (float i = 0.0; i < 5.0; i += 1.0) {
		float turn = i * 0.63 + 0.2;
		vec2 q = vec2(p.x * cos(turn) + p.y * sin(turn), -p.x * sin(turn) + p.y * cos(turn));
		q.y += (noise(q * vec2(4.0, 3.0) + i * 5.0) - 0.5) * 0.35;
		lines = max(lines, smoothstep(0.1, 0.02, abs(fract(q.y * 6.5 + i * 0.37) - 0.5)) * smoothstep(0.35, 0.6, noise(q * vec2(3.0, 9.0) + i)));
	}
	return vec4(mix(SHADE, WHITE, 0.8), here * max(lines * 0.85, 0.22 * rough(p * 12.0)));
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = (fract(UV * ACROSS) - 0.5) * 2.0;
	float own = cell.x * 3.7 + 1.3;
	vec4 c = vec4(0.0);
	if (cell.y < 0.5) {
		c = fungus(p, own, 62.0, vec2(0.7, 0.3), -0.55 - 0.08 * sin(own), 0.21, 1.0);
	} else if (cell.y < 1.5) {
		c = pulp(p, own);
	} else if (cell.y < 2.5) {
		c = mould(p, own);
	} else if (cell.x < 0.5) {
		c = fungus(p + vec2(0.0, 0.08), 9.1, 34.0, vec2(0.46, 0.34), -0.42, 0.24, 0.0);
	} else if (cell.x < 1.5) {
		vec4 lump = fungus(p + vec2(0.0, 0.08), 5.3, 34.0, vec2(0.46, 0.3), -0.38, 0.24, 0.0);
		vec4 rot = mould(p * 0.86, 6.0);
		c = lump;
		c.rgb = mix(lump.rgb * vec3(0.72, 0.78, 0.6), rot.rgb, 0.78 * max(rot.a, 0.5));
	} else if (cell.x < 2.5) {
		c = beads(p);
	} else {
		c = threads(p);
	}
	COLOR = c;
}
