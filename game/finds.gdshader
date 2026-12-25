// game/finds.gdshader
// Draws what ants find besides seeds (DESIGN.md §8.8, §11.3): dead insects, a beetle, a caterpillar
// or a fly, and a sweet drop on a fallen leaf. Lit from the upper left like the stones.
//
// Each is one quad. UV is the place on it in half lengths: x from its tail at -1 to its head at 1, and
// y to its right. An insect gets smaller as it is cut up, from the outside in, and where it has been
// cut one sees its flesh.
shader_type canvas_item;

// What it is (red, in eighths), how much of it is left (green), a number of its own (blue), and which
// way it lies, as a share of a full turn (alpha).
varying flat vec4 what;
varying vec2 place;

uniform vec4 beetle_colour : source_color = vec4(0.17, 0.2, 0.13, 1.0);
uniform vec4 caterpillar_colour : source_color = vec4(0.62, 0.68, 0.34, 1.0);
uniform vec4 fly_colour : source_color = vec4(0.25, 0.28, 0.33, 1.0);
uniform vec4 wing_colour : source_color = vec4(0.86, 0.9, 0.93, 1.0);
uniform vec4 leaf_colour : source_color = vec4(0.62, 0.55, 0.26, 1.0);
uniform vec4 drop_colour : source_color = vec4(1.0, 0.66, 0.16, 1.0);
uniform vec4 flesh_colour : source_color = vec4(0.76, 0.43, 0.34, 1.0);
uniform vec4 shadow_colour : source_color = vec4(0.0, 0.0, 0.0, 0.32);

const float BEETLE = 0.0;
const float CATERPILLAR = 1.0;
const float FLY = 2.0;
const float DROP = 3.0;
// Added to what it is: its shadow, or seen from the side, lying on its back as dead insects do.
const float SHADOW = 0.5;
const float FROM_SIDE = 4.0;
const vec3 LIGHT_FROM = vec3(-0.46, -0.6, 0.65);

void vertex() {
	what = COLOR;
	place = UV;
}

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

vec2 turned(vec2 p, float by) {
	return vec2(p.x * cos(by) + p.y * sin(by), -p.x * sin(by) + p.y * cos(by));
}

// Lays a rounded part over what is there already. `out_from` is how far this is from its middle, 1 at
// its edge, and `up` which way its surface faces there, seen flat.
void lay(inout vec3 colour, inout float cover, float out_from, vec2 up, vec3 of, float gloss, float soft, vec3 light) {
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, out_from);
	if (inside <= 0.0) {
		return;
	}
	vec3 normal = normalize(vec3(up, sqrt(max(1.0 - dot(up, up), 0.04))));
	float lit = max(dot(normal, light), 0.0);
	float shine = pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 26.0) * gloss;
	vec3 seen = of * (0.38 + 0.85 * lit) + vec3(shine);
	seen *= 1.0 - 0.45 * smoothstep(0.86, 1.0, out_from);  // It is dark round its edge, as everything here is.
	colour = mix(colour, seen, inside);
	cover = max(cover, inside);
}

void ball(inout vec3 colour, inout float cover, vec2 p, vec2 middle, vec2 radii, vec3 of, float gloss, float soft, vec3 light) {
	vec2 off = (p - middle) / radii;
	lay(colour, cover, length(off), off * 0.96, of, gloss, soft / min(radii.x, radii.y), light);
}

// How far a place is from a line between two points.
float from_line(vec2 p, vec2 a, vec2 b) {
	vec2 along = b - a;
	return length(p - a - along * clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0));
}

void leg(inout vec3 colour, inout float cover, vec2 p, vec2 hip, vec2 knee, vec2 foot, vec3 of, float wide, float soft) {
	float off = min(from_line(p, hip, knee) / wide, from_line(p, knee, foot) / (wide * 0.7));
	float inside = 1.0 - smoothstep(1.0 - soft / wide, 1.0 + soft / wide, off);
	colour = mix(colour, of * (1.1 - 0.5 * off), inside);
	cover = max(cover, inside);
}

