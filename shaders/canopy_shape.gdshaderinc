// Varjon muoto: täyttyminen, jarrut ja kankaan lepatus. Yhteinen kankaalle ja punoksille.
// UV.x = jänneväli 0..1, UV.y = jänne 0 (etureuna)..1 (takareuna), UV2.x = seuraa kangasta 0..1
uniform float inflate = 1.0;
uniform float brake_l = 0.0;
uniform float brake_r = 0.0;

vec3 canopy_shape(vec3 p, vec2 uv, float w, float t) {
	float k = smoothstep(0.0, 1.0, inflate);
	float b = mix(brake_l, brake_r, smoothstep(0.35, 0.65, uv.x));
	float rear = uv.y * uv.y * uv.y;
	p.y -= w * b * rear * 0.85;
	p.z -= w * b * rear * 0.35;
	p.x *= mix(1.0, mix(0.10, 1.0, k), w);
	p.y += w * (1.0 - k) * 0.8;
	// Avautuessa kangas läpättää rajusti, lennossa vain takareuna ja kennojen pinta elävät.
	float flap = 0.35 * (1.0 - k) * step(0.02, inflate) * w;
	p.y += flap * sin(t * 23.0 + uv.x * 31.0 + uv.y * 9.0);
	p.x += flap * 0.6 * sin(t * 19.0 + uv.y * 14.0);
	float loose = w * abs(sin(uv.x * 9.0 * PI));
	p.y += loose * (0.034 * rear * sin(t * 17.0 + uv.x * 47.0) + 0.012 * sin(t * 6.3 + uv.x * 21.0 - uv.y * 8.0));
	return p;
}
