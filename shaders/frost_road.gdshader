shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Calzada helada del Nivel 3 "Valle Helado": adoquines frios azul-gris con
// escarcha en los bordes, brillo de hielo en el centro transitado y juntas
// oscuras que recortan la calzada contra la nieve.

uniform vec3 stone_cold : source_color = vec3(0.30, 0.38, 0.52);
uniform vec3 stone_dark : source_color = vec3(0.16, 0.22, 0.34);
uniform vec3 stone_light : source_color = vec3(0.46, 0.56, 0.72);
uniform vec3 joint_color : source_color = vec3(0.07, 0.10, 0.17);
uniform vec3 frost_color : source_color = vec3(0.72, 0.82, 0.94);
uniform float row_height = 0.36;
uniform float stone_length = 0.58;
uniform float joint_width = 0.018;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 cell_size = vec2(stone_length, row_height);
	float row = floor(UV.y / row_height);
	float offset = mod(row, 2.0) * stone_length * 0.5 + hash21(vec2(row, 7.3)) * 0.1;
	vec2 cell = vec2(UV.x + offset, UV.y);
	vec2 id = floor(cell / cell_size);
	vec2 f = fract(cell / cell_size);

	vec2 edge = min(f, 1.0 - f) * cell_size;
	float edge_min = min(edge.x, edge.y);
	float joint = smoothstep(joint_width, joint_width * 0.35, edge_min);

	float tone = hash21(id);
	float speck = hash21(id * 1.7 + 3.1);
	vec3 stone = mix(stone_dark, stone_cold, tone);
	stone = mix(stone, stone_light, speck * 0.22);
	stone *= 1.0 + (tone - 0.5) * 0.18;
	stone = mix(stone, vec3(dot(stone, vec3(0.299, 0.587, 0.114))), 0.10);

	// Centro transitado: losas mas oscuras y pulidas por el paso.
	float center = 1.0 - clamp(abs(UV.x - 1.5) / 1.5, 0.0, 1.0);
	float wear = smoothstep(0.22, 1.0, center) * (0.4 + 0.6 * tone);
	stone = mix(stone, stone_light * 0.85, wear * 0.28);

	// Escarcha acumulada en bordes y juntas.
	float border = smoothstep(0.32, 0.0, min(UV.x, 3.0 - UV.x));
	float drift = smoothstep(0.45, 0.9, sin(world_pos.x * 1.7 + world_pos.z * 2.3) * 0.5 + 0.5);
	float frost = clamp(border * (0.35 + drift * 0.45) + (1.0 - tone) * 0.10, 0.0, 0.72);
	stone = mix(stone, frost_color, frost);

	// Juntas oscuras.
	stone = mix(stone, joint_color, joint * 0.62);

	// Faldas laterales mas oscuras, sin brillo.
	float up = clamp(world_normal.y, 0.0, 1.0);
	stone *= mix(0.40, 1.0, up);

	float grain = hash21(floor(world_pos.xz * 34.0));
	stone *= 0.93 + grain * 0.14;

	ALBEDO = stone;
	ROUGHNESS = mix(0.9, 0.42, wear * up * (1.0 - frost * 0.6));
	METALLIC = 0.0;
	SPECULAR = mix(0.28, 0.55, wear * up);
}
