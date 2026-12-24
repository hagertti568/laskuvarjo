shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "noise.gdshaderinc"

uniform float cell = 12.0;        // ruudun koko (m)
uniform float half_size = 768.0;  // tason puolikas (m)
uniform vec4 hole = vec4(0.0);    // tarkemman tason peittämä alue: min.xz, max.xz
uniform float snow = 0.0;
uniform float night = 0.0;
uniform vec2 center = vec2(0.0);  // kamera
uniform float tree_range = 520.0; // tätä kauempana metsä on osa maaston muotoa
uniform sampler2D low_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D puff_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float cloud_alt = 2500.0;
uniform float cover = 0.4;

varying vec2 wp;
varying vec3 wn;

float surface(vec2 p) {
	float h = raw_height(p);
	float lift = smoothstep(tree_range * 0.85, tree_range * 1.15, length(p - center));
	if (lift > 0.0 && h > 1.0) h += forest_at(p, h) * lift * (8.5 + 5.0 * vnoise(p / 37.0));
	return max(h, 0.0);
}

float drop(vec2 p) {
	float far = max(length(p - center) - 6000.0, 0.0);
	return far * far / 5.0e6;
}

void vertex() {
	vec2 local = VERTEX.xz;
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float h;
	// Maan kaarevuus, liioiteltuna: kaukainen horisontti taipuu alas
	float bend = drop(p);
	// Reunapisteet mukautetaan harvempaan tasoon, jotta saumaan ei tule rakoa.
	float c4 = cell * 4.0;
	if (abs(local.x) > half_size - 0.5 * cell) {
		float a = floor(p.y / c4 + 0.001) * c4;
		h = mix(surface(vec2(p.x, a)), surface(vec2(p.x, a + c4)), (p.y - a) / c4);
		bend = mix(drop(vec2(p.x, a)), drop(vec2(p.x, a + c4)), (p.y - a) / c4);
	} else if (abs(local.y) > half_size - 0.5 * cell) {
		float a = floor(p.x / c4 + 0.001) * c4;
		h = mix(surface(vec2(a, p.y)), surface(vec2(a + c4, p.y)), (p.x - a) / c4);
		bend = mix(drop(vec2(a, p.y)), drop(vec2(a + c4, p.y)), (p.x - a) / c4);
	} else {
		h = surface(p);
	}
	float e = max(cell, 24.0);
	wn = normalize(vec3(h - surface(p + vec2(e, 0.0)), e * 0.6, h - surface(p + vec2(0.0, e))));
	VERTEX.y = h - bend;
	NORMAL = vec3(0.0, 1.0, 0.0);
	wp = p;
}

// Sama pilvipeite kuin clouds.gdshaderissa: pilvien varjot maassa.
float cloud_shadow(vec2 p) {
	vec2 q = p + sun_dir.xz / max(sun_dir.y, 0.25) * cloud_alt;
	float big = textureLod(low_tex, q / 23000.0, 0.0).r;
	float mid = textureLod(low_tex, q.yx / 6100.0 + 0.37, 1.0).r;
	float c1 = 1.0 - textureLod(puff_tex, q / 11500.0, 1.5).r;
	float puff = sqrt(max(1.0 - c1 * c1, 0.0));
	return smoothstep(0.80 - cover * 0.62, 1.02 - cover * 0.62, big * 0.55 + mid * 0.45 + (puff - 0.75) * 0.30);
}

