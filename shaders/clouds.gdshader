shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "noise.gdshaderinc"

uniform vec2 center = vec2(0.0);
uniform float altitude = 2500.0;
uniform float area = 26000.0;
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.6);
varying float fade;
varying vec2 seedv;

void vertex() {
	int cluster = INSTANCE_ID / 4;
	ivec2 id = ivec2(cluster, INSTANCE_ID * 7 + 3);
	vec2 base = vec2(hash2(ivec2(cluster, 1)), hash2(ivec2(cluster, 2))) * area;
	base += (vec2(hash2(id), hash2(id + 91)) - 0.5) * 1100.0;
	vec2 p = mod(base - center + area * 0.5, area) - area * 0.5 + center;
	float size = 480.0 + 620.0 * hash2(id + 17);
	vec3 wpos = vec3(p.x, altitude + (hash2(id + 41) - 0.5) * 260.0, p.y);
	vec3 v = (VIEW_MATRIX * vec4(wpos, 1.0)).xyz;
	float dist = length(v);
	fade = (1.0 - smoothstep(area * 0.36, area * 0.49, length(p - center))) * smoothstep(120.0, 800.0, dist);
	// Sivulta katsottuna pilvi on litteä, ylhäältä pyöreä.
	float flat_side = mix(0.42, 1.0, smoothstep(0.1, 0.7, abs(CAMERA_POSITION_WORLD.y - wpos.y) / max(dist, 1.0)));
	v.xy += VERTEX.xy * vec2(1.0, flat_side) * size;
	VERTEX = v;
	seedv = vec2(hash2(id + 7), hash2(id + 8)) * 60.0;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float n = fbm(UV * 3.2 + seedv, 4);
	float a = smoothstep(0.42, 0.85, (1.0 - length(q)) * 0.75 + n * 0.95 - 0.10);
	ALBEDO = mix(shade, lit, clamp(0.35 - q.y * 0.45 + n * 0.6, 0.0, 1.0));
	ALPHA = a * fade * 0.8;
}
