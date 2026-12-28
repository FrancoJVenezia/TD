class_name MenuBackdrop3D extends Node3D

## Diorama 3D en tiempo real para el menú principal.
## Toma cinematográfica de ángulo bajo mirando hacia arriba a las terrazas
## fortificadas con las 4 torres reales (.glb), iluminación crepuscular lateral
## cálida vs escarcha cyan, profundidad de campo y partículas finas.

const TOWER_ARROW_SCENE: PackedScene = preload("res://assets/models/tower_arrow.glb")
const TOWER_CANNON_SCENE: PackedScene = preload("res://assets/models/tower_cannon.glb")
const TOWER_FROST_SCENE: PackedScene = preload("res://assets/models/tower_frost.glb")
const TOWER_SUPPORT_SCENE: PackedScene = preload("res://assets/models/tower_support.glb")
const ENEMY_GRUNT_SCENE: PackedScene = preload("res://assets/models/enemy_grunt.glb")
const ENEMY_TANK_SCENE: PackedScene = preload("res://assets/models/enemy_tank.glb")
const ENEMY_BOSS_SCENE: PackedScene = preload("res://assets/models/enemy_boss.glb")
const CITADEL_SCENE: PackedScene = preload("res://scenes/levels/citadel_base.tscn")

## Posición baja en la calzada mirando hacia arriba y a la derecha (regla de tercios).
const CAM_BASE_POS := Vector3(-4.65, 1.78, 11.1)
const CAM_BASE_LOOK := Vector3(2.35, 2.72, -1.1)

var _active: bool = false
var _time: float = 0.0
var _focus_offset := Vector3.ZERO
var _target_focus_offset := Vector3.ZERO
var _mouse_offset := Vector2.ZERO

var _camera: Camera3D
var _sun: DirectionalLight3D
var _world_env: WorldEnvironment
var _crystal: Node3D
var _arrow_head: Node3D
var _cannon_head: Node3D
var _torch_lights: Array[OmniLight3D] = []
var _torch_base_energies: Array[float] = []
var _banners: Array[MeshInstance3D] = []


func _ready() -> void:
	_build_environment()
	_build_camera()
	_build_terrain_and_cliffs()
	_build_bastion_towers()
	_build_distant_world()
	_build_particles()
	set_active(false)


func set_active(on: bool) -> void:
	_active = on
	visible = on
	set_process(on)
	if _camera != null:
		_camera.current = on
	for child in get_children():
		if child is Light3D:
			(child as Light3D).visible = on
	if _world_env != null:
		if on:
			if _world_env.get_parent() == null:
				add_child(_world_env)
		else:
			if _world_env.get_parent() == self:
				remove_child(_world_env)


func set_focus_preset(preset: StringName) -> void:
	match preset:
		&"play":
			_target_focus_offset = Vector3(-0.1, 0.05, 0.1)
		&"upgrades":
			_target_focus_offset = Vector3(0.5, 0.55, -0.35)
		&"quit":
			_target_focus_offset = Vector3(-0.35, -0.2, 0.2)
		_:
			_target_focus_offset = Vector3.ZERO


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta

	var vp := get_viewport()
	if vp != null:
		var vp_size := vp.get_visible_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			var m := vp.get_mouse_position() / vp_size
			var norm := Vector2(clampf(m.x * 2.0 - 1.0, -1.0, 1.0), clampf(m.y * 2.0 - 1.0, -1.0, 1.0))
			_mouse_offset = _mouse_offset.lerp(norm, minf(1.0, delta * 3.0))

	_focus_offset = _focus_offset.lerp(_target_focus_offset, minf(1.0, delta * 2.6))

	# Paneo cinematográfico amplio y suave (estilo diorama/Minecraft) manteniendo
	# el bastión encuadrado a la derecha mientras crea paralaje 3D real entre capas.
	var pan_t := _time * 0.16
	var pan_pos := Vector3(
		sin(pan_t) * 2.15,
		sin(pan_t * 0.7 + 0.6) * 0.36,
		(cos(pan_t) - 1.0) * 0.95
	)
	var pan_look := Vector3(
		sin(pan_t) * 0.42,
		cos(pan_t * 0.7) * 0.14,
		0.0
	)
	var parallax := Vector3(_mouse_offset.x * 0.32, -_mouse_offset.y * 0.15, 0.0)
	_camera.position = CAM_BASE_POS + pan_pos + parallax
	_camera.look_at(CAM_BASE_LOOK + pan_look + _focus_offset, Vector3.UP)

	if _crystal != null:
		_crystal.rotate_y(delta * 0.85)
		_crystal.position.y = 1.48 + sin(_time * 1.9) * 0.05
	if _arrow_head != null:
		_arrow_head.rotation.y = -0.65 + sin(_time * 0.55) * 0.25
	if _cannon_head != null:
		_cannon_head.rotation.y = -0.88 + sin(_time * 0.38 + 1.2) * 0.16

	for i in _torch_lights.size():
		var flicker := 1.0 + sin(_time * 7.2 + i * 2.1) * 0.07 + sin(_time * 12.6 + i) * 0.03
		_torch_lights[i].light_energy = _torch_base_energies[i] * flicker

	for i in _banners.size():
		_banners[i].rotation.z = sin(_time * 2.3 + i * 1.3) * 0.06


