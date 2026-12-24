shader_type spatial;
// Ruuman pinnat. Valo on laskettu valmiiksi (tools/build_cabin.py): lamput ja rampin päivänvalo erikseen.
// Merkkivalo ja rampilta paistava aurinko valaisevat pintoja lisäksi tavallisesti.
render_mode cull_back, diffuse_burley, ambient_light_disabled;

uniform vec3 paint : source_color = vec3(0.7);
uniform float rough = 0.6;
uniform float metal = 0.0;
uniform float depth = 0.5;          // pintakuvion korkeus
uniform float repeat = 1.0;         // pintakuvion toisto metrillä
uniform float dirt = 0.5;
uniform bool mapped = true;         // valo kuvasta, muuten pisteiden väreistä
uniform bool planks = false;        // lattia: kuvio suoraan ylhäältä
uniform vec3 lamp_light = vec3(1.0);
uniform vec3 day_light = vec3(0.0);
uniform sampler2D lamp_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D day_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

const float BAKE_MAX = 2.0;
const vec2 PLANK = vec2(0.64, 1.024);

varying vec3 lp;
varying vec3 ln;
varying vec3 eye;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

vec3 bump(vec2 uv) {
	vec3 n = texture(bumps, uv).xyz * 2.0 - 1.0;
	return vec3(n.xy * depth, 1.0);
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 d;                          // pintakuvion kallistama normaali koneen akseleissa
	vec3 base = paint;
	float r = rough;
	float g = texture(grime, lp.zy * 0.45 + lp.x * 0.21).r * w.x + texture(grime, lp.xz * 0.45).r * w.y + texture(grime, lp.xy * 0.45 + lp.z * 0.21).r * w.z;
	float g2 = texture(grime, vec2(lp.z + lp.x, lp.y + lp.x) * 2.3).r;
	if (planks) {
		vec2 uv = lp.xz / PLANK;
		vec4 f = texture(floor_color, uv);
		base *= f.rgb * 2.0;
		r = mix(0.36, 0.75, f.a);
		vec3 t = bump(uv);
		d = normalize(vec3(t.x, 1.0, -t.y));
	} else {
		vec3 a = bump(lp.zy * repeat);
		vec3 b = bump(lp.xz * repeat);
		vec3 c = bump(lp.xy * repeat);
		d = normalize(n + vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z);
	}
	// Lika kertyy alas ja laikuittain, kuluma vaalentaa
	float low = 1.0 - smoothstep(0.0, 0.9, lp.y);
	base *= mix(1.0, 0.78 + 0.40 * g, dirt) * mix(1.0, 0.82 + 0.28 * g2, dirt);
	base = mix(base, base * vec3(0.72, 0.66, 0.56), low * dirt * 0.40 * float(!planks));
	r = clamp(r * (1.25 - 0.45 * g2), 0.12, 1.0);

	vec2 baked = COLOR.rg;
	vec3 lamp = vec3(baked.r);
	vec3 day = vec3(baked.g);
	if (mapped) {
		lamp = texture(lamp_map, UV).rgb;
		day = texture(day_map, UV).rgb;
	}
	lamp = lamp * lamp * BAKE_MAX * lamp_light;
	day = day * day * BAKE_MAX * day_light;
	// Valmiiksi laskettu valo tulee pääosin ylhäältä ja rampilta: kuvio varjostuu sen mukaan
	vec3 to_day = normalize(vec3(0.0, 1.7, 9.4) - lp);
	vec3 to_lamp = normalize(vec3(-lp.x * 0.8, 2.75 - lp.y, 0.35));
	float wrap = 0.55;
	float kl = (wrap + max(dot(d, to_lamp), -0.3)) / (wrap + max(dot(n, to_lamp), -0.3));
	float kd = (wrap + max(dot(d, to_day), -0.3)) / (wrap + max(dot(n, to_day), -0.3));
	kl = clamp(kl, 0.25, 1.9);
	kd = clamp(kd, 0.25, 1.9);
	vec3 light = lamp * kl + day * kd;
	// Heijastus samoista valoista
	vec3 v = normalize(eye - lp);
	float gloss = 2.0 / max(r * r * r * r, 0.002) - 2.0;
	float power = (gloss + 8.0) / 25.0;
	vec3 hl = normalize(v + to_lamp);
	vec3 hd = normalize(v + to_day);
	float fres = pow(1.0 - max(dot(d, v), 0.0), 5.0);
	vec3 f0 = mix(vec3(0.04), base, metal);
	vec3 spec = (f0 + (1.0 - f0) * fres * (1.0 - r)) * (lamp * min(power * pow(max(dot(d, hl), 0.0), gloss), 6.0) + day * min(power * pow(max(dot(d, hd), 0.0), gloss), 6.0));
	// Metalli heijastaa ympäröivää vaaleaa ruumaa
	vec3 around = f0 * (lamp + day) * metal * 0.9;
	ALBEDO = base * (1.0 - metal * 0.7);
	ROUGHNESS = r;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(d, 0.0)).xyz);
	EMISSION = base * (1.0 - metal * 0.7) * light + spec + around;
}
