// tools/wound_pictures.gdshader
// Draws what has hurt the bark of the pine (Resin, DESIGN.md §4.9) for tools/draw_art.gd: in the upper row the stub of a broken branch, and in
// the lower one a place where beetles have bored into it. The game only uses the picture that comes of it.
//
// UV runs over all four. Lit from the upper left, as everything in the game. So there are two of each: from those on the left the resin runs
// down, for a pine in the north of the map, and from those on the right it runs up, for one in the south.
shader_type canvas_item;

const float ACROSS = 2.0;
const vec3 LIGHT_FROM = vec3(-0.5, -0.62, 0.6);
const float STEP = 0.012;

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

// How far a place is from the middle of a stub, bent a little, so that it is no circle.
float out_of(vec2 p, float own) {
	return length(p * vec2(1.0, 1.0 + 0.16 * own)) + 0.13 * (rough(normalize(p + 0.001) * 1.7 + own * 9.0) - 0.5) + 0.05 * (rough(p * 6.0 + own) - 0.5);
}

// How high a stub is: a swollen collar of bark, and inside it wood that is torn along its fibres.
float stub_height(vec2 p, float own) {
	float r = out_of(p, own);
	float collar = smoothstep(0.98, 0.8, r) * 0.5 * (0.75 + 0.6 * rough(p * 7.0 + own * 5.0));
	float turned = own * 2.2 - 0.4;
	vec2 along = vec2(p.x * cos(turned) + p.y * sin(turned), -p.x * sin(turned) + p.y * cos(turned));
	float torn = value_noise(vec2(along.x * 2.4, along.y * 13.0) + own * 20.0) * 0.6 + value_noise(vec2(along.x * 5.0, along.y * 27.0) + own * 9.0) * 0.4;
	// It broke higher on one side, where it hung on longest.
	float wood = 0.18 + 0.5 * torn + 0.3 * along.x + 0.03 * sin(r * 62.0 + rough(p * 3.0) * 5.0);
	return mix(wood, collar, smoothstep(0.66, 0.73, r));
}

const vec2 HOLES[5] = vec2[5](vec2(0.02, 0.3), vec2(-0.5, 0.05), vec2(0.5, -0.06), vec2(-0.12, -0.4), vec2(0.36, -0.62));

// How high it is where beetles have been: lumps of resin and dust around each hole.
float bored_height(vec2 p, float own, float flows, out float hole, out float lump) {
	hole = 0.0;
	lump = 0.0;
	float high = 0.0;
	for (int i = 0; i < 5; i++) {
		vec2 middle = HOLES[i] * vec2(flows, flows) + 0.1 * (vec2(hash(vec2(float(i), own)), hash(vec2(own, float(i) + 3.0))) - 0.5);
		vec2 off = p - middle;
		float size = 0.115 + 0.03 * hash(vec2(float(i) + 8.0, own));
		// The lump hangs down below its hole.
		vec2 hangs = off - vec2(0.0, 0.1 * flows);
		float r = length(hangs * vec2(1.0, 0.72)) / size + 0.75 * (rough(p * 8.0 + own * 4.0) - 0.5);
		float here = smoothstep(2.45, 1.5, r);
		lump = max(lump, here);
		high = max(high, here * (0.32 + 0.32 * rough(p * 13.0 + float(i))));
		hole = max(hole, smoothstep(1.0, 0.8, length(off) / size));
	}
	return high * (1.0 - hole * 0.9);
}

void fragment() {
	vec2 cell = floor(UV * ACROSS);
	vec2 p = (fract(UV * ACROSS) - 0.5) * 2.08;
	float own = hash(cell * 5.3 + 2.0);
	float flows = cell.x < 0.5 ? 1.0 : -1.0;
	float soft = fwidth(p.x) * 1.5;
	vec3 colour;
	float seen;
	float high;
	vec2 up;
	if (cell.y < 0.5) {
		float r = out_of(p, own);
		high = stub_height(p, own);
		up = vec2(stub_height(p + vec2(STEP, 0.0), own) - stub_height(p - vec2(STEP, 0.0), own), stub_height(p + vec2(0.0, STEP), own) - stub_height(p - vec2(0.0, STEP), own)) / (2.0 * STEP);
		float is_wood = 1.0 - smoothstep(0.66, 0.73, r);
		float rings = 0.5 + 0.5 * sin(r * 62.0 + rough(p * 3.0) * 5.0);
		vec3 wood = mix(vec3(0.6, 0.38, 0.2), vec3(0.93, 0.73, 0.47), 0.35 * rings + 0.75 * high);
		// The heart of an old branch is darker.
		wood = mix(vec3(0.5, 0.26, 0.13), wood, smoothstep(0.02, 0.34, r + 0.1 * rough(p * 4.0)));
		vec3 bark = mix(vec3(0.2, 0.125, 0.09), vec3(0.47, 0.31, 0.22), rough(p * 9.0 + own));
		colour = mix(bark, wood, is_wood);
		// Resin soaks its lower edge, and fills the gap around it there.
		float soaked = smoothstep(0.1, 0.75, p.y * flows + 0.3 * (rough(p * 4.0 + 5.0) - 0.5)) * smoothstep(0.98, 0.7, r) * smoothstep(0.2, 0.62, r);
		colour = mix(colour, vec3(0.86, 0.5, 0.12), soaked * 0.75);
		up *= 1.0 - 0.6 * soaked;
		// Dark where the wood meets the bark.
		colour *= 1.0 - 0.55 * smoothstep(0.07, 0.0, abs(r - 0.7)) * (1.0 - soaked);
		seen = smoothstep(1.0, 1.0 - soft * 2.0 - 0.05, r);
	} else {
		float hole;
		float lump;
		float side;
		float other;
		high = bored_height(p, own, flows, hole, lump);
		up = vec2(bored_height(p + vec2(STEP, 0.0), own, flows, side, other) - bored_height(p - vec2(STEP, 0.0), own, flows, side, other),
			bored_height(p + vec2(0.0, STEP), own, flows, side, other) - bored_height(p - vec2(0.0, STEP), own, flows, side, other)) / (2.0 * STEP);
		// Resin with dust of wood in it: from cream to rust.
		colour = mix(vec3(0.68, 0.36, 0.2), vec3(0.97, 0.79, 0.55), rough(p * 6.5 + own * 3.0) * 1.2 - 0.05);
		colour = mix(colour, vec3(0.05, 0.03, 0.02), hole);
		// Dust that has trickled down lies in the cracks below.
		float dust = smoothstep(0.62, 0.8, value_noise(p * vec2(23.0, 17.0) + own * 7.0)) * smoothstep(0.75, 0.2, length(p - vec2(0.0, 0.25 * flows)));
		seen = max(max(lump, hole), dust * 0.8);
		colour = mix(vec3(0.6, 0.31, 0.15), colour, max(lump, hole));
	}
	vec3 normal = normalize(vec3(-up * 0.32, 1.0));
	float falls = max(dot(normal, normalize(LIGHT_FROM * vec3(1.0, 1.0, 1.25))), 0.0);
	float shine = pow(max(dot(normal, normalize(LIGHT_FROM + vec3(0.0, 0.0, 1.0))), 0.0), 30.0);
	COLOR = vec4(colour * (0.3 + 0.95 * falls) + shine * 0.12, clamp(seen, 0.0, 1.0));
}
