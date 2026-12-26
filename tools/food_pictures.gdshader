// tools/food_pictures.gdshader
// Draws the pictures of all kinds of food (Crumb.Kind, DESIGN.md §8.8) for tools/draw_art.gd: one row for each
// kind, and four different ones of it side by side. The game only uses the picture that comes of it.
//
// UV runs over all of them. Lit from the upper left, as everything in the game.
shader_type canvas_item;

const float ACROSS = 4.0;
const float DOWN = 11.0;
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

// How far a place is from the nearest pore, and which one that is.
vec2 pores(vec2 p) {
	vec2 best = vec2(9.0, 0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = floor(p) + vec2(float(x), float(y));
			vec2 at = cell + vec2(hash(cell), hash(cell + 31.7));
			float off = length(p - at);
			if (off < best.x) {
				best = vec2(off, hash(cell + 77.1));
			}
		}
	}
	return best;
}

// Its colour in the light, for a surface that faces `up` as seen flat.
vec3 lit(vec3 of, vec2 up, float gloss, vec3 light) {
	vec3 normal = normalize(vec3(up, sqrt(max(1.0 - dot(up, up), 0.03))));
	float falls = max(dot(normal, light), 0.0);
	float shine = pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 34.0) * gloss;
	return of * (0.42 + 0.8 * falls) + vec3(shine);
}

// The dark line round everything, and how much of the picture this covers. `inside` is how far in from the
// edge it is, in units of the picture.
vec4 edged(vec3 colour, float inside, float soft) {
	return vec4(colour * (0.42 + 0.58 * smoothstep(0.0, 0.085, inside)), smoothstep(-soft, soft, inside));
}

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

vec4 grass_seed(vec2 p, float own, float soft, vec3 light) {
	// The husk ends in a fine bristle.
	float bent = 0.05 * sin(own * 9.0);
	float bristle = abs(p.y - bent * (p.x - 0.5) * 3.0) - 0.022 * (1.0 - smoothstep(0.55, 1.0, p.x));
	vec4 seen = vec4(0.62, 0.49, 0.27, p.x > 0.45 && p.x < 0.98 ? 1.0 - smoothstep(0.0, soft * 2.0, bristle) : 0.0);
	float x = (p.x + 0.12) / 0.8;
	float half_width = 0.27 * pow(max(1.0 - x * x, 0.0), 0.72) * (1.0 - 0.16 * x);
	float across = p.y / max(half_width, 0.001);
	vec3 of = mix(vec3(0.86, 0.72, 0.42), vec3(0.74, 0.6, 0.34), hash(vec2(own, 3.0)));
	of *= 0.9 + 0.2 * rough(vec2(p.x * 5.0, p.y * 26.0) + own * 40.0);
	// Two husks: the upper one covers most of the other, and its rim shows.
	float rim = abs(across + 0.42 - 0.2 * x * x) - 0.05;
	of *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.14, rim));
	of *= across < -0.42 + 0.2 * x * x ? 0.82 : 1.0;
	of *= 1.0 - 0.12 * smoothstep(0.75, 1.0, abs(fract(across * 2.6 + 0.5) * 2.0 - 1.0));
	vec3 colour = lit(of, vec2(0.45 * x * abs(x), across * 0.9), 0.12, light);
	return over(seen, edged(colour, abs(x) < 0.995 ? half_width - abs(p.y) : -1.0, soft));
}

vec4 sunflower_seed(vec2 p, float own, float soft, vec3 light) {
	float t = clamp((p.x + 0.86) / 1.7, 0.0, 1.0);
	float half_width = 0.47 * pow(t, 0.62) * sqrt(max(1.0 - pow(t, 5.0), 0.0));
	float across = p.y / max(half_width, 0.001);
	float wavy = across + 0.05 * sin(p.x * 7.0 + own * 20.0);
	float stripe = smoothstep(0.1, 0.42, abs(fract(wavy * 1.55 + 0.27 + own * 0.12) - 0.5) * 2.0 - 0.28 + 0.12 * rough(p * vec2(5.0, 11.0) + own * 9.0));
	vec3 of = mix(vec3(0.93, 0.9, 0.82), vec3(0.15, 0.14, 0.15), stripe);
	of *= 0.9 + 0.2 * rough(vec2(p.x * 6.0, p.y * 30.0) + own * 11.0);
	vec3 colour = lit(of, vec2((t - 0.55) * 0.7, across * 0.85), 0.35, light);
	return edged(colour, t < 0.998 ? min(half_width - abs(p.y), (p.x + 0.86) * 0.8) : -1.0, soft);
}

