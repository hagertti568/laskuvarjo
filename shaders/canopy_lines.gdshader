shader_type spatial;
render_mode cull_disabled, shadows_disabled;

#include "canopy_shape.gdshaderinc"

void vertex() {
	VERTEX = canopy_shape(VERTEX, UV, UV2.x, 0.0, TIME);
}

void fragment() {
	ALBEDO = vec3(0.42, 0.40, 0.33);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	ALPHA = 0.62;
}
