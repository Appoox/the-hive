// tools/plant_pictures.gdshader
// Draws the parts of all kinds of plants (Plant, DESIGN.md §10.8) for tools/draw_art.gd: leaves, blades and blossoms. The game only
// uses the picture that comes of it (PlantPictures).
//
// Leaves are not in colour. Red says how light a place on them is, and green and blue which way it faces, across the leaf. So the game
// can colour one for every season, and light it from the upper left whichever way round it lies (plant.gdshader). Each has its stalk on
// the left and its tip on the right. Blossoms are in colour, and lit already.
shader_type canvas_item;

const vec3 LIGHT_FROM = vec3(-0.5, -0.62, 0.6);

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

vec2 turned(vec2 p, float by) {
	return vec2(p.x * cos(by) + p.y * sin(by), -p.x * sin(by) + p.y * cos(by));
}

// From 0 up to 1 and back, once for every 1.
float tooth(float at) {
	return 1.0 - abs(fract(at) * 2.0 - 1.0);
}

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

vec4 told(float value, vec2 facing, float cover) {
	return vec4(clamp(value, 0.0, 1.0), clamp(facing * 0.5 + 0.5, 0.0, 1.0), clamp(cover, 0.0, 1.0));
}

// The blade of a leaf: `inside` is how far in from its edge a place is. Veins leave the middle one at every `apart`, and lean toward the
// tip by `lean`. Between them the blade bulges, by so much, and both halves fall away from the middle.
vec4 blade(vec2 p, float inside, float soft, float apart, float lean, float bulge, float thick, float own) {
	float side = p.y < 0.0 ? -1.0 : 1.0;
	float out_from = abs(p.y);
	float along = p.x - lean * out_from - 0.16 * out_from * out_from + (rough(p * 2.3 + own * 11.0) - 0.5) * 0.07;
	float k = along / apart + own;
	float between = fract(k);
	float from_vein = min(between, 1.0 - between) * apart / sqrt(1.0 + lean * lean);
	vec2 across_veins = normalize(vec2(1.0, -lean * side));
	vec2 facing = across_veins * (between * 2.0 - 1.0) * bulge;
	facing.y += side * (0.2 + 0.16 * smoothstep(0.0, 0.5, out_from));
	facing.x += 0.3 * smoothstep(0.1, 1.0, p.x);
	facing += (vec2(rough(p * 9.0 + own * 30.0), rough(p * 9.0 + 41.0 + own * 7.0)) - 0.5) * 0.34;
	float value = 0.66 + 0.12 * (rough(p * 5.0 + own * 3.0) - 0.5) + 0.05 * sin(between * PI);
	// The finest veins, as a net.
	value -= 0.035 * smoothstep(0.35, 0.0, abs(value_noise(p * 24.0 + own * 9.0) - 0.5) * 2.0);
	float fine = thick * mix(1.0, 0.3, smoothstep(0.0, 0.6, out_from));
	value = mix(value, 0.93, 0.8 * (1.0 - smoothstep(fine, fine + 0.012, from_vein)));
	value = mix(value, 0.98, 1.0 - smoothstep(thick * 1.5 * (1.0 - 0.6 * smoothstep(-0.6, 1.0, p.x)), thick * 1.5 + 0.012, out_from));
	value *= 0.62 + 0.38 * smoothstep(0.0, 0.03, inside);
	return told(value, facing, smoothstep(-soft, soft, inside));
}

vec4 stalk(vec2 p, float to, float half_width, float soft) {
	float across = p.y / half_width;
	float cover = (1.0 - smoothstep(half_width - soft, half_width + soft, abs(p.y))) * (1.0 - smoothstep(to, to + 0.02, p.x));
	return told(0.86, vec2(0.0, clamp(across, -1.0, 1.0) * 0.7), cover);
}

vec4 sunflower_leaf(vec2 p, float own, float soft) {
	vec2 q = p - vec2(-0.4, 0.0);
	float a = abs(atan(q.y * (1.0 + 0.1 * sin(own * 7.0)), q.x)) / PI;
	// A heart with a long point: nearly straight from its widest place to the tip.
	float straight = 0.94 / (0.68 * cos(a * PI) + 1.24 * sin(a * PI)) * (1.0 + 0.09 * sin(min(a * 2.4, 1.0) * PI));
	float far = mix(straight, 0.71, smoothstep(0.36, 0.47, a));
	far *= mix(1.0, 0.8, smoothstep(0.55, 0.78, a));
	far -= 0.44 * smoothstep(0.83, 1.0, a);
	far += 0.024 * (tooth(a * 19.0 + own * 3.0) - 0.5) * smoothstep(0.015, 0.06, a) + 0.03 * (rough(vec2(a * 9.0, own * 20.0 + step(0.0, p.y) * 5.0)) - 0.5);
	return over(stalk(p, -0.5, 0.034, soft), blade(p, far - length(q), soft, 0.215, 0.72, 0.34, 0.013, own));
}

