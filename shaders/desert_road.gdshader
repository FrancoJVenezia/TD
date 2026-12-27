shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Calzada desértica original del Nivel 2 "Cañón Carmesí":
// Lajas poligonales irregulares de arenisca (Voronoi 2D), cenefa carmesí-dorada
// en ambos bordes, desgaste central de caravanas y arena arrastrada por el viento.

uniform vec3 sand_light : source_color = vec3(0.90, 0.78, 0.60);      // #E6C799
uniform vec3 stone_gold : source_color = vec3(0.84, 0.72, 0.56);      // #D6B88F
uniform vec3 stone_warm : source_color = vec3(0.68, 0.53, 0.39);      // #AD8763
uniform vec3 stone_terracotta : source_color = vec3(0.49, 0.34, 0.25); // #7D5740
uniform vec3 joint_color : source_color = vec3(0.22, 0.13, 0.09);     // #382117
uniform vec3 border_crimson : source_color = vec3(0.56, 0.15, 0.13);
uniform vec3 border_gold : source_color = vec3(0.90, 0.68, 0.32);
uniform float tile_scale = 2.05;
uniform float road_width = 2.9;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash22(vec2 p) {
	float n = sin(dot(p, vec2(41.0, 289.0)));
	return fract(vec2(262144.0, 32768.0) * n);
}

// Voronoi 2D: devuelve x = distancia al borde (junta), y = hash unico de la laja.
vec2 voronoi_flagstone(vec2 p) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	vec2 best_id = vec2(0.0);
	vec2 best_r = vec2(0.0);
	float d1 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 cell_id = g + o;
			vec2 jitter = hash22(cell_id) * 0.72 + 0.14;
			vec2 r = o + jitter - f;
			float d = dot(r, r);
			if (d < d1) {
				d1 = d;
				best_r = r;
				best_id = cell_id;
			}
		}
	}
	float edge_d = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 cell_id = g + o;
			vec2 jitter = hash22(cell_id) * 0.72 + 0.14;
			vec2 r = o + jitter - f;
			vec2 diff = r - best_r;
			if (dot(diff, diff) > 0.0001) {
				float dist = dot(0.5 * (best_r + r), normalize(diff));
				edge_d = min(edge_d, dist);
			}
		}
	}
	return vec2(edge_d, hash21(best_id));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// UV en metros: u cruza el ancho [0..road_width], v avanza por la curva.
	vec2 vuv = vec2(UV.x * tile_scale, UV.y * tile_scale * 0.92);
	vec2 vor = voronoi_flagstone(vuv);
	float edge_dist = vor.x;
	float tone = vor.y;

	// Juntas organicas de arena compactada entre lajas poligonales.
	float joint = 1.0 - smoothstep(0.036, 0.078, edge_dist);
	float bevel = smoothstep(0.06, 0.18, edge_dist);

	// Tono de cada laja de arenisca.
	vec3 stone = mix(stone_terracotta, stone_warm, smoothstep(0.0, 0.65, tone));
	stone = mix(stone, stone_gold, smoothstep(0.55, 1.0, tone));
	stone *= 0.94 + bevel * 0.10;

	// Cenefa geometrica carmesi y dorada cerca de ambos bordes.
	float edge_m = min(UV.x, road_width - UV.x);
	float band = smoothstep(0.14, 0.20, edge_m) * (1.0 - smoothstep(0.33, 0.39, edge_m));
	float chevron = step(0.48, fract((UV.y + abs(UV.x - road_width * 0.5) * 0.45) * 1.35));
	vec3 trim_col = mix(border_crimson, border_gold, chevron * 0.55);
	stone = mix(stone, trim_col, band * 0.78 * (1.0 - joint * 0.65));

	// Desgaste central de caravanas: losas mas pulidas y luminosas en el medio.
	float center = 1.0 - clamp(abs(UV.x - road_width * 0.5) / (road_width * 0.5), 0.0, 1.0);
	float wear = smoothstep(0.28, 1.0, center) * (0.45 + 0.55 * tone);
	stone = mix(stone, stone_gold * 1.08, wear * 0.34);

	// Juntas rellenas de arena ocre oscura.
	stone = mix(stone, joint_color, joint * 0.80);

	// Arena arrastrada por el viento invadiendo bordes y juntas con ondas.
	float ripple = 0.5 + 0.5 * sin(world_pos.x * 2.9 + world_pos.z * 1.9 + sin(world_pos.z * 0.8) * 1.4);
	float drift_noise = 0.5 + 0.5 * sin(world_pos.x * 0.75 - world_pos.z * 0.62 + 1.1);
	float edge_sand = smoothstep(0.50, 0.02, edge_m) * (0.42 + drift_noise * 0.48);
	float joint_sand = joint * smoothstep(0.55, 0.95, drift_noise) * 0.45;
	float sand_mask = clamp(edge_sand + joint_sand, 0.0, 0.78);
	vec3 drift_col = sand_light * (0.93 + ripple * 0.09);
	stone = mix(stone, drift_col, sand_mask);

	// Faldas laterales oscurecidas para espesor limpio.
	float up = clamp(world_normal.y, 0.0, 1.0);
	stone *= mix(0.42, 1.0, up);

	float grain = hash21(floor(world_pos.xz * 36.0));
	stone *= 0.94 + grain * 0.12;

	ALBEDO = stone;
	ROUGHNESS = mix(0.92, 0.58, wear * up * (1.0 - sand_mask));
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.44, wear * up * (1.0 - sand_mask));
}