vec4 nut(vec2 p, float own, float soft, vec3 light) {
	// A hazelnut, its tip to the right, and pale where it sat in its husk.
	float way = atan(p.y, p.x);
	float radius = 0.74 + 0.1 * pow(max(cos(way), 0.0), 9.0) - 0.05 * pow(abs(sin(way)), 2.0);
	float out_from = length(p) / radius;
	vec2 up = p / radius;
	vec3 of = mix(vec3(0.68, 0.4, 0.18), vec3(0.56, 0.3, 0.13), hash(vec2(own, 8.0)));
	// Fine lines run from the pale end to the tip.
	float round_it = asin(clamp(up.y / max(sqrt(max(1.0 - up.x * up.x, 0.0)), 0.05), -1.0, 1.0));
	of *= 0.84 + 0.26 * value_noise(vec2(round_it * 9.0 + own * 30.0, p.x * 1.5));
	of *= 1.0 + 0.16 * smoothstep(0.55, 0.95, up.x);
	float cap = -0.42 + 0.07 * sin(up.y * 9.0 + own * 12.0) + 0.05 * value_noise(p * 9.0);
	float pale = 1.0 - smoothstep(cap - 0.03, cap + 0.03, up.x);
	of = mix(of, vec3(0.83, 0.68, 0.46) * (0.82 + 0.3 * rough(p * 13.0 + own * 5.0)), pale);
	of *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.06, abs(up.x - cap)));
	vec3 colour = lit(of, up * 0.94, 0.5 * (1.0 - pale), light);
	return edged(colour, (1.0 - out_from) * radius, soft);
}

vec4 berry(vec2 p, float own, float soft, vec3 light) {
	// A blueberry, with its little crown and the pale bloom that lies on it.
	float radius = 0.78 + 0.02 * sin(atan(p.y, p.x) * 3.0 + own * 20.0);
	vec2 up = p / radius;
	vec3 of = mix(vec3(0.24, 0.3, 0.62), vec3(0.3, 0.25, 0.56), hash(vec2(own, 2.0)));
	of = mix(of, vec3(0.56, 0.64, 0.86), 0.42 * smoothstep(0.35, 0.75, rough(p * 3.2 + own * 17.0)));
	vec3 colour = lit(of, up * 0.95, 0.3, light);
	vec2 crown = p - vec2(0.2, 0.12);
	float way = atan(crown.y, crown.x) + own * 5.0;
	float star = 0.3 + 0.08 * cos(way * 5.0);
	float far = length(crown);
	colour = mix(colour, vec3(0.42, 0.48, 0.72), 0.85 * (1.0 - smoothstep(star - 0.03, star + 0.02, far)));
	colour = mix(colour, vec3(0.1, 0.11, 0.24), 1.0 - smoothstep(star * 0.62 - 0.03, star * 0.62 + 0.03, far));
	return edged(colour, radius - length(p), soft);
}

