shader_type spatial;
render_mode unshaded, skip_vertex_transform, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 cam_mod;    // kameran sijainti jakojäännöksenä
uniform vec3 velocity;
uniform float strength = 0.0;
const float BOX = 26.0;
varying float a;

void vertex() {
	vec3 p = mod(VERTEX * BOX - cam_mod, BOX) - BOX * 0.5;
	a = strength * smoothstep(2.0, 5.0, length(p)) * (1.0 - smoothstep(9.0, 13.0, length(p)));
	p += velocity * UV.x * 0.022;
	VERTEX = mat3(VIEW_MATRIX) * p;
}

void fragment() {
	ALBEDO = vec3(0.85, 0.9, 0.95);
	ALPHA = a;
}
