shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Estanque congelado del Nivel 3: hielo azul profundo con vetas, grietas
// celulares, reflejos de aurora y nieve acumulada en el borde.

uniform vec3 ice_deep : source_color = vec3(0.03, 0.13, 0.25);
uniform vec3 ice_mid : source_color = vec3(0.08, 0.34, 0.49);
uniform vec3 ice_bright : source_color = vec3(0.28, 0.66, 0.80);
uniform vec3 crack_color : source_color = vec3(0.70, 0.92, 1.0);
uniform vec3 snow_color : source_color = vec3(0.74, 0.83, 0.92);
uniform vec3 aurora_green : source_color = vec3(0.25, 0.82, 0.66);
uniform vec3 aurora_violet : source_color = vec3(0.50, 0.42, 0.92);
uniform float crack_strength = 0.52;
uniform float snow_edge = 0.58;

varying vec3 world_pos;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash22(vec2 p) {
	float n = sin(dot(p, vec2(41.0, 289.0)));
	return fract(vec2(262144.0, 32768.0) * n);
}

float voronoi_edge(vec2 p) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash22(g + o) - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(6.0, 4.0) + vec2(TIME * 0.0, 1.3);
	float e1 = voronoi_edge(p);
	float e2 = voronoi_edge(p * 2.15 + 11.7);
	float crack = 1.0 - smoothstep(0.0, 0.085, e1);
	crack = max(crack, (1.0 - smoothstep(0.0, 0.055, e2)) * 0.55);

	// Vetas de hielo: bandas suaves que siguen el eje del estanque.
	float swirl = sin(world_pos.x * 1.35 + world_pos.z * 1.9 + sin(world_pos.x * 0.7) * 1.4);
	float band = 0.5 + 0.5 * sin(world_pos.x * 0.85 - world_pos.z * 1.25 + p.x * 0.55);
	float mixv = clamp(band * 0.72 + swirl * 0.16 + 0.18, 0.0, 1.0);
	vec3 col = mix(ice_deep, ice_mid, smoothstep(0.12, 0.86, mixv));
	col = mix(col, ice_bright, smoothstep(0.58, 0.96, band) * 0.5);

	// Reflejo difuso de aurora sobre el hielo.
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - clamp(view.y, 0.0, 1.0), 2.0);
	float a1 = smoothstep(0.30, 0.95, 0.5 + 0.5 * sin(world_pos.x * 0.9 + world_pos.z * 1.5 + TIME * 0.12));
	float a2 = smoothstep(0.50, 0.98, 0.5 + 0.5 * sin(world_pos.x * 0.6 - world_pos.z * 2.0 - TIME * 0.09 + 1.7));
	col = mix(col, aurora_green, a1 * (0.14 + fres * 0.24));
	col = mix(col, aurora_violet, a2 * (0.09 + fres * 0.17));

	// Nieve pegada al borde del estanque (radio eliptico en UV).
	float rad = length((UV - 0.5) * 2.0);
	float n = 0.5 + 0.5 * sin(world_pos.x * 3.1 + sin(world_pos.z * 2.3) * 2.0) * cos(world_pos.z * 2.7 + sin(world_pos.x * 1.9));
	float snow = smoothstep(0.90, 0.995, rad + (n - 0.5) * 0.10 + (snow_edge - 0.58));
	col = mix(col, snow_color, snow * 0.86);
	crack *= 1.0 - snow * 0.9;
	col = mix(col, crack_color, crack * crack_strength);

	ALBEDO = col;
	ROUGHNESS = mix(0.10, 0.55, snow);
	METALLIC = mix(0.18, 0.0, snow);
	SPECULAR = 0.66;
	EMISSION = col * 0.16 + crack_color * crack * 0.22 + aurora_green * a1 * 0.06;
}