vec4 mushroom(vec2 p, float own, float soft, vec3 light) {
	float leans = (own - 0.4) * 0.22;
	// The stem, with fibres along it.
	vec2 s = p - vec2(leans * (0.9 - p.y) * 0.4, 0.0);
	float half_width = 0.19 + 0.09 * smoothstep(0.2, 0.9, p.y);
	vec3 stem = vec3(0.93, 0.87, 0.74) * (0.86 + 0.22 * value_noise(vec2(s.x * 22.0, p.y * 2.0) + own * 9.0));
	float bottom = 0.84 - 0.05 * cos(s.x * 7.0);
	vec4 seen = edged(lit(stem, vec2(s.x / half_width * 0.85, 0.1), 0.1, light), min(half_width - abs(s.x), min(bottom - p.y, p.y + 0.1)), soft);
	// Under the cap are the gills.
	vec2 g = (p - vec2(0.0, 0.05)) / vec2(0.72, 0.2);
	vec3 gills = vec3(0.8, 0.64, 0.46) * (0.7 + 0.35 * smoothstep(0.2, 0.8, abs(fract(atan(g.x, g.y + 1.6) * 9.0) - 0.5) * 2.0));
	seen = over(seen, edged(gills * 0.86, (1.0 - length(g)) * 0.2, soft));
	// And the cap.
	vec2 c = (p - vec2(0.0, 0.06)) / vec2(0.83, 0.74);
	float brim = 0.035 * sin(p.x * 8.0 + own * 14.0) - 0.06 * (1.0 - c.x * c.x);
	vec3 of = mix(vec3(0.78, 0.43, 0.2), vec3(0.7, 0.33, 0.17), hash(vec2(own, 5.0)));
	of *= 0.88 + 0.24 * rough(p * vec2(3.5, 6.0) + own * 21.0);
	of = mix(of, of * 1.35, smoothstep(0.6, 1.0, length(c)) * 0.4);
	vec3 colour = lit(of, vec2(c.x * 0.9, c.y * 0.95 + 0.12), 0.4, light);
	return over(seen, edged(colour, min((1.0 - length(c)) * 0.75, 0.05 + brim - p.y), soft));
}

vec4 bread(vec2 p, float own, float soft, vec3 light) {
	float way = atan(p.y, p.x);
	float radius = 0.7 + 0.2 * (value_noise(vec2(cos(way), sin(way)) * 1.6 + own * 23.0) - 0.4) + 0.07 * (value_noise(vec2(cos(way), sin(way)) * 5.0 + own * 7.0) - 0.5);
	float inside = radius - length(p);
	vec2 hole = pores(p * 4.2 + own * 19.0);
	float deep = 1.0 - smoothstep(0.1 + 0.22 * hole.y, 0.2 + 0.3 * hole.y, hole.x);
	vec3 of = vec3(0.95, 0.83, 0.58) * (0.86 + 0.22 * rough(p * 8.0 + own * 3.0));
	of = mix(of, vec3(0.72, 0.52, 0.27), 0.72 * deep);
	// Crust along one side.
	float crust = smoothstep(0.32, 0.4, dot(p, normalize(vec2(0.8, 0.5))) + 0.09 * (rough(p * 5.0 + own * 31.0) - 0.5) * 2.0);
	of = mix(of, vec3(0.66, 0.37, 0.15) * (0.78 + 0.4 * rough(p * 6.0 + own * 13.0)), crust);
	vec2 up = p / radius * smoothstep(0.35, 1.0, length(p) / radius) * 0.85 + (vec2(value_noise(p * 7.0 + own), value_noise(p * 7.0 + 40.0 + own)) - 0.5) * 0.5;
	return edged(lit(of, clamp(up, vec2(-0.75), vec2(0.75)), 0.08, light), inside, soft);
}

vec4 wheat_grain(vec2 p, float own, float soft, vec3 light) {
	// Plump, with a crease along it, and a tuft of fine hair at one end.
	float x = p.x / 0.88;
	float half_width = 0.4 * pow(max(1.0 - x * x, 0.0), 0.6) * (1.0 + 0.12 * x);
	float across = p.y / max(half_width, 0.001);
	vec3 of = mix(vec3(0.85, 0.62, 0.3), vec3(0.76, 0.52, 0.24), hash(vec2(own, 4.0)));
	of *= 0.88 + 0.24 * rough(vec2(p.x * 4.0, p.y * 13.0) + own * 30.0);
	float crease = abs(across - 0.06 * sin(p.x * 4.0 + own * 9.0));
	of *= 1.0 - 0.55 * (1.0 - smoothstep(0.03, 0.2, crease)) * smoothstep(0.98, 0.7, abs(x));
	of = mix(of, vec3(0.93, 0.83, 0.6), smoothstep(0.66, 0.9, x) * 0.6);
	return edged(lit(of, vec2(x * 0.45, across * 0.86 + 0.3 * sign(across) * (1.0 - smoothstep(0.0, 0.3, crease))), 0.25, light), abs(x) > 0.985 ? -0.1 : (half_width - abs(p.y)) * 0.9, soft);
}

