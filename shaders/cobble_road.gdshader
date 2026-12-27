shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Calzada empedrada del Nivel 1: adoquines procedurales cálidos, juntas
// oscuras, desgaste central y algo de musgo en los bordes.

uniform vec3 stone_warm : source_color = vec3(0.541, 0.451, 0.361); // #8A735C
uniform vec3 stone_dark : source_color = vec3(0.459, 0.376, 0.298); // #75604C
uniform vec3 stone_worn : source_color = vec3(0.616, 0.522, 0.420); // #9D856B
uniform vec3 joint_color : source_color = vec3(0.369, 0.306, 0.251); // #5E4E40
uniform vec3 moss_color : source_color = vec3(0.239, 0.337, 0.184);
uniform float row_height = 0.36;
uniform float stone_length = 0.58;
uniform float joint_width = 0.016;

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
	// UV en metros: u cruza el ancho de la calzada, v avanza por el camino.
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
	vec3 stone = mix(stone_dark, stone_warm, tone);
	stone = mix(stone, stone_worn, speck * 0.14);
	// Variación sutil por losa (±8 %), sin saltos de tono entre adoquines.
	stone *= 1.0 + (tone - 0.5) * 0.16;
	// Desatura un poco: la luz cálida del atardecer ya aporta el naranja.
	stone = mix(stone, vec3(dot(stone, vec3(0.299, 0.587, 0.114))), 0.12);

	// Desgaste central: las losas del medio del camino están más pulidas.
	float center = 1.0 - clamp(abs(UV.x - 1.5) / 1.5, 0.0, 1.0);
	float wear = smoothstep(0.25, 1.0, center) * (0.45 + 0.55 * tone);
	stone = mix(stone, stone_worn, wear * 0.4);

	// Musgo tenue en las juntas de los bordes.
	float border = smoothstep(0.25, 0.0, min(UV.x, 3.0 - UV.x));
	stone = mix(stone, moss_color, border * (1.0 - joint) * 0.22);

	// Juntas finas en marrón piedra suave, nunca negro puro.
	stone = mix(stone, joint_color, joint * 0.55);

	// Faldas laterales: más oscuras, sin brillo de superficie.
	float up = clamp(world_normal.y, 0.0, 1.0);
	stone *= mix(0.42, 1.0, up);

	float grain = hash21(floor(world_pos.xz * 34.0));
	stone *= 0.94 + grain * 0.12;

	ALBEDO = stone;
	ROUGHNESS = mix(0.94, 0.6, wear * up);
	METALLIC = 0.0;
	SPECULAR = 0.28;
}
