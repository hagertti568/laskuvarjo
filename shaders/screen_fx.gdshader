shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float nvg = 0.0;
uniform float blackout = 0.0;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	vec2 q = (SCREEN_UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(q);
	if (nvg > 0.5) {
		float l = pow(dot(c, vec3(0.3, 0.6, 0.1)), 0.8);
		l += (h(floor(SCREEN_UV / SCREEN_PIXEL_SIZE / 2.0) + fract(TIME) * 91.0) - 0.5) * 0.07;
		c = vec3(0.16, 1.0, 0.36) * l * 0.95;
		c *= 1.0 - smoothstep(0.52, 0.86, r) * 0.9;
	}
	c *= 1.0 - smoothstep(1.05 - blackout * 1.2, 1.4 - blackout * 1.3, r) * step(0.01, blackout);
	COLOR = vec4(mix(c, vec3(0.0), smoothstep(0.85, 1.0, blackout)), 1.0);
}
