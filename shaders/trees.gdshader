shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "noise.gdshaderinc"

// Puut sijoitetaan kokonaan näytönohjaimella: instanssin numero -> maastoruutu.
uniform vec2 center = vec2(0.0);
uniform int side = 128;
uniform float spacing = 8.0;
uniform float snow = 0.0;
varying float tint;
varying float lift;

void vertex() {
	ivec2 g = ivec2(INSTANCE_ID % side, INSTANCE_ID / side) - side / 2;
	vec2 cellp = floor(center / spacing) + vec2(g);
	ivec2 id = ivec2(cellp);
	vec2 p = (cellp + vec2(hash2(id), hash2(id + 501))) * spacing;
	float h = raw_height(p);
	float f = forest_at(p, h);
	float keep = step(hash2(id + 907) * 0.9 + 0.08, f);
	float edge = 1.0 - smoothstep(0.80, 0.98, length(p - center) / (float(side) * spacing * 0.5));
	float s = (0.65 + 0.75 * hash2(id + 1301)) * keep * edge;
	float a = hash2(id + 77) * 6.283;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	lift = VERTEX.y / 13.0;
	vec3 v = VERTEX * s;
	v.xz = r * v.xz;
	NORMAL.xz = r * NORMAL.xz;
	VERTEX = v + vec3(p.x, h - 0.2, p.y);
	tint = hash2(id + 33);
}

void fragment() {
	vec3 col = mix(vec3(0.030, 0.060, 0.026), vec3(0.075, 0.105, 0.040), tint) * (0.45 + 0.9 * lift);
	col = mix(vec3(0.09, 0.065, 0.045), col, step(0.09, lift));
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = mix(col, vec3(0.70, 0.74, 0.80), snow * smoothstep(0.15, 0.6, up) * 0.75);
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
}