func _build_environment() -> void:
	# Iluminación lateral rasante de hora dorada (desde derecha-frente/lado, nunca directo al lente).
	_sun = DirectionalLight3D.new()
	_sun.name = "KeySun"
	_sun.light_color = Color(1.0, 0.80, 0.56)
	_sun.light_energy = 1.95
	_sun.shadow_enabled = true
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.0
	_sun.position = Vector3(16.0, 9.5, 6.0)
	add_child(_sun)
	_sun.look_at(Vector3(1.0, 2.0, -1.0), Vector3.UP)

	# Luz de relleno fría azulada desde izquierda-arriba para volumen nítido en sombras.
	var fill := DirectionalLight3D.new()
	fill.name = "CoolRim"
	fill.light_color = Color(0.48, 0.70, 1.0)
	fill.light_energy = 0.72
	fill.shadow_enabled = false
	fill.position = Vector3(-14.0, 9.0, 4.0)
	add_child(fill)
	fill.look_at(Vector3(1.5, 2.2, 0.0), Vector3.UP)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.06, 0.10, 0.21)
	sky_mat.sky_horizon_color = Color(0.64, 0.40, 0.30)
	sky_mat.sky_curve = 0.16
	sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.10)
	sky_mat.ground_horizon_color = Color(0.24, 0.20, 0.22)
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.15

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.78
	env.ambient_light_color = Color(0.26, 0.34, 0.50)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02
	env.ssao_enabled = true
	env.ssao_radius = 1.15
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_bloom = 0.045
	env.glow_hdr_threshold = 1.38
	env.fog_enabled = true
	env.fog_light_color = Color(0.30, 0.27, 0.34)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0085
	env.fog_sky_affect = 0.35
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0045
	env.volumetric_fog_albedo = Color(0.68, 0.62, 0.66)
	env.volumetric_fog_emission = Color(0.05, 0.05, 0.08)
	env.volumetric_fog_emission_energy = 0.12
	env.volumetric_fog_anisotropy = 0.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08

	_world_env = WorldEnvironment.new()
	_world_env.name = "DioramaEnvironment"
	_world_env.environment = env
	add_child(_world_env)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "DioramaCamera"
	_camera.fov = 40.0
	_camera.near = 0.2
	_camera.far = 180.0
	_camera.position = CAM_BASE_POS

	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 22.0
	attrs.dof_blur_far_transition = 18.0
	attrs.dof_blur_near_enabled = true
	attrs.dof_blur_near_distance = 3.0
	attrs.dof_blur_near_transition = 1.6
	attrs.dof_blur_amount = 0.06
	_camera.attributes = attrs

	add_child(_camera)
	_camera.look_at(CAM_BASE_LOOK, Vector3.UP)


