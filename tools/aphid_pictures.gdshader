// tools/aphid_pictures.gdshader
// Draws aphids and those who eat them (Aphids, DESIGN.md §10.13) for tools/draw_art.gd. The game only uses the picture that comes of it
// (AphidPictures).
//
// UV runs over all of it: four cells beside each other and four below each other. All of them look to the right, and whatever is seen from the
// side stands on the lower edge of what is drawn, a tenth of the cell above that of the cell. Lit from the upper left, as everything in the game.
// Row 0: a green aphid from the side, then with its hind part up, and both from above. Row 1: a ladybird from the side, from above and with its wings
// open. Row 2: the larva of a ladybird from the side and from above, and aphids' eggs, twice. Row 3: the same as row 0 with a black aphid.
shader_type canvas_item;

const float ACROSS = 4.0;
const vec3 LIGHT_FROM = vec3(-0.42, -0.6, 0.68);
const float PIXEL = 0.008;
// Where whatever stands has its feet.
const float FLOOR = 0.8;

const vec3 GREEN = vec3(0.8, 0.9, 0.38);
const vec3 PALE = vec3(0.95, 0.98, 0.66);
const vec3 LEG = vec3(0.4, 0.45, 0.14);
// Black ones have pale legs with dark feet, as the black bean aphid does.
const vec3 DARK = vec3(0.17, 0.16, 0.2);
const vec3 DARK_BELOW = vec3(0.25, 0.23, 0.26);
const vec3 DARK_LEG = vec3(0.74, 0.7, 0.55);
// One sees where a body ends by a dark line around it.
const vec3 OUTLINE = vec3(0.14, 0.17, 0.04);
const float EDGE = 0.035;
const vec3 RED = vec3(0.84, 0.13, 0.06);
const vec3 BLACK = vec3(0.055, 0.05, 0.06);
const vec3 WHITE = vec3(0.95, 0.94, 0.88);
const vec3 SLATE = vec3(0.23, 0.27, 0.34);
const vec3 ORANGE = vec3(0.95, 0.5, 0.12);

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return a <= 0.0 ? vec4(0.0) : vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / a, a);
}

vec2 turned(vec2 p, float by) {
	return vec2(p.x * cos(by) + p.y * sin(by), -p.x * sin(by) + p.y * cos(by));
}

vec3 lit(vec3 colour, vec3 normal, float gloss) {
	vec3 light = normalize(LIGHT_FROM);
	float bright = max(dot(normal, light), 0.0);
	float shine = pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 26.0);
	return colour * (0.42 + 0.78 * bright) + vec3(1.0) * shine * gloss;
}

// Part of a body: an ellipsoid that is so far to each side of its middle, turned by so much.
vec4 ball(vec2 p, vec2 middle, vec2 radii, float turn, vec3 colour, float gloss) {
	vec2 q = turned(p - middle, turn) / radii;
	float r = length(q);
	if (r >= 1.05) {
		return vec4(0.0);
	}
	vec3 normal = normalize(vec3(turned(q, -turn), sqrt(max(1.0 - r * r, 0.0)) * 1.05 + 0.02));
	return vec4(lit(colour, normal, gloss), 1.0 - smoothstep(1.0 - PIXEL / min(radii.x, radii.y), 1.0, r));
}

// A leg or a feeler: a line that gets thinner.
vec4 line(vec2 p, vec2 from, vec2 to, float wide, vec3 colour) {
	vec2 along = to - from;
	float share = clamp(dot(p - from, along) / dot(along, along), 0.0, 1.0);
	float off = distance(p, from + along * share);
	float half_wide = wide * mix(1.0, 0.55, share);
	return vec4(colour * (0.8 + 0.35 * step(0.0, -(p.y - from.y - along.y * share))), 1.0 - smoothstep(half_wide - PIXEL, half_wide, off));
}

// With hip, knee and foot.
vec4 leg(vec2 p, vec2 hip, vec2 knee, vec2 foot, float wide, vec3 colour) {
	return over(line(p, hip, knee, wide, colour), line(p, knee, foot, wide * 0.8, colour));
}

// The same with a dark line around it.
vec4 edged(vec2 p, vec2 middle, vec2 radii, float turn, vec3 colour, float gloss) {
	vec4 around = ball(p, middle, radii + EDGE, turn, OUTLINE, 0.0);
	around.rgb = OUTLINE;
	return over(around, ball(p, middle, radii, turn, colour, gloss));
}