vec4 hazel_leaf(vec2 p, float own, float soft) {
	vec2 q = p - vec2(0.02, 0.0);
	float a = abs(atan(q.y, q.x)) / PI;
	float far = 0.72 + 0.26 * pow(max(1.0 - a * 3.4, 0.0), 1.7) + 0.05 * sin(a * PI);
	far -= 0.12 * smoothstep(0.88, 1.0, a);
	far += 0.034 * (tooth(a * 17.0 + own) - 0.5) + 0.018 * (tooth(a * 47.0) - 0.5) + 0.03 * (rough(vec2(a * 8.0, own * 20.0 + step(0.0, p.y) * 5.0)) - 0.5);
	return over(stalk(p, -0.55, 0.03, soft), blade(p, far - length(q), soft, 0.19, 0.5, 0.52, 0.012, own));
}

vec4 blueberry_leaf(vec2 p, float own, float soft) {
	float s = clamp((p.x + 0.84) / 1.82, 0.0, 1.0);
	float half_width = 0.47 * pow(sin(PI * pow(s, 0.86)), 0.8);
	float inside = p.x < -0.84 || p.x > 0.98 ? -1.0 : (half_width - abs(p.y)) * 0.85;
	return over(stalk(p, -0.7, 0.035, soft), blade(p, inside, soft, 0.24, 0.95, 0.2, 0.016, own));
}

// Four times as long as it is high, with p.y still from -1 to 1. It is folded along its middle, and bends to one side.
vec4 grass_blade(vec2 p, float own, float soft) {
	float s = clamp((p.x + 1.0) / 2.0, 0.0, 1.0);
	float y = p.y - (own - 0.5) * 1.1 * s * s * (1.0 - 0.35 * s);
	float half_width = 0.42 * pow(max(1.0 - pow(s, 2.1), 0.0), 0.8) * (0.55 + 0.45 * smoothstep(0.0, 0.35, s));
	float across = y / max(half_width, 0.01);
	float value = 0.72 + 0.1 * (rough(vec2(p.x * 3.0, across * 9.0 + own * 40.0)) - 0.5) + 0.12 * (1.0 - smoothstep(0.0, 0.16, abs(across)));
	value *= 0.7 + 0.3 * smoothstep(1.0, 0.72, abs(across));
	vec2 facing = vec2(0.32 * smoothstep(0.3, 1.0, s), sign(across) * 0.42 * smoothstep(0.0, 0.2, abs(across)));
	return told(value, facing, (1.0 - smoothstep(1.0 - soft * 4.0 / max(half_width, 0.05), 1.0, abs(across))) * (1.0 - smoothstep(0.985, 1.0, s)));
}

// An ear of grass on its stalk, with grains on both sides, and a bristle on each.
vec4 grass_ear(vec2 p, float own, float soft) {
	vec2 q = vec2(p.x, p.y * 0.25);
	float bent = 0.05 * (q.x + 1.0) * (q.x + 1.0) * 0.25;
	q.y -= bent;
	vec4 seen = told(0.78, vec2(0.0, clamp(q.y / 0.012, -1.0, 1.0) * 0.6), (1.0 - smoothstep(0.011, 0.011 + soft, abs(q.y))) * (1.0 - smoothstep(0.86, 0.9, q.x)));
	for (int i = 0; i < 17; i++) {
		float side = i % 2 == 0 ? 1.0 : -1.0;
		float at = -0.02 + float(i) * 0.052;
		float size = 0.072 * (1.0 - 0.45 * abs(float(i) - 7.0) / 9.0);
		vec2 r = turned(q - vec2(at, side * size * 0.42), side * 0.42);
		float bristle = abs(r.y) - 0.004;
		seen = over(seen, told(0.9, vec2(0.0), (1.0 - smoothstep(0.0, soft, bristle)) * step(0.0, r.x) * (1.0 - smoothstep(size * 2.0, size * 2.6, r.x)) * 0.8));
		vec2 e = r / vec2(size, size * 0.42);
		float inside = 1.0 - length(e);
		seen = over(seen, told((0.62 + 0.3 * hash(vec2(float(i), own))) * (0.6 + 0.4 * smoothstep(0.0, 0.35, inside)), e * 0.75, smoothstep(-soft * 9.0, soft * 9.0, inside)));
	}
	return seen;
}

// The green, frilled cup that a hazelnut sits in.
vec4 husk(vec2 p, float own, float soft) {
	float way = atan(p.y, p.x);
	float far = 0.76 + 0.15 * (tooth(way / TAU * 9.0 + 0.4 * sin(way * 3.0)) - 0.4) + 0.08 * (rough(vec2(way * 3.0, own)) - 0.5);
	float at = length(p) / far;
	float lines = tooth(way / TAU * 27.0 + rough(p * 3.0) * 0.6);
	return told((0.6 + 0.26 * lines) * (0.5 + 0.5 * smoothstep(0.3, 0.7, at)) * (0.6 + 0.4 * smoothstep(1.0, 0.92, at)), p * 0.7, smoothstep(far + soft, far - soft, length(p)));
}

vec3 lit(vec3 of, vec2 up, float gloss) {
	vec3 light = normalize(LIGHT_FROM);
	vec3 normal = normalize(vec3(up, sqrt(max(1.0 - dot(up, up), 0.03))));
	return of * (0.46 + 0.72 * max(dot(normal, light), 0.0)) + vec3(pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 30.0) * gloss);
}

