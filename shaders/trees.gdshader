shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "noise.gdshaderinc"

// Puut sijoitetaan kokonaan näytönohjaimella: instanssin numero -> maastoruutu.
uniform vec2 center = vec2(0.0);
uniform int side = 150;
uniform float spacing = 7.0;
uniform float snow = 0.0;
uniform float birch = 0.0;      // 0 = kuusi, 1 = lehtipuu
uniform float height = 15.0;
varying float tint;
varying float lift;
varying float core;
varying vec3 op;
varying vec3 wn;

void vertex() {
	ivec2 g = ivec2(INSTANCE_ID % side, INSTANCE_ID / side) - side / 2;
	ivec2 id = ivec2(floor(center / spacing)) + g;
	vec2 p = (vec2(id) + vec2(hash2(id), hash2(id + 501))) * spacing;
	float s = 0.0;
	float h = 0.0;
	float leaf = smoothstep(0.45, 0.85, vnoise(p / 380.0 + 3.0)) * 0.55 + 0.08 + coast.w;
	float kind = step(hash2(id + 611), leaf);
	float edge = 1.0 - smoothstep(0.90, 1.0, length(p - center) / (float(side) * spacing * 0.5));
	if (abs(kind - birch) < 0.5 && edge > 0.0) {
		h = raw_height(p);
		float f = forest_at(p, h);
		float keep = step(hash2(id + 907) * 0.88 + 0.06, f);
		// Yksittäisiä puita peltojen reunoilla
		keep = max(keep, step(0.985 - 0.012 * coast.w, hash2(id + 77)) * step(2.0, h) * step(300.0, length(p)) * (1.0 - mountain * step(1000.0, h)));
		s = (0.55 + 0.75 * hash2(id + 1301)) * keep * edge * (1.0 - 0.62 * coast.w);     // rannikolla pensaita
	}
	float a = hash2(id + 77) * 6.283;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	lift = VERTEX.y / height;
	core = COLOR.r;
	op = VERTEX;
	vec3 v = VERTEX * s * vec3(0.85 + 0.35 * hash2(id + 55), 1.0, 0.85 + 0.35 * hash2(id + 56));
	v.xz = r * v.xz;
	v.xz += lift * lift * 0.12 * vec2(sin(TIME * 1.1 + p.x), cos(TIME * 0.9 + p.y));
	NORMAL.xz = r * NORMAL.xz;
	wn = NORMAL;
	VERTEX = v + vec3(p.x, h - 0.2, p.y);
	tint = hash2(id + 33);
}

void fragment() {
	// Reunojen pehmennys voi venyttää arvot pienen kolmion ulkopuolelle, joten ne rajataan.
	float lf = clamp(lift, 0.0, 1.0);
	float co = clamp(core, 0.0, 2.0);
	// Talvella lehtipuista näkyy vain harva oksisto.
	if (birch * snow > 0.5 && co < 1.5 && vnoise(vec2(op.x * 7.0 + op.z * 5.0, op.y * 2.2 + tint * 9.0)) < 0.66) discard;
	vec3 spruce = mix(vec3(0.020, 0.036, 0.020), vec3(0.042, 0.058, 0.026), tint);
	vec3 leafy = mix(vec3(0.046, 0.062, 0.024), vec3(0.090, 0.088, 0.034), tint * tint);
	leafy = mix(leafy, vec3(0.105, 0.088, 0.075), snow);
	vec3 col = mix(spruce, leafy, birch) * (0.35 + 0.95 * lf) * (0.35 + 0.9 * co);
	vec3 bark = mix(vec3(0.075, 0.055, 0.042), vec3(0.42, 0.40, 0.37), birch);
	col = mix(col, bark, step(1.5, co));
	// Vastakkaiset normaalit voivat kumota toisensa latvassa. Nollan normalisointi antaisi
	// viallisen pikselin, jonka hehku levittää valkoiseksi palloksi.
	float len2 = dot(wn, wn);
	vec3 n = len2 > 0.0001 ? wn / sqrt(len2) : vec3(0.0, 1.0, 0.0);
	float up = FRONT_FACING ? n.y : -n.y;
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? n : -n);
	ALBEDO = mix(col, vec3(0.62, 0.66, 0.72), snow * (1.0 - birch * 0.7) * smoothstep(0.1, 0.6, up) * smoothstep(0.35, 0.9, co) * step(co, 1.5) * 0.55);
	ALBEDO = clamp(ALBEDO, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.04;
}
