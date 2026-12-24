shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "noise.gdshaderinc"

uniform float cell = 12.0;        // ruudun koko (m)
uniform float half_size = 768.0;  // tason puolikas (m)
uniform vec4 hole = vec4(0.0);    // tarkemman tason peittämä alue: min.xz, max.xz
uniform float snow = 0.0;
uniform float night = 0.0;

varying vec2 wp;
varying vec3 wn;

float surface(vec2 p) { return max(raw_height(p), 0.0); }

void vertex() {
	vec2 local = VERTEX.xz;
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float h;
	// Reunapisteet mukautetaan harvempaan tasoon, jotta saumaan ei tule rakoa.
	float c4 = cell * 4.0;
	if (abs(local.x) > half_size - 0.5 * cell) {
		float a = floor(p.y / c4 + 0.001) * c4;
		h = mix(surface(vec2(p.x, a)), surface(vec2(p.x, a + c4)), (p.y - a) / c4);
	} else if (abs(local.y) > half_size - 0.5 * cell) {
		float a = floor(p.x / c4 + 0.001) * c4;
		h = mix(surface(vec2(a, p.y)), surface(vec2(a + c4, p.y)), (p.x - a) / c4);
	} else {
		h = surface(p);
	}
	float e = max(cell, 24.0);
	wn = normalize(vec3(h - surface(p + vec2(e, 0.0)), e * 0.6, h - surface(p + vec2(0.0, e))));
	VERTEX.y = h;
	NORMAL = vec3(0.0, 1.0, 0.0);
	wp = p;
}

void fragment() {
	if (wp.x > hole.x && wp.y > hole.y && wp.x < hole.z && wp.y < hole.w) discard;
	float px = max(length(dFdx(wp)), length(dFdy(wp)));   // pikselin koko maassa (m)
	float h = raw_height(wp);
	float water = 1.0 - smoothstep(-px * 0.04 - 0.1, px * 0.04 + 0.1, h);
	float forest = forest_at(wp, h);

	// Pellot: kiertyneet, erisävyiset lohkot
	vec2 fp = vec2(0.93 * wp.x + 0.37 * wp.y, -0.37 * wp.x + 0.93 * wp.y);
	fp += (vnoise(wp / 420.0) - 0.5) * 160.0;
	vec2 cellp = fp / vec2(230.0, 150.0);
	float lot = hash2(ivec2(floor(cellp)));
	vec3 field = mix(vec3(0.17, 0.20, 0.075), vec3(0.34, 0.29, 0.13), smoothstep(0.35, 0.95, lot));
	field = mix(field, vec3(0.13, 0.10, 0.07), step(0.86, lot));
	vec2 fe = min(fract(cellp), 1.0 - fract(cellp)) * vec2(230.0, 150.0);
	field *= mix(0.72, 1.0, smoothstep(2.0, 4.0 + px, min(fe.x, fe.y)));
	float near_detail = 1.0 - smoothstep(0.2, 1.2, px);
	field *= mix(1.0, 0.66 + 0.78 * fbm(wp * 1.1, 3), near_detail);
	field *= mix(1.0, 0.8 + 0.4 * vnoise(wp / 9.0), 1.0 - smoothstep(4.0, 14.0, px));
	// Maalialueen nurmi
	field = mix(vec3(0.155, 0.185, 0.07) * (0.8 + 0.4 * vnoise(wp / 5.0)), field, smoothstep(180.0, 300.0, length(wp)));

	vec3 trees = mix(vec3(0.030, 0.055, 0.026), vec3(0.060, 0.085, 0.034), vnoise(wp / 340.0 + 3.0));
	trees *= mix(1.0, 0.45 + 1.1 * vnoise(wp / 5.5), 1.0 - smoothstep(3.0, 9.0, px));

	vec3 field_snow = vec3(0.74, 0.78, 0.84) * (0.93 + 0.07 * lot);
	vec3 trees_snow = mix(trees * 1.5 + 0.03, vec3(0.42, 0.46, 0.50), 0.32);
	field = mix(field, field_snow, snow);
	trees = mix(trees, trees_snow, snow);
	vec3 col = mix(field, trees, forest);

	// Tiet
	float r1 = abs(wp.x - 460.0 - 260.0 * sin(wp.y / 1700.0)) - 4.0;
	float r2 = abs(wp.y + 900.0 - 420.0 * sin(wp.x / 2600.0)) - 4.0;
	float road = 1.0 - smoothstep(0.0, 1.0 + px, min(r1, r2));
	road *= clamp(8.0 / max(px, 8.0) * 1.4, 0.0, 1.0);
	col = mix(col, mix(vec3(0.20, 0.19, 0.18), vec3(0.45, 0.46, 0.48), snow), road * 0.85);

	vec3 lake = mix(vec3(0.012, 0.035, 0.050), vec3(0.66, 0.72, 0.80), snow);
	col = mix(col, lake, water);
	ALBEDO = col;
	ROUGHNESS = mix(0.96, mix(0.16, 0.55, snow), water);
	SPECULAR = mix(0.12, 0.5, water);
	vec3 n = wn;
	float bump = near_detail * (1.0 - water) * mix(0.35, 0.16, snow);
	n.xz += bump * vec2(fbm(wp * 0.45, 3) - 0.44, fbm(wp * 0.45 + 31.0, 3) - 0.44);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), water));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Kylien valot yöllä
	if (night > 0.01) {
		float village = smoothstep(0.66, 0.80, vnoise(wp / 2300.0 + 5.0 + seed_offset)) * smoothstep(500.0, 800.0, length(wp));
		vec2 q = wp / 70.0;
		vec2 id = floor(q);
		float on = step(0.35 + 0.6 * vnoise(wp / 260.0), hash2(ivec2(id) + 77));
		vec2 c = vec2(hash2(ivec2(id) + 11), hash2(ivec2(id) + 23)) * 0.6 + 0.2;
		float size = max(2.5, px * 0.8);
		float d = length((q - id - c) * 70.0);
		float lum = on * village * (1.0 - water) * (1.0 - smoothstep(size * 0.4, size, d)) * min(1.0, 14.0 / size);
		EMISSION = mix(vec3(1.0, 0.62, 0.28), vec3(0.9, 0.95, 1.0), step(0.8, hash2(ivec2(id) + 5))) * lum * night * 2.2;
	}
}