// One petal: from the disc's edge outward, this way round. `dry` lets it wither.
vec4 petal(vec2 p, float way, float from, float far, float wide, vec3 of, float dry, float own, float soft) {
	vec2 q = turned(p, way + dry * 0.5 * (hash(vec2(own, 5.0)) - 0.5));
	float s = (q.x - from) / (far - from);
	if (s < 0.0 || s > 1.0) {
		return vec4(0.0);
	}
	float half_width = wide * pow(sin(PI * pow(s, 0.72)), 0.8) * (1.0 - 0.45 * dry);
	float across = (q.y - 0.02 * sin(s * 4.0 + own * 9.0) * (1.0 + dry * 2.0)) / max(half_width, 0.001);
	vec3 seen = of * (0.72 + 0.34 * s) * (0.92 + 0.16 * tooth(across * 2.5 + own));
	seen *= 1.0 - 0.2 * (1.0 - smoothstep(0.0, 0.12, abs(across)));
	vec2 up = turned(vec2(0.35 * (s - 0.35), clamp(across, -1.0, 1.0) * 0.55), -way);
	return vec4(lit(seen, up, 0.05) * (0.7 + 0.3 * smoothstep(1.0, 0.7, abs(across))), 1.0 - smoothstep(1.0 - soft / max(half_width, 0.01), 1.0, abs(across)));
}

// The many small flowers in the middle, as a sunflower has them: each one golden angle further round than the last.
vec3 florets(vec2 p, float radius, float ripe) {
	float at = length(p) / radius;
	vec3 seen = mix(vec3(0.17, 0.1, 0.05), vec3(0.13, 0.08, 0.05), ripe);
	float nearest = 9.0;
	float which = 0.0;
	for (int n = 0; n < 380; n++) {
		float far = sqrt((float(n) + 0.5) / 380.0) * 0.975;
		vec2 off = p / radius - far * vec2(cos(float(n) * 2.399963), sin(float(n) * 2.399963));
		float d = dot(off, off);
		if (d < nearest) {
			nearest = d;
			which = float(n);
		}
	}
	float far = sqrt((which + 0.5) / 380.0);
	float away = sqrt(nearest) * sqrt(380.0);
	vec3 fresh = mix(vec3(0.6, 0.58, 0.24), vec3(0.5, 0.29, 0.1), smoothstep(0.3, 0.62, far));
	fresh = mix(fresh, vec3(0.78, 0.52, 0.14), smoothstep(0.72, 0.95, far) * 0.8);
	vec3 old = mix(vec3(0.42, 0.34, 0.2), vec3(0.3, 0.2, 0.11), smoothstep(0.2, 0.7, far));
	vec3 of = mix(fresh, old, ripe) * (0.8 + 0.4 * hash(vec2(which, 3.0)));
	seen = mix(seen, of, 1.0 - smoothstep(0.34, 0.62, away));
	// The disc is a shallow dome.
	return lit(seen, p / radius * 0.5, 0.0) * (0.75 + 0.35 * smoothstep(1.0, 0.8, at));
}

vec4 sunflower(vec2 p, float ripe, float soft) {
	const float DISC = 0.5;
	vec4 seen = vec4(0.0);
	// The green leaves right behind the petals.
	for (int i = 0; i < 24; i++) {
		float own = hash(vec2(float(i), 11.0 + ripe));
		seen = over(seen, petal(p, float(i) * TAU / 24.0 + 0.13, DISC * 0.8, DISC + 0.2 + 0.09 * own, 0.075, mix(vec3(0.33, 0.47, 0.2), vec3(0.47, 0.43, 0.23), ripe), 0.0, own, soft));
	}
	for (int row = 0; row < 2; row++) {
		for (int i = 0; i < 21; i++) {
			float own = hash(vec2(float(i), float(row) + ripe * 7.0));
			if (ripe > 0.5 && own < 0.45) {
				continue; // Many have fallen off.
			}
			float far = mix(0.99 - 0.1 * float(row) - 0.11 * own, 0.86 - 0.2 * own, ripe);
			vec3 of = mix(row == 0 ? vec3(0.9, 0.58, 0.1) : vec3(1.0, 0.78, 0.17), vec3(0.62, 0.42, 0.18), ripe);
			seen = over(seen, petal(p, (float(i) + 0.5 * float(row)) * TAU / 21.0 + 0.05 * (own - 0.5), DISC * 0.88, far, 0.085, of, ripe, own, soft));
		}
	}
	float at = length(p);
	seen.rgb *= mix(1.0, 0.72, (1.0 - smoothstep(DISC, DISC + 0.1, at)) * seen.a);
	return over(seen, vec4(florets(p, DISC, ripe), 1.0 - smoothstep(DISC - soft, DISC + soft, at)));
}