func _build_terrain_and_cliffs() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	add_child(terrain)

	var grass_mat := _mat(Color(0.16, 0.27, 0.18), 0.92)
	var moss_cap_mat := _mat(Color(0.22, 0.36, 0.20), 0.88)
	var cliff_mat := _mat(Color(0.26, 0.29, 0.35), 0.89)
	var cliff_dark := _mat(Color(0.19, 0.22, 0.28), 0.91)
	var stone_mat := _mat(Color(0.50, 0.48, 0.44), 0.84)
	var stone_trim := _mat(Color(0.35, 0.37, 0.42), 0.86)
	var road_mat := _mat(Color(0.42, 0.35, 0.28), 0.94)

	# Terreno facetado low-poly de valle y colinas.
	var ground := MeshInstance3D.new()
	ground.name = "ValleyGround"
	ground.mesh = _build_faceted_ground(54.0, 54.0, 32)
	ground.material_override = grass_mat
	terrain.add_child(ground)

	# Calzada empedrada que serpentea desde abajo-izquierda hacia el paso entre las torres.
	var road_steps := [
		Vector3(-2.7, 0.08, 8.8),
		Vector3(-1.9, 0.14, 7.2),
		Vector3(-1.0, 0.22, 5.6),
		Vector3(-0.2, 0.32, 4.0),
		Vector3(0.6, 0.48, 2.3),
		Vector3(1.2, 0.66, 0.5),
		Vector3(1.3, 0.82, -1.4),
		Vector3(0.6, 0.88, -3.5),
		Vector3(-0.6, 0.80, -5.8),
		Vector3(-2.1, 0.65, -8.2),
	]
	for i in range(road_steps.size() - 1):
		var a: Vector3 = road_steps[i]
		var b: Vector3 = road_steps[i + 1]
		var mid := (a + b) * 0.5
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.72, 0.16, a.distance_to(b) + 0.35)
		seg.mesh = bm
		seg.material_override = road_mat
		seg.position = mid
		terrain.add_child(seg)
		seg.look_at(b, Vector3.UP)

		for side in [-0.96, 0.96]:
			var curb := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.24, 0.24, 0.58)
			curb.mesh = cm
			curb.material_override = stone_trim
			curb.position = Vector3(side, 0.08, 0.0)
			seg.add_child(curb)

	# --- 4 Bastiones rocosos esculpidos con siluetas limpias y separadas ---
	# Bastión 1 (Frente-derecha baja: Cañón)
	_build_sculpted_bastion(terrain, Vector3(2.55, 0.0, 3.35), 1.80, 1.32, 11, cliff_mat, cliff_dark, stone_mat, stone_trim, moss_cap_mat)
	# Bastión 2 (Centro-izquierda elevado: Torre Arquera, silueta recortada limpia)
	_build_sculpted_bastion(terrain, Vector3(-0.75, 0.0, 0.35), 1.72, 2.25, 22, cliff_mat, cliff_dark, stone_mat, stone_trim, moss_cap_mat)
	# Bastión 3 (Derecha escarpada: Torre de Hielo separada claramente del Cañón)
	_build_sculpted_bastion(terrain, Vector3(6.35, 0.0, 0.55), 1.85, 2.58, 33, cliff_dark, cliff_mat, stone_trim, stone_mat, cliff_dark)
	# Bastión 4 (Cumbre central posterior: Obelisco Solar coronando el centro-derecha)
	_build_sculpted_bastion(terrain, Vector3(2.45, 0.0, -4.15), 2.10, 3.85, 44, cliff_mat, cliff_dark, stone_mat, stone_trim, moss_cap_mat)

	# Muro puente / arco de piedra conectando la cumbre hacia la ciudadela.
	_build_fortress_wall(terrain, Vector3(4.6, 3.4, -7.2), Vector3(7.6, 4.2, -10.8), stone_mat, stone_trim)

	# Rocas escarpadas de encuadre (izquierda en sombra + derecha).
	var fg_rocks := [
		[Vector3(-6.8, 0.4, 7.6), Vector3(2.4, 1.6, 2.0), 0.4],
		[Vector3(-5.4, 0.1, 5.2), Vector3(1.6, 0.9, 1.4), 1.2],
		[Vector3(1.2, 0.15, 7.2), Vector3(1.0, 0.5, 0.85), 2.1],
		[Vector3(6.2, 0.5, 4.8), Vector3(2.2, 1.4, 1.9), 0.7],
		[Vector3(-2.8, 0.5, -2.9), Vector3(2.5, 1.7, 2.0), 1.8],
	]
	for r in fg_rocks:
		_spawn_crag(terrain, r[0], r[1], r[2], cliff_dark)

	# Bosque de pinos oscuros a la izquierda (contraste limpio para la tipografía).
	var trunk_mat := _mat(Color(0.20, 0.14, 0.10), 0.92)
	var pine_dark := _mat(Color(0.08, 0.16, 0.12), 0.86)
	var pine_mid := _mat(Color(0.12, 0.23, 0.15), 0.85)
	var trees := [
		[Vector3(-7.6, 0.2, 5.2), 1.65],
		[Vector3(-6.2, 0.1, 2.6), 1.45],
		[Vector3(-8.2, 0.3, 0.6), 1.85],
		[Vector3(-5.0, 0.2, -1.6), 1.40],
		[Vector3(-6.8, 0.3, -4.4), 1.90],
		[Vector3(-3.8, 0.2, -5.8), 1.35],
		[Vector3(7.4, 0.3, 2.6), 1.45],
		[Vector3(8.4, 0.5, -2.5), 1.70],
		[Vector3(6.0, 0.8, -5.8), 1.50],
	]
	for idx in trees.size():
		_spawn_pine(terrain, trees[idx][0], trees[idx][1], trunk_mat, pine_dark if idx % 2 == 0 else pine_mid)

	# Faroles artesanales apoyados afuera del borde de la calzada (nunca en el medio del camino).
	_spawn_lantern_post(terrain, Vector3(-2.15, 0.16, 5.45), 0.35)
	_spawn_lantern_post(terrain, Vector3(1.95, 0.56, 0.85), -2.5)


