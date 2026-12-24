// Varjon muoto: täyttyminen, jarrut, kankaan lepatus, vaaratilanteet ja lysähtäminen maahan. Yhteinen kankaalle ja punoksille.
// UV.x = jänneväli 0..1, UV.y = jänne 0 (etureuna)..1 (takareuna), UV2.x = seuraa kangasta 0..1
uniform float inflate = 1.0;
uniform float brake_l = 0.0;
uniform float brake_r = 0.0;
uniform float twist = 0.0;                   // punosten kierre (rad) hyppääjän päässä
uniform float streamer = 0.0;                // 1 = kangas on suikaleena, ei täyty
uniform float ground = 0.0;                  // 0 = lennossa, 1 = kangas maassa
uniform vec3 floor_plane = vec3(-1.4, 0.0, 0.0);   // maan korkeus varjon omissa akseleissa: y = x + y*px + z*pz

// Kiinnityspiste hartioilla. Maassa kantohihnat kaatuvat taakse.
vec3 canopy_knot(float u) {
	float a = 1.9 * smoothstep(0.0, 0.6, ground);
	return vec3(u < 0.5 ? -0.20 : 0.20, 0.55 * cos(a), 0.55 * sin(a));
}

// Suikale: kangas on kiertynyt repaleiseksi nauhaksi ja piiskaa ilmavirrassa.
vec3 canopy_rag(vec2 uv, float t) {
	float a = (uv.x - 0.5) * 11.0;
	float r = 0.10 + 0.24 * sin(uv.y * 2.7 + 0.25) + 0.07 * sin(a * 3.0 + uv.y * 9.0 + t * 11.0) + 0.05 * sin(uv.x * 71.0 + uv.y * 5.0);
	float whip = uv.y * uv.y * 0.55 + 0.05;
	return vec3(r * cos(a) + whip * sin(t * 9.0 - uv.y * 4.0), 5.3 + uv.y * 3.1 + 0.25 * sin(a * 1.7),
			r * sin(a) + whip * cos(t * 7.3 - uv.y * 5.0));
}

// Kangas maassa hyppääjän takana: laskoksilla, tuuli nostaa vielä reunoja. up = 1 yläpinnalla.
vec3 canopy_lying(vec2 uv, float up, float t) {
	float s = uv.x - 0.5;
	vec3 p;
	p.x = s * 6.6 + 0.30 * sin(uv.y * 6.0 + s * 9.0);
	p.z = 3.6 + uv.y * 2.7 + 0.9 * (1.0 - 4.0 * s * s) + 0.22 * sin(s * 21.0 + 1.0);
	float edge = smoothstep(0.0, 0.18, uv.y) * smoothstep(1.0, 0.75, uv.y) * smoothstep(0.5, 0.40, abs(s));
	float folds = 0.5 + 0.5 * sin(s * 27.0 + uv.y * 6.0) * sin(uv.y * 8.0 - s * 6.0);
	float cells = pow(abs(sin(uv.x * 28.27 + 1.2 * sin(uv.y * 4.0))), 0.8);
	float air = 0.10 * (0.5 + 0.5 * sin(t * 1.7 + s * 8.0 + uv.y * 3.0));
	p.y = floor_plane.x + floor_plane.y * p.x + floor_plane.z * p.z + 0.05 + up * (0.02 + edge * (0.07 * cells + 0.34 * folds * folds + air));
	return p;
}

float canopy_fallen(vec2 uv) {
	float late = 0.55 * (1.0 - uv.y) + 0.30 * (0.5 + 0.5 * sin(uv.x * 9.0 + 1.0));
	return smoothstep(0.0, 1.0, clamp(ground * 1.85 - late, 0.0, 1.0));
}

vec3 canopy_shape(vec3 p, vec2 uv, float w, float up, float t) {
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
	if (streamer > 0.0) p = mix(p, mix(canopy_knot(uv.x), canopy_rag(uv, t), w), streamer);
	if (twist != 0.0) {
		// Punokset kiertyvät toistensa ympäri hyppääjän ja kankaan välissä.
		float tight = min(1.0, abs(twist) * 0.4);
		p.xz *= 1.0 - 0.90 * tight * smoothstep(0.0, 0.12, w) * (1.0 - smoothstep(0.48, 0.80, w));
		float a = twist * (1.0 - smoothstep(0.08, 0.60, w));
		p.xz = vec2(cos(a) * p.x + sin(a) * p.z, cos(a) * p.z - sin(a) * p.x);
	}
	if (ground > 0.0) {
		vec3 q = canopy_lying(uv, up, t);
		vec3 knot = canopy_knot(uv.x);
		q = mix(knot, q, w);
		// Löysät punokset roikkuvat maahan
		q.y = mix(q.y, floor_plane.x + floor_plane.y * q.x + floor_plane.z * q.z + 0.04, (1.0 - step(0.999, w)) * smoothstep(0.0, 0.35, w));
		float f = canopy_fallen(uv);
		p = mix(p, q, mix(smoothstep(0.0, 0.6, ground), f, w));
		p.z += w * 1.3 * sin(f * PI);
	}
	return p;
}