// Blueberries have small white bells.
vec4 bell(vec2 p, float own, float soft) {
	float way = atan(p.y, p.x);
	float far = 0.62 + 0.07 * cos(way * 5.0 + own * 6.0);
	vec3 of = mix(vec3(0.97, 0.95, 0.93), vec3(0.93, 0.74, 0.78), smoothstep(0.35, 0.95, length(p) / far));
	of *= 0.93 + 0.07 * cos(way * 5.0 + own * 6.0);
	vec4 seen = vec4(lit(of, p / far * 0.8, 0.25), smoothstep(far + soft, far - soft, length(p)));
	return over(seen, vec4(0.45, 0.4, 0.3, 1.0 - smoothstep(0.13 - soft, 0.13 + soft, length(p - vec2(0.08, 0.1)))));
}

// The same leaf part, turned back into the picture that it is a part of.
vec4 faced(vec4 seen, float by) {
	vec2 facing = seen.gb * 2.0 - 1.0;
	return vec4(seen.r, vec2(facing.x * cos(by) - facing.y * sin(by), facing.x * sin(by) + facing.y * cos(by)) * 0.5 + 0.5, seen.a);
}

// One part of a leaf that has several: it begins `at` a place and points `way`. It is widest where `point` says, with so many teeth.
vec4 leaflet(vec2 p, vec2 at, float way, float size, float wide, float point, float teeth, float deep, float own, float soft) {
	vec2 q = turned(p - at, way) / size;
	if (q.x < 0.0 || q.x > 1.0) {
		return vec4(0.0);
	}
	float half_width = wide * pow(sin(PI * pow(q.x, point)), 0.72);
	half_width += deep * (tooth(q.x * teeth + own) - 0.5) * smoothstep(0.0, 0.2, q.x) * smoothstep(1.0, 0.93, q.x);
	return faced(blade(vec2(q.x * 2.0 - 1.0, q.y * 2.0), (half_width - abs(q.y)) * 1.7, soft * 2.0 / size, 0.24, 0.62, 0.42, 0.016, own), way);
}

vec4 strawberry_leaf(vec2 p, float soft) {
	vec4 seen = stalk(p, -0.05, 0.03, soft);
	seen = over(seen, leaflet(p, vec2(-0.1, 0.0), 1.5, 0.9, 0.37, 1.3, 8.0, 0.075, 0.2, soft));
	seen = over(seen, leaflet(p, vec2(-0.1, 0.0), -1.5, 0.9, 0.37, 1.3, 8.0, 0.075, 0.6, soft));
	return over(seen, leaflet(p, vec2(-0.06, 0.0), 0.0, 1.03, 0.37, 1.35, 9.0, 0.075, 0.4, soft));
}

vec4 raspberry_leaf(vec2 p, float soft) {
	vec4 seen = stalk(p, 0.3, 0.022, soft);
	for (int i = 0; i < 2; i++) {
		float at = -0.56 + 0.38 * float(i);
		for (int side = 0; side < 2; side++) {
			float way = (side == 0 ? 1.0 : -1.0) * (1.12 - 0.1 * float(i));
			seen = over(seen, leaflet(p, vec2(at, 0.0), way, 0.62 + 0.12 * float(i), 0.27, 0.85, 11.0, 0.07, 0.17 + 0.3 * float(i) + 0.5 * float(side), soft));
		}
	}
	return over(seen, leaflet(p, vec2(0.12, 0.0), 0.0, 0.86, 0.33, 0.85, 12.0, 0.07, 0.35, soft));
}

vec4 violet_leaf(vec2 p, float soft) {
	vec2 q = p - vec2(0.0, 0.0);
	float a = abs(atan(q.y, q.x)) / PI;
	float far = 0.74 + 0.2 * pow(max(1.0 - a * 3.0, 0.0), 1.6) + 0.06 * sin(a * PI);
	far *= mix(1.0, 0.92, smoothstep(0.55, 0.75, a));
	far -= 0.5 * smoothstep(0.84, 1.0, a);
	far += 0.02 * abs(sin(a * PI * 21.0));
	return over(stalk(p, -0.2, 0.034, soft), blade(p, far - length(q), soft, 0.26, 0.85, 0.36, 0.013, 0.4));
}

// Three round parts, each with a pale mark across.
vec4 clover_leaf(vec2 p, float soft) {
	vec4 seen = stalk(p, 0.0, 0.028, soft);
	for (int i = 0; i < 3; i++) {
		float way = float(i) * TAU / 3.0 + (i == 0 ? 0.0 : 0.08);
		vec2 q = turned(p, way);
		vec2 e = (q - vec2(0.52, 0.0)) / vec2(0.47, 0.42);
		// The tip of each is a little hollow.
		float inside = (1.0 - length(e) - 0.16 * smoothstep(0.5, 1.0, e.x) * (1.0 - smoothstep(0.0, 0.4, abs(e.y)))) * 0.42;
		vec4 part = blade(vec2(e.x, e.y), inside, soft, 0.2, 0.7, 0.2, 0.012, 0.3 + 0.2 * float(i));
		float mark = abs(length(q - vec2(0.12, 0.0)) - 0.42 - 0.1 * abs(e.y));
		part.r = mix(part.r, 0.98, 0.62 * (1.0 - smoothstep(0.03, 0.085, mark)));
		seen = over(seen, faced(part, way));
	}
	return seen;
}

