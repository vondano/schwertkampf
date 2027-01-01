shader_type spatial;
// Weites Land: Raster wie im Kampf, dazu Felder und Wiesen, damit man beim Fliegen das Tempo sieht.
#include "waerme.gdshaderinc"
varying highp vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p, float width) {
	vec2 fw = fwidth(p) + 0.0001;
	vec2 d = abs(fract(p - 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(vec2(width), vec2(width) + fw * 1.5, d);
	return max(l.x, l.y) * clamp(1.0 - max(fw.x, fw.y) * 2.0, 0.0, 1.0);
}

float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	float far = smoothstep(70.0, 160.0, length(world_pos.xz));
	float high = smoothstep(40.0, 160.0, length(VERTEX));
	vec3 col = mix(mix(vec3(0.44, 0.47, 0.42), vec3(0.33, 0.39, 0.27), high), vec3(0.33, 0.4, 0.27), far);
	// Felder mit schiefen Grenzen
	vec2 p = world_pos.xz * mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96));
	vec2 cell = floor(vec2(p.x / 95.0, p.y / 70.0 + rnd(vec2(floor(p.x / 95.0), 3.0))));
	float r = rnd(cell);
	vec3 field = r < 0.35 ? vec3(0.3, 0.4, 0.22) : (r < 0.6 ? vec3(0.47, 0.44, 0.27) : (r < 0.8 ? vec3(0.36, 0.31, 0.22) : vec3(0.26, 0.36, 0.2)));
	col = mix(col, field, far * 0.75);
	col = mix(col, col * 0.8, grid(world_pos.xz, 0.01) * 0.6 * (1.0 - far));
	col = mix(col, col * 0.65, grid(world_pos.xz / 5.0, 0.004) * (1.0 - far * 0.7));
	// Landebahn und Wege
	float strip = step(abs(world_pos.x - 40.0), 9.0) * step(40.0, world_pos.z) * step(world_pos.z, 520.0);
	col = mix(col, vec3(0.25, 0.25, 0.26), strip * 0.85);
	float line = step(abs(world_pos.x - 40.0), 0.25) * step(0.5, fract(world_pos.z / 14.0)) * strip;
	col = mix(col, vec3(0.8), line);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	WARM(0.14 + 0.07 * r * far + 0.1 * strip)
}