void beetle(inout vec3 colour, inout float cover, vec2 p, float soft, vec3 light) {
	vec3 of = beetle_colour.rgb;
	for (float side = -1.0; side < 2.0; side += 2.0) {
		vec2 q = vec2(p.x, p.y * side);
		leg(colour, cover, q, vec2(0.38, 0.28), vec2(0.56, 0.72), vec2(0.86, 0.8), of * 0.6, 0.042, soft);
		leg(colour, cover, q, vec2(0.08, 0.36), vec2(0.04, 0.84), vec2(-0.16, 1.02), of * 0.6, 0.045, soft);
		leg(colour, cover, q, vec2(-0.24, 0.36), vec2(-0.52, 0.78), vec2(-0.92, 0.86), of * 0.6, 0.048, soft);
	}
	ball(colour, cover, p, vec2(0.84, 0.0), vec2(0.16, 0.2), of * 0.75, 0.3, soft, light);
	ball(colour, cover, p, vec2(0.58, 0.0), vec2(0.26, 0.4), of * 0.9, 0.5, soft, light);
	// The wing cases, with fine furrows, and the seam between them.
	float furrows = 0.84 + 0.16 * smoothstep(0.1, 0.5, abs(fract(p.y * 8.0 / max(sqrt(1.0 - pow(clamp((p.x + 0.24) / 0.76, -0.99, 0.99), 2.0)), 0.2)) - 0.5));
	ball(colour, cover, p, vec2(-0.24, 0.0), vec2(0.76, 0.52), of * furrows, 0.75, soft, light);
	float seam = 1.0 - smoothstep(0.008, 0.022 + soft, abs(p.y));
	colour *= 1.0 - 0.6 * seam * step(p.x, 0.36) * step(-0.98, p.x);
}

// It lies curled up: its middle line is a bow, and it is as round as a hose around that.
void caterpillar(inout vec3 colour, inout float cover, vec2 p, float soft, vec3 light) {
	vec2 middle = vec2(0.0, -0.4);
	float bow = 0.76;
	float thick = 0.27;
	vec2 q = p - middle;
	float way = atan(q.x, q.y);  // 0 at the lowest place of the bow, up to about 2 at its ends.
	float reach = 1.95;
	float at = clamp(way, -reach, reach);
	vec2 on = vec2(sin(at), cos(at)) * bow;
	vec2 off = (q - on) / thick;
	float rings = abs(fract(at * 3.1) - 0.5) * 2.0;
	vec3 of = caterpillar_colour.rgb * (0.72 + 0.28 * smoothstep(0.0, 0.35, rings));
	// A darker stripe along its side, and a spot on every ring.
	float outward = dot(off, normalize(on));
	of = mix(of, of * vec3(0.5, 0.55, 0.4), 0.7 * (1.0 - smoothstep(0.12, 0.2, abs(outward - 0.42))));
	of = mix(of, vec3(0.9, 0.55, 0.25), 0.8 * (1.0 - smoothstep(0.1, 0.16, length(vec2((rings - 1.0) * 0.55, outward + 0.05)))));
	lay(colour, cover, length(off), off * 0.96, of, 0.12, soft / thick, light);
	vec2 head = vec2(sin(reach), cos(reach)) * bow + middle;
	ball(colour, cover, p, head, vec2(0.23, 0.23), vec3(0.3, 0.18, 0.1), 0.5, soft, light);
}

