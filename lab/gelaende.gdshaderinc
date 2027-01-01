// Höhe des Geländes in der Belagerung. Gleiche Formel wie LabLand.height(), immer beide ändern.
global uniform float valley;

float ground_at(vec2 p) {
	if (valley < 0.5) {
		return 0.0;
	}
	float own = 18.0 * clamp((66.0 - length(p - vec2(0.0, 34.0))) / 30.0, 0.0, 1.0);
	float s = (-100.5 - p.y) / 24.0;
	float up = 6.0 * (1.0 - smoothstep(-100.5, -88.0, p.y));
	if (s >= 0.0) {
		float k = min(floor(s), 3.0);
		up = 6.0 * (k + 1.0) + (k < 2.5 ? 6.0 * smoothstep(15.0, 24.0, fract(s) * 24.0) : 0.0);
	}
	up *= (1.0 - smoothstep(70.0, 130.0, abs(p.x))) * smoothstep(-290.0, -205.0, p.y);
	return max(own, up);
}
