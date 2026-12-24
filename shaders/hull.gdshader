shader_type spatial;
render_mode cull_disabled;

// Koneen maalipinta: levysaumat, niitit, lika virtaussuuntaan ja pakokaasun noki.
uniform sampler2D grunge : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.27, 0.29, 0.27);
uniform float soot = 0.0;
varying vec3 op;
varying vec3 on;

float seam(float v, float spacing, float width) {
	float d = abs(fract(v / spacing + 0.5) - 0.5) * spacing;
	float w = fwidth(v) + 0.0001;
	return (1.0 - smoothstep(width, width + w, d)) * clamp(width * 2.5 / w, 0.0, 1.0);
}

void vertex() { op = VERTEX; on = NORMAL; }

void fragment() {
	vec3 a = abs(on);
	float line = seam(op.z, 1.55, 0.006) * (1.0 - a.z);
	line = max(line, seam(op.x, 1.75, 0.005) * step(a.x, 0.6));
	line = max(line, seam(op.y, 1.05, 0.005) * step(a.y, 0.6));
	vec2 rivet = vec2(fract(op.z / 0.075) - 0.5, (abs(fract(op.z / 1.55 + 0.5) - 0.5) * 1.55 - 0.035) / 0.02);
	float around = a.y > 0.6 ? op.x : op.y;
	vec2 rp = vec2((fract(around / 0.09) - 0.5) * 0.09, abs(fract(op.z / 1.55 + 0.5) - 0.5) * 1.55 - 0.035);
	float riv = (1.0 - smoothstep(0.006, 0.010, length(rp))) * (1.0 - smoothstep(0.006, 0.02, fwidth(around)));
	float streak = texture(grunge, vec2(op.z * 0.045, (op.x + op.y) * 0.42)).r;
	float blotch = texture(grunge, op.zy * 0.11 + op.x * 0.07).r;
	vec3 c = paint * (0.72 + 0.36 * streak + 0.22 * blotch);
	c = mix(c, c * 1.45 + 0.02, smoothstep(0.70, 0.86, blotch) * 0.35);              // kulunut maali
	c *= 1.0 - 0.55 * line - 0.25 * riv;
	c *= mix(1.0, 0.82, smoothstep(0.2, 0.9, -on.y));
	if (soot > 0.0) {
		float ex = min(abs(abs(op.x) - 5.0), abs(abs(op.x) - 10.2));
		c *= 1.0 - soot * 0.75 * (1.0 - smoothstep(0.2, 0.75, ex)) * smoothstep(-4.2, -2.6, op.z);
	}
	ALBEDO = c;
	ROUGHNESS = clamp(0.50 + 0.35 * streak + 0.2 * line, 0.0, 1.0);
	METALLIC = 0.12;
	SPECULAR = 0.35;
}
