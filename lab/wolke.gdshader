shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Feuer, Rauch und Leuchtspuren. Startwerte in der Instanzmatrix:
// [0] Geschwindigkeit, [1] Startzeit, Dauer, Größe, [2] Art, Zufall, Auftrieb, [3] Ort
// Art: 0 Rauch, 1 Feuer, 2 Funke
#include "figur.gdshaderinc"
uniform highp float now = 0.0;
varying float age;
varying flat float kind;
varying flat float seed;

void vertex() {
	mat4 d = MODEL_MATRIX;
	float t = now - d[1].x;
	age = t / max(d[1].y, 0.001);
	kind = d[2].x;
	seed = d[2].y;
	if (t < 0.0 || age > 1.0) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else if (kind > 1.5) {
		// Funke: Strich in Flugrichtung
		vec3 v0 = d[0].xyz - vec3(0.0, d[2].z * t, 0.0);
		vec3 p = d[3].xyz + d[0].xyz * t - vec3(0.0, 0.5 * d[2].z * t * t, 0.0);
		vec3 a = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		vec3 dir = mat3(VIEW_MATRIX) * v0;
		vec3 side = normalize(cross(dir, a) + vec3(0.0001));
		// Schnelle Leuchtspuren sollen nicht hinter der Mündung anfangen.
		VERTEX = a + dir * max(VERTEX.y * 0.035, -t) + side * VERTEX.x * d[1].z * (1.0 - age);
	} else {
		float way = (1.0 - exp(-t * 2.8)) / 2.8;
		vec3 p = d[3].xyz + d[0].xyz * way + vec3(0.0, d[2].z * t, 0.0);
		p.y = max(p.y, d[1].z * 0.25 + ground_at(p.xz));
		float size = d[1].z * (kind > 0.5 ? 0.45 + 0.75 * sqrt(age) : 0.5 + 0.9 * sqrt(age));
		float a = seed * 6.28 + (seed - 0.5) * t;
		vec2 corner = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(corner * size, 0.0);
	}
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(dot(i, vec2(1.0, 57.0))), b = hash(dot(i + vec2(1.0, 0.0), vec2(1.0, 57.0)));
	float c = hash(dot(i + vec2(0.0, 1.0), vec2(1.0, 57.0))), e = hash(dot(i + vec2(1.0), vec2(1.0, 57.0)));
	return mix(mix(a, b, f.x), mix(c, e, f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	if (kind > 1.5) {
		ALBEDO = COLOR.rgb;
		ALPHA = (1.0 - age) * (1.0 - abs(q.x));
	} else {
		float lumps = noise(UV * 3.5 + seed * 20.0) * 0.6 + noise(UV * 8.0 + seed * 50.0) * 0.4;
		float body = smoothstep(0.0, 0.45, (1.0 - length(q)) + (lumps - 0.55) * 0.7);
		if (kind > 0.5) {
			float heat = clamp(1.25 - age * 1.7 + (lumps - 0.5) * 1.2, 0.0, 1.0);
			vec3 fire = mix(vec3(0.75, 0.1, 0.01), vec3(1.0, 0.85, 0.45), smoothstep(0.35, 0.95, heat));
			ALBEDO = mix(vec3(0.09, 0.08, 0.075), fire, smoothstep(0.05, 0.4, heat));
			ALPHA = body * (1.0 - smoothstep(0.55, 1.0, age));
		} else {
			ALBEDO = COLOR.rgb * (0.75 + lumps * 0.5);
			ALPHA = body * COLOR.a * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.3, 1.0, age));
		}
	}
	if (thermal > 0.5) {
		ALBEDO = vec3(kind > 0.5 ? 1.0 - age * 0.5 : 0.3);
		ALPHA *= kind > 0.5 ? 1.0 : 0.45;
	}
}
