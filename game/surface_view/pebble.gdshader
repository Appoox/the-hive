// game/surface_view/pebble.gdshader
// The small stones on the surface (PebbleRenderer), from the picture that PebblePictures has. COLOR.rgb is their tint, black for a shadow,
// and COLOR.a how high the ground is where one lies, as a share of HIGHEST tiles. The view may tip over (Tipping), as in obstacle.gdshader.
shader_type canvas_item;

uniform float slant = 0.0;
uniform vec2 between = vec2(-1e9, 1e9);
uniform float tile_px = 100.0;
// How much snow lies, from 0 to 1. It covers them.
uniform float snow = 0.0;

const float HIGHEST = 4.0;

varying float down;

void vertex() {
	down = VERTEX.y;
	VERTEX.y -= COLOR.a * HIGHEST * tile_px * slant;
	COLOR.a = 1.0;
}

void fragment() {
	vec4 seen = texture(TEXTURE, UV);
	bool is_shadow = COLOR.r + COLOR.g + COLOR.b < 0.01;
	COLOR = vec4(seen.rgb * COLOR.rgb, seen.a * (is_shadow ? 0.4 : 1.0) * (1.0 - smoothstep(0.35, 0.9, snow)) * step(between.x, down) * step(down, between.y));
}