vec4 strawberry(vec2 p, float own, float soft, vec3 light) {
	// A wild one, its tip to the right, with little seeds on it and its green collar on the left.
	float s = clamp((p.x + 0.7) / 1.5, 0.0, 1.0);
	float half_width = 0.66 * pow(max(sin(PI * pow(s, 0.62)), 0.0), 0.62);
	float across = p.y / max(half_width, 0.001);
	float inside = p.x < -0.7 || p.x > 0.8 ? -0.2 : (half_width - abs(p.y)) * 0.8;
	vec3 of = mix(vec3(0.84, 0.1, 0.1), vec3(0.92, 0.2, 0.12), hash(vec2(own, 6.0)));
	of = mix(of, vec3(0.95, 0.5, 0.4), smoothstep(-0.45, -0.72, p.x) * 0.5);
	vec2 dots = pores(vec2(p.x * 5.2, across * 3.4 * half_width * 1.5) + own * 20.0);
	of = mix(of, vec3(0.97, 0.8, 0.36), 1.0 - smoothstep(0.1, 0.17, dots.x));
	of *= 1.0 - 0.28 * (1.0 - smoothstep(0.1, 0.34, abs(dots.x - 0.26)));
	vec4 seen = edged(lit(of, vec2((s - 0.45) * 1.1, across * 0.9), 0.4, light), inside, soft);
	vec2 q = p - vec2(-0.6, 0.0);
	float way = atan(q.y, q.x);
	float star = 0.24 + 0.2 * abs(sin(way * 3.5 + own * 6.0));
	return over(seen, edged(lit(vec3(0.36, 0.55, 0.2), q * 0.9, 0.1, light), (star - length(q)) * 0.7, soft));
}

vec4 raspberry(vec2 p, float own, float soft, vec3 light) {
	// Many small drops in one, each round by itself.
	vec4 seen = vec4(0.42, 0.04, 0.12, smoothstep(0.76 + soft, 0.76 - soft, length(p)));
	for (int n = 26; n >= 0; n--) {
		float out_from = sqrt((float(n) + 0.3) / 27.0) * 0.66;
		float way = float(n) * 2.399963 + own * 6.0;
		vec2 at = out_from * vec2(cos(way), sin(way));
		vec2 q = (p - at) / 0.2;
		vec3 of = mix(vec3(0.86, 0.12, 0.25), vec3(0.72, 0.08, 0.22), hash(vec2(float(n), own))) * (1.0 - 0.32 * out_from);
		float inside = 1.0 - length(q);
		seen = over(seen, vec4(lit(of, q * 0.86 + at * 0.4, 0.55, light) * (0.62 + 0.38 * smoothstep(0.0, 0.3, inside)), smoothstep(-soft * 5.0, soft * 5.0, inside)));
	}
	return seen;
}

vec4 violet_seed(vec2 p, float own, float soft, vec3 light) {
	// Smooth and brown, with the pale, sweet piece on its left that ants are after.
	vec2 e = (p - vec2(0.17, 0.0)) / vec2(0.62, 0.46);
	vec3 of = mix(vec3(0.62, 0.42, 0.22), vec3(0.5, 0.32, 0.16), hash(vec2(own, 9.0))) * (0.9 + 0.2 * rough(p * 5.0 + own * 11.0));
	vec4 seen = edged(lit(of, e * 0.93, 0.5, light), (1.0 - length(e)) * 0.46, soft);
	vec2 q = (p - vec2(-0.52, 0.06 * sin(own * 9.0))) / vec2(0.36, 0.3);
	float lump = 1.0 + 0.12 * sin(atan(q.y, q.x) * 3.0 + own * 7.0);
	return over(edged(lit(vec3(0.95, 0.93, 0.84) * (0.92 + 0.12 * rough(p * 7.0)), q * 0.85, 0.2, light), (lump - length(q)) * 0.3, soft), seen);
}

