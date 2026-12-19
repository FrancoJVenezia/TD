class_name Projectile extends Node3D

const CombatVfx := preload("res://scripts/core/combat_vfx.gd")
const HIT_DISTANCE := 0.4

var target: Enemy
var speed: float
var damage_info: DamageInfo

func setup(p_target: Enemy, p_speed: float, p_info: DamageInfo) -> void:
	target = p_target
	speed = p_speed
	damage_info = p_info

func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		# Si el objetivo murió, la explosión igual ocurre en el último punto.
		if damage_info != null and damage_info.splash_radius > 0.0:
			_explode(global_position)
		queue_free()
		return
	var to_target := target.global_position - global_position
	if to_target.length() <= HIT_DISTANCE:
		_hit()
		return
	var dir := to_target.normalized()
	if absf(dir.dot(Vector3.UP)) < 0.99:
		look_at(target.global_position, Vector3.UP)
	global_position += dir * speed * delta

func _hit() -> void:
	if damage_info != null and damage_info.splash_radius > 0.0:
		_explode(global_position)
	elif is_instance_valid(target):
		target.apply_damage(damage_info)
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