void fly(inout vec3 colour, inout float cover, vec2 p, float soft, vec3 light) {
	vec3 of = fly_colour.rgb;
	for (float side = -1.0; side < 2.0; side += 2.0) {
		vec2 q = vec2(p.x, p.y * side);
		leg(colour, cover, q, vec2(0.45, 0.2), vec2(0.62, 0.52), vec2(0.94, 0.5), of * 0.45, 0.026, soft);
		leg(colour, cover, q, vec2(0.25, 0.24), vec2(0.22, 0.62), vec2(0.02, 0.8), of * 0.45, 0.026, soft);
		leg(colour, cover, q, vec2(0.1, 0.22), vec2(-0.3, 0.42), vec2(-0.72, 0.6), of * 0.45, 0.026, soft);
	}
	ball(colour, cover, p, vec2(-0.22, 0.0), vec2(0.46, 0.33), of * (0.75 + 0.35 * smoothstep(0.2, 0.6, abs(fract(p.x * 4.5) - 0.5) * 2.0)), 0.45, soft, light);
	ball(colour, cover, p, vec2(0.36, 0.0), vec2(0.34, 0.31), of, 0.35, soft, light);
	ball(colour, cover, p, vec2(0.78, 0.0), vec2(0.17, 0.25), of * 0.7, 0.2, soft, light);
	for (float side = -1.0; side < 2.0; side += 2.0) {
		ball(colour, cover, p, vec2(0.81, 0.15 * side), vec2(0.12, 0.13), vec3(0.42, 0.13, 0.1), 0.8, soft, light);
		// Its wings lie folded back, and one sees through them.
		vec2 w = turned(p - vec2(0.3, 0.12 * side), 3.14159 - 0.42 * side);
		vec2 on_wing = (w - vec2(0.62, 0.0)) / vec2(0.64, 0.27);
		float wing = 1.0 - smoothstep(1.0 - soft * 4.0, 1.0 + soft * 4.0, length(on_wing));
		float veins = 1.0 - smoothstep(0.0, 0.05, abs(fract(on_wing.y * 1.8 + on_wing.x * on_wing.x * 0.25) - 0.5) - 0.02);
		float rim = smoothstep(0.86, 1.0, length(on_wing));
		vec3 of_wing = mix(wing_colour.rgb, wing_colour.rgb * 0.35, max(veins * 0.55, rim * 0.8));
		float dense = wing * mix(0.42, 0.85, max(veins, rim) * 0.7);
		colour = mix(colour, of_wing, cover > 0.0 ? dense * 0.75 : 1.0);
		cover = max(cover, dense);
	}
}

// Dead insects lie on their backs, with their legs drawn up. This is what one sees from the side.
void from_side(inout vec3 colour, inout float cover, vec2 p, float is, float soft, vec3 light) {
	vec3 of = is == BEETLE ? beetle_colour.rgb : (is == FLY ? fly_colour.rgb : caterpillar_colour.rgb);
	if (is != CATERPILLAR) {
		for (float i = 0.0; i < 3.0; i += 1.0) {
			float x = 0.36 - i * 0.3;
			leg(colour, cover, p, vec2(x, -0.42), vec2(x + 0.16 - i * 0.1, -0.86), vec2(x - 0.1, -0.72 - i * 0.05), of * 0.55, 0.045, soft);
		}
		ball(colour, cover, p, vec2(0.84, -0.3), vec2(0.17, 0.2), of * 0.75, 0.3, soft, light);
		// Its back is round, and lies on the ground. Its belly is flat.
		vec2 off = (p - vec2(-0.06, -0.36)) / vec2(0.88, p.y > -0.36 ? 0.36 : 0.13);
		float ribs = 0.8 + 0.2 * smoothstep(0.1, 0.5, abs(fract(p.x * 5.0) - 0.5) * 2.0);
		lay(colour, cover, length(off), off * vec2(0.9, 0.96), of * (p.y > -0.36 ? 1.0 : ribs), 0.6, soft * 3.0, light);
		return;
	}
	float at = clamp(p.x, -0.72, 0.72);
	vec2 off = (p - vec2(at, -0.27)) / 0.27;
	float rings = abs(fract(at * 4.2) - 0.5) * 2.0;
	lay(colour, cover, length(off), off * 0.96, of * (0.72 + 0.28 * smoothstep(0.0, 0.35, rings)), 0.12, soft / 0.27, light);
	ball(colour, cover, p, vec2(0.86, -0.25), vec2(0.2, 0.22), vec3(0.3, 0.18, 0.1), 0.5, soft, light);
}

