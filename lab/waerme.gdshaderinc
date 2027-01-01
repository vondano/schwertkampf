// Wärmebild für den Schützen: 0 = normale Sicht, 1 = nur noch Wärme als Grauwert
global uniform float thermal;
#define WARM(h) if (thermal > 0.5) { ALBEDO = vec3(0.0); SPECULAR = 0.0; EMISSION = vec3(h); }