vec4 aphid_side(vec2 p, float lifts, vec3 skin, vec3 pale, vec3 legs) {
	vec4 c = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		float x = 0.42 - float(i) * 0.3;
		c = over(c, leg(p, vec2(x, 0.35), vec2(x + 0.12 - float(i) * 0.16, 0.36), vec2(x + 0.2 - float(i) * 0.26, FLOOR), 0.034, legs * 0.75));
	}
	vec2 rear = vec2(-0.12, 0.13 - 0.12 * lifts);
	// Two little pipes on its back, and a short tail.
	c = over(c, line(p, rear + vec2(-0.3, -0.24), rear + vec2(-0.52, -0.52), 0.036, legs * 0.8));
	c = over(c, line(p, rear + vec2(-0.46, 0.08), rear + vec2(-0.7, 0.04), 0.05, legs));
	vec4 body = edged(p, rear, vec2(0.56, 0.38), -0.1 - 0.22 * lifts, mix(skin, pale, smoothstep(0.1, 0.5, p.y)), 0.35);
	// Faint rings.
	body.rgb *= 0.94 + 0.06 * smoothstep(-0.4, 0.4, sin((p.x + p.y * 0.1) * 34.0));
	c = over(c, body);
	c = over(c, edged(p, vec2(0.38, 0.2), vec2(0.27, 0.25), 0.1, skin * 1.02, 0.25));
	c = over(c, edged(p, vec2(0.6, 0.27), vec2(0.15, 0.145), 0.3, skin * 0.95, 0.25));
	c = over(c, ball(p, vec2(0.655, 0.225), vec2(0.045, 0.045), 0.0, vec3(0.3, 0.04, 0.03), 0.5));
	// Its beak is in the plant.
	c = over(c, line(p, vec2(0.62, 0.38), vec2(0.5, FLOOR), 0.032, legs * 0.7));
	c = over(c, leg(p, vec2(0.66, 0.16), vec2(0.62, -0.18), vec2(0.05, -0.52), 0.028, legs));
	for (int i = 0; i < 3; i++) {
		float x = 0.4 - float(i) * 0.3;
		c = over(c, leg(p, vec2(x, 0.34), vec2(x + 0.2 - float(i) * 0.24, 0.42), vec2(x + 0.3 - float(i) * 0.36, FLOOR), 0.038, legs));
	}
	return c;
}

vec4 aphid_above(vec2 p, float own, vec3 skin, vec3 legs) {
	vec4 c = vec4(0.0);
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		for (int i = 0; i < 3; i++) {
			float x = 0.42 - float(i) * 0.24;
			float back = 0.22 - float(i) * 0.3 + own * 0.05 * s;
			c = over(c, leg(p, vec2(x, 0.14 * s), vec2(x + back * 0.5, 0.42 * s), vec2(x + back, 0.68 * s), 0.034, legs));
		}
		c = over(c, leg(p, vec2(0.66, 0.08 * s), vec2(0.62, 0.32 * s), vec2(0.0, (0.5 + 0.06 * own) * s), 0.028, legs));
		c = over(c, line(p, vec2(-0.42, 0.2 * s), vec2(-0.68, 0.3 * s), 0.034, legs * 0.8));
	}
	c = over(c, line(p, vec2(-0.55, 0.0), vec2(-0.78, 0.0), 0.05, legs));
	vec4 body = edged(p, vec2(-0.14, 0.0), vec2(0.54, 0.38), 0.0, skin, 0.4);
	body.rgb *= 0.94 + 0.06 * smoothstep(-0.4, 0.4, sin(p.x * 34.0));
	c = over(c, body);
	c = over(c, edged(p, vec2(0.36, 0.0), vec2(0.26, 0.25), 0.0, skin * 1.02, 0.25));
	c = over(c, edged(p, vec2(0.6, 0.0), vec2(0.14, 0.17), 0.0, skin * 0.95, 0.25));
	c = over(c, ball(p, vec2(0.63, 0.14), vec2(0.04, 0.04), 0.0, vec3(0.3, 0.04, 0.03), 0.4));
	return over(c, ball(p, vec2(0.63, -0.14), vec2(0.04, 0.04), 0.0, vec3(0.3, 0.04, 0.03), 0.4));
}

// The black spots of a seven-spot ladybird, on the wing covers as seen from above.
float spots(vec2 q) {
	float s = 1.0;
	s = min(s, length((q - vec2(0.5, 0.0)) * vec2(1.0, 0.9)) / 0.17);
	for (int side = -1; side <= 1; side += 2) {
		float y = float(side);
		s = min(s, length(q - vec2(0.16, 0.6 * y)) / 0.15);
		s = min(s, length(q - vec2(-0.12, 0.28 * y)) / 0.17);
		s = min(s, length(q - vec2(-0.52, 0.42 * y)) / 0.14);
	}
	return s;
}

