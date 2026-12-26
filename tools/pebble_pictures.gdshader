// tools/pebble_pictures.gdshader
// Draws the small stones that ants lay on their hills (Paving, DESIGN.md §4.9) for tools/draw_art.gd: sixteen different ones, four beside
// each other and four below each other. The game only uses the picture that comes of it.
//
// UV runs over all of them. Lit from the upper left, as everything in the game.
shader_type canvas_item;

const float ACROSS = 4.0;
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
	return value_noise(p) * 0.5 + value_noise(p * 2.1 + 7.3) * 0.28 + value_noise(p * 4.3 + 1.7) * 0.22;
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = (fract(UV * ACROSS) - 0.5) * 2.14;
	float own = hash(cell * 3.7 + 1.0);
	float soft = fwidth(p.x) * 1.4;
	// Worn, but not round: a few blunt sides, all of them at once.
	float turned = own * 6.0;
	vec2 bent = vec2(p.x * cos(turned) + p.y * sin(turned), (-p.x * sin(turned) + p.y * cos(turned)) * mix(1.0, 1.32, hash(cell + 5.0)));
	bent += 0.1 * (vec2(value_noise(bent * 1.9 + own * 17.0), value_noise(bent * 1.9 + own * 17.0 + 40.0)) - 0.5);
	float sum = 0.0;
	vec2 up = vec2(0.0);
	for (int i = 0; i < 6; i++) {
		float way = (float(i) + 0.75 * hash(vec2(float(i), own * 31.0))) * 1.0471976;
		vec2 out_there = vec2(cos(way), sin(way));
		float near = exp(-(0.7 + 0.2 * hash(vec2(float(i) + 9.0, own * 17.0)) - dot(bent, out_there)) * 7.0);
		sum += near;
		up += out_there * near;
	}
	float inside = -log(sum) / 7.0;
	up = up / sum;
	up = vec2(up.x * cos(turned) - up.y * sin(turned), up.x * sin(turned) + up.y * cos(turned));
	// What they are of: granite, quartz, sandstone, something red, or dark basalt.
	float sort = floor(mod(cell.x * 2.0 + cell.y * 3.0, 5.0));
	vec3 of = sort < 0.5 ? vec3(0.62, 0.61, 0.58) : sort < 1.5 ? vec3(0.86, 0.84, 0.78) : sort < 2.5 ? vec3(0.76, 0.62, 0.43) : sort < 3.5 ? vec3(0.66, 0.44, 0.36) : vec3(0.4, 0.41, 0.42);
	of *= 0.86 + 0.28 * rough(p * 3.0 + own * 9.0);
	float specks = value_noise(p * 21.0 + own * 40.0);
	of *= sort < 0.5 || sort > 3.5 ? mix(0.72, 1.16, smoothstep(0.25, 0.75, specks)) : mix(0.93, 1.05, specks);
	// A vein runs through some of them.
	float vein = abs(dot(p, normalize(vec2(hash(cell + 3.0) - 0.5, hash(cell + 8.0) - 0.5))) - 0.2 * (own - 0.5) + 0.12 * (value_noise(p * 3.0 + own) - 0.5));
	of = mix(of, vec3(0.92, 0.9, 0.84), step(0.6, hash(cell + 21.0)) * 0.7 * smoothstep(0.06, 0.02, vein));
	vec3 normal = normalize(vec3(up * smoothstep(0.62, 0.0, inside) * 0.95 + (vec2(rough(p * 5.0 + own), rough(p * 5.0 + 30.0 + own)) - 0.5) * 0.34, 0.55));
	float falls = max(dot(normal, LIGHT_FROM), 0.0);
	float shine = pow(max(dot(normal, normalize(LIGHT_FROM + vec3(0.0, 0.0, 1.0))), 0.0), 24.0) * (sort > 0.5 && sort < 1.5 ? 0.34 : 0.12);
	COLOR = vec4((of * (0.36 + 0.86 * falls) + shine) * (0.45 + 0.55 * smoothstep(0.0, 0.1, inside)), smoothstep(-soft, soft, inside));
}
