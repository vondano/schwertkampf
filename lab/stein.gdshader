shader_type spatial;
// Gemauerte Steine: Jeder Stein ist ein Würfel, die Fugen malt der Shader an die Kanten.
// COLOR.a: 1 = Stein mit Fuge, 0 = Holz
#include "waerme.gdshaderinc"
varying vec3 at;
varying flat vec3 size;
varying flat vec3 face;

void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	at = VERTEX * size;
	face = abs(NORMAL);
}

float hash3(vec3 p) { return fract(sin(dot(p, vec3(12.9, 78.2, 37.7))) * 43758.5); }

void fragment() {
	vec3 edge = size * 0.5 - abs(at) + step(0.5, face) * 10.0;
	float e = min(edge.x, min(edge.y, edge.z));
	float w = fwidth(e) + 0.0001;
	// In der Ferne die Fugen ausblenden, sonst flimmern sie.
	float gap = (1.0 - smoothstep(0.012, 0.012 + w * 1.5, e)) * clamp(1.6 - w * 22.0, 0.25, 1.0);
	float grain = hash3(floor(at * 14.0) + size) * 0.14 + 0.93;
	vec3 seam = mix(COLOR.rgb * 0.35, vec3(0.42, 0.39, 0.34), COLOR.a);
	ALBEDO = mix(COLOR.rgb * grain, seam, gap * mix(0.8, 1.0, COLOR.a));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	WARM(0.32 + 0.12 * COLOR.r - gap * 0.05)
}
