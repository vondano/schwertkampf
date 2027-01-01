shader_type spatial;
#include "waerme.gdshaderinc"
uniform vec3 color : source_color = vec3(1.0);
uniform float heat = 0.3;

void fragment() {
	ALBEDO = COLOR.rgb * color;
	ROUGHNESS = 0.75;
	WARM(heat)
}