vec4 ladybird_side(vec2 p) {
	vec4 c = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		float x = 0.46 - float(i) * 0.36;
		c = over(c, leg(p, vec2(x, 0.5), vec2(x + 0.14 - float(i) * 0.14, 0.52), vec2(x + 0.1 - float(i) * 0.12, FLOOR), 0.035, BLACK));
	}
	c = over(c, ball(p, vec2(-0.02, 0.5), vec2(0.68, 0.16), 0.0, BLACK, 0.2));
	c = over(c, ball(p, vec2(0.76, 0.42), vec2(0.15, 0.16), 0.2, BLACK, 0.5));
	c = over(c, ball(p, vec2(0.8, 0.34), vec2(0.05, 0.04), 0.0, WHITE, 0.0));
	c = over(c, line(p, vec2(0.86, 0.36), vec2(0.99, 0.22), 0.022, BLACK));
	vec4 neck = ball(p, vec2(0.52, 0.3), vec2(0.26, 0.3), 0.35, BLACK, 0.6);
	neck.rgb = mix(neck.rgb, WHITE * 0.92, 1.0 - smoothstep(0.08, 0.11, distance(p, vec2(0.68, 0.36))));
	c = over(c, neck);
	// The dome of its wing covers, flat below.
	vec2 q = (p - vec2(-0.1, 0.5)) / vec2(0.74, 0.86);
	float r = length(q);
	if (r < 1.02 && p.y < 0.52) {
		vec3 normal = normalize(vec3(q, sqrt(max(1.0 - r * r, 0.0)) + 0.05));
		vec2 on = vec2(q.x, q.y + 0.42);
		float s = min(min(length((on - vec2(0.42, -0.2)) * vec2(1.0, 1.2)) / 0.19, length(on - vec2(0.02, 0.08)) / 0.2), length((on - vec2(-0.5, 0.0)) * vec2(1.25, 1.0)) / 0.18);
		s = min(s, length((on - vec2(-0.08, -0.47)) * vec2(1.0, 1.6)) / 0.16);
		vec3 colour = mix(BLACK, RED, smoothstep(0.9, 1.02, s));
		c = over(c, vec4(lit(colour, normal, 0.75), (1.0 - smoothstep(1.0 - PIXEL * 1.4, 1.0, r)) * (1.0 - smoothstep(0.5, 0.52, p.y))));
	}
	return c;
}

// From here on its front part, the same whether its wings are open or not.
vec4 ladybird_front(vec4 c, vec2 p) {
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		c = over(c, line(p, vec2(0.76, 0.08 * s), vec2(0.96, 0.22 * s), 0.022, BLACK));
	}
	c = over(c, ball(p, vec2(0.74, 0.0), vec2(0.16, 0.2), 0.0, BLACK, 0.5));
	vec4 neck = ball(p, vec2(0.54, 0.0), vec2(0.2, 0.4), 0.0, BLACK, 0.6);
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		neck.rgb = mix(neck.rgb, WHITE * 0.95, 1.0 - smoothstep(0.09, 0.12, distance(p, vec2(0.6, 0.27 * s))));
		c = over(c, ball(p, vec2(0.78, 0.1 * s), vec2(0.04, 0.045), 0.0, WHITE, 0.0));
	}
	return over(c, neck);
}

vec4 ladybird_above(vec2 p) {
	vec4 c = vec4(0.0);
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		for (int i = 0; i < 3; i++) {
			float x = 0.4 - float(i) * 0.36;
			float back = 0.12 - float(i) * 0.14;
			c = over(c, leg(p, vec2(x, 0.4 * s), vec2(x + back, 0.66 * s), vec2(x + back * 1.8, 0.82 * s), 0.034, BLACK));
		}
	}
	c = ladybird_front(c, p);
	vec2 q = (p - vec2(-0.12, 0.0)) / vec2(0.68, 0.64);
	float r = length(q);
	if (r < 1.02) {
		vec3 normal = normalize(vec3(q, sqrt(max(1.0 - r * r, 0.0)) + 0.05));
		vec3 colour = mix(BLACK, RED, smoothstep(0.9, 1.02, spots(q)));
		// Where the two wing covers meet.
		colour *= 1.0 - 0.7 * (1.0 - smoothstep(0.008, 0.018, abs(p.y)));
		c = over(c, vec4(lit(colour, normal, 0.75), 1.0 - smoothstep(1.0 - PIXEL * 1.5, 1.0, r)));
	}
	return c;
}

vec4 ladybird_flying(vec2 p) {
	vec4 c = vec4(0.0);
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		// The wings that it flies with, long and clear.
		vec4 wing = ball(p, vec2(-0.32, 0.6 * s), vec2(0.62, 0.2), 0.62 * s, vec3(0.78, 0.74, 0.66), 0.5);
		wing.a *= 0.55;
		c = over(c, wing);
	}
	c = over(c, ball(p, vec2(-0.14, 0.0), vec2(0.56, 0.26), 0.0, BLACK * 1.6, 0.25));
	for (int side = -1; side <= 1; side += 2) {
		float s = float(side);
		vec2 q = turned(p - vec2(0.16, 0.5 * s), -0.95 * s) / vec2(0.42, 0.25);
		vec4 cover = ball(p, vec2(0.16, 0.5 * s), vec2(0.42, 0.25), -0.95 * s, RED, 0.7);
		float spot = min(length((q - vec2(0.45, 0.1)) * vec2(1.0, 0.7)) / 0.3, length((q + vec2(0.35, 0.0)) * vec2(1.0, 0.7)) / 0.3);
		cover.rgb = mix(BLACK, cover.rgb, smoothstep(0.85, 1.0, spot));
		c = over(c, cover);
	}
	return ladybird_front(c, p);
}

