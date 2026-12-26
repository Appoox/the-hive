// game/water.gdshader
// The water in the nest (DESIGN.md §10.5), over everything that is under it: one quad over the whole map. The sim
// knows which cells are full, and this makes a level surface with small waves of them.
shader_type canvas_item;

// One texel per cell, 1 where it is full. The ground's own texture, as TerrainRenderer has it: how much of
// the ground around each cell is solid (red).
uniform sampler2D water_data : filter_linear, repeat_disable;
uniform sampler2D terrain_data : filter_linear, repeat_disable;
uniform vec2 map_size_px = vec2(1.0);
uniform vec2 cell_uv = vec2(0.001);
uniform float seconds = 0.0;
uniform vec4 water_colour : source_color = vec4(0.2, 0.4, 0.52, 0.55);
uniform vec4 light_colour : source_color = vec4(0.8, 0.93, 1.0, 1.0);

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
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

// How far to both sides the level is evened out, in samples, and how far apart they are, in cells: a row of cells
// that has only been filled in part would be a step in it.
const int SIDES = 5;
const float APART = 1.6;

// How full it is here, on average over what is open to the left and the right. What is solid does not count, so
// it reaches into the walls, which are drawn over it, and with the cell above also into the floor.
float full(vec2 uv) {
	float sum = 0.0;
	float weight = 0.0;
	for (int i = -SIDES; i <= SIDES; i++) {
		vec2 at = uv + vec2(float(i) * APART * cell_uv.x, 0.0);
		float open = (1.0 - step(0.5, texture(terrain_data, at).r)) * float(SIDES + 1 - abs(i));
		sum += texture(water_data, at).r * open;
		weight += open;
	}
	return max(sum / max(weight, 1e-3), texture(water_data, uv - vec2(0.0, cell_uv.y)).r);
}

void fragment() {
	vec2 p = local_px;
	float wave = sin(p.x * 0.19 + seconds * 2.3) * 0.5 + sin(p.x * 0.083 - seconds * 1.4) * 0.7;
	vec2 uv = (p + vec2(0.0, wave)) / map_size_px;
	float here = full(uv);
	float in_it = smoothstep(0.4, 0.6, here);
	if (in_it <= 0.0) {
		discard;
	}
	float solid = texture(terrain_data, p / map_size_px).r;
	float open = 1.0 - smoothstep(0.46, 0.56, solid);
	float surface = 1.0 - smoothstep(0.35, 0.65, full(uv - vec2(0.0, cell_uv.y * 0.55)));
	// Light that plays in it.
	float play = value_noise(p * vec2(0.09, 0.16) + vec2(seconds * 0.35, seconds * 0.22)) * value_noise(p * vec2(0.13, 0.21) - vec2(seconds * 0.27, -seconds * 0.3));
	vec3 colour = mix(water_colour.rgb, light_colour.rgb, clamp(surface * 0.75 + smoothstep(0.25, 0.6, play) * 0.22, 0.0, 1.0));
	COLOR = vec4(colour, in_it * open * mix(water_colour.a, 0.85, surface));
}