vec4 acorn_piece(vec2 p, float own, float soft, vec3 light) {
	// Broken out of the pale inside, with a few blunt faces, and the brown skin still on one side.
	float sum = 0.0;
	vec2 up = vec2(0.0);
	float skin = 9.0;
	p *= 1.14;
	vec2 bent = p + 0.12 * (vec2(value_noise(p * 2.6 + own * 9.0), value_noise(p * 2.6 + own * 9.0 + 40.0)) - 0.5);
	for (int i = 0; i < 5; i++) {
		float way = (float(i) + 0.7 * hash(vec2(float(i), own * 31.0))) * 1.2566371;
		vec2 out_there = vec2(cos(way), sin(way));
		float gap = 0.6 + 0.26 * hash(vec2(float(i) + 9.0, own * 17.0)) - dot(bent, out_there);
		float near = exp(-gap * 9.0);
		sum += near;
		up += out_there * near;
		skin = i == 2 ? gap : skin;
	}
	// All faces at once, so that no edge is sharp.
	float inside = -log(sum) / 9.0 + 0.04 * (rough(p * 7.0 + own * 3.0) - 0.5);
	vec3 of = mix(vec3(0.97, 0.89, 0.66), vec3(0.87, 0.73, 0.46), rough(p * 3.0 + own * 13.0)) * (0.88 + 0.2 * rough(p * 13.0 + own));
	of = mix(of, vec3(0.52, 0.31, 0.15) * (0.7 + 0.6 * rough(p * 8.0 + 4.0)), smoothstep(0.25, 0.17, skin + 0.12 * (rough(p * 6.0 + own) - 0.5)));
	vec2 facing = up / sum * smoothstep(0.42, 0.0, inside) * 0.75 + (vec2(value_noise(p * 6.0 + own), value_noise(p * 6.0 + 30.0)) - 0.5) * 0.32;
	return edged(lit(of, facing, 0.12, light), inside, soft);
}

void fragment() {
	vec2 cell = vec2(UV.x * ACROSS, UV.y * DOWN);
	float which = floor(cell.x);
	float kind = floor(cell.y);
	vec2 p = (fract(cell) - 0.5) * 2.12;
	float own = hash(vec2(which * 3.7 + 1.0, kind * 5.3 + 2.0));
	float soft = fwidth(cell.x) * 1.9;
	// They lie every way round, but mushrooms stand.
	float by = kind == 4.0 ? (own - 0.5) * 0.5 : (which * 0.29 + own * 0.21 - 0.4) * (kind < 2.0 ? 1.7 : 6.28);
	vec3 light = normalize(vec3(turned(LIGHT_FROM.xy, by), LIGHT_FROM.z));
	p = turned(p, by);
	if (kind == 0.0) {
		COLOR = grass_seed(p, own, soft, light);
	} else if (kind == 1.0) {
		COLOR = sunflower_seed(p, own, soft, light);
	} else if (kind == 2.0) {
		COLOR = nut(p, own, soft, light);
	} else if (kind == 3.0) {
		COLOR = berry(p, own, soft, light);
	} else if (kind == 4.0) {
		COLOR = mushroom(p, own, soft, light);
	} else if (kind == 5.0) {
		COLOR = bread(p, own, soft, light);
	} else if (kind == 6.0) {
		COLOR = wheat_grain(p, own, soft, light);
	} else if (kind == 7.0) {
		COLOR = strawberry(p, own, soft, light);
	} else if (kind == 8.0) {
		COLOR = raspberry(p, own, soft, light);
	} else if (kind == 9.0) {
		COLOR = violet_seed(p, own, soft, light);
	} else {
		COLOR = acorn_piece(p, own, soft, light);
	}
}
