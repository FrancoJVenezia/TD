shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Río Arcano del Nivel 1: agua turquesa-azul profunda con estelas alargadas
// de corriente en X, espuma fina en orillas y pilares, y brillo dorado.
// La emisión sutil mantiene la croma turquesa incluso en sombra (nunca gris).

uniform vec3 deep_color : source_color = vec3(0.045, 0.17, 0.27); // #0B2B45
uniform vec3 shallow_color : source_color = vec3(0.12, 0.41, 0.48); // #1F697A
uniform vec3 sunset_color : source_color = vec3(1.0, 0.68, 0.38);
uniform vec3 foam_color : source_color = vec3(0.82, 0.93, 0.93);
uniform float flow_speed : hint_range(0.0, 4.0) = 0.5;
uniform float foam_strength : hint_range(0.0, 2.0) = 0.62;
uniform float emission_strength : hint_range(0.0, 1.0) = 0.22;

// Pilares del puente en coordenadas de mundo (el puente cruza en z = -1.5).
const vec2 PIER_A = vec2(2.28, -4.35);
const vec2 PIER_B = vec2(2.28, 1.35);
const vec2 PIER_C = vec2(-2.28, -4.35);
const vec2 PIER_D = vec2(-2.28, 1.35);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 1.1 + TIME * 0.5) * 0.5 + sin(world_pos.x * 2.7 - TIME * 0.8) * 0.5;
	VERTEX.y += w * 0.025;
}

void fragment() {
	float t = TIME * flow_speed;
	float x = world_pos.x;
	float v = UV.y;

	// Vetas de corriente estiradas en X (nunca manchas circulares).
	float s1 = sin(x * 0.55 - t * 2.2 + sin(v * 9.0) * 1.6);
	float s2 = sin(x * 1.15 - t * 3.1 + v * 23.0 + sin(x * 0.3 + t) * 1.2);
	float s3 = sin(x * 2.4 - t * 4.4 + v * 41.0);
	float streak = s1 * 0.5 + s2 * 0.34 + s3 * 0.16;
	streak = streak * 0.5 + 0.5;

	// Seda: transición amplia y suave, sin rayas horizontales duras.
	vec3 water_col = mix(deep_color, shallow_color, smoothstep(0.22, 0.88, streak) * 0.78);

	// Espuma estilizada: línea fina pegada a las orillas (v cerca de 0 y 1).
	float edge = max(smoothstep(0.07, 0.0, v), smoothstep(0.93, 1.0, v));
	float lace = 0.62 + 0.38 * sin(x * 2.6 - t * 2.2 + v * 15.0);
	float foam = edge * lace * 0.7;

	// Espuma alrededor de los pilares del puente.
	vec2 wp = world_pos.xz;
	float pier_d = min(min(distance(wp, PIER_A), distance(wp, PIER_B)),
			min(distance(wp, PIER_C), distance(wp, PIER_D)));
	float pier_ring = smoothstep(0.95, 0.30, pier_d);
	pier_ring *= 0.55 + 0.45 * sin(t * 3.0 + pier_d * 16.0);
	foam = max(foam, pier_ring * 0.62);

	vec3 col = mix(water_col, foam_color, clamp(foam * foam_strength, 0.0, 0.7));

	// Brillo dorado cálido del cielo al atardecer sobre las crestas.
	float glint = pow(max(streak - 0.6, 0.0), 2.0);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fresnel = pow(1.0 - clamp(view_dir.y, 0.0, 1.0), 2.0);
	col = mix(col, sunset_color, clamp(glint * 0.4 + fresnel * 0.25, 0.0, 0.6));

	ALBEDO = col;
	EMISSION = water_col * emission_strength + foam_color * foam * 0.25
			+ sunset_color * glint * 0.14;
	ROUGHNESS = mix(0.3, 0.08, foam);
	METALLIC = 0.08;
}
