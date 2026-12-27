shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Oasis cristalino del Nivel 2 "Cañón Carmesí":
// Centro verde esmeralda profundo, turquesa luminoso, caústicas suaves,
// reflejos dorados de atardecer y borde orgánico de espuma y arena húmeda.

uniform vec3 water_deep : source_color = vec3(0.043, 0.294, 0.322);     // #0B4B52
uniform vec3 water_mid : source_color = vec3(0.118, 0.557, 0.533);      // #1E8E88
uniform vec3 water_shallow : source_color = vec3(0.341, 0.769, 0.706);  // #57C4B4
uniform vec3 foam_color : source_color = vec3(0.86, 0.96, 0.92);
uniform vec3 wet_sand : source_color = vec3(0.56, 0.38, 0.24);
uniform vec3 sunset_glint : source_color = vec3(1.0, 0.74, 0.40);
uniform float emission_strength : hint_range(0.0, 0.6) = 0.18;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world_pos.x * 1.9 + TIME * 1.2) * 0.5 + cos(world_pos.z * 2.1 - TIME * 1.0) * 0.5;
	VERTEX.y += wave * 0.015;
}

void fragment() {
	float rad = length((UV - 0.5) * 2.0);
	float t = TIME * 0.55;

	// Causticas suaves animadas.
	float c1 = sin(world_pos.x * 2.1 + t + sin(world_pos.z * 1.7 - t * 0.6) * 1.2);
	float c2 = cos(world_pos.z * 2.4 - t * 1.1 + sin(world_pos.x * 1.5 + t * 0.8) * 1.1);
	float caustic = clamp((c1 * 0.5 + c2 * 0.5) * 0.5 + 0.5, 0.0, 1.0);
	float shimmer = smoothstep(0.60, 0.98, caustic);

	// Transicion de profundidad desde el centro hacia la orilla.
	vec3 col = mix(water_deep, water_mid, smoothstep(0.18, 0.78, rad));
	col = mix(col, water_shallow, smoothstep(0.62, 0.94, rad) * 0.85);
	col = mix(col, water_shallow * 1.12, shimmer * 0.26 * (1.0 - smoothstep(0.75, 1.0, rad)));

	// Reflejos dorados del cielo al atardecer via Fresnel.
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fresnel = pow(1.0 - clamp(view_dir.y, 0.0, 1.0), 2.2);
	col = mix(col, sunset_glint, clamp(fresnel * 0.34 + shimmer * fresnel * 0.22, 0.0, 0.45));

	// Borde organico de espuma y arena humeda.
	float wobble = sin(world_pos.x * 3.4 + world_pos.z * 2.7) * 0.045;
	float r_org = rad + wobble;
	float foam = smoothstep(0.84, 0.92, r_org) * (1.0 - smoothstep(0.94, 0.99, r_org));
	float shore = smoothstep(0.92, 1.02, r_org);
	col = mix(col, foam_color, foam * (0.45 + 0.35 * shimmer));
	col = mix(col, wet_sand, shore * 0.55);

	ALBEDO = col;
	EMISSION = col * emission_strength + foam_color * foam * 0.14;
	ROUGHNESS = mix(0.10, 0.65, shore);
	METALLIC = mix(0.14, 0.0, shore);
	SPECULAR = 0.65;
}
