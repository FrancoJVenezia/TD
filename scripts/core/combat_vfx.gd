extends RefCounted

## VFX ligeros de combate: anillos expansivos, chispas de impacto y números
## flotantes de daño con código visual por efectividad elemental.

enum Effectiveness { NORMAL, STRONG, RESIST, FROST, GRAVITY }

const DEFAULT_DURATION := 0.35
const COLOR_EXPLOSION := Color(1.0, 0.42, 0.12)
const COLOR_FROST := Color(0.35, 0.85, 1.0)
const COLOR_ACID := Color(0.55, 0.95, 0.35)
const COLOR_ELECTRIC := Color(0.55, 0.85, 1.0)
const COLOR_GRAVITY := Color(0.72, 0.45, 1.0)
const COLOR_ARCANE := Color(0.45, 1.0, 0.85)
const COLOR_GOLD := Color(1.0, 0.8, 0.3)
const COLOR_DMG_NORMAL := Color(1.0, 1.0, 1.0)
const COLOR_DMG_STRONG := Color(1.0, 0.82, 0.28)
const COLOR_DMG_RESIST := Color(0.78, 0.82, 0.9)
const COLOR_DMG_FROST := Color(0.55, 0.92, 1.0)
const COLOR_DMG_GRAVITY := Color(0.78, 0.55, 1.0)


## Crea un anillo horizontal translúcido en `center` que escala a `radius`.
static func spawn_pulse(
	parent: Node3D,
	center: Vector3,
	radius: float,
	color: Color,
	duration: float = DEFAULT_DURATION
) -> void:
	if parent == null or not parent.is_inside_tree():
		return

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8
	ring.mesh = torus

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	ring.material_override = material

	parent.add_child(ring)
	ring.global_position = center
	ring.scale = Vector3.ONE * 0.2

	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * maxf(radius, 0.1), duration) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "albedo_color:a", 0.0, duration)
	tween.tween_property(material, "emission_energy_multiplier", 0.0, duration)
	tween.chain().tween_callback(ring.queue_free)


## Anillo emisivo para el implosionar del Vórtice (contrasta con la escarcha expansiva).
static func _vortex_ring(inner_radius: float, outer_radius: float, mat: Material) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = inner_radius
	torus.outer_radius = outer_radius
	torus.rings = 32
	torus.ring_segments = 8
	ring.mesh = torus
	ring.material_override = mat
	return ring


## Material emisivo aditivo violeta para los anillos del Vórtice.
static func _vortex_ring_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Implosión gravitatoria del Vórtice: anillos violetas que nacen en `radius`
## y se contraen hacia el centro mientras giran y se desvanecen.
static func spawn_vortex_implosion(
	parent: Node,
	center: Vector3,
	radius: float,
	color: Color = COLOR_GRAVITY,
	duration: float = 0.42
) -> void:
	if parent == null or not parent.is_inside_tree():
		return

	var root := Node3D.new()
	_attach_at(parent, root, center)

	var outer_mat := _vortex_ring_material(color, 2.4)
	var inner_mat := _vortex_ring_material(color.lightened(0.15), 2.8)
	var outer := _vortex_ring(0.82, 1.0, outer_mat)
	root.add_child(outer)
	# Segundo anillo interior inclinado para dar sensación de remolino.
	var inner := _vortex_ring(0.52, 0.70, inner_mat)
	inner.rotation = Vector3(0.85, 0.0, 0.65)
	root.add_child(inner)

	root.scale = Vector3.ONE * maxf(radius, 0.05)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "scale", Vector3.ONE * 0.15, duration) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(root, "rotation:y", TAU * 1.6, duration) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(outer_mat, "albedo_color:a", 0.0, duration)
	tw.tween_property(outer_mat, "emission_energy_multiplier", 0.0, duration)
	tw.tween_property(inner_mat, "albedo_color:a", 0.0, duration)
	tw.tween_property(inner_mat, "emission_energy_multiplier", 0.0, duration)
	tw.chain().tween_callback(root.queue_free)


