shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// Tilavuuspilvet ja maausva. Säde kuljetetaan pilvikerroksen läpi pikseli kerrallaan,
// joten pilvien läpi voi oikeasti pudota.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D low_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D puff_tex : repeat_enable, filter_linear_mipmap;
uniform float bottom = 2200.0;
uniform float thickness = 700.0;
uniform float cover = 0.5;
uniform int steps = 24;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0);
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.6);
uniform vec3 horizon : source_color = vec3(0.7);
uniform float glow = 0.4;
uniform float fog = 0.00003;
uniform float mist = 0.0002;
uniform vec4 flash = vec4(0.0);   // salama pilven sisällä: paikka ja voima

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

// Pilvipatsaan korkeus 0..1 paikassa xz
float column(vec2 p, float lod) {
	float big = textureLod(low_tex, p / 23000.0, lod - 2.0).r;
	float mid = textureLod(low_tex, p.yx / 6100.0 + 0.37, lod).r;
	// Kennokohina muutetaan kartioista pyöreiksi kupuiksi, kahdessa koossa.
	float c1 = 1.0 - textureLod(puff_tex, p / 11500.0, lod + 1.0).r;
	float c2 = 1.0 - textureLod(puff_tex, p.yx / 4700.0 + 0.21, lod + 0.6).r;
	float puff = sqrt(max(1.0 - c1 * c1, 0.0)) * 0.72 + sqrt(max(1.0 - c2 * c2, 0.0)) * 0.28;
	float base = big * 0.55 + mid * 0.45;
	float amount = smoothstep(0.80 - cover * 0.62, 1.02 - cover * 0.62, base + (puff - 0.75) * 0.30);
	return sqrt(amount) * (0.12 + 0.88 * puff * puff);
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).x;
	vec2 ndc = SCREEN_UV * 2.0 - 1.0;
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 0.5, 1.0);
	vec3 view_dir = normalize(v.xyz / v.w);
	float scene = 1e7;
	if (depth > 0.0) {
		vec4 s = INV_PROJECTION_MATRIX * vec4(ndc, depth, 1.0);
		scene = length(s.xyz / s.w);
	}
	vec3 dir = mat3(INV_VIEW_MATRIX) * view_dir;
	vec3 cam = CAMERA_POSITION_WORLD;
	float facing = max(dot(dir, sun_dir), 0.0);
	float scatter = 0.25 * pow(facing, 4.0) + 0.9 * pow(facing, 24.0);

	vec3 col = vec3(0.0);
	float trans = 1.0;
	float dy = abs(dir.y) < 0.0005 ? 0.0005 : dir.y;
	float ta = (bottom - cam.y) / dy;
	float tb = (bottom + thickness - cam.y) / dy;
	float t0 = max(min(ta, tb), 0.0);
	float t1 = min(max(ta, tb), scene);
	if (t1 > t0 && t0 < 120000.0) {
		t1 = min(t1, t0 + 9000.0 + t0 * 0.35);
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float span = t1 - t0;
		float inside = t0 <= 0.0 ? 1.0 : 0.0;
		float prev = 0.0;
		float mean_t = 0.0;
		float weight = 0.0;
		int count = inside > 0.5 ? steps * 2 : steps;
		for (int i = 0; i < count; i++) {
			float k = (float(i) + dither) / float(count);
			float next = mix(k, k * k, inside) * span;
			float ds = max(next - prev, 0.0);
			prev = next;
			float t = t0 + next;
			vec3 p = cam + dir * t;
			float h = (p.y - bottom) / thickness;
			float lod = clamp(log2(t / 4500.0), 0.0, 5.0);
			float top = column(p.xz, lod);
			if (top < 0.02) continue;
			float erode = textureLod(puff_tex, p.xz / 900.0 + p.y * 0.0011, lod + 1.0).r;
			float edge = top - (1.0 - erode) * 0.16;
			float d = smoothstep(0.0, 0.10, h) * smoothstep(0.0, 0.13, edge - h);
			if (d < 0.004) continue;
			// Aurinko: syvyys pilven sisällä ja viereisten kumpareiden varjo
			float side = column(p.xz + sun_dir.xz * 420.0, lod);
			float block = max(side - (h + sun_dir.y * 420.0 / thickness), 0.0);
			float light = exp(-(max(top - h, 0.0) * 1.3 + block * 6.5));
			light = mix(light, 1.0, 0.10) * (0.72 + 0.28 * smoothstep(0.0, 0.5, h));
			vec3 c = mix(shade, lit, light) + sun_color * scatter * glow * (0.3 + 0.7 * light);
			vec3 to_flash = (p - flash.xyz) / 1700.0;
			c += vec3(0.80, 0.86, 1.0) * flash.w * exp(-dot(to_flash, to_flash)) * (0.35 + 0.65 * d);
			float a = 1.0 - exp(-d * ds / 75.0);
			c = mix(c, horizon + sun_color * scatter * glow * 0.5, 1.0 - exp(-t * fog * 0.85));
			col += trans * a * c;
			trans *= 1.0 - a;
			if (trans < 0.01) { trans = 0.0; break; }
		}
		// Kaukaisin osa häipyy taivaanrantaan
		float far = smoothstep(70000.0, 120000.0, t0);
		col *= 1.0 - far;
		trans = mix(trans, 1.0, far);
	}

	// Maausva: ohenee ylöspäin, tiheämpi notkoissa
	float reach = min(scene, 30000.0);
	float y0 = max(cam.y, 0.0), y1 = max(cam.y + dir.y * reach, 0.0);
	const float H = 38.0;
	float diff = y1 - y0;
	float integral = abs(diff) < 0.5 ? exp(-y0 / H) : H * (exp(-y0 / H) - exp(-y1 / H)) / diff;
	vec2 end = cam.xz + dir.xz * reach;
	float patchy = 0.45 + 1.1 * textureLod(low_tex, end / 5200.0, 1.0).r;
	float m = 1.0 - exp(-mist * patchy * max(integral, 0.0) * reach);
	vec3 mist_col = horizon * 0.92 + sun_color * scatter * glow * 0.6;
	// Usva on pilvien alla, joten yläpuolelta katsottuna pilvi peittää sen.
	if (cam.y > bottom) {
		col += trans * m * mist_col;
		trans *= 1.0 - m;
	} else {
		col = col * (1.0 - m) + m * mist_col;
		trans *= 1.0 - m;
	}
	float alpha = 1.0 - trans;
	ALBEDO = alpha > 0.0005 ? col / alpha : vec3(0.0);
	ALPHA = alpha;
}