void fragment() {
	if (wp.x > hole.x && wp.y > hole.y && wp.x < hole.z && wp.y < hole.w) discard;
	float px = max(length(dFdx(wp)), length(dFdy(wp)));   // pikselin koko maassa (m)
	float h = raw_height(wp);
	float water = 1.0 - smoothstep(-px * 0.04 - 0.1, px * 0.04 + 0.1, h);
	float forest = forest_at(wp, h);
	float near_detail = 1.0 - smoothstep(0.1, 0.9, px);
	float g1 = texture(grunge, wp / 47.0).r;
	float g2 = texture(grunge, wp.yx / 6.3).r;
	float g3 = texture(grunge, wp / 610.0).r;

	// Pellot: kiertyneet lohkot, viljelyrivit, ojat ja ajourat
	vec2 fp = vec2(0.93 * wp.x + 0.37 * wp.y, -0.37 * wp.x + 0.93 * wp.y);
	fp += (vec2(vnoise(wp / 520.0), vnoise(wp / 520.0 + 40.0)) - 0.5) * 210.0;
	vec2 size = vec2(250.0, 160.0);
	vec2 cellp = fp / size;
	cellp.x += 0.5 * hash2(ivec2(int(floor(cellp.y)), 3));
	ivec2 lot_id = ivec2(floor(cellp));
	float lot = hash2(lot_id);
	float kind = hash2(lot_id + 71);
	vec3 meadow = mix(vec3(0.105, 0.118, 0.050), vec3(0.150, 0.148, 0.070), lot);
	vec3 grain = mix(vec3(0.255, 0.205, 0.105), vec3(0.200, 0.180, 0.085), lot);
	vec3 soil = mix(vec3(0.090, 0.068, 0.048), vec3(0.125, 0.098, 0.070), lot);
	vec3 field = kind < 0.52 ? meadow : (kind < 0.82 ? grain : soil);
	float across = lot > 0.5 ? fp.x : fp.y;
	float rows = 0.5 + 0.5 * sin(across * 6.2832 / 1.4);
	float tracks = 1.0 - smoothstep(0.35, 0.8, abs(fract(across / 21.0) - 0.5) * 21.0);
	field *= mix(1.0, 0.78 + 0.30 * rows, (1.0 - smoothstep(0.12, 0.5, px)) * step(0.52, kind));
	field *= 1.0 - 0.22 * tracks * (1.0 - smoothstep(0.8, 4.0, px));
	field *= 0.70 + 0.62 * mix(0.5, g1, 1.0 - smoothstep(4.0, 16.0, px));
	field *= 0.80 + 0.42 * g3;
	field *= mix(1.0, 0.78 + 0.44 * g2, near_detail);
	vec2 fe = min(fract(cellp), 1.0 - fract(cellp)) * size;
	float ditch = 1.0 - smoothstep(1.5, 3.5 + px * 0.7, min(fe.x, fe.y));
	field = mix(field, vec3(0.055, 0.065, 0.032), ditch * 0.75);
	// Maalialueen nurmi
	vec3 turf = mix(vec3(0.098, 0.112, 0.046), vec3(0.165, 0.150, 0.078), g1 * 0.7 + g3 * 0.3) * (0.74 + 0.52 * mix(0.5, g2, near_detail));
	field = mix(turf, field, smoothstep(190.0, 320.0, length(wp) + (g3 - 0.5) * 80.0));

	// Rannikko: hiekkaa, tummempia aroja ja märkää vuorovesimaata
	if (coast.w > 0.5) {
		float broad = texture(low_tex, wp / 21000.0).r;
		float patch = texture(low_tex, wp.yx / 5200.0 + 0.4).r;
		vec3 sand = mix(vec3(0.42, 0.315, 0.205), vec3(0.56, 0.435, 0.305), patch);
		vec3 scrub = mix(vec3(0.200, 0.165, 0.105), vec3(0.150, 0.140, 0.085), lot);
		float veg = smoothstep(0.44, 0.60, broad * 0.6 + patch * 0.4 + clamp(h / 160.0, 0.0, 0.10));
		float tufts = smoothstep(0.52, 0.66, mix(0.5, g1, 1.0 - smoothstep(6.0, 22.0, px)) * 0.6 + g3 * 0.4);
		field = mix(sand, scrub, veg * 0.72 + 0.22 * tufts * (1.0 - veg));
		field *= 0.80 + 0.28 * g3 + 0.12 * (g1 - 0.5);
		float ripples = 0.5 + 0.5 * sin((wp.x * 0.8 + wp.y * 0.6 + g1 * 5.0) * 6.2832 / 0.55);
		field *= mix(1.0, 0.90 + 0.14 * ripples, (1.0 - veg) * (1.0 - smoothstep(0.03, 0.18, px)));
		field *= mix(1.0, 0.82 + 0.36 * g2, near_detail);
		float wet = 1.0 - smoothstep(0.5, 6.0, h + (g3 - 0.5) * 6.0);
		field = mix(field, vec3(0.235, 0.190, 0.140) * (0.8 + 0.4 * patch), wet * 0.75);
		field = mix(turf * vec3(1.9, 1.5, 1.3), field, smoothstep(90.0, 320.0, length(wp) + (g3 - 0.5) * 160.0));
		ditch = 0.0;
	}

	// Vuoristo: alhaalla ruohoa, jyrkänteillä kalliota ja huipuilla lunta
	float rock = 0.0;
	if (mountain > 0.5) {
		float ny = normalize(vec3(wn.x, wn.y / 0.6, wn.z)).y;
		rock = smoothstep(0.88, 0.76, ny + (g1 - 0.5) * 0.12 + (g3 - 0.5) * 0.12);
		vec3 alp = mix(vec3(0.085, 0.100, 0.042), vec3(0.150, 0.135, 0.070), g3) * (0.70 + 0.55 * g1);
		alp = mix(alp, vec3(0.185, 0.168, 0.140) * (0.62 + 0.70 * g1), smoothstep(1100.0, 1700.0, h + (g3 - 0.5) * 420.0));
		float strata = 0.5 + 0.5 * sin(h / 26.0 + g3 * 9.0 + g1 * 2.5);
		vec3 stone = mix(vec3(0.105, 0.102, 0.100), vec3(0.250, 0.235, 0.215), g1 * 0.55 + g3 * 0.45);
		stone *= (0.84 + 0.22 * strata) * mix(1.0, 0.70 + 0.60 * g2, near_detail);
		field = mix(alp * mix(1.0, 0.78 + 0.44 * g2, near_detail), stone, rock);
		float cap = smoothstep(1780.0, 2050.0, h + (g3 - 0.5) * 520.0 + (g1 - 0.5) * 180.0 - (1.0 - ny) * 700.0);
		field = mix(field, vec3(0.72, 0.76, 0.83) * (0.90 + 0.16 * g1), cap);
		field = mix(turf * vec3(1.5, 1.35, 1.2), field, smoothstep(45.0, 85.0, length(wp) + (g3 - 0.5) * 30.0));
		ditch = 0.0;
	}

	// Metsä: havu- ja lehtipuulaikut, hakkuuaukeat
	float mixf = vnoise(wp / 380.0 + 3.0);
	vec3 trees = mix(vec3(0.020, 0.034, 0.020), vec3(0.050, 0.060, 0.026), smoothstep(0.45, 0.85, mixf));
	float crowns = mix(0.5, vnoise(wp / 6.0), 1.0 - smoothstep(3.0, 9.0, px));
	float clumps = mix(0.5, vnoise(wp / 31.0 + 9.0), 1.0 - smoothstep(14.0, 45.0, px));
	trees *= (0.40 + 1.2 * crowns) * (0.65 + 0.7 * clumps);
	float cut = smoothstep(0.80, 0.84, vnoise(wp / 560.0 + 21.0));
	trees = mix(trees, mix(vec3(0.115, 0.100, 0.062), vec3(0.55, 0.59, 0.66), snow) * (0.6 + 0.8 * g1), cut * step(tree_range, length(wp - center)) * 0.85);
	vec3 floor_col = vec3(0.045, 0.045, 0.024) * (0.5 + g2);
	trees = mix(floor_col, trees, smoothstep(tree_range * 0.7, tree_range, length(wp - center)));

	trees *= mix(vec3(1.0), vec3(0.72, 0.88, 1.12), snow);

	// Talvi: lumi peittää avomaan, metsä jää tummaksi
	vec3 field_snow = vec3(0.70, 0.74, 0.80) * (0.90 + 0.08 * lot) * (0.90 + 0.16 * g1);
	field_snow = mix(field_snow, vec3(0.30, 0.27, 0.22), ditch * 0.45 + smoothstep(0.68, 0.80, g2 * 0.6 + g1 * 0.4) * near_detail * 0.45);
	field = mix(field, field_snow, snow * (1.0 - 0.72 * rock));
	trees = mix(trees, trees * 1.1 + vec3(0.30, 0.33, 0.37) * smoothstep(0.45, 0.95, crowns * 0.6 + clumps * 0.4) * 0.45, snow * smoothstep(tree_range * 0.7, tree_range, length(wp - center)));
	trees = mix(trees, field_snow * 0.75, snow * (1.0 - smoothstep(tree_range * 0.7, tree_range, length(wp - center))));

	// Rantaviiva
	float shore = (1.0 - smoothstep(0.6, 3.2, h)) * (1.0 - water);
	field = mix(field, mix(vec3(0.20, 0.175, 0.115), vec3(0.42, 0.40, 0.36), snow), shore * 0.7);
	vec3 col = mix(field, trees, forest);

	// Päätiet ja peltojen reunojen soratiet
	float r1 = abs(wp.x - 460.0 - 260.0 * sin(wp.y / 1700.0));
	float r2 = abs(wp.y + 900.0 - 420.0 * sin(wp.x / 2600.0));
	float r3 = abs(wp.x + 3100.0 - 700.0 * sin(wp.y / 3100.0));
	float main_d = min(r1, min(r2, r3));
	float fade_road = clamp(11.0 / max(px, 11.0), 0.0, 1.0) * (1.0 - mountain);
	float road = (1.0 - smoothstep(3.6, 4.2 + px, main_d)) * fade_road;
	float verge = (1.0 - smoothstep(5.0, 9.0 + px, main_d)) * fade_road;
	float lane = (hash2(ivec2(lot_id.y, 19)) < 0.30 ? 1.0 - smoothstep(1.6, 2.4 + px, fract(cellp.y) * size.y) : 0.0) * clamp(5.0 / max(px, 5.0), 0.0, 1.0) * (1.0 - forest) * (1.0 - coast.w) * (1.0 - mountain);
	col = mix(col, mix(vec3(0.21, 0.185, 0.15), vec3(0.50, 0.50, 0.50), snow), lane * 0.8);
	col = mix(col, mix(vec3(0.115, 0.115, 0.060), vec3(0.62, 0.65, 0.70), snow), verge * 0.7);
	vec3 asphalt = mix(vec3(0.075, 0.073, 0.072), vec3(0.34, 0.35, 0.37), snow) * (0.8 + 0.4 * g1);
	float dash = (1.0 - smoothstep(0.08, 0.16 + px, main_d)) * step(0.4, fract((r1 < r2 ? wp.y : wp.x) / 9.0)) * (1.0 - smoothstep(0.1, 0.5, px));
	col = mix(col, asphalt + dash * 0.35, road);

	// Talojen pihat ja kaukaa näkyvät katot
	ivec2 hid = ivec2(floor(wp / HOUSE_CELL));
	vec3 house = house_at(hid);
	float hd = length(wp - house.xy);
	if (house.z > 0.5) {
		col = mix(col, mix(vec3(0.135, 0.125, 0.085), vec3(0.55, 0.57, 0.60), snow), (1.0 - smoothstep(13.0, 21.0 + px, hd)) * 0.75);
		vec3 roof = mix(vec3(0.17, 0.065, 0.05), vec3(0.09, 0.09, 0.09), step(0.5, hash2(hid + 404)));
		roof = mix(roof, vec3(0.66, 0.70, 0.76), snow);
		col = mix(col, roof, (1.0 - smoothstep(5.5, 7.0 + px, hd)) * clamp(12.0 / max(px, 12.0), 0.0, 1.0) * smoothstep(3.0, 6.0, px + 2.5));
	}

	vec3 lake = mix(vec3(0.010, 0.022, 0.028), vec3(0.60, 0.66, 0.73) * (0.86 + 0.22 * g3), snow);
	if (coast.w > 0.5) {
		// Matalikko kuultaa läpi, ja suiston vesi on sameaa
		float deep = 1.0 - exp(min(h, 0.0) / 7.0);
		lake = mix(vec3(0.150, 0.185, 0.165), vec3(0.010, 0.040, 0.075), deep);
		lake = mix(lake, vec3(0.20, 0.17, 0.12), (1.0 - deep) * smoothstep(0.5, 0.75, g3) * 0.6);
	}
	col = mix(col, lake, water);
	float shadow = cloud_shadow(wp);
	ALBEDO = col * mix(1.0, 0.52, shadow * (1.0 - water * 0.5));
	ROUGHNESS = mix(0.97, mix(0.13 + 0.12 * g3, 0.5, snow), water);
	SPECULAR = mix(mix(0.10, 0.03, coast.w), 0.5, water) * (1.0 - 0.5 * shadow);

	// Pinnan pienet muodot
	vec3 n = wn;
	float bump = near_detail * (1.0 - water) * mix(0.20, 0.10, snow);
	float gx = texture(grunge, wp.yx / 6.3 + vec2(0.0, 0.012)).r - g2;
	float gz = texture(grunge, wp.yx / 6.3 + vec2(0.012, 0.0)).r - g2;
	n.xz -= bump * vec2(gx, gz) * 5.0 * (1.0 + 0.8 * rock);
	n.xz += rock * 0.18 * (1.0 - smoothstep(4.0, 30.0, px)) * vec2(texture(grunge, wp / 47.0 + vec2(0.02, 0.0)).r - g1, texture(grunge, wp / 47.0 + vec2(0.0, 0.02)).r - g1) * 5.0;
	float canopy_px = 1.0 - smoothstep(3.0, 11.0, px);
	n.xz += forest * canopy_px * 0.55 * vec2(vnoise(wp / 6.0 + 0.4) - crowns, vnoise(wp / 6.0 + vec2(-0.4, 0.4)) - crowns) * 2.0;
	vec2 wave = vec2(texture(grunge, wp / 23.0 + TIME * 0.012).r - 0.5, texture(grunge, wp.yx / 31.0 - TIME * 0.010).r - 0.5);
	n = normalize(mix(n, vec3(wave.x * 0.16, 1.0, wave.y * 0.16) * vec3(1.0 - snow, 1.0, 1.0 - snow), water));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Kylien valot yöllä
	if (night > 0.01 && house.z > 0.5 && hash2(hid + 405) > 0.35) {
		float s = max(3.0, px * 0.9);
		hd = length(wp - house.xy - vec2(9.0, 4.0));      // pihavalo talon vieressä
		float lum = (1.0 - smoothstep(s * 0.2, s, hd)) * min(1.0, 16.0 / s) + 0.05 * (1.0 - smoothstep(4.0, 26.0, hd));
		EMISSION = mix(vec3(1.0, 0.60, 0.26), vec3(0.85, 0.92, 1.0), step(0.85, hash2(hid + 5))) * lum * night * 2.6;
	}
}