## Spawnea un número flotante 3D sobre el punto de impacto con color y tamaño según efectividad.
static func spawn_damage_number(
	tree: SceneTree,
	world_pos: Vector3,
	amount: float,
	effectiveness: int = Effectiveness.NORMAL
) -> void:
	if tree == null or tree.current_scene == null:
		return
	var host := tree.current_scene as Node
	if host == null:
		return

	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.shaded = false
	lbl.render_priority = 12
	lbl.pixel_size = 0.0145
	lbl.outline_size = 14
	lbl.outline_modulate = Color(0.02, 0.02, 0.03, 1.0)

	match effectiveness:
		Effectiveness.STRONG:
			lbl.text = "%d!" % int(round(amount))
			lbl.modulate = COLOR_DMG_STRONG
			lbl.font_size = 58
		Effectiveness.RESIST:
			lbl.text = str(int(round(amount)))
			lbl.modulate = COLOR_DMG_RESIST
			lbl.font_size = 38
		Effectiveness.FROST:
			lbl.text = "LENTO"
			lbl.modulate = COLOR_DMG_FROST
			lbl.font_size = 36
		Effectiveness.GRAVITY:
			lbl.text = "GRAV"
			lbl.modulate = COLOR_DMG_GRAVITY
			lbl.font_size = 36
		_:
			lbl.text = str(int(round(amount)))
			lbl.modulate = COLOR_DMG_NORMAL
			lbl.font_size = 48

	host.add_child(lbl)
	var jitter := Vector3(randf_range(-0.35, 0.35), 0.15, randf_range(-0.25, 0.25))
	lbl.global_position = world_pos + Vector3(0.0, 1.35, 0.0) + jitter
	lbl.scale = Vector3.ONE * 0.7

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector3.ONE * (1.15 if effectiveness == Effectiveness.STRONG else 1.0), 0.14) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.15, 0.62) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.32).set_delay(0.32)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.32).set_delay(0.32)
	tw.chain().tween_callback(lbl.queue_free)


## Cantidad de partículas escalada según la calidad configurada en Settings.
static func _scaled_particle_count(base_count: int) -> int:
	if not Settings.particles_enabled():
		return 0
	return maxi(0, int(round(float(base_count) * Settings.get_particle_multiplier())))


## Agrega un nodo 3D recién creado bajo `parent` y lo ubica en `pos` (global).
static func _attach_at(parent: Node, node: Node3D, pos: Vector3) -> void:
	parent.add_child(node)
	node.global_position = pos


## Destello breve de boca de cañón: esfera emisiva expansiva + luz temporal.
static func spawn_muzzle_flash(
	parent: Node,
	pos: Vector3,
	color: Color,
	radius: float = 0.28,
	light_energy: float = 2.8,
	duration: float = 0.14
) -> void:
	if parent == null or not parent.is_inside_tree():
		return

	var flash := MeshInstance3D.new()
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	flash.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	flash.material_override = mat
	_attach_at(parent, flash, pos)
	flash.scale = Vector3.ONE * maxf(radius * 0.45, 0.01)

	var flash_tween := flash.create_tween()
	flash_tween.set_parallel(true)
	flash_tween.tween_property(flash, "scale", Vector3.ONE * maxf(radius * 1.5, 0.01), duration) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	flash_tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	flash_tween.tween_property(mat, "emission_energy_multiplier", 0.0, duration)
	flash_tween.chain().tween_callback(flash.queue_free)

	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 4.5
	light.light_energy = light_energy
	_attach_at(parent, light, pos)
	var light_tween := light.create_tween()
	light_tween.tween_property(light, "light_energy", 0.0, duration) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	light_tween.tween_callback(light.queue_free)


## Explosión de chispas con luz opcional. Respeta la calidad de partículas.
static func spawn_impact_burst(
	parent: Node,
	pos: Vector3,
	color: Color,
	count: int = 12,
	spread: float = 1.6,
	size: float = 0.11,
	duration: float = 0.34,
	with_light: bool = true
) -> void:
	if parent == null or not parent.is_inside_tree():
		return

	if with_light:
		var light := OmniLight3D.new()
		light.light_color = color
		light.omni_range = 4.0
		light.light_energy = 2.6
		_attach_at(parent, light, pos)
		var light_tween := light.create_tween()
		light_tween.tween_property(light, "light_energy", 0.0, duration * 0.65) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		light_tween.tween_callback(light.queue_free)

	var scaled := _scaled_particle_count(count)
	if scaled <= 0:
		return

	var particles := CPUParticles3D.new()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.lifetime = duration
	particles.amount = scaled
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = spread * 1.4
	particles.initial_velocity_max = spread * 2.8
	particles.gravity = Vector3(0.0, -6.0, 0.0)

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3.ONE * maxf(size, 0.01)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = color
	spark_mat.emission_enabled = true
	spark_mat.emission = color
	spark_mat.emission_energy_multiplier = 2.6
	spark_mesh.material = spark_mat
	particles.mesh = spark_mesh

	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	fade.add_point(Vector2(0.7, 0.8))
	fade.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = fade

	_attach_at(parent, particles, pos)
	particles.emitting = true
	# Auto-liberación segura: si el nodo ya se liberó, la conexión se descarta sola.
	particles.get_tree().create_timer(duration + 0.15, false).timeout.connect(
		particles.queue_free, CONNECT_ONE_SHOT
	)


