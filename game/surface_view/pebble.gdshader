// game/surface_view/pebble.gdshader
// The small stones on the surface (PebbleRenderer), from the picture that PebblePictures has. COLOR.rgb is their tint, black for a shadow,
// and COLOR.a how high the ground is where one lies, as a share of HIGHEST tiles. The view may tip over (Tipping), as in obstacle.gdshader.
// Roofs (RoofRenderer) are drawn with it too.
shader_type canvas_item;

uniform float slant = 0.0;
uniform vec2 between = vec2(-1e9, 1e9);
uniform float tile_px = 100.0;
// How much snow lies, from 0 to 1. It covers them.
uniform float snow = 0.0;
// Unless this is so large that snow only lies on them: how much of it stays bare, as a share. Out of a roof needles stick everywhere.
uniform float stays_bare = 0.0;

const float HIGHEST = 4.0;

varying float down;
varying vec2 place;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	down = VERTEX.y;
	place = VERTEX / tile_px;
	VERTEX.y -= COLOR.a * HIGHEST * tile_px * slant;
	COLOR.a = 1.0;
}

void fragment() {
	vec4 seen = texture(TEXTURE, UV);
	bool is_shadow = COLOR.r + COLOR.g + COLOR.b < 0.01;
	float shows = is_shadow || stays_bare <= 0.0 ? 1.0 - smoothstep(0.35, 0.9, snow) : 1.0;
	vec3 colour = seen.rgb * COLOR.rgb;
	if (snow > 0.0 && shows > 0.0 && !is_shadow && stays_bare > 0.0) {
		// In patches first, like on the ground, and then nearly everywhere. It is lit like what it lies on.
		float lies = value_noise(place * 2.1) * 0.65 + value_noise(place * 11.0) * 0.35;
		float light = dot(colour, vec3(0.45));
		colour = mix(colour, vec3(0.88, 0.92, 0.97) * clamp(0.72 + light, 0.0, 1.06), smoothstep(lies - 0.12, lies + 0.12, snow * (1.3 - stays_bare)) * 0.94);
	}
	COLOR = vec4(colour, seen.a * (is_shadow ? 0.4 : 1.0) * shows * step(between.x, down) * step(down, between.y));
}
