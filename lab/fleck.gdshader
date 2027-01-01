shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Blut- und Brandflecken mit unregelmäßigem, weichem Rand. COLOR.a = Härte des Rands
#include "figur.gdshaderinc"
varying flat float seed;

void vertex() {
	seed = hash(MODEL_MATRIX[3].x + MODEL_MATRIX[3].z * 3.7);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = atan(q.y, q.x);
	float edge = 0.72 + 0.12 * sin(a * 3.0 + seed * 20.0) + 0.09 * sin(a * 7.0 + seed * 50.0) + 0.05 * sin(a * 13.0 + seed * 9.0);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(1.0, 0.5, COLOR.a);
	SPECULAR = 0.3 * COLOR.a;
	WARM(0.35)
	ALPHA = (1.0 - smoothstep(edge * mix(0.2, 0.9, COLOR.a), edge, length(q))) * 0.9;
}
