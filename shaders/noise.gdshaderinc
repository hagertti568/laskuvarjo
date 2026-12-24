// Sama maasto kuin scripts/terrain_math.gd. Jos muutat toista, muuta myös toinen.
uniform vec2 seed_offset = vec2(0.0);

float hash2(ivec2 p) {
	uint n = uint(p.x) * 1597334677u ^ uint(p.y) * 3812015801u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	n ^= n >> 13u;
	return float(n >> 8u) / 16777216.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p), f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	ivec2 q = ivec2(i);
	return mix(mix(hash2(q), hash2(q + ivec2(1, 0)), u.x),
			mix(hash2(q + ivec2(0, 1)), hash2(q + ivec2(1, 1)), u.x), u.y);
}

vec2 next_octave(vec2 p) {
	return vec2(0.8 * p.x + 0.6 * p.y, -0.6 * p.x + 0.8 * p.y) * 2.03 + 17.1;
}

float fbm(vec2 p, int octaves) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < octaves; i++) {
		s += a * vnoise(p);
		p = next_octave(p);
		a *= 0.5;
	}
	return s;
}

float raw_height(vec2 p) {
	float h = (fbm(p / 5200.0 + seed_offset, 5) - 0.43) * 560.0;
	return mix(14.0, h, smoothstep(350.0, 1300.0, length(p)));
}

float forest_at(vec2 p, float h) {
	float f = fbm(p / 1400.0 + 9.3 + seed_offset, 3);
	float edge = length(p) + (vnoise(p / 60.0) - 0.5) * 90.0;
	return smoothstep(0.40, 0.46, f) * smoothstep(230.0, 330.0, edge) * smoothstep(1.0, 4.0, h);
}

const float HOUSE_CELL = 62.0;

// Talon paikka ruudussa: xy = sijainti, z = 1 jos ruudussa on talo.
vec3 house_at(ivec2 id) {
	vec2 p = (vec2(id) + 0.25 + 0.5 * vec2(hash2(id + 11), hash2(id + 23))) * HOUSE_CELL;
	float village = smoothstep(0.62, 0.78, vnoise(p / 2300.0 + 5.0 + seed_offset));
	float on = max(step(hash2(id + 77), village * 0.42), step(0.988, hash2(id + 99)));
	if (on < 0.5 || length(p) < 480.0) return vec3(p, 0.0);
	float h = raw_height(p);
	if (h < 3.0 || forest_at(p, h) > 0.35) return vec3(p, 0.0);
	return vec3(p, 1.0);
}