// From here on twice as long as high, with p.y still from -1 to 1.
// Jagged, with teeth that point back to where it grows from, and a wide end.
vec4 dandelion_leaf(vec2 p, float soft) {
	vec2 q = vec2(p.x, p.y * 0.5);
	float s = clamp((q.x + 0.98) / 1.96, 0.0, 1.0);
	float at = s * 6.6;
	float back = fract(at);
	float wide = 0.06 + 0.33 * pow(s, 0.8);
	float half_width = mix(wide * (0.16 + 0.9 * pow(back, 1.4)), 0.4 * pow(max((1.0 - s) / 0.25, 0.0), 0.75), smoothstep(0.7, 0.78, s));
	half_width = max(half_width, 0.03);
	// The teeth on one side are not across from those on the other.
	float other = fract(at + 0.42);
	half_width = p.y < 0.0 ? half_width : mix(max(wide * (0.16 + 0.9 * pow(other, 1.4)), 0.03), half_width, smoothstep(0.7, 0.78, s));
	return blade(vec2(q.x, q.y * 1.1), (half_width - abs(q.y)) * 0.6, soft * 0.7, 0.3, 0.9, 0.2, 0.022, 0.5);
}

// Like a feather: narrow lobes on both sides of a thin middle.
vec4 poppy_leaf(vec2 p, float soft) {
	vec2 q = vec2(p.x, p.y * 0.5);
	float near = abs(q.y) - 0.03 * (1.0 - 0.5 * smoothstep(-1.0, 1.0, q.x));
	near = max(near, abs(q.x) - 0.96);
	vec2 facing = vec2(0.0, sign(q.y) * 0.3);
	for (int i = 0; i < 9; i++) {
		float s = (float(i) + 0.8) / 9.6;
		float side = i % 2 == 0 ? 1.0 : -1.0;
		for (int k = 0; k < 2; k++) {
			vec2 from = vec2(-0.86 + s * 1.74, 0.0);
			float far = 0.45 * pow(sin(PI * pow(s, 0.85)), 0.8) + 0.03;
			vec2 r = turned(q - from, side * (0.85 - 0.25 * s));
			float along = clamp(r.x, 0.0, far);
			float thick = 0.052 * (1.0 - 0.75 * along / far) + 0.012 * tooth(along * 14.0);
			float d = length(r - vec2(along, 0.0)) - thick;
			if (d < near) {
				near = d;
				facing = faced(vec4(0.0, vec2(0.15, clamp(r.y / thick, -1.0, 1.0) * 0.45) * 0.5 + 0.5, 1.0), side * (0.85 - 0.25 * s)).gb * 2.0 - 1.0;
			}
			side = -side;
		}
	}
	float value = 0.7 + 0.16 * (rough(q * 8.0) - 0.5) + 0.2 * (1.0 - smoothstep(0.0, 0.014, abs(q.y)));
	return told(value * (0.66 + 0.34 * smoothstep(0.0, -0.02, near)), facing, smoothstep(soft * 0.7, -soft * 0.7, near));
}

// Like a spoon.
vec4 daisy_leaf(vec2 p, float soft) {
	vec2 q = vec2(p.x, p.y * 0.5);
	float s = clamp((q.x + 0.98) / 1.96, 0.0, 1.0);
	float half_width = mix(0.045, 0.34 * pow(max(sin(PI * clamp((s - 0.3) / 0.7, 0.0, 1.0)), 0.0), 0.62), smoothstep(0.3, 0.58, s));
	half_width += 0.012 * abs(sin(s * 30.0)) * smoothstep(0.5, 0.7, s);
	return blade(vec2(q.x, q.y * 1.1), (max(half_width, s > 0.97 ? 0.0 : 0.045) - abs(q.y)) * 0.8, soft * 0.7, 0.3, 1.0, 0.16, 0.02, 0.35);
}

// Thick grains in rows, each with a long bristle.
vec4 wheat_ear(vec2 p, float soft) {
	vec2 q = vec2(p.x, p.y * 0.5);
	soft *= 0.7;
	vec4 seen = told(0.8, vec2(0.0, clamp(q.y / 0.018, -1.0, 1.0) * 0.6), (1.0 - smoothstep(0.018, 0.018 + soft, abs(q.y))) * (1.0 - smoothstep(0.6, 0.64, q.x)));
	for (int i = 0; i < 21; i++) {
		float side = float(i % 3) - 1.0;
		float at = -0.36 + float(i) * 0.047;
		float size = 0.115 * (1.0 - 0.4 * abs(float(i) - 9.0) / 12.0);
		vec2 r = turned(q - vec2(at, side * size * 0.52), side * 0.3);
		float bristle = abs(r.y - 0.02 * r.x) - 0.005;
		seen = over(seen, told(0.95, vec2(0.0), (1.0 - smoothstep(0.0, soft, bristle)) * step(0.0, r.x) * (1.0 - smoothstep(size * 2.6, size * 3.6, r.x)) * 0.75));
		vec2 e = r / vec2(size, size * 0.46);
		float inside = 1.0 - length(e);
		float crease = 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.14, abs(e.y)));
		seen = over(seen, told((0.66 + 0.24 * hash(vec2(float(i), 3.0))) * crease * (0.55 + 0.45 * smoothstep(0.0, 0.3, inside)), e * 0.72, smoothstep(-soft * 8.0, soft * 8.0, inside)));
	}
	return seen;
}