func _build_bastion_towers() -> void:
	var towers := Node3D.new()
	towers.name = "HeroTowers"
	add_child(towers)

	# 1. Torre Cañón (Bastión 1, frente-derecha)
	var cannon := TOWER_CANNON_SCENE.instantiate() as Node3D
	cannon.position = Vector3(2.55, 1.38, 3.35)
	cannon.scale = Vector3.ONE * 1.48
	cannon.rotation.y = -0.78
	towers.add_child(cannon)
	_cannon_head = cannon.find_child("Head", true, false) as Node3D
	_spawn_brazier(towers, Vector3(1.48, 1.38, 4.02), Color(1.0, 0.52, 0.18), 1.3)

	# 2. Torre Arquera (Bastión 2, izquierda del bastión con silueta limpia contra el cielo)
	var arrow := TOWER_ARROW_SCENE.instantiate() as Node3D
	arrow.position = Vector3(-0.75, 2.31, 0.35)
	arrow.scale = Vector3.ONE * 1.40
	arrow.rotation.y = -0.48
	towers.add_child(arrow)
	_arrow_head = arrow.find_child("Head", true, false) as Node3D
	_spawn_banner(towers, Vector3(-1.76, 2.31, 1.05), Color(0.68, 0.16, 0.18))
	_spawn_brazier(towers, Vector3(0.18, 2.31, 1.15), Color(1.0, 0.58, 0.22), 1.2)

	# 3. Torre de Hielo (Bastión 3, derecha separada — brillo cyan cristalino sin quemar)
	var frost := TOWER_FROST_SCENE.instantiate() as Node3D
	frost.position = Vector3(6.35, 2.64, 0.55)
	frost.scale = Vector3.ONE * 1.54
	frost.rotation.y = -0.62
	towers.add_child(frost)
	var frost_light := OmniLight3D.new()
	frost_light.light_color = Color(0.28, 0.84, 1.0)
	frost_light.light_energy = 1.95
	frost_light.omni_range = 6.8
	frost_light.position = Vector3(5.65, 4.10, 1.35)
	towers.add_child(frost_light)

	# 4. Obelisco Solar (Bastión 4, cumbre central-derecha limpia)
	var support := TOWER_SUPPORT_SCENE.instantiate() as Node3D
	support.position = Vector3(2.45, 3.91, -4.15)
	support.scale = Vector3.ONE * 1.52
	towers.add_child(support)
	_crystal = support.find_child("Crystal", true, false) as Node3D
	var sun_light := OmniLight3D.new()
	sun_light.light_color = Color(1.0, 0.78, 0.34)
	sun_light.light_energy = 2.15
	sun_light.omni_range = 7.8
	sun_light.position = Vector3(2.45, 6.35, -3.55)
	towers.add_child(sun_light)
	_spawn_banner(towers, Vector3(1.18, 3.91, -3.15), Color(0.84, 0.62, 0.22))
	_spawn_banner(towers, Vector3(3.72, 3.91, -3.15), Color(0.84, 0.62, 0.22))


