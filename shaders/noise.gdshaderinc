// Sama maasto kuin scripts/terrain_math.gd. Jos muutat toista, muuta myös toinen.
uniform vec2 seed_offset = vec2(0.0);
uniform vec4 coast = vec4(0.0);   // rannikko: suunta sisämaahan (xz), maalialueen etäisyys rannasta (m), päällä 0/1
uniform vec3 dz = vec3(14.0, 350.0, 1300.0);   // maalialue: korkeus, tasaisen alueen säde, luonnollisen maaston säde
uniform float mountain = 0.0;                  // 1 = vuoristo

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

// Aavikkorannikko: loiva ranta, hiekkasärkät ja jokisuiston uomat.
float coast_height(vec2 p) {
	float e = dot(p, coast.xy) + coast.z + (fbm(p / 7000.0 + seed_offset, 4) - 0.43) * 9000.0;
	float h = e > 0.0 ? 45.0 * e / (e + 9000.0) : max(e * 0.007, -60.0);
	h += (fbm(p / 1900.0 + seed_offset + 5.0, 4) - 0.46) * 34.0 * smoothstep(-5000.0, 400.0, e);
	vec2 q = p / 2900.0 + (vec2(vnoise(p / 1500.0), vnoise(p / 1500.0 + 30.0)) - 0.5) * 0.9;
	float arm = 1.0 - smoothstep(0.012, 0.075, abs(vnoise(q + seed_offset + 60.0) - 0.5));
	return h - arm * 15.0 * smoothstep(-3500.0, -500.0, e) * (1.0 - smoothstep(2500.0, 7000.0, e));
}

// Terävät harjanteet, joiden väliin jää syviä laaksoja.
float mountain_height(vec2 p) {
	vec2 q = p / 7200.0 + seed_offset + (vec2(vnoise(p / 4100.0), vnoise(p / 4100.0 + 30.0)) - 0.5) * 0.35;
	float s = 0.0, a = 0.5, w = 1.0;
	for (int i = 0; i < 7; i++) {
		float n = 1.0 - abs(vnoise(q) * 2.0 - 1.0);
		n *= n * w;
		s += n * a;
		w = clamp(n * 1.8, 0.0, 1.0);
		q = next_octave(q);
		a *= 0.5;
	}
	return s * 3600.0 - 650.0;
}

float raw_height(vec2 p) {
	float h;
	if (mountain > 0.5) h = mountain_height(p);
	else if (coast.w > 0.5) h = coast_height(p);
	else h = (fbm(p / 5200.0 + seed_offset, 5) - 0.43) * 560.0;
	return mix(dz.x, h, smoothstep(dz.y, dz.z, length(p)));
}

float forest_at(vec2 p, float h) {
	float f = fbm(p / 1400.0 + 9.3 + seed_offset, 3);
	float edge = length(p) + (vnoise(p / 60.0) - 0.5) * 90.0;
	f -= coast.w * 0.17;               // rannikolla vain pensaslaikkuja
	return smoothstep(0.40, 0.46, f) * smoothstep(230.0, 330.0, edge) * smoothstep(1.0, 4.0, h) * (1.0 - mountain * smoothstep(850.0, 1150.0, h));
}

const float HOUSE_CELL = 62.0;

// Talon paikka ruudussa: xy = sijainti, z = 1 jos ruudussa on talo.
vec3 house_at(ivec2 id) {
	vec2 p = (vec2(id) + 0.25 + 0.5 * vec2(hash2(id + 11), hash2(id + 23))) * HOUSE_CELL;
	float village = smoothstep(0.62, 0.78, vnoise(p / 2300.0 + 5.0 + seed_offset));
	village *= 1.0 - 0.95 * coast.w;
	if (mountain > 0.5) return vec3(p, 0.0);
	float on = max(step(hash2(id + 77), village * 0.42), step(0.988 + 0.0105 * coast.w, hash2(id + 99)));
	if (on < 0.5 || length(p) < 480.0) return vec3(p, 0.0);
	float h = raw_height(p);
	if (h < 3.0 || forest_at(p, h) > 0.35) return vec3(p, 0.0);
	return vec3(p, 1.0);
}
