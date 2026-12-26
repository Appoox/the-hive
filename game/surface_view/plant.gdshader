// game/surface_view/plant.gdshader
// The leaves and blossoms of plants (DESIGN.md §10.8, §11.3), from the pictures that PlantPictures has. PlantRenderer gives it a square
// for each of them, already turned the way it lies.
//
// COLOR.rgb is the colour of a leaf, and COLOR.a how high it is above the ground, as a share of HIGHEST: that is how it stands up when
// the view tips over (Tipping), and how far the wind moves it.
shader_type canvas_item;

uniform float tile_px = 32.0;
// How far up something is seen for every tile that it is high, as Tipping.relief says. From above that is 0.
uniform float slant = 0.0;
// Where the wind blows to, how far it moves a leaf that is a tile high, in tiles, and the time that has gone by.
uniform vec2 wind = vec2(0.0);
uniform float seconds = 0.0;
// Where the player's ant is, in pixels, how far around it one can see through the leaves, and how well, from 0 to 1.
uniform vec2 clear_at = vec2(-1e6);
uniform float clear_px = 1.0;
uniform float clear_share = 0.0;
// Fruit comes from a picture that is in colour throughout. It is round, so it is as high in the picture as it is wide, however flat the view
// makes the ground: COLOR.r says how far below its middle this corner is, in pixels.
uniform bool is_fruit = false;
uniform float flatness = 1.0;
// Whether leaves have colours of their own (PlantPictures.LEAVES_ARE_PAINTED). Then COLOR only says how those change in the course of a year.
uniform bool leaves_are_painted = false;
// Its shadow: only its shape counts then, and how high it is says how far aside it falls, in tiles for every tile.
uniform bool is_shadow = false;
// Whatever is beyond a notch leans over at that, or is falling (Cutting, DESIGN.md §10.11): its places in the picture are 2 further to the right.
// Where the hinge is and how high, in tiles from the middle of the plant, to which side it tips, and how far, in radians. Limbs.tip_over has the same.
uniform vec3 hinge = vec3(0.0);
uniform vec2 tips_to = vec2(1.0, 0.0);
uniform float tipped = 0.0;
uniform vec2 falls = vec2(0.13, 0.19);

// While the view leans over (Leaning): where the horizon is, and how far beyond it one still sees anything, in the pixels of the picture. Whatever
// stands beyond it is drawn as if it stood on it, and goes over into the colour of the air there.
uniform float horizon = -1e9;
uniform float furthest = 400.0;
uniform vec4 haze_colour : source_color = vec4(0.0);

const float HIGHEST = 6.0;
const float UPPER = 2.0;
const vec3 LIGHT_FROM = vec3(-0.42, -0.62, 0.66);
const float GONE = 0.8;

// How much of the air there is before it, right at the horizon and at the furthest.
const vec2 HAZY = vec2(0.3, 0.86);

varying vec2 at;
varying vec3 tint;
varying float beyond;

void vertex() {
	float high = COLOR.a * HIGHEST;
	tint = is_fruit ? vec3(1.0) : COLOR.rgb;
	if (is_fruit) {
		VERTEX.y += COLOR.r * (1.0 / max(flatness, 0.05) - 1.0);
	}
	COLOR = vec4(1.0);
	if (UV.x > UPPER * 0.75) {
		UV.x -= UPPER;
		float ahead = dot(VERTEX / tile_px - hinge.xy, tips_to);
		float up = high - hinge.z;
		VERTEX += tips_to * (ahead * cos(tipped) + up * sin(tipped) - ahead) * tile_px;
		high = max(hinge.z * (1.0 - smoothstep(PI / 3.0, PI / 2.0, tipped)) + up * cos(tipped) - ahead * sin(tipped), 0.02);
	}
	// Each part of a plant sways in its own time, and what is higher sways further.
	float own = VERTEX.x * 0.021 + VERTEX.y * 0.017;
	VERTEX += wind * high * tile_px * (0.45 + 0.55 * sin(seconds * 1.6 + own) + 0.3 * sin(seconds * 3.7 + own * 2.3));
	if (is_shadow) {
		VERTEX += falls * high * tile_px;
	} else {
		VERTEX.y -= high * tile_px * slant;
	}
	beyond = horizon - MODEL_MATRIX[3].y;
	if (beyond > 0.0) {
		VERTEX.y += beyond / length(MODEL_MATRIX[1].xy);
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 seen = texture(TEXTURE, UV);
	float shown = seen.a;
	if (is_shadow) {
		// On the sky there is none.
		COLOR = vec4(0.0, 0.0, 0.0, shown * 0.2 * step(beyond, 0.0) * step(horizon, at.y));
	} else {
		// Which small cell of the picture this is, out of eight by eight (PlantPictures). Blossoms are in colour, and leaves are not.
		vec2 cell = floor(UV * 8.0);
		bool is_in_colour = is_fruit || leaves_are_painted || (cell.x > 3.5 && cell.y < 1.5) || (cell.x == 5.0 && cell.y == 3.0)
			|| (cell.y == 4.0 && (cell.x == 1.0 || cell.x == 4.0 || cell.x > 5.5)) || (cell.y == 5.0 && cell.x > 3.5);
		vec3 colour = seen.rgb * tint;
		if (!is_in_colour) {
			// Which way along the leaf goes on the screen, and which way across it.
			vec2 step_px = vec2(dFdx(at.x), dFdy(at.y));
			step_px = mix(step_px, vec2(1.0), vec2(equal(step_px, vec2(0.0))));
			vec2 along = normalize(vec2(dFdx(UV.x), dFdy(UV.x)) / step_px + vec2(1e-9, 0.0));
			vec2 across = normalize(vec2(dFdx(UV.y), dFdy(UV.y)) / step_px + vec2(0.0, 1e-9));
			vec2 facing = (seen.g * 2.0 - 1.0) * along + (seen.b * 2.0 - 1.0) * across;
			vec3 normal = normalize(vec3(facing, sqrt(max(1.0 - dot(facing, facing), 0.05))));
			vec3 light = normalize(LIGHT_FROM);
			float shine = pow(max(dot(normal, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 18.0);
			colour = tint * seen.r * (0.56 + 0.98 * max(dot(normal, light), 0.0)) * 1.3 + vec3(0.07, 0.075, 0.05) * shine;
		}
		shown *= 1.0 - clear_share * GONE * (1.0 - smoothstep(0.55, 1.0, distance(at, clear_at) / clear_px));
		if (haze_colour.a > 0.0) {
			float far = beyond / furthest;
			colour = mix(colour, haze_colour.rgb, haze_colour.a * (far > 0.0 ? mix(HAZY.x, HAZY.y, min(far * 1.4, 1.0)) : HAZY.x * smoothstep(-0.35, 0.0, far)));
			shown *= 1.0 - smoothstep(0.7, 1.0, far);
		}
		COLOR = vec4(colour, shown);
	}
}
