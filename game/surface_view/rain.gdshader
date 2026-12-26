// game/surface_view/rain.gdshader
// Rain on the surface, seen from above (DESIGN.md §10.5, §11.3): rings where drops hit the ground, and the drops
// themselves right before they do. One quad over whatever is on the screen. UV is the place, in tiles.
shader_type canvas_item;

// Whether this draws the drops, which are over everything, or the rings, which are on the ground.
uniform bool are_drops = false;
// How hard it rains, how thick the clouds are, both from 0 to 1, and for how long it has been going on.
uniform float rain = 0.0;
uniform float clouds = 0.0;
uniform float seconds = 0.0;
// Whether it snows instead.
uniform bool snows = false;
// While the view leans over (Leaning): how far, from 0 to 1, and how flat the ground is seen, as a share. Then one sees the drops fall.
uniform float leaned = 0.0;
uniform float flatness = 1.0;
uniform vec4 drop_colour : source_color = vec4(0.85, 0.93, 1.0, 1.0);
// What the light is like under clouds: laid over everything, as thick as its alpha says.
uniform vec4 cloud_colour : source_color = vec4(0.2, 0.25, 0.32, 0.3);

// How long a ring lasts, in seconds, how far it gets, in tiles, and how thick it is.
const float RING_LASTS = 0.55;
const float RING_REACHES = 0.2;
const float RING_WIDTH = 0.022;
// How long a drop is seen before that, in seconds, how far away it comes from, and how thick it is.
const float DROP_LASTS = 0.12;
const vec2 COMES_FROM = vec2(-0.5, -1.15);
const float DROP_WIDTH = 0.017;
// In how large squares there is one drop at a time, in tiles, for each layer of them.
const float SQUARES[3] = {0.55, 0.71, 0.93};

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// The drops of one layer at this place: how much of a ring, or of a drop, there is.
float layer(vec2 place, float square, float own_layer) {
	float seen = 0.0;
	// A ring reaches a little into the squares around it, and a drop comes from further away.
	int reach = are_drops ? 1 : 0;
	for (int y = -reach; y <= reach * 2; y++) {
		for (int x = -reach; x <= reach; x++) {
			vec2 cell = floor(place / square) + vec2(float(x), float(y));
			float own = hash(cell + own_layer * 17.3);
			// Each square has its next drop after a time of its own.
			float round_time = 0.8 + own * 0.9;
			float turn = seconds / round_time + own * 13.0;
			float number = floor(turn);
			float since = (turn - number) * round_time;
			if (hash(cell + number * 3.7 + own_layer) > rain) {
				continue;
			}
			vec2 at = (cell + 0.22 + 0.56 * vec2(hash(cell + number * 1.9 + 4.1), hash(cell + number * 2.3 + 8.6))) * square;
			if (are_drops) {
				if (since < DROP_LASTS) {
					// A short streak that comes down to where it hits.
					float down = since / DROP_LASTS;
					vec2 head = at + COMES_FROM * (1.0 - down);
					vec2 along = -COMES_FROM * 0.24;
					float t = clamp(dot(place - head + along, along) / dot(along, along), 0.0, 1.0);
					float off = distance(place, head - along + along * t);
					seen = max(seen, (1.0 - smoothstep(DROP_WIDTH * 0.4, DROP_WIDTH, off)) * (0.35 + 0.65 * t));
				}
			} else {
				float gone = (since - DROP_LASTS) / RING_LASTS;
				if (gone > 0.0 && gone < 1.0) {
					float off = abs(distance(place, at) - RING_REACHES * sqrt(gone));
					seen = max(seen, (1.0 - smoothstep(RING_WIDTH * 0.35, RING_WIDTH, off)) * (1.0 - gone) * (1.0 - gone));
				}
			}
		}
	}
	return seen;
}

// Flakes that sink toward the ground, seen from above: they sway, get smaller, and are gone.
float flakes(vec2 place, float square, float own_layer) {
	float seen = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = floor(place / square) + vec2(float(x), float(y));
			float own = hash(cell + own_layer * 17.3);
			float round_time = 2.4 + own * 1.6;
			float turn = seconds / round_time + own * 13.0;
			float number = floor(turn);
			float down = turn - number;
			if (hash(cell + number * 3.7 + own_layer) > rain * 0.85) {
				continue;
			}
			vec2 at = (cell + 0.25 + 0.5 * vec2(hash(cell + number * 1.9 + 4.1), hash(cell + number * 2.3 + 8.6))) * square;
			at += vec2(sin(seconds * 1.7 + own * 20.0) * 0.07, 0.0) + vec2(-0.16, -0.36) * (1.0 - down);
			float size = mix(0.062, 0.022, down);
			seen = max(seen, (1.0 - smoothstep(size * 0.45, size, distance(place, at))) * smoothstep(0.0, 0.15, down) * (1.0 - smoothstep(0.88, 1.0, down)));
		}
	}
	return seen;
}

// Drops, or flakes, that fall before whatever there is, as beside the nest (game/terrain.gdshader). `p` is in tiles of the picture.
float falling(vec2 p) {
	float seen = 0.0;
	if (snows) {
		for (int i = 0; i < 3; i++) {
			float near = 1.0 - float(i) * 0.25;
			float square = 0.66 * near;
			vec2 q = p + vec2(sin(seconds * 0.7 + float(i) * 2.0 + p.y * 0.95) * 0.16, -seconds * 0.8 * near) + float(i) * 11.7;
			vec2 cell = floor(q / square);
			if (hash(cell + float(i) * 5.1) < rain * 0.8) {
				vec2 at = (cell + 0.25 + 0.5 * vec2(hash(cell + 2.3), hash(cell + 9.4))) * square;
				seen = max(seen, 1.0 - smoothstep(0.016 * near, 0.036 * near, distance(q, at)));
			}
		}
		return seen;
	}
	for (int i = 0; i < 2; i++) {
		float apart = i == 0 ? 0.25 : 0.39;
		vec2 q = vec2(p.x - p.y * 0.1, p.y);
		float column = floor(q.x / apart);
		float own = hash(vec2(column, float(i) * 7.0 + 1.0));
		float down = q.y / 1.8 - seconds * (5.0 + own * 1.5) + own * 9.0;
		float number = floor(down);
		if (hash(vec2(column * 1.7 + float(i), number)) < rain * 0.6) {
			float along = fract(down);
			float across = abs(fract(q.x / apart) - 0.5) * apart;
			seen = max(seen, smoothstep(0.5, 0.78, along) * (1.0 - smoothstep(0.78, 0.82, along)) * (1.0 - smoothstep(0.004, 0.013, across)));
		}
	}
	return seen;
}

void fragment() {
	float seen = 0.0;
	for (int i = 0; i < 3; i++) {
		if (are_drops && leaned > 0.5) {
			seen = i == 0 ? falling(vec2(UV.x, UV.y * flatness)) : seen;
		} else if (snows) {
			seen = max(seen, are_drops ? flakes(UV + float(i) * 5.3, SQUARES[i], float(i)) : 0.0);
		} else {
			seen = max(seen, layer(UV + float(i) * 5.3, SQUARES[i], float(i)));
		}
	}
	if (are_drops) {
		float shade = cloud_colour.a * clouds;
		float light = seen * (snows ? 0.95 : 0.7);
		COLOR = vec4(mix(cloud_colour.rgb, drop_colour.rgb, light / max(light + shade * (1.0 - light), 1e-4)), light + shade * (1.0 - light));
	} else {
		COLOR = vec4(drop_colour.rgb, seen * 0.6);
	}
}
