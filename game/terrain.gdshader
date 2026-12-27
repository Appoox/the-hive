// game/terrain.gdshader
// Draws the nest as a cross-section through the soil (DESIGN.md §11.3):
// grainy soil darkening with depth, a darker band of packed earth around every
// cavity, air lighter than the soil so near-black ants stay readable, rounded
// rocks, and a strip of sky with a mound at every entrance above ground level.
//
// The terrain arrives as a texture with one texel per terrain cell, holding the
// same 3x3-smoothed densities the sim traces its outline from (R: solid,
// G: rock, B: spoil). Linear filtering interpolates them between cell centres,
// so the 0.5 level drawn here follows the outline ants crawl on. A is how far
// the cell has been dug, from 0 to 1.
shader_type canvas_item;

uniform sampler2D terrain_data : filter_linear, repeat_disable;
uniform vec2 map_size_px = vec2(1.0);
// How high soil is heaped up on top of the ground, in tiles, from left to right. That begins so far
// left of the map (x) and is so long (y), in pixels at 1x zoom. And how large a tile is. Without any the
// ground is flat, as in the icon (tools/draw_art.gd).
// The second channel is how much of what lies on top there is clay.
uniform sampler2D mounds : hint_default_black, filter_linear, repeat_disable;
uniform vec2 mounds_px = vec2(0.0, 1.0);
uniform float tile_px = 100.0;

uniform vec4 sky_colour : source_color;
uniform vec4 soil_colour : source_color;       // at ground level
uniform vec4 soil_deep_colour : source_color;  // at the bottom of the map
uniform vec4 open_colour : source_color;       // air at ground level
uniform vec4 open_deep_colour : source_color;  // air at the bottom of the map
uniform vec4 rim_colour : source_color;
uniform vec4 rock_colour : source_color;
uniform vec4 rock_edge_colour : source_color;
uniform vec4 spoil_colour : source_color;
uniform vec4 heap_colour : source_color;       // what has been carried out, on top of the ground
// Clay (sim/clay.gd): from how deep on the ground is made of it, in tiles, from left to right. And which cells have some on them: walls that
// ants have coated, and loose dirt that is clay.
uniform sampler2D clay_top : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D clay_data : hint_default_black, filter_linear, repeat_disable;
uniform bool has_clay = false;
uniform vec4 clay_colour : source_color = vec4(0.58, 0.31, 0.2, 1.0);        // in the ground
uniform vec4 loose_clay_colour : source_color = vec4(0.72, 0.42, 0.3, 1.0);  // dug up
uniform vec4 coat_colour : source_color = vec4(0.74, 0.45, 0.33, 1.0);       // on a wall
// How far into the soil the packed-earth band reaches, in density (0 to 0.5).
uniform float rim_width = 0.2;
uniform float grain_strength = 0.18;
uniform float clump_strength = 0.22;
// While the view tips over (Tipping): how much there is to see of the sky, because the surface comes up behind
// the slice, and how far that has closed, so that it is nothing but soil.
uniform float sky_opacity = 1.0;
uniform float closes = 0.0;
// How hard it rains, from 0 to 1, for how long it has, and how wet the ground is, and down to where, in pixels.
uniform float rain = 0.0;
uniform float rain_seconds = 0.0;
uniform vec4 drop_colour : source_color = vec4(0.85, 0.93, 1.0, 1.0);
uniform float wet = 0.0;
uniform float soaks_px = 1.0;
// How much snow lies on the ground, from 0 to 1, and whether it snows instead of raining.
uniform float snow = 0.0;
uniform bool snows = false;
// How cold it is in each tile, from 0 to 1 (Frost), and whether it is cold anywhere. The sim looks at that once a second,
// so this is what it was before as well, and how far it has gone from the one to the other.
uniform sampler2D frost : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D frost_before : hint_default_black, filter_linear, repeat_disable;
uniform float frost_share = 1.0;
uniform bool has_frost = false;

