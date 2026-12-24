shader_type spatial;
// Kangas on ohutta: oma varjo jätetään pois, jotta aurinko kuultaa yläpinnan läpi alapinnalle.
render_mode cull_disabled, shadows_disabled;

#include "canopy_shape.gdshaderinc"

uniform vec3 cloth : source_color = vec3(0.32, 0.35, 0.24);
uniform vec3 glow : source_color = vec3(0.66, 0.72, 0.42);
uniform sampler2D folds : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stain : repeat_enable, filter_linear_mipmap;

varying float inside;

void vertex() {
	float up = step(0.0, NORMAL.y);
	VERTEX = canopy_shape(VERTEX, UV, UV2.x, up, TIME);
	float changed = max(streamer, ground > 0.0 ? canopy_fallen(UV) : 0.0);
	if (changed > 0.0) {
		// Uusi pinta on eri suunnassa kuin mallin, joten normaali lasketaan uudestaan.
		vec2 e = vec2(0.004, 0.012);
		vec3 du;
		vec3 dv;
		if (ground > 0.0) {
			du = canopy_lying(UV + vec2(e.x, 0.0), up, TIME) - canopy_lying(UV - vec2(e.x, 0.0), up, TIME);
			dv = canopy_lying(UV + vec2(0.0, e.y), up, TIME) - canopy_lying(UV - vec2(0.0, e.y), up, TIME);
		} else {
			du = canopy_rag(UV + vec2(e.x, 0.0), TIME) - canopy_rag(UV - vec2(e.x, 0.0), TIME);
			dv = canopy_rag(UV + vec2(0.0, e.y), TIME) - canopy_rag(UV - vec2(0.0, e.y), TIME);
		}
		vec3 n = normalize(cross(dv, du)) * (up * 2.0 - 1.0);
		NORMAL = normalize(mix(NORMAL, n, changed));
		TANGENT = normalize(mix(TANGENT, normalize(du), changed));
		BINORMAL = normalize(cross(NORMAL, TANGENT));
	}
	inside = UV2.y;
}

float hash(float n) {
	return fract(sin(n * 91.7) * 4375.5);
}

void fragment() {
	float cell = UV.x * 9.0;
	float seam = 0.5 - abs(fract(cell) - 0.5);                 // etäisyys kantavaan saumaan kennoina
	float half_seam = 0.5 - abs(fract(cell * 2.0) - 0.5);
	float px = fwidth(cell);
	float tape = 1.0 - smoothstep(0.022, 0.022 + px, seam);
	float stitch = 1.0 - smoothstep(0.018, 0.018 + px * 2.0, half_seam);
	float hem = 1.0 - smoothstep(0.012, 0.012 + fwidth(UV.y), min(UV.y, 1.0 - UV.y));
	float panel = 1.0 - smoothstep(0.003, 0.003 + fwidth(UV.y), abs(UV.y - 0.52));

	// Rypyt kiristyvät saumoista poispäin, isommat laskokset kulkevat jänteen suunnassa.
	vec2 n = (texture(folds, UV * vec2(5.0, 1.1)).xy - 0.5) * 1.5;
	n += (texture(folds, UV * vec2(17.0, 5.0) + 0.37).xy - 0.5) * 0.7;
	float pucker = exp(-seam * 13.0) + 0.45 * exp(-half_seam * 9.0);
	float near = clamp(0.012 / (fwidth(UV.y) + 0.0005), 0.0, 1.0);
	n.y += pucker * near * 0.32 * sin(UV.y * 190.0 + 5.0 * hash(floor(cell + 0.5)) + n.x * 6.0);
	n += (1.0 - inflate) * (texture(folds, UV * vec2(3.0, 2.0) + 0.1).xy - 0.5) * 3.0;
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;

	float tone = mix(0.93, 1.06, hash(floor(cell) + 3.0)) * mix(0.80, 1.12, texture(stain, UV * vec2(2.5, 1.0)).r);
	// Repeämätön kudosruudukko näkyy vain läheltä
	vec2 rip = abs(fract(UV * vec2(9.4, 3.7) * 9.0) - 0.5);
	float grid = 1.0 - smoothstep(0.0, 0.05 + fwidth(UV.x) * 84.0, 0.5 - max(rip.x, rip.y));
	tone *= 1.0 - 0.10 * grid * clamp(0.012 / (fwidth(UV.x) * 9.4 + 0.001), 0.0, 1.0);
	float layers = clamp(tape + hem + 0.35 * stitch + 0.3 * panel, 0.0, 1.0);
	ALBEDO = clamp(cloth * tone * (1.0 - 0.30 * layers) * mix(1.0, 0.45, inside), 0.0, 1.0);
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
	// Läpi kuultava valo: kaksinkertaiset saumat ja kennoseinät jäävät tummiksi
	float wall = smoothstep(0.0, 0.13, seam) * mix(0.8, 1.0, smoothstep(0.0, 0.10, half_seam));
	BACKLIGHT = clamp(glow * tone * wall * (1.0 - 0.6 * layers) * mix(0.62, 0.2, inside) * (1.0 + n.x * 0.5), 0.0, 1.0);
}
