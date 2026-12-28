extends Projectile

## Virote lineal de la Balista: vuela en línea recta, atraviesa enemigos
## (hasta damage_info.pierce) y no persigue al objetivo original.

const HIT_RADIUS: float = 0.9
const MAX_LIFETIME: float = 1.8

var _direction: Vector3 = Vector3.FORWARD
var _hit_ids: Array[int] = []
var _hits: int = 0
var _life: float = 0.0


func _ready() -> void:
	_build_visual()


func setup(p_target: Enemy, p_speed: float, p_info: DamageInfo) -> void:
	target = p_target
	speed = p_speed
	damage_info = p_info
	if is_instance_valid(p_target):
		var aim := p_target.global_position + Vector3(0.0, 0.55, 0.0)
		var to_target := aim - global_position
		if to_target.length_squared() > 0.001:
			_direction = to_target.normalized()
			look_at(global_position + _direction, Vector3.UP)


## Estela cian detrás del virote (el modelo 3D viene en la escena).
func _build_visual() -> void:
	var glow := MeshInstance3D.new()
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow_mesh := BoxMesh.new()
	glow_mesh.size = Vector3(0.08, 0.08, 0.55)
	glow.mesh = glow_mesh
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.albedo_color = Color(0.5, 0.9, 1.0, 0.4)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.45, 0.85, 1.0)
	glow_mat.emission_energy_multiplier = 1.8
	glow.material_override = glow_mat
	glow.position = Vector3(0.0, 0.0, 0.62)
	add_child(glow)


func _physics_process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFETIME:
		queue_free()
		return
	global_position += _direction * speed * delta
	for enemy in Enemy.get_alive_in_radius(get_tree(), global_position, HIT_RADIUS):
		if _hit_ids.has(enemy.get_instance_id()):
			continue
		enemy.apply_damage(damage_info)
		CombatVfx.spawn_impact_burst(
			get_parent() as Node3D,
			enemy.global_position + Vector3.UP * 0.55,
			Color(0.6, 0.9, 1.0),
			6,
			1.3,
			0.08,
			0.26,
			false
		)
		_hit_ids.append(enemy.get_instance_id())
		_hits += 1
		if _hits >= maxi(1, damage_info.pierce):
			queue_free()
			return
