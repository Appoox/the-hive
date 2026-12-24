// game/scent.gdshader
// Shows the scent in one scene (DESIGN.md §5.5), in one of two ways: as faint strands
// of vapour that curl where it lies, or, when the player asks, plainly by how strong
// it is.
//
// The scent arrives as a texture with one texel per tile. In the nest it is shown
// only in the open: the terrain's own texture says where that is.
shader_type canvas_item;

uniform sampler2D scent : filter_nearest, repeat_disable;
uniform sampler2D terrain_data : filter_linear, repeat_disable;
uniform bool has_terrain = false;
uniform vec2 map_size_px = vec2(1.0);
uniform vec2 map_size_tiles = vec2(1.0);
uniform vec4 wisp_colour : source_color;
// For the plain picture, from weak to strong.
uniform vec4 weak_colour : source_color;
uniform vec4 strong_colour : source_color;
uniform float opacity = 0.15;
// 1 for wisps, 0 for the plain picture.
uniform float wispiness = 1.0;

// The scent at which half of the full opacity is reached. A trail that one ant of the
// colony has laid is about a third of that, and just visible.
uniform float half_shown = 1.5;
// How far apart the strands are, how far they are bent out of shape and over what
// distance, in pixels at 1x zoom, and how fast that changes.
const float STRAND_SCALE_PX = 17.0;
const float BEND_PX = 46.0;
const float BEND_SCALE_PX = 36.0;
const float CURL_SPEED = 0.16;
// In the nest scent thins out toward an opening over this distance, in pixels at 1x
// zoom: above it is another scene.
const float TOP_FADE_PX = 40.0;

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
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// The scent at a place in tiles. Tiles are large on the screen, and plain linear
// filtering between so few points shows as diamonds along a trail. Weighing the four
// nearest smoothly rounds them off.
float scent_at(vec2 place) {
	vec2 corner = floor(place - 0.5);
	vec2 part = place - 0.5 - corner;
	part = part * part * (3.0 - 2.0 * part);
	float value = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 step_over = vec2(float(i % 2), float(i / 2));
		vec2 weight = mix(1.0 - part, part, step_over);
		value += texture(scent, (corner + step_over + 0.5) / map_size_tiles).r * weight.x * weight.y;
	}
	return value;
}

// How much of a strand there is at a place, from 0 to 1. Noise has a value of one half
// along lines that wind about without end, and those are the strands.
float strand(vec2 p) {
	vec2 bend = vec2(value_noise(p / BEND_SCALE_PX + TIME * CURL_SPEED), value_noise(p / BEND_SCALE_PX + 19.7 - TIME * CURL_SPEED)) - 0.5;
	p += bend * BEND_PX;
	float noise = value_noise(p / STRAND_SCALE_PX) * 0.7 + value_noise(p / (STRAND_SCALE_PX * 0.43) + 3.1) * 0.3;
	return pow(1.0 - abs(2.0 * noise - 1.0), 4.0);
}

void fragment() {
	vec2 uv = local_px / map_size_px;
	float value = scent_at(uv * map_size_tiles);
	// Most of what is on screen has none, and need not be worked out any further.
	if (value < 0.002) {
		discard;
	}
	float shown = value / (value + half_shown);
	if (has_terrain) {
		shown *= 1.0 - smoothstep(0.35, 0.5, texture(terrain_data, uv).r);
		shown *= smoothstep(0.0, TOP_FADE_PX, local_px.y);
	}
	// Between the strands there is a little of it too.
	shown *= mix(1.0, 0.3 + 1.3 * strand(local_px), wispiness);
	vec3 plain = mix(weak_colour.rgb, strong_colour.rgb, value / (value + half_shown * 5.0));
	COLOR = vec4(mix(plain, wisp_colour.rgb, wispiness), clamp(shown, 0.0, 1.0) * opacity);
}