// --- More blossoms, all in colour ---

// Round petals: `far` from the middle at their tips, and so wide, as half an angle.
vec4 round_petal(vec2 p, float way, float from, float far, float wide, vec3 of, vec3 inner, float own, float soft) {
	vec2 q = turned(p, way);
	vec2 middle = vec2((from + far) * 0.5, 0.0);
	vec2 e = (q - middle) / vec2((far - from) * 0.5, wide);
	float edge = 1.0 + 0.05 * sin(atan(e.y, e.x) * 5.0 + own * 9.0);
	float inside = edge - length(e);
	vec3 seen = mix(inner, of, smoothstep(-0.9, -0.1, e.x)) * (0.93 + 0.07 * sin(e.y * 16.0 / max(1.2 + e.x, 0.4) + own * 3.0));
	vec2 up = turned(e * 0.42, -way);
	return vec4(lit(seen, up, 0.06) * (0.8 + 0.2 * smoothstep(0.0, 0.12, inside)), smoothstep(-soft * 2.0, soft * 2.0, inside));
}

// Little dots all over a round middle.
vec3 dotted(vec2 p, float radius, float count, vec3 low, vec3 high) {
	float nearest = 9.0;
	float which = 0.0;
	for (int n = 0; n < 90; n++) {
		if (float(n) >= count) {
			break;
		}
		vec2 off = p / radius - sqrt((float(n) + 0.5) / count) * 0.94 * vec2(cos(float(n) * 2.399963), sin(float(n) * 2.399963));
		if (dot(off, off) < nearest) {
			nearest = dot(off, off);
			which = float(n);
		}
	}
	vec3 seen = mix(high * (0.85 + 0.25 * hash(vec2(which, 5.0))), low, smoothstep(0.25, 0.62, sqrt(nearest * count)));
	return lit(seen, p / radius * 0.75, 0.05);
}

vec4 strawberry_blossom(vec2 p, float soft) {
	vec4 seen = vec4(0.0);
	for (int i = 0; i < 5; i++) {
		seen = over(seen, petal(p, (float(i) + 0.5) * TAU / 5.0, 0.2, 0.95, 0.13, vec3(0.42, 0.58, 0.24), 0.0, 0.3, soft));
	}
	for (int i = 0; i < 5; i++) {
		seen = over(seen, round_petal(p, float(i) * TAU / 5.0, 0.12, 0.92, 0.43, vec3(0.98, 0.98, 0.95), vec3(0.93, 0.93, 0.78), hash(vec2(float(i), 1.0)), soft));
	}
	return over(seen, vec4(dotted(p, 0.31, 34.0, vec3(0.62, 0.5, 0.1), vec3(0.96, 0.83, 0.25)), smoothstep(0.31 + soft, 0.31 - soft, length(p))));
}

vec4 violet(vec2 p, float soft) {
	const vec3 OF = vec3(0.47, 0.27, 0.74);
	const vec3 INNER = vec3(0.78, 0.7, 0.92);
	vec4 seen = round_petal(p, -2.05, 0.05, 0.92, 0.3, OF * 0.9, INNER * 0.8, 0.2, soft);
	seen = over(seen, round_petal(p, -1.1, 0.05, 0.92, 0.3, OF * 0.9, INNER * 0.8, 0.7, soft));
	seen = over(seen, round_petal(p, 2.9, 0.05, 0.94, 0.3, OF, INNER, 0.4, soft));
	seen = over(seen, round_petal(p, 0.24, 0.05, 0.94, 0.3, OF, INNER, 0.9, soft));
	vec4 lower = round_petal(p, 1.57, 0.02, 0.98, 0.4, OF * 1.08, vec3(0.95, 0.93, 0.98), 0.5, soft);
	vec2 q = turned(p, 1.57);
	float lines = smoothstep(0.55, 0.95, tooth(q.y * 9.0 / (0.6 + q.x))) * smoothstep(0.75, 0.3, q.x);
	lower.rgb = mix(lower.rgb, vec3(0.2, 0.08, 0.36), lines * 0.75);
	seen = over(seen, lower);
	return over(seen, vec4(lit(vec3(0.96, 0.62, 0.16), p * 3.0, 0.2), smoothstep(0.1 + soft, 0.1 - soft, length(p))));
}

vec4 dandelion(vec2 p, float soft) {
	vec4 seen = vec4(0.0);
	for (int row = 0; row < 4; row++) {
		float count = 34.0 - 6.0 * float(row);
		for (int i = 0; i < 34; i++) {
			if (float(i) >= count) {
				break;
			}
			float own = hash(vec2(float(i), float(row) + 20.0));
			float far = 0.97 - 0.2 * float(row) - 0.07 * own;
			seen = over(seen, petal(p, (float(i) + 0.37 * float(row)) * TAU / count, 0.0, far, 0.045, mix(vec3(1.0, 0.84, 0.1), vec3(1.0, 0.95, 0.3), own) * (0.95 + 0.06 * float(row)), 0.0, own, soft));
		}
	}
	return seen;
}

