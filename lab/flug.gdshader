shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// Ganze Figuren, die durch die Luft wirbeln und liegen bleiben.
// Die Instanzmatrix trägt keine Lage, sondern die Startwerte des Flugs:
// [0] Geschwindigkeit, [1] Startzeit, Dauer, Zufall, [3] Ort
// [2] Blickrichtung (ganze Zahl, 256 = einmal herum) plus Kipprichtung (Bruchteil), Drehung am Ende, Drehung am Anfang
#include "figur.gdshaderinc"
uniform highp float now = 0.0;
varying float gone;

void vertex() {
	mat4 d = MODEL_MATRIX;
	float t = now - d[1].x;
	float seed = d[1].z;
	if (t < 0.0 || t > d[1].y) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float land, rest;
		vec3 c = fly(d[3].xyz + vec3(0.0, 0.9, 0.0), d[0].xyz, t, 0.13, land, rest);
		// Wer schon flog, ist schon schlaff.
		float limp = d[2].z != 0.0 ? 1.0 : smoothstep(0.0, 0.25, t);
		float yaw = floor(d[2].x) / 256.0 * 6.283185;
		float tip = fract(d[2].x) * 6.283185;
		float flail = sin(t * (9.0 + seed * 5.0) + seed * 30.0) * (1.0 - smoothstep(land * 0.7, rest + 0.05, t));
		vec4 legs = vec4(hash(seed) * 1.6 - 0.6 + flail * 0.5, hash(seed + 1.0) * 1.4,
				hash(seed + 2.0) * 1.6 - 0.6 - flail * 0.5, hash(seed + 3.0) * 1.4) * limp;
		vec4 arms = vec4(hash(seed + 4.0) * 3.0 - 0.8 + flail, hash(seed + 5.0) * 3.0 - 0.8 - flail,
				hash(seed + 6.0) * 1.2, hash(seed + 7.0) * 1.2) * limp;
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		pose(v, n, UV.x, legs, arms);
		v.y -= 0.9;
		v = around(v, vec3(0.0, 1.0, 0.0), yaw);
		n = around(n, vec3(0.0, 1.0, 0.0), yaw);
		vec3 axis = vec3(cos(tip), 0.0, sin(tip));
		float a = mix(d[2].z, d[2].y, min(t / max(land, 0.15), 1.0));
		v = around(v, axis, a);
		n = around(n, axis, a);
		v += c;
		v.y = max(v.y, 0.03 + ground_at(c.xz));
		VERTEX = (VIEW_MATRIX * vec4(v, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	}
	gone = smoothstep(d[1].y - 1.0, d[1].y, t);
	COLOR.rgb = paint(COLOR.rgb, UV.y);
}

void fragment() {
	// Am Ende zerfällt die Figur zu Staub.
	if (gone > 0.0 && hash(dot(floor(FRAGCOORD.xy * 0.5), vec2(1.0, 57.3))) < gone) {
		discard;
	}
	ALBEDO = mix(COLOR.rgb, vec3(0.12), gone);
	ROUGHNESS = 0.8;
	WARM(0.8 * (1.0 - gone))
}