## Agrega un segmento cilíndrico del rayo (núcleo + halo) escalado en su eje local.
static func _add_lightning_segment(
	arc_root: Node3D,
	p0: Vector3,
	p1: Vector3,
	core_mat: Material,
	halo_mat: Material,
	ref: Vector3,
	core_radius: float,
	halo_radius: float
) -> void:
	var seg := p1 - p0
	var seg_len := seg.length()
	if seg_len < 0.001:
		return
	var up_axis := seg / seg_len
	var x_axis := ref.cross(up_axis).normalized()
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	var z_axis := x_axis.cross(up_axis).normalized()
	var seg_basis := Basis(x_axis, up_axis, z_axis)
	var mid := (p0 + p1) * 0.5
	# scaled_local escala a lo largo del eje Y local del segmento.
	var seg_xform := Transform3D(seg_basis.scaled_local(Vector3(1.0, seg_len, 1.0)), mid)

	var core := MeshInstance3D.new()
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mesh := CylinderMesh.new()
	core_mesh.height = 1.0
	core_mesh.top_radius = core_radius
	core_mesh.bottom_radius = core_radius
	core_mesh.radial_segments = 8
	core_mesh.rings = 1
	core.mesh = core_mesh
	core.material_override = core_mat
	arc_root.add_child(core)
	core.global_transform = seg_xform

	var halo := MeshInstance3D.new()
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_mesh := CylinderMesh.new()
	halo_mesh.height = 1.0
	halo_mesh.top_radius = halo_radius
	halo_mesh.bottom_radius = halo_radius
	halo_mesh.radial_segments = 8
	halo_mesh.rings = 1
	halo.mesh = halo_mesh
	halo.material_override = halo_mat
	arc_root.add_child(halo)
	halo.global_transform = seg_xform


