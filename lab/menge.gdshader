shader_type spatial;
// Stehende und laufende Gegner. Die Bewegung passiert nur hier auf der Grafikkarte.
#include "figur.gdshaderinc"
uniform float now = 0.0;
uniform float walk = 0.0;
uniform float moving = 0.0;
uniform float armed = 0.0;   // hält eine Waffe mit beiden Händen

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float ph = walk * 7.0 + seed * 6.28;
	float sway = sin(now * (1.2 + seed) + seed * 40.0);
	vec4 legs = vec4(sin(ph) * 0.55, max(cos(ph), 0.0) * 0.9, -sin(ph) * 0.55, max(-cos(ph), 0.0) * 0.9) * moving;
	vec4 arms = vec4(-sin(ph) * 0.4 * moving + sway * 0.06, sin(ph) * 0.2 * moving + sway * 0.1 + (seed - 0.5) * 0.7, 0.0, seed * 0.25);
	arms *= 1.0 - armed;
	pose(VERTEX, NORMAL, UV.x, legs, arms);
	VERTEX.x += sway * 0.015 * VERTEX.y;
	VERTEX.y += abs(cos(ph)) * 0.04 * moving;
	COLOR.rgb = paint(COLOR.rgb, UV.y);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	WARM(0.95)
}
