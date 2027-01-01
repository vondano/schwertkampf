shader_type spatial;
// Endloser Boden: Das Raster hängt an der Weltposition, nicht am Mesh.
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p, float width) {
	vec2 fw = fwidth(p) + 0.0001;
	vec2 d = abs(fract(p - 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(vec2(width), vec2(width) + fw * 1.5, d);
	return max(l.x, l.y) * clamp(1.0 - max(fw.x, fw.y) * 2.0, 0.0, 1.0);
}

void fragment() {
	vec3 col = vec3(0.44, 0.47, 0.42);
	col = mix(col, vec3(0.36, 0.39, 0.35), grid(world_pos.xz, 0.01) * 0.6);
	col = mix(col, vec3(0.28, 0.31, 0.28), grid(world_pos.xz / 5.0, 0.004));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
