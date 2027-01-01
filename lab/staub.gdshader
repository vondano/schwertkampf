shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// Eine Figur zerfällt in Flocken, die mit der Druckwelle davonwehen.
// VERTEX = Platz der Flocke am Körper, UV = Ecke, UV2 = Zufall
// [0] Druckwelle, [1] Startzeit, Dauer, Blickrichtung, [3] Ort
#include "figur.gdshaderinc"
uniform highp float now = 0.0;

void vertex() {
	mat4 d = MODEL_MATRIX;
	float t = now - d[1].x;
	float life = d[1].y * (0.55 + 0.45 * UV2.y);
	if (t < 0.0 || t > life) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float seed = UV2.x * 91.0 + UV2.y * 17.0;
		float q = max(t - UV2.x * 0.12, 0.0);
		vec3 p = around(VERTEX, vec3(0.0, 1.0, 0.0), d[1].z) + d[3].xyz;
		float way = (1.0 - exp(-q * 3.2)) / 3.2;
		p += d[0].xyz * way * (0.35 + UV2.y * 1.1);
		p += (vec3(hash(seed), hash(seed + 1.0), hash(seed + 2.0)) - 0.5) * way * 5.0;
		p += vec3(sin(q * 3.0 + seed), 0.0, cos(q * 2.6 + seed)) * q * 0.16;
		p.y = max(p.y - q * q * 0.55, 0.02 + ground_at(p.xz));
		float size = (0.016 + 0.024 * UV2.x) * (1.0 - smoothstep(0.55, 1.0, t / life)) * (1.0 + q);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(around(vec3(UV, 0.0), vec3(0.0, 0.0, 1.0), seed + q * 5.0).xy * size, 0.0);
		NORMAL = vec3(0.0, 0.5, 0.85);
		COLOR.rgb = mix(COLOR.rgb, vec3(0.2, 0.12, 0.1) * (0.6 + UV2.x), smoothstep(0.1, 1.1, q + UV2.y * 0.2));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	WARM(0.45)
}
