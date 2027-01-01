// Gemeinsames für das Zerstörungslabor: Körperhaltung und Flugbahn.
// UV.x = Körperteil: 0 Rumpf, 1/2 Bein links, 3/4 Bein rechts, 5/6 Arm links, 7/8 Arm rechts
// UV.y = Material: 0 Haut, 1 Stahl, 2 Holz

#include "waerme.gdshaderinc"
#include "gelaende.gdshaderinc"

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void turn_x(inout vec3 v, inout vec3 n, vec3 pivot, float a) {
	float s = sin(a), c = cos(a);
	v -= pivot;
	v = vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z) + pivot;
	n = vec3(n.x, c * n.y - s * n.z, s * n.y + c * n.z);
}

void turn_z(inout vec3 v, inout vec3 n, vec3 pivot, float a) {
	float s = sin(a), c = cos(a);
	v -= pivot;
	v = vec3(c * v.x - s * v.y, s * v.x + c * v.y, v.z) + pivot;
	n = vec3(c * n.x - s * n.y, s * n.x + c * n.y, n.z);
}

vec3 around(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

// legs = (Hüfte links, Knie links, Hüfte rechts, Knie rechts), arms = (Schulter l, r, abspreizen l, r)
void pose(inout vec3 v, inout vec3 n, float part, vec4 legs, vec4 arms) {
	if (part > 0.5 && part < 4.5) {
		float side = part < 2.5 ? -1.0 : 1.0;
		vec2 a = part < 2.5 ? legs.xy : legs.zw;
		if (part > 3.5 || (part > 1.5 && part < 2.5)) {
			turn_x(v, n, vec3(side * 0.13, 0.47, -0.06), -a.y);
		}
		turn_x(v, n, vec3(side * 0.1, 0.9, 0.0), a.x);
	} else if (part > 4.5) {
		float side = part < 6.5 ? -1.0 : 1.0;
		vec3 pivot = vec3(side * 0.19, 1.42, 0.0);
		turn_x(v, n, pivot, part < 6.5 ? arms.x : arms.y);
		turn_z(v, n, pivot, side * (part < 6.5 ? arms.z : arms.w));
	}
}

float land_at(vec3 p, vec3 v, float low) {
	float t = (v.y + sqrt(max(v.y * v.y + 19.6 * max(p.y - low, 0.0), 0.0))) / 9.8;
	return ground_at(p.xz + v.xz * t);
}

// Wurf mit einem Aufprall und Rutschen, ganz ohne Zwischenschritte berechnet
vec3 fly(vec3 p, vec3 v, float t, float low, out float land, out float rest) {
	float g = 9.8;
	// Boden dort, wo es ungefähr landet
	if (valley > 0.5) {
		float here = land_at(p, v, low + ground_at(p.xz));
		low += here;
	}
	float hit = sqrt(max(v.y * v.y + 2.0 * g * max(p.y - low, 0.0), 0.0));
	land = (v.y + hit) / g;
	float up = hit * 0.3;
	rest = land + 2.0 * up / g;
	float q = max(t - land, 0.0);
	float way = min(t, land) + 0.55 * (1.0 - exp(-q * 2.6)) / 2.6;
	float y = low;
	if (t < land) {
		y = p.y + v.y * t - 0.5 * g * t * t;
	} else if (t < rest) {
		y = low + up * q - 0.5 * g * q * q;
	}
	return vec3(p.x + v.x * way, y, p.z + v.z * way);
}

vec3 paint(vec3 skin, float kind) {
	return kind < 0.5 ? skin : (kind < 1.5 ? vec3(0.75, 0.79, 0.84) : vec3(0.09, 0.045, 0.02));
}
