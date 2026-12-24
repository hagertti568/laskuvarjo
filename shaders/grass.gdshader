shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "noise.gdshaderinc"

uniform vec2 center = vec2(0.0);
uniform int side = 110;
uniform float spacing = 0.55;
uniform float snow = 0.0;
uniform vec4 bare = vec4(0.0);     // suorakulmio, jossa ei kasva ruohoa (talon lattia): x, z, x, z
varying float tip;
varying float tint;

void vertex() {
	ivec2 g = ivec2(INSTANCE_ID % side, INSTANCE_ID / side) - side / 2;
	ivec2 id = ivec2(floor(center / spacing)) + g;
	vec2 p = (vec2(id) + vec2(hash2(id), hash2(id + 71))) * spacing;
	float h = raw_height(p);
	float edge = 1.0 - smoothstep(0.6, 0.98, length(p - center) / (float(side) * spacing * 0.5));
	float s = (0.5 + 0.9 * hash2(id + 13)) * edge * step(0.5, h) * mix(1.0, step(0.72, hash2(id + 9)), max(snow, coast.w * 0.95));
	if (p.x > bare.x && p.y > bare.y && p.x < bare.z && p.y < bare.w) s = 0.0;
	float a = hash2(id + 5) * 6.283;
	tip = VERTEX.y / 0.42;
	vec3 v = VERTEX * s;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	v.x += tip * tip * 0.07 * sin(TIME * 2.2 + p.x * 0.6 + p.y * 0.35);
	VERTEX = v + vec3(p.x, max(h, 0.0) - 0.02, p.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	tint = hash2(id + 33);
}

void fragment() {
	vec3 c = mix(vec3(0.105, 0.125, 0.048), vec3(0.24, 0.215, 0.105), tint * 0.8);
	c = mix(c, vec3(0.34, 0.28, 0.17), max(snow, coast.w));
	ALBEDO = c * (0.45 + 0.75 * clamp(tip, 0.0, 1.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