func _build_distant_world() -> void:
	var bg := Node3D.new()
	bg.name = "DistantWorld"
	add_child(bg)

	# Ciudadela recortada en la cresta lejana derecha (entre el Obelisco y la Torre de Hielo).
	var citadel := CITADEL_SCENE.instantiate() as Node3D
	citadel.position = Vector3(8.6, 4.8, -12.8)
	citadel.scale = Vector3.ONE * 1.65
	citadel.rotation.y = -0.58
	bg.add_child(citadel)
	_spawn_crag(bg, Vector3(8.6, 1.8, -12.8), Vector3(5.8, 6.2, 5.0), 0.2, _mat(Color(0.18, 0.20, 0.26), 0.94))

	# Enemigos lejanos marchando por el paso inferior.
	var scouts := [
		[ENEMY_GRUNT_SCENE, Vector3(-1.3, 0.76, -6.5), 1.0],
		[ENEMY_GRUNT_SCENE, Vector3(-0.5, 0.80, -5.9), 1.0],
		[ENEMY_TANK_SCENE, Vector3(-2.0, 0.68, -7.8), 1.15],
		[ENEMY_BOSS_SCENE, Vector3(-2.9, 0.62, -9.5), 1.75],
	]
	for sc in scouts:
		var e := (sc[0] as PackedScene).instantiate() as Node3D
		e.position = sc[1]
		e.scale = Vector3.ONE * float(sc[2])
		e.rotation.y = 0.28
		bg.add_child(e)

	# Cordilleras alpinas afiladas en capas con profundidad atmosférica.
	var mtn_near := _mat(Color(0.14, 0.17, 0.24), 0.96)
	var mtn_far := _mat(Color(0.20, 0.21, 0.29), 0.98)
	var peaks := [
		[Vector3(-21.0, -1.0, -25.0), Vector3(13.0, 14.5, 11.0), mtn_near],
		[Vector3(-8.5, -1.0, -28.0), Vector3(13.5, 16.0, 11.5), mtn_near],
		[Vector3(7.5, -1.0, -30.0), Vector3(12.5, 13.0, 10.5), mtn_near],
		[Vector3(22.0, -1.0, -27.0), Vector3(16.0, 17.5, 12.0), mtn_near],
		[Vector3(-26.0, -2.0, -48.0), Vector3(24.0, 24.0, 18.0), mtn_far],
		[Vector3(-1.0, -2.0, -52.0), Vector3(26.0, 27.0, 18.0), mtn_far],
		[Vector3(28.0, -2.0, -48.0), Vector3(28.0, 26.0, 18.0), mtn_far],
	]
	for pk in peaks:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 5
		cone.mesh = cm
		cone.material_override = pk[2]
		cone.position = pk[0] + Vector3(0.0, (pk[1] as Vector3).y * 0.45, 0.0)
		cone.scale = pk[1]
		cone.rotation.y = (pk[0] as Vector3).x * 0.17
		bg.add_child(cone)


