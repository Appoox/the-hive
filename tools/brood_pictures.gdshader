// tools/brood_pictures.gdshader
// Draws eggs, larvae and pupae (DESIGN.md §8.2, §11.3) for tools/draw_art.gd. The game only uses the picture that comes of it (BroodPictures).
//
// UV runs over all of it: four cells beside each other and four below each other. All of them have their heads to the right and are lit from the upper
// left, as everything in the game. Half the length of a body is 1 / REACH of half a cell, so that there is room for its hairs.
// Row 0: four eggs. Row 1: a young larva and a grown one, both straight, because the game bends them, and what a fed one has in its belly, to be laid over
// it. Row 2: a pupa as it gets older: white, white with dark eyes, pale amber, and light brown as a young ant is that has just come out.
shader_type canvas_item;
// What it paints is taken as it is, and not laid over nothing first, which would make everything darker that one sees through.
render_mode blend_disabled;

const float ACROSS = 4.0;
const float REACH = 1.14;
const vec3 LIGHT_FROM = vec3(-0.42, -0.6, 0.68);

const vec3 PEARL = vec3(0.985, 0.965, 0.915);
const vec3 WAX = vec3(0.975, 0.935, 0.845);
// Light that comes through the skin is warmer.
const vec3 THROUGH = vec3(1.0, 0.8, 0.58);
const vec3 SHADE = vec3(0.63, 0.5, 0.35);
const vec3 CREASE = vec3(0.8, 0.6, 0.4);
const vec3 HEAD = vec3(0.93, 0.78, 0.5);
const vec3 JAW = vec3(0.45, 0.24, 0.09);
const vec3 GUT = vec3(0.43, 0.3, 0.13);

// A larva's shape: how thick it is, how much thinner its head end than the other, and how many rings it has (BroodRenderer has the first two as well).
const float THICKNESS = 0.57;
const float TAPER = 0.45;
const float RINGS = 11.0;

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

// Soft, moist skin that lets some light through. `thin` is how thin the body is behind this place, from 0 to 1.
vec3 skin(vec3 colour, vec3 normal, float thin, float wet) {
	vec3 light = normalize(LIGHT_FROM);
	float bright = clamp((dot(normal, light) + 0.42) / 1.42, 0.0, 1.0);
	vec3 half_way = normalize(light + vec3(0.0, 0.0, 1.0));
	float shine = pow(max(dot(normal, half_way), 0.0), 130.0) * 0.9 + pow(max(dot(normal, half_way), 0.0), 18.0) * 0.1;
	// On the far side from the light it glows, because the light has come through.
	float glow = thin * clamp(-dot(normal.xy, normalize(light.xy)), 0.0, 1.0);
	// No shadow on it is grey: what gets through from the other side makes it warm.
	vec3 seen = colour * mix(SHADE, vec3(1.0), smoothstep(0.0, 0.95, bright)) + colour * THROUGH * glow * 0.34;
	// A soft dark edge, so that one sees where it ends.
	seen *= mix(0.52, 1.0, smoothstep(0.02, 0.4, normal.z));
	return min(seen, vec3(1.0)) + vec3(1.0, 0.99, 0.96) * shine * wet;
}

vec4 egg(vec2 p, float own) {
	vec2 q = p * REACH;
	vec2 radii = vec2(1.0, 0.6 + 0.03 * sin(own * 2.1));
	// One end is a little blunter.
	radii.y *= 1.0 - 0.09 * q.x * sin(own * 1.7 + 0.6);
	q /= radii;
	float r = length(q);
	if (r >= 1.0) {
		return vec4(0.0);
	}
	vec3 normal = normalize(vec3(q / radii, sqrt(max(1.0 - r * r, 0.0)) / 0.6));
	vec3 colour = mix(PEARL, WAX, 0.2 + 0.5 * smoothstep(-0.2, 0.9, q.x * 0.6 + q.y)) * 0.97;
	return vec4(skin(colour, normal, 0.3 + 0.7 * r * r, 1.25), 1.0);
}

