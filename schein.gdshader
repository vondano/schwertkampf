shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// Goldener Schein um eine Figur mit Rüstung: am Rand am hellsten
uniform float strength = 1.0;
uniform float thick = 0.03;

void vertex() {
	VERTEX += NORMAL * thick;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4);
	float wave = 0.85 + 0.15 * sin(TIME * 2.5 + UV.y * 6.0);
	ALBEDO = vec3(1.0, 0.6, 0.04) * (0.85 + 0.5 * edge);
	ALPHA = clamp((0.3 + edge * 1.1) * strength * wave, 0.0, 1.0);
}