func _build_particles() -> void:
	# Partículas redondas suaves y diminutas (esferas tiny + billboard_keep_scale evita cuadrados gigantes).
	var ember_dot := _make_soft_dot_texture(Color(1.0, 0.80, 0.42))
	var frost_dot := _make_soft_dot_texture(Color(0.45, 0.90, 1.0))

	var embers := GPUParticles3D.new()
	embers.name = "AtmosphericEmbers"
	embers.amount = 55
	embers.lifetime = 6.5
	embers.preprocess = 4.0
	embers.position = Vector3(1.8, 2.2, 1.2)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(6.5, 2.4, 5.5)
	pmat.direction = Vector3(-0.25, 1.0, 0.1)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 0.18
	pmat.initial_velocity_max = 0.45
	pmat.gravity = Vector3(0.0, 0.03, 0.0)
	pmat.scale_min = 0.65
	pmat.scale_max = 1.35
	embers.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.billboard_keep_scale = true
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_texture = ember_dot
	qmat.emission_enabled = true
	qmat.emission = Color(1.0, 0.72, 0.30)
	qmat.emission_energy_multiplier = 1.8
	quad.material = qmat
	embers.draw_pass_1 = quad
	add_child(embers)
	Settings.register_particles(embers, 55)

	var frost_p := GPUParticles3D.new()
	frost_p.name = "FrostMotes"
	frost_p.amount = 30
	frost_p.lifetime = 3.2
	frost_p.preprocess = 2.0
	frost_p.position = Vector3(6.35, 3.35, 0.55)

	var fmat := ParticleProcessMaterial.new()
	fmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fmat.emission_sphere_radius = 1.15
	fmat.direction = Vector3(0.0, 1.0, 0.0)
	fmat.spread = 24.0
	fmat.initial_velocity_min = 0.22
	fmat.initial_velocity_max = 0.52
	fmat.gravity = Vector3(0.0, 0.04, 0.0)
	fmat.scale_min = 0.7
	fmat.scale_max = 1.3
	frost_p.process_material = fmat

	var fquad := QuadMesh.new()
	fquad.size = Vector2(0.065, 0.065)
	var fqmat := StandardMaterial3D.new()
	fqmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fqmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fqmat.billboard_keep_scale = true
	fqmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fqmat.albedo_texture = frost_dot
	fqmat.emission_enabled = true
	fqmat.emission = Color(0.36, 0.85, 1.0)
	fqmat.emission_energy_multiplier = 2.1
	fquad.material = fqmat
	frost_p.draw_pass_1 = fquad
	add_child(frost_p)
	Settings.register_particles(frost_p, 30)


func _make_soft_dot_texture(col: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 1.0),
		Color(col.r, col.g, col.b, 0.45),
		Color(col.r, col.g, col.b, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


## Construye un bastión esculpido: núcleo rocoso + bloques angulares facetados +
## contrafuertes de piedra tallada + almenas + borde de musgo.
func _build_sculpted_bastion(
	parent: Node3D,
	base_pos: Vector3,
	radius: float,
	height: float,
	seed_val: int,
	cliff_mat: StandardMaterial3D,
	cliff_dark: StandardMaterial3D,
	stone_mat: StandardMaterial3D,
	trim_mat: StandardMaterial3D,
	cap_mat: StandardMaterial3D
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Núcleo de mampostería octogonal superior.
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.96
	cm.bottom_radius = radius * 1.15
	cm.height = height
	cm.radial_segments = 8
	core.mesh = cm
	core.material_override = stone_mat
	core.position = base_pos + Vector3(0.0, height * 0.5, 0.0)
	parent.add_child(core)

	# Anillo inferior de acantilados facetados irregulares (oculta la geometría cilíndrica).
	for i in 7:
		var ang := i * TAU / 7.0 + rng.randf_range(-0.18, 0.18)
		var dist := radius * rng.randf_range(0.75, 1.08)
		var h := height * rng.randf_range(0.62, 0.94)
		var slab := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = rng.randf_range(0.45, 0.78)
		sm.bottom_radius = sm.top_radius * rng.randf_range(1.25, 1.65)
		sm.height = h
		sm.radial_segments = 5
		slab.mesh = sm
		slab.material_override = cliff_mat if (i % 2 == 0) else cliff_dark
		slab.position = base_pos + Vector3(cos(ang) * dist, h * 0.5, sin(ang) * dist)
		slab.rotation = Vector3(
			rng.randf_range(-0.12, 0.12),
			rng.randf_range(0.0, TAU),
			rng.randf_range(-0.12, 0.12)
		)
		parent.add_child(slab)

	# Contrafuertes de piedra en 4 caras cardinales.
	for i in 4:
		var ang := i * PI * 0.5 + 0.4
		var buttress := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, height * 0.92, 0.52)
		buttress.mesh = bm
		buttress.material_override = trim_mat
		buttress.position = base_pos + Vector3(
			cos(ang) * radius * 0.94,
			height * 0.46,
			sin(ang) * radius * 0.94
		)
		buttress.rotation.y = -ang
		parent.add_child(buttress)

	# Cornisa de piedra + plataforma superior donde se apoya la torre.
	var cornice := MeshInstance3D.new()
	var cmesh := CylinderMesh.new()
	cmesh.top_radius = radius * 1.06
	cmesh.bottom_radius = radius * 1.00
	cmesh.height = 0.22
	cmesh.radial_segments = 8
	cornice.mesh = cmesh
	cornice.material_override = trim_mat
	cornice.position = base_pos + Vector3(0.0, height - 0.04, 0.0)
	parent.add_child(cornice)

	var pad := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = radius * 0.92
	pmesh.bottom_radius = radius * 0.95
	pmesh.height = 0.12
	pmesh.radial_segments = 8
	pad.mesh = pmesh
	pad.material_override = cap_mat
	pad.position = base_pos + Vector3(0.0, height + 0.02, 0.0)
	parent.add_child(pad)

	# Almenas alrededor del borde superior.
	for i in 8:
		var ang := i * TAU / 8.0 + 0.2
		var merlon := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.34, 0.30, 0.24)
		merlon.mesh = mm
		merlon.material_override = stone_mat
		merlon.position = base_pos + Vector3(
			cos(ang) * radius * 0.95,
			height + 0.20,
			sin(ang) * radius * 0.95
		)
		merlon.rotation.y = -ang
		parent.add_child(merlon)