// How thick a larva is at this place along it.
float round_at(float x, float rings) {
	float whole = THICKNESS * sqrt(max(1.0 - x * x, 0.0)) * (1.0 - TAPER * max(x, 0.0));
	float ring = abs(sin(3.14159 * RINGS * (x * 0.5 + 0.5)));
	return whole * (1.0 - rings * (1.0 - pow(ring, 0.55)));
}

vec4 hair(vec2 q, vec2 from, vec2 way, float reach) {
	vec2 along = way * reach;
	float share = clamp(dot(q - from, along) / dot(along, along), 0.0, 1.0);
	vec2 bent = from + along * share + vec2(-0.02, 0.0) * share * share;
	float off = distance(q, bent);
	return vec4(vec3(0.99, 0.95, 0.86), 0.7 * (1.0 - share * 0.55) * (1.0 - smoothstep(0.004, 0.014, off)));
}

vec4 larva(vec2 p, float age) {
	vec2 q = p * REACH;
	vec4 c = vec4(0.0);
	float rings = mix(0.035, 0.1, age);
	// Short, fine hairs, on those that are grown.
	if (age > 0.5) {
		for (int i = 0; i < 23; i++) {
			float x = -0.93 + float(i) * 0.079;
			float wide = round_at(x, 0.0);
			for (int side = -1; side <= 1; side += 2) {
				float s = float(side);
				vec2 way = normalize(vec2(x * 0.75 + 0.22 * sin(float(i) * 5.3 + s), s * max(1.0 - abs(x) * 0.55, 0.2)));
				c = over(c, hair(q, vec2(x, wide * 0.97 * s), way, 0.085 + 0.03 * sin(float(i) * 2.9 + s * 1.3)));
			}
		}
	}
	float wide = round_at(q.x, rings);
	if (abs(q.x) < 1.0 && abs(q.y) < wide) {
		float e = 0.012;
		float slope = (round_at(q.x + e, rings) - round_at(q.x - e, rings)) / (2.0 * e);
		float across = q.y / wide;
		float up = sqrt(max(1.0 - across * across, 0.0));
		vec3 normal = normalize(vec3(-slope, across, up));
		float ring = 1.0 - pow(abs(sin(3.14159 * RINGS * (q.x * 0.5 + 0.5))), 0.55);
		vec3 colour = mix(mix(PEARL, WAX, 0.45 + 0.4 * age), CREASE, ring * (0.2 + 0.26 * age));
		// It is not quite the same all over.
		colour *= 0.975 + 0.025 * sin(q.x * 23.0 + sin(q.y * 17.0) * 1.7);
		c = over(c, vec4(skin(colour, normal, clamp(1.05 - up * wide / THICKNESS, 0.0, 1.0), 0.75), 1.0));
	}
	// Its head is small, a little darker, and has two short jaws.
	vec2 h = (q - vec2(0.915, 0.0)) / vec2(0.115, 0.15);
	float r = length(h);
	for (int side = -1; side <= 1; side += 2) {
		vec2 jaw = (q - vec2(1.03, 0.045 * float(side))) / vec2(0.055, 0.026);
		if (length(jaw) < 1.0 && age > 0.5) {
			c = over(c, vec4(JAW * (0.8 + 0.5 * (1.0 - length(jaw))), 1.0));
		}
	}
	if (r < 1.0) {
		vec3 normal = normalize(vec3(h, sqrt(1.0 - r * r) + 0.05));
		c = over(c, vec4(skin(mix(WAX, HEAD, 0.35 + 0.4 * age), normal, 0.4, 0.7), 1.0));
	}
	return c;
}

// What it has eaten shows through its skin.
vec4 gut(vec2 p) {
	vec2 q = p * REACH;
	vec2 in_it = (q - vec2(-0.2, 0.03)) / vec2(0.64, 0.33 + 0.02 * sin(q.x * 21.0));
	float deep = 1.0 - length(in_it);
	return vec4(mix(GUT, GUT * 1.4, clamp(-q.y * 4.0, 0.0, 1.0)), 0.5 * smoothstep(0.0, 0.75, deep));
}

// --- The pupa: an ant already, with everything folded up against its body. A solid that light is sent through ---

