shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"

// Ylhäältä nähtävä yhtenäinen pilvikerros. Läheltä sen korvaavat yksittäiset pilvet.
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.6);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float cover = 0.5;
uniform float fade = 1.0;
varying vec2 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }

float puffs(vec2 p) {
	// Taitettu kohina antaa pyöreitä kumpareita.
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * (1.0 - abs(vnoise(p) * 2.0 - 1.0));
		p = next_octave(p);
		a *= 0.5;
	}
	return s;
}

void fragment() {
	float n = puffs(wp / 1500.0);
	vec2 step_dir = normalize(sun_dir.xz + 0.001) * 130.0;
	float n2 = puffs((wp + step_dir) / 1500.0);
	float big = fbm(wp / 9000.0 + 4.0, 3) / 0.875;
	float body = n * 0.55 + big * 0.75;
	float a = smoothstep(0.86 - cover * 0.6, 1.0 - cover * 0.6, body);
	float light = clamp(0.55 + (n - n2) * 2.6 + (n - 0.55) * 0.7, 0.0, 1.0);
	ALBEDO = mix(shade, lit, light);
	ALPHA = a * fade * 0.96;
}