// Long, dark and spiny, with a few orange spots, and quick on its legs.
vec4 larva(vec2 p, bool is_side) {
	vec4 c = vec4(0.0);
	float lies = is_side ? 0.42 : 0.0;
	for (int side = is_side ? 1 : -1; side <= 1; side += 2) {
		float s = float(side);
		for (int i = 0; i < 3; i++) {
			float x = 0.5 - float(i) * 0.2;
			float back = 0.16 - float(i) * 0.16;
			c = over(c, is_side ? leg(p, vec2(x, 0.5), vec2(x + back, 0.46), vec2(x + back * 1.7, FLOOR), 0.034, BLACK)
				: leg(p, vec2(x, 0.14 * s), vec2(x + back, 0.4 * s), vec2(x + back * 1.7, 0.62 * s), 0.034, BLACK));
		}
	}
	for (int i = 0; i < 9; i++) {
		float t = float(i) / 8.0;
		vec2 middle = vec2(-0.82 + 1.3 * t, lies + (is_side ? 0.1 * (1.0 - t) : 0.0));
		float wide = 0.1 + 0.15 * sin(3.14159 * (0.12 + 0.8 * t));
		vec3 colour = SLATE * (0.86 + 0.14 * mod(float(i), 2.0));
		vec4 ring = ball(p, middle, vec2(0.125, wide), 0.0, colour, 0.22);
		float up = is_side ? -0.35 : 0.55;
		if (i == 4 || i == 7) {
			float spot = is_side ? distance(p, middle + vec2(0.0, up * wide)) : min(distance(p, middle + vec2(0.0, up * wide)), distance(p, middle - vec2(0.0, up * wide)));
			ring.rgb = mix(ORANGE * (0.6 + 0.5 * ring.g / max(colour.g, 0.01)) * 0.8, ring.rgb, smoothstep(0.05, 0.075, spot));
		}
		c = over(c, ring);
		// Spines.
		for (int side = is_side ? -1 : -1; side <= (is_side ? -1 : 1); side += 2) {
			c = over(c, line(p, middle + vec2(0.0, 0.86 * wide * float(side)), middle + vec2(-0.03, (wide + 0.075) * float(side)), 0.014, BLACK));
		}
	}
	return over(c, ball(p, vec2(0.6, lies + (is_side ? 0.03 : 0.0)), vec2(0.13, 0.14), 0.0, BLACK, 0.4));
}

vec4 eggs(vec2 p, float own) {
	vec4 c = vec4(0.0);
	for (int i = 0; i < 9; i++) {
		float t = float(i);
		vec2 at = vec2(cos(t * 2.4 + own * 1.3), sin(t * 2.4 + own * 1.3)) * 0.19 * sqrt(t + 0.3);
		c = over(c, ball(p, at, vec2(0.21, 0.125), t * 1.7 + own, vec3(0.09, 0.085, 0.1), 0.9));
	}
	return c;
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = fract(UV * ACROSS) * 2.0 - 1.0;
	vec4 seen = vec4(0.0);
	int which = int(cell.x + cell.y * ACROSS);
	bool is_dark = which >= 12;
	vec3 skin = is_dark ? DARK : GREEN;
	vec3 legs = is_dark ? DARK_LEG : LEG;
	if (which == 0 || which == 12) {
		seen = aphid_side(p, 0.0, skin, is_dark ? DARK_BELOW : PALE, legs);
	} else if (which == 1 || which == 13) {
		seen = aphid_side(p, 1.0, skin, is_dark ? DARK_BELOW : PALE, legs);
	} else if (which == 2 || which == 14) {
		seen = aphid_above(p, 0.0, skin, legs);
	} else if (which == 3 || which == 15) {
		seen = aphid_above(p, 1.0, skin, legs);
	} else if (which == 4) {
		seen = ladybird_side(p);
	} else if (which == 5) {
		seen = ladybird_above(p);
	} else if (which == 6) {
		seen = ladybird_flying(p);
	} else if (which == 8) {
		seen = larva(p, true);
	} else if (which == 9) {
		seen = larva(p, false);
	} else if (which == 10 || which == 11) {
		seen = eggs(p, float(which - 10));
	}
	COLOR = seen;
}