func _build_fortress_wall(
	parent: Node3D,
	a: Vector3,
	b: Vector3,
	stone_mat: StandardMaterial3D,
	trim_mat: StandardMaterial3D
) -> void:
	var wall := MeshInstance3D.new()
	var dist := a.distance_to(b)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.75, 2.2, dist)
	wall.mesh = bm
	wall.material_override = stone_mat
	wall.position = (a + b) * 0.5 - Vector3(0.0, 0.6, 0.0)
	parent.add_child(wall)
	wall.look_at(b - Vector3(0.0, 0.6, 0.0), Vector3.UP)

	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.95, 0.24, dist + 0.1)
	top.mesh = tm
	top.material_override = trim_mat
	top.position = Vector3(0.0, 1.15, 0.0)
	wall.add_child(top)


func _build_faceted_ground(width: float, depth: float, subdiv: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step_x := width / float(subdiv)
	var step_z := depth / float(subdiv)
	var half_w := width * 0.5
	var half_d := depth * 0.5

	for gz in subdiv:
		for gx in subdiv:
			var x0 := -half_w + gx * step_x
			var x1 := x0 + step_x
			var z0 := -half_d + gz * step_z
			var z1 := z0 + step_z
			var p00 := Vector3(x0, _terrain_height(x0, z0), z0)
			var p10 := Vector3(x1, _terrain_height(x1, z0), z0)
			var p01 := Vector3(x0, _terrain_height(x0, z1), z1)
			var p11 := Vector3(x1, _terrain_height(x1, z1), z1)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)

	st.generate_normals()
	return st.commit()


func _terrain_height(x: float, z: float) -> float:
	var ridge := clampf((x + 3.0) * 0.075 - z * 0.045, -0.4, 2.2)
	var undul := sin(x * 0.28) * cos(z * 0.24) * 0.26 + sin((x + z) * 0.45) * 0.09
	return ridge + undul - 0.35


func _spawn_crag(parent: Node3D, pos: Vector3, s: Vector3, rot_y: float, mat: StandardMaterial3D) -> void:
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.65
	sm.height = 1.25
	sm.radial_segments = 6
	sm.rings = 2
	rock.mesh = sm
	rock.material_override = mat
	rock.position = pos
	rock.scale = s
	rock.rotation.y = rot_y
	parent.add_child(rock)