// Its seeds, ready to fly: a ball of fine white stars.
vec4 dandelion_clock(vec2 p, float soft) {
	float far = length(p) / 0.96;
	vec4 seen = vec4(vec3(0.97, 0.98, 1.0) * (0.9 - 0.12 * (p.x + p.y)), 0.5 * smoothstep(1.0, 0.8, far));
	for (int n = 0; n < 74; n++) {
		float out_from = sqrt((float(n) + 0.5) / 74.0) * 0.86;
		vec2 at = out_from * vec2(cos(float(n) * 2.399963), sin(float(n) * 2.399963));
		vec2 q = p - at;
		float star = length(q);
		if (star < 0.15) {
			float rays = smoothstep(0.5, 0.95, tooth(atan(q.y, q.x) / TAU * 11.0 + hash(vec2(float(n), 2.0))));
			float cover = (rays * 0.85 + 0.12) * smoothstep(0.15, 0.1, star);
			seen = over(seen, vec4(vec3(0.97, 0.98, 1.0) * (0.86 + 0.14 * (-at.x - at.y)), cover * 0.95));
		}
		float on = clamp(dot(p, at) / max(dot(at, at), 0.001), 0.0, 1.0);
		seen = over(seen, vec4(0.8, 0.78, 0.7, 0.3 * smoothstep(0.008 + soft, 0.008, length(p - at * on))));
	}
	return over(seen, vec4(lit(vec3(0.5, 0.38, 0.22), p * 6.0, 0.0), smoothstep(0.11 + soft, 0.11 - soft, length(p))));
}

vec4 clover_head(vec2 p, float soft) {
	vec4 seen = vec4(0.0);
	for (int n = 60; n >= 0; n--) {
		float out_from = sqrt((float(n) + 0.5) / 61.0) * 0.76;
		float way = float(n) * 2.399963;
		float own = hash(vec2(float(n), 8.0));
		vec3 of = mix(vec3(0.97, 0.95, 0.95), vec3(0.92, 0.62, 0.74), smoothstep(0.1, 0.85, out_from) * 0.75 + 0.2 * own);
		seen = over(seen, round_petal(p, way, max(out_from - 0.12, 0.0), out_from + 0.2, 0.085, of, vec3(0.8, 0.84, 0.66), own, soft));
	}
	return seen;
}

vec4 daisy(vec2 p, float soft) {
	vec4 seen = vec4(0.0);
	for (int row = 0; row < 2; row++) {
		for (int i = 0; i < 19; i++) {
			float own = hash(vec2(float(i), float(row) + 40.0));
			vec3 of = mix(vec3(0.99, 0.99, 0.98), vec3(0.98, 0.86, 0.9), 0.4 * own * float(1 - row));
			seen = over(seen, petal(p, (float(i) + 0.5 * float(row)) * TAU / 19.0 + 0.1 * (own - 0.5), 0.18, 0.96 - 0.12 * float(row) - 0.08 * own, 0.085, of * 1.12, 0.0, own, soft));
		}
	}
	return over(seen, vec4(dotted(p, 0.3, 60.0, vec3(0.75, 0.5, 0.06), vec3(1.0, 0.83, 0.2)), smoothstep(0.3 + soft, 0.3 - soft, length(p))));
}

vec4 poppy(vec2 p, float soft) {
	vec4 seen = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		float way = float(i % 2) * PI + (i < 2 ? 0.2 : 1.77);
		vec2 q = turned(p, way);
		vec2 e = (q - vec2(0.46, 0.0)) / vec2(0.52, i < 2 ? 0.72 : 0.64);
		float around = atan(e.y, e.x);
		float inside = 1.0 + 0.045 * sin(around * 9.0 + float(i) * 2.0) + 0.03 * sin(around * 23.0) - length(e);
		// Thin as paper, with folds that run to its middle.
		float folds = value_noise(vec2(atan(q.y, q.x + 0.12) * 9.0 + float(i) * 7.0, length(q) * 2.0)) - 0.5;
		vec3 of = vec3(0.88, 0.16, 0.09) * (1.0 + 0.5 * folds) * (0.88 + 0.2 * length(p));
		of = mix(of, vec3(0.1, 0.03, 0.06), smoothstep(0.34, 0.16, length(p)) * 0.85);
		seen = over(seen, vec4(lit(of, turned(e * 0.4 + vec2(0.0, folds * 0.7), -way), 0.05) * (0.75 + 0.25 * smoothstep(0.0, 0.1, inside)), smoothstep(-soft * 2.0, soft * 2.0, inside)));
	}
	for (int n = 0; n < 26; n++) {
		vec2 at = (0.17 + 0.07 * hash(vec2(float(n), 1.0))) * vec2(cos(float(n) * 0.85), sin(float(n) * 0.85));
		seen = over(seen, vec4(0.09, 0.05, 0.1, smoothstep(0.03 + soft, 0.03 - soft, length(p - at))));
	}
	vec3 pod = vec3(0.5, 0.56, 0.32) * (0.75 + 0.35 * tooth(atan(p.y, p.x) / TAU * 9.0));
	return over(seen, vec4(lit(pod, p * 5.0, 0.1), smoothstep(0.12 + soft, 0.12 - soft, length(p))));
}

