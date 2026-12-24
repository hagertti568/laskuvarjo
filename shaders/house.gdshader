shader_type spatial;
render_mode cull_disabled;
#include "noise.gdshaderinc"

// Talot ja ladot maastoruudukossa. COLOR.r = 0 seinä, 1 katto. UV = seinän koordinaatit metreinä.
uniform vec2 center = vec2(0.0);
uniform int side = 64;
uniform float snow = 0.0;
uniform float night = 0.0;
varying vec3 wall;
varying float barn;
varying float lamp;

void vertex() {
	ivec2 g = ivec2(INSTANCE_ID % side, INSTANCE_ID / side) - side / 2;
	ivec2 id = ivec2(floor(center / HOUSE_CELL)) + g;
	vec3 at = house_at(id);
	float a = hash2(id + 401) * 0.5 + floor(hash2(id + 402) * 2.0) * 1.5708;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	barn = step(0.66, hash2(id + 403));
	vec3 v = VERTEX * mix(vec3(1.0), vec3(1.25, 1.2, 1.7), barn) * at.z;
	v.xz = r * v.xz;
	NORMAL.xz = r * NORMAL.xz;
	VERTEX = v + vec3(at.x, max(raw_height(at.xy), 0.0) - 0.3, at.y);
	float t = hash2(id + 404);
	wall = t < 0.5 ? vec3(0.27, 0.060, 0.042) : (t < 0.72 ? vec3(0.52, 0.42, 0.22) : vec3(0.58, 0.57, 0.53));
	wall = mix(wall, vec3(0.23, 0.060, 0.045), barn);
	lamp = step(0.35, hash2(id + 405)) * (1.0 - barn);
}

void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 roof = mix(vec3(0.075, 0.072, 0.072), vec3(0.13, 0.075, 0.06), barn);
	roof = mix(roof, vec3(0.72, 0.76, 0.82), snow * smoothstep(0.3, 0.6, up));
	vec3 board = wall * (0.82 + 0.18 * step(0.12, fract(UV.x * 3.0)));
	vec2 w = vec2(abs(fract(UV.x / 2.6) - 0.5) * 2.6, abs(UV.y - 1.9));
	float frame = (1.0 - step(0.62, w.x)) * (1.0 - step(0.72, w.y)) * (1.0 - barn);
	float pane = (1.0 - step(0.50, w.x)) * (1.0 - step(0.60, w.y)) * (1.0 - barn);
	board = mix(board, vec3(0.62), frame);
	board = mix(board, vec3(0.03, 0.04, 0.05), pane);
	ALBEDO = mix(board, roof, clamp(COLOR.r, 0.0, 1.0));
	ROUGHNESS = mix(0.9, 0.2, pane * clamp(1.0 - COLOR.r, 0.0, 1.0));
	EMISSION = vec3(1.0, 0.58, 0.24) * pane * lamp * night * 1.6 * clamp(1.0 - COLOR.r, 0.0, 1.0);
}
