shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// Körperteile und Erdbrocken. Startwerte in der Instanzmatrix:
// [0] Geschwindigkeit, [1] Startzeit, Länge, Dicke, [2] Richtung mal Dauer, [3] Ort
#include "figur.gdshaderinc"
uniform highp float now = 0.0;
varying float raw;

void vertex() {
	mat4 d = MODEL_MATRIX;
	float t = now - d[1].x;
	float life = length(d[2].xyz);
	raw = 0.0;
	if (t < 0.0 || t > life || life < 0.01) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float seed = hash(d[1].x + d[3].x * 3.1 + d[3].z);
		float land, rest;
		vec3 c = fly(d[3].xyz, d[0].xyz, t, d[1].z, land, rest);
		vec3 spin = normalize(vec3(hash(seed + 1.0) - 0.5, hash(seed + 2.0) - 0.5, hash(seed + 3.0) - 0.5) + 0.001);
		float a = (6.0 + 14.0 * seed) * min(t, rest);
		vec3 dir = around(d[2].xyz / life, spin, a);
		dir = normalize(mix(dir, vec3(dir.x, 0.0, dir.z) + vec3(0.001, 0.0, 0.0), smoothstep(land - 0.05, rest, t)));
		vec3 side = normalize(cross(dir, abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 other = cross(side, dir);
		// Mesh: Röhre der Länge 1, UV.x = Überstand der Kappe
		float shrink = 1.0 - smoothstep(life - 0.7, life, t);
		float along = VERTEX.y * d[1].y + UV.x * d[1].z;
		vec3 v = c + (side * VERTEX.x + other * VERTEX.z) * d[1].z * shrink + dir * along * shrink;
		vec3 n = side * NORMAL.x + dir * NORMAL.y + other * NORMAL.z;
		raw = abs(UV.x);
		VERTEX = (VIEW_MATRIX * vec4(v, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	}
}

void fragment() {
	// Schnittstellen sind blutig, außer bei Erde (COLOR.a = 0).
	ALBEDO = mix(COLOR.rgb, vec3(0.17, 0.004, 0.003), smoothstep(0.15, 0.4, raw) * COLOR.a);
	ROUGHNESS = 0.7;
	WARM(0.12 + 0.55 * COLOR.a)
}
