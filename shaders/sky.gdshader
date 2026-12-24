shader_type sky;

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 zenith : source_color = vec3(0.1, 0.27, 0.62);
uniform vec3 horizon : source_color = vec3(0.62, 0.76, 0.9);
uniform float glow = 0.4;
uniform float disc = 12.0;
uniform float stars = 0.0;
uniform float flash = 0.0;       // salaman valo
uniform vec3 flash_dir = vec3(0.0, 0.0, 1.0);
uniform sampler2D low_tex : repeat_enable, filter_linear_mipmap;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 c = mix(horizon, zenith, pow(1.0 - exp(-y * 3.4), 0.85));
	float s = max(dot(d, sun_dir), 0.0);
	c += sun_color * glow * (0.35 * pow(s, 6.0) + pow(s, 90.0)) * smoothstep(-0.05, 0.05, d.y);
	c += sun_color * glow * 0.22 * exp(-y * 9.0) * pow(s, 2.0) * smoothstep(-0.02, 0.04, d.y);
	c += vec3(0.55, 0.62, 0.85) * flash * (0.12 + 0.75 * pow(max(dot(normalize(d + vec3(0.0, 0.001, 0.0)), flash_dir), 0.0), 5.0));
	// Ohuet yläpilvet
	if (d.y > 0.02) {
		vec2 q = d.xz / (d.y + 0.12);
		float w = texture(low_tex, q * vec2(0.055, 0.16)).r * 0.6 + texture(low_tex, q * vec2(0.17, 0.40) + 0.3).r * 0.4;
		float ci = smoothstep(0.52, 0.82, w) * smoothstep(0.02, 0.30, d.y);
		c = mix(c, horizon * 1.05 + sun_color * glow * (0.12 + 0.5 * pow(s, 8.0)), ci * 0.42);
	}
	if (!AT_CUBEMAP_PASS) {
		c += sun_color * disc * smoothstep(0.99985, 0.99992, s);
		if (stars > 0.0 && d.y > 0.0) {
			vec3 g = floor(d * 190.0);
			vec3 f = fract(d * 190.0) - 0.5;
			float on = step(0.9965, h3(g));
			c += vec3(0.85, 0.92, 1.0) * on * stars * smoothstep(0.45, 0.0, length(f)) * (0.25 + h3(g + 3.0)) * smoothstep(0.02, 0.25, d.y);
		}
	}
	COLOR = c;
}
