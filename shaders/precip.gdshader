shader_type spatial;
// Sade ja lumisade kameran ympärillä. Pisarat venyvät viivoiksi sen mukaan, kuinka nopeasti ne liikkuvat kameraan nähden.
render_mode unshaded, skip_vertex_transform, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform vec3 shift;             // kameran ja pisaroiden siirtymä jakojäännöksenä
uniform vec3 relative;          // pisaran nopeus kameraan nähden
uniform float strength = 0.0;
uniform float size = 0.02;
uniform float shutter = 0.01;
uniform vec3 tint : source_color = vec3(0.8);
const float BOX = 22.0;
varying float a;

void vertex() {
	vec3 p = mod(VERTEX * BOX - shift, BOX) - BOX * 0.5;
	float d = length(p);
	a = strength * smoothstep(0.6, 1.6, d) * (1.0 - smoothstep(7.0, 11.0, d));
	vec3 streak = relative * shutter;
	float l = length(streak);
	vec3 along = mat3(VIEW_MATRIX) * (l > 0.0001 ? streak / l : vec3(0.0, 1.0, 0.0));
	vec3 at = mat3(VIEW_MATRIX) * p;
	vec3 side = normalize(cross(along, at));
	float wide = size * (0.7 + 0.6 * fract(VERTEX.x * 57.0)) * max(1.0, d * 0.16);
	VERTEX = at + along * (UV.y - 0.5) * (l + wide) + side * (UV.x - 0.5) * wide;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	ALBEDO = tint;
	ALPHA = a * (1.0 - smoothstep(0.35, 1.0, abs(q.x))) * (1.0 - smoothstep(0.6, 1.0, abs(q.y)));
}
