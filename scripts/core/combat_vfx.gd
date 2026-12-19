extends RefCounted

## VFX ligeros de combate: anillos expansivos que crecen al radio real y se
## desvanecen solos. Sin assets: mesh + material generados en runtime.
## Se usa con preload: es una utilidad interna, no una clase global.

const DEFAULT_DURATION := 0.35
const COLOR_EXPLOSION := Color(1.0, 0.42, 0.12)
const COLOR_FROST := Color(0.35, 0.85, 1.0)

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
