shader_type spatial;
render_mode skip_vertex_transform;
// Fliegende Steine und Bretter. Startwerte in der Instanzmatrix:
// [0] Geschwindigkeit, [1] Startzeit, Dauer, Zufall, [2] Kantenlängen, [3] Ort
#include "figur.gdshaderinc"
uniform highp float now = 0.0;

void vertex() {
	mat4 d = MODEL_MATRIX;
	float t = now - d[1].x;
	float life = d[1].y;
	float seed = d[1].z;
	if (t < 0.0 || t > life) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float land, rest;
		vec3 size = d[2].xyz;
		vec3 c = fly(d[3].xyz, d[0].xyz, t, min(size.y, size.z) * 0.5, land, rest);
		vec3 spin = normalize(vec3(hash(seed + 1.0) - 0.5, hash(seed + 2.0) - 0.5, hash(seed + 3.0) - 0.5) + 0.001);
		// Beim Liegenbleiben kippt der Stein auf eine Seite.
		float a = (3.0 + 9.0 * seed) * min(t, rest) * (1.0 - smoothstep(land, rest + 0.1, t));
		float yaw = seed * 40.0;
		vec3 v = VERTEX * size * (1.0 - smoothstep(life - 0.6, life, t));
		vec3 n = NORMAL;
		v = around(around(v, vec3(0.0, 1.0, 0.0), yaw), spin, a) + c;
		n = around(around(n, vec3(0.0, 1.0, 0.0), yaw), spin, a);
		v.y = max(v.y, 0.01 + ground_at(c.xz));
		VERTEX = (VIEW_MATRIX * vec4(v, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	WARM(0.38)
}