func _spawn_pine(parent: Node3D, pos: Vector3, s: float, trunk_mat: StandardMaterial3D, leaf_mat: StandardMaterial3D) -> void:
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3.ONE * s
	parent.add_child(root)

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.12
	tm.bottom_radius = 0.20
	tm.height = 1.1
	tm.radial_segments = 6
	trunk.mesh = tm
	trunk.material_override = trunk_mat
	trunk.position.y = 0.55
	root.add_child(trunk)

	for i in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.92 - i * 0.22
		cm.height = 1.35 - i * 0.16
		cm.radial_segments = 7
		cone.mesh = cm
		cone.material_override = leaf_mat
		cone.position.y = 1.25 + i * 0.68
		root.add_child(cone)


func _spawn_brazier(parent: Node3D, pos: Vector3, col: Color, energy: float) -> void:
	var stand := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.22
	sm.bottom_radius = 0.14
	sm.height = 0.50
	sm.radial_segments = 6
	stand.mesh = sm
	stand.material_override = _mat(Color(0.18, 0.18, 0.20), 0.7)
	stand.position = pos + Vector3(0.0, 0.25, 0.0)
	parent.add_child(stand)

	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.14
	fm.height = 0.30
	fm.radial_segments = 6
	fm.rings = 3
	flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = col
	fmat.emission_enabled = true
	fmat.emission = col
	fmat.emission_energy_multiplier = 2.4
	flame.material_override = fmat
	flame.position = pos + Vector3(0.0, 0.56, 0.0)
	parent.add_child(flame)

	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = 4.8
	light.position = pos + Vector3(0.0, 0.85, 0.0)
	parent.add_child(light)
	_torch_lights.append(light)
	_torch_base_energies.append(energy)


func _spawn_lantern_post(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var wood_mat := _mat(Color(0.22, 0.16, 0.12), 0.86)
	var iron_mat := _mat(Color(0.15, 0.16, 0.19), 0.55)

	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.045
	pm.bottom_radius = 0.068
	pm.height = 1.72
	pm.radial_segments = 6
	post.mesh = pm
	post.material_override = wood_mat
	post.position = Vector3(0.0, 0.86, 0.0)
	root.add_child(post)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.46, 0.06, 0.06)
	arm.mesh = am
	arm.material_override = iron_mat
	arm.position = Vector3(0.20, 1.66, 0.0)
	root.add_child(arm)

	var cap := MeshInstance3D.new()
	var capm := CylinderMesh.new()
	capm.top_radius = 0.02
	capm.bottom_radius = 0.14
	capm.height = 0.11
	capm.radial_segments = 4
	cap.mesh = capm
	cap.material_override = iron_mat
	cap.position = Vector3(0.38, 1.56, 0.0)
	root.add_child(cap)

	var bulb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.15, 0.21, 0.15)
	bulb.mesh = bm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1.0, 0.82, 0.48)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.68, 0.28)
	lmat.emission_energy_multiplier = 2.0
	bulb.material_override = lmat
	bulb.position = Vector3(0.38, 1.41, 0.0)
	root.add_child(bulb)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.70, 0.34)
	light.light_energy = 1.15
	light.omni_range = 4.6
	light.position = Vector3(0.38, 1.38, 0.0)
	root.add_child(light)
	_torch_lights.append(light)
	_torch_base_energies.append(1.15)


func _spawn_banner(parent: Node3D, pos: Vector3, col: Color) -> void:
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.032
	pm.bottom_radius = 0.042
	pm.height = 1.68
	pm.radial_segments = 6
	pole.mesh = pm
	pole.material_override = _mat(Color(0.30, 0.24, 0.18), 0.8)
	pole.position = pos + Vector3(0.0, 0.84, 0.0)
	parent.add_child(pole)

	var cloth := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.40, 0.90, 0.04)
	cloth.mesh = cm
	cloth.material_override = _mat(col, 0.85)
	cloth.position = pos + Vector3(0.22, 1.20, 0.0)
	parent.add_child(cloth)
	_banners.append(cloth)


func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m
