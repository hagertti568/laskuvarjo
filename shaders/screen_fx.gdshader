shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float nvg = 0.0;
uniform float tubes = 0.0;      // 1 = laitteen kaksi putkea rajaavat näkökentän
uniform float blackout = 0.0;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	vec2 q = (SCREEN_UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(q);
	if (nvg > 0.5) {
		// Valonvahvistin: valot hehkuvat, hämärä kuva rakeistuu.
		vec3 halo = textureLod(screen, SCREEN_UV, 4.5).rgb;
		float l = pow(dot(c, vec3(0.3, 0.6, 0.1)), 0.8) + 0.5 * smoothstep(0.45, 1.0, dot(halo, vec3(0.3, 0.6, 0.1)));
		vec2 cellp = floor(SCREEN_UV / SCREEN_PIXEL_SIZE / 1.6);
		float grain = h(cellp + floor(TIME * 24.0) * 7.3) + h(cellp * 0.5 + floor(TIME * 24.0) * 3.1) - 1.0;
		l += grain * (0.13 - 0.07 * clamp(l, 0.0, 1.0));
		l += 0.10 * step(0.9992, h(cellp + floor(TIME * 24.0)));
		c = mix(vec3(0.02, 0.10, 0.035), vec3(0.42, 1.0, 0.50), clamp(l, 0.0, 1.0)) * (0.10 + 0.95 * clamp(l, 0.0, 1.1));
		c *= 1.0 - smoothstep(0.52, 0.86, r) * 0.9 * (1.0 - tubes);
		float edge = min(length(q - vec2(-0.17, 0.0)), length(q - vec2(0.17, 0.0)));
		c *= mix(1.0, 1.0 - smoothstep(0.43, 0.475, edge) * 0.985, tubes) * (1.0 - tubes * 0.35 * smoothstep(0.25, 0.45, edge));
	}
	else {
		c *= 1.0 - 0.30 * smoothstep(0.45, 1.05, r);
		c += (h(SCREEN_UV / SCREEN_PIXEL_SIZE + fract(TIME) * 61.0) - 0.5) * 0.016;
	}
	c *= 1.0 - smoothstep(1.05 - blackout * 1.2, 1.4 - blackout * 1.3, r) * step(0.01, blackout);
	COLOR = vec4(mix(c, vec3(0.0), smoothstep(0.85, 1.0, blackout)), 1.0);
}
