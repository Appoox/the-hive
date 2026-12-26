// game/surface_view/food_source.gdshader
// What the food outside comes from (DESIGN.md §8.8, §11.3), under the crumbs that FoodRenderer draws: an ear
// of grass, the dried head of a sunflower, a hazel leaf, a twig of a bush with berries, a cushion of moss that
// mushrooms grow on, a slice of bread, and an acorn that has split. It shows what is left when the crumbs have gone.
//
// UV is the place on it, from -1 to 1. Lit from the upper left like the stones.
shader_type canvas_item;

// What it is (red, in eighths, and half an eighth more for its shadow), how much of the food is left (green),
// a number of its own (blue), and which way it lies, as a share of a full turn (alpha).
varying flat vec4 what;
varying vec2 place;

uniform vec4 shadow_colour : source_color = vec4(0.0, 0.0, 0.0, 0.3);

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

void lay(inout vec3 colour, inout float cover, vec3 of, float inside, float soft) {
	float shown = smoothstep(-soft, soft, inside);
	colour = mix(colour, of * (0.5 + 0.5 * smoothstep(0.0, 0.035, inside)), shown);
	cover = max(cover, shown);
}

// A leaf that grows from `at` along `way`: long and half wide, with a rib and veins. `teeth` is how jagged.
void leaf(inout vec3 colour, inout float cover, vec2 p, vec2 at, float way, vec2 size, vec3 of, float teeth, float soft, vec3 light) {
	vec2 q = turned(p - at, way);
	float x = q.x / size.x;
	if (x < 0.0 || x > 1.0) {
		return;
	}
	float jag = teeth * (abs(fract(x * 11.0) - 0.5) - 0.25) * 0.24;
	float half_width = size.y * (pow(sin(3.14159 * pow(x, 0.78)), 0.8) + jag * sin(3.14159 * x));
	float rib = 1.0 - smoothstep(0.0, 0.05, abs(q.y) / size.y);
	float vein = 1.0 - smoothstep(0.0, 0.13, abs(fract((x - abs(q.y) / size.x * 0.75) * 7.0) - 0.5) - 0.02);
	vec3 seen = of * (0.72 + 0.4 * value_noise(q * 14.0 + at * 9.0)) * (1.0 + 0.28 * rib + 0.12 * vein);
	seen *= 0.84 + 0.24 * dot(normalize(vec3(turned(vec2(0.0, q.y / size.y * 0.8), -way), 1.0)), light);
	lay(colour, cover, seen, half_width - abs(q.y), soft);
}

void stalk(inout vec3 colour, inout float cover, vec2 p, vec2 a, vec2 b, float wide, vec3 of, float soft) {
	vec2 along = b - a;
	float t = clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0);
	float off = length(p - a - along * t);
	lay(colour, cover, of * (1.1 - 0.55 * off / wide), wide * (1.0 - 0.4 * t) - off, soft);
}