void leaf_with_drop(inout vec3 colour, inout float cover, vec2 p, float left, float own, float soft, vec3 light) {
	// The leaf: pointed at both ends, with a rib and veins, dry and a little torn at the edge.
	float half_width = 0.5 * pow(max(1.0 - p.x * p.x, 0.0), 0.75);
	float ragged = (value_noise(vec2(p.x * 9.0 + own * 40.0, sign(p.y) * 3.0)) - 0.5) * 0.07;
	float inside = 1.0 - smoothstep(-soft, soft, abs(p.y + 0.06 * sin(p.x * 2.2)) - half_width - ragged);
	inside = max(inside, 1.0 - smoothstep(0.02, 0.02 + soft * 2.0, from_line(p, vec2(-0.95, 0.0), vec2(-1.22, 0.05))));
	vec3 of = leaf_colour.rgb * (0.78 + 0.35 * value_noise(p * 7.0 + own * 17.0));
	float rib = 1.0 - smoothstep(0.012, 0.03, abs(p.y + 0.06 * sin(p.x * 2.2)));
	float veins = 1.0 - smoothstep(0.0, 0.05, abs(fract((p.x - abs(p.y) * 0.9) * 4.5) - 0.5) - 0.015);
	of *= 1.0 + 0.3 * rib + 0.16 * veins;
	of *= 0.86 + 0.24 * dot(normalize(vec3(0.0, p.y * 1.4, 1.0)), light);
	colour = mix(colour, of, inside);
	cover = max(cover, inside);
	if (left <= 0.0) {
		return;
	}
	// What is sweet: a round drop that light falls through, so that it is brightest on the far side.
	float radius = 0.13 + 0.27 * sqrt(left);
	vec2 off = (p - vec2(0.06, 0.0)) / radius;
	float out_from = length(off);
	float round_drop = 1.0 - smoothstep(1.0 - soft / radius, 1.0 + soft / radius, out_from);
	if (round_drop <= 0.0) {
		return;
	}
	float through = clamp(0.5 - 0.6 * dot(off, light.xy), 0.0, 1.0);
	vec3 amber = mix(drop_colour.rgb * 0.5, drop_colour.rgb * 1.15, through) * (1.0 - 0.45 * smoothstep(0.75, 1.0, out_from));
	float shine = 1.0 - smoothstep(0.1, 0.2, length((off - light.xy * 0.55) * vec2(1.0, 1.35)));
	amber += vec3(1.0, 0.95, 0.85) * shine * 0.9;
	amber += drop_colour.rgb * 0.5 * (1.0 - smoothstep(0.15, 0.4, length(off + light.xy * 0.6)));
	colour = mix(colour, amber, round_drop * 0.95);
	cover = max(cover, round_drop);
}

void fragment() {
	float is = floor(what.r * 8.0 + 0.1);
	bool is_shadow = fract(what.r * 8.0 + 0.1) > 0.4;
	bool is_from_side = is >= FROM_SIDE;
	is = is_from_side ? is - FROM_SIDE : is;
	vec2 p = place;
	float soft = max(length(vec2(dFdx(p.x), dFdy(p.x))), 1e-4) * 0.8;
	// The light comes from the same side however it lies.
	vec3 light = normalize(vec3(turned(LIGHT_FROM.xy, what.a * 6.2831853), LIGHT_FROM.z));
	vec3 colour = vec3(0.0);
	float cover = 0.0;
	if (is == DROP) {
		leaf_with_drop(colour, cover, p, what.g, what.b, soft, light);
	} else if (is_from_side) {
		from_side(colour, cover, p, is, soft, light);
	} else if (is == BEETLE) {
		beetle(colour, cover, p, soft, light);
	} else if (is == CATERPILLAR) {
		caterpillar(colour, cover, p, soft, light);
	} else {
		fly(colour, cover, p, soft, light);
	}
	if (is != DROP && what.g < 0.999) {
		// What has been cut off is gone from the outside in, bite by bite.
		vec2 q = is_from_side ? (p - vec2(0.0, -0.3)) * vec2(1.0, 1.7) : p * vec2(1.0, 1.45);
		float bites = value_noise(p * 5.5 + what.b * 31.0) * 0.26 + value_noise(p * 12.0) * 0.06;
		float edge = mix(0.18, 1.18, what.g) - length(q) - bites + 0.14;
		colour = mix(flesh_colour.rgb * (0.62 + 0.5 * value_noise(p * 16.0)), colour, smoothstep(0.03, 0.13, edge));
		cover *= smoothstep(0.0, soft * 2.0, edge);
	}
	COLOR = is_shadow ? vec4(shadow_colour.rgb, shadow_colour.a * cover) : vec4(colour, cover);
}