// Look constants in pixels at 1x zoom: fine grain a pixel or two across, clumps
// a few tiles across, and a slight wave along the ground. Art, not feel or balance, so
// they live here rather than in tuning.json.
const float GRAIN_SCALE_PX = 2.0;
const float FINE_GRAIN_SCALE_PX = 0.85;
const float CLUMP_SCALE_PX = 60.0;
// The size of the crumbs that soil under a dig breaks into, against its grain.
const float CRUMB_SCALE = 0.8;
const float GROUND_WAVE_PX = 4.0;
const float GROUND_WAVE_LENGTH_PX = 300.0;
// How far daylight reaches down an opening, and how much wider it has spread by
// there, to each side, for every pixel down.
const float DAYLIGHT_PX = 80.0;
const float DAYLIGHT_SPREAD = 0.6;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

// A hash without sin(): sin-based hashes break up on mobile GPUs at large
// coordinates.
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

// Three octaves, normalised back to 0..1.
float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 3; i++) {
		total += value_noise(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return total / 0.875;
}

// Fine grain, around zero and mostly within -0.5 to 0.5. Smooth noise at two
// sizes: one flat random shade per square, which is cheaper, shows as blocks
// once the camera zooms in.
float soil_grain(vec2 p) {
	float noise = value_noise(p / GRAIN_SCALE_PX) * 0.55 + value_noise(p / FINE_GRAIN_SCALE_PX + 31.7) * 0.45;
	// Smoothing and mixing pull the noise in toward its middle. 1.9 spreads it
	// back out to the contrast of flat random squares.
	return (noise - 0.5) * 1.9;
}

// How solid the very top of the ground is at `x`: below 0.5 there is an opening,
// whether the map has it there or somebody dug it.
float top_density(float x) {
	if (x < 0.0 || x > map_size_px.x) {
		return 1.0;
	}
	return texture(terrain_data, vec2(x / map_size_px.x, 0.0)).r;
}

// How high soil is heaped up at `x` on top of the ground.
float mound_at(float x) {
	return texture(mounds, vec2((x - mounds_px.x) / mounds_px.y, 0.5)).r * tile_px;
}

// Clay in the ground: red, fine and dense, in faint layers that go up and down with its top, and mottled with paler spots where water has
// stood for long.
vec3 clay_at(vec2 p, float below, float clumps, float grain, float depth) {
	float layers = value_noise(vec2(p.x / 90.0, below / 9.0));
	vec3 colour = clay_colour.rgb * (1.0 + clumps * 0.9 + grain * 0.8) * (0.92 + 0.16 * layers);
	vec2 bent = p + (vec2(value_noise(p / 11.0), value_noise(p / 11.0 + 20.0)) - 0.5) * 13.0;
	float spots = value_noise(bent / vec2(31.0, 17.0) + 4.0) * 0.5 + value_noise(bent / vec2(12.0, 8.0) + 11.0) * 0.3 + value_noise(p / 3.4) * 0.2;
	float pale = smoothstep(0.55, 0.78, spots);
	colour = mix(colour, vec3(dot(colour, vec3(0.45, 0.4, 0.15))) * vec3(1.62, 1.44, 1.2), pale * 0.42);
	// Around those it is all the redder.
	colour = mix(colour, colour * vec3(1.1, 0.9, 0.83), smoothstep(0.42, 0.52, spots) * (1.0 - pale) * 0.6);
	return mix(colour, colour * vec3(0.4, 0.34, 0.32), depth * depth);
}

// How much daylight falls in at `p` through the openings above, from 0 to 1. It
// spreads on its way down, and is gone at DAYLIGHT_PX.
float daylight(vec2 p) {
	if (p.y > DAYLIGHT_PX) {
		return 0.0;
	}
	float light = 0.0;
	for (int i = -3; i <= 3; i++) {
		float x = p.x + float(i) / 3.0 * max(p.y, 0.0) * DAYLIGHT_SPREAD;
		light += 1.0 - smoothstep(0.45, 0.55, top_density(x));
	}
	return light / 7.0 * (1.0 - smoothstep(0.0, DAYLIGHT_PX, p.y));
}

// How thick snow lies on level ground, in pixels.
const float SNOW_PX = 7.0;

// Flakes that drift down before the sky, in three layers.
float drifting(vec2 p) {
	float seen = 0.0;
	for (int i = 0; i < 3; i++) {
		float near = 1.0 - float(i) * 0.25;
		float square = 21.0 * near;
		vec2 q = p + vec2(sin(rain_seconds * 0.7 + float(i) * 2.0 + p.y * 0.03) * 5.0, -rain_seconds * 26.0 * near) + float(i) * 37.0;
		vec2 cell = floor(q / square);
		if (hash(cell + float(i) * 5.1) < rain * 0.8) {
			vec2 at = (cell + 0.25 + 0.5 * vec2(hash(cell + 2.3), hash(cell + 9.4))) * square;
			seen = max(seen, 1.0 - smoothstep(0.5 * near, 1.15 * near, distance(q, at)));
		}
	}
	return seen;
}

// Drops that fall before the sky: how much of one there is at `p`.
float falling(vec2 p) {
	if (snows) {
		return drifting(p);
	}
	float seen = 0.0;
	for (int i = 0; i < 2; i++) {
		float apart = i == 0 ? 8.0 : 12.5;
		vec2 q = vec2(p.x - p.y * 0.1, p.y);
		float column = floor(q.x / apart);
		float own = hash(vec2(column, float(i) * 7.0 + 1.0));
		float down = q.y / 58.0 - rain_seconds * (5.0 + own * 1.5) + own * 9.0;
		float drop = floor(down);
		if (hash(vec2(column * 1.7 + float(i), drop)) < rain * 0.6) {
			float along = fract(down);
			float across = abs(fract(q.x / apart) - 0.5) * apart;
			seen = max(seen, smoothstep(0.5, 0.78, along) * (1.0 - smoothstep(0.78, 0.82, along)) * (1.0 - smoothstep(0.12, 0.42, across)));
		}
	}
	return seen;
}

void fragment() {
	vec2 p = local_px;

	// Ground level is the map's top edge, with a gentle wave and the mounds
	// heaped around the entrances. Above it is sky. At an opening nothing is heaped
	// up, so a mound becomes a crater around it. Its wall starts where the outline
	// ends, and is at its full height once the ground is as solid as its top gets:
	// with three cells of air above, two thirds.
	float wave = GROUND_WAVE_PX * (0.5 + 0.5 * sin(p.x / GROUND_WAVE_LENGTH_PX * 6.2831853));
	// Below that there is no need to look for mounds. The horizon is soft, so a little of it is
	// still under the top edge.
	float mound = p.y < 1.0 ? mound_at(p.x) : 0.0;
	float top = top_density(p.x);
	float ground = -(wave + mound) * smoothstep(0.5, 0.66, top);

	// Densities come from the texture inside the map. Anywhere else is solid
	// soil, matching the sim's rule that outside the grid is solid. Above the
	// ground, where it is not, the sky is drawn over it.
	vec2 uv = p / map_size_px;
	vec3 density = vec3(1.0, 0.0, 0.0);
	float dug = 0.0;
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		vec4 texel = texture(terrain_data, uv);
		density = texel.rgb;
		dug = texel.a;
	} else if (p.y < 0.0) {
		// What is heaped up is as solid as the ground it lies on.
		density.r = top;
	}
	float depth = clamp(p.y / map_size_px.y, 0.0, 1.0);

	// Soil darkens with depth and is broken up by clumps and fine grain.
	float clumps = (fbm(p / CLUMP_SCALE_PX) - 0.5) * clump_strength;
	float grain = soil_grain(p) * grain_strength;
	vec3 soil = mix(soil_colour.rgb, soil_deep_colour.rgb, depth) * (1.0 + clumps + grain);
	vec3 loose_dirt = spoil_colour.rgb * (1.0 + grain * 1.5);
	float has_coat = 0.0;
	if (has_clay && p.y > 0.0) {
		// The border is not sharp: the one goes over into the other in rags.
		float below = p.y - texture(clay_top, vec2(clamp(uv.x, 0.0, 1.0), 0.5)).r * tile_px;
		float in_clay = smoothstep(-0.5, 0.5, below / 9.0 + (value_noise(p / 13.0) + value_noise(p / 4.1 + 3.0) * 0.5 - 0.75) * 1.7);
		if (in_clay > 0.0) {
			soil = mix(soil, clay_at(p, below, clumps, grain, depth), in_clay);
		}
		// In the middle of a wall or of a heap of it, and not only where it is soaked up by what lies around.
		has_coat = smoothstep(0.3, 0.62, texture(clay_data, clamp(uv, 0.0, 1.0)).r);
		loose_dirt = mix(loose_dirt, loose_clay_colour.rgb * (0.94 + grain * 1.1), max(has_coat, dug > 0.0 ? in_clay : 0.0));
	}
	// Soil being dug turns to loose dirt crumb by crumb: each crumb goes once the
	// digging passes a level of its own, so more of them have gone the nearer the
	// hole is to opening.
	if (dug > 0.0) {
		float level = clamp(soil_grain(p / CRUMB_SCALE) + 0.5, 0.0, 1.0);
		// From 0.1 to 0.9, so that none has gone at 0 and all have at 1.
		level = mix(0.1, 0.9, level);
		soil = mix(soil, loose_dirt, smoothstep(level - 0.1, level + 0.1, dug));
	}
	// What has been carried out and heaped up on top is loose, and lighter.
	if (p.y < 0.0 && mound > 0.0) {
		float clods = value_noise(p / 9.0) * 0.6 + value_noise(p / 3.1 + 5.3) * 0.4;
		vec3 heap = mix(heap_colour.rgb, loose_clay_colour.rgb, 0.85 * texture(mounds, vec2((p.x - mounds_px.x) / mounds_px.y, 0.5)).g) * (0.62 + 0.42 * clods) * (1.0 + grain);
		soil = mix(soil, heap, smoothstep(0.0, 0.22, (-p.y - wave) / tile_px + (clods - 0.5) * 0.16));
	}
	if (wet > 0.0) {
		soil *= 1.0 - 0.24 * wet * (1.0 - smoothstep(0.0, soaks_px, max(p.y, 0.0)));
	}
	vec3 plain = soil;
	// Packed earth: soil just inside a cavity's edge is darker.
	float packed = 1.0 - smoothstep(0.5, 0.5 + rim_width, density.r);
	soil = mix(soil, rim_colour.rgb, packed * 0.85);
	if (has_coat > 0.0) {
		// A wall that has been coated is smooth, with the marks of many jaws, and a little lighter where it faces the open.
		float marks = value_noise(p / vec2(2.6, 2.6)) * 0.6 + value_noise(p / 1.1 + 5.0) * 0.4;
		vec3 coat = coat_colour.rgb * (0.7 + 0.34 * marks) * mix(1.0, 0.62, depth) * (1.0 + 0.16 * (1.0 - smoothstep(0.5, 0.66, density.r)));
		soil = mix(soil, coat, has_coat * smoothstep(0.47, 0.56, density.r));
	}

	// Rock, with a darker edge, inside solid ground only.
	float rock_aa = max(fwidth(density.g), 1e-4);
	float rock = smoothstep(0.5 - rock_aa, 0.5 + rock_aa, density.g);
	float rock_edge = 1.0 - smoothstep(0.5, 0.62, density.g);
	vec3 stone = mix(rock_colour.rgb, rock_edge_colour.rgb, rock_edge) * (1.0 + grain * 0.5);
	soil = mix(soil, stone, rock);

	float cold = 0.0;
	if (has_frost && uv.y >= 0.0) {
		cold = mix(texture(frost_before, clamp(uv, 0.0, 1.0)).r, texture(frost, clamp(uv, 0.0, 1.0)).r, frost_share);
		// Frozen ground is paler and bluer, and crystals of ice glitter in it. It ends in rags, not along the tiles.
		vec2 ragged = clamp(uv + (vec2(value_noise(p / 19.0), value_noise(p / 19.0 + 9.0)) - 0.5) * tile_px * 1.9 / map_size_px, 0.0, 1.0);
		float hard = smoothstep(0.2, 0.75, mix(texture(frost_before, ragged).r, texture(frost, ragged).r, frost_share));
		soil = mix(soil, soil * vec3(0.78, 0.92, 1.12) + vec3(0.05, 0.075, 0.11), hard * 0.75);
		soil += vec3(0.2, 0.24, 0.3) * hard * step(0.986, hash(floor(p * 1.1)));
	}

	// Air, with loose dug dirt where there is spoil.
	vec3 air = mix(open_colour.rgb, open_deep_colour.rgb, depth);
	// Needles over the hole (Roof) let only a little of it through.
	float light_in = daylight(p) * (1.0 - 0.82 * texture(mounds, vec2((p.x - mounds_px.x) / mounds_px.y, 0.5)).b);
	air = mix(air, sky_colour.rgb, light_in);
	float drops = rain > 0.0 && (p.y < 0.0 || light_in > 0.0) ? falling(p) : 0.0;
	air = mix(air, drop_colour.rgb, drops * light_in * 0.7);
	float spoil = smoothstep(0.45, 0.6, density.b);
	air = mix(air, loose_dirt * 0.94, spoil * 0.92);
	if (cold > 0.0) {
		air = mix(air, air * vec3(0.74, 0.88, 1.06) + vec3(0.02, 0.05, 0.09), smoothstep(0.15, 0.8, cold) * 0.85);
	}

	// Antialiased edge between air and ground at the outline (density 0.5).
	float aa = max(fwidth(density.r), 1e-4);
	float solid = smoothstep(0.5 - aa, 0.5 + aa, density.r);
	vec3 colour = mix(mix(air, soil, solid), plain, closes);
	if (cold > 0.0 && closes < 1.0) {
		// Hoarfrost grows from the walls into the air: a crust, and needles that stand out from it, longer the colder it is.
		float grown = smoothstep(0.3, 0.85, cold);
		float needles = value_noise(p / 1.5) * 0.5 + value_noise(p / 3.7 + 7.0) * 0.5;
		float reach = mix(0.5, 0.2, grown) + (needles - 0.5) * 0.42 * grown;
		float rime = smoothstep(reach, reach + 0.06, density.r) * (1.0 - smoothstep(0.52, 0.8, density.r + (needles - 0.5) * 0.3));
		colour = mix(colour, vec3(0.84, 0.92, 1.0) * (0.8 + 0.32 * needles), rime * smoothstep(0.0, 0.35, grown) * 0.92 * (1.0 - closes));
	}

	// Snow lies on top of it, thinner where it is steep.
	if (snow > 0.0 && p.y < 4.0) {
		float steep = abs(mound_at(p.x + 3.0) - mound_at(p.x - 3.0)) / 6.0;
		float thick = SNOW_PX * snow * (1.0 - 0.6 * smoothstep(0.2, 0.9, steep)) * smoothstep(0.5, 0.66, top) * (0.8 + 0.4 * value_noise(vec2(p.x / 17.0, 3.0)));
		float over = ground - thick;
		colour = mix(colour, vec3(0.88, 0.92, 0.97) * (0.94 + 0.12 * value_noise(p / 5.0)), smoothstep(over - 0.75, over + 0.75, p.y) * (1.0 - smoothstep(ground - 0.4, ground + 0.8, p.y))
				* smoothstep(0.0, 1.5, thick));
		ground = over;
	}
	// Sky above ground level, with a soft horizon.
	float sky = 1.0 - smoothstep(ground - 0.75, ground + 0.75, p.y);
	colour = mix(colour, mix(sky_colour.rgb, drop_colour.rgb, drops * (snows ? 0.9 : 0.55)), sky);

	COLOR = vec4(colour, mix(1.0, sky_opacity, sky));
}