void fragment() {
	float kind = floor(what.r * 8.0 + 0.1);
	bool is_shadow = fract(what.r * 8.0 + 0.1) > 0.4;
	float own = what.b;
	vec2 p = place;
	float soft = max(length(vec2(dFdx(p.x), dFdy(p.x))), 1e-4) * 0.9;
	vec3 light = normalize(vec3(turned(LIGHT_FROM.xy, what.a * 6.2831853), LIGHT_FROM.z));
	vec3 colour = vec3(0.0);
	float cover = 0.0;
	if (kind == 0.0) {
		// An ear of grass, lying there with some of its blades.
		vec3 green = vec3(0.5, 0.57, 0.27);
		vec3 dry = vec3(0.72, 0.62, 0.34);
		for (float i = 0.0; i < 3.0; i += 1.0) {
			leaf(colour, cover, p, vec2(-0.95 + i * 0.12, 0.1 - i * 0.05), -0.62 + i * 0.52 + own * 0.3, vec2(1.45 - i * 0.2, 0.07), mix(green, dry, 0.25 * i), 0.0, soft, light);
		}
		vec2 bow = vec2(p.x, p.y + 0.1 * p.x * p.x - 0.04);
		stalk(colour, cover, bow, vec2(-1.0, 0.02), vec2(0.98, 0.0), 0.032, dry, soft);
		for (float i = 0.0; i < 9.0; i += 1.0) {
			float x = -0.05 + i * 0.105;
			float side = mod(i, 2.0) * 2.0 - 1.0;
			stalk(colour, cover, bow, vec2(x, 0.0), vec2(x + 0.16, side * 0.13), 0.018, dry * 0.9, soft);
		}
	} else if (kind == 1.0) {
		// The head of a sunflower. Where a seed has been taken an empty cell is left.
		float way = atan(p.y, p.x);
		float far = length(p);
		for (float ring = 0.0; ring < 2.0; ring += 1.0) {
			float each = fract((way + ring * 0.17 + own) / 6.2831853 * 17.0) - 0.5;
			float number = floor((way + ring * 0.17 + own) / 6.2831853 * 17.0);
			float reach = 0.98 - ring * 0.05 - 0.17 * hash(vec2(number, ring + own * 9.0));
			float t = clamp((far - 0.6) / (reach - 0.6), 0.0, 1.0);
			float half_width = 0.42 * sqrt(max(1.0 - pow(t, 2.6), 0.0)) * 6.2831853 / 17.0 * far;
			float off = abs(each) * 6.2831853 / 17.0 * far;
			vec3 petal = mix(vec3(0.86, 0.6, 0.14), vec3(0.55, 0.36, 0.14), 0.5 * t + 0.5 * value_noise(p * 9.0 + ring * 5.0));
			petal *= 0.82 + 0.3 * value_noise(vec2(each * 16.0, far * 5.0) + number);
			lay(colour, cover, petal * (1.0 - 0.18 * ring), far > 0.55 && far < reach ? half_width - off : -1.0, soft);
		}
		float cells = 0.0;
		vec3 disc = vec3(0.38, 0.26, 0.15);
		// Cells in two sets of spirals, as they grow.
		float a = fract((way * 3.3422538 + sqrt(far) * 17.0)) - 0.5;
		float b = fract((way * 5.411268 - sqrt(far) * 17.0)) - 0.5;
		cells = smoothstep(0.12, 0.42, max(abs(a), abs(b)));
		disc = mix(disc * 0.5, disc * 1.5, cells) * (0.8 + 0.35 * value_noise(p * 16.0));
		disc *= 0.7 + 0.45 * dot(normalize(vec3(p * 0.8, 1.0)), light);
		lay(colour, cover, disc, 0.68 + 0.02 * sin(way * 9.0) - far, soft);
	} else if (kind == 2.0) {
		// Hazel leaves, round and with teeth, on a bit of twig.
		vec3 brown = vec3(0.4, 0.28, 0.17);
		stalk(colour, cover, p, vec2(-0.98, 0.42), vec2(0.45, -0.1), 0.05, brown, soft);
		leaf(colour, cover, p, vec2(-0.62, 0.28), -0.75 - own * 0.3, vec2(1.25, 0.46), vec3(0.5, 0.55, 0.24), 1.0, soft, light);
		leaf(colour, cover, p, vec2(-0.25, 0.14), 0.72 + own * 0.3, vec2(1.15, 0.42), vec3(0.62, 0.55, 0.25), 1.0, soft, light);
	} else if (kind == 3.0) {
		// A twig of the bush, with small smooth leaves.
		vec3 brown = vec3(0.42, 0.27, 0.19);
		stalk(colour, cover, p, vec2(-0.98, 0.2), vec2(0.8, -0.16), 0.045, brown, soft);
		stalk(colour, cover, p, vec2(-0.3, 0.07), vec2(0.42, 0.62), 0.032, brown, soft);
		for (float i = 0.0; i < 7.0; i += 1.0) {
			float x = -0.72 + i * 0.25;
			float side = mod(i, 2.0) * 2.0 - 1.0;
			vec3 green = mix(vec3(0.33, 0.47, 0.2), vec3(0.6, 0.33, 0.2), 0.75 * step(0.72, hash(vec2(i, own * 7.0))));
			leaf(colour, cover, p, vec2(x, 0.15 - x * 0.2), side * (0.85 + 0.25 * hash(vec2(i, own))), vec2(0.62, 0.17), green, 0.0, soft, light);
		}
		leaf(colour, cover, p, vec2(0.36, 0.56), 0.5, vec2(0.5, 0.16), vec3(0.35, 0.48, 0.21), 0.0, soft, light);
	} else if (kind == 4.0) {
		// A cushion of moss.
		float way = atan(p.y, p.x);
		float reach = 0.8 + 0.16 * (value_noise(vec2(cos(way), sin(way)) * 2.2 + own * 19.0) - 0.4) + 0.07 * value_noise(vec2(cos(way), sin(way)) * 11.0 + own * 5.0);
		float tufts = value_noise(p * 11.0 + own * 3.0) * 0.6 + value_noise(p * 27.0) * 0.4;
		vec3 moss = mix(vec3(0.16, 0.27, 0.1), vec3(0.46, 0.6, 0.22), tufts);
		vec2 up = p / reach;
		moss *= 0.62 + 0.55 * dot(normalize(vec3(up * 0.85 + (vec2(value_noise(p * 14.0), value_noise(p * 14.0 + 50.0)) - 0.5) * 0.9, 0.8)), light);
		lay(colour, cover, moss, reach - length(p) + (tufts - 0.5) * 0.12, soft);
	} else if (kind == 6.0) {
		// An acorn that has split along its side, still in its cup. What is in it gets less as it is carried off.
		vec2 q = vec2(p.x - 0.1, p.y);
		float x = clamp((q.x + 0.62) / 1.46, 0.0, 1.0);
		float half_width = 0.5 * pow(max(1.0 - pow(abs(x * 1.32 - 0.36), 2.4), 0.0), 0.62);
		half_width = max(half_width, 0.035 * step(x, 0.995) * step(0.93, x));
		float inside = q.x < -0.62 || q.x > 0.84 ? -1.0 : half_width - abs(q.y);
		float across = q.y / max(half_width, 0.001);
		vec3 normal = normalize(vec3(0.75 * (x - 0.45), across * 0.95, 0.62));
		vec3 shell = mix(vec3(0.5, 0.31, 0.13), vec3(0.72, 0.5, 0.22), value_noise(vec2(q.x * 2.2, q.y * 24.0) + own * 9.0) * 0.6 + 0.4 * value_noise(q * 5.0 + own * 3.0));
		float shine = pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 26.0);
		lay(colour, cover, shell * (0.4 + 0.85 * max(dot(normal, light), 0.0)) + 0.34 * shine, inside, soft);
		// The split, with ragged edges, and the pale inside in it.
		float ragged = 0.05 * (value_noise(vec2(q.x * 13.0, 3.0 + own * 5.0)) - 0.5) + 0.03 * (value_noise(vec2(q.x * 31.0, 9.0)) - 0.5);
		float open_half = 0.34 * pow(max(1.0 - pow(abs(q.x - 0.12) / 0.62, 2.2), 0.0), 0.6) + ragged;
		float opened = abs(q.x - 0.12) > 0.62 ? -1.0 : open_half - abs(q.y - 0.04);
		lay(colour, cover, vec3(0.24, 0.14, 0.07) * (0.7 + 0.6 * value_noise(q * 14.0)), min(opened, inside - 0.05), soft);
		float left = mix(0.25, 1.0, sqrt(what.g));
		vec2 k = (q - vec2(0.12 - 0.3 * (1.0 - left), 0.04)) / vec2(0.57 * left, 0.29 * mix(0.7, 1.0, left));
		float gnawed = 0.3 * (1.0 - what.g) * value_noise(k * 3.6 + own * 7.0) + 0.06 * value_noise(k * 9.0);
		float kernel = (1.0 - length(k) - gnawed) * 0.29;
		vec3 pale = mix(vec3(0.97, 0.89, 0.66), vec3(0.86, 0.72, 0.45), value_noise(q * 7.0 + own)) * (0.62 + 0.5 * max(dot(normalize(vec3(k * 0.8, 0.8)), light), 0.0));
		pale *= 1.0 - 0.3 * smoothstep(0.03, 0.0, abs(k.y + 0.05 * sin(k.x * 4.0)));
		lay(colour, cover, pale, min(kernel, opened - 0.02), soft);
		// The cup, with its scales in rows.
		vec2 c = (p - vec2(-0.5, 0.0)) / vec2(0.42, 0.56);
		float cup = (1.0 - length(c)) * 0.42 + 0.02 * (value_noise(p * 16.0) - 0.5);
		cup = min(cup, -0.27 - p.x + 0.1 * c.y * c.y + 0.02 * sin(p.y * 40.0));
		vec2 rows = vec2(c.y * 6.0 + 0.5 * floor(mod((c.x + 1.0) * 5.0, 2.0)), (c.x + 1.0) * 5.0);
		float scale = length((fract(rows) - vec2(0.5, 0.35)) * vec2(1.0, 0.8));
		vec3 cup_colour = mix(vec3(0.6, 0.5, 0.36), vec3(0.4, 0.31, 0.21), smoothstep(0.2, 0.56, scale)) * (0.8 + 0.4 * value_noise(p * 21.0));
		lay(colour, cover, cup_colour * (0.46 + 0.8 * max(dot(normalize(vec3(c * 0.85, 0.6)), light), 0.0)), cup, soft);
		float stem = 0.05 - abs(p.y + 0.12 * (p.x + 0.9));
		lay(colour, cover, vec3(0.42, 0.33, 0.21), p.x < -0.86 && p.x > -1.0 ? stem : -1.0, soft);
	} else {
		// A slice of bread. It gets smaller as it is carried off.
		vec2 q = p / mix(0.42, 1.0, sqrt(what.g));
		float side = max(abs(q.x) * 0.98, abs(q.y + 0.04) * 1.2);
		float round_it = pow(pow(abs(q.x) * 1.02, 3.6) + pow(abs(q.y + 0.03 - 0.1 * smoothstep(0.3, 0.9, -q.y)) * 1.24, 3.6), 1.0 / 3.6);
		float bitten = 0.22 * (1.0 - what.g) * value_noise(q * 4.5 + own * 11.0);
		float inside = 0.9 - round_it - bitten + 0.035 * (value_noise(q * 6.0 + own * 4.0) - 0.5);
		vec2 cell = floor(q * 13.0);
		vec2 at = cell + 0.3 + 0.4 * vec2(hash(cell + own), hash(cell + 9.0));
		float hole = 1.0 - smoothstep(0.1, 0.42 * hash(cell + 3.0) + 0.12, length(q * 13.0 - at));
		vec3 crumb = vec3(0.94, 0.83, 0.6) * (0.84 + 0.22 * value_noise(q * 21.0)) * (1.0 - 0.34 * hole);
		vec3 crust = vec3(0.64, 0.37, 0.16) * (0.8 + 0.4 * value_noise(q * 9.0));
		colour = mix(crust, crumb, smoothstep(0.06, 0.12, inside + bitten - 0.02 * side));
		colour *= 0.84 + 0.22 * light.z;
		lay(colour, cover, colour, inside, soft);
	}
	COLOR = is_shadow ? vec4(shadow_colour.rgb, shadow_colour.a * cover) : vec4(colour, cover);
}