## Arco eléctrico 3D visible: segmentos cilíndricos con núcleo blanco y halo,
## zigzag real, flash de luz y chispas en el punto de impacto.
static func spawn_lightning_arc(
	parent: Node,
	from_pos: Vector3,
	to_pos: Vector3,
	color: Color = Color(0.45, 0.92, 1.0),
	duration: float = 0.28
) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var direction := to_pos - from_pos
	if direction.length_squared() < 0.0001:
		return

	var axis := direction.normalized()
	var ref := Vector3.FORWARD if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var perp := axis.cross(ref).normalized()
	var perp2 := axis.cross(perp).normalized()

	var segments := 7
	var points: Array[Vector3] = []
	for i in segments + 1:
		var t := float(i) / float(segments)
		var point := from_pos.lerp(to_pos, t)
		var jitter := sin(t * PI) * 0.24
		point += perp * randf_range(-jitter, jitter) + perp2 * randf_range(-jitter, jitter)
		points.append(point)

	var arc_root := Node3D.new()
	_attach_at(parent, arc_root, from_pos)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = color.lightened(0.35)
	core_mat.emission_energy_multiplier = 7.0

	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_mat.albedo_color = Color(color.r, color.g, color.b, 0.50)
	halo_mat.emission_enabled = true
	halo_mat.emission = color
	halo_mat.emission_energy_multiplier = 2.4

	for i in segments:
		_add_lightning_segment(
			arc_root, points[i], points[i + 1], core_mat, halo_mat, ref, 0.055, 0.14
		)

	# Dos ramas secundarias cortas para que parezca electricidad real.
	for branch_index in 2:
		var origin := points[2 + branch_index * 3]
		var branch_dir := (
			perp * randf_range(-1.0, 1.0)
			+ perp2 * randf_range(-1.0, 1.0)
			+ axis * randf_range(-0.4, 0.4)
		).normalized()
		var tip := origin + branch_dir * randf_range(0.45, 0.85)
		var mid := origin.lerp(tip, 0.5) + perp * randf_range(-0.18, 0.18)
		_add_lightning_segment(
			arc_root, origin, mid, core_mat, halo_mat, ref, 0.04, 0.10
		)
		_add_lightning_segment(
			arc_root, mid, tip, core_mat, halo_mat, ref, 0.04, 0.10
		)

	# Flash celeste en el impacto + chispas eléctricas.
	var flash_light := OmniLight3D.new()
	flash_light.light_color = color.lightened(0.2)
	flash_light.omni_range = 5.5
	flash_light.light_energy = 3.2
	_attach_at(parent, flash_light, to_pos)
	var flash_tween := flash_light.create_tween()
	flash_tween.tween_property(flash_light, "light_energy", 0.0, duration * 0.8) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	flash_tween.tween_callback(flash_light.queue_free)

	# Destello emisivo breve en el punto de impacto.
	var impact_flash := MeshInstance3D.new()
	impact_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var impact_sphere := SphereMesh.new()
	impact_sphere.radius = 1.0
	impact_sphere.height = 2.0
	impact_sphere.radial_segments = 12
	impact_sphere.rings = 6
	impact_flash.mesh = impact_sphere
	var impact_mat := StandardMaterial3D.new()
	impact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	impact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	impact_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	impact_mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	impact_mat.emission_enabled = true
	impact_mat.emission = color.lightened(0.4)
	impact_mat.emission_energy_multiplier = 5.0
	impact_flash.material_override = impact_mat
	_attach_at(parent, impact_flash, to_pos)
	impact_flash.scale = Vector3.ONE * 0.14
	var impact_tween := impact_flash.create_tween()
	impact_tween.set_parallel(true)
	impact_tween.tween_property(impact_flash, "scale", Vector3.ONE * 0.34, duration * 0.7) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	impact_tween.tween_property(impact_mat, "albedo_color:a", 0.0, duration * 0.7)
	impact_tween.tween_property(impact_mat, "emission_energy_multiplier", 0.0, duration * 0.7)
	impact_tween.chain().tween_callback(impact_flash.queue_free)

	spawn_impact_burst(parent, to_pos, color, 9, 1.5, 0.08, duration, false)

	# Flicker de escala + desvanecido del arco antes de liberarlo.
	var tween := arc_root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(core_mat, "albedo_color:a", 0.0, duration)
	tween.tween_property(core_mat, "emission_energy_multiplier", 0.0, duration)
	tween.tween_property(halo_mat, "albedo_color:a", 0.0, duration)
	tween.tween_property(halo_mat, "emission_energy_multiplier", 0.0, duration)
	tween.chain().tween_callback(arc_root.queue_free)

	var flicker := arc_root.create_tween()
	flicker.tween_property(arc_root, "scale", Vector3.ONE * randf_range(1.04, 1.12), duration * 0.22)
	flicker.tween_property(arc_root, "scale", Vector3.ONE * randf_range(0.92, 0.98), duration * 0.22)
	flicker.tween_property(arc_root, "scale", Vector3.ONE, duration * 0.22)
	flicker.tween_property(arc_root, "scale", Vector3.ONE * randf_range(1.03, 1.08), duration * 0.2)
	flicker.tween_property(arc_root, "scale", Vector3.ONE, duration * 0.14)


## Lanza una copia del modelo por una parábola hasta `to_pos` con luz propia.
## Llama `on_impact` al aterrizar y luego se libera.
static func spawn_lobbed_projectile(
	parent: Node,
	model_scene: PackedScene,
	from_pos: Vector3,
	to_pos: Vector3,
	arc_height: float,
	duration: float,
	glow_color: Color,
	on_impact: Callable = Callable()
) -> void:
	if parent == null or not parent.is_inside_tree() or model_scene == null:
		if on_impact.is_valid():
			on_impact.call()
		return

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = from_pos
	var model := model_scene.instantiate() as Node3D
	if model != null:
		root.add_child(model)

	var light := OmniLight3D.new()
	light.light_color = glow_color
	light.omni_range = 2.4
	light.light_energy = 1.4
	root.add_child(light)

	var tween := root.create_tween()
	tween.tween_method(
		_lob_step.bind(root, from_pos, to_pos, arc_height), 0.0, 1.0, maxf(duration, 0.01)
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(_finish_lobbed.bind(root, on_impact))


static func _lob_step(
	t: float,
	root: Node3D,
	from_pos: Vector3,
	to_pos: Vector3,
	arc_height: float
) -> void:
	if not is_instance_valid(root):
		return
	var pos := from_pos.lerp(to_pos, t)
	pos.y += sin(t * PI) * arc_height
	root.global_position = pos
	root.rotation = Vector3(t * TAU * 0.75, t * TAU * 0.35, 0.0)


static func _finish_lobbed(root: Node3D, on_impact: Callable) -> void:
	if on_impact.is_valid():
		on_impact.call()
	if is_instance_valid(root):
		root.queue_free()