float blob(vec3 p, vec3 middle, vec3 radii) {
	vec3 q = (p - middle) / radii;
	float k = length(q);
	return k < 1e-4 ? -min(radii.x, min(radii.y, radii.z)) : k * (k - 1.0) / length(q / radii);
}

float limb(vec3 p, vec3 from, vec3 to, float thick, float thin) {
	vec3 along = to - from;
	float share = clamp(dot(p - from, along) / dot(along, along), 0.0, 1.0);
	return length(p - from - along * share) - mix(thick, thin, share);
}

float melt(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float hind(vec3 p) {
	return blob(p, vec3(-0.53, 0.0, 0.0), vec3(0.45, 0.34, 0.33));
}

float front(vec3 p) {
	float d = blob(p, vec3(0.67, 0.05, 0.0), vec3(0.28, 0.255, 0.25));
	return melt(d, blob(p, vec3(0.85, 0.2, 0.05), vec3(0.11, 0.085, 0.13)), 0.05);
}

float middle(vec3 p) {
	float d = blob(p, vec3(0.16, -0.05, 0.0), vec3(0.25, 0.185, 0.18));
	d = melt(d, blob(p, vec3(0.33, -0.07, 0.0), vec3(0.17, 0.175, 0.17)), 0.05);
	d = melt(d, blob(p, vec3(-0.06, 0.02, 0.0), vec3(0.085, 0.12, 0.1)), 0.05);
	return melt(d, blob(p, vec3(-0.15, 0.05, 0.0), vec3(0.08, 0.1, 0.09)), 0.04);
}

float folded(vec3 p) {
	// One feeler along its face and down to the belly, and three legs, drawn up at the knees and laid back.
	float d = limb(p, vec3(0.7, -0.09, 0.23), vec3(0.57, 0.1, 0.26), 0.034, 0.032);
	d = min(d, limb(p, vec3(0.57, 0.1, 0.26), vec3(0.4, 0.27, 0.19), 0.034, 0.044));
	d = min(d, limb(p, vec3(0.36, 0.0, 0.15), vec3(0.4, 0.17, 0.23), 0.056, 0.046));
	d = min(d, limb(p, vec3(0.4, 0.17, 0.23), vec3(0.14, 0.27, 0.2), 0.044, 0.03));
	d = min(d, limb(p, vec3(0.2, 0.0, 0.16), vec3(0.24, 0.17, 0.25), 0.058, 0.046));
	d = min(d, limb(p, vec3(0.24, 0.17, 0.25), vec3(-0.12, 0.28, 0.25), 0.044, 0.028));
	d = min(d, limb(p, vec3(0.06, 0.0, 0.15), vec3(0.06, 0.17, 0.26), 0.058, 0.048));
	return min(d, limb(p, vec3(0.06, 0.17, 0.26), vec3(-0.42, 0.26, 0.31), 0.046, 0.028));
}

float solid(vec3 p) {
	float d = melt(hind(p), middle(p), 0.03);
	d = melt(d, front(p), 0.035);
	return melt(d, folded(p), 0.012);
}

vec4 pupa(vec2 at, int stage) {
	vec2 q = at * REACH;
	vec3 p = vec3(q, 0.75);
	float d = 1.0;
	for (int i = 0; i < 56; i++) {
		d = solid(p);
		if (d < 0.0015 || p.z < -0.6) {
			break;
		}
		p.z -= max(d * 0.85, 0.002);
	}
	if (d > 0.004) {
		return vec4(0.0);
	}
	vec2 e = vec2(0.004, 0.0);
	vec3 normal = normalize(vec3(solid(p + e.xyy) - solid(p - e.xyy), solid(p + e.yxy) - solid(p - e.yxy), solid(p + e.yyx) - solid(p - e.yyx)));
	// How much of the light gets into the folds, and whether anything stands in its way.
	float open = 0.35 + 0.65 * clamp(solid(p + normal * 0.09) / 0.09, 0.0, 1.0);
	vec3 light = normalize(LIGHT_FROM);
	float way = 0.03;
	float free = 1.0;
	for (int i = 0; i < 14; i++) {
		float near = solid(p + light * way);
		free = min(free, 0.35 + 7.0 * near / way * 0.65);
		way += clamp(near, 0.02, 0.08);
	}
	free = clamp(free, 0.35, 1.0);
	bool is_limb = folded(p) < min(min(hind(p), middle(p)), front(p)) + 0.004;
	bool is_hind = hind(p) < min(middle(p), front(p));
	bool is_front = front(p) < min(middle(p), hind(p));
	// First the eyes get dark, then the jaws and joints, then everything, the hind part last and then the darkest.
	vec3 colour = WAX;
	if (stage == 1) {
		colour = mix(WAX, vec3(0.96, 0.87, 0.68), is_front ? 0.6 : 0.25);
	} else if (stage == 2) {
		colour = is_hind ? vec3(0.95, 0.85, 0.63) : (is_front ? vec3(0.9, 0.69, 0.4) : vec3(0.93, 0.77, 0.5));
		colour = is_limb ? vec3(0.9, 0.7, 0.42) : colour;
	} else if (stage == 3) {
		// As an ant is that has just come out of it. It only gets dark after that.
		colour = is_hind ? vec3(0.74, 0.47, 0.24) : (is_front ? vec3(0.68, 0.4, 0.18) : vec3(0.72, 0.44, 0.21));
		colour = is_limb ? vec3(0.66, 0.38, 0.17) : colour;
	}
	float jaw = 1.0 - smoothstep(0.02, 0.07, front(p) < 0.003 && !is_limb ? distance(q, vec2(0.9, 0.24)) : 1.0);
	colour = mix(colour, stage < 2 ? vec3(0.72, 0.45, 0.2) : colour * 0.6, jaw * (stage == 0 ? 0.25 : 0.8));
	// Faint rings on its hind part.
	if (is_hind && !is_limb) {
		colour *= 1.0 - 0.13 * smoothstep(0.86, 1.0, sin((p.x + 0.35 * p.y * p.y) * 27.0));
	}
	float see_through = stage < 2 ? 0.75 : (stage == 2 ? 0.6 : 0.35);
	vec3 seen = skin(colour, normal, see_through * (0.35 + 0.65 * (1.0 - normal.z)), stage == 3 ? 0.6 : 0.5);
	seen = mix(seen * vec3(0.78, 0.68, 0.56), seen, open) * mix(vec3(0.8, 0.74, 0.68), vec3(1.0), free);
	vec2 eye = (q - vec2(0.755, 0.0)) / vec2(0.052, 0.068);
	if (is_front && !is_limb && length(eye) < 1.0) {
		vec3 dark = stage == 0 ? vec3(0.8, 0.7, 0.6) : vec3(0.05, 0.04, 0.045);
		seen = mix(dark, seen, smoothstep(0.75, 1.0, length(eye))) + vec3(0.8) * (1.0 - smoothstep(0.1, 0.32, length(eye - vec2(-0.3, -0.4)))) * (stage == 0 ? 0.2 : 0.75);
	}
	return vec4(clamp(seen, vec3(0.0), vec3(1.0)), 1.0);
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = fract(UV * ACROSS) * 2.0 - 1.0;
	int which = int(cell.x + cell.y * ACROSS);
	vec4 seen = vec4(0.0);
	if (which < 4) {
		seen = egg(p, float(which));
	} else if (which == 4) {
		seen = larva(p, 0.0);
	} else if (which == 5) {
		seen = larva(p, 1.0);
	} else if (which == 6) {
		seen = gut(p);
	} else if (which >= 8 && which < 12) {
		seen = pupa(p, which - 8);
	}
	// Beside it there is nothing to be seen, but that has a colour as well: it gets into the edge when the picture is made smaller.
	vec3 beside = which == 11 ? vec3(0.45, 0.27, 0.13) : (which == 10 ? vec3(0.66, 0.5, 0.29) : (which == 6 ? GUT : WAX * 0.72));
	COLOR = vec4(mix(beside, seen.rgb, step(0.001, seen.a)), seen.a);
}