vec4 poppy_pod(vec2 p, float soft) {
	float at = length(p) / 0.8;
	vec3 of = vec3(0.56, 0.58, 0.36) * (0.8 + 0.2 * tooth(atan(p.y, p.x) / TAU * 11.0));
	vec4 seen = vec4(lit(of, p / 0.8 * 0.92, 0.2), smoothstep(0.8 + soft, 0.8 - soft, length(p)));
	float star = 0.56 + 0.05 * cos(atan(p.y, p.x) * 11.0);
	vec3 crown = vec3(0.68, 0.62, 0.38) * (0.62 + 0.5 * tooth(atan(p.y, p.x) / TAU * 11.0));
	return over(seen, vec4(lit(crown, p * 0.3, 0.0) * (0.7 + 0.3 * smoothstep(star, star - 0.06, length(p))), smoothstep(star + soft, star - soft, length(p))));
}

// The lower half of the picture: eight small cells across. In the second row four of them are two wide, and in the third two.
void small_ones(vec2 uv, float soft, out vec4 seen) {
	vec2 cell = floor(vec2(uv.x * 8.0, uv.y * 8.0));
	vec2 p = (vec2(uv.x * 8.0, uv.y * 8.0) - cell) * 2.0 - 1.0;
	int row = int(cell.y + 0.5) - 4;
	int column = int(cell.x + 0.5);
	seen = vec4(0.0);
	if (row == 0) {
		p *= 1.04;
		seen = column == 0 ? strawberry_leaf(p, soft) : column == 1 ? strawberry_blossom(p, soft) : column == 2 ? raspberry_leaf(p, soft) : column == 3 ? violet_leaf(p, soft)
			: column == 4 ? violet(p, soft) : column == 5 ? clover_leaf(p, soft) : column == 6 ? clover_head(p, soft) : daisy(p, soft);
	} else if (row == 1 || row == 2) {
		float half_way = floor(cell.x / 2.0);
		vec2 q = vec2((uv.x * 4.0 - half_way) * 2.0 - 1.0, p.y) * 1.04;
		if (row == 1 && column < 4) {
			seen = column < 2 ? dandelion_leaf(q, soft) : poppy_leaf(q, soft);
		} else if (row == 1) {
			p *= 1.04;
			seen = column == 4 ? dandelion(p, soft) : column == 5 ? dandelion_clock(p, soft) : column == 6 ? poppy(p, soft) : poppy_pod(p, soft);
		} else if (column < 4) {
			seen = column < 2 ? daisy_leaf(q, soft) : wheat_ear(q, soft);
		}
	}
}

// The upper half: four large cells across.
void large_ones(vec2 at, float soft, out vec4 seen) {
	vec2 cell = min(floor(at), vec2(3.0, 1.0));
	vec2 p = (at - cell) * 2.0 - 1.0;
	p *= 1.02;
	int which = int(cell.x + cell.y * 4.0 + 0.5);
	seen = vec4(0.0);
	if (which == 0) {
		seen = sunflower_leaf(p, 0.2, soft);
	} else if (which == 1) {
		seen = sunflower_leaf(p, 0.71, soft);
	} else if (which == 2) {
		seen = sunflower(p, 0.0, soft);
	} else if (which == 3) {
		seen = sunflower(p, 1.0, soft);
	} else if (which == 4) {
		seen = hazel_leaf(p, 0.25, soft);
	} else if (which == 5) {
		seen = hazel_leaf(p, 0.8, soft);
	} else if (which == 6) {
		vec2 half_cell = step(vec2(0.0), p);
		vec2 q = (p - (half_cell - 0.5)) * 2.0;
		int part = int(half_cell.x + half_cell.y * 2.0 + 0.5);
		q *= 1.03;
		seen = part == 0 ? blueberry_leaf(q, 0.3, soft * 2.0) : part == 1 ? blueberry_leaf(q, 0.77, soft * 2.0) : part == 2 ? husk(q, 0.4, soft * 2.0) : bell(q, 0.2, soft * 2.0);
	} else {
		float row = clamp(floor((p.y / 1.02 + 1.0) * 2.0), 0.0, 3.0);
		vec2 q = vec2(p.x, ((p.y / 1.02 + 1.0) * 2.0 - row) * 2.0 - 1.0);
		q.y *= 1.04;
		seen = row > 2.5 ? grass_ear(q, 0.3, soft) : grass_blade(q, 0.15 + row * 0.35, soft);
	}
}


void fragment() {
	float step_x = fwidth(UV.x);
	vec4 seen = vec4(0.0);
	if (UV.y >= 0.5) {
		small_ones(UV, step_x * 8.0 * 2.0 * 1.2, seen);
	} else {
		large_ones(UV * 4.0, step_x * 4.0 * 2.0 * 1.2, seen);
	}
	COLOR = seen;
}
