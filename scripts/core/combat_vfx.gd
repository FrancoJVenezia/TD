extends RefCounted

## VFX ligeros de combate: anillos expansivos, chispas de impacto y números
## flotantes de daño con código visual por efectividad elemental.

enum Effectiveness { NORMAL, STRONG, RESIST, FROST }

const DEFAULT_DURATION := 0.35
const COLOR_EXPLOSION := Color(1.0, 0.42, 0.12)
const COLOR_FROST := Color(0.35, 0.85, 1.0)
const COLOR_ACID := Color(0.55, 0.95, 0.35)
const COLOR_ELECTRIC := Color(0.55, 0.85, 1.0)
const COLOR_GRAVITY := Color(0.72, 0.45, 1.0)
const COLOR_ARCANE := Color(0.45, 1.0, 0.85)
const COLOR_GOLD := Color(1.0, 0.8, 0.3)
const COLOR_DMG_NORMAL := Color(0.97, 0.96, 0.92)
const COLOR_DMG_STRONG := Color(1.0, 0.72, 0.22)
const COLOR_DMG_RESIST := Color(0.62, 0.66, 0.74)
const COLOR_DMG_FROST := Color(0.42, 0.88, 1.0)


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
	lbl.pixel_size = 0.0085
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.06, 0.06, 0.08, 0.92)

	match effectiveness:
		Effectiveness.STRONG:
			lbl.text = "%d!" % int(round(amount))
			lbl.modulate = COLOR_DMG_STRONG
			lbl.font_size = 46
		Effectiveness.RESIST:
			lbl.text = str(int(round(amount)))
			lbl.modulate = COLOR_DMG_RESIST
			lbl.font_size = 28
		Effectiveness.FROST:
			lbl.text = "LENTO"
			lbl.modulate = COLOR_DMG_FROST
			lbl.font_size = 26
		_:
			lbl.text = str(int(round(amount)))
			lbl.modulate = COLOR_DMG_NORMAL
			lbl.font_size = 36

	host.add_child(lbl)
	var jitter := Vector3(randf_range(-0.35, 0.35), 0.15, randf_range(-0.25, 0.25))
	lbl.global_position = world_pos + Vector3(0.0, 1.35, 0.0) + jitter
	lbl.scale = Vector3.ONE * 0.6

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector3.ONE * (1.15 if effectiveness == Effectiveness.STRONG else 1.0), 0.14) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.15, 0.62) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.32).set_delay(0.32)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.32).set_delay(0.32)
	tw.chain().tween_callback(lbl.queue_free)


## Rayo 3D estilizado entre dos puntos: varias líneas quebradas con emisión
## que se desvanecen rápido. Pensado para la cadena eléctrica de la Torre Tesla.
static func spawn_lightning_arc(
	parent: Node3D, from: Vector3, to: Vector3, color: Color, duration: float = 0.18
) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var direction := to - from
	if direction.length_squared() < 0.0001:
		return
	var axis := direction.normalized()
	var reference := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var perp := axis.cross(reference).normalized()
	var perp2 := axis.cross(perp).normalized()

	var mesh := ImmediateMesh.new()
	for strand in 3:
		mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var strand_offset := perp * (float(strand) - 1.0) * 0.05
		for i in 9:
			var t := float(i) / 8.0
			var point := from.lerp(to, t) + strand_offset
			var jitter := sin(t * PI) * 0.13
			point += perp * randf_range(-jitter, jitter) + perp2 * randf_range(-jitter, jitter)
			mesh.surface_add_vertex(point)
		mesh.surface_end()

	var arc := MeshInstance3D.new()
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	arc.material_override = mat
	parent.add_child(arc)

	var tween := arc.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, duration)
	tween.chain().tween_callback(arc.queue_free)
