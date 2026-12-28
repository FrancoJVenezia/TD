class_name Projectile extends Node3D

const CombatVfx := preload("res://scripts/core/combat_vfx.gd")
const HIT_DISTANCE := 0.45

var target: Enemy
var speed: float
var damage_info: DamageInfo


func _ready() -> void:
	_enhance_visibility()


func setup(p_target: Enemy, p_speed: float, p_info: DamageInfo) -> void:
	target = p_target
	speed = p_speed
	damage_info = p_info


func _enhance_visibility() -> void:
	# Escala ligeramente el modelo y agrega una estela luminosa de alto contraste
	# para que las flechas se distingan con claridad sobre pasto y cañón.
	scale = Vector3.ONE * 1.45
	var streak := MeshInstance3D.new()
	streak.name = "TrailGlow"
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, 0.95)
	streak.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.62, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.35)
	mat.emission_energy_multiplier = 2.0
	streak.material_override = mat
	streak.position = Vector3(0.0, 0.0, 0.42)
	add_child(streak)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		# Si el objetivo murió, la explosión igual ocurre en el último punto.
		if damage_info != null and damage_info.splash_radius > 0.0:
			_explode(global_position)
		queue_free()
		return
	var aim_pos := target.global_position + Vector3(0.0, 0.55, 0.0)
	var to_target := aim_pos - global_position
	if to_target.length() <= HIT_DISTANCE:
		_hit()
		return
	var dir := to_target.normalized()
	if absf(dir.dot(Vector3.UP)) < 0.99:
		look_at(aim_pos, Vector3.UP)
	global_position += dir * speed * delta


func _hit() -> void:
	if damage_info != null and damage_info.splash_radius > 0.0:
		_explode(global_position)
	elif is_instance_valid(target):
		target.apply_damage(damage_info)
		var vfx_parent := get_parent() as Node3D
		CombatVfx.spawn_impact_burst(
			vfx_parent, global_position, Color(1.0, 0.82, 0.45), 5, 1.2, 0.07, 0.24, false
		)
	queue_free()


## Daña a todos los enemigos vivos en el radio del impacto y dibuja la explosión.
func _explode(impact: Vector3) -> void:
	for enemy in Enemy.get_alive_in_radius(get_tree(), impact, damage_info.splash_radius):
		enemy.apply_damage(damage_info)
	var parent := get_parent() as Node3D
	if parent == null:
		return
	var color: Color = CombatVfx.COLOR_FROST if damage_info.has_effect_on(StatId.MOVE_SPEED) \
		else CombatVfx.COLOR_EXPLOSION
	CombatVfx.spawn_pulse(parent, impact, damage_info.splash_radius, color)
	CombatVfx.spawn_impact_burst(
		parent, impact + Vector3.UP * 0.2, CombatVfx.COLOR_EXPLOSION, 12, 1.8, 0.1, 0.34
	)
