shader_type spatial;
render_mode cull_disabled;

// UV.x = jänneväli 0..1, UV.y = jänne 0 (etureuna)..1 (takareuna), UV2.x = seuraa kangasta 0..1
uniform float inflate = 1.0;
uniform float brake_l = 0.0;
uniform float brake_r = 0.0;
uniform vec3 color_a : source_color = vec3(0.29, 0.30, 0.21);
uniform vec3 color_b : source_color = vec3(0.23, 0.24, 0.17);
uniform float lines = 0.0;

void vertex() {
	float w = UV2.x;
	float k = smoothstep(0.0, 1.0, inflate);
	float b = mix(brake_l, brake_r, smoothstep(0.35, 0.65, UV.x));
	VERTEX.y -= w * b * pow(UV.y, 3.0) * 0.85;
	VERTEX.z -= w * b * pow(UV.y, 3.0) * 0.35;
	VERTEX.x *= mix(1.0, mix(0.10, 1.0, k), w);
	VERTEX.y += w * (1.0 - k) * 0.8;
	float flut = (0.015 + 0.35 * (1.0 - k) * step(0.02, inflate)) * w;
	VERTEX.y += flut * sin(TIME * 23.0 + UV.x * 31.0 + UV.y * 9.0);
	VERTEX.x += flut * 0.6 * sin(TIME * 19.0 + UV.y * 14.0);
}

void fragment() {
	float cell = UV.x * 9.0;
	float seam = smoothstep(0.03, 0.06, abs(fract(cell) - 0.5) * -1.0 + 0.5);
	vec3 c = mix(color_a, color_b, step(1.0, mod(floor(cell), 2.0)));
	ALBEDO = mix(c * mix(0.6, 1.0, seam), vec3(0.32, 0.33, 0.28), lines);
	vec2 rip = abs(fract(UV * vec2(9.4, 3.7) * 6.0) - 0.5);
	float grid = 1.0 - smoothstep(0.0, 0.05 + fwidth(UV.x) * 56.0, 0.5 - max(rip.x, rip.y));
	ALBEDO *= 1.0 - 0.16 * grid * (1.0 - lines) * clamp(0.02 / (fwidth(UV.x) * 9.4 + 0.001), 0.0, 1.0);
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.20, 0.21, 0.12) * (1.0 - lines);
}
